-- bs_garages - client side: the doors outside, the interiors, and the garage menu.
-- Cars inside are local to you: nobody else sees them, and they are removed when you leave.

local G = Garages
local S = G.Settings

local inGarage = nil     -- { gid, door = <garage>, interior = <layout>, cars = { {veh, plate, model} } }
local KEY_E = 38

local function notify(kind, message, duration)
    TriggerEvent('bs:ui:notify', { type = kind, message = message, duration = duration or 4000 })
end

local function errorOf(result)
    return (result and result.error) or 'Something went wrong.'
end

local function call(name, timeout, ...)
    return BSB.Await(name, timeout or 6000, ...)
end

local function findGarage(id)
    for _, g in ipairs(G.List) do
        if g.id == id then return g end
    end
    return nil
end

local function hint(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, true, -1)
end

local function itemsNote(items)
    local parts = {}
    for item, n in pairs(items or {}) do
        parts[#parts + 1] = ('%s x%d'):format(item, n)
    end
    table.sort(parts)
    return #parts > 0 and table.concat(parts, ', ') or nil
end

-- Radial menus show 12 slices at most. pick() pages long lists.
-- Returns the chosen id, or nil when the player backs out.
local PER_PAGE = 9

local function pick(title, options)
    local page = 1
    while true do
        local items = {}
        local from = (page - 1) * PER_PAGE + 1
        local to = math.min(#options, from + PER_PAGE - 1)
        for i = from, to do items[#items + 1] = options[i] end
        if page > 1 then items[#items + 1] = { id = '__prev', label = '< Previous', icon = 'dot' } end
        if to < #options then items[#items + 1] = { id = '__next', label = 'Next >', icon = 'dot' } end
        items[#items + 1] = { id = '__back', label = 'Back', icon = 'dot' }

        local choice = exports.bs_radial:Open({ title = title, items = items })
        if not choice or choice == '__back' then return nil end
        if choice == '__next' then page = page + 1
        elseif choice == '__prev' then page = page - 1
        else return choice end
    end
end

-- Local cars inside

local function slotPosition(layout, i)
    local cols = math.max(1, layout.cols or 1)
    local row = math.floor((i - 1) / cols)
    local col = (i - 1) % cols
    local x = layout.x + (col - (cols - 1) / 2) * S.spacing
    local y = layout.y + row * S.rowSpacing
    return x, y, layout.z, layout.h
end

-- Where you arrive inside: a few metres off the car spots, by the door.
local function doorInside(layout)
    return layout.x, layout.y - (S.doorOffset or 4.0), layout.z
end

local function despawnCars()
    if not inGarage then return end
    for _, c in ipairs(inGarage.cars) do
        if DoesEntityExist(c.veh) then DeleteEntity(c.veh) end
    end
    inGarage.cars = {}
end

local function spawnLocal(plate, model, x, y, z, h)
    local hash = GetHashKey(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local waited = 0
    while not HasModelLoaded(hash) and waited < 3000 do Wait(50) waited = waited + 50 end
    if not HasModelLoaded(hash) then return nil end

    local veh = CreateVehicle(hash, x, y, z, h, false, false)
    SetModelAsNoLongerNeeded(hash)
    if not veh or veh == 0 then return nil end

    SetVehicleNumberPlateText(veh, plate)
    SetVehicleOnGroundProperly(veh)
    SetEntityInvincible(veh, true)
    FreezeEntityPosition(veh, true)
    SetVehicleDoorsLocked(veh, 2)
    return veh
end

-- Enter / leave

local function enter(g)
    if inGarage then return end
    local r = call('garage:enter', 6000, g.id)
    if not r or not r.ok then return notify('error', errorOf(r)) end
    local d = r.data
    local layout = d.interior

    DoScreenFadeOut(500)
    while not IsScreenFadedOut() do Wait(0) end

    if layout.ipl then
        RequestIpl(layout.ipl)
        local waited = 0
        while not IsIplActive(layout.ipl) and waited < 4000 do Wait(100) waited = waited + 100 end
    end

    local ped = PlayerPedId()
    local dx, dy, dz = doorInside(layout)
    SetEntityCoords(ped, dx, dy, dz, false, false, false, true)
    SetEntityHeading(ped, layout.h or 0.0)
    RequestCollisionAtCoord(dx, dy, dz)
    local waited = 0
    while not HasCollisionLoadedAroundEntity(ped) and waited < 3000 do Wait(50) waited = waited + 50 end

    inGarage = { gid = g.id, door = g, interior = layout, cars = {} }

    for i, car in ipairs(d.cars) do
        if i > d.slots then break end
        local x, y, z, h = slotPosition(layout, i)
        local veh = spawnLocal(car.plate, car.model, x, y, z, h)
        if veh then
            table.insert(inGarage.cars, { veh = veh, plate = car.plate, model = car.model })
        end
    end

    DoScreenFadeIn(500)
end

local function leave()
    if not inGarage then return end
    local g = inGarage.door

    DoScreenFadeOut(400)
    while not IsScreenFadedOut() do Wait(0) end

    -- Back to the world before moving, so the player arrives in the shared bucket
    call('garage:leave', 4000)
    despawnCars()
    local ped = PlayerPedId()
    SetEntityCoords(ped, g.door.x, g.door.y, g.door.z + 0.5, false, false, false, true)
    SetEntityHeading(ped, g.door.h)
    inGarage = nil

    DoScreenFadeIn(400)
end

-- Take out

local function takeOut(gid, plate, insideGarage)
    local r = call('garage:takeout', 6000, gid, plate)
    if not r or not r.ok then return notify('error', errorOf(r)) end

    if insideGarage then leave() end
    notify('success', ('%s is out front.'):format(plate))
end

-- Store the car you are in, or the one next to the door

local function storeHere(g)
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 then
        local pos = GetEntityCoords(ped)
        veh = GetClosestVehicle(pos.x, pos.y, pos.z, S.storeRadius, 0, 70)
    end
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        return notify('error', 'There is no car here to store.')
    end

    local r = call('garage:store', 8000, g.id, GetVehicleNumberPlateText(veh))
    if not r or not r.ok then return notify('error', errorOf(r)) end
    notify('success', ('Stored %s [%s] in %s.'):format(r.data.model, r.data.plate, g.label))
end

-- Garage menu: take out, move between garages, upgrade

local function transferFlow(g, info)
    local mine = {}
    for _, car in ipairs(info.cars) do
        if car.garage_id == g.id then
            mine[#mine + 1] = { id = car.plate, label = ('%s  [%s]'):format(car.model, car.plate), icon = 'engine' }
        end
    end
    if #mine == 0 then return notify('info', 'No cars stored here to move.') end

    local plate = pick('Move which car?', mine)
    if not plate then return end

    local dest = {}
    for _, other in ipairs(G.List) do
        if other.id ~= g.id then
            dest[#dest + 1] = { id = other.id, label = other.label, icon = 'bag' }
        end
    end
    local to = pick('Move to which garage?', dest)
    if not to then return end

    local r = call('garage:transfer', 6000, g.id, plate, to)
    if not r or not r.ok then return notify('error', errorOf(r)) end
    local target = findGarage(to)
    notify('success', ('%s moved to %s.'):format(plate, target and target.label or to))
end

local function upgradeFlow(g, info)
    local nxt = info.next
    if not nxt then return notify('info', 'This garage is already at the top tier.') end

    local interiorKey = nxt.interiors[1]
    if #nxt.interiors > 1 then
        local opts = {}
        for _, k in ipairs(nxt.interiors) do
            local layout = G.Interiors[k]
            opts[#opts + 1] = { id = k, label = layout and layout.label or k, icon = 'star' }
        end
        interiorKey = pick(('Interior for %d slots'):format(nxt.slots), opts)
        if not interiorKey then return end
    end

    local confirm = exports.bs_radial:Open({
        title = ('Upgrade to %d slots'):format(nxt.slots),
        items = {
            { id = 'yes', label = ('Pay $%d'):format(nxt.price), icon = 'star', note = itemsNote(nxt.items) },
            { id = 'no', label = 'Cancel', icon = 'dot' },
        },
    })
    if confirm ~= 'yes' then return end

    local r = call('garage:upgrade', 6000, g.id, interiorKey)
    if not r or not r.ok then return notify('error', errorOf(r)) end
    notify('success', ('%s upgraded to %d slots.'):format(g.label, r.data.slots))
end

local function garageMenu(g, insideGarage)
    local r = call('garage:info', 6000, g.id)
    if not r or not r.ok then return notify('error', errorOf(r)) end
    local info = r.data

    local items = {
        { id = 'takeout', label = ('Take out a car (%d/%d)'):format(info.used, info.slots), icon = 'engine' },
    }
    for _, car in ipairs(info.cars) do
        if car.garage_id == g.id then
            items[#items + 1] = { id = 'transfer', label = 'Move a car to another garage', icon = 'bag' }
            break
        end
    end
    if info.next then
        items[#items + 1] = {
            id = 'upgrade', label = ('Upgrade: %d slots, $%d'):format(info.next.slots, info.next.price),
            icon = 'star', note = itemsNote(info.next.items),
        }
    end
    if insideGarage then
        items[#items + 1] = { id = 'leave', label = 'Leave the garage', icon = 'dot' }
    end

    local choice = exports.bs_radial:Open({ title = g.label, items = items })

    if choice == 'takeout' then
        if #info.cars == 0 then return notify('info', 'You have no cars in storage.') end
        local opts = {}
        for _, car in ipairs(info.cars) do
            opts[#opts + 1] = { id = car.plate, label = ('%s  [%s]'):format(car.model, car.plate), icon = 'engine' }
        end
        local plate = pick('Take out which car?', opts)
        if plate then takeOut(g.id, plate, insideGarage) end
    elseif choice == 'transfer' then
        transferFlow(g, info)
    elseif choice == 'upgrade' then
        upgradeFlow(g, info)
    elseif choice == 'leave' then
        leave()
    end
end

-- Outside: blips and the zones on each door

CreateThread(function()
    for _, g in ipairs(G.List) do
        local blip = AddBlipForCoord(g.door.x, g.door.y, g.door.z)
        SetBlipSprite(blip, S.blipSprite)
        SetBlipColour(blip, S.blipColour)
        SetBlipScale(blip, S.blipScale)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(g.label)
        EndTextCommandSetBlipName(blip)
    end
end)

CreateThread(function()
    Wait(2000)
    for _, g in ipairs(G.List) do
        exports.bs_interactions:AddZone('garage:' .. g.id,
            vector3(g.door.x, g.door.y, g.door.z), S.storeRadius, {
                { label = 'Enter garage',    action = function() enter(g) end },
                { label = 'Garage menu',     action = function() garageMenu(g, false) end },
                { label = 'Store vehicle here', action = function() storeHere(g) end },
            })
    end
end)

-- Inside: take out a car near you, or open the menu at the door

CreateThread(function()
    while true do
        if inGarage and IsEntityDead(PlayerPedId()) then
            -- Dead inside: the hospital respawn moves the player out, so drop the garage state now
            despawnCars()
            inGarage = nil
            call('garage:leave', 4000)
        elseif inGarage then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            local layout = inGarage.interior
            local dx, dy, dz = doorInside(layout)

            local nearest, nearestDist = nil, S.takeRadius
            for _, c in ipairs(inGarage.cars) do
                if DoesEntityExist(c.veh) then
                    local d = #(pos - GetEntityCoords(c.veh))
                    if d < nearestDist then nearest, nearestDist = c, d end
                end
            end

            if nearest then
                hint(('Press ~INPUT_CONTEXT~ to take out %s'):format(nearest.plate))
                if IsControlJustPressed(0, KEY_E) then
                    takeOut(inGarage.gid, nearest.plate, true)
                end
            elseif #(pos - vector3(dx, dy, dz)) < S.doorRadius then
                hint('Press ~INPUT_CONTEXT~ for the garage menu')
                if IsControlJustPressed(0, KEY_E) then
                    garageMenu(inGarage.door, true)
                end
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    despawnCars()
end)
