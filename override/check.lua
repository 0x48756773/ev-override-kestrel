-- Drives the normal flight update with timed inputs and observes the live entity
-- and body. Expected system coordinates were decoded independently from Data 2.
local phase, started = "layout", 0
local frames, coastPosition, coastVelocity = {}, nil, nil
local turnSteps, lastHeading, capTime = 0, 0, nil
local captureDirectory = os.getenv("EVO_FLIGHT_CAPTURES")
local captures = { [0] = true, [9] = true, [18] = true, [27] = true }
local captureStarted

local function capture(frame, now)
    if not captureDirectory or not captures[frame] then return false end
    local path = ("%s/heading-%02d"):format(captureDirectory, frame)
    if not captureStarted then
        local file = assert(io.open(path .. ".ready", "w"))
        file:close()
        captureStarted = now
    end
    local ack = io.open(path .. ".done", "r")
    if not ack then
        assert(now - captureStarted < 12, "Timed out waiting for a flight capture")
        return true
    end
    ack:close()
    captureStarted, captures[frame] = nil, nil
    return false
end
local function near(actual, expected, tolerance, label)
    assert(math.abs(actual - expected) <= tolerance,
           string.format("%s: expected %.3f, got %.3f", label, expected, actual))
end

local legs = {
    { from = 128, to = 129, name = "Centauri", x = 4, y = 30, fuel = 300 },
    { from = 129, to = 128, name = "Sol", x = -4, y = -30, fuel = 200 },
}
local legIndex, step = 1, "select"
local departed, arrived, originLayer, arrivalLayer, heardWarpUp, warpUpStarted, warpUpLast

