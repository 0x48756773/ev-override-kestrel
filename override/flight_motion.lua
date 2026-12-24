-- RE2/RE3 motion rules. Simulation values use pixels and degrees per game step.
FlightMotion = {}

local hasFFI, ffi = pcall(require, "ffi")
local float = hasFFI and ffi.new("float[1]")
local function single(value)
    if not float then return value end
    float[0] = value
    return float[0]
end
FlightMotion.singlePrecision = hasFFI

local sin, cos, atan = {}, {}, {}
-- CODE 1 +0x29A60 uses this radians-per-degree constant to build the trig tables.
local radiansPerDegree = 0.01745329
for heading = 0, 359 do
    local radians = single(heading * radiansPerDegree)
    sin[heading], cos[heading] = single(math.sin(radians)), single(math.cos(radians))
end
for index = 0, 1023 do atan[index] = math.floor(math.deg(math.atan(index / 100))) end
atan[100] = 44

function FlightMotion.rates(class, stats, standardBonus, skill)
    local fields = class.fields
    stats, skill = stats or fields, skill or 1
    local speed = single(fields.Speed / 100) + (stats.Speed - fields.Speed) / 100
    local acceleration = single(fields.Accel / 10000) + (stats.Accel - fields.Accel) / 10000
    return {
        speed = single(speed * skill * (standardBonus and 1.5 or 1)),
        acceleration = single(2 * acceleration * skill),
        turn = fields.Maneuver > 0 and math.max(1, math.floor(stats.Maneuver)) or 0,
        afterburner = stats.outfitAfterburner,
    }
end

function FlightMotion.skill(class, random)
    local variance = class.payload and #class.payload < 114 and 10 or class.fields.SkillVar or 10
    variance = math.max(1, math.min(50, variance))
    -- The original random draw is zero-based. SpawnRules' injected source starts at 1.
    return single(0.01 * (99 - variance + random(2 * variance + 1)))
end

-- Limit this to one step per rendered update when the engine falls behind.
function FlightMotion.tick(clock, dt)
    local period = 1 / DamageRules.framesPerSecond
    clock.remainder = (clock.remainder or 0) + math.min(dt, period)
    if clock.remainder + 1e-9 < period then return end
    clock.remainder = math.max(0, clock.remainder - period)
    clock.frame = (clock.frame or 0) + 1
    return period
end

function FlightMotion.direction(dx, dy)
    local a, b = -single(dx), -single(dy)
    local aa, bb = math.abs(a), math.abs(b)
    if aa == 0 and bb == 0 then return 0 end
    local ratio = single(math.min(aa, bb) / math.max(aa, bb))
    local t = atan[math.min(1023, math.floor(single(100 * ratio)))]
    if aa < bb then t = 90 - t end
    if a < 0 then
        t = b < 0 and 180 + t or 180 - t
    elseif b < 0 then
        t = -t
    end
    return (t - 90) % 360
end

function FlightMotion.reverseTarget(vx, vy)
    if math.abs(vx) < 0.05 and math.abs(vy) < 0.05 then return end
    return (FlightMotion.direction(single(100 * vx), single(100 * vy)) + 180) % 360
end

function FlightMotion.turnToward(heading, target, step, snap)
    if step == 0 then return heading end
    local delta = target - heading
    if math.abs(delta) < step then return snap and target or heading end
    return (heading + (delta % 360 > 180 and -step or step)) % 360
end

local function accelerateAxis(velocity, direction, acceleration, speed)
    local impulse = single(direction * acceleration)
    if math.abs(velocity) < math.abs(single(direction * speed))
       or (velocity >= 0) ~= (impulse >= 0) then
        return single(velocity + impulse)
    end
    return velocity
end

local function thrustStep(state, dx, dy, acceleration, speed)
    state.vx = accelerateAxis(state.vx, dx, acceleration, speed)
    state.vy = accelerateAxis(state.vy, dy, acceleration, speed)
end

local function clampVelocity(state, limit)
    state.vx = math.max(-limit, math.min(limit, state.vx))
    state.vy = math.max(-limit, math.min(limit, state.vy))
end

function FlightMotion.knockback(body, class, sourceX, sourceY, impact)
    local state = body.motion
    local heading = FlightMotion.direction(single(state.x - sourceX), single(state.y - sourceY))
    local fields = class.fields
    thrustStep(state, sin[heading], -cos[heading], single(single(impact) / single(fields.Mass)),
        single(fields.Speed / 100))
    clampVelocity(state, body.rates.speed)
end

function FlightMotion.drift(state)
    if FlightSmooth then FlightSmooth.mark(state) end
    state.x, state.y = single(state.x + state.vx), single(state.y + state.vy)
end

