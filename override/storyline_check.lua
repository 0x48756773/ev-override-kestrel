-- WP5.4 storyline runs. Plays one storyline's mission chain from a new pilot. Each mission must be offered at a bar
-- by the bits the earlier missions left, and the check accepts it, carries out its objective, and lands to turn it
-- in, logging the bits and texts at every step. It stages only what play would supply: the combat rating and legal
-- record an offer asks for (logged when raised), the offer roll, and the flights between systems.
StorylineCheck = {}

-- All three storylines start with Diplomatic Relations (206). Retrieve Cargo (239), Defend (292) and Deliver (293)
-- each need bit 99 clear and set it, so a pilot takes one of them, and each chain ends by setting bit 213.
StorylineCheck.chains = {
    ["retrieve-cargo"] = { 206, 239, 278, 267, 280, 295, 296, 301, 306, 307, 308, 318, 319, 320, 321, 322, 323, 324 },
    defend = { 206, 292, 335, 336, 337, 338, 339, 340, 348, 349, 350, 351, 352, 353, 354, 355, 356, 357, 358, 359 },
    deliver = { 206, 293, 360, 361, 362, 363, 364, 365, 366, 367, 376, 377, 378, 379, 380, 381, 382, 383 },
}
-- Missions the story passes by failing: only 301's FailBitSet sets bit 175, which Escort Evacuees (306) needs.
-- Completing any of 301-305 sets nothing.
StorylineCheck.fail = { [301] = true }