local function checkHyperspace(now, system, planets, body, readouts, sounds, flightStatus, world)
    local up, out = sounds.warpUp.playingCount, sounds.warpOut.playingCount
    assert(up + out <= 1, "Overlapping jump sounds")
    if step ~= "move" then
        assert(sounds.engine == nil, "The original has no engine sound (WP6.9)")
    end
    local leg = legs[legIndex]
    local shown = flightStatus.explored[leg.to] and leg.name or "Unexplored System"
    assert(flightStatus.fuel == (system.id == leg.from and leg.fuel + 100 or leg.fuel)
           or step == "noFuel" or step == "restore", "Unexpected fuel during jump")

    if step == "select" then
        assert(readouts.mode.text == "Nav System Off" and readouts.destination.text == "", "Destination should start unselected")
        assert(up + out == 0)
        if legIndex == 1 then
            for mass, days in pairs({ [1] = 1, [99] = 1, [100] = 2, [199] = 2, [200] = 3, [900] = 3 }) do
                assert(Hyperspace.travelDays(mass) == days, "Incorrect travel days for mass " .. mass)
            end
            step = "withinRadius"
        else
            step = "depart"
        end
        return 0, false, false, false, true
    elseif step == "withinRadius" then
        assert(readouts.mode.text == "Hyperspace" and readouts.destination.text == shown and readouts.warp.text == "Fly beyond 1,000 px",
               "Expected a selected destination inside the no-jump zone")
        step = "move"
        return 0, false, false, true
    elseif step == "move" then
        assert(system.id == leg.from and up + out == 0 and flightStatus.days == 0,
               "Jump inside the no-jump zone was accepted")
        local position = body.position
        if not Galaxy.outsideNoJumpZone(position.x, position.y) then
            local outward = math.deg(math.atan2(position.y, position.x))
            local difference = (outward - body.rotation.degrees + 180) % 360 - 180
            if math.abs(difference) > 3 then
                return difference > 0 and 1 or -1, false, false
            end
            return 0, true, false
        end
        flightStatus.fuel = 99
        step = "noFuel"
        return 0, false, false, false
    elseif step == "noFuel" then
        assert(readouts.warp.text == "Insufficient fuel", "Expected an insufficient fuel warning")
        step = "restore"
        return 0, false, false, true
    elseif step == "restore" then
        assert(system.id == leg.from and up + out == 0 and flightStatus.fuel == 99 and flightStatus.days == 0,
               "Jump with insufficient fuel was accepted")
        flightStatus.fuel = leg.fuel + 100
        step = "depart"
        return 0, false, false, false
    elseif step == "depart" then
        assert(system.id == leg.from and readouts.destination.text == shown and readouts.warp.text == "J  Jump",
               "Expected a jump-ready destination")
        assert(flightStatus.days == legIndex - 1)
        originLayer = world
        heardWarpUp, warpUpStarted = false, nil
        departed, step = now, "crossing"
        return 0, false, false, true
    elseif step == "crossing" and system.id == leg.from then
        -- WP6.10: the ship brakes first (no sound), then Warp Up plays until the jump commits.
        if up == 1 and not heardWarpUp then heardWarpUp, warpUpStarted = true, now end
        if up == 1 then warpUpLast = now end
        assert(out == 0 and flightStatus.days == legIndex - 1 and world == originLayer,
               "The jump should commit after warp-up finishes")
        -- The sound lasts as long as the push, so it may end a frame or two before the jump commits.
        assert(up == 1 or not heardWarpUp or now - warpUpLast < 0.5, "Warp-up stopped before the jump")
        assert(now - departed < 20, "The jump never left the origin")
        return 0, false, false, true
    end

    assert(system.id == leg.to and flightStatus.days == legIndex
           and readouts.date.text == PilotCalendar.current(flightStatus))
    assert(readouts.fuel.text == string.format("Fuel  %d jumps", leg.fuel / 100))
    if step == "crossing" then
        -- WP6.10: 1350 px out on the origin's side, at top speed toward the centre (catch-up steps may
        -- already have carried the ship a few frames inward). Checked on the arrival frame only.
        local distance = math.sqrt(leg.x ^ 2 + leg.y ^ 2)
        local radius, speed = Hyperspace.jump.arrivalRadius, body.rates.speed
        local ax, ay = radius * leg.x / distance, radius * leg.y / distance
        local inward = ((ax - body.position.x) * leg.x + (ay - body.position.y) * leg.y) / distance
        assert(math.abs(inward) <= 3 * speed + 0.01, ("Arrival %.1f px off the 1350 px point"):format(inward))
        local side = math.abs((body.position.x - ax) * leg.y - (body.position.y - ay) * leg.x) / distance
        assert(side <= 1, ("Arrival %.2f px off the bearing"):format(side))
        near(body.speed, speed * DamageRules.framesPerSecond, 0.01, "arrival speed")
        local along = -(body.motion.vx * leg.x + body.motion.vy * leg.y) / (speed * distance)
        assert(along > math.cos(math.rad(1)), "Arrival not heading for the system's centre")
        -- WP6.10: the jump ends on arrival; Warp Out plays as the ship flies on, with the normal readout.
        assert(out == 1, "Warp-out did not start on arrival")
        assert(readouts.warp.text ~= "Warping out" and readouts.warp.text ~= "Arriving", "The warp readout stayed on")
        assert(world ~= originLayer, "World layer was not replaced")
        local expectedObjects = leg.to == 129 and { [129] = 311 } or { [128] = 300, [144] = 320, [145] = 328 }
        local objectCount, childCount = 0, 0
        for id, planet in pairs(planets) do
            assert(expectedObjects[id] == planet.sprite.id, "Wrong stellar object after jump: " .. id)
            objectCount = objectCount + 1
        end
        world:eachChild(function() childCount = childCount + 1 end)
        assert(objectCount == #system.objects and childCount == 120 + objectCount,
               "Incorrect stellar entities after rebuilding the scene")
        -- Warp Up lasts 500 ticks / m (m 0.7 to 1.6); -JumpCheck checks the exact time for the ship.
        assert(heardWarpUp, "Warp-up never played")
        local playing = now - warpUpStarted
        assert(playing >= 500 / 1.6 / 60 - 0.5 and playing <= 500 / 0.7 / 60 + 0.5,
               ("Warp-up played %.2f s"):format(playing))
        arrived, arrivalLayer, step = now, world, "arrival"
    end
    assert(world == arrivalLayer and up == 0, "Arrival rebuilt the scene or restarted warp-up")
    if out == 0 and step == "arrival" then
        near(now - arrived, 2.04, 0.5, "warp-out playback duration")
        arrived, step = now, "hold"
    end
    if step == "hold" then
        assert(out == 0, "Warp-out played more than once")
        -- Keep J down beyond the arrival cue to check that input is edge triggered.
        if now - arrived >= 0.25 then
            assert(readouts.mode.text == "Nav System Off")
            print(string.format("Jumped to %s with %d fuel. Days elapsed %d.", system.name, leg.fuel, legIndex))
            if legIndex == 2 then
                print("HYPERSPACE_ROUND_TRIP_OK")
                print("SOL_AUDIO_PANEL_OK")
                print("SOL_FLIGHT_OK")
                return "checkLanding"
            end
            arrived, legIndex, step = nil, 2, "select"
        end
    end
    return 0, false, false, true
