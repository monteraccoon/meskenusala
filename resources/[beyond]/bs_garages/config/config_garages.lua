-- bs_garages: personal car storage.
-- Every character has their own tier in every garage. Tier 1 is free and gives one slot.
-- Upgrading one garage does not change the others.

Garages = {}

Garages.Settings = {
    storeRadius   = 6.0,     -- how close the car has to be to the door to store it
    takeRadius    = 2.5,     -- how close you have to stand to a car inside to take it out
    doorRadius    = 2.2,     -- inside: how close to the door to open the garage menu
    transferFee   = 0,       -- cash per car moved between garages
    blipSprite    = 357,
    blipColour    = 3,
    blipScale     = 0.8,
    spacing       = 4.5,     -- metres between cars inside (adjust per interior if they overlap walls)
    rowSpacing    = 6.0,
    doorOffset    = 4.0,    -- inside: arrival point is this far in front of the first car spot (-y)
}

-- Interior layouts. x/y/z/h is where you arrive; cars are placed from it in a grid of `cols` per row.
-- ipl is requested on arrival. name is an interior name (casino garage); neither is needed for most.
Garages.Interiors = {
    i1 = { label = 'Garage (1 car)',    x = 173.2903,  y = -1003.6,   z = -99.65707, h = 0.0, cols = 1 },
    i2 = { label = 'Garage (2 cars)',   x = 197.8153,  y = -1002.293, z = -99.65749, h = 0.0, cols = 2 },
    i4 = { label = 'Garage (4 cars)',   x = -146.6166, y = -596.6301, z = 166.0,     h = 0.0, cols = 2 },
    i10 = { label = 'Office garage (10 cars)',  x = 229.9559, y = -981.7928, z = -99.66071, h = 0.0, cols = 5 },
    i10_casino = { label = 'Casino garage (10 cars)', x = 1295.0, y = 230.0, z = -50.0, h = 0.0, cols = 5, name = 'vw_casino_garage' },
    i15 = { label = 'Garage (15 cars)', x = -191.0133, y = -579.1428, z = 135.0,   h = 0.0, cols = 5 },
    i30 = { label = 'Vehicle warehouse (30 cars)', x = 994.5925, y = -3002.594, z = -39.64699, h = 0.0, cols = 6,
            ipl = 'imp_impexp_interior_placement_interior_1_impexp_intwaremed_milo_' },
    i36 = { label = 'Garage (36 cars)', x = 1380.0,    y = 200.0,    z = -50.0,     h = 0.0, cols = 6 },
}

-- Tiers. price is cash, items are taken from the player's inventory (item name = count).
-- Tier 4 has two interiors: the player picks one when they upgrade.
Garages.Tiers = {
    [1] = { slots = 1,  price = 0,      items = {},                                                          interiors = { 'i1' } },
    [2] = { slots = 2,  price = 5000,   items = { scrap_metal = 10, duct_tape = 2 },                        interiors = { 'i2' } },
    [3] = { slots = 4,  price = 10000,  items = { scrap_metal = 20, copper = 5, duct_tape = 4 },            interiors = { 'i4' } },
    [4] = { slots = 10, price = 25000,  items = { copper = 10, electrical_wire = 6, engine_part = 1 },      interiors = { 'i10', 'i10_casino' } },
    [5] = { slots = 15, price = 50000,  items = { electrical_wire = 10, battery = 1, scrap_metal = 40 },    interiors = { 'i15' } },
    [6] = { slots = 30, price = 100000, items = { battery = 2, engine_part = 2, electrical_wire = 15, copper = 20 }, interiors = { 'i30' } },
    [7] = { slots = 36, price = 200000, items = { fuel_tank = 1, engine_part = 4, battery = 3, copper = 30 }, interiors = { 'i36' } },
}

-- Garage locations. door = where you stand to enter, store or open the menu. spawn = where taken-out cars appear.
-- Every coordinate here is a PLACEHOLDER. Adjust them in game; new garages are just more entries.
Garages.List = {
    { id = 'la_downtown', label = 'Downtown Garage',  door = { x = 215.0,   y = -810.0, z = 30.7,  h = 90.0 } },
    { id = 'la_burton',   label = 'Burton Garage',    door = { x = -330.0,  y = -130.0, z = 39.0,  h = 160.0 } },
    { id = 'la_vinewood', label = 'Vinewood Garage',  door = { x = -40.0,   y = -1095.0,z = 26.4,  h = 120.0 } },
    { id = 'la_rockford', label = 'Rockford Garage',  door = { x = -1040.0, y = -2730.0,z = 13.9,  h = 240.0 } },
    { id = 'la_mirror',   label = 'Mirror Park Garage', door = { x = 1038.0, y = -765.0,  z = 57.9,  h = 0.0 } },
    { id = 'paleto',      label = 'Paleto Bay Garage', door = { x = -100.0, y = 6190.0,  z = 31.0,  h = 45.0 } },
    { id = 'sandy',       label = 'Sandy Shores Garage', door = { x = 1851.0, y = 3690.0, z = 34.3, h = 210.0 } },
}
