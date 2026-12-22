-- WP6.3: the player's cloaking device. The cloak key: CODE 1 +0x25952 (PowerPC 0x10027830). On: CODE 1
-- +0x2E3F4 (PowerPC 0x1005D3C4). Off: +0x2E4FE (0x1005D52C). The flag the AI reads is pilot.playerCloaked
-- (A5+0x3312B in the original; ai.md). What else ends the cloak is wired in main.lua: a hit on the player
-- (the shot-hit routine, CODE 1 +0x0AA30), the start of a jump (+0x22764, +0x227EE) and dying (+0x23E64).
-- While cloaked the player can't fire (FlightWeapons) or land (main.lua's landing refusal).
FlightCloak = { interval = 8, fadeFrames = 12, landingRefusal = "Disengage cloaking device first." }
FlightCloak.__index = FlightCloak

function FlightCloak.new(pilot, sync, loadCue)
    pilot.playerCloaked = false
    return setmetatable({ pilot = pilot, sync = sync, on = loadCue(341), off = loadCue(340), refuse = loadCue(153),
        opacity = 1 }, FlightCloak)
end

function FlightCloak:stop()
    if self.pilot.playerCloaked then self.off:play() end
    self.pilot.playerCloaked = false
end

-- hue: the cloaking outfit's ModVal (stats.cloak), nil without one. down: the cloak key. jumping: a jump has
-- begun. The key acts once per press, and not while dying or jumping.
function FlightCloak:step(ship, frame, hue, down, jumping)
    local pilot = self.pilot
    local condition = pilot.condition
    if jumping or condition.dying then
        self.held = false
        self:stop()
    elseif not down then
        self.held = false
    elseif not self.held then
        self.held = true
        if not hue then
            self.refuse:play()
        elseif pilot.playerCloaked then
            self:stop()
        elseif pilot.fuel <= 0 then
            self.refuse:play()
        else
            pilot.playerCloaked = true
            -- Shields go to zero; damaged armor stays as it is.
            DamageRules.setPool(condition, math.min(0, condition.pool))
            self.sync()
            self.on:play()
        end
    end
    -- Each frame: out of fuel ends the cloak; otherwise every eighth frame costs one unit.
    if pilot.playerCloaked then
        if pilot.fuel <= 0 then
            self:stop()
        elseif frame % FlightCloak.interval == 0 then
            pilot.fuel = math.max(0, pilot.fuel - 1)
        end
    end
    -- Port choice: the original swaps the screen's colour table for the outfit's hue; the port fades the
    -- player's ship instead (PORT-PLAN WP6.3).
    local change = 1 / FlightCloak.fadeFrames
    self.opacity = pilot.playerCloaked and math.max(0, self.opacity - change) or math.min(1, self.opacity + change)
    ship.alpha = self.opacity
end
