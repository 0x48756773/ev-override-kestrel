-- WP6.21: the autopilot outfit's flight rules. A port addition: the original has no autopilot, so nothing here
-- is read from it. The ship is steered by the AI's own steering (AIRules.steer, ai_steering.lua): maneuver 2
-- (fly to the planet), 1 (stop) and 3 (away from the centre, the AI's way out before a jump), under the
-- player's own turn rate, acceleration and top speed. The routine turns the steering's want, thrust and limit
-- into the three controls the player has (turn, thrust, and a land or jump press).
-- Needs ai_rules.lua, weapon_rules.lua, ai_steering.lua and original_behaviour.lua.
AutopilotRules = {
    -- Landing needs the ship within Docking.radius (60) and under Docking.maxSpeed (45 px/s, 1.5 a frame).
    landRadius = 52,
    landSpeed = 1.2,
    -- Hostile ships this close, or any hit, hand the ship back (flight pixels).
    dangerRadius = 900,
    -- The slowest the ship may approach a planet before the brake test takes over, per frame.
    creep = 0.5,
}

local steer = AIRules.steer
local sqrt, abs = math.sqrt, math.abs
-- The AI's HeadingBetween: 0 is up, clockwise, as the player's heading.
local function bearing(dx, dy) return WeaponRules.headingTo(dx, dy) end

-- The AI's rules, forced to the fixed steering for the call so the 0/359 wrap doesn't stall the player's ship
-- (steerWrap); the original's wrap bug stays for the AI's own ships.
local function steerFixed(world, rec, me)
    OriginalBehaviour.setOverride("steerWrap", true)
    local ok, problem = pcall(steer, world, rec, me)
    OriginalBehaviour.setOverride("steerWrap", nil)
    if not ok then error(problem, 0) end
end

local function newWorld()
    return { ships = {}, planets = {}, classes = {}, missions = {}, weapons = {}, tick = function() return 0 end,
        random = function() return 0 end, rating = 0, frameCounter = 0 }
end

-- mode: "land" (to the selected planet) or "route" (along the plotted route, jumping at each step).
function AutopilotRules.new(mode)
    return { mode = mode, retro = nil, landPresses = 0, world = newWorld() }
end

local function angleBetween(a, b)
    local d = abs(a - b) % 360
    return d > 180 and 360 - d or d
end

-- v = { x, y, vx, vy, heading, turn, accel, speed, pool, hostiles = { {x, y}, ... }, fuel... }
--   land mode: target = { x, y } (the planet), landBlocker = text or nil (why the planet can't take the ship)
--   route mode: routeNext = id or nil, jumpBlocker = text or nil, fly = true when the blocker is only the
--   no-jump zone, warping = true during the jump
-- Returns controls { turn = -1|0|1, thrust = bool, land = bool, jump = bool }, or nil and the reason it stopped.
function AutopilotRules.step(state, v)
    if state.pool and v.pool < state.pool then return nil, "Under fire. Autopilot off." end
    state.pool = v.pool
    for _, ship in ipairs(v.hostiles or {}) do
        local dx, dy = ship.x - v.x, ship.y - v.y
        if dx * dx + dy * dy <= AutopilotRules.dangerRadius ^ 2 then return nil, "Hostile ships close. Autopilot off." end
    end
    local controls = { turn = 0, thrust = false, land = false, jump = false }
    if v.warping then return controls end
    local world = state.world
    local rec = { slot = 0, ai = 0, leader = -1, target = -1, dest = 0, maneuver = 0, x = v.x, y = v.y,
        vx = v.vx, vy = v.vy, heading = v.heading, want = v.heading, thrust = 0, limit = 0, fire = false,
        jump = 0, present = true, weapons = {} }
    world.ships[0] = rec
    local speed = sqrt(v.vx * v.vx + v.vy * v.vy)

    if state.mode == "land" then
        if v.landBlocker then return nil, v.landBlocker .. " Autopilot off." end
        local dx, dy = v.target.x - v.x, v.target.y - v.y
        local distance = sqrt(dx * dx + dy * dy)
        world.planets[0] = v.target
        if distance <= AutopilotRules.landRadius and speed <= AutopilotRules.landSpeed then
            state.landPresses = state.landPresses + 1
            if state.landPresses > 3 then return nil, "Can't land. Autopilot off." end
            controls.land = true
            return controls
        end
        state.landPresses = 0
        -- Brake in time to stop at the planet: the speed from which half the acceleration stops the ship
        -- within the distance left. Braking goes on until the ship is well below that. A ship drifting
        -- sideways of the planet stops first and sets off again, as the AI's own stop maneuver would.
        local limit = sqrt(2 * 0.5 * v.accel * math.max(distance - 40, 0)) + AutopilotRules.creep
        local drifting = speed > 0.6 and angleBetween(bearing(v.vx * 100, v.vy * 100), bearing(dx, dy)) > 35
        if not state.retro then
            if speed > limit then state.retro = "brake" elseif drifting then state.retro = "drift" end
            if distance <= AutopilotRules.landRadius and speed > AutopilotRules.landSpeed then state.retro = "brake" end
        elseif state.retro == "brake" and speed < 0.6 * limit and distance > AutopilotRules.landRadius then
            state.retro = nil
        elseif speed <= math.max(0.25, 2 * v.accel) and (state.retro == "drift" or distance > AutopilotRules.landRadius) then
            state.retro = nil
        end
        if state.retro then
            -- The steering's stop maneuver damps the ship's speed by script (ai.md), which the player's ship
            -- can't be given, so the stop is flown with the engine alone: face against the motion and burn.
            local want = (bearing(v.vx * 100, v.vy * 100) + 180) % 360
            local difference = (want - v.heading + 540) % 360 - 180
            if abs(difference) >= v.turn * 0.5 then controls.turn = difference > 0 and 1 or -1 end
            controls.thrust = abs(difference) < v.turn + 1 and speed > v.accel
            return controls
        end
        rec.maneuver = 2
    else
        if v.routeNext == nil then return nil, "Route complete. Autopilot off." end
        if v.jumpBlocker and not v.fly then return nil, v.jumpBlocker .. ". Autopilot off." end
        if not v.jumpBlocker then
            controls.jump = true
            return controls
        end
        rec.maneuver = 3
    end

    steerFixed(world, rec, { turn = v.turn, accel = v.accel, speed = v.speed, targetTurn = 0 })
    -- A turn the ship can make in one step exactly isn't asked for twice.
    local difference = (rec.want - v.heading + 540) % 360 - 180
    if abs(difference) >= v.turn * 0.5 then controls.turn = difference > 0 and 1 or -1 end
    -- The steering's limit is the ship's top speed unless it asks for a slower cap (near a planet).
    local capped = rec.limit > 0 and rec.limit < v.speed
    controls.thrust = rec.thrust > 0 and (not capped or speed < rec.limit)
    return controls
end
