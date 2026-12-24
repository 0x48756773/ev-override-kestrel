-- WP3.2 outfitter checks: raw-data sweeps, the Earth outfitter through the real window, every outfit under
-- the debug offer, flight stats, and the landing save. "restore" checks a fresh player against the slot.
local earthId, marsId = 128, 144
local fixtureCredits = 100000
-- Two saves hold the same pilot. The time played (the last of the "stats" counters) and so the checksum may differ:
-- a second can pass between them.
local function assertUnchanged(before, after)
    local function lines(text)
        local list = {}
        for line in text:gsub("^[^\n]*\n", "", 1):gmatch("([^\n]*)\n") do
            list[#list + 1] = line:match("^stats ") and line:gsub(" %d+$", "") or line
        end
        return list
    end
    local a, b = lines(before), lines(after)
    for i = 1, math.max(#a, #b) do
        assert(a[i] == b[i], ("The save changed: '%s' became '%s'"):format(tostring(a[i]), tostring(b[i])))
    end
end

local function saved(c) return assert(MissionTracker.readSaveText(c.path)) end

local function idList(list)
    local ids = {}
    for _, outfit in ipairs(list) do ids[#ids + 1] = outfit.id end
    return table.concat(ids, " ")
end

local function portOutfits(rules)
    return OutfitRules.portOutfitsOn() and rules.portOutfits or {}
end

-- Read the stock offer rules straight from the resource bytes, independent of the record layouts.
local function checkStatic(c)
    local rules = c.rules
    local outfits = Resource.Descriptor.typed("oütf"):matchingResources()
    local records = {}
    for index = 1, outfits.count do
        local reader = Resource.Reader(outfits:at(index))
        local missionBit = reader:readSignedShort()
        reader:readSignedShort()
        records[#records + 1] = { id = reader.id, missionBit = missionBit, tech = reader:readSignedShort() }
    end
    table.sort(records, function(a, b) return a.id < b.id end)
    assert(#records == 76, "Expected 76 oütf records")
    for _, outfit in ipairs(portOutfits(rules)) do
        records[#records + 1] = { id = outfit.id, missionBit = outfit.fields.MissionBit, tech = outfit.fields.TechLevel }
    end
    local bits = {}
    for _, record in ipairs(records) do
        local missionBit = record.missionBit
        if missionBit ~= -1 then bits[missionBit % 1000] = true end
    end
    local states = { MissionState.new() }
    local gatingBits = {}
    for bitIndex in pairs(bits) do gatingBits[#gatingBits + 1] = bitIndex end
    table.sort(gatingBits)
    for _, bitIndex in ipairs(gatingBits) do
        local state = MissionState.new()
        assert(state:apply({ bitIndex }))
        states[#states + 1] = state
    end

    local spobs = Resource.Descriptor.typed("spöb"):matchingResources()
    local outfitters, offers, comparisons = 0, 0, 0
    local earthOffers
    for index = 1, spobs.count do
        local reader = Resource.Reader(spobs:at(index))
        for _ = 1, 3 do reader:readSignedShort() end
        local flags = reader:readLong()
        reader:readSignedShort()
        local tech = reader:readSignedShort()
        local special = { reader:readSignedShort(), reader:readSignedShort(), reader:readSignedShort() }
        local planet = c.galaxy.objects[reader.id]
        local hasOutfitter = bit.band(flags, 4) ~= 0
        assert(Spaceport.services(planet).outfitter == hasOutfitter, "Wrong outfitter flag at " .. planet.name)
        if hasOutfitter then outfitters = outfitters + 1 end
        for stateIndex, state in ipairs(states) do
            local expected = {}
            if hasOutfitter then
                for _, record in ipairs(records) do
                    local techOk = record.tech <= tech or record.tech == special[1] or record.tech == special[2]
                        or record.tech == special[3]
                    local m = record.missionBit
                    local bitOk = m == -1 or (m >= 0 and m <= 511 and state:isSet(m))
                        or (m >= 1000 and m <= 1511 and not state:isSet(m - 1000))
                    if techOk and bitOk then expected[#expected + 1] = record.id end
                end
            end
            local actual = idList(rules:offered(planet, state))
            assert(actual == table.concat(expected, " "),
                string.format("Wrong offer at %s with state %d: %s", planet.name, stateIndex, actual))
            if stateIndex == 1 then
                offers = offers + #expected
                if planet.id == earthId then earthOffers = expected end
            end
            comparisons = comparisons + 1
        end
    end
    assert(spobs.count == 277 and outfitters == 110)
    print(string.format("OUTFIT_STATIC_OK (277 stellar objects, 110 outfitters, %d default offers, %d gating bits, "
        .. "%d port and state comparisons)", offers, #gatingBits, comparisons))

    local counts = assert(rules:audit())
    assert(counts.records == 76 and table.concat(counts.unused, " ") == "20 22", "Unexpected ModType coverage")
    print(string.format("OUTFIT_MODTYPES_OK (76 records, %d effects: %d applied, %d stored, %d at purchase; "
        .. "types 20 and 22 unused)", counts.effects, counts.applied, counts.stored, counts.purchase))

    local pictures, descriptions = 0, 0
    for _, id in ipairs(rules.ids) do
        if Resource.Descriptor.typedIdentified("PICT", Outfitter.pictureId(id)):valid() then pictures = pictures + 1 end
        if Outfitter.description(id) ~= "" then descriptions = descriptions + 1 end
        assert(rules.outfits[id].shortName ~= "", "Missing short name")
    end
    local sheet = Legacy.Macintosh.Picture(Resource.Descriptor.typedIdentified("PICT", Outfitter.iconSheet))
    sheet:layoutSprites(Size(32, 32))
    assert(pictures == 67 and descriptions == 68 and sheet.spriteCount == 80, "Unexpected outfit pictures or text")
    assert(rules.outfits[130].shortName == "Rocket Launcher" and rules.outfits[132].shortName == "Missile Launcher")
    print("OUTFIT_DATA_OK (67 pictures, 68 descriptions, 80 icons, STR# 5000 names)")

    local ships = Resource.Descriptor.typed("shïp"):matchingResources()
    local skipped, shipsSkipping = 0, 0
    for index = 1, ships.count do
        local ship = assert(c.loadShip(ships:at(index).id))
        local stock, missing = OutfitRules.stockLoadout(rules, ship)
        local stats = OutfitRules.shipStats(rules, ship, stock)
        assert(stats.freeMass == ship.fields.FreeMass, "Stock free mass differs for shïp " .. ship.id)
        skipped = skipped + #missing
        if #missing > 0 then shipsSkipping = shipsSkipping + 1 end
    end
    assert(ships.count == 48 and skipped == 4 and shipsSkipping == 2)
    print("OUTFIT_STOCK_OK (48 ships keep FreeMass free; 4 stock weapons on 2 ships have no oütf)")
    return assert(earthOffers)
end

local function land(c, id)
    local planet = c.galaxy.objects[id]
    c.port.relocate(c.galaxy.systems[planet.fields.System], Point(0, 0), Angle(0))
    c.body:halt()
    c.body.position = Point(planet.fields.xPos, planet.fields.yPos)
    c.port.choose(planet)
    c.port.land(false)
    c.port.land(true)
    local port = assert(c.port.view(), "Outfit fixture could not land")
    assert(port.object.id == id)
    return port
end

local function act(c, name, value)
    c.view().request(name, value)
    c.update()
end

-- Buy and sell the stock outfits and enabled port outfits through the dialog's actions, using a fixture
-- pilot and a copy of the Shuttle with room for everything (the Shuttle has 15 tons free and no turret slots).
local function checkEverything(c)
    local fields = {}
    for key, value in pairs(c.ship.fields) do fields[key] = value end
    fields.FreeMass, fields.MaxGun, fields.MaxTur, fields.Holds = 5000, 50, 50, 500
    local fixtureShip = { id = c.ship.id, name = "Fixture Shuttle", fields = fields }
    local pilot = c.newPilot()
    pilot.credits = 200000000
    local view = c.open(fixtureShip, true, pilot)
    local ids = { unpack(c.rules.ids) }
    for _, outfit in ipairs(portOutfits(c.rules)) do ids[#ids + 1] = outfit.id end
    assert(idList(view.list) == table.concat(ids, " "), "The debug offer should list every enabled outfit")
    local sold, kept = 0, 0
    for _, id in ipairs(ids) do
        local outfit = c.rules.outfits[id]
        local count, credits = pilot.outfits[id] or 0, pilot.credits
        act(c, "select", id)
        act(c, "buy", 1)
        assert(pilot.outfits[id] == count + 1 and pilot.credits == credits - outfit.fields.Cost,
            "Could not buy " .. outfit.name .. ": " .. tostring(view.message))
        act(c, "sell", 1)
        if bit.band(outfit.fields.Flags, OutfitRules.flags.unsellable) ~= 0 then
            assert(view.message == "This item can't be sold!" and pilot.outfits[id] == count + 1)
            kept = kept + 1
        else
            assert((pilot.outfits[id] or 0) == count and pilot.credits == credits, "Could not sell " .. outfit.name)
            sold = sold + 1
        end
    end
    assert(pilot.tracker.state:isSet(511), "The Space Mine did not set mission bit 511")
    act(c, "leave")
    assert(not c.view())
    print(string.format("OUTFIT_ALL_OK (%d bought; %d sold back; %d refused as can't-sell)", #ids, sold, kept))
end

local function near(value, expected, label)
    assert(math.abs(value - expected) < 0.001, string.format("%s is %s, expected %s", label, value, expected))
end

-- Outfits change the flight body, hold, fuel, shields and armor of the real ship.
local function checkFlightStats(c)
    local pilot, body = c.pilot, c.body
    pilot.credits = 2000000
    local view = c.open(nil, true)
    act(c, "select", 183)
    act(c, "buy", 1)
    assert(pilot.outfits[183] == 1 and pilot.credits == 750000 and view.stats.freeMass == 5)
    near(body.maximumSpeed, 123.75, "Engine Upgrade speed")
    assert(saved(c) == assert(PilotSave.encode(pilot)), "The purchase did not update the checkpoint")
    act(c, "sell", 1)
    assert(view.message == "This item can't be sold!" and pilot.outfits[183] == 1)
    act(c, "select", 179)
    act(c, "buy", 1)
    assert(view.message == "Can't hold any of this item!" and not pilot.outfits[179])
    act(c, "select", 153)
    act(c, "buy", 1)
    assert(pilot.outfits[153] == 1 and c.stats().Fuel == 500 and pilot.credits == 748500)
    act(c, "leave")
    c.port.action("refuel")
    -- WP6.27: Refuel Ship costs a credit a unit, as in the original.
    assert(pilot.fuel == 500 and pilot.credits == 748400, "Refuel did not fill the external tank for 100 credits")

    -- The remaining modifiers, installed directly and removed again.
    local base = c.stats()
    local pool = pilot.condition.pool
    local extra = { [179] = 1, [191] = 1, [180] = 2, [140] = 1, [188] = 1, [145] = 1 }
    for id, count in pairs(extra) do pilot.outfits[id] = count end
    c.applyStats()
    local stats = c.stats()
    near(body.acceleration, 105.3, "Thrust Upgrade acceleration")
    near(body.rotationSpeed.value, 150, "RCS Upgrade turn rate")
    assert(stats.Shield == base.Shield + 100 and stats.Armor == base.Armor + 500 and stats.Holds == base.Holds + 10)
    assert(pilot.condition.pool == pool, "Adding armor changed the damage pool")
    assert(stats.noJumpRadius == 500 and stats.cloak == 2)
    for id in pairs(extra) do pilot.outfits[id] = nil end
    c.applyStats()
    assert(pilot.condition.pool == pool, "Removing armor changed the damage pool")
    near(body.acceleration, 78.3, "acceleration after removal")
    near(body.maximumSpeed, 123.75, "speed after removal")
    print("OUTFIT_FLIGHT_STATS_OK (speed 90 to 123.75, acceleration 78.3 to 105.3, turn 120 to 150 deg/s, "
        .. "fuel 400 to 500, shields, armor, hold and no-jump radius)")
end

local live = { step = 0 }

local function nextClick(c, phase, x, y)
    live.step = live.step + 1
    local path = string.format("%s/state-%d.txt", c.statePath, live.step)
    local temporary = path .. ".tmp"
    local file = assert(io.open(temporary, "w"))
    file:write(string.format("seq %d\nphase %s\nscale %.4f\npoint %d %d\n", live.step, phase,
        Kestrel.scaleFactor(), math.floor(x), math.floor(y)))
    file:close()
    assert(os.rename(temporary, path))
end

local function frameClick(c, phase, frame)
    local view = c.view()
    nextClick(c, phase, view.left + frame.x + frame.width / 2, view.top + frame.y + frame.height / 2)
end

local function itemClick(c, phase, item)
    frameClick(c, phase, c.view().itemFrames[item])
end

function checkOutfitter(mode, now, c)
    local pilot, view = c.pilot, c.view()
    local items = Outfitter.items
    if mode == "restore" then
        assert(c.port.view().object.id == earthId and pilot.credits == 748400)
        assert(pilot.outfits[128] == 1 and pilot.outfits[153] == 1 and pilot.outfits[183] == 1)
        local stats = c.stats()
        assert(stats.Fuel == 500 and stats.Speed == 275 and stats.freeMass == 0 and pilot.fuel == 500)
        near(c.body.maximumSpeed, 123.75, "restored speed")
        assert(saved(c) == assert(PilotSave.encode(pilot)))
        c.port.action("outfit")
        view = assert(c.view(), "The restored pilot could not open the outfitter")
        assert(view.stats.freeMass == 0 and view.buyRefusal)
        print("OUTFIT_COLD_RESTORE_OK")
        return "done"
    end
    assert(mode == "live", "Unknown EVO_OUTFIT_CHECK mode")
    live.start = live.start or now
    assert(now - live.start < 90, "Outfit check timed out at step " .. live.step)
    if live.step == 0 then
        live.earthOffers = checkStatic(c)
        pilot.credits = fixtureCredits
        local mars = land(c, marsId)
        assert(not mars.outfit, "Mars should not have an Outfit Ship button")
        c.port.action("outfit")
        assert(not c.view(), "A port without the flag opened the outfitter")
        c.port.action("launch")
        local button = assert(land(c, earthId).outfit, "Earth should have an Outfit Ship button")
        nextClick(c, "ready", button.position.x + button.size.width / 2, button.position.y + button.size.height / 2)
    elseif live.step == 1 and view then
        assert(view.object.name == "Earth" and view.width == 609 and view.height == 323
            and view.dialog.autoPosition == 0x280a and view.dialog.interfaceList == 1002,
            string.format('Outfitter dialog %s %dx%d position %x list %d', view.object.name, view.width, view.height,
                view.dialog.autoPosition, view.dialog.interfaceList))
        assert(idList(view.list) == table.concat(live.earthOffers, " "), "Earth lists " .. idList(view.list))
        assert(view.selected == 128 and pilot.outfits[128] == 1)
        frameClick(c, "select", assert(Outfitter.cellFrame(view, 153)))
    elseif live.step == 2 and view.selected == 153 then
        assert(view.buy.alpha == 1, "Buy is disabled: " .. tostring(view.buyRefusal))
        itemClick(c, "buy", items.buy)
    elseif live.step == 3 and pilot.outfits[153] == 1 then
        assert(pilot.credits == fixtureCredits - 1500 and c.stats().Fuel == 500 and view.stats.freeMass == 10)
        assert(saved(c) == assert(PilotSave.encode(pilot)), "Buy did not update the checkpoint")
        itemClick(c, "sell", items.sell)
    elseif live.step == 4 and not pilot.outfits[153] then
        assert(pilot.credits == fixtureCredits and c.stats().Fuel == 400)
        -- Tech gating at Earth (tech 2, special 10, 15 and 30) and the click multiples.
        local earth = c.galaxy.objects[earthId]
        assert(c.rules:refusal("buy", c.rules.outfits[183], pilot, c.ship, Outfitter.context(view)) == "Not available here.")
        act(c, "select", 131)
        act(c, "buy", OutfitRules.clickQuantity(true, false))
        assert(pilot.outfits[131] == 5 and pilot.credits == fixtureCredits - 2500 and view.stats.freeMass == 5)
        act(c, "buy", OutfitRules.clickQuantity(false, true))
        assert(pilot.outfits[131] == 7 and view.message == "Can't hold any of this item!", tostring(view.message))
        act(c, "sell", OutfitRules.clickQuantity(true, true))
        assert(not pilot.outfits[131] and pilot.credits == fixtureCredits and view.lastMoved == 7)
        assert(idList(c.rules:offered(earth, pilot.tracker.state, false)) == table.concat(live.earthOffers, " "))
        -- WP6.20: Alt-click buys and sells the most; a selected outfit lists what one more changes.
        view.forceAlt = true
        act(c, "buy")
        assert(pilot.outfits[131] == 7 and pilot.credits == fixtureCredits - 3500 and view.stats.freeMass == 1,
            "Buy Max bought " .. tostring(pilot.outfits[131]))
        assert(view.message:find("^Bought 7%."), tostring(view.message))
        act(c, "sell")
        assert(not pilot.outfits[131] and pilot.credits == fixtureCredits and view.message:find("^Sold 7%."), tostring(view.message))
        view.forceAlt = false
        act(c, "select", 153)
        local fuel
        for _, entry in ipairs(view.effect) do if entry.label == "Fuel:" then fuel = entry end end
        assert(fuel and fuel.change == 100 and fuel.better == 1, "The tank's effect is missing")
        print("OUTFIT_MAX_OK")
        act(c, "select", 131)
        print(string.format("OUTFIT_DIALOG_OK (Earth lists %d outfits; bought and sold through the window; multiples 5, 10 and 50)",
            #live.earthOffers))
        act(c, "leave")
        checkEverything(c)
        checkFlightStats(c)
        c.open()
        act(c, "select", 153)
        assert(view ~= c.view() and c.view().selected == 153)
        -- One map a visit: a Shift-click for five and an Alt-click for the most buy one between them. Opening the outfitter
        -- again sells another. The picture has two owned, which show no number. The pilot doesn't keep them.
        local explored, before = {}, pilot.credits
        for id in pairs(pilot.explored) do explored[id] = true end
        act(c, "select", 165)
        act(c, "buy", OutfitRules.clickQuantity(true, false))
        view = c.view()
        assert(pilot.outfits[165] == 1 and pilot.credits == before - 2500 and view.lastMoved == 1)
        assert(view.message == "You've already bought a map here." and view.buy.alpha < 1, tostring(view.message))
        view.forceAlt = true
        act(c, "buy")
        view.forceAlt = false
        assert(pilot.outfits[165] == 1 and view.lastMoved == 0)
        act(c, "leave")
        c.open()
        act(c, "select", 165)
        assert(not c.view().buyRefusal, tostring(c.view().buyRefusal))
        act(c, "buy")
        assert(pilot.outfits[165] == 2 and pilot.credits == before - 5000)
        pilot.outfits[165], pilot.credits = nil, before
        for id in pairs(pilot.explored) do if not explored[id] then pilot.explored[id] = nil end end
        c.save()
        assert(saved(c) == assert(PilotSave.encode(pilot)), "The pilot wasn't saved")
        pilot.outfits[165] = 2
        act(c, "select", 165)
        pilot.outfits[165] = nil
        print("OUTFIT_MAP_LIMIT_OK")
        itemClick(c, "capture", items.leave)
    elseif live.step == 5 and not view then
        assert(c.port.view().object.id == earthId)
        local prior = saved(c)
        c.port.action("launch")
        land(c, earthId)
        assertUnchanged(prior, saved(c))
        assert(saved(c) == assert(PilotSave.encode(pilot)))
        local decoded = assert(c.decode(saved(c)))
        assert(decoded.outfits[183] == 1 and decoded.outfits[153] == 1)
        print("OUTFIT_LANDING_SAVE_OK")
        return "done"
    end
end
