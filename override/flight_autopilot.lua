-- WP6.21: the autopilot outfit in flight (a port addition; the rules are autopilot_rules.lua). The ship needs the
-- outfit and the port's own outfits on (OutfitRules.portOutfitsOn). Shift and the Land key fly the ship to the
-- selected planet and land; Shift and the Jump key fly the plotted route, jumping at each step. The player's
-- own controls come back at once on any flight key, and the routine hands the ship back by itself when hostile
-- ships come close, the ship is hit, or the way is blocked.
--
-- env (closures over main.lua's locals): scene, bindings(), stats(), position(), motion(), rates(), target(),
-- landBlocker(object), askLanding(object), route(), jumpBlocker(), warping(), landed(), pool(), hostiles(), dying(), notice(text).
FlightAutopilot = { state = nil, previous = { land = false, jump = false } }

local function down(env, key) return key ~= nil and Preferences.down(env.scene, key) end

local function shift(env)
    -- The engine names only the left modifier keys (main.lua's key handling says the same).
    return env.scene:keyDown(Key.LeftShift)
end

function FlightAutopilot.stop(text, env)
    if FlightAutopilot.state and text and env then env.notice(text) end
    FlightAutopilot.state = nil
end

function FlightAutopilot.active() return FlightAutopilot.state ~= nil end

-- Starts the autopilot, or says why not (a notice on the status line) and returns false.
function FlightAutopilot.engage(env, mode)
    if FlightAutopilot.state then return false end
    if not (env.stats().autopilot and OutfitRules.portOutfitsOn()) or env.landed() or env.dying() then return false end
    if mode == "land" then
        local object = env.target()
        local blocker = not object and "No stellar target." or env.landBlocker(object)
        if blocker then
            env.notice(blocker)
            return false
        end
    elseif not env.route() then
        env.notice("Select a destination.")
        return false
    end
    FlightAutopilot.state = AutopilotRules.new(mode)
    env.notice(mode == "land" and "Autopilot: landing." or "Autopilot: flying the route.")
    return true
end

-- raw: the player's controls this frame, { left, right, thrust, reverse, jump, land }. Returns the controls
-- to fly with, in the same fields.
function FlightAutopilot.update(env, raw)
    local previous = FlightAutopilot.previous
    local landEdge, jumpEdge = raw.land and not previous.land, raw.jump and not previous.jump
    previous.land, previous.jump = raw.land, raw.jump
    local state = FlightAutopilot.state
    local have = env.stats().autopilot and OutfitRules.portOutfitsOn()
    if state and (not have or env.landed() or env.dying()) then
        FlightAutopilot.state, state = nil, nil
    end
    local bindings = env.bindings()
    -- Any flight key hands the ship back, and the key's own action goes on from there.
    if state then
        local manual = raw.left or raw.right or raw.thrust or raw.reverse or landEdge or jumpEdge
            or down(env, bindings.afterburner) or down(env, bindings.primaryFire) or down(env, bindings.secondaryFire)
        if manual then
            FlightAutopilot.stop("Autopilot off.", env)
            return raw
        end
    elseif (landEdge or jumpEdge) and shift(env) and FlightAutopilot.engage(env, landEdge and "land" or "route") then
        state = FlightAutopilot.state
        raw = { left = false, right = false, thrust = false, reverse = false, jump = false, land = false }
    end
    if not state then return raw end

    local motion, rates = env.motion(), env.rates()
    local view = { x = motion.x, y = motion.y, vx = motion.vx, vy = motion.vy, heading = motion.heading,
        turn = rates.turn, accel = rates.acceleration, speed = rates.speed, pool = env.pool(),
        hostiles = env.hostiles(), warping = env.warping() }
    if state.mode == "land" then
        local object = env.target()
        if not object then
            FlightAutopilot.stop("Autopilot off.", env)
            return raw
        end
        view.target = { x = object.fields.xPos, y = object.fields.yPos }
        view.landBlocker = env.landBlocker(object)
        -- WP6.39: it asks for landing clearance on the way, and again if that runs out.
        if not view.landBlocker then env.askLanding(object) end
    else
        view.routeNext = env.route()
        view.jumpBlocker = env.jumpBlocker()
        -- Only the no-jump zone is a matter of flying on.
        view.fly = view.jumpBlocker ~= nil and view.jumpBlocker:find("^Fly beyond") ~= nil
    end
    local controls, reason = AutopilotRules.step(state, view)
    if not controls then
        FlightAutopilot.stop(reason, env)
        return raw
    end
    return { left = controls.turn < 0, right = controls.turn > 0, thrust = controls.thrust, reverse = false,
        jump = controls.jump, land = controls.land }
end