-- face: a heading to turn to, for the Autopilot key (WP6.37). The turn keys come first.
function FlightMotion.step(state, rates, frame, turn, thrust, reverse, burner, player, face)
    if FlightSmooth then FlightSmooth.mark(state) end
    local target = reverse and FlightMotion.reverseTarget(state.vx, state.vy)
    if target and target ~= state.heading then
        state.heading = FlightMotion.turnToward(state.heading, target, rates.turn, not player)
    elseif face and turn == 0 and not target then
        state.heading = FlightMotion.turnToward(state.heading, face, rates.turn, false)
    else
        state.heading = (state.heading + turn * rates.turn) % 360
    end
    local dx, dy = sin[state.heading], -cos[state.heading]
    -- WP4.1's tractor and WP4.3's 511 marker can alter rates before applying thrust.
    if thrust then
        thrustStep(state, dx, dy, rates.acceleration, rates.speed)
    end
    if player then
        clampVelocity(state, state.limit)
    end
    FlightMotion.drift(state)
    if player then
        -- CODE 1 +0x23B1C–0x23CC2, in the RE4 player harness: after position
        -- integration and before the burner/limit update. The push leaves heading alone.
        if math.abs(state.y) > 20000 or (math.abs(state.x) > 20000 and OriginalBehaviour.isFixed("edgePush")) then
            local heading = FlightMotion.direction(-state.x, -state.y)
            thrustStep(state, sin[heading], -cos[heading], single(1.1 * rates.acceleration), single(0.1 * rates.speed))
        end
        state.x = math.max(-20256, math.min(20256, state.x))
        state.y = math.max(-20256, math.min(20256, state.y))
        if burner and rates.afterburner and state.fuel > 0 then
            state.limit = single(1.8 * rates.speed)
            local impulse = single(2.75 * rates.acceleration)
            state.vx, state.vy = single(state.vx + dx * impulse), single(state.vy + dy * impulse)
            if frame % 4 == 0 then state.fuel = math.max(0, single(state.fuel - 5)) end
            return true
        end
        state.limit = math.max(rates.speed, single(state.limit - single(0.4 * rates.acceleration)))
    end
    return thrust
end

-- The Kestrel world still owns hitboxes. Its bodies remain stationary between
-- Lua steps; the adapter publishes the simulated position and heading to them.
local methods = {}
local bodyAccess = {
    __index = function(body, key)
        local state = body.motion
        if key == "velocity" then
            local rate = DamageRules.framesPerSecond
            return Point(state.vx * rate, state.vy * rate)
        elseif key == "speed" then
            return single(math.sqrt(state.vx ^ 2 + state.vy ^ 2) * DamageRules.framesPerSecond)
        end
        return methods[key] or body.physics[key]
    end,
    __newindex = function(body, key, value)
        if key == "velocity" then
            local rate = DamageRules.framesPerSecond
            body.motion.vx, body.motion.vy = single(value.x / rate), single(value.y / rate)
            return
        elseif key == "position" then
            -- A placed body is drawn where it is put, not moved there smoothly (WP6.18).
            body.motion.x, body.motion.y, body.motion.smoothFrame = value.x, value.y, nil
        elseif key == "rotation" then
            body.motion.heading = math.floor(value.degrees + 90.5) % 360
        end
        body.physics[key] = value
    end,
}

function FlightMotion.attach(physics)
    return setmetatable({ physics = physics, rates = false, motion = {
        x = physics.position.x, y = physics.position.y, heading = 0, vx = 0, vy = 0,
    } }, bodyAccess)
end

function methods:halt()
    self.motion.vx, self.motion.vy = 0, 0
end

function methods:applyForce(force, ignoreMaximum)
    local state, rate = self.motion, DamageRules.framesPerSecond
    local vx, vy = state.vx + force.x / rate, state.vy + force.y / rate
    if not ignoreMaximum then
        local magnitude = math.sqrt(vx ^ 2 + vy ^ 2)
        if magnitude > self.rates.speed then
            local scale = self.rates.speed / magnitude
            vx, vy = vx * scale, vy * scale
        end
    end
    state.vx, state.vy = single(vx), single(vy)
end

function methods:forceVectorValue(speed)
    return self.physics:forceVectorValue(speed)
end

function FlightMotion.applyStats(body, class, stats, standardBonus, skill)
    local rates = FlightMotion.rates(class, stats, standardBonus, skill)
    local rate = DamageRules.framesPerSecond
    body.rates, body.motion.limit = rates, rates.speed
    -- Kestrel's setters expect units per 60 Hz engine tick.
    body.maximumSpeed = rates.speed * rate / 60
    body.acceleration = rates.acceleration * rate ^ 2 / 60
    body.rotationSpeed = AngularDifference(rates.turn * rate / 60)
end

function FlightMotion.move(body, frame, turn, thrust, reverse, burner, pilot, disabled, face)
    local state, heading = body.motion, body.motion.heading
    local thrusting = false
    if disabled then
        if not pilot then
            local damping = single(0.995)
            state.vx, state.vy = single(state.vx * damping), single(state.vy * damping)
        end
        FlightMotion.drift(state)
    else
        if pilot then state.fuel = pilot.fuel end
        thrusting = FlightMotion.step(state, body.rates, frame, turn, thrust, reverse, burner, pilot ~= nil, face)
        if pilot then pilot.fuel = state.fuel end
    end
    if state.heading ~= heading then body.physics.rotation = Angle((state.heading - 90) % 360) end
    body.physics.position = Point(state.x, state.y)
    return thrusting
end
