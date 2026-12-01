-- bs_garages - server side. Every change is checked here; the client only asks.

local G = Garages

local function charIdOf(src)
    local player = exports.bs_core:GetPlayer(src)
    return player and player.charId or nil
end

local function findGarage(id)
    for _, g in ipairs(G.List) do
        if g.id == id then return g end
    end
    return nil
end

-- Inside a garage each character is alone in their own routing bucket. Everything else stays in bucket 0
-- (the world, zombies included), so nothing outside sees or affects the garage.
local BUCKET_BASE = 10000

local function bucketFor(cid)
    return BUCKET_BASE + cid
end

local function setBucket(src, bucket)
    SetPlayerRoutingBucket(src, bucket)
end

local function trimPlate(plate)
    if type(plate) ~= 'string' then return nil end
    plate = plate:gsub('^%s+', ''):gsub('%s+$', ''):upper()
    if plate == '' then return nil end
    return plate
end

-- Each character's tier per garage: [cid][gid] = { tier, interior }
local tierCache = {}

local function tierOf(cid, gid)
    tierCache[cid] = tierCache[cid] or {}
    local t = tierCache[cid][gid]
    if not t then
        local row = MySQL.single.await('SELECT `tier`, `interior` FROM `bs_garage_tiers` WHERE `character_id` = ? AND `garage_id` = ?', { cid, gid })
        t = row and { tier = tonumber(row.tier) or 1, interior = row.interior } or { tier = 1, interior = nil }
        tierCache[cid][gid] = t
    end
    return t
end

local function capacity(cid, gid)
    return G.Tiers[tierOf(cid, gid).tier].slots
end

-- The interior a character sees at this garage. Tier 4 remembers which one they picked.
local function interiorFor(cid, gid)
    local t = tierOf(cid, gid)
    local tcfg = G.Tiers[t.tier]
    local key = tcfg.interiors[1]
    for _, k in ipairs(tcfg.interiors) do
        if k == t.interior then key = k end
    end
    return key, G.Interiors[key]
end

-- Cars this character can take out of gid: stored in it, or in personal storage (no garage row), which works at any garage.
local function visibleCars(cid, gid)
    return MySQL.query.await([[
        SELECT v.`plate`, v.`model`, g.`garage_id`
        FROM `bs_vehicles` v
        LEFT JOIN `bs_garage_cars` g ON g.`plate` = v.`plate`
        WHERE v.`owner_character_id` = ? AND v.`stored` = 1 AND v.`scrapped` = 0
          AND (g.`garage_id` IS NULL OR g.`garage_id` = ?)
        ORDER BY v.`id`
    ]], { cid, gid }) or {}
end

-- Where a taken-out car appears: a few metres in front of the door.
local function carSpawnOf(g)
    local d = g.door
    local r = math.rad(d.h)
    return d.x - math.sin(r) * 4.0, d.y + math.cos(r) * 4.0, d.z, d.h
end

-- Info for the garage menu
BSB.RegisterCallback('garage:info', function(src, gid)
    local cid = charIdOf(src)
    if not cid or not findGarage(gid) then return { ok = false, error = 'unknown garage' } end

    local t = tierOf(cid, gid)
    local tcfg = G.Tiers[t.tier]
    local nxt = G.Tiers[t.tier + 1]
    local cars = visibleCars(cid, gid)

    return {
        ok = true,
        data = {
            tier = t.tier,
            slots = tcfg.slots,
            used = #cars,
            cars = cars,
            next = nxt and { tier = t.tier + 1, slots = nxt.slots, price = nxt.price, items = nxt.items, interiors = nxt.interiors } or nil,
        },
    }
end)

-- Arriving inside: the interior and the cars to show
BSB.RegisterCallback('garage:enter', function(src, gid)
    local cid = charIdOf(src)
    local g = findGarage(gid)
    if not cid or not g then return { ok = false, error = 'unknown garage' } end

    local key, inter = interiorFor(cid, gid)
    local cars = visibleCars(cid, gid)
    local cap = capacity(cid, gid)
    while #cars > cap do table.remove(cars) end

    setBucket(src, bucketFor(cid))

    return {
        ok = true,
        data = {
            interior = { key = key, x = inter.x, y = inter.y, z = inter.z, h = inter.h, cols = inter.cols, ipl = inter.ipl, name = inter.name },
            slots = cap,
            cars = cars,
        },
    }
end)

-- Put the car the player is next to away in this garage
BSB.RegisterCallback('garage:store', function(src, gid, plate)
    local cid = charIdOf(src)
    if not cid or not findGarage(gid) then return { ok = false, error = 'unknown garage' } end
    plate = trimPlate(plate)
    if not plate then return { ok = false, error = 'no car there' } end

    if #visibleCars(cid, gid) >= capacity(cid, gid) then
        return { ok = false, error = 'this garage is full' }
    end

    local ok, info, storedPlate = exports.bs_vehicles:GarageStore(src, plate)
    if not ok then return { ok = false, error = tostring(info) } end

    MySQL.update.await([[
        INSERT INTO `bs_garage_cars` (`plate`, `character_id`, `garage_id`) VALUES (?, ?, ?)
        ON DUPLICATE KEY UPDATE `character_id` = VALUES(`character_id`), `garage_id` = VALUES(`garage_id`)
    ]], { storedPlate, cid, gid })

    return { ok = true, data = { plate = storedPlate, model = info } }
end)

