-- WP6.37: the rules behind the flight keys the port left out at first: face the target, the nearest ship, the
-- countdown to self-destruction, and the birthday. PowerPC 0x10027830 unless noted.
FlightKeyRules = {
    -- Self-destruct: 360 steps of a 30-step second, counted aloud for the last ten.
    destructSteps = 360, destructSecond = 30, destructAloud = 300,
    destructStarted = "Self-destruct sequence initiated.",
    destructCancelled = "Self-destruct sequence cancelled.",
    destructEnd = "Have a nice day.",
}

-- What the Autopilot key turns the ship to: the target ship, else the selected planet. With both, Option picks the planet.
function FlightKeyRules.face(ship, stellar, option)
    if ship and not (stellar and option) then return ship end
    return stellar
end

-- One step of the sequence. state: nil, or { left }. pressed: the keys went down in this step; held: they are down.
-- Returns the new state, the message to show, its sound, and true when the ship is to blow up.
-- selfDestructRelease: the manual says letting go calls it off, but the original looks at the keys only at the end.
function FlightKeyRules.destruct(state, pressed, held)
    local R = FlightKeyRules
    if not state then
        if pressed then return { left = R.destructSteps }, R.destructStarted, "refuse" end
        return
    end
    if not held and OriginalBehaviour.isFixed("selfDestructRelease") then return nil, R.destructCancelled, "close" end
    state.left = state.left - 1
    if state.left <= 0 then
        if held then return nil, R.destructEnd, nil, true end
        return nil, R.destructCancelled, "close"
    end
    if state.left <= R.destructAloud and state.left % R.destructSecond == 0 then
        local seconds = state.left / R.destructSecond
        return state, ("Self-destruct in %d second%s."):format(seconds, seconds == 1 and "" or "s"), "open"
    end
    return state
end

-- 0x100621A8: on 30 June, each time the frame counter starts again.
function FlightKeyRules.birthday(frame, month, day)
    return month == 6 and day == 30 and frame % DamageRules.counterPeriod == 0
end
