-- WP6.37: the original's flight keys that the port left out at first: Autopilot (turns the ship to its target), Hyper
-- Mode, Nav Off, Weapon Safety and self-destruct. Closest Target and the way back through the secondary weapons are in
-- CombatPanel:input. Rules: FlightKeyRules. The status line's messages follow FlightMessages' switch for the checks.
--
-- env (closures over main.lua's locals): scene, bindings(), panel, comms, messages, pilot, motion(), stellar(),
-- setStellar(object), route, setRoute(ids), linked(id), destroy().
FlightKeys = { held = {} }
FlightKeys.__index = FlightKeys

function FlightKeys.new(env)
    return setmetatable({ env = env, held = {} }, FlightKeys)
end

function FlightKeys:down(action)
    return Preferences.down(self.env.scene, self.env.bindings()[action])
end

-- True in the update that the key goes down in.
function FlightKeys:pressed(action)
    local down = self:down(action)
    local pressed = down and not self.held[action]
    self.held[action] = down
    return pressed
end

-- Once an update, in flight and not during a jump.
function FlightKeys:input()
    local env = self.env
    local navOff, hyperMode, safety = self:pressed("navOff"), self:pressed("hyperMode"), self:pressed("weaponSafety")
    if navOff then
        -- Port: the route is kept aside, so that Hyper Mode brings it back as the original's planned route does.
        if env.route[1] then
            self.parked = {}
            for index, id in ipairs(env.route) do self.parked[index] = id end
        end
        env.setRoute({})
        env.setStellar(nil)
        env.panel.nav, env.comms.clearance = nil, nil
    end
    if hyperMode then
        env.setStellar(nil)
        if not env.route[1] and self.parked and env.linked(self.parked[1]) then env.setRoute(self.parked) end
        self.parked = nil
        env.panel.nav = "hyperspace"
    end
    if safety then env.panel.secondary = nil end
    if navOff or hyperMode or safety then env.comms.cues.open:play() end
end

-- The heading that the Autopilot key asks for, or nil.
function FlightKeys:face()
    local env = self.env
    if not self:down("faceTarget") then return end
    local ship, stellar = env.panel.target, env.stellar()
    local to = FlightKeyRules.face(ship and { x = ship.body.motion.x, y = ship.body.motion.y },
        stellar and { x = stellar.fields.xPos, y = stellar.fields.yPos }, env.scene:keyDown(Key.LeftAlt))
    if not to then return end
    local motion = env.motion()
    return FlightMotion.direction(to.x - motion.x, to.y - motion.y)
end

-- Shift stands in for Command, as it does for Jettison.
function FlightKeys:destructHeld()
    return self.env.scene:keyDown(Key.LeftShift) and self:down("selfDestruct")
end

-- Once a game step, while flying. jumping: a jump has begun.
function FlightKeys:step(frame, jumping)
    local env = self.env
    local condition = env.pilot.condition
    if condition.dying or condition.destroyed then self.sequence = nil; return end
    local held = self:destructHeld()
    local text, cue, destroyed
    self.sequence, text, cue, destroyed = FlightKeyRules.destruct(self.sequence, held and not self.destructKey, held)
    self.destructKey = held
    if text then env.comms:showNotice(text, 40, cue) end
    if destroyed then env.destroy(); return end
    if not env.comms.noticeText and not jumping then
        local today = os.date("*t")
        if FlightKeyRules.birthday(frame, today.month, today.day) then env.messages:show("Happy birthday Matt", 5) end
    end
end