-- Back to the world. Called when leaving, and by the client when it cannot leave on its own (death).
BSB.RegisterCallback('garage:leave', function(src)
    if not charIdOf(src) then return { ok = false } end
    setBucket(src, 0)
    return { ok = true }
end)

-- Take a car out. The player is moved to the door by the client; the car appears in front of it.
BSB.RegisterCallback('garage:takeout', function(src, gid, plate)
    local cid = charIdOf(src)
    local g = findGarage(gid)
    if not cid or not g then return { ok = false, error = 'unknown garage' } end
    plate = trimPlate(plate)

    local found = false
    for _, car in ipairs(visibleCars(cid, gid)) do
        if car.plate == plate then found = true break end
    end
    if not found then return { ok = false, error = 'that car is not here' } end

    local x, y, z, h = carSpawnOf(g)
    if not exports.bs_vehicles:AdminUnstore(plate, x, y, z, h) then
        return { ok = false, error = 'that car is not available right now' }
    end

    MySQL.update.await('DELETE FROM `bs_garage_cars` WHERE `plate` = ?', { plate })
    setBucket(src, 0)
    return { ok = true, data = { plate = plate } }
end)

-- Move a car stored here to another garage
BSB.RegisterCallback('garage:transfer', function(src, fromId, plate, toId)
    local cid = charIdOf(src)
    if not cid or not findGarage(fromId) or not findGarage(toId) or fromId == toId then
        return { ok = false, error = 'bad garage' }
    end
    plate = trimPlate(plate)

    local here = MySQL.single.await(
        'SELECT `garage_id` FROM `bs_garage_cars` WHERE `plate` = ? AND `character_id` = ?', { plate, cid })
    if not here or here.garage_id ~= fromId then
        return { ok = false, error = 'that car is not stored in this garage' }
    end

    if #visibleCars(cid, toId) >= capacity(cid, toId) then
        return { ok = false, error = 'the other garage is full' }
    end

    local fee = tonumber(G.Settings.transferFee) or 0
    if fee > 0 and not exports.bs_core:RemoveMoney(src, 'cash', fee, 'garage transfer') then
        return { ok = false, error = 'not enough cash' }
    end

    MySQL.update.await('UPDATE `bs_garage_cars` SET `garage_id` = ? WHERE `plate` = ? AND `character_id` = ?',
        { toId, plate, cid })
    return { ok = true }
end)

-- Upgrade this garage for this character only
BSB.RegisterCallback('garage:upgrade', function(src, gid, interiorKey)
    local cid = charIdOf(src)
    if not cid or not findGarage(gid) then return { ok = false, error = 'unknown garage' } end

    local t = tierOf(cid, gid)
    local nextTier = t.tier + 1
    local tcfg = G.Tiers[nextTier]
    if not tcfg then return { ok = false, error = 'already at the top tier' } end

    local key = tcfg.interiors[1]
    if #tcfg.interiors > 1 then
        local valid = false
        for _, k in ipairs(tcfg.interiors) do
            if k == interiorKey then valid = true end
        end
        if not valid then return { ok = false, error = 'pick an interior' } end
        key = interiorKey
    end

    -- Everything is checked before anything is taken
    for item, n in pairs(tcfg.items) do
        if exports.bs_inventory:CountItem(src, item) < n then
            return { ok = false, error = 'you are missing items for this upgrade' }
        end
    end

    local price = tonumber(tcfg.price) or 0
    if price > 0 and not exports.bs_core:RemoveMoney(src, 'cash', price, 'garage upgrade') then
        return { ok = false, error = 'not enough cash' }
    end

    for item, n in pairs(tcfg.items) do
        if not exports.bs_inventory:RemoveItem(src, item, n) then
            -- Should not happen after the count above. Give the money back rather than keep it.
            if price > 0 then exports.bs_core:AddMoney(src, 'cash', price, 'garage upgrade refund') end
            return { ok = false, error = 'could not take the upgrade items' }
        end
    end

    MySQL.update.await([[
        INSERT INTO `bs_garage_tiers` (`character_id`, `garage_id`, `tier`, `interior`) VALUES (?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE `tier` = VALUES(`tier`), `interior` = VALUES(`interior`)
    ]], { cid, gid, nextTier, key })
    tierCache[cid][gid] = { tier = nextTier, interior = key }

    return { ok = true, data = { tier = nextTier, slots = tcfg.slots } }
end)

-- If this resource stops while someone is inside, put them back in the world
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        if src and GetPlayerRoutingBucket(src) >= BUCKET_BASE then setBucket(src, 0) end
    end
end)
