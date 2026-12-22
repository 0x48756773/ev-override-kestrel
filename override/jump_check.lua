-- The runner sends real window key events in response to numbered requests.
-- Only the approach positions are staged. The flight loop handles Backslash, J, L and Enter.
local function near(actual, expected, label)
    assert(math.abs(actual - expected) <= 0.01,
           string.format("%s expected %.3f, got %.3f", label, expected, actual))
end

local function checkArrival(from, to, planets, world, ship, body)
    local x = from.fields.xPos - to.fields.xPos
    local y = from.fields.yPos - to.fields.yPos
    local distance = math.sqrt(x * x + y * y)
    assert(distance > 0, "Coincident systems have no incoming side")
    -- WP6.10: 1350 px out on the origin's side, at top speed toward the centre. Catch-up steps
    -- after the arrival step may already have carried the ship a few frames inward.
    local radius = Hyperspace.jump.arrivalRadius
    local speed = body.rates.speed
    local ax, ay = radius * x / distance, radius * y / distance
    local inward = ((ax - body.position.x) * x + (ay - body.position.y) * y) / distance
    assert(math.abs(inward) <= 3 * speed + 0.01, string.format("Arrival %.1f px off the 1350 px point", inward))
    -- Headings are whole degrees, so the flight path may sit up to half a degree off the bearing.
    local side = math.abs((body.position.x - ax) * y - (body.position.y - ay) * x) / distance
    assert(side <= 1, string.format("Arrival %.2f px off the bearing", side))
    near(body.speed, speed * DamageRules.framesPerSecond, "Arrival speed")
    local along = -(body.motion.vx * x + body.motion.vy * y) / (speed * distance)
    assert(along > math.cos(math.rad(1)), "Arrival not heading for the system's centre")

    local children, childCount = {}, 0
    world:eachChild(function(entity)
        children[entity] = true
        childCount = childCount + 1
    end)
    local planetCount = 0
    for _ in pairs(planets) do planetCount = planetCount + 1 end
    assert(planetCount == #to.objects and childCount == 120 + #to.objects, "Incorrect rebuilt scene size")
    for _, object in ipairs(to.objects) do
        local planet = assert(planets[object.id], "Missing spöb #" .. object.id)
        assert(children[planet.entity] and planet.sprite.id == 300 + object.fields.Type, "Incorrect stellar sprite")
        local entity = planet.entity
        local x = entity.position.x + entity.size.width / 2 - ship.position.x - ship.size.width / 2 + body.position.x
        local y = entity.position.y + entity.size.height / 2 - ship.position.y - ship.size.height / 2 + body.position.y
        near(x, object.fields.xPos, object.name .. " world x")
        near(y, object.fields.yPos, object.name .. " world y")
    end
end

-- mass returns the current ship's mass, which a shipyard purchase can change.
function makeJumpCheck(requestDirectory, galaxy, pilot, mass, body)
    local sol = assert(galaxy.systems[128])
    local earth = assert(sol.navDefaults[1])
    local legs = {}
    for _, link in ipairs(sol.links) do
        local neighbour = assert(galaxy.systems[link.systemId])
        if Galaxy.isVisible(neighbour, pilot.tracker.state) then
            legs[#legs + 1] = { from = sol, to = neighbour }
            legs[#legs + 1] = { from = neighbour, to = sol }
        end
    end
    assert(#legs > 0 and pilot.fuel == 400 and pilot.systemId == sol.id, "Expected a fresh Shuttle in Sol")
    local function daysPerJump()
        local tons = mass()
        return tons < 100 and 1 or tons < 200 and 2 or 3
    end
    local sequence, legIndex, refuels, tabs = 0, 1, 0, 0
    local phase = "select"
    local fuel, days, origin, arrival, departed, finished
    local lastUp, lastOut, upStarts, outStarts = 0, 0, 0, 0

    local refuelCredits
    local function press(key, nextPhase)
        sequence = sequence + 1
        local file = assert(io.open(string.format("%s/key-%d.txt", requestDirectory, sequence), "wb"))
        assert(file:write(key .. "\n"))
        assert(file:close())
        phase = nextPhase
    end

    -- Start outside the no-jump zone. Return legs use the actual arrival position.
    body.position = Point(0, -1200)
    return function(now, system, planets, world, ship, route, sounds, landed, keys)
        local leg = legs[legIndex]
        local up, out = sounds.warpUp.playingCount, sounds.warpOut.playingCount
        assert(up + out <= 1 and sounds.engine == nil, "Jump sounds overlapped")
        if up > lastUp then upStarts = upStarts + 1 end
        if out > lastOut then outStarts = outStarts + 1 end
        lastUp, lastOut = up, out

        if phase == "select" then
            assert(system == leg.from and up + out == 0 and not landed, "Unexpected state before departure")
            if keys.cycle or keys.launch then return end
            if route[1] == leg.to.id then
                fuel, days, origin = pilot.fuel, pilot.days, world
                assert(fuel == (leg.from == sol and 400 or 300), "Unexpected fuel before jump")
                upStarts, outStarts = 0, 0
                press("J", "jumpKey")
            else
                tabs = tabs + 1
                assert(tabs <= #system.links, "Backslash cannot select " .. leg.to.name .. " from " .. system.name)
                press("Backslash", "cycleKey")
            end
        elseif phase == "cycleKey" then
            if keys.cycle then phase = "select" end
        elseif phase == "jumpKey" then
            if keys.jump then departed, phase = now, "depart" end
        elseif phase == "depart" and system == leg.from then
            assert(out == 0 and fuel == pilot.fuel and days == pilot.days and world == origin,
                   "The jump committed during warp-up")
            assert(now - departed < 15, "Braking and warp-up did not complete")
        elseif phase == "depart" then
            assert(system == leg.to and world ~= origin, "Jump did not replace the scene with " .. leg.to.name)
            assert(upStarts == 1 and outStarts == 1 and out == 1, "Expected one warp-up and one warp-out")
            assert(pilot.fuel == fuel - 100 and pilot.days == days + daysPerJump(), "Incorrect fuel or day advance")
            checkArrival(leg.from, leg.to, planets, world, ship, body)
            arrival, phase = world, "arrive"
        elseif phase == "arrive" or phase == "settle" then
            assert(system == leg.to and world == arrival and upStarts == 1 and outStarts == 1,
                   "Arrival restarted a cue or rebuilt the scene")
            assert(pilot.fuel == fuel - 100 and pilot.days == days + daysPerJump(), "Arrival changed fuel or days")
            if out == 0 and phase == "arrive" then finished, phase = now, "settle" end
            if phase ~= "settle" or now - finished < 0.25 or keys.jump then return end
            print(string.format("Tour jump %d  %s -> %s  fuel %d -> %d  days %d -> %d  %d stellar objects",
                legIndex, leg.from.name, system.name, fuel, pilot.fuel, days, pilot.days, #system.objects))
            if legIndex == #legs then
                assert(refuels == #legs / 2 - 1, "Missed an Earth refuel")
                print(string.format("Tour passed  %d jumps, %d Earth refuels", #legs, refuels))
                print("SOL_NEIGHBOUR_TOUR_OK")
                return "done"
            end
            legIndex, tabs = legIndex + 1, 0
            if system == sol then
                -- The arrival flies on at top speed (WP6.10); landing needs a slow ship.
                body.position = Point(earth.fields.xPos, earth.fields.yPos)
                body:halt()
                press("L", "landKey")
            else
                phase = "select"
            end
        elseif phase == "landKey" then
            if keys.land then phase = "landed" end
        elseif phase == "landed" then
            -- WP6.27: as in the original, landing doesn't refuel; F (or R) buys fuel at a credit a unit.
            assert(landed and landed.object.id == earth.id and pilot.fuel < 400, "Landing on Earth refuelled")
            refuelCredits = pilot.credits
            press("F", "refuel")
        elseif phase == "refuel" and pilot.fuel == 400 then
            assert(pilot.credits == refuelCredits - 200, "Refuel did not cost a credit a unit")
            assert(pilot.days == days + daysPerJump(), "Landing changed the date")
            refuels = refuels + 1
            print(string.format("Tour refuel %d  Earth  fuel 200 -> %d", refuels, pilot.fuel))
            press("Enter", "launchKey")
        elseif phase == "launchKey" then
            if keys.launch then phase = "launched" end
        elseif phase == "launched" then
            assert(not landed and system == sol and pilot.fuel == 400, "Launch from Earth failed")
            body.position = Point(0, -1200)
            phase = "select"
        end
    end
end
