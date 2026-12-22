-- Override Bible, shïp Fuel and Mass.
Hyperspace = { fuelPerJump = 100 }

-- Override Bible, oütf ModType 22 adds days per jump, but a jump still takes at least one day.
function Hyperspace.travelDays(mass, modifier)
    return math.max(1, math.min(3, 1 + math.floor(mass / 100)) + (modifier or 0))
end

-- WP6.10, the player's jump (PowerPC 0x10027830; reverse-engineering/findings/presentation.md).
-- Times are in the original's 60 Hz ticks; at 30 game steps a second a step is 2 ticks.
Hyperspace.jump = {
    arrivalRadius = 1350,  -- TOC 0x10081F08, from the system's centre, whatever its no-jump radius
    stopSpeed = 2,         -- braking ends once both velocity components are below 2 px a frame
    damping = 0.98,        -- per frame once stopped (0x10081F0C)
    minimumFrames = 30,    -- the jump can't end before its 31st frame
    exitTicks = 500,       -- ÷ m: Warp Up (snd 128, 8.33 s) at rate m ends here (0x10081F00)
    pushDivisor = 4.6,     -- push k = m × t ÷ 4.6 − 35 ÷ m px a frame (0x10081EE0, 0x10081ED8)
    pushDelay = 35,
    ticksPerStep = 2,
}

function Hyperspace.arrival(from, to)
    local bearing = math.atan2(to.fields.yPos - from.fields.yPos, to.fields.xPos - from.fields.xPos)
    -- Enter from the origin's side, facing inward (0x10027830's arrival branch).
    local radius = Hyperspace.jump.arrivalRadius
    return Point(-radius * math.cos(bearing), -radius * math.sin(bearing)), Angle(math.deg(bearing))
end

-- The loader's jump-speed multiplier (timing.md, `CODE` 9 +0x18E6): shïp Flags 0x1, 0x2 and 0x4.
function Hyperspace.multiplier(flags)
    flags = flags or 0
    if bit.band(flags, 0x1) ~= 0 then return 0.7 end
    if bit.band(flags, 0x2) ~= 0 then return 1.3 end
    if bit.band(flags, 0x4) ~= 0 then return 1.6 end
    return 1
end

-- A new jump toward a heading (the port's 0 = up), for a class jump-speed multiplier m.
function Hyperspace.startJump(heading, multiplier)
    return { phase = "brake", heading = heading % 360, m = multiplier or 1, frames = 0, ticks = 0 }
end

local function headingGap(a, b)
    local gap = math.abs(a - b) % 360
    return math.min(gap, 360 - gap)
end

-- One game step of the player's jump-out. state is FlightMotion's player state, rates its rates.
-- seconds: a real-time clock. The original's timers are TickCount, so they run on real time whatever the
-- frame rate; without a clock, a step counts as 2 ticks (30 steps a second).
-- Returns "brake", "start" (the step braking ended: play Warp Up), "warp", or "exit" (arrive now).
function Hyperspace.jumpStep(jump, state, rates, frame, seconds)
    if FlightSmooth then FlightSmooth.mark(state) end
    local rules = Hyperspace.jump
    if jump.phase == "brake" then
        if math.abs(state.vx) >= rules.stopSpeed or math.abs(state.vy) >= rules.stopSpeed then
            -- Turn against the velocity and thrust once facing it, as the reverse key does.
            local target = FlightMotion.reverseTarget(state.vx, state.vy)
            local aligned = target ~= nil and headingGap(state.heading, target) <= rates.turn
            if aligned then state.heading = target end
            FlightMotion.step(state, rates, frame, 0, aligned, not aligned, false, true)
            return "brake"
        end
        jump.phase, jump.frames, jump.ticks, jump.clock, jump.started = "warp", 2, 0, seconds, true
    end
    if seconds and jump.clock then jump.ticks = (seconds - jump.clock) * 60 end
    -- Stopped: the jump counts frames, damps the velocity and turns the ship to the destination's bearing.
    jump.frames = jump.frames + 1
    state.vx, state.vy = state.vx * rules.damping, state.vy * rules.damping
    state.heading = FlightMotion.turnToward(state.heading, jump.heading, rates.turn, true)
    FlightMotion.step(state, rates, frame, 0, false, false, false, true)
    if headingGap(state.heading, jump.heading) <= rates.turn then
        -- The push moves the position, not the velocity, so it ends with the jump.
        local push = jump.m * jump.ticks / rules.pushDivisor - rules.pushDelay / jump.m
        if push > 0 then
            local radians = math.rad(state.heading)
            state.x, state.y = state.x + math.sin(radians) * push, state.y - math.cos(radians) * push
        end
    end
    local started = jump.started
    jump.started = false
    if not (seconds and jump.clock) then jump.ticks = jump.ticks + rules.ticksPerStep end
    if jump.frames > rules.minimumFrames and jump.ticks >= rules.exitTicks / jump.m then return "exit" end
    return started and "start" or "warp"
end
