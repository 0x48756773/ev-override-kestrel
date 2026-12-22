CommunicationsCheck = {}

function CommunicationsCheck.new(c)
    local directory = assert(os.getenv("EVO_COMMUNICATIONS_STATE"))
    local traffic, pilot, body = c.traffic, c.pilot, c.body
    local comms, sequence = traffic.comms, 0
    local function request(phase, x, y, key)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n"):format(sequence, phase, Kestrel.scaleFactor(),
            math.floor(x or 0), math.floor(y or 0), key and "key " .. key or "clicks 1"))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function item(phase, index)
        local view = assert(comms.view)
        local f = view.itemFrames[index]
        request(phase, view.left + f.x + f.width / 2, view.top + f.y + f.height / 2)
    end
    local function waitFor(predicate)
        while not predicate() do coroutine.yield() end
    end
    local function clearTraffic()
        traffic.pending = {}
        for i = #traffic.ships, 1, -1 do traffic:remove(traffic.ships[i], false) end
        traffic.panel.target = nil
    end
    local function spawn(id, customs)
        local ship = { shipId = id, class = traffic.rules.data.ships[id], govt = -1, aiType = customs and 4 or 2 }
        traffic:spawn({ ship }, body.position, false)
        ship.body:halt()
        ship.body.position = Point(body.position.x + (customs and 120 or 240), body.position.y)
        return ship
    end
    local steps = coroutine.create(function()
        if c.port() then c.launch() end
        clearTraffic()
        local earth = assert(c.galaxy.objects[128])
        local hail = Preferences.keyName("hail")
        assert(hail == "Y", "Unexpected classic hail binding " .. tostring(hail))
        c.select(earth)
        c.legal:setRecord(pilot, pilot.systemId, 0)
        request("hail-earth", nil, nil, hail)
        waitFor(function() return comms.session and comms.session.stellar == earth end)
        assert(comms.session.text:find("Earth", 1, true))
        item("request-earth", 2)
        waitFor(function() return not comms.session.text:find("Earth", 1, true) end)
        assert(not comms.session.payment)
        item("earth-answer", 1)
        waitFor(function() return not comms.view end)
        print("COMMS_EARTH_LIVE_OK")

        -- Earth is a stock government 0x4000 port, with a MinCoolness of -1.
        local record = earth.fields.MinCoolness - 1
        c.legal:setRecord(pilot, pilot.systemId, record)
        pilot.credits, comms.stellarRoll = 50000, 99
        body:halt()
        body.position = Point(earth.fields.xPos, earth.fields.yPos)
        assert(comms:landingRefusal(earth))
        request("hail-refused", nil, nil, hail)
        waitFor(function() return comms.view end)
        item("stellar-refused", 2)
        waitFor(function() return comms.session.payment end)
        local price = comms.session.payment.price
        item("stellar-payment", 1)
        waitFor(function() return not comms.view end)
        assert(pilot.credits == 50000 - price and c.legal:record(pilot, pilot.systemId) == record)
        assert(not comms:landingRefusal(earth) and comms.noticeText:find("cleared to land", 1, true))
        request("stellar-clearance", nil, nil, "L")
        waitFor(c.port)
        assert(c.port().object == earth)
        print("COMMS_STELLAR_BRIBE_LIVE_OK", price)

        request("stellar-landed", nil, nil, "Enter")
        waitFor(function() return not c.port() end)
        clearTraffic()
        local hostile = spawn(129)
        hostile.controller = function() end -- Hold the fixture while the driver operates the dialog.
        hostile.ai.goal, hostile.ai.target = 4, 0
        traffic.panel.target = hostile
        local balance = pilot.credits
        request("hail-ship", nil, nil, hail)
        waitFor(function() return comms.session and comms.session.ship == hostile end)
        assert(comms.session.state.hostile)
        item("hostile-greet", 3)
        local greeting = comms.session.text
        waitFor(function() return comms.session.text ~= greeting end)
        item("hostile-reply", 2)
        waitFor(function() return comms.session.payment end)
        price = comms.session.payment.price
        item("hostile-payment", 1)
        waitFor(function() return not comms.session.payment end)
        assert(hostile.ai.goal == 2 and hostile.ai.jump == 1 and hostile.ai.target == -1 and hostile.ai.ai == 1)
        assert(pilot.credits == balance - price and c.legal:record(pilot, pilot.systemId) == record)
        item("hostile-paid", 1)
        waitFor(function() return not comms.view end)
        print("COMMS_SHIP_BRIBE_LIVE_OK", price)

        clearTraffic()
        pilot.fuel = 99
        local trader = spawn(129)
        trader.controller = function() end
        trader.body.position = Point(body.position.x + 120, body.position.y)
        traffic.panel.target = trader
        request("hail-fuel", nil, nil, hail)
        waitFor(function() return comms.session and comms.session.ship == trader end)
        item("fuel-request", 2)
        waitFor(function() return comms.session.payment end)
        assert(comms.session.payment.action == "fuel")
        item("fuel-payment", 1)
        waitFor(function() return not comms.session.payment end)
        item("fuel-close", 1)
        waitFor(function() return not comms.view end)
        trader.controller = nil
        waitFor(function() return comms.noticeText and comms.noticeText:find("Fuel transfer complete", 1, true) end)
        assert(pilot.fuel == 100)
        request("fuel-transfer", nil, nil, "Escape")
        -- Keep the fuel notice visible long enough for the window capture.
        for _ = 1, 90 do coroutine.yield() end
        print("COMMS_FUEL_LIVE_OK", pilot.fuel)

        clearTraffic()
        -- The registration-only marker is synthesized by the original executable.
        local scanner = spawn(128, true)
        scanner.ai.person = 511
        scanner.ai.goal, scanner.ai.target = 7, 0
        waitFor(function() return comms.noticeText and comms.noticeText:find("Hector", 1, true) end)
        assert(scanner.ai.scanned == 0)
        request("customs-message", nil, nil, "Escape")
        for _ = 1, 120 do coroutine.yield() end
        print("COMMS_SCAN_LIVE_OK", comms.noticeText or "")

        -- WP6.17: the hail replies, refusals and the customs scan above all reached the session's message log;
        -- the log view draws them, and a caption lands in the log and under the message on the status line.
        local logged, sawScan = MessageLog.session:entries(), false
        for _, entry in ipairs(logged) do sawScan = sawScan or (entry.kind == "message" and entry.text:find("Hector", 1, true)) end
        assert(#logged >= 2 and sawScan, "the message log missed the status-line messages: " .. #logged)
        local options = comms.options
        local view = MessageLog.openView({ width = options.flightWidth, height = options.height, log = MessageLog.session,
            onToggleCaptions = function() end })
        assert(not view.update({ up = true }) and view.update({ close = true }) and view.visible > 5)
        local before = MessageLog.session.count
        comms:showNotice("Caption check", 120)
        comms:caption("Roger that.")
        assert(MessageLog.session.count == before + 2 and comms.noticeText == "Caption check\nRoger that.")
        local last = MessageLog.session:entries()
        assert(last[#last].kind == "caption" and last[#last - 1].text == "Caption check")
        comms:clearNotice()
        print("COMMS_MESSAGE_LOG_LIVE_OK", #logged)

        local function spawnPerson(id)
            local person = assert(traffic.rules.data.persons[id])
            local fields = person.fields
            local ship = { person = person, shipId = fields.ShipType, class = traffic.rules.data.ships[fields.ShipType],
                govt = fields.Govt, aiType = fields.AIType, controller = function() end }
            traffic:spawn({ ship }, body.position, false)
            ship.body:halt()
            ship.body.position = Point(body.position.x + 80, body.position.y)
            return ship
        end
        local function offerAnswer(phase, kind)
            local view = assert(c.text())
            local f = view.itemFrames[MissionDialogs.offerItems[kind]]
            request(phase, view.left + f.x + f.width / 2, view.top + f.y + f.height / 2)
        end
        local function finishTexts(nextPhase)
            waitFor(function() return c.text() or not comms.personOfferOpen end)
            if c.text() then
                request(nextPhase, nil, nil, "Enter")
                waitFor(function() return not comms.personOfferOpen end)
            else
                request(nextPhase, nil, nil, "Escape")
            end
        end
        clearTraffic()
        comms:clearNotice()
        assert(pilot.tracker:applyBits({ 101 }))
        pilot.missionRolls[258] = true
        local courier = spawnPerson(185)
        -- Keep the stock person, quote and offer; make just the 1-in-140 hail roll deterministic.
        local random = comms.random
        comms.random = function(n) return n == 140 and 0 or random(n) end
        waitFor(function() return courier.personHailed end)
        assert(comms.noticeText and comms.noticeEnd > comms.frame)
        request("person-broadcast", nil, nil, "Escape")
        for _ = 1, 60 do coroutine.yield() end
        comms.random = random
        print("COMMS_PERSON_HAIL_LIVE_OK", comms.noticeText)
        traffic.panel.target = courier
        request("hail-linked", nil, nil, hail)
        waitFor(function() return c.text() and c.text().isOffer end)
        assert(c.text().offer.id == 258 and not comms.view and traffic.paused)
        offerAnswer("hail-linked-offer", "yes")
        waitFor(function() return not c.text() or not c.text().isOffer end)
        finishTexts("hail-linked-brief")
        local delivery = pilot.tracker.instances[1]
        assert(delivery and delivery.mission == 258 and delivery.details.offerShipName == courier.person.name)
        assert(not traffic.paused)
        print("COMMS_LINKED_HAIL_LIVE_OK", delivery.mission)

        clearTraffic()
        local derelict = spawnPerson(184)
        pilot.missionRolls[257] = true
        derelict.body.position = body.position
        derelict.body.rotation, body.rotation = Angle(270), Angle(270)
        body:halt()
        DamageRules.setPool(derelict.condition, -math.max(1, math.floor(derelict.condition.maxArmor * 0.8)))
        assert(derelict.condition.disabled)
        traffic.panel.target = derelict
        request("board-linked", nil, nil, Preferences.keyName("board"))
        waitFor(function() return c.text() and c.text().isOffer end)
        assert(c.text().offer.id == 257 and derelict.boarded and not traffic.boarding.view)
        offerAnswer("board-linked-offer", "yes")
        waitFor(function() return not c.text() or not c.text().isOffer end)
        finishTexts("board-linked-brief")
        local passengers = pilot.tracker.instances[2]
        assert(passengers and passengers.mission == 257 and passengers.details.cargoProgress == 5)
        print("COMMS_LINKED_BOARD_LIVE_OK", passengers.mission)

        clearTraffic()
        local helian = spawnPerson(172)
        pilot.missionRolls[255] = true
        traffic.panel.target = helian
        request("hail-linked-escort", nil, nil, hail)
        waitFor(function() return c.text() and c.text().isOffer end)
        assert(c.text().offer.id == 255)
        offerAnswer("hail-linked-escort-offer", "yes")
        waitFor(function() return not c.text() or not c.text().isOffer end)
        finishTexts("hail-linked-escort-brief")
        -- The combat panel clears its target when the replacement becomes a player-owned escort.
        local escorted
        for _, ship in ipairs(traffic.ships) do if ship.mission == 3 then escorted = ship; break end end
        assert(helian.removed and escorted and escorted ~= helian and escorted.playerEscort)
        local missionSlot = traffic.ai.w.missions[escorted.ai.mission]
        assert(missionSlot.active and missionSlot.shipGoal == 3 and missionSlot.behaviour == 11)
        local escortId = escorted.escortId
        local roster = assert(c.savedPilot()).escorts
        assert(roster[escortId].instanceId == 3 and roster[escortId].shipId == escorted.shipId)
        assert(comms.options.missions:abort(pilot, 3))
        assert(not pilot.escorts[escortId])
        waitFor(function() return not escorted.mission end)
        assert(not escorted.playerEscort and escorted.ai.mission == -1 and escorted.ai.leader == -1)
        print("COMMS_LINKED_ESCORT_LIVE_OK", escorted.shipId)

        clearTraffic()
        c.select(earth)
        pilot.kills = 12799
        request("hail-tribute-weak", nil, nil, hail)
        waitFor(function() return comms.view end)
        item("demand-tribute-weak", 3)
        waitFor(function() return comms.session.demanded end)
        assert(traffic:defenderCount(earth.id) == 0 and comms:landingRefusal(earth))
        item("tribute-weak", 1)
        waitFor(function() return not comms.view end)

        -- Earth has an encoded 210-ship reserve with three per wave. Start near the end of the campaign.
        pilot.kills, comms:reserve(earth).remaining = 12800, 4
        request("hail-tribute-fleet", nil, nil, hail)
        waitFor(function() return comms.view end)
        item("demand-tribute-fleet", 3)
        waitFor(function() return traffic:defenderCount(earth.id) == 3 end)
        assert(pilot.tribute[earth.id].remaining == 1)
        item("tribute-fleet", 1)
        waitFor(function() return not comms.view end)
        for _, defender in ipairs(traffic.ships) do
            assert(defender.ai.target == 0 and defender.ai.defender == earth.id - 128)
            defender.controller = function() end
        end
        traffic:remove(traffic.ships[1], true)
        waitFor(function() return traffic:defenderCount(earth.id) == 3 and pilot.tribute[earth.id].remaining == 0 end)
        clearTraffic()

        request("hail-tribute-surrender", nil, nil, hail)
        waitFor(function() return comms.view end)
        request("demand-tribute-surrender", nil, nil, "T")
        waitFor(function() return CommunicationsRules.dominated(pilot, earth) end)
        assert(not comms:landingRefusal(earth))
        item("tribute-surrender", 1)
        waitFor(function() return not comms.view end)
        local credits = pilot.credits
        c.advanceDay()
        assert(pilot.credits - credits == earth.fields.TechLevel * 1000 and pilot.tribute[earth.id].days == 1)
        local saved = assert(c.savedPilot())
        assert(saved.tribute[earth.id].days == 1 and saved.credits == pilot.credits)
        request("hail-tribute-release", nil, nil, hail)
        waitFor(function() return comms.view end)
        request("release-tribute", nil, nil, "R")
        waitFor(function() return not pilot.tribute[earth.id] end)
        assert(comms:landingRefusal(earth) and not assert(c.savedPilot()).tribute[earth.id])
        item("tribute-released", 1)
        waitFor(function() return not comms.view end)
        print("COMMS_TRIBUTE_LIVE_OK", pilot.credits - credits)
    end)
    return function()
        local ok, problem = coroutine.resume(steps)
        assert(ok, problem)
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