end

function checkSolFlight(now, system, planets, ship, body, bindings, readouts, sounds, flightStatus, world)
    if phase == "hyperspace" then
        return checkHyperspace(now, system, planets, body, readouts, sounds, flightStatus, world)
    end
    local reduced = phase == "thrust"
    local condition = flightStatus.condition
    assert(condition.maxShields == 180)
    assert(readouts.shields.text == string.format("Shields  %d / %d", math.floor(condition.shields), condition.maxShields))
    assert(reduced and condition.shields >= 135 and condition.shields < condition.maxShields
        or not reduced and condition.shields == condition.maxShields, "Unexpected shield condition")
    assert(readouts.fuel.text == (reduced and "Fuel  3 jumps" or "Fuel  4 jumps"), "Unexpected fuel readout")
    if phase == "layout" then
        for _, ref in ipairs({ {"ALRT", 901}, {"jünk", 128}, {"përs", 129}, {"cicn", 20000},
                               {"snd ", 30002}, {"snd ", 154}, {"PICT", 10000} }) do
            assert(Resource.Reader(Resource.Descriptor.typedIdentified(ref[1], ref[2])).isValid,
                   "Missing scenario marker " .. ref[1] .. " " .. ref[2])
        end
        assert(system.id == 128 and system.name == "Sol")
        local count = 0
        for _ in pairs(planets) do count = count + 1 end
        assert(count == 3, "Expected three Sol objects")
        near(body.acceleration, 78.3, 0.001, "acceleration")
        near(body.maximumSpeed, 90, 0.001, "speed cap")
        near(body.rotationSpeed.value, 120, 0.001, "turn rate")
        assert(ship.currentFrame == 0)
        assert(bindings.turnLeft == Key.Left and bindings.turnRight == Key.Right and
               bindings.reverse == Key.Down and bindings.thrust == Key.Up and bindings.jump == Key.J,
               "Unexpected flight keys from STR# 129")
        assert(bindings.nextDestination == Key.BackSlash and bindings.target == Key.Tab
               and bindings.secondary == Key.W and bindings.afterburner == Key.Z)
        print("SOL_FLIGHT_ROUNDING " .. (FlightMotion.singlePrecision and "single" or "double"))
        phase, started = "turn", now
    end
    -- Recover world centers from the rendered positions relative to the Shuttle,
    -- including Mars outside the initial viewport. Check again as the camera moves. WP6.18: the camera is the
    -- player's drawn position, between the last two game steps.
    local camera = FlightSmooth.camera(body.motion)
    for _, p in ipairs({ {128, 0, 0, 300}, {144, -1010, 1000, 320}, {145, 100, 100, 328} }) do
        local planet = assert(planets[p[1]])
        assert(planet.sprite.id == p[4])
        near(planet.entity.position.x + planet.entity.size.width / 2 - ship.position.x - ship.size.width / 2
             + camera.x, p[2], 0.01, "planet x")
        near(planet.entity.position.y + planet.entity.size.height / 2 - ship.position.y - ship.size.height / 2
             + camera.y, p[3], 0.01, "planet y")
    end
    local elapsed = now - started
    assert(sounds.engine == nil, "The original has no engine sound (WP6.9)")
    if phase == "turn" then
        local heading = body.motion.heading
        frames[ship.currentFrame] = true
        -- WP6.18: the frame shows the drawn heading, which turns between steps.
        assert(ship.currentFrame == math.floor(FlightSmooth.heading(body.motion) / 10))
        if heading ~= lastHeading then
            assert((heading - lastHeading) % 360 == 4)
            turnSteps, lastHeading = turnSteps + 1, heading
        end
        if capture(ship.currentFrame, now) then return 0, false, false end
        if turnSteps < 90 then return 1, false, false end
        for i = 0, 35 do assert(frames[i], "Missing displayed heading " .. i) end
        print(("SOL_FLIGHT_TURN %d steps in %.3f active seconds, 120 deg/s, all 36 frames"):format(
            turnSteps, turnSteps / DamageRules.framesPerSecond))
        phase, started = "thrust", now
        DamageRules.setPool(condition, 135)
        flightStatus.fuel = 300
        return 0, true, false
    elseif phase == "thrust" then
        near(body.speed, math.min(elapsed * 78.3, 90), 7, "speed under thrust")
        if not capTime and body.speed >= 89.999 then
            capTime = elapsed
            near(capTime, 1.15, 0.12, "time to top speed")
            print(("SOL_FLIGHT_ACCEL 78.3 px/s^2, %.3f s to %.3f px/s"):format(capTime, body.speed))
        end
        -- Hold well past the 1.15 s to top speed.
        if elapsed < 3.6 then return 0, true, false end
        near(body.speed, 90, 0.01, "capped velocity")
        assert(body.velocity.y < -89 and capTime, "Expected forward thrust toward the top of the screen")
        print(("SOL_FLIGHT_CAP %.3f px/s after %.3f s of thrust"):format(body.speed, elapsed))
        coastPosition, coastVelocity = body.position, body.velocity
        phase, started = "coast", now
        DamageRules.setPool(condition, condition.maxShields)
        flightStatus.fuel = 400
        return -1, false, false
    elseif phase == "coast" then
        near(body.velocity.x, coastVelocity.x, 0.001, "coasting vx")
        near(body.velocity.y, coastVelocity.y, 0.001, "coasting vy")
        if elapsed < 0.5 then return -1, false, false end
        assert(body.position.y < coastPosition.y - 40 and ship.currentFrame >= 28 and ship.currentFrame <= 32,
               "Expected left turn while coasting forward")
        phase, started = "reverse", now
        return 0, false, true
    elseif phase == "reverse" then
        near(body.speed, 90, 0.01, "reverse assist without thrust")
        if elapsed < 1.55 then return 0, false, true end
        local heading, target = body.motion.heading, FlightMotion.reverseTarget(body.motion.vx, body.motion.vy)
        assert(math.abs(target - heading) < 4, "Expected a whole-step reciprocal heading")
        print(("SOL_FLIGHT_REVERSE heading %d, target %d, speed %.3f px/s"):format(heading, target, body.speed))
        phase, started = "brake", now
        return 0, true, true
    elseif phase == "brake" then
        assert(elapsed < 1.6, "Counterthrust did not cross zero")
        if body.velocity.y < 0 then return 0, true, true end
        assert(body.velocity.y > 0 and body.speed < 78.3 / DamageRules.framesPerSecond)
        print(("SOL_FLIGHT_BRAKE %.3f s, %.3f px/s residual"):format(elapsed, body.speed))
        -- Start the radius check at a known position after the timed braking test.
        body:halt()
        body.position = Point(0, -800)
        phase = "hyperspace"
        return 0, false, false
    end
end
