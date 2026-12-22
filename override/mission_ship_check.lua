-- Stock offers are accepted by the normal DLOG 1016 action. The fixture stages routes and combat damage,
-- then drives the boarding and landing keys through the Windows window.
MissionShipCheck = {}

function MissionShipCheck.new(c)
    local directory = assert(os.getenv("EVO_MISSION_SHIPS_STATE"))
    local traffic, pilot = c.traffic, c.pilot
    local sequence = 0
    local function key(phase, value)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint 0 0\nkey %s\n"):format(sequence, phase, Kestrel.scaleFactor(), value))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function waitFor(predicate, label)
        for _ = 1, 900 do
            if predicate() then return end
            coroutine.yield()
        end
        error("Timed out waiting for " .. label)
    end
    local function targets(id)
        local found = {}
        for _, ship in ipairs(traffic.ships) do
            if ship.mission == id and ship.missionTarget and not ship.condition.dying then found[#found + 1] = ship end
        end
        return found
    end
    local function disable(ship)
        traffic.damage:hit("mission fixture", ship, 0, math.max(1, ship.condition.pool + ship.condition.disableDamage))
        assert(ship.condition.disabled and not ship.condition.dying, "Target could not be disabled")
    end
    local function destroy(ship)
        traffic.damage:hit("mission fixture", ship, 1000000, 0)
        assert(ship.condition.dying, "Target could not be destroyed")
    end
    local function approach(stellar)
        assert(traffic.system.id == stellar.fields.System)
        c.legal:setRecord(pilot, pilot.systemId, math.max(c.legal:record(pilot, pilot.systemId), stellar.fields.MinCoolness))
        c.body:halt()
        c.body.position = Point(stellar.fields.xPos, stellar.fields.yPos)
        traffic.panel.target = nil
        c.select(stellar)
    end
    local jobs = { [0] = 184, 289, 181, 202, 285, 172, 177 }
    local steps = coroutine.create(function()
        for goal = 0, 6 do
            local mission = c.catalog.missions[jobs[goal]]
            local f = assert(mission.fields)
            assert(f.ShipGoal == goal and f.CompBitSet >= 0)
            assert(pilot.tracker:applyBits({ f.AvailBitSet }))
            assert(pilot.tracker:applyBits({ 1000 + f.CompBitSet }))
            pilot.kills = math.max(12800, f.AvailRating)
            pilot.missionRolls[mission.id] = true
            local origin
            for _, stellarId in ipairs(c.catalog:stellarCandidates(f.AvailStel, "avail")) do
                local stellar = c.galaxy.objects[stellarId]
                if Spaceport.canLand(stellar) and Spaceport.services(stellar).bar then origin = stellar; break end
            end
            assert(origin, "Missing bar for " .. mission.name)
            c.atPort(origin)
            c.legal:setRecord(pilot, pilot.systemId, math.max(origin.fields.MinCoolness, f.AvailRecord))
            assert(not c.catalog:unavailable(mission, origin, pilot, f.AvailLoc), "Offer unavailable " .. mission.id)
            local offer = assert(c.catalog:rollOffer(mission, origin, pilot, function() return 1 end), mission.name)
            c.offer(offer)
            waitFor(function() return c.text() and c.text().isOffer end, "offer " .. goal)
            key("accept-" .. goal, "Enter")
            waitFor(function() return pilot.tracker.nextInstance > goal + 1 end, "accepted mission " .. goal)
            local id = pilot.tracker.nextInstance - 1
            local instance = pilot.tracker.instances[id]
            assert(instance.mission == mission.id and instance.shipProgress)
            c.finishTexts()
            c.launch()
            -- The fixture drives the objectives with a stock Shuttle, independent of incoming fire during captures.
            pilot.condition.immune = true
            local p = instance.shipProgress
            if p.system >= 128 and p.system ~= traffic.system.id then c.inSystem(p.system) end
            if goal == 4 then assert(not p.observed) end
            waitFor(function() return #targets(id) == f.ShipCount end, "main ships " .. goal)
            if goal == 0 then
                waitFor(function()
                    for _, ship in ipairs(traffic.ships) do if ship.auxMission == id then return true end end
                end, "auxiliary ships")
                print("MISSION_SHIP_AUX_LIVE_OK")
            end
            local saved = assert(c.savedPilot())
            assert(saved.tracker.instances[id].shipProgress.system == p.system)
            if goal == 0 then
                for _, ship in ipairs(targets(id)) do destroy(ship) end
            elseif goal == 1 then
                disable(targets(id)[1])
            elseif goal == 2 or goal == 5 then
                local target = targets(id)[1]
                if goal == 2 then disable(target) else assert(target.condition.disabled) end
                c.body:halt()
                target.body:halt()
                target.body.position, target.body.rotation = c.body.position, Angle(270)
                c.body.rotation = Angle(270)
                target.controller = function() end
                traffic.panel.target = target
                key("board-" .. goal, "B")
                waitFor(function() return p.boarded == 1 end, "boarding credit " .. goal)
                assert(instance.details.cargoProgress == instance.details.cargoRequired)
                c.finishTexts()
            elseif goal == 3 then
                local escort = targets(id)[1]
                local entry = assert(pilot.escorts[escort.escortId])
                assert(entry.instanceId == id and escort.playerEscort)
                c.inSystem(c.galaxy.objects[instance.details.destinationId].fields.System)
                waitFor(function() return targets(id)[1] and targets(id)[1].escortId == escort.escortId end, "restored escort")
            elseif goal == 6 then
                for index, ship in ipairs(targets(id)) do
                    if index == 1 then
                        destroy(ship)
                    else
                        -- A jump cannot complete near the system centre or above the speed limit.
                        ship.body:halt()
                        ship.body.position = Point(12000 + 500 * index, 0)
                        ship.ai.goal, ship.ai.maneuver, ship.ai.target = 2, 4, -1
                        ship.ai.jump, ship.ai.tick = 1, traffic.ai.ticks - 10000
                    end
                end
                waitFor(function() return p.destroyed == 1 and p.escaped == f.ShipCount - 1 end, "chased ships")
            end
            waitFor(function()
                local live = traffic.missionFlight:present()[id] or 0
                return MissionShipRules.goalState(goal, p, pilot.systemId, live) == "ready"
            end, "ship objective " .. goal)
            local stellar = c.galaxy.objects[instance.details.destinationId]
            if traffic.system.id ~= stellar.fields.System then c.inSystem(stellar.fields.System) end
            approach(stellar)
            key("land-" .. goal, "L")
            waitFor(function() return c.port() and pilot.tracker:status(id) == "completed" end, "turn-in " .. goal)
            assert(pilot.tracker:isSet(f.CompBitSet), "Missing completion bit " .. f.CompBitSet)
            assert(assert(c.savedPilot()).tracker:status(id) == "completed")
            c.finishTexts()
            print(("MISSION_SHIP_GOAL_%d_OK mïsn %d bit %d"):format(goal, mission.id, f.CompBitSet))
        end
    end)
    return function()
        local ok, problem = coroutine.resume(steps)
        assert(ok, problem)
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
