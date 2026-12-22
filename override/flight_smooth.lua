-- WP6.18: smooth motion. The game keeps its 30 steps a second (DamageRules.framesPerSecond). Between steps the
-- display draws ships, shots and the camera part of the way from where they were at the previous step to where
-- they are now, so motion is smooth on 60-144 Hz screens. Only drawn positions change: the game never reads
-- them, so the simulation, the checks and saved pilots are unchanged. The picture runs at most one step
-- (1/30 s) behind the game.
FlightSmooth = {
    enabled = os.getenv("EVO_SMOOTH") ~= "off",
    -- The game step being drawn towards (the flight clock's frame).
    frame = 0,
    -- How far the display is between the previous step and this one: 0 at the previous step, 1 at this one.
    alpha = 1,
    -- A move longer than this in one step is a jump (arrival, a new system, a spawn): drawn at once.
    snapDistance = 200,
}

-- Called when the flight clock starts a game step.
function FlightSmooth.beginStep(frame)
    FlightSmooth.frame = frame
end

-- Called before a step changes a motion state's x, y or heading. Only the first call in a step counts.
function FlightSmooth.mark(state)
    if state.smoothFrame ~= FlightSmooth.frame then
        state.smoothFrame = FlightSmooth.frame
        state.fromX, state.fromY, state.fromHeading = state.x, state.y, state.heading
    end
end

-- Sets alpha from the flight clock: the time since the last step as a fraction of a step.
function FlightSmooth.setTime(remainder, period)
    if not FlightSmooth.enabled or not period or period <= 0 then
        FlightSmooth.alpha = 1
    else
        FlightSmooth.alpha = math.max(0, math.min(1, (remainder or 0) / period))
    end
end

local function moving(state)
    return FlightSmooth.alpha < 1 and state.smoothFrame == FlightSmooth.frame and state.fromX ~= nil
end

-- Where to draw a motion state (anything with x and y).
function FlightSmooth.position(state)
    if not moving(state) then return state.x, state.y end
    local dx, dy = state.x - state.fromX, state.y - state.fromY
    if dx * dx + dy * dy > FlightSmooth.snapDistance ^ 2 then return state.x, state.y end
    local a = FlightSmooth.alpha
    return state.fromX + dx * a, state.fromY + dy * a
end

-- Which way to draw a motion state facing, in degrees, turning the short way round.
function FlightSmooth.heading(state)
    local heading = state.heading
    if heading == nil or state.fromHeading == nil or not moving(state) then return heading end
    local gap = (heading - state.fromHeading + 180) % 360 - 180
    return (state.fromHeading + gap * FlightSmooth.alpha) % 360
end

-- The camera: the player's drawn position, as a table with x and y.
function FlightSmooth.camera(state)
    local x, y = FlightSmooth.position(state)
    return { x = x, y = y }
end
