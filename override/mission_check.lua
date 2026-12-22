-- WP3.5 mission checks: all 259 mïsn records against their bytes, every selector resolved, every text, cargo,
-- government, outfit, düde and name list they refer to, and every wildcard of the offerable missions expanded; then
-- Earth's bar and mission computer in the real window, Mission Info on the I key, and missions played end to end:
-- 128 UE Shipping: Recruitment (bar), 136 Ferry Passengers and 129 UE: Delivery (computer), 139 Stellar Corp:
-- Recruitment (a refusal, then pickup at Molos and return to First Centauri), a deadline failure, an abort and the
-- landing save. "restore" checks a fresh player against the slot.
local earthId, newChicagoId, molosId, firstCentauriId = 128, 151, 157, 129
local function saved(c) return assert(MissionTracker.readSaveText(c.path)) end
local function always(n) return 1 end

local function records(kind)
    local list = Resource.Descriptor.typed(kind):matchingResources()
    local out = {}
    for index = 1, list.count do out[#out + 1] = list:at(index) end
    return out
end

local function exists(kind, id)
    return Resource.Descriptor.typedIdentified(kind, id):valid()
end

-- Raw fields at their Bible offsets, read from the bytes independently of the record layouts.
local rawShorts = { AvailStel = 0, AvailBitSet = 2, AvailLoc = 4, AvailRecord = 6, AvailRating = 8, AvailRandom = 10,
                    TravelStel = 12, ReturnStel = 14, CargoType = 16, CargoQty = 18, ShipCount = 32, ShipSyst = 34,
                    CompGovt = 46, TimeLimit = 64, AvailBitClr = 70, AuxShipCount = 72, AuxShipSyst = 76,
                    Flags = 80, AvailShipType = 90 }
local textFields = { "BriefText", "QuickBrief", "LoadCargText", "DropCargText", "CompText", "FailText", "RefuseText" }

local function governmentSelector(value)
    return value >= 9999 and value <= 30127 and not (value >= 5000 and value <= 5999)
end

local function jumpDistances(galaxy, source, state)
    local distances = { [source] = 0 }
    local queue = { source }
    for _, id in ipairs(queue) do
        for _, link in ipairs(galaxy.systems[id].links) do
            local nextId = link.systemId
            if not distances[nextId] and Galaxy.isVisible(galaxy.systems[nextId], state) then
                distances[nextId] = distances[id] + 1
                queue[#queue + 1] = nextId
            end
        end
    end
    return distances
end

local function missionRouteCheck(c, raw)
    local rules, galaxy = c.rules, c.galaxy
    local trackerRules = rules:trackerRules()
    local tracker = assert(MissionTracker.new(trackerRules))
    local fresh = { tracker = tracker, legal = {}, kills = 0 }
    local freshDistances = jumpDistances(galaxy, earthId, tracker.state)
    local freshCount, conditionalCount, needsRating, heldCount, timedCount, overLimit = 0, 0, 0, 0, 0, {}
    -- These routes rely on a visibility bit earned earlier in the same story. The other required bit identifies
    -- the immediate predecessor. The state below is used only for this static projection.
    local earlierVisibility = { [242] = { 241, 151 }, [249] = { 241, 151 }, [251] = { 241, 151 },
        [253] = { 241, 151 }, [304] = { 295, 173 }, [308] = { 295, 173 } }
    local storyRoutes = 0
    local function portCandidates(selector, purpose, origin, state)
        if selector == -1 and purpose == "travel" then return { origin.id } end
        if selector == -1 and purpose == "return" then return {} end
        return rules:stellarCandidates(selector, purpose, { origin = origin, state = state })
    end
    for _, id in ipairs(rules.ids) do
        local mission = rules.missions[id]
        local f = mission.fields
        assert(raw[id][90] == -1 and bit.band(raw[id][80], 0x6000) == 0, "Unhandled ship gate on " .. id)
        local ok, reason = rules:isOfferable(mission)
        if not ok then
            heldCount = heldCount + 1
            print(string.format("M3_MISSION_LINKED %d %s", id, reason))
        else
            assert(raw[id][10] > 0 and raw[id][10] <= 100, "No chance to offer " .. id)
            local projected = MissionState.new()
            if f.AvailBitSet >= 0 and f.AvailBitSet < 512 then assert(projected:apply({ f.AvailBitSet })) end
            local earlier = earlierVisibility[id]
            if earlier then
                local source = rules.missions[earlier[1]]
                assert(source.fields.CompBitSet == earlier[2] or source.fields.CompBitSet2 == earlier[2])
                assert(projected:apply({ earlier[2] }))
            end
            assert(projected:allows(f.AvailBitSet, f.AvailBitClr), "Conflicting mission bits on " .. id)
            local fromSol = jumpDistances(galaxy, earthId, projected)
            local distances = {}
            local function jumps(from, to)
                if not distances[from] then distances[from] = jumpDistances(galaxy, from, projected) end
                return distances[from][to]
            end
            local projection = { tracker = assert(MissionTracker.new(trackerRules)), legal = {},
                kills = math.max(0, f.AvailRating) }
            projection.tracker.state = projected
            local defaultOffer, origins, shortest = false, 0, math.huge
            for _, originId in ipairs(rules:stellarCandidates(f.AvailStel, "avail", { state = projected })) do
                local origin = galaxy.objects[originId]
                local services = Spaceport.services(origin)
                local facility = f.AvailLoc == MissionRules.locations.computer and services.missions or
                    f.AvailLoc == MissionRules.locations.bar and services.bar
                local systemId = origin.fields.System
                if facility and Spaceport.canLand(origin) and fromSol[systemId] then
                    if freshDistances[systemId] and not c.legal:landingRefusal(fresh, origin) and
                       not rules:unavailable(mission, origin, fresh, f.AvailLoc) then defaultOffer = true end
                    local initial = c.legal:initialRecord(systemId)
                    local needed = math.max(initial, origin.fields.MinCoolness)
                    if f.AvailRecord > 0 then needed = math.max(needed, f.AvailRecord) end
                    if f.AvailRecord < 0 then needed = math.min(needed, f.AvailRecord) end
                    c.legal:setRecord(projection, systemId, needed)
                    if not c.legal:landingRefusal(projection, origin) and
                       not rules:unavailable(mission, origin, projection, f.AvailLoc) then
                        origins = origins + 1
                        for _, travelId in ipairs(portCandidates(f.TravelStel, "travel", origin, projected)) do
                            local travel = galaxy.objects[travelId]
                            local outbound = Spaceport.canLand(travel) and jumps(systemId, travel.fields.System)
                            if outbound then
                                if f.ReturnStel == -1 then shortest = math.min(shortest, outbound) end
                                for _, returnId in ipairs(portCandidates(f.ReturnStel, "return", origin, projected)) do
                                    local destination = galaxy.objects[returnId]
                                    local back = Spaceport.canLand(destination) and jumps(travel.fields.System, destination.fields.System)
                                    if back then shortest = math.min(shortest, outbound + back) end
                                end
                            end
                        end
                    end
                end
            end
            if shortest == math.huge then
                assert(f.ShipCount > 0 or f.AuxShipCount > 0, "No landable jump route for mïsn " .. id)
                storyRoutes = storyRoutes + 1
            end
            if defaultOffer then freshCount = freshCount + 1 else conditionalCount = conditionalCount + 1 end
            if f.AvailRating > 0 then needsRating = needsRating + 1 end
            if f.TimeLimit > 0 then
                timedCount = timedCount + 1
                if shortest < math.huge and shortest > f.TimeLimit then overLimit[#overLimit + 1] = id end
            end
            print(string.format("M3_MISSION_ROUTE %d %s %d origins, shortest %s Shuttle days (limit %d; record %d; rating %d; chance %d%%)",
                id, defaultOffer and "fresh" or "conditional", origins, shortest < math.huge and tostring(shortest) or "unresolved",
                f.TimeLimit, f.AvailRecord, f.AvailRating, f.AvailRandom))
        end
    end
    assert(freshCount + conditionalCount + heldCount == 259 and heldCount == 6)
    print(string.format("M3_MISSION_SWEEP_OK (259 records; %d fresh, %d conditional including %d needing WP4.2 kill credit; "
        .. "%d linked; %d story routes unresolved by the static projection; %d timed, %d shortest Shuttle routes over the limit [%s])",
        freshCount, conditionalCount, needsRating, heldCount, storyRoutes, timedCount, #overLimit, table.concat(overLimit, ", ")))
end

local function checkStatic(c)
    local rules = c.rules
    local count, raw = 0, {}
    for _, descriptor in ipairs(records("mïsn")) do
        local reader = Resource.Reader(descriptor)
        local bytes = {}
        for offset = 0, 94, 2 do bytes[offset] = reader:readSignedShort() end
        local mission = assert(rules.missions[descriptor.id], "Missing mïsn #" .. descriptor.id)
        for name, offset in pairs(rawShorts) do
            local value = name == "Flags" and bytes[offset] % 65536 or bytes[offset]
            assert(mission.fields[name] == value, string.format("mïsn #%d %s is %s, raw %s", descriptor.id, name,
                tostring(mission.fields[name]), tostring(value)))
        end
        local pay = bytes[28] * 65536 + (bytes[30] % 65536)
        assert(mission.fields.PayVal == pay, "mïsn #" .. descriptor.id .. " PayVal")
        raw[descriptor.id], count = bytes, count + 1
    end
    assert(count == 259 and #rules.ids == 259, "Expected 259 missions")

    -- Selectors. Stellar selectors must name at least one candidate; ship selectors relative to the mission (the
    -- initial, travel or return system, adjacent systems, following the player) count as resolved.
    local governmentCases, adjacency, relative, kinds = 0, 0, 0, {}
    local function resolve(mission, field, purpose)
        local value = mission.fields[field]
        if governmentSelector(value) then governmentCases = governmentCases + 1 end
        if value >= 5000 and value <= 5999 then adjacency = adjacency + 1 end
        local candidates
        if purpose == "ship" then
            assert(value >= -6, string.format("mïsn #%d %s %d", mission.id, field, value))
            candidates = rules:systemCandidates(value, field)
            if candidates == "relative" then relative = relative + 1; return end
        else
            local origin = c.galaxy.objects[rules:stellarCandidates(mission.fields.AvailStel, "avail")[1] or earthId]
            candidates = rules:stellarCandidates(value, purpose, { origin = origin })
        end
        assert(#candidates > 0, string.format("mïsn #%d %s %d resolves to nothing", mission.id, field, value))
        kinds[field] = (kinds[field] or 0) + 1
    end
    local offerable, held, byLocation, quirks = 0, {}, {}, {}
    for _, id in ipairs(rules.ids) do
        local mission, fields = rules.missions[id], rules.missions[id].fields
        resolve(mission, "AvailStel", "avail")
        if fields.TravelStel ~= -1 then resolve(mission, "TravelStel", "travel") end
        if fields.ReturnStel ~= -1 then resolve(mission, "ReturnStel", "return") end
        if fields.ShipCount > 0 then resolve(mission, "ShipSyst", "ship") end
        if fields.AuxShipCount > 0 then resolve(mission, "AuxShipSyst", "ship") end
        assert(fields.TravelStel ~= -1 or fields.ReturnStel ~= -1 or fields.AvailLoc == 2, "mïsn #" .. id .. " goes nowhere")

        -- References.
        assert(rules.text(MissionRules.descriptionBase + id - 128), "mïsn #" .. id .. " has no dësc")
        for _, field in ipairs(textFields) do
            local text = fields[field]
            assert(text < 128 or rules.text(text), string.format("mïsn #%d %s %d is missing", id, field, text))
        end
        assert(fields.CargoType == -1 or fields.CargoType == MissionRules.standardCargo
            or rules.cargoNames[fields.CargoType + 1], "mïsn #" .. id .. " cargo type")
        assert(fields.CompGovt == -1 or c.legal:government(128 + fields.CompGovt), "mïsn #" .. id .. " CompGovt")
        assert(fields.ShipNameID < 128 or exists("STR#", fields.ShipNameID), "mïsn #" .. id .. " ShipNameID")
        assert(fields.ShipCount <= 0 or exists("düde", fields.ShipDude), "mïsn #" .. id .. " ShipDude")
        -- mïsn 357 has a five-ship auxiliary count with no auxiliary dude.
        if fields.AuxShipCount > 0 and not exists("düde", fields.AuxShipDude) then
            assert(id == 357 and fields.AuxShipDude == -1, "mïsn #" .. id .. " AuxShipDude")
            quirks[#quirks + 1] = id
        end
        local pay = fields.PayVal
        if pay <= -20128 and pay >= -30255 then
            assert(exists("oütf", (-pay) % 10000), "mïsn #" .. id .. " pays a missing outfit")
        end

        local ok, reason = rules:isOfferable(mission)
        if ok then
            offerable = offerable + 1
            byLocation[fields.AvailLoc] = (byLocation[fields.AvailLoc] or 0) + 1
            -- Every wildcard expands in the name, the description and each text.
            local origin = c.galaxy.objects[rules:stellarCandidates(fields.AvailStel, "avail")[1]]
            local offer = assert(rules:rollOffer(mission, origin, { tracker = {}, days = 0, shipName = "Shuttle" }, always),
                "No offer for mïsn #" .. id)
            assert(not offer.name:find("<%u+>") and not offer.description:find("<%u+>"), "Unexpanded wildcard in #" .. id)
            for _, field in ipairs(textFields) do
                local text = fields[field] >= 128 and rules:substitute(rules.text(fields[field]), offer, {})
                assert(not text or not text:find("<%u+>"), string.format("mïsn #%d %s keeps a wildcard", id, field))
            end
        else
            held[reason] = (held[reason] or 0) + 1
        end
    end
    assert(governmentCases == 195, "Expected 195 government selectors, found " .. governmentCases)
    print(string.format("MISSION_DATA_OK (259 mïsn records match their bytes; every dësc, text, cargo type, government, "
        .. "outfit, düde and name list they name exists; %d port offers: %d computer, %d bar; %d linked offers; "
        .. "mïsn %s names AuxShipDude -1 for its aux ships)", offerable, byLocation[0] or 0, byLocation[1] or 0,
        held["offered from a ship (WP4)"] or 0, table.concat(quirks, ", ")))
    print(string.format("MISSION_SELECTORS_OK (every selector of all 259 records resolves: %d AvailStel, %d TravelStel, "
        .. "%d ReturnStel, %d ShipSyst and AuxShipSyst with fixed systems plus %d relative; %d government-based; %d "
        .. "adjacency selectors in the data; every wildcard of the offerable missions expands)", kinds.AvailStel or 0,
        kinds.TravelStel or 0, kinds.ReturnStel or 0, (kinds.ShipSyst or 0) + (kinds.AuxShipSyst or 0), relative,
        governmentCases, adjacency))
    missionRouteCheck(c, raw)
end

-- MARK: - Flight helpers

local function idle(c)
    local view = c.view()
    return not view and not c.textView() and #c.texts == 0
end

-- Lands through the flight scene's land action and returns the texts the landing queued.
local function approach(c, id)
    assert(idle(c), "A mission dialog is still open")
    if c.port.view() then c.port.action("launch") end
    local object = c.galaxy.objects[id]
    c.port.relocate(c.galaxy.systems[object.fields.System], Point(0, 0), Angle(0))
    c.body:halt()
    c.body.position = Point(object.fields.xPos, object.fields.yPos)
    c.port.choose(object)
    c.port.land(false)
    c.port.land(true)
    assert(c.port.view() and c.port.view().object.id == id, "Could not land at " .. object.name)
    local texts = {}
    for index, entry in ipairs(c.texts) do texts[index] = entry.text end
    for index = #c.texts, 1, -1 do c.texts[index] = nil end
    return texts
end

-- Presses a button of the text or offer dialog and returns the text it showed.
local function press(c, action)
    if not c.textView() then c.update() end
    local view = assert(c.textView(), "No text dialog to press " .. action)
    view.request(action)
    c.update()
    return view.text
end

local function active(c, missionId)
    for _, view in ipairs(c.rules:active(c.pilot)) do
        if view.id == missionId then return view end
    end
end

local function offerIndex(offers, missionId)
    for index, offer in ipairs(offers) do
        if offer.id == missionId then return index end
    end
end

local function acceptFromComputer(c, missionId)
    c.port.action("missions")
    local view, kind = c.view()
    assert(kind == "select", "The mission computer did not open")
    local index = assert(offerIndex(view.offers, missionId), "The computer does not offer mïsn #" .. missionId)
    view.request("select", index)
    view.request("accept")
    c.update()
    assert(not view.message, tostring(view.message))
    while c.textView() or #c.texts > 0 do press(c, "okay") end
    view.request("leave")
    c.update()
    assert(idle(c))
    return assert(active(c, missionId))
end

local function stats(c) return c.stats() end

-- MARK: - Missions played end to end

local function playMissions(c)
    local pilot, rules = c.pilot, c.rules
    local recruit, ferry = assert(active(c, 128)), assert(active(c, 136))
    assert(recruit.travelId == ferry.travelId, "Both missions should go to the first United Earth stellar")
    local destination = c.galaxy.objects[recruit.travelId]
    local credits = pilot.credits
    local texts = approach(c, destination.id)
    assert(#texts == 2 and texts[1] == rules:missionText(recruit, "DropCargText", pilot)
        and texts[2] == rules:missionText(ferry, "CompText", pilot), table.concat(texts, " | "))
    assert(pilot.credits == credits + 15000 and pilot.missionTons == 0 and pilot.tracker:isSet(100))
    print(string.format("MISSION_RECRUITMENT_OK (128 UE Shipping: Recruitment and 136 Ferry Passengers completed at %s: "
        .. "10 tons of %s and %d passenger%s delivered, 15,000 credits, bit 100 set)", destination.name,
        rules.cargoNames[recruit.cargoType + 1], ferry.cargoQuantity, ferry.cargoQuantity == 1 and "" or "s"))

    -- Bit 100 unlocks the United Earth deliveries in Earth's computer.
    approach(c, earthId)
    local delivery = acceptFromComputer(c, 129)
    local tons = delivery.cargoQuantity
    assert(tons >= 5 and tons <= 15 and pilot.missionTons == tons, "CargoQty -10 should give 5 to 15 tons")
    c.panel()
    assert(c.readouts.hold.text == string.format("Free hold  %d tons", stats(c).Holds - tons), c.readouts.hold.text)
    credits = pilot.credits
    texts = approach(c, delivery.travelId)
    assert(texts[1] == rules:missionText(delivery, "DropCargText", pilot) and pilot.credits == credits + 5000)
    print(string.format("MISSION_DELIVERY_OK (129 UE: Delivery to %s from Earth's computer: %d tons of %s, 5,000 credits)",
        c.galaxy.objects[delivery.travelId].name, tons, rules.cargoNames[delivery.cargoType + 1]))

    -- 139 Stellar Corp: Recruitment at the New Chicago bar: refused once, then accepted, cargo picked up at Molos,
    -- delivered to First Centauri within the deadline.
    approach(c, newChicagoId)
    assert(c.port.view().barOffer and c.port.view().barOffer.id == 139, "New Chicago's bar should offer mïsn #139")
    c.port.action("bar")
    local offer = c.port.view().barOffer
    assert(press(c, "no") == offer.description and not c.port.view().barOffer and not active(c, 139))
    c.view().request("leave")
    c.update()
    approach(c, newChicagoId)
    c.port.action("bar")
    local day = pilot.days
    press(c, "yes")
    local sc = assert(active(c, 139), "mïsn #139 was not accepted")
    assert(press(c, "okay") == rules:missionText(sc, "BriefText", pilot))
    c.view().request("leave")
    c.update()
    assert(sc.travelId == molosId and sc.details.destinationId == firstCentauriId and sc.deadlineDay == day + 15)
    assert(pilot.missionTons == 0 and #approach(c, firstCentauriId) == 0 and active(c, 139), "Turned in before the pickup")
    texts = approach(c, molosId)
    assert(texts[1] == rules:missionText(sc, "LoadCargText", pilot) and pilot.missionTons == 10)
    c.advanceDays(15)
    credits = pilot.credits
    texts = approach(c, firstCentauriId)
    assert(texts[1] == rules:missionText(sc, "CompText", pilot), table.concat(texts, " | "))
    assert(pilot.credits == credits + 15000 and pilot.missionTons == 0 and pilot.tracker:isSet(101))
    print(string.format("MISSION_STELLAR_CORP_OK (139 refused once, then accepted at the New Chicago bar; 10 tons of %s "
        .. "loaded at Molos and turned in at First Centauri on day %d of %d; 15,000 credits, bit 101 set)",
        rules.cargoNames[sc.cargoType + 1], pilot.days, sc.deadlineDay))

    -- A deadline failure: 144 SC: Rush Delivery has 10 days.
    local rush = acceptFromComputer(c, 144)
    assert(rush.deadlineDay == pilot.days + 10 and pilot.missionTons == rush.cargoQuantity)
    assert(#c.advanceDays(10) == 0)
    local failed = c.advanceDays(1)
    assert(#failed == 1 and pilot.tracker:status(failed[1]) == "failed" and pilot.missionTons == 0)
    -- An abort through Mission Info.
    approach(c, firstCentauriId)
    local abort = acceptFromComputer(c, 140)
    assert(pilot.missionTons == abort.cargoQuantity)
    local info = assert(c.openInfo(), "Mission Info did not open")
    assert(#info.missions == 1 and info.briefText == (rules:missionText(abort, "QuickBrief", pilot) or abort.name))
    info.request("abort")
    c.update()
    assert(pilot.tracker:status(abort.instanceId) == "failed" and pilot.missionTons == 0 and #info.missions == 0)
    info.request("done")
    c.update()
    assert(idle(c))
    print(string.format("MISSION_FAILURES_OK (144 failed on day %d, past its deadline; 140 aborted in Mission Info; both "
        .. "freed their cargo)", pilot.days))
end

-- MARK: - Live

local live = { step = 0 }

local function nextState(c, phase, x, y, extra)
    live.step = live.step + 1
    local path = string.format("%s/state-%d.txt", c.statePath, live.step)
    local temporary = path .. ".tmp"
    local file = assert(io.open(temporary, "w"))
    file:write(string.format("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n", live.step, phase, Kestrel.scaleFactor(),
        math.floor(x), math.floor(y), extra or "clicks 1"))
    file:close()
    assert(os.rename(temporary, path))
end

local function frameClick(c, phase, frame, origin)
    nextState(c, phase, origin.left + frame.x + frame.width / 2, origin.top + frame.y + frame.height / 2)
end

local function buttonClick(c, phase, button)
    nextState(c, phase, button.position.x + button.size.width / 2, button.position.y + button.size.height / 2)
end

local function overlaps(a, b, aw, ah, bw, bh)
    return not (a.x + aw <= b.x or b.x + bw <= a.x or a.y + ah <= b.y or b.y + bh <= a.y)
end

function checkMissions(mode, now, c)
    local pilot = c.pilot
    local view, kind = c.view()
    local text = c.textView()
    if mode == "restore" then
        local port = assert(c.port.view())
        local open = c.rules:active(pilot)
        assert(port.object.id == firstCentauriId and #open == 1 and open[1].id == 141, "The active mission was not restored")
        assert(pilot.missionTons == open[1].cargoQuantity and pilot.missionTons > 0)
        assert(CommodityTrade.freeHold(pilot, c.stats().Holds) == c.stats().Holds - pilot.missionTons)
        assert(saved(c) == assert(PilotSave.encode(pilot)))
        local info = assert(c.openInfo())
        assert(info.list.names[1] == open[1].name)
        print("MISSION_COLD_RESTORE_OK")
        return "done"
    end
    assert(mode == "live", "Unknown EVO_MISSION_CHECK mode")
    live.start = live.start or now
    assert(now - live.start < 120, "Mission check timed out at step " .. live.step)
    if live.step == 0 then
        checkStatic(c)
        c.setRandom(always)
        c.rollArrival()
        approach(c, earthId)
        local port = c.port.view()
        assert(port.missions and port.bar, "Earth should have Mission Computer and Spaceport Bar buttons")
        local others = { { port.exchange, 200 }, { port.outfit, 200 }, { port.shipyard, 200 } }
        for _, button in ipairs({ port.missions, port.bar }) do
            assert(button.size.width == 165 and button.size.height == 25)
            for _, other in ipairs(others) do
                assert(not overlaps(button.position, other[1].position, 165, 25, other[2], 25), "Mission buttons overlap")
            end
        end
        assert(port.barOffer and port.barOffer.id == 128, "Earth's bar should offer mïsn #128")
        buttonClick(c, "bar", port.bar)
    elseif live.step == 1 and text and text.isOffer then
        assert(kind == "bar" and text.text == c.port.view().barOffer.description and text.yes and text.no)
        assert(text.width == 297 and text.height == 188 and text.dialog.interfaceList == 1016)
        frameClick(c, "yes", text.itemFrames[MissionDialogs.offerItems.yes], text)
    elseif live.step == 2 and text and not text.isOffer then
        local recruit = assert(active(c, 128), "Yes did not accept mïsn #128")
        assert(text.text == c.rules:missionText(recruit, "BriefText", pilot) and pilot.missionTons == 10)
        assert(text.width == 364 and text.height == 200 and text.dialog.interfaceList == 3003)
        frameClick(c, "okay", text.itemFrames[MissionDialogs.textItems.okay], text)
    elseif live.step == 3 and not text and kind == "bar" then
        assert(view.width == 257 and view.height == 144 and view.dialog.interfaceList == 1013)
        frameClick(c, "leave", view.itemFrames[MissionDialogs.barItems.leave], view)
    elseif live.step == 4 and not view then
        print("MISSION_BAR_OK (Earth's bar offers 128 UE Shipping: Recruitment in DLOG 1016; Yes accepts, the briefing "
            .. "shows in DLOG 3003, Leave closes DLOG 1013)")
        buttonClick(c, "computer", c.port.view().missions)
    elseif live.step == 5 and kind == "select" then
        assert(view.width == 535 and view.height == 204 and view.dialog.interfaceList == 1006)
        local index = assert(offerIndex(view.offers, 136), "Earth's computer should offer mïsn #136")
        assert(not offerIndex(view.offers, 129), "The deliveries need bit 100")
        frameClick(c, "select", assert(MissionDialogs.rowFrame(view.list, index)), view)
    elseif live.step == 6 and kind == "select" and view.offers[view.selected or 0] and view.offers[view.selected].id == 136 then
        assert(view.offers[view.selected].name:match("^Ferry Passengers to ") and view.accept.alpha == 1)
        frameClick(c, "capture", view.itemFrames[MissionDialogs.selectItems.accept], view)
    elseif live.step == 7 and active(c, 136) then
        assert(not offerIndex(view.offers, 136), "The accepted mission stays listed")
        frameClick(c, "leave", view.itemFrames[MissionDialogs.selectItems.leave], view)
    elseif live.step == 8 and not view then
        print(string.format("MISSION_COMPUTER_OK (DLOG 1006 lists %d missions at Earth; 136 selected and accepted with "
            .. "real clicks)", #c.port.view().computerOffers + 1))
        c.port.action("launch")
        assert(not c.port.view() and not pilot.portId and pilot.lastPortId == earthId)
        nextState(c, "info", 0, 0, "key I")
    elseif live.step == 9 and kind == "info" then
        assert(view.width == 471 and view.height == 155 and view.dialog.interfaceList == 1012)
        assert(#view.missions == 2 and view.list.names[1] == active(c, 128).name and c.body.speed == 0)
        assert(view.briefText == (c.rules:missionText(active(c, 128), "QuickBrief", pilot) or active(c, 128).name))
        frameClick(c, "done", view.itemFrames[MissionDialogs.infoItems.done], view)
    elseif live.step == 10 and not view then
        print("MISSION_INFO_KEY_OK (I opens DLOG 1012 in flight with both missions and their quick briefs; Done closes it)")
        playMissions(c)
        -- The landing save keeps an active mission and its cargo.
        local prior = saved(c)
        local open = acceptFromComputer(c, 141)
        approach(c, firstCentauriId)
        assert(saved(c) ~= prior and saved(c) == assert(PilotSave.encode(pilot)))
        local decoded = assert(c.decode(saved(c)))
        assert(decoded.missionTons == open.cargoQuantity and decoded.tracker:status(open.instanceId) == "active")
        print("MISSION_LANDING_SAVE_OK")
        return "done"
    end
end