function StorylineCheck.new(c)
    local name = os.getenv("EVO_STORYLINE_CHECK")
    local chain = assert(StorylineCheck.chains[name], "Unknown storyline " .. tostring(name))
    local traffic, pilot, catalog = c.traffic, c.pilot, c.catalog
    local function log(text, ...) print(("STORY %s " .. text):format(name, ...)) end
    local function waitFor(predicate, label)
        for _ = 1, 1800 do
            if predicate() then return end
            coroutine.yield()
        end
        error("Timed out waiting for " .. label)
    end
    local function bits()
        local set = {}
        for bit = 0, 511 do if pilot.tracker:isSet(bit) then set[bit] = true end end
        return set
    end
    local function bitChanges(before)
        local after, changes = bits(), {}
        for bit = 0, 511 do
            if after[bit] and not before[bit] then changes[#changes + 1] = "+" .. bit end
            if before[bit] and not after[bit] then changes[#changes + 1] = "-" .. bit end
        end
        return #changes > 0 and table.concat(changes, " ") or "none"
    end
    local unresolved = 0
    local function checkText(label, text)
        local tag = text:match("<%u%u%u?>")
        if tag then unresolved = unresolved + 1 end
        return ("%s %d chars%s"):format(label, #text, tag and (", unresolved " .. tag) or "")
    end
    -- The texts the game queued for display, then the dialog closed.
    local function flushTexts(step)
        for _, entry in ipairs(c.texts()) do
            local record = entry.record
            log("  %s text %s", step, checkText(record and ("%s dësc %d"):format(record.field, record.id) or "message",
                type(entry.text) == "string" and entry.text or tostring(entry.text.text or entry.text.body or "")))
        end
        c.finishTexts()
    end
    local function targets(id)
        local found = {}
        for _, ship in ipairs(traffic.ships) do
            if ship.mission == id and ship.missionTarget and not ship.condition.dying then found[#found + 1] = ship end
        end
        return found
    end
    local function disable(ship)
        if ship.condition.disabled then return end
        traffic.damage:hit("storyline fixture", ship, 0, math.max(1, ship.condition.pool + ship.condition.disableDamage))
        assert(ship.condition.disabled and not ship.condition.dying, "Target could not be disabled")
    end
    local function destroy(ship)
        traffic.damage:hit("storyline fixture", ship, 1000000, 0)
        assert(ship.condition.dying, "Target could not be destroyed")
    end
    local function land(stellar, step)
        assert(Spaceport.canLand(stellar), ("%s: cannot land on %s"):format(step, stellar.name))
        c.land(stellar)
        flushTexts(step)
    end

    local completed, failed = 0, 0
    local steps = coroutine.create(function()
        waitFor(function() return c.port() or traffic.system end, "the game")
        log("start: %d missions from a new pilot", #chain)
        for index, missionId in ipairs(chain) do
            local mission = assert(catalog.missions[missionId], "Missing mïsn " .. missionId)
            local f = mission.fields
            local step = ("%d/%d mïsn %d"):format(index, #chain, missionId)
            local before, credits = bits(), pilot.credits

            -- The offer: a bar at one of the mission's stellars, with the rating and record it asks for.
            local origin
            for _, stellarId in ipairs(catalog:stellarCandidates(f.AvailStel, "avail")) do
                local stellar = c.galaxy.objects[stellarId]
                if Spaceport.canLand(stellar) and Spaceport.services(stellar).bar then origin = stellar; break end
            end
            assert(origin, step .. ": no bar offers " .. mission.name)
            c.atPort(origin)
            c.finishTexts()
            local staged = {}
            if f.AvailRating > 0 and pilot.kills < f.AvailRating then
                staged[#staged + 1] = ("kills %d to %d"):format(pilot.kills, f.AvailRating)
                pilot.kills = f.AvailRating
            end
            local record = c.legal:record(pilot, pilot.systemId)
            local needed = math.max(origin.fields.MinCoolness, f.AvailRecord)
            if record < needed then
                staged[#staged + 1] = ("record %d to %d"):format(record, needed)
                c.legal:setRecord(pilot, pilot.systemId, needed)
            end
            pilot.missionRolls[mission.id] = true
            local problem = catalog:unavailable(mission, origin, pilot, f.AvailLoc)
            assert(not problem, ("%s: %s not offered at %s: %s"):format(step, mission.name, origin.name, tostring(problem)))
            local offer = assert(catalog:rollOffer(mission, origin, pilot, function() return 1 end),
                step .. ": the offer roll failed")
            local id = assert(c.accept(offer), step .. ": acceptance failed")
            local instance = pilot.tracker.instances[id]
            local view
            for _, active in ipairs(catalog:active(pilot)) do if active.instanceId == id then view = active end end
            assert(instance and instance.mission == missionId and view, step .. ": no active instance")
            log("%s %s: offered at %s%s", step, mission.name, origin.name,
                #staged > 0 and (" (staged " .. table.concat(staged, ", ") .. ")") or "")
            for _, field in ipairs({ "BriefText", "QuickBrief" }) do
                local text, textId = catalog:missionText(view, field, pilot)
                if text then log("  accept text %s", checkText(("%s dësc %d"):format(field, textId), text)) end
            end
            flushTexts("accept")

            local details, p = instance.details, instance.shipProgress
            if StorylineCheck.fail[missionId] then
                -- Let the deadline pass without the objective.
                assert(f.TimeLimit > 0, step .. ": no deadline to miss")
                local due = c.advanceDays(f.TimeLimit + 1)
                flushTexts("deadline")
                assert(pilot.tracker:status(id) == "failed", step .. ": did not fail at its deadline")
                failed = failed + 1
                log("%s failed at its %d-day deadline as the story needs; bits %s", step, f.TimeLimit, bitChanges(before))
                assert(#due >= 1)
            else
                if p then
                    c.launch()
                    c.finishTexts()
                    pilot.condition.immune = true
                    if p.system >= 128 and p.system ~= traffic.system.id then c.inSystem(p.system) end
                    local goal = f.ShipGoal
                    if goal >= 0 then
                        waitFor(function() return #targets(id) == f.ShipCount end, step .. " main ships")
                    end
                    if goal == 0 or goal == 6 then
                        for _, ship in ipairs(targets(id)) do destroy(ship) end
                    elseif goal == 1 then
                        disable(targets(id)[1])
                    elseif goal == 2 or goal == 5 then
                        local target = targets(id)[1]
                        disable(target)
                        c.body:halt()
                        target.body:halt()
                        target.body.position, target.body.rotation = c.body.position, Angle(270)
                        c.body.rotation = Angle(270)
                        target.controller = function() end
                        traffic.panel.target = target
                        c.board()
                        waitFor(function() return p.boarded >= 1 end, step .. " boarding credit")
                        flushTexts("board")
                    elseif goal == 3 then
                        local escort = targets(id)[1]
                        assert(escort and escort.playerEscort, step .. ": the escorted ship isn't with the player")
                        local destination = c.galaxy.objects[details.destinationId]
                        c.inSystem(destination.fields.System)
                        waitFor(function() return targets(id)[1] ~= nil end, step .. " escort after the jump")
                    end
                    if goal >= 0 then
                        waitFor(function()
                            local live = traffic.missionFlight:present()[id] or 0
                            return MissionShipRules.goalState(goal, p, pilot.systemId, live) == "ready"
                        end, step .. " ship objective")
                    end
                end
                if details.travelId and not details.travelVisited then
                    land(c.galaxy.objects[details.travelId], "travel")
                    assert(pilot.tracker.instances[id].details.travelVisited, step .. ": travel visit not recorded")
                end
                land(c.galaxy.objects[details.destinationId], "turn-in")
                assert(pilot.tracker:status(id) == "completed", ("%s: not completed at %s (%s)"):format(
                    step, c.galaxy.objects[details.destinationId].name, pilot.tracker:status(id)))
                for _, bit in ipairs({ f.CompBitSet, f.CompBitSet2 or -1 }) do
                    if bit >= 0 and bit < 1000 then assert(pilot.tracker:isSet(bit), step .. ": bit " .. bit .. " not set") end
                    if bit >= 1000 then assert(not pilot.tracker:isSet(bit - 1000), step .. ": bit " .. bit - 1000 .. " not cleared") end
                end
                assert(assert(c.savedPilot()).tracker:status(id) == "completed", step .. ": completion not saved")
                completed = completed + 1
                log("%s completed at %s; paid %d; bits %s", step, c.galaxy.objects[details.destinationId].name,
                    pilot.credits - credits, bitChanges(before))
            end
        end
        assert(pilot.tracker:isSet(213), "The storyline ended without bit 213")
        assert(unresolved == 0, unresolved .. " texts with unresolved tags")
        print(("STORYLINE_OK %s: %d missions completed, %d failed as the story needs; bit 213 set; no unresolved tags; %s mode")
            :format(name, completed, failed, os.getenv("EVO_BEHAVIOUR_MODE") or "original"))
        print("STORYLINE_LIVE_OK")
    end)
    return function()
        local ok, problem = coroutine.resume(steps)
        if not ok then error(problem, 0) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
