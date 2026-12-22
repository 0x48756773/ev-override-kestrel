local earthId, centauriId, marsId = 128, 129, 144
local expectedPrices = { 150, 288, 900, 720, 240, 384 }
local pollution = "A major pollution scare has raised the price of industrial goods."
local fixtureCredits = 10000

local function checkPlanets(trade, pilot)
    -- Read the original Pascal string entries and the six nibbles directly from
    -- the resource bytes, independent of the record layout and trade decoder.
    local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", 4004))
    assert(reader.isValid and reader:readShort() == 6)
    local prices = {}
    for commodity = 1, 6 do
        local bytes = {}
        for index = 1, reader:readByte() do bytes[index] = string.char(reader:readByte()) end
        prices[commodity] = assert(tonumber(table.concat(bytes)))
    end
    local spobs = Resource.Descriptor.typed("spöb"):matchingResources()
    local exchanges, traded = 0, 0
    local factors = { [1] = 0.8, [2] = 1, [4] = 1.25 }
    for index = 1, spobs.count do
        local raw = Resource.Reader(spobs:at(index))
        for _ = 1, 6 do raw:readByte() end
        local nibbles = {}
        for i = 1, 3 do
            local byte = raw:readByte()
            nibbles[#nibbles + 1] = bit.rshift(byte, 4)
            nibbles[#nibbles + 1] = bit.band(byte, 15)
        end
        local hasExchange = bit.band(raw:readByte(), 2) ~= 0
        local planet = trade.objects[raw.id]
        assert(Spaceport.services(planet).exchange == hasExchange, "Wrong exchange flag at " .. planet.name)
        if hasExchange then exchanges = exchanges + 1 end
        local rows = trade:quotes(planet, pilot)
        local expectedRows = 0
        for commodity, level in ipairs(nibbles) do
            local quote = trade:quote(planet, commodity, pilot)
            if hasExchange and level ~= 0 then
                expectedRows = expectedRows + 1
                local expected = math.floor(prices[commodity] * assert(factors[level]))
                assert(quote and quote.level == level and quote.price == expected
                    and rows[expectedRows].commodity == commodity and rows[expectedRows].price == expected,
                    string.format("Wrong price or row at %s, commodity %d", planet.name, commodity))
            else
                assert(not quote and level == 0, "Unexpected commodity at " .. planet.name)
            end
        end
        local special = trade:specialQuotes(planet, pilot)
        assert(#rows == expectedRows + #special, "Unexpected exchange rows at " .. planet.name)
        traded = traded + expectedRows
    end
    assert(spobs.count == 277 and exchanges == 103 and traded == 346)
    print("COMMODITY_TRADE_STATIC_OK (277 stellar objects, 103 exchanges, 618 price fields, 346 traded)")
    local records, rows = Resource.Descriptor.typed("jünk"):matchingResources(), 0
    for index = 1, records.count do
        local reader = Resource.Reader(records:at(index))
        local soldAt, boughtAt, base, flags = reader:readSignedShort(), reader:readSignedShort(),
            reader:readSignedShort(), reader:readShort()
        local good = trade.special.goods[reader.id]
        assert(good.fields.SoldAt == soldAt and good.fields.BoughtAt == boughtAt
            and good.fields.BasePrice == base and good.fields.Flags == flags)
        for _, endpoint in ipairs({ { soldAt, "buy", 8 }, { boughtAt, "sell", 7 } }) do
            local found = false
            for _, quote in ipairs(trade:specialQuotes(trade.objects[endpoint[1]], pilot)) do
                if quote.commodity == reader.id and quote.action == endpoint[2] then
                    assert(quote.exchangeRow == endpoint[3])
                    found = true
                end
            end
            assert(found, "Missing stocked special good " .. reader.id .. " at " .. endpoint[1])
            rows = rows + 1
        end
    end
    assert(records.count == 19 and rows == 38)
    print("SPECIAL_GOODS_STOCK_OK (19 records, 38 market rows)")
end

local function checkEvents(c)
    local trade, earth = c.trade, c.trade.objects[earthId]
    local total, news, gated = 0, 0, 0
    for _, event in pairs(trade.events) do
        local f = event.fields
        total = total + 1
        if f.Stellar == -2 then news = news + 1 else assert(trade:validTarget(event, f.Stellar)) end
        if f.MissionBit ~= -1 then gated = gated + 1 end
    end
    assert(total == 52 and news == 12 and gated == 34)
    local simulation = c.newPilot()
    trade.random = CommodityTrade.randomSource(56)
    trade:advanceDays(simulation, 1)
    local active = assert(simulation.activePriceEvents[168], "Seed did not force the Earth pollution scare")
    assert(active.endDay == 8 and active.stellarId == earthId)
    local quote = trade:quote(earth, 2, simulation)
    assert(quote.price == 408 and quote.status == "Higher" and quote.message == pollution)
    trade.random = function() return 0.99 end
    trade:advanceDays(simulation, 6)
    assert(trade:quote(earth, 2, simulation).price == 408 and simulation.days == 7)
    trade:advanceDays(simulation, 1)
    assert(not simulation.activePriceEvents[168] and trade:quote(earth, 2, simulation).price == 288)

    -- Original record 140 needs bit 8 and a successful roll. Original record 128
    -- has a forced bit but is news only. The underlying mission state is the real tracker.
    local missionPilot = c.newPilot()
    assert(missionPilot.tracker.state:apply({ 5 }))
    trade.random = function() return 0 end
    trade:advanceDays(missionPilot, 1)
    assert(missionPilot.activePriceEvents[128].stellarId == 0 and not missionPilot.activePriceEvents[140])
    assert(missionPilot.tracker.state:apply({ 8 }))
    trade.random = function() return 0.99 end
    trade:advanceDays(missionPilot, 1)
    assert(not missionPilot.activePriceEvents[140])
    trade.random = function() return 0 end
    trade:advanceDays(missionPilot, 1)
    assert(missionPilot.activePriceEvents[140] and missionPilot.activePriceEvents[128].endDay == 30)
    local recession = trade:quote(trade.objects[377], 2, missionPilot)
    assert(recession.status == "Lower" and recession.message == "A recession has lowered the price of industrial goods.")

    -- The shipped price events only use the set gate. Exercise both force
    -- ranges and the clear gate with the game's MissionState instance as well.
    local operands = { 8, 1008, 2008, 3008 }
    local samples = {}
    for id, operand in ipairs(operands) do
        samples[id] = { fields = {
            Stellar = earthId, Commodity = 1, PriceDelta = 1, Duration = 1,
            MissionBit = operand, Freq = (id == 2 or id == 3) and 100 or 0,
        } }
    end
    local synthetic = CommodityTrade.new(trade.commodities, samples, trade.objects, function() return 0 end)
    local bits = c.newPilot()
    synthetic:advanceDays(bits, 1)
    local occurrences = bits.activePriceEvents
    assert(not occurrences[1] and not occurrences[2] and occurrences[3] and occurrences[4])
    assert(bits.tracker.state:apply({ 8 }))
    synthetic:advanceDays(bits, 1)
    assert(occurrences[1] and occurrences[2] and not occurrences[3] and not occurrences[4])
    print("COMMODITY_TRADE_EVENTS_OK (52 records, 12 news only, 34 mission-linked)")
end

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

local function saved(c)
    return assert(MissionTracker.readSaveText(c.path))
end

local function land(c, id)
    local planet = c.trade.objects[id]
    c.body:halt()
    c.body.position = Point(planet.fields.xPos, planet.fields.yPos)
    c.port.choose(planet)
    c.port.land(false)
    c.port.land(true)
    local port = assert(c.port.view(), "Trade fixture could not land")
    assert(port.object.id == id)
    return port
end

local function action(c, name, row)
    c.view().request(name, row)
    c.updateExchange()
end

local function checkTransactions(c)
    local pilot, view = c.pilot, c.view()
    -- Earth also sells Tourists (WP5.5), in a row after the six standard ones.
    local standard = 0
    for _, row in ipairs(view.rows) do
        if row.commodity <= CommodityTrade.count then standard = standard + 1 end
    end
    assert(standard == 6 and view.object.id == earthId)
    for row, price in ipairs(expectedPrices) do
        assert(view.rows[row].commodity == row and view.rows[row].price == price)
        local previous = saved(c)
        action(c, "select", row)
        action(c, "buy")
        assert(pilot.credits == fixtureCredits - 10 * price and pilot.cargo[row] == 10)
        assert(saved(c) ~= previous and saved(c) == assert(PilotSave.encode(pilot)), "Buy did not update the checkpoint")
        action(c, "sell")
        assert(pilot.credits == fixtureCredits and not next(pilot.cargo))
        assert(saved(c) == assert(PilotSave.encode(pilot)), "Sell did not update the checkpoint")
    end
    action(c, "select", 1)
    action(c, "buy")
    action(c, "select", 2)
    action(c, "buy")
    action(c, "buy")
    assert(pilot.cargo[1] == 10 and pilot.cargo[2] == 10 and pilot.credits == 5620)
    assert(view.buy.alpha < 1 and CommodityTrade.freeHold(pilot, 20) == 0)
    action(c, "sell")
    action(c, "select", 1)
    action(c, "sell")
    pilot.credits = 901
    action(c, "select", 3)
    action(c, "buy")
    action(c, "buy")
    assert(pilot.cargo[3] == 1 and pilot.credits == 1)
    action(c, "sell")
    action(c, "sell")
    assert(not next(pilot.cargo) and pilot.credits == 901)
    pilot.credits = fixtureCredits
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

local function itemClick(c, phase, item)
    local view = c.view()
    local frame = view.itemFrames[item]
    nextClick(c, phase, view.left + frame.x + frame.width / 2, view.top + frame.y + frame.height / 2)
end

function checkCommodityTrade(mode, now, c)
    local pilot, view = c.pilot, c.view()
    local items = CommodityExchange.items
    if mode == "restore" then
        assert(c.port.view().object.id == earthId and pilot.days == 1 and pilot.credits == 5920 and pilot.cargo[2] == 10)
        assert(pilot.activePriceEvents[168].endDay == 8 and saved(c) == assert(PilotSave.encode(pilot)))
        c.port.action("exchange")
        view = assert(c.view())
        assert(view.rows[2].price == 408 and view.eventMessage == pollution)
        assert(c.readouts.hold.text == "Free hold  10 tons" and c.readouts.credits.text == "Credits  5920")
        print("COMMODITY_TRADE_COLD_RESTORE_OK")
        return "done"
    end
    assert(mode == "live", "Unknown EVO_TRADE_CHECK mode")
    live.start = live.start or now
    assert(now - live.start < 75, "Trade check timed out at step " .. live.step)
    if live.step == 0 then
        assert(c.capacity == 20, "The Shuttle should have 20 tons of hold")
        checkPlanets(c.trade, pilot)
        checkEvents(c)
        pilot.credits = fixtureCredits
        local mars = land(c, marsId)
        assert(not mars.exchange, "Mars should not have an exchange button")
        c.port.action("exchange")
        assert(not c.view(), "A port without the flag opened the exchange")
        c.port.action("launch")

        -- First Centauri trades four of the standard commodities.
        local planet = c.trade.objects[centauriId]
        c.port.relocate(c.galaxy.systems[planet.fields.System], Point(0, 0), Angle(0))
        assert(land(c, centauriId).exchange)
        c.port.action("exchange")
        -- The standard rows; a special good (WP5.5) can take the exchange's reserved rows as well.
        local rows = {}
        for _, row in ipairs(assert(c.view()).rows) do
            if row.commodity <= CommodityTrade.count then rows[#rows + 1] = row end
        end
        assert(#rows == 4 and rows[1].commodity == 1 and rows[2].commodity == 3
            and rows[3].commodity == 5 and rows[4].commodity == 6)
        action(c, "leave")
        c.port.action("launch")
        c.port.relocate(c.galaxy.systems[128], Point(0, 0), Angle(0))
        local button = assert(land(c, earthId).exchange)
        nextClick(c, "ready", button.position.x + button.size.width / 2, button.position.y + button.size.height / 2)
    elseif live.step == 1 and view then
        assert(view.object.name == "Earth" and view.width == 322 and view.height == 220
            and view.dialog.autoPosition == 0x280a and view.dialog.interfaceList == 1001)
        itemClick(c, "select", items.firstRow + 1)
    elseif live.step == 2 and view.selected == 2 then
        itemClick(c, "buy", items.buy)
    elseif live.step == 3 and pilot.cargo[2] == 10 then
        assert(pilot.credits == 7120)
        itemClick(c, "sell", items.sell)
    elseif live.step == 4 and not pilot.cargo[2] then
        assert(pilot.credits == fixtureCredits)
        checkTransactions(c)
        c.trade.random = CommodityTrade.randomSource(56)
        c.trade:advanceDays(pilot, 1)
        action(c, "select", 2)
        assert(view.rows[2].price == 408 and view.eventMessage == pollution)
        action(c, "buy")
        assert(pilot.cargo[2] == 10 and pilot.credits == 5920 and saved(c) == assert(PilotSave.encode(pilot)))
        print("COMMODITY_TRADE_DIALOG_OK")
        -- WP6.20: Alt-click buys and sells the most. The click's lot of ten is still ten (the buy above).
        local held, price = pilot.cargo[2], view.rows[2].price
        view.forceAlt = true
        action(c, "buy")
        assert(CommodityTrade.freeHold(pilot, view.capacity) == 0 or pilot.credits < price,
            "Buy Max stopped with room and credits left")
        assert(pilot.cargo[2] > held and pilot.cargo[2] == math.floor(pilot.cargo[2]) and saved(c) == assert(PilotSave.encode(pilot)))
        local most = pilot.cargo[2]
        assert(most == held + math.min(view.capacity - held, math.floor(5920 / price)), "Buy Max bought " .. most)
        action(c, "sell")
        assert(not pilot.cargo[2] and pilot.credits == 5920 + held * price, "Sell Max left cargo")
        view.forceAlt = false
        action(c, "buy")
        assert(pilot.cargo[2] == 10 and pilot.credits == 5920 and saved(c) == assert(PilotSave.encode(pilot)))
        print("COMMODITY_TRADE_MAX_OK")
        itemClick(c, "capture", items.leave)
    elseif live.step == 5 and not view then
        assert(c.port.view().object.id == earthId)
        local prior = saved(c)
        c.port.action("launch")
        land(c, earthId)
        assertUnchanged(prior, saved(c))
        assert(saved(c) == assert(PilotSave.encode(pilot)))
        print("COMMODITY_TRADE_LANDING_SAVE_OK")
        return "done"
    end
end
