-- The input driver owns every key and click. This check observes play and stages only landing approaches.
M3Career = {}
M3Career.__index = M3Career

function M3Career.new(directory)
    return setmetatable({ directory = directory, number = 0, name = "meridian", fuelSpent = 0 }, M3Career)
end

function M3Career:send(phase, command, capture)
    self.number = self.number + 1
    local path = string.format("%s/state-%d.txt", self.directory, self.number)
    assert(MissionTracker.writeSaveText(path, string.format("EVO-M3\nphase %s\nscale %g\n%s\n%s\n",
        phase, Kestrel.scaleFactor(), command, capture or "")))
end

function M3Career:dialog(view)
    if self.number == 0 then
        assert(not view.message, view.message)
        self:send("type-name", "type " .. self.name)
    elseif self.number == 1 and view.name == self.name then
        self:click("create-pilot", view, view.itemFrames[1], "career-new-pilot.png")
    end
end

function M3Career:click(phase, view, frame, capture)
    self:send(phase, string.format("click %d %d", math.floor(view.left + frame.x + frame.width / 2),
        math.floor(view.top + frame.y + frame.height / 2)), capture)
end

function M3Career:button(phase, entity, capture)
    self:click(phase, { left = 0, top = 0 }, { x = entity.position.x, y = entity.position.y,
        width = entity.size.width, height = entity.size.height }, capture)
end

local function waitFor(predicate)
    while true do
        local result = predicate()
        if result then return result end
        coroutine.yield()
    end
end

local function copy(source)
    local out = {}
    for key, value in pairs(source) do out[key] = value end
    return out
end

