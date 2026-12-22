SpawnCheck = {}

local destinations = { 128, 133, 136, 148 } -- Sol, Tulir, Chorca, Mestor.

function SpawnCheck.new(c)
    local path = assert(os.getenv("EVO_SPAWN_STATE"))
    local traffic, pilot, body = c.traffic, c.pilot, c.body
    local step, seq, leg = "landed", 0, 1
    local oldShips, naturalSpecial, allArrived, started, samples, measureStart
    -- X3 (port-bugs.md bug 4): FlightTraffic:enter builds every planned class's sprite sheet, so a ship that
    -- arrives later in flight builds none. Count the sheets built inside traffic:spawn after each entry.
    local spawning, spawnBuilds = false, 0
    local build, spawn = SpriteIndex.build, traffic.spawn
    SpriteIndex.build = function(...)
        if spawning then spawnBuilds = spawnBuilds + 1 end
        return build(...)
    end
    traffic.spawn = function(...)
        spawning = true
        local results = { pcall(spawn, ...) }
        spawning = false
        if not results[1] then error(results[2], 0) end
        return unpack(results, 2)
    end

    local function state(phase, command, capture)
        seq = seq + 1
        local file = path .. "/state-" .. seq .. ".txt"
        local handle = assert(io.open(file .. ".tmp", "w"))
        handle:write(string.format("seq %d\nphase %s\nscale %.4f\n%s\n%s\n",
            seq, phase, Kestrel.scaleFactor(), command or "", capture or ""))
        handle:close()
        assert(os.rename(file .. ".tmp", file))
    end

    local function checkEntry()
        local system = assert(traffic.system)
        assert(system.id == destinations[leg] and system.id == pilot.systemId and traffic.epoch == leg)
        assert(traffic.initial == #traffic.ships and traffic.initial > 0)
        local hasForced, kinds = false, {}
        for _, ship in ipairs(traffic.ships) do
            assert(ship.entry == traffic.epoch and ship.body.collisionType == 1 and ship.entity)
            local fields, steps = ship.class.fields, DamageRules.framesPerSecond
            assert(math.abs(ship.body.maximumSpeed - fields.Speed / 100 * steps * ship.skill) < 0.01
                and math.abs(ship.body.acceleration - fields.Accel / 5000 * steps ^ 2 * ship.skill) < 0.01)
            assert(math.abs(ship.body.rotationSpeed.value - fields.Maneuver * steps) < 0.01)
            kinds[#kinds + 1] = ship.shipId
            hasForced = hasForced or (ship.forced and ship.person and ship.person.id == 638)
        end
        if leg == #destinations then assert(hasForced, "Missing forced Bounty Hunter in Mestor") end
        print(string.format("SPAWN_ENTRY %s #%d | DudeTypes %s | %d present, %d planned | ship classes %s",
            system.name, system.id, table.concat(system.fields.DudeTypes, ","), traffic.initial, traffic.planned,
            table.concat(kinds, ",")))
        if hasForced then print("SPAWN_FORCED_OK pers:638@148 (Bounty Hunter)") end
    end

    return function(_, now)
        started = started or now
        assert(now - started < 120, "Spawn check timed out at " .. step)
        if step == "landed" then
            assert(c.port() and pilot.systemId == destinations[1] and #traffic.ships == 0)
            state("launch", "key Enter")
            step = "entry"
        elseif step == "entry" and not c.port() and not c.warp() and pilot.systemId == destinations[leg] then
            if oldShips then
                for _, ship in ipairs(oldShips) do
                    assert(ship.removed and ship.body.collisionType == 0, "Previous ship survived the departure")
                end
                print(string.format("SPAWN_CLEARED %d ships from system #%d", #oldShips, destinations[leg - 1]))
            end
            checkEntry()
            spawnBuilds = 0
            local groups = { traffic.ships }
            for _, group in ipairs(traffic.pending) do groups[#groups + 1] = group end
            local classes, graphics = traffic:plannedSprites(groups)
            for _, id in ipairs(classes) do assert(traffic.sprites[id], "Class " .. id .. " was not built on entry") end
            for _, id in ipairs(graphics) do
                assert(traffic.weapons.sprites[id] ~= nil, "Shot sprite " .. id .. " was not built on entry")
            end
            print(string.format("SPAWN_PREBUILT_ENTRY %s | %d classes, %d shot sprites", traffic.system.name,
                #classes, #graphics))
            state("present-" .. leg, "", "spawn-present-" .. leg .. ".png")
            step, allArrived = "arrival", nil
        elseif step == "arrival" then
            if traffic.arrived > 0 then
                local ship = traffic.ships[#traffic.ships]
                -- Other ships arrive in silence (a port choice, 2026-12-15).
                assert(ship.arriving and ship.entity.alpha < 1 and traffic.options.cue == nil)
                state("arrival-" .. leg, "", "spawn-arrival-" .. leg .. ".png")
                step = "finish-entry"
            elseif traffic.planned == traffic.initial then
                state("arrival-" .. leg)
                step = "finish-entry"
            end
        elseif step == "finish-entry" then
            if traffic.initial + traffic.arrived < traffic.planned then return end
            allArrived = allArrived or now
            if now - allArrived < 1 then return end
            assert(#traffic.ships == traffic.planned)
            for _, ship in ipairs(traffic.ships) do
                if not ship.forced and (ship.fleet or ship.person) then
                    local special = ship.fleet or ship.person
                    local key = ship.source .. ":" .. special.id
                    naturalSpecial = naturalSpecial or key
                end
            end
            print(string.format("SPAWN_ARRIVALS %s | %d arrived, %d total", traffic.system.name, traffic.arrived, #traffic.ships))
            assert(spawnBuilds == 0, spawnBuilds .. " sprite sheets were built for ships arriving in flight")
            print(string.format("SPAWN_PREBUILT %s | %d arrivals built no sprite sheets", traffic.system.name, traffic.arrived))
            if leg < #destinations then
                oldShips = traffic.ships
                -- Fixture placement outside the no-jump zone before every jump: since WP6.10 the player
                -- arrives at top speed heading inward, so it has coasted inside the zone by now.
                body.position = Point(1800, 0)
                body:halt()
                c.setRoute({ destinations[leg + 1] })
        -- Traffic keeps fighting through jumps (2026-12-14): immune for the jump, so stray fire can't end it.
                c.pilot.condition.immune = true
                state("jump-" .. leg, "key J")
                leg, step = leg + 1, "entry"
            else
                assert(naturalSpecial, "No natural fleet or person appeared")
                c.pilot.condition.immune = nil
                print("SPAWN_SPECIAL_OK " .. naturalSpecial)
                -- Keep the player plus 35 visible NPC sprites for a measured sample.
                local profile = traffic.rules:prepare(traffic.system, pilot.tracker.state, pilot.killedPersons)
                local dude = traffic.rules.data.dudes[129]
                local choices = traffic.rules:dudeOptions(dude, traffic.system, pilot.tracker.state, true)
                while #traffic.ships < 35 do
                    traffic:spawn(traffic.rules:dudeGroup(dude, choices, traffic.random), body.position, false)
                end
                assert(#traffic.ships == 35)
                state("stress", "", "spawn-36-ships.png")
                step, samples, measureStart = "measure", 0, now
            end
        elseif step == "measure" then
            samples = samples + 1
            if now - measureStart >= 3 then
                local rate = samples / (now - measureStart)
                print(string.format("SPAWN_PERFORMANCE 36 ships, %.1f updates/s (%d updates)", rate, samples))
                assert(rate >= 55, "Expected at least 55 updates/s with 36 ships")
                state("complete")
                print("SPAWN_LIVE_OK")
                return "done"
            end
        end
    end
end
