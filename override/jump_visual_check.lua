-- WP6.10 live check: one real jump with the J key, from a drifting start. It follows the braking, Warp Up,
-- the push and the arrival, and asks the launcher (run.ps1 -JumpCheck) for captures mid-push and on arrival.
JumpVisualCheck = {}

function JumpVisualCheck.new(c)
    local directory = assert(os.getenv("EVO_JUMP_VISUAL_STATE"))
    local body, sounds = c.body, c.sounds
    local sequence, phase, started = 0, "start", nil
    local from, to, pressedAt, warpAt, lastX, lastY, maxPush, steps = nil, nil, nil, nil, nil, nil, 0, 0
    local braked, m, warpUpEnded = false, nil, nil

    local function request(name, input)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        -- Clicks land on the status bar's empty lower edge, outside every sprite.
        file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n"):format(sequence, name,
            Kestrel.scaleFactor(), math.floor(c.flightWidth + 100), math.floor(c.height - 60), input or "clicks 1"))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end

    return function(_, now)
        started = started or now
        assert(now - started < 40, "Jump visual check timed out at " .. phase)
        local motion = body.motion
        if phase == "start" then
            if now - started < 1 then return end
            from = c.system()
            for _, link in ipairs(from.links) do
                local neighbour = c.galaxy.systems[link.systemId]
                if not to and Galaxy.isVisible(neighbour, c.pilot.tracker.state) then to = neighbour end
            end
            assert(to, "No visible neighbour of " .. from.name)
            c.route({ to.id })
            body.position = Point(0, -1200)
            motion.vx, motion.vy = 3, 0
            -- Traffic keeps fighting through jumps (2026-12-14): immune for the jump, so stray fire can't end it.
            c.pilot.condition.immune = true
            request("jump", "key J")
            phase = "braking"
        elseif phase == "braking" then
            local warp = c.warp()
            if not warp then return end
            pressedAt = pressedAt or now
            m = warp.jump.m
            if sounds.warpUp.playingCount > 0 then
                assert(math.abs(motion.vx) < 2 and math.abs(motion.vy) < 2, "Warp Up started before the ship stopped")
                assert(braked, "The drifting ship never braked")
                print(("JUMP_BRAKE_OK stopped in %.2f s"):format(now - pressedAt))
                warpAt, lastX, lastY, phase = now, motion.x, motion.y, "warp"
            else
                braked = braked or math.abs(motion.vx) < 2.9
            end
        elseif phase == "warp" or phase == "capture" then
            if c.system() == to then
                local elapsed = now - warpAt
                -- Warp Up at rate m lasts 500 / m ticks, and the push ends near m t / 4.6 - 35 / m.
                local expected = Hyperspace.jump.exitTicks / m / 60
                local finalPush = Hyperspace.jump.exitTicks / Hyperspace.jump.pushDivisor - Hyperspace.jump.pushDelay / m
                print(("JUMP_OUT_OK m %.1f: left after %.2f s of Warp Up (%.2f s expected), push up to %.1f px a frame (%.1f expected)"):format(
                    m, elapsed, expected, maxPush, finalPush))
                assert(math.abs(elapsed - expected) < 0.4, "The jump left after " .. elapsed .. " s")
                assert(maxPush > 0.9 * finalPush and maxPush <= finalPush + 0.01, "The push reached " .. maxPush .. " px a frame")
                assert(sounds.warpOut.playingCount == 1 and not c.warp())
                -- Warp Up at rate m lasts as long as the jump, so it has ended or is in its last moments.
                assert(warpUpEnded and now - warpUpEnded < 0.4 or sounds.warpUp.playingCount == 0,
                       "Warp Up didn't end with the jump")
                print(("JUMP_SOUND_OK Warp Up at rate %.1f ran %.2f s"):format(m, (warpUpEnded or now) - warpAt))
                local speed = math.sqrt(motion.vx ^ 2 + motion.vy ^ 2)
                assert(math.abs(speed - body.rates.speed) < 0.01, "Arrived at " .. speed .. " px a frame")
                local radius = math.sqrt(motion.x ^ 2 + motion.y ^ 2)
                assert(radius > 1350 - 4 * speed and radius <= 1350.01, "Arrived " .. radius .. " px out")
                assert(not c.traffic.paused, "Traffic still paused after the arrival")
                c.pilot.condition.immune = nil
                print(("JUMP_ARRIVAL_OK %s, %.0f px out at %.2f px a frame"):format(to.name, radius, speed))
                request("arrival")
                phase = "arrived"
                return
            end
            if not warpUpEnded and sounds.warpUp.playingCount == 0 then warpUpEnded = now end
            local moved = math.sqrt((motion.x - lastX) ^ 2 + (motion.y - lastY) ^ 2)
            lastX, lastY = motion.x, motion.y
            maxPush = math.max(maxPush, moved)
            if phase == "warp" and moved > 30 then
                request("jump-out")
                phase = "capture"
            end
        elseif phase == "arrived" then
            if sounds.warpOut.playingCount == 0 then
                print("JUMP_VISUAL_LIVE_OK")
                return "done"
            end
        end
    end
end
