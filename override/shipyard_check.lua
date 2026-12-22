-- WP3.3 shipyard checks: raw-data sweeps, the Earth shipyard through the real window, the info dialog by
-- button and double-click, refusals, every ship under the debug offer, and the landing save. "restore"
-- checks a fresh player against the slot.
local earthId, marsId = 128, 144
local fixtureCredits = 200000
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
    for _, entry in ipairs(list) do ids[#ids + 1] = entry.id end
    return table.concat(ids, " ")
end

local function sameOutfits(a, b)
    for id, count in pairs(a) do if b[id] ~= count then return false end end
    for id, count in pairs(b) do if a[id] ~= count then return false end end
    return true
end

local function near(value, expected, label)
    assert(math.abs(value - expected) < 0.001, string.format("%s is %s, expected %s", label, value, expected))
end

local function stringCount(id)
    local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", id))
    return reader.isValid and reader:readShort() or 0
end

-- Read the offer rules straight from the resource bytes, independent of the record layouts.
local function checkStatic(c)
    local rules = c.ships
    local records = Resource.Descriptor.typed("shïp"):matchingResources()
    local raw, bits = {}, {}
    for index = 1, records.count do
        local reader = Resource.Reader(records:at(index))
        for _ = 1, 23 do reader:readSignedShort() end
        local tech = reader:readSignedShort()
        local cost = reader:readLong()
        for _ = 1, 9 do reader:readSignedShort() end
        local missionBit = reader:readSignedShort()
        raw[#raw + 1] = { id = reader.id, tech = tech, cost = cost, missionBit = missionBit }
        if missionBit ~= -1 then bits[missionBit] = true end
        assert(rules.ships[reader.id].fields.Cost == cost and rules.ships[reader.id].fields.TechLevel == tech)
    end
    table.sort(raw, function(a, b) return a.id < b.id end)
    local sellable, never = 0, 0
    for _, record in ipairs(raw) do
        if record.tech == ShipyardRules.unavailableTech then never = never + 1 else sellable = sellable + 1 end
    end
    assert(#raw == 48 and sellable == 30 and never == 18, "Expected 30 sellable and 18 unsold ships")
    local gatingBits = {}
    for bitIndex in pairs(bits) do gatingBits[#gatingBits + 1] = bitIndex end
    table.sort(gatingBits)
    assert(#gatingBits == 12 and table.concat(gatingBits, " ") == "0 1 2 3 4 6 9 11 15 134 140 148")
    local states = { MissionState.new() }
    for _, bitIndex in ipairs(gatingBits) do
        local state = MissionState.new()
        assert(state:apply({ bitIndex }))
        states[#states + 1] = state
    end

    local spobs = Resource.Descriptor.typed("spöb"):matchingResources()
    local yards, offers, comparisons, offeredSomewhere = 0, 0, 0, {}
    for index = 1, spobs.count do
        local reader = Resource.Reader(spobs:at(index))
        for _ = 1, 3 do reader:readSignedShort() end
        local flags = reader:readLong()
        reader:readSignedShort()
        local tech = reader:readSignedShort()
        local special = { reader:readSignedShort(), reader:readSignedShort(), reader:readSignedShort() }
        local planet = c.galaxy.objects[reader.id]
        local hasYard = bit.band(flags, 8) ~= 0
        assert(Spaceport.services(planet).shipyard == hasYard, "Wrong shipyard flag at " .. planet.name)
        if hasYard then yards = yards + 1 end
        for stateIndex, state in ipairs(states) do
            local expected = {}
            if hasYard then
                for _, record in ipairs(raw) do
                    local techOk = record.tech <= tech or record.tech == special[1] or record.tech == special[2]
                        or record.tech == special[3]
                    local m = record.missionBit
                    if techOk and (m == -1 or state:isSet(m)) then
                        expected[#expected + 1] = record.id
                        offeredSomewhere[record.id] = true
                    end
                end
            end
            local actual = idList(rules:offered(planet, state))
            assert(actual == table.concat(expected, " "),
                string.format("Wrong offer at %s with state %d: %s", planet.name, stateIndex, actual))
            if stateIndex == 1 then offers = offers + #expected end
            comparisons = comparisons + 1
        end
    end
    for _, record in ipairs(raw) do
        assert((record.tech ~= ShipyardRules.unavailableTech) == (offeredSomewhere[record.id] == true),
            "Ship " .. record.id .. " is offered contrary to its tech level")
    end
    assert(spobs.count == 277 and yards == 40)
    print(string.format("SHIPYARD_STATIC_OK (277 stellar objects, 40 shipyards, %d default offers, 12 gating bits, "
        .. "%d port and state comparisons; 30 ships sold somewhere, 18 never)", offers, comparisons))

    local pictures, descriptions, sprites = 0, 0, 0
    for _, id in ipairs(rules.ids) do
        local ship = rules.ships[id]
        local picture = Resource.Descriptor.typedIdentified("PICT", ShipyardRules.pictureId(id)):valid()
        local _, described = Shipyard.description(ship)
        local sold = ship.fields.TechLevel ~= ShipyardRules.unavailableTech
        assert(picture == sold and described == sold, "Picture or description does not match sale for ship " .. id)
        if picture then pictures = pictures + 1 end
        if described then descriptions = descriptions + 1 end
        assert(SpriteIndex.load(id), "No sprite for ship " .. id)
        sprites = sprites + 1
    end
    local sheet = Legacy.Macintosh.Picture(Resource.Descriptor.typedIdentified("PICT", ShipyardRules.iconSheet))
    sheet:layoutSprites(Size(32, 32))
    assert(pictures == 30 and descriptions == 30 and sprites == 48 and sheet.spriteCount == 48)
    assert(stringCount(5001) == 47 and stringCount(5002) == 47 and stringCount(5006) == 47)
    local pod = rules.ships[191]
    assert(pod.shortName == pod.name and pod.longName == pod.name and pod.code == pod.name, "Escape Pod fallbacks")
    assert(rules.ships[174].shortName == "Transporter" and rules.ships[128].longName:find("S%-685"))
    print("SHIPYARD_DATA_OK (30 pictures, 30 descriptions, 48 icons, 48 sprites, 47 names in STR# 5001/5002/5006; "
        .. "ship 191 falls back to its resource name)")

    -- The stock-loadout trade-in of every ship, and the upgrades and kept outfits on a Shuttle.
    for _, id in ipairs(rules.ids) do
        local ship = rules.ships[id]
        local pilot = { outfits = OutfitRules.stockLoadout(c.rules, ship) }
        assert(rules:tradeIn(pilot, ship) == math.floor(ship.fields.Cost * 25 / 100), "Trade-in of ship " .. id)
    end
    local shuttle = rules.ships[128]
    local pilot = { outfits = { [128] = 1, [153] = 1 } }
    assert(rules:tradeIn(pilot, shuttle) == 2875)
    pilot.outfits[255], pilot.outfits[254] = 1, 1
    assert(rules:tradeIn(pilot, shuttle) == 2875, "Kept outfits should not count")
    pilot.outfits[128] = nil
    assert(rules:tradeIn(pilot, shuttle) == 2875 - 1000)
    print("SHIPYARD_TRADE_IN_OK (48 stock trade-ins at 25% of Cost; upgrades, sold stock and kept outfits)")
end

local function land(c, id)
    local planet = c.galaxy.objects[id]
    c.port.relocate(c.galaxy.systems[planet.fields.System], Point(0, 0), Angle(0))
    c.body:halt()
    c.body.position = Point(planet.fields.xPos, planet.fields.yPos)
    c.port.choose(planet)
    c.port.land(false)
    c.port.land(true)
    local port = assert(c.port.view(), "Shipyard fixture could not land")
    assert(port.object.id == id)
    return port
end

local function act(c, name, value)
    c.view().request(name, value)
    c.update()
end

-- The player's ship, sprite, flight body, HUD and travel days all follow the ship record.
local function checkShipInUse(c, shipId)
    local pilot = c.pilot
    local record, sprite, entity = c.current()
    local fields = c.ships.ships[shipId].fields
    local stats = c.stats()
    assert(pilot.shipId == shipId and record.id == shipId and sprite.id == shipId, "The ship in use is not " .. shipId)
    assert(entity.size.width == sprite.frameWidth and entity.size.height == sprite.frameHeight)
    assert(stats.shipId == shipId and stats.Shield == fields.Shield
        and stats.Holds == math.abs(fields.Holds))
    local steps = DamageRules.framesPerSecond
    near(c.body.maximumSpeed, stats.Speed / 100 * steps * (pilot.strict and 1 or 1.5), "speed")
    near(c.body.acceleration, stats.Accel / 5000 * steps ^ 2, "acceleration")
    near(c.body.rotationSpeed.value, stats.Maneuver * steps, "turn rate")
    assert(c.travelDays() == Hyperspace.travelDays(fields.Mass, stats.jumpDays))
    c.panel()
    assert(c.readouts.shields.text == string.format("Shields  %d / %d", pilot.shields, stats.Shield), c.readouts.shields.text)
    assert(c.readouts.hold.text == string.format("Free hold  %d tons", CommodityTrade.freeHold(pilot, stats.Holds)))
    return stats
end

-- Every one of the 48 ships bought through the dialog's actions, by a fixture pilot carrying two outfits
-- that stay with the pilot on a trade (both weigh nothing and take no gun or turret slot).
local function checkEverything(c)
    local pilot = c.newPilot()
    pilot.credits = 1000000000
    pilot.outfits[255], pilot.outfits[254] = 1, 1
    local view = c.open(true, pilot, c.ships.ships[128])
    assert(#view.list == 48, "The debug offer should list every ship")
    local refunds = 0
    for _, id in ipairs(c.ships.ids) do
        local ship = c.ships.ships[id]
        local credits, previous = pilot.credits, view.ship
        local price = ship.fields.Cost - c.ships:tradeIn(pilot, previous)
        act(c, "select", id)
        assert(view.figures.price == price, "Displayed price of ship " .. id)
        act(c, "buy")
        assert(view.lastPurchase == id and pilot.shipId == id and view.ship == ship,
            "Could not buy ship " .. id .. ": " .. tostring(view.message))
        assert(pilot.credits == math.min(OutfitRules.maxCredits, credits - price), "Price of ship " .. id)
        if price < 0 then refunds = refunds + 1 end
        local expected = OutfitRules.stockLoadout(c.rules, ship)
        expected[255], expected[254] = (expected[255] or 0) + 1, (expected[254] or 0) + 1
        assert(sameOutfits(pilot.outfits, expected), "Loadout of ship " .. id)
        local stats = OutfitRules.shipStats(c.rules, ship, pilot.outfits)
        assert(stats.freeMass == ship.fields.FreeMass, "Free mass of ship " .. id)
        assert(pilot.fuel == stats.Fuel and pilot.shields == stats.Shield and pilot.armor == stats.Armor)
    end
    act(c, "leave")
    assert(not c.view())
    print(string.format("SHIPYARD_ALL_OK (48 ships bought through the dialog; each loadout is the stock loadout plus "
        .. "2 kept outfits; %d trades paid the pilot)", refunds))
end

local live = { step = 0 }

local function nextClick(c, phase, x, y, clicks)
    live.step = live.step + 1
    local path = string.format("%s/state-%d.txt", c.statePath, live.step)
    local temporary = path .. ".tmp"
    local file = assert(io.open(temporary, "w"))
    file:write(string.format("seq %d\nphase %s\nscale %.4f\npoint %d %d\nclicks %d\n", live.step, phase,
        Kestrel.scaleFactor(), math.floor(x), math.floor(y), clicks or 1))
    file:close()
    assert(os.rename(temporary, path))
end

local function frameClick(c, phase, frame, clicks, origin)
    origin = origin or c.view()
    nextClick(c, phase, origin.left + frame.x + frame.width / 2, origin.top + frame.y + frame.height / 2, clicks)
end

local function itemClick(c, phase, item)
    frameClick(c, phase, c.view().itemFrames[item])
end

function checkShipyard(mode, now, c)
    local pilot, view = c.pilot, c.view()
    local items = Shipyard.items
    local freighter = c.ships.ships[129]
    if mode == "restore" then
        assert(c.port.view().object.id == earthId and pilot.credits == fixtureCredits - 147500)
        assert(sameOutfits(pilot.outfits, OutfitRules.stockLoadout(c.rules, freighter)))
        checkShipInUse(c, 129)
        assert(saved(c) == assert(PilotSave.encode(pilot)))
        c.port.action("shipyard")
        view = assert(c.view(), "The restored pilot could not open the shipyard")
        assert(view.ship.id == 129 and view.figures.tradeIn == 37500)
        print("SHIPYARD_COLD_RESTORE_OK")
        return "done"
    end
    assert(mode == "live", "Unknown EVO_SHIPYARD_CHECK mode")
    live.start = live.start or now
    assert(now - live.start < 120, "Shipyard check timed out at step " .. live.step)
    if live.step == 0 then
        checkStatic(c)
        pilot.credits = fixtureCredits
        local mars = land(c, marsId)
        assert(not mars.shipyard and not mars.services.shipyard, "Mars should not have a Visit Shipyard button")
        c.port.action("shipyard")
        assert(not c.view(), "A port without the flag opened the shipyard")
        c.port.action("launch")
        local port = land(c, earthId)
        local button = assert(port.shipyard, "Earth should have a Visit Shipyard button")
        for _, other in ipairs({ port.exchange, port.outfit }) do
            local a, b = button.position, other.position
            assert(a.x + 200 <= b.x or b.x + 200 <= a.x or a.y + 25 <= b.y or b.y + 25 <= a.y, "Buttons overlap")
        end
        checkShipInUse(c, 128)
        nextClick(c, "ready", button.position.x + button.size.width / 2, button.position.y + button.size.height / 2)
    elseif live.step == 1 and view then
        assert(view.object.name == "Earth" and view.width == 609 and view.height == 323
            and view.dialog.autoPosition == 0x280a and view.dialog.interfaceList == 1004,
            string.format("Shipyard dialog %dx%d position %x list %d", view.width, view.height,
                view.dialog.autoPosition, view.dialog.interfaceList))
        local expected = idList(c.ships:offered(c.galaxy.objects[earthId], pilot.tracker.state))
        assert(idList(view.list) == expected and expected == "128 129 137 174", "Earth lists " .. idList(view.list))
        frameClick(c, "select", assert(Shipyard.cellFrame(view, 129)))
    elseif live.step == 2 and view.selected == 129 then
        local figures = view.figures
        assert(figures.cost == 150000 and figures.tradeIn == 2500 and figures.price == 147500
            and figures.credits == fixtureCredits and not view.refusal and not view.buy.hidden,
            string.format("cost %s trade-in %s price %s credits %s refusal %s", figures.cost, figures.tradeIn,
                figures.price, figures.credits, tostring(view.refusal)))
        itemClick(c, "buy", items.buy)
    elseif live.step == 3 and c.naming() then
        -- WP6.1d: as in the original, Buy first asks for the new ship's name: "Freighter" and three digits 1-9.
        local naming = c.naming()
        assert(naming.name:match("^Freighter [1-9][1-9][1-9]$"), "Unexpected default ship name " .. naming.name)
        live.shipName = naming.name
        local ok = naming.itemFrames[1]
        nextClick(c, "name", naming.left + ok.x + ok.width / 2, naming.top + ok.y + ok.height / 2)
    elseif live.step == 4 and pilot.shipId == 129 then
        assert(pilot.customShipName == live.shipName, "The bought ship did not take its name")
        assert(pilot.credits == fixtureCredits - 147500 and view.ship == freighter)
        assert(sameOutfits(pilot.outfits, OutfitRules.stockLoadout(c.rules, freighter)))
        local stats = checkShipInUse(c, 129)
        assert(pilot.fuel == stats.Fuel and pilot.shields == stats.Shield and pilot.armor == stats.Armor)
        assert(saved(c) == assert(PilotSave.encode(pilot)), "The purchase did not update the checkpoint")
        print(string.format("SHIPYARD_DIALOG_OK (Earth lists 128 129 137 174; Freighter bought for 147,500 after a "
            .. "2,500 trade-in; speed %d, hold %d, shields %d)", stats.Speed, stats.Holds, stats.Shield))
        itemClick(c, "info", items.infoButton)
    elseif live.step == 5 and view.info then
        local info = view.info
        assert(info.shipId == 129 and info.width == 196 and info.height == 280 and info.dialog.interfaceList == 1005)
        -- WP6.20: the info compares the ship with the pilot's own (the Freighter bought above): nine stats and the
        -- price after the trade-in. Against itself nothing differs.
        local comparison = assert(info.comparison, "The info has no comparison")
        assert(#info.lines == 10 and comparison.price == view.figures.price and comparison.tradeIn == view.figures.tradeIn)
        for _, entry in ipairs(comparison.rows) do assert(entry.change == 0 and entry.better == 0, entry.label) end
        assert(info.textBottom <= info.itemFrames[Shipyard.infoItems.text].y
            + info.itemFrames[Shipyard.infoItems.text].height, "The info text overflows its item")
        frameClick(c, "done", info.itemFrames[Shipyard.infoItems.done], 1, info)
    elseif live.step == 6 and not view.info then
        frameClick(c, "double", assert(Shipyard.cellFrame(view, 137)), 2)
    elseif live.step == 7 and view.info then
        assert(view.selected == 137 and view.info.shipId == 137, "The double-click opened the wrong ship")
        local cargo
        for _, entry in ipairs(view.info.comparison.rows) do if entry.label == "Cargo space:" then cargo = entry end end
        local scout = c.ships.ships[137].fields
        local ownHold = OutfitRules.shipStats(c.ships.catalog, c.ships.ships[129], view.pilot.outfits).Holds
        assert(cargo and cargo.new == math.abs(scout.Holds) and cargo.now == ownHold
            and cargo.change == cargo.new - cargo.now and cargo.better == (cargo.change > 0 and 1 or cargo.change < 0 and -1 or 0),
            "The Scoutship's cargo against the Freighter's")
        print("SHIPYARD_COMPARE_OK")
        frameClick(c, "done", view.info.itemFrames[Shipyard.infoItems.done], 1, view.info)
    elseif live.step == 8 and not view.info then
        print("SHIPYARD_INFO_OK (DLOG 1005 opened by the Info button and by a double-click, closed by Done)")
        -- Refusals: the Scoutship costs 62,500 after the Freighter's 37,500 trade-in.
        assert(view.refusal == "You can't afford this ship!" and view.buy.hidden and view.figures.price == 62500)
        act(c, "buy")
        assert(pilot.shipId == 129 and view.message == "You can't afford this ship!")
        pilot.cargo[1] = 50
        act(c, "select", 128)
        assert(view.refusal == "Unload some cargo first.", tostring(view.refusal))
        pilot.cargo[1] = nil
        act(c, "select", 174)
        assert(not view.refusal and not view.buy.hidden)
        assert(c.ships:refusal(c.ships.ships[136], pilot, freighter, Shipyard.context(view)) == "Not available here.")
        print("SHIPYARD_REFUSALS_OK (can't afford, cargo over the new hold, not offered here)")
        act(c, "leave")
        checkEverything(c)
        checkShipInUse(c, 129)
        c.open()
        act(c, "select", 137)
        assert(c.view().selected == 137)
        itemClick(c, "capture", items.leave)
    elseif live.step == 9 and not view then
        assert(c.port.view().object.id == earthId)
        local prior = saved(c)
        c.port.action("launch")
        land(c, earthId)
        assertUnchanged(prior, saved(c))
        assert(saved(c) == assert(PilotSave.encode(pilot)))
        local decoded = assert(c.decode(saved(c)))
        assert(decoded.shipId == 129 and sameOutfits(decoded.outfits, pilot.outfits))
        checkShipInUse(c, 129)
        print("SHIPYARD_LANDING_SAVE_OK")
        return "done"
    end
end