local function shortest(c, destination)
    local origin = c.pilot.systemId
    local queue, seen = { { origin } }, { [origin] = true }
    for _, path in ipairs(queue) do
        local id = path[#path]
        if id == destination then return path end
        for _, link in ipairs(c.galaxy.systems[id].links) do
            local nextId = link.systemId
            if not seen[nextId] and Galaxy.isVisible(c.galaxy.systems[nextId], c.pilot.tracker.state) then
                seen[nextId] = true
                local nextPath = copy(path)
                nextPath[#nextPath + 1] = nextId
                queue[#queue + 1] = nextPath
            end
        end
    end
end

function M3Career:key(phase, name, capture)
    self:send(phase, "key " .. name, capture)
end

function M3Career:texts(c)
    while c.text() or c.hasTexts() do
        local view = waitFor(c.text)
        assert(not view.isOffer, "Unexpected bar offer while dismissing mission text")
        self:key("read-mission-text", "Enter")
        waitFor(function() return c.text() ~= view end)
    end
end

function M3Career:launch(c)
    if not c.port() then return end
    self:key("launch", "Enter")
    waitFor(function() return not c.port() end)
end

function M3Career:land(c, id)
    local object = assert(c.galaxy.objects[id])
    assert(c.pilot.systemId == object.fields.System and not c.port() and not c.warp())
    c.body:halt()
    c.body.position = Point(object.fields.xPos, object.fields.yPos)
    print(string.format("M3_SCAFFOLD staged landing at %s (%d)", object.name, id))
    self:key("land-" .. id, "L")
    local port = waitFor(c.port)
    assert(port.object == object, "Landed at an unexpected stellar")
    self:texts(c)
    return port
end

function M3Career:jump(c, destination)
    self:launch(c)
    local pilot, from = c.pilot, c.pilot.systemId
    local tabs = 0
    while c.route() ~= destination do
        local previous = c.route()
        self:key("cycle-destination", "Backslash")
        waitFor(function() return c.route() ~= previous end)
        tabs = tabs + 1
        assert(tabs <= #c.galaxy.systems[from].links, "Backslash never selected the destination")
    end
    assert(pilot.fuel >= Hyperspace.fuelPerJump, "Career exhausted fuel before its next jump")
    while c.jumpBlocker() do
        assert(c.jumpBlocker():find("Fly beyond", 1, true), c.jumpBlocker())
        local x, y, start = c.body.position.x, c.body.position.y, os.time()
        self:send("fly-clear-of-jump-zone", "hold Up 6000")
        waitFor(function() return not c.jumpBlocker() or os.time() - start >= 7 end)
        local position = c.body.position
        print(string.format("M3_THRUST %s from %.0f, %.0f to %.0f, %.0f", c.galaxy.systems[from].name,
            x, y, position.x, position.y))
        assert(position.x ~= x or position.y ~= y, "Up did not move the ship")
    end
    local before = pilot.days
    local elapsed = Hyperspace.travelDays(c.ship().fields.Mass, c.stats().jumpDays)
    -- Traffic keeps fighting through jumps (2026-12-14): immune for the jump, so stray fire can't end it.
    pilot.condition.immune = true
    self:key("jump-" .. destination, "J")
    waitFor(function() return pilot.systemId == destination and not c.warp() end)
    pilot.condition.immune = nil
    assert(pilot.days == before + elapsed)
    assert(c.date() == PilotCalendar.current(pilot))
    print(string.format("M3_JUMP %s to %s, +%d days, %s", c.galaxy.systems[from].name,
        c.galaxy.systems[destination].name, elapsed, c.date()))
end

local function refuelPort(c, system)
    for _, object in ipairs(system.objects) do
        if Spaceport.canLand(object) and Spaceport.services(object).refuel and not c.legal:landingRefusal(c.pilot, object) then
            return object.id
        end
    end
end

function M3Career:go(c, id)
    local object = assert(c.galaxy.objects[id])
    if c.port() and c.port().object == object then return c.port() end
    local path = assert(shortest(c, object.fields.System), "No visible route to " .. object.name)
    for index = 2, #path do
        local remainingJumps = #path - index + 1
        if c.pilot.fuel < math.min(c.stats().Fuel, remainingJumps * Hyperspace.fuelPerJump) then
            local fuel = not c.port() and refuelPort(c, c.galaxy.systems[c.pilot.systemId])
            local port = c.port() or fuel and self:land(c, fuel)
            -- WP6.27: landing no longer refuels, as in the original; Refuel Ship buys the fuel.
            if port and port.refuel and not port.refuel.hidden then
                local credits = c.pilot.credits
                self:button("refuel-" .. port.object.id, port.refuel)
                waitFor(function() return c.pilot.fuel >= c.stats().Fuel or c.pilot.credits <= 0 end)
                self.fuelSpent = self.fuelSpent + credits - c.pilot.credits
            end
        end
        self:jump(c, path[index])
    end
    self:launch(c)
    return self:land(c, id)
end

function M3Career:bar(c, missionId)
    local port = assert(c.port())
    self:button("open-bar", assert(port.bar))
    local view = waitFor(c.text)
    assert(view.offer.id == missionId, "Unexpected mission in the bar")
    local offer = view.offer
    local item = view.yes and MissionDialogs.offerItems.yes or MissionDialogs.offerItems.okay
    self:click("accept-bar-mission", view, view.itemFrames[item], "career-bar-offer.png")
    waitFor(function() return c.text() ~= view end)
    self:texts(c)
    local bar = waitFor(function() return c.kind() == "bar" and c.missionView() end)
    if not self.watchedNews then
        self:click("watch-holo-vid", bar, bar.itemFrames[MissionDialogs.barItems.news])
        local news = waitFor(function() return c.kind() == "news" and c.missionView() end)
        self:click("return-from-news", news, news.doneFrame, "career-news.png")
        waitFor(function() return c.kind() == "bar" end)
        self.watchedNews = true
    end
    self:click("leave-bar", bar, bar.itemFrames[MissionDialogs.barItems.leave])
    waitFor(function() return not c.missionView() end)
    return offer
end

function M3Career:computer(c, matches, capture)
    local port = assert(c.port())
    self:button("open-computer", assert(port.missions))
    local view = waitFor(function() return c.kind() == "select" and c.missionView() end)
    local index, offer
    for row, candidate in ipairs(view.offers) do
        if matches(candidate) then index, offer = row, candidate; break end
    end
    if offer then
        while index > view.list.scroll + view.list.visible do
            local bar = view.list.scrollFrame
            local previous = view.list.scroll
            self:click("scroll-computer", view, { x = bar.x, y = bar.y + bar.height * 0.75, width = bar.width, height = 0 })
            waitFor(function() return view.list.scroll > previous end)
        end
        self:click("select-computer-offer", view, MissionDialogs.rowFrame(view.list, index))
        waitFor(function() return view.selected == index end)
        local expected = #c.rules:active(c.pilot) + 1
        self:click("accept-computer-offer", view, view.itemFrames[MissionDialogs.selectItems.accept], capture)
        waitFor(function() return #c.rules:active(c.pilot) == expected end)
        self:texts(c)
    end
    self:click("leave-computer", view, view.itemFrames[MissionDialogs.selectItems.leave])
    waitFor(function() return not c.missionView() end)
    return offer
end

function M3Career:information(c, checkpoint)
    local function comparison(name, x, y, width, height)
        if not checkpoint then return end
        local file = self.directory .. "/compare-" .. name .. ".txt"
        assert(MissionTracker.writeSaveText(file, string.format("%d %d %d %d", x, y, width, height)))
    end
    if checkpoint then
        local port = c.port()
        local picture = port.itemFrames[Spaceport.items.picture]
        comparison("port", port.left + picture.x, port.top + picture.y, picture.width, picture.height)
    end
    self:key("open-mission-info", "I", checkpoint and "career-checkpoint-port.png")
    local missionInfo = waitFor(function() return c.kind() == "info" and c.missionView() end)
    local active = c.rules:active(c.pilot)
    assert(#missionInfo.missions == #active and missionInfo.date == c.date())
    for index, item in ipairs(active) do
        assert(missionInfo.missions[index].instanceId == item.instanceId and missionInfo.list.names[index] == item.name)
    end
    comparison("missions", missionInfo.left + 2, missionInfo.top + 2, missionInfo.width - 4, missionInfo.height - 4)
    self:click("close-mission-info", missionInfo, missionInfo.itemFrames[MissionDialogs.infoItems.done],
        checkpoint and "career-checkpoint-missions.png")
    waitFor(function() return not c.missionView() end)
    self:key("open-player-info", "P")
    local info = waitFor(function() return c.kind() == "player" and c.missionView() end)
    local data = info.itemFrames[PilotDialogs.infoItems.content]
    for _, name in ipairs({ "general", "cargo", "extras" }) do
        comparison(name, info.left + data.x, info.top + data.y, data.width, data.height)
    end
    assert(info.rows.general[2][2] == c.date() and info.shipRows[2][2] == c.ship().name)
    assert(tonumber((info.shipRows[6][2]:gsub(",", ""))) == c.pilot.credits)
    self:click("show-player-cargo", info, info.itemFrames[PilotDialogs.infoItems.cargo],
        checkpoint and "career-checkpoint-general.png")
    waitFor(function() return info.tab == "cargo" end)
    assert(info.rows.cargo[7][2] == c.pilot.missionTons .. " t")
    for index = 1, CommodityTrade.count do
        assert(info.rows.cargo[index][2] == (c.pilot.cargo[index] or 0) .. " t")
    end
    local row = CommodityTrade.count + 2
    for _, item in ipairs(active) do
        local tons = c.rules:carriedTons(c.pilot.tracker.instances[item.instanceId])
        if tons > 0 then
            row = row + 1
            assert(info.rows.cargo[row][1] == item.name and info.rows.cargo[row][2] == tons .. " t")
        end
    end
    self:click("show-player-extras", info, info.itemFrames[PilotDialogs.infoItems.extras],
        checkpoint and "career-checkpoint-cargo.png")
    waitFor(function() return info.tab == "extras" end)
    for id, count in pairs(c.pilot.outfits) do
        local name, found = c.outfits.outfits[id].name, false
        for _, item in ipairs(info.rows.extras) do if item[1] == name and item[2] == tostring(count) then found = true end end
        assert(found, "Player Info did not show " .. name)
    end
    self:click("close-player-info", info, info.doneFrame, checkpoint and "career-checkpoint-extras.png")
    waitFor(function() return not c.missionView() end)
end

function M3Career:market(c, kind, atEarth, tanks)
    local port = c.port()
    local outfit = kind == "outfitter"
    local ui, rules = Shipyard, ShipyardRules
    local button, viewGetter = port.shipyard, c.shipyard
    if outfit then ui, rules, button, viewGetter = Outfitter, OutfitRules, port.outfit, c.outfitter end
    self:button("open-" .. kind, assert(button))
    local view = waitFor(viewGetter)
    assert(not view.everything)
    local gateId = outfit and 133 or 137
    local gate = outfit and c.outfits.outfits[gateId] or c.ships.ships[gateId]
    local listed = false
    for _, item in ipairs(view.list) do if item.id == gateId then listed = true end end
    assert(listed == atEarth and rules.techOffered(port.object, gate) == atEarth)
    assert(gate.fields.MissionBit == -1)
    local function select(id)
        while not ui.cellFrame(view, id) do
            local scroll = view.grid.scroll
            assert(scroll < ItemGrid.maximumScroll(view.grid), "The catalog does not list item " .. id)
            self:click("scroll-" .. kind, view, view.itemFrames[ui.items.down])
            waitFor(function() return scroll ~= view.grid.scroll end)
        end
        if view.selected ~= id then
            self:click("browse-" .. kind, view, ui.cellFrame(view, id))
            waitFor(function() return view.selected == id end)
        end
    end
    local function leave(capture)
        self:click("leave-" .. kind, view, view.itemFrames[ui.items.leave], capture)
        waitFor(function() return not viewGetter() end)
    end
    print(string.format("M3_TECH %s at %s, tech %d vs %d/%d/%d/%d, listed %s", gate.name, port.object.name,
        gate.fields.TechLevel, port.object.fields.TechLevel, port.object.fields.SpecialTech1,
        port.object.fields.SpecialTech2, port.object.fields.SpecialTech3, tostring(listed)))
    if not atEarth then
        leave("career-mira-" .. kind .. ".png")
        return
    end
    select(gateId)
    self:send("show-tech-gated-" .. kind, "capture", "career-earth-" .. kind .. ".png")
    local previous = c.pilot.credits
    if outfit then
        local tank = c.outfits.outfits[153]
        select(tank.id)
        local count = c.pilot.outfits[tank.id] or 0
        local oldFuel = c.stats().Fuel
        for unit = 1, tanks do
            self:click("buy-outfit", view, view.itemFrames[ui.items.buy])
            waitFor(function() return (c.pilot.outfits[tank.id] or 0) == count + unit end)
            assert(c.pilot.credits == previous - tank.fields.Cost * unit)
        end
        assert(c.stats().Fuel == oldFuel + 100 * tanks)
        print(string.format("M3_OUTFIT bought %d %s for %d credits, fuel capacity %d", tanks, tank.name,
            tank.fields.Cost * tanks, c.stats().Fuel))
    else
        local hull, oldHull = c.ships.ships[174], c.ship()
        select(hull.id)
        local figures = Shipyard.figures(view)
        local addedTankValue = (c.pilot.outfits[153] or 0) * c.outfits.outfits[153].fields.Cost
        assert(figures.cost == hull.fields.Cost and figures.tradeIn == math.floor((oldHull.fields.Cost + addedTankValue) / 4))
        assert(figures.price <= previous, "Career cannot yet afford the Cargo Transporter")
        self:click("buy-ship", view, view.itemFrames[ui.items.buy], "career-shipyard-quote.png")
        -- WP6.1d: the shipyard asks for the new ship's name first. Enter keeps the one it offers.
        waitFor(c.naming)
        self:key("name-ship", "Enter")
        waitFor(function() return c.ship().id == hull.id end)
        assert(c.pilot.credits == previous - figures.price and c.pilot.shipId == hull.id)
        print(string.format("M3_SHIP bought %s list %d, trade-in %d, paid %d", hull.name, figures.cost, figures.tradeIn, figures.price))
    end
    local stage = outfit and "-ship-" .. c.ship().id or ""
    leave("career-bought-" .. kind .. stage .. ".png")
end

function M3Career:complete(c, offer)
    local pilot = c.pilot
    local instance
    for _, item in ipairs(c.rules:active(pilot)) do
        if item.id == offer.id then instance = item; break end
    end
    assert(instance, "Accepted mission is missing from tracker")
    if instance.details.travelId then self:go(c, instance.details.travelId) end
    local credits, legal, fuelSpent = pilot.credits, copy(pilot.legal), self.fuelSpent
    self:go(c, instance.details.destinationId)
    assert(pilot.tracker:status(instance.instanceId) == "completed", "Mission did not complete")
    local fields = offer.mission.fields
    assert(pilot.credits == credits + fields.PayVal - (self.fuelSpent - fuelSpent), "Incorrect mission payment")
    if fields.CompGovt >= 0 then
        for id, system in pairs(c.galaxy.systems) do
            if system.fields.Govt == 128 + fields.CompGovt then
                assert(c.legal:record(pilot, id) == c.legal:record({ legal = legal }, id) + fields.CompReward,
                    "Incorrect mission legal reward")
            end
        end
    end
    for _, operand in ipairs({ fields.CompBitSet, fields.CompBitSet2, fields.CompBitSet3, fields.CompBitSet4 }) do
        if operand >= 0 then assert(pilot.tracker:isSet(operand < 512 and operand or operand - 1000) == (operand < 512)) end
    end
    print(string.format("M3_MISSION %d %s to %s, payment %d, government %d reward %d, completion bit %d", offer.id,
        offer.name, c.port().object.name, fields.PayVal, fields.CompGovt, fields.CompReward, fields.CompBitSet))
end

function M3Career:exchange(c, action, commodities, capture)
    local port = assert(c.port())
    self:button("open-exchange", assert(port.exchange))
    local view = waitFor(c.exchange)
    local items = CommodityExchange.items
    local prices = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", 4004))
    assert(prices:readShort() == 6)
    local raw = Resource.Reader(Resource.Descriptor.typedIdentified("spöb", port.object.id))
    for _ = 1, 6 do raw:readByte() end
    local nibbles = {}
    for index = 1, 3 do
        local byte = raw:readByte()
        nibbles[index * 2 - 1], nibbles[index * 2] = bit.rshift(byte, 4), bit.band(byte, 15)
    end
    assert(bit.band(raw:readByte(), 2) ~= 0)
    local rates, status = { [1] = 80, [2] = 100, [4] = 125 }, { [1] = "Low", [2] = "Med", [4] = "High" }
    local rowByCommodity, nextRow = {}, 1
    for commodity, level in ipairs(nibbles) do
        local base = assert(tonumber(prices:readPStr()))
        if level ~= 0 then
            local row = assert(view.rows[nextRow])
            local delta = 0
            for eventId, event in pairs(c.pilot.activePriceEvents) do
                if event.stellarId == port.object.id and event.endDay > c.pilot.days then
                    local fields = c.trade.events[eventId].fields
                    if fields.Commodity == commodity - 1 then delta = delta + fields.PriceDelta end
                end
            end
            local expected = math.max(1, math.floor(base * assert(rates[level]) / 100) + delta)
            assert(row.commodity == commodity and row.level == level and row.price == expected)
            assert(row.status == (delta > 0 and "Higher" or delta < 0 and "Lower" or status[level]))
            rowByCommodity[commodity] = nextRow
            nextRow = nextRow + 1
            print(string.format("M3_QUOTE %s %s base %d level %d delta %d displayed %d", port.object.name,
                c.trade.commodities[commodity].name, base, level, delta, expected))
        end
    end
    -- WP5.5: special goods follow the ordinary commodities.
    for row = nextRow, #view.rows do assert(not c.trade.commodities[view.rows[row].commodity]) end
    for _, commodity in ipairs(commodities) do
        local row = assert(rowByCommodity[commodity])
        if row ~= view.selected then
            self:click("select-commodity", view, view.itemFrames[items.firstRow + row - 1])
            waitFor(function() return view.selected == row end)
        end
        local quote = view.rows[row]
        local tons, credits = c.pilot.cargo[commodity] or 0, c.pilot.credits
        local change = action == "buy" and 10 or -10
        self:click(action .. "-commodity", view, view.itemFrames[items[action]], capture)
        capture = nil
        waitFor(function() return c.pilot.credits ~= credits end)
        assert((c.pilot.cargo[commodity] or 0) == tons + change and c.pilot.credits == credits - quote.price * change)
        print(string.format("M3_TRADE %s %d t %s at %s, credits %d to %d", action, math.abs(change),
            c.trade.commodities[commodity].name, port.object.name, credits, c.pilot.credits))
    end
    self:click("leave-exchange", view, view.itemFrames[items.leave])
    waitFor(function() return not c.exchange() end)
    return nibbles
end

function M3Career:tradeRoute(c)
    self:go(c, 129)
    assert(self:exchange(c, "buy", { 1 }, "career-exchange-centauri.png")[1] == 1)
    self:go(c, 128)
    assert(self:exchange(c, "sell", { 1 }, "career-exchange-earth.png")[1] == 4)
    for _, commodities in ipairs({ { 2, 3 }, { 4, 5 }, { 6 } }) do
        self:go(c, 128)
        self:exchange(c, "buy", commodities)
        self:go(c, 145)
        self:exchange(c, "sell", commodities)
    end
end

-- A visible jump path from the pilot's system to a landable port at its system's centre, within the given jumps.
function M3Career:centredPath(c, id, jumps)
    local object = id and c.galaxy.objects[id]
    if not object or object.fields.xPos ~= 0 or object.fields.yPos ~= 0 or not Spaceport.canLand(object)
       or c.legal:landingRefusal(c.pilot, object) then return end
    local path = shortest(c, object.fields.System)
    if path and #path > 1 and #path - 1 <= jumps then return path end
end

-- The resume step reads this plan: the port, then each jump's Backslash presses, system ID and window title.
-- Backslash steps through the visible links in slot order from an empty route, which launch and arrival leave.
function M3Career:writeResumePlan(c, preferred)
    local jumps = math.floor(c.pilot.fuel / Hyperspace.fuelPerJump)
    local targetId, path = preferred, preferred and self:centredPath(c, preferred, jumps)
    if not path then
        local ids = {}
        for id in pairs(c.galaxy.objects) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local candidate = self:centredPath(c, id, jumps)
            if candidate and (not path or #candidate < #path) then targetId, path = id, candidate end
        end
    end
    assert(path, "No port at a system centre within fuel range for the resumed flight")
    local lines = { "EVO-M3-RESUME", "port " .. targetId }
    local elapsed = Hyperspace.travelDays(c.ship().fields.Mass, c.stats().jumpDays)
    lines[#lines + 1] = "days " .. elapsed * (#path - 1)
    -- WP6.10: a ship arrives at top speed. Milliseconds to coast, then of Down to turn it round and of Up to slow it to
    -- 30 px/s, about 200 px before the centre. Braking early would let a small sideways push carry it past the port.
    local rates, rate = c.body.rates, DamageRules.framesPerSecond
    local speed = rates.speed * rate
    local turn, brake = 180 / (rates.turn * rate) + 0.3, (speed - 30) / (rates.acceleration * rate * rate)
    local coast = (Hyperspace.jump.arrivalRadius - 200 - brake * (speed + 30) / 2) / speed - turn - 0.5
    lines[#lines + 1] = string.format("brake %d %d %d", math.max(0, coast) * 1000, turn * 1000, brake * 1000)
    for index = 2, #path do
        local from, tabs = c.galaxy.systems[path[index - 1]], nil
        local visible = 0
        for _, link in ipairs(from.links) do
            local destination = c.galaxy.systems[link.systemId]
            if Galaxy.isVisible(destination, c.pilot.tracker.state) then
                visible = visible + 1
                if link.systemId == path[index] then tabs = visible; break end
            end
        end
        local system = c.galaxy.systems[path[index]]
        lines[#lines + 1] = string.format("jump %d %d %s", assert(tabs), system.id, system.name)
    end
    assert(MissionTracker.writeSaveText(self.directory .. "/resume-plan.txt", table.concat(lines, "\n") .. "\n"))
    print(string.format("M3_RESUME_PLAN %s (%d) in %s, %d jumps", c.galaxy.objects[targetId].name, targetId,
        c.galaxy.systems[path[#path]].name, #path - 1))
end

function M3Career:play(c)
    local pilot = c.pilot
    if os.getenv("EVO_M3_CHECKPOINT") then
        waitFor(c.port)
        return self:checkpoint(c)
    end
    assert(pilot.name == self.name and pilot.credits == 10000 and pilot.days == 0 and not pilot.portId)
    assert(assert(MissionTracker.readSaveText(c.savePath)):match("^EVO%-PILOT 6 "))
    self:land(c, 128)
    local recruitment = self:bar(c, 128)
    local passenger = assert(self:computer(c, function(offer) return offer.cargoType == 6 end,
        "career-computer-passenger.png"), "Earth has no passenger offer on this visit")
    self:information(c)
    self:complete(c, recruitment)
    self:complete(c, passenger)
    local cargo
    for _, id in ipairs({ c.port().object.id, 128, 129, 145 }) do
        self:go(c, id)
        cargo = self:computer(c, function(offer) return offer.id >= 129 and offer.id <= 132 end,
            "career-computer-cargo.png")
        if cargo then break end
    end
    assert(cargo, "No computer cargo offer during the UE port visits")
    self:information(c)
    self:complete(c, cargo)
    self:tradeRoute(c)
    -- The three starter jobs cannot cover an Earth hull. The original Miranu diplomatic job pays the difference.
    self:go(c, 128)
    self:market(c, "outfitter", true, 2)
    self:go(c, 235)
    self:market(c, "outfitter", false)
    self:market(c, "shipyard", false)
    self:complete(c, self:bar(c, 206))
    self:go(c, 128)
    -- This career's budget is from when landing refuelled for nothing, so it gets back what its fuel has cost.
    print(string.format("M3_SCAFFOLD returned %d credits spent on fuel", self.fuelSpent))
    pilot.credits = pilot.credits + self.fuelSpent
    self:market(c, "shipyard", true)
    self:market(c, "outfitter", true, 1)
    self:exchange(c, "buy", { 1 })
    -- The resumed session flies without scaffolding: a jump arrives facing the system centre, so one thrust
    -- pulse reaches a port at (0, 0). Prefer a passenger job to such a port so the relaunch completes it.
    local jumps = math.floor(c.pilot.fuel / Hyperspace.fuelPerJump)
    local passengerToResume = self:computer(c, function(offer)
        return offer.cargoType == 6 and offer.mission.fields.ReturnStel == -1
            and self:centredPath(c, offer.travelId, jumps) ~= nil
    end)
    if not passengerToResume then
        self:computer(c, function(offer) return offer.cargoType == 6 end)
    end
    self:go(c, 144)
    self:checkpoint(c, passengerToResume and passengerToResume.travelId)
end

-- The pilot is at Mars and saved. The resume step opens it again and flies on.
function M3Career:checkpoint(c, preferred)
    self:writeResumePlan(c, preferred)
    assert(c.pilot.portId == 144 and c.pilot.systemId == 128 and c.hud().hold ==
        string.format("Free hold  %d tons", CommodityTrade.freeHold(c.pilot, c.stats().Holds)))
    assert(c.hud().credits == CombatPanelRules.credits(c.pilot.credits))
    assert(c.hud().shields == string.format("Shields  %d / %d", c.pilot.shields, c.stats().Shield))
    self:information(c, true)
    print("M3_CAREER_CHECKPOINT_OK")
    self:send("close", "close")
    coroutine.yield()
end

function M3Career:tick(c)
    if not self.thread then self.thread = coroutine.create(function() self:play(c) end) end
    if coroutine.status(self.thread) == "dead" then return end
    local ok, problem = coroutine.resume(self.thread)
    if not ok then error(debug.traceback(self.thread, tostring(problem)), 0) end
end
