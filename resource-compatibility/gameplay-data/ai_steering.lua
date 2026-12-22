-- WP4.3b: steering and the ship step for ships other than the player. Steering turns a maneuver into a
-- target heading, thrust, speed limit and weapon choice; the ship step turns, moves, recharges and fires.
-- Rules: reverse-engineering/findings/ai.md, "Steering" to "Other ships' fire" (CODE 1 +0x3BB4, +0x6A5C,
-- +0x6CAC, +0x6EC4, +0x1C418). The RE harness ran both on the 68k; test_ai_rules.lua replays its cases.
-- Bugs behind OriginalBehaviour keys: steerWrap, npcArcWrap, turretBlindArg, turretAmmo, homingCancelsTurret,
-- and angleOff180 through WeaponRules.angleOff.
--
-- Needs ai_rules.lua and weapon_rules.lua. The world adds:
--   weapons[i]          0-based weapon table: count, massDmg, energyDmg, guidance, ammoType, sound, prox,
--                       flags, seeker, speed (single, per frame), reload (single)
--   classes[c]          adds mass, jumpMult, gunX, fuelRegen
--   missions[i]         adds word06, word0E, word36 (ai.md, maneuver 4)
--   rating              the player's kill score (A5+0x83F4E)
--   frameCounter        the frame counter the recharge tests (A5+0x3348A)
--   frameWidth(ship)    the width of the ship's sprite frame for its heading
--   bearingFlags(h)     optional: the Flags the original's turret picker reads for bearing h (turretBlindArg)
--   hooks: launchFighters(ship), fighterDocked(ship, carrier, bay), createFighter(ship, bay), shot(ship, target, slot),
--          beam(ship, target, slot, heading, centred, xOffset), fireSound(ship, slot), escortDropped(ship),
--          escortsChanged(), statusChanged()
local band, bor = bit.band, bit.bor
local single, headingTo, along = WeaponRules.single, WeaponRules.headingTo, WeaponRules.along
local sinTable, cosTable = WeaponRules.sin, WeaponRules.cos
local NONE = AIRules.none
local NO_SLOT = { count = 0, ammo = 0, reload = 0 }

local function fixed(key) return OriginalBehaviour.isFixed(key) end
local function S(w, s) return w.ships[s] or NONE end
local function call(w, name, ...)
    local hook = w[name]
    if hook then return hook(...) end
end
local function trunc(v) return v >= 0 and math.floor(v) or math.ceil(v) end
local function word(v)
    v = v % 65536
    return v >= 32768 and v - 65536 or v
end
local function slotOf(ship, i) return ship.weapons and ship.weapons[i] or NO_SLOT end
local function trueAngle(a, b)
    local d = math.abs(a - b) % 360
    return math.min(d, 360 - d)
end

-- HeadingBetween(x1, y1, x2, y2): the bearing from the first point to the second.
local function hb(x1, y1, x2, y2) return headingTo(x2 - x1, y2 - y1) end
local function toward(a, b) return hb(a.x, a.y, b.x, b.y) end
local function vdir(vx, vy) return hb(0, 0, single(100 * vx), single(100 * vy)) end
local function scale(ship, k)
    ship.vx, ship.vy = single(ship.vx * k), single(ship.vy * k)
end
local K94, K95, K995 = single(0.94), single(0.95), single(0.995)

-- The facing test's difference (steerWrap): raw in the original.
local function off(ship)
    if fixed("steerWrap") then return trueAngle(ship.want, ship.heading) end
    return math.abs(ship.want - ship.heading)
end
local function facing(ship, me) return off(ship) < me.turn + 1 end

-- Guidance 7 and 8 arcs (npcArcWrap): raw difference mod 360 in the original.
local function arcOff(g, h, head)
    local centre = g == 7 and head or (head + 180) % 360
    if fixed("npcArcWrap") then return trueAngle(h, centre) end
    return math.abs(h - centre) % 360
end

-- CanFire (+0x2EEA8): ammunition, or fuel for AmmoType -1000 and below.
local function canFire(w, ship, i)
    local at = w.weapons[i].ammoType
    if at < 0 or slotOf(ship, i).ammo > 0 then
        return not (at < -999 and ship.fuel < math.abs(at) - 1000)
    end
    return false
end

-- The agile-target rule (+0x314A8).
local function fastOk(W, targetTurn)
    if band(W.flags, 0x8) ~= 0 and targetTurn > 3 then return false end
    local kind = 0
    if W.guidance == 1 then
        kind = 1 + (band(W.seeker, 0x1000) ~= 0 and 2 or 0) + (band(W.seeker, 0x2000) ~= 0 and 4 or 0)
    end
    return not (kind <= 2 and targetTurn > 3)
end

-- Overkill (+0x12A24): incoming damage at least 1.05 x the pool's size (a pool in armor counts by its
-- magnitude, so a pool of exactly 0 is always overkill). The 68k's extended 1.05 is a hair low, so an exact
-- multiple counts; integers keep that exact.
local function overkill(T) return 20 * T.incoming >= 21 * math.abs(T.pool) end

local function dist2(a, b)
    local dx, dy = math.abs(single(a.x - b.x)), math.abs(single(a.y - b.y))
    return single(dx * dx + single(dy * dy))
end

local function damageOf(W, k) return math.max(k == 1 and W.massDmg or W.energyDmg, 1) end

-- Turrets (+0x6A5C): Guidance 3, 4, 7 and 8.
local function pickTurret(w, ship)
    local t = ship.target
    local T = S(w, t)
    if t == -1 or not T.present then return end
    local best, pick = { 0, 0 }, { -1, -1 }
    local head, classFlags = ship.heading, w.classes[ship.class].flags
    for i = 0, 63 do
        if slotOf(ship, i).count > 0 then
            local W = w.weapons[i]
            local g = W.guidance
            if g == 3 or g == 4 or g == 7 or g == 8 then
                local h = toward(ship, T)
                local ok = true
                if g == 7 or g == 8 then ok = arcOff(g, h, head) < 46 end
                local flags
                if fixed("turretBlindArg") then
                    flags = W.flags
                elseif w.bearingFlags then
                    flags = w.bearingFlags(h)
                else
                    flags = h < 64 and w.weapons[h] and w.weapons[h].flags or 0
                end
                if WeaponRules.blindSpot(head, h, flags, classFlags) then ok = false end
                if canFire(w, ship, i) and ok then
                    for k = 1, 2 do
                        local v = damageOf(W, k)
                        if best[k] < v then best[k], pick[k] = v, i end
                    end
                end
            end
        end
    end
    if T.pool < 0 then pick[2] = pick[1] end
    if pick[2] ~= -1 then ship.weaponSlot, ship.fire = pick[2], true end
end

-- Homing weapons (+0x6CAC): the first Guidance 1 weapon in range.
local function pickHoming(w, ship, me)
    local t = ship.target
    local T = S(w, t)
    if t == -1 or ship.system ~= T.system or not T.present or overkill(T) then return end
    local d2 = dist2(ship, T)
    local pick = -1
    for i = 0, 63 do
        local slot, W = slotOf(ship, i), w.weapons[i]
        if slot.count > 0 and (slot.ammo > 0 or slot.ammo == -1) and W.guidance == 1 and fastOk(W, me.targetTurn)
           and canFire(w, ship, i) then
            local r = single(1.5 * single(W.speed * W.count))
            if 0.95 * d2 <= single(r * r) then
                pick = i
                break
            end
        end
    end
    if pick == -1 then
        if not fixed("homingCancelsTurret") then ship.fire = false end
    else
        ship.weaponSlot, ship.fire = pick, true
    end
end

-- Forward guns (+0x6EC4): Guidance -1, 0 and 6, loaded and ready. The previous slot fires again when none
-- qualifies (kept in both settings, ai.md).
local function pickForward(w, ship)
    local t = ship.target
    local T = S(w, t)
    if t == -1 or ship.system ~= T.system or not T.present then return end
    local best, pick = { 0, 0 }, { -1, -1 }
    local fuel = ship.fuel
    for i = 0, 63 do
        local slot, W = slotOf(ship, i), w.weapons[i]
        local at, g = W and W.ammoType or 0, W and W.guidance or 99
        local loaded = (slot.ammo > 0 and at > -1000) or (math.abs(at) - 1000 <= fuel and at < -999) or at == -1
        if slot.count > 0 and loaded and (g == -1 or g == 0 or g == 6) and canFire(w, ship, i) and slot.reload <= 0 then
            for k = 1, 2 do
                local v = damageOf(W, k)
                if g == 6 and W.prox > 0 then
                    local lim = 2.5 * W.prox
                    if lim <= math.abs(single(ship.x - T.x)) and lim <= math.abs(single(ship.y - T.y)) and best[k] < v then
                        best[k], pick[k] = v, i
                    end
                elseif best[k] < v then
                    best[k], pick[k] = v, i
                end
            end
        end
    end
    if T.pool < 0 then pick[2] = pick[1] end
    if pick[2] >= 0 then ship.weaponSlot = pick[2] end
    if ship.weaponSlot ~= -1 then ship.fire = true end
end

-- +0x9EF4: an escort of the player with a target uses its turrets, or drops a target that has gone.
local function escortFire(w, ship)
    local t = ship.target
    if ship.leader == 0 and ship.ai == 6 and t ~= -1 then
        if not S(w, t).present then ship.target = -1 else pickTurret(w, ship) end
    end
end

local function tdiff(a, b) return math.abs(trunc(single(a - b))) end

local function chargeTest(w, ship, T)
    if not ship.charge then return end
    if tdiff(ship.x, T.x) > 82 and tdiff(ship.y, T.y) > 82
       and WeaponRules.angleOff(ship.heading, toward(ship, T)) < 31 then
        ship.maneuver = 17
    end
end

-- Maneuvers 9 and 11: close in on the target, or the destination when there is no target.
local function approach(w, ship, me, eleven)
    local t = ship.target
    local D = S(w, t < 0 and ship.dest or t)
    local x, y = ship.x, ship.y
    local h = toward(ship, D)
    if math.abs(single(x - D.x)) > 360 or math.abs(single(y - D.y)) > 360 then
        ship.want = h
    else
        local vx, vy = ship.vx, ship.vy
        local vh = vdir(vx, vy)
        local turned = fixed("steerWrap") and trueAngle(vh, h) or math.abs(vh - h)
        if turned > 15 then
            local px, py = along(0, 0, h, me.speed)
            local dx, dy = single(px - vx), single(py - vy)
            if math.abs(dx) > 0.35 or math.abs(dy) > 0.35 then ship.want = hb(0, 0, dx, dy) end
        end
    end
    if facing(ship, me) then
        ship.thrust = me.accel
        if eleven then
            local far = math.abs(single(x - D.x)) > 180 or math.abs(single(y - D.y)) > 180
            ship.limit = far and 0 or single(0.5 * me.speed)
        else
            ship.limit = 0
        end
    end
    escortFire(w, ship)
end

local function fastRel(ship, D)
    return math.abs(single(ship.vx - D.vx)) >= 0.525 or math.abs(single(ship.vy - D.vy)) >= 0.525
end

-- Maneuvers 12 and 15 when moving relative to the ship: face against the difference, thrust, and damp it.
local function matchVelocity(ship, D, thrust, me)
    local dvx, dvy = single(ship.vx - D.vx), single(ship.vy - D.vy)
    ship.want = (vdir(dvx, dvy) + 180) % 360
    if facing(ship, me) then ship.thrust, ship.limit = thrust, 0 end
    if math.abs(dvx) <= 1.75 or math.abs(dvy) <= 1.75 then
        ship.vx, ship.vy = single(single(dvx * K95) + D.vx), single(single(dvy * K95) + D.vy)
    end
end

-- The steering routine (CODE 1 +0x3BB4). me = { turn, accel, speed, targetTurn }: the ship's turn step,
-- acceleration and top speed, and its target's turn step.
function AIRules.steer(w, ship, me)
    ship.thrust, ship.fire = 0, false
    if ship.limit >= 0 then ship.limit = me.speed end
    local dis = AIRules.disabled(w, ship)
    ship.want = ship.heading
    local tr, accel = me.turn, me.accel
    if ship.maneuver == 0 then escortFire(w, ship) end
    if ship.maneuver == 1 and not dis then -- stop
        local vx, vy = ship.vx, ship.vy
        if math.abs(vx) >= 0.35 or math.abs(vy) >= 0.35 then
            ship.want = (vdir(vx, vy) + 180) % 360
            if facing(ship, me) then
                if math.abs(vx) >= 1.75 or math.abs(vy) >= 1.75 then
                    ship.thrust = accel
                else
                    ship.thrust = single(0.5 * accel)
                    scale(ship, K94)
                end
            end
        else
            scale(ship, K95)
            ship.maneuver = 0
        end
        escortFire(w, ship)
    end
    if ship.maneuver == 2 and ship.dest ~= -1 and not dis then -- fly to the planet
        local P = w.planets[ship.dest]
        ship.want = hb(ship.x, ship.y, P.x, P.y)
        if facing(ship, me) then
            ship.thrust = accel
            local near = math.abs(single(ship.x - P.x)) < 500 and math.abs(single(ship.y - P.y)) < 500
            ship.limit = near and single(0.25 * me.speed) or 0
        end
    end
    if ship.maneuver == 3 and not dis then -- away from the centre
        ship.want = hb(0, 0, ship.x, ship.y)
        if facing(ship, me) then ship.thrust, ship.limit = accel, 0 end
    end
    if ship.maneuver == 4 and not dis then -- jump out
        ship.want = hb(0, 0, ship.x, ship.y)
        if ship.jump < 1 then
            ship.jump = 1
            ship.tick = w.tick()
        end
        ship.jump = word(ship.jump + 1)
        local q = 466 / w.classes[ship.class].jumpMult
        if single(w.tick() - ship.tick) >= q then
            local mi = ship.mission
            local m = mi ~= -1 and w.missions[mi]
            if m and m.word0E ~= -6 and m.shipGoal == 6 then
                m.word36 = word(m.word36 + 1)
                if m.word06 > 0 then m.word06 = m.word06 - 1 end
            end
            ship.jump, ship.present, ship.system = 0, false, -1
        end
    end
    if ship.maneuver == 13 and not dis then -- follow the leader's jump
        -- Without a leader the original reads slot -1; the port keeps the heading and destination (ai.md).
        if ship.leader >= 0 and ship.leader <= 35 then
            local L = S(w, ship.leader)
            ship.dest, ship.want = L.dest, L.heading
        end
        if ship.jump == 0 then ship.tick = w.tick() end
        scale(ship, K95)
        ship.thrust, ship.limit = 0, -1
        ship.jump = word(ship.jump + 1)
    end
    if ship.maneuver == 5 and ship.target ~= -1 and not dis then -- flee
        ship.want = toward(S(w, ship.target), ship)
        if facing(ship, me) then ship.thrust, ship.limit = accel, 0 end
        if ship.goal == 3 then pickTurret(w, ship) end
    end
    if ship.maneuver == 6 and ship.target ~= -1 and not dis then -- attack
        local t = ship.target
        local T = S(w, t)
        local ws = ship.weaponSlot
        if ws ~= -1 and w.weapons[ws].guidance == -1 then
            ship.want = WeaponRules.leadHeading(ship, T, w.weapons[ws].speed)
        else
            ship.want = toward(ship, T)
        end
        pickTurret(w, ship)
        if facing(ship, me) then ship.thrust, ship.limit = accel, 0 end
        if off(ship) < tr * 3 then pickForward(w, ship) end
        local go = (t ~= 0 and w.random(2) == 0) or w.random(0x540) + 0x100 <= w.rating
        local C = w.classes[ship.class]
        if go and C.inherent > 2 and C.mass < 200 and tdiff(ship.x, T.x) < 123 and tdiff(ship.y, T.y) < 123 then
            local h = toward(ship, T)
            local hd = ship.heading
            if WeaponRules.angleOff(hd, h) < 31 and WeaponRules.angleOff(T.heading, (h + 180) % 360) < 31 then
                ship.maneuver = 16
                local a = hd + (ship.slot % 2 == 0 and 135 or -135)
                if a < 0 then a = a + 360 end
                if a > 359 then a = a - 360 end
                ship.strafe = a
                local want = ship.want
                if want < 0 then want = want + 360 end
                if want > 359 then want = want - 360 end
                ship.want = want
            end
        end
        chargeTest(w, ship, T)
    end
    if ship.maneuver == 16 and ship.target ~= -1 and not dis then -- strafing pass
        local T = S(w, ship.target)
        local a = ship.strafe
        ship.want, ship.thrust, ship.limit = a, single(1.5 * accel), 0
        if tdiff(ship.x, T.x) < 165 and tdiff(ship.y, T.y) < 165 then pickTurret(w, ship) end
        if WeaponRules.angleOff(ship.heading, a) < tr * 3 then ship.maneuver = 6 end
    end
    if ship.maneuver == 17 and ship.target ~= -1 and not dis then -- charge
        local T = S(w, ship.target)
        ship.thrust, ship.limit = single(2.75 * accel), single(me.speed * 1.8)
        ship.want = toward(ship, T)
        local dx, dy = tdiff(ship.x, T.x), tdiff(ship.y, T.y)
        if dx < 165 and dy < 165 then
            pickTurret(w, ship)
            if off(ship) < tr * 3 then pickForward(w, ship) end
        elseif off(ship) < tr * 3 then
            pickHoming(w, ship, me)
        end
        if (dx < 166 and dy < 166) or w.random(100) == 0 then ship.maneuver = 6 end
    end
    if ship.maneuver == 7 and ship.target ~= -1 and not dis then -- attack from range
        local T = S(w, ship.target)
        ship.want = toward(ship, T)
        if facing(ship, me) then
            ship.thrust, ship.limit = accel, 0
            pickHoming(w, ship, me)
        end
        chargeTest(w, ship, T)
    end
    if ship.maneuver == 15 and ship.dest ~= -1 and not dis then -- dock to plunder
        local D = S(w, ship.dest)
        if fastRel(ship, D) then
            matchVelocity(ship, D, accel, me)
        else
            ship.want = D.heading
            local function drift()
                local timer = ship.timer
                if timer < 1 or timer > 100 then return true end
                ship.vx, ship.vy = along(ship.vx, ship.vy, ship.heading, accel)
            end
            if math.abs(single(ship.x - D.x)) > 3 or math.abs(single(ship.y - D.y)) > 3 then
                if drift() then
                    ship.vx, ship.vy = along(D.vx, D.vy, toward(ship, D), single(me.speed * 0.1))
                end
            else
                if not D.boarded then
                    D.boarded = true
                    ship.timer = w.random(150) + 300
                    ship.vx, ship.vy = D.vx, D.vy
                elseif ship.timer < 1 then
                    ship.target, ship.dest, ship.goal, ship.maneuver = -1, -1, 0, 0
                end
                -- On the last frame the original reads the cleared destination (slot -1); the port keeps
                -- the old one (ai.md, "For the port").
                if drift() then ship.vx, ship.vy = D.vx, D.vy end
            end
        end
    end
    if ship.maneuver == 14 and ship.target ~= -1 and not dis then -- stop and launch fighters
        local vx, vy = ship.vx, ship.vy
        if math.abs(vx) >= 0.35 or math.abs(vy) >= 0.35 then
            ship.want = (vdir(vx, vy) + 180) % 360
            if facing(ship, me) then ship.thrust = accel end
        else
            scale(ship, K95)
            ship.want = toward(ship, S(w, ship.target))
        end
        pickTurret(w, ship)
        call(w, "launchFighters", ship)
        pickHoming(w, ship, me)
    end
    if ship.maneuver == 11 and (ship.target ~= -1 or ship.dest ~= -1) and not dis then approach(w, ship, me, true) end
    if ship.maneuver == 9 and (ship.target ~= -1 or ship.dest ~= -1) and not dis then approach(w, ship, me, false) end
    if ship.maneuver == 12 and ship.dest ~= -1 and not dis then -- keep station
        local D = S(w, ship.dest)
        if fastRel(ship, D) then
            matchVelocity(ship, D, single(accel * 0.66), me)
        else
            ship.vx, ship.vy = D.vx, D.vy
            ship.want = vdir(D.vx, D.vy)
        end
        escortFire(w, ship)
    end
    if ship.maneuver == 8 then -- land on the carrier
        local d = ship.dest
        local D = S(w, d)
        if d == -1 or AIRules.dying(w, ship) then
            ship.goal, ship.maneuver = 0, 0
        elseif not D.present or ship.system ~= D.system then
            ship.ai, ship.goal = 3, 0
        else
            if not dis then
                ship.want = toward(ship, D)
                if facing(ship, me) then ship.thrust, ship.limit = accel, 0 end
            end
            local width = w.frameWidth(D)
            if math.abs(single(D.x - ship.x)) <= width and math.abs(single(D.y - ship.y)) <= width then
                for i = 0, 63 do
                    local W = w.weapons[i]
                    if ship.class + 0x80 == W.ammoType and W.guidance == 99 then
                        D.weapons = D.weapons or {}
                        local bay = D.weapons[i] or { count = 0, ammo = 0, reload = 0 }
                        D.weapons[i] = bay
                        bay.ammo = word(bay.ammo + 1)
                        if ship.leader == 0 then call(w, "fighterDocked", ship, D, i) end
                        ship.present, ship.leader, ship.ai = false, -1, -1
                        break
                    end
                end
            end
        end
    end
    if ship.maneuver == 10 then -- arrive from hyperspace
        if ship.limit >= 0 then ship.limit = -50 end
        ship.thrust = single(-1.165)
    end
end

-- Give up the chase (CODE 1 +0x987E, read, not run). classes[c].speed is the class's Speed field.
function AIRules.giveUp(w, ship, targetTurn)
    local C, T = w.classes[ship.class], S(w, ship.target)
    if C.mass < 100 or ship.target == -1 or not (ship.target == 0 or T.goal == 3) or T.system ~= ship.system then
        return false
    end
    local dvx, dvy = single(ship.vx - T.vx), single(ship.vy - T.vy)
    if math.abs(dvx) <= 0.35 and math.abs(dvy) <= 0.35 then return false end
    if WeaponRules.angleOff(vdir(dvx, dvy), toward(ship, T)) <= 90 then return false end
    local d2, homing = dist2(ship, T), false
    for i = 0, 63 do
        local slot, W = slotOf(ship, i), w.weapons[i]
        if slot.count > 0 and W and W.guidance == 1 and (slot.ammo > 0 or slot.ammo == -1) and slot.reload <= 0
           and fastOk(W, targetTurn) and canFire(w, ship, i) then
            local r = single(1.5 * single(W.speed * W.count))
            if single(r * r) >= 0.8 * d2 then
                homing = true
                break
            end
        end
    end
    local theirs = w.classes[T.class].speed
    if homing then return C.speed < theirs end
    return C.speed <= theirs
end

-- ---- the ship step (CODE 1 +0x1C418)

-- ThrustStep (+0x2A22A): ship-motion.md's per-axis rule on the tables' singles.
local function thrustStep(ship, a, limit)
    local h = ship.heading % 360
    local sin, cos = sinTable[h], cosTable[h]
    local dx, dy = single(a * sin), single(-a * cos)
    local vx, vy = ship.vx, ship.vy
    if math.abs(vx) < single(math.abs(limit * sin)) or (vx >= 0) ~= (dx >= 0) then vx = single(vx + dx) end
    if math.abs(vy) < single(math.abs(limit * cos)) or (vy >= 0) ~= (dy >= 0) then vy = single(vy + dy) end
    ship.vx, ship.vy = vx, vy
end

local function within(a, b, r)
    return math.abs(single(a.x - b.x)) < r and math.abs(single(a.y - b.y)) < r
end
local function longReach(W) return word(trunc(single(1.5 * single(W.speed * W.count)))) end

-- Other ships' fire: the weapon steering chose, when it is loaded.
local function fire(w, ship)
    local ws = ship.weaponSlot
    if not ship.fire or ws == -1 then return end
    local slot, W = slotOf(ship, ws), w.weapons[ws]
    if not (slot.reload <= 0 and slot.count > 0) then return end
    local n = band(W.flags, 0x40) == 0 and 1 or slot.count
    local C = w.classes[ship.class]
    local shots = 0
    for _ = 1, n do
        if canFire(w, ship, ws) then
            local made = shots
            local g, t, me = W.guidance, ship.target, ship.slot
            local T = S(w, t)
            if t ~= -1 and (g == 3 or g == 4) and not WeaponRules.blindSpot(ship.heading, toward(ship, T), W.flags, C.flags) then
                if within(ship, T, g == 3 and word(trunc(W.speed)) or longReach(W)) then
                    if g == 3 then call(w, "beam", ship, t, ws, toward(ship, T), 0, 0) else call(w, "shot", ship, t, ws) end
                    shots = shots + 1
                end
            end
            if t ~= -1 and (g == 7 or g == 8) and within(ship, T, longReach(W)) and arcOff(g, toward(ship, T), ship.heading) < 46 then
                call(w, "shot", ship, t, ws)
                shots = shots + 1
            end
            if t ~= -1 and g == 1 then
                call(w, "shot", ship, t, ws)
                shots = shots + 1
            end
            if g == -1 or g == 0 or g == 6 then
                if g == 0 then
                    -- GunXOffset (+0x31410).
                    local xo = band(W.flags, 0x80) ~= 0 and 0 or C.gunX
                    if xo < 1 or slot.count < 2 then xo = 0 elseif ship.toggle >= 0 then xo = -xo end
                    call(w, "beam", ship, t, ws, ship.heading, xo == 0 and 1 or 0, xo)
                else
                    call(w, "shot", ship, t, ws)
                end
                shots = shots + 1
            end
            local at = W.ammoType
            if at ~= -1 and ship.person ~= 511 and (shots > made or not fixed("turretAmmo")) then
                if at < 1 then
                    if at < -999 then ship.fuel = single(ship.fuel - (math.abs(at) - 1000)) end
                else
                    slot.ammo = word(slot.ammo - 1)
                end
            end
        end
    end
    if shots > 0 then
        if W.sound >= 0 then call(w, "fireSound", ship, ws) end
        local reload = single(shots * single(W.reload / slot.count))
        if ship.target == 0 then
            -- Against the player, by the player's kill score (kept in both settings).
            local k = w.rating
            local f = k < 100 and 1.75 or k < 400 and 1.5 or k < 800 and 1.25 or k < 1600 and single(1.1) or nil
            if f then reload = single(reload * f) end
        end
        slot.reload = reload
        ship.toggle = ship.toggle < 0 and 1 or -1
    end
end

-- env = { turn, playerAccel, shieldCap, interval, fuelCap, topSpeed(ship), leaderTopSpeed(slot) }:
-- the ship's stats from the port's ship rules. topSpeed gives the ×1.5 escort bonus only while the leader
-- is the player.
-- WP4.1d: LaunchFighters (CODE 1 +0x730A, PowerPC 0x100065D8). With its target present in its system, a
-- ship launches from the first bay (Guidance 99) that has guns and fighters aboard, once that bay's reload
-- allows. createFighter(ship, bay) makes the carried ship (FlightAI, with AIRules.newFighter) and reports
-- whether it could. Then the bay's sound plays, reload = Reload / guns, and one fighter is gone.
function AIRules.launchFighters(w, ship)
    if ship.target == -1 then return end
    local T = S(w, ship.target)
    if ship.system ~= T.system or not T.present then return end
    for i = 0, 63 do
        local slot = slotOf(ship, i)
        if slot.count > 0 and slot.ammo > 0 and w.weapons[i].guidance == 99 then
            if slot.reload > 0 then return end
            ship.weaponSlot = i
            if not call(w, "createFighter", ship, i) then return end
            call(w, "fireSound", ship, i)
            slot.reload = single(w.weapons[i].reload / slot.count)
            slot.ammo = word(slot.ammo - 1)
            return
        end
    end
end

-- WP4.1d: the carried ship's start (PowerPC 0x10067BA4, CODE 1 +0xF5D6). rec: the new ship's record, holding
-- its class's weapons; carrier: the launching ship (the player is slot 0); bay: the launching weapon slot;
-- topSpeed: the fighter's top speed. The fighter leaves at the carrier's place, heading (plus the bay's
-- Inaccuracy) and velocity, thrust by the bay's Speed; AI type 5 under the carrier, its timer the bay's
-- Count, so it flies out before it thinks. The player's fighters carry half their class's ammunition,
-- other ships' 1.75 times. A carrier's target is the fighter's, unless that is a friend.
function AIRules.newFighter(w, rec, carrier, bay, topSpeed)
    local W = w.weapons[bay]
    rec.x, rec.y, rec.vx, rec.vy = carrier.x, carrier.y, carrier.vx, carrier.vy
    rec.system, rec.ai, rec.govt, rec.leader = carrier.system, 5, carrier.govt, carrier.slot
    rec.defender, rec.jump, rec.goal, rec.provoked, rec.boarded = -1, 0, 0, 0, false
    rec.landed, rec.person, rec.mission, rec.timer = -2, -1, -1, W.count
    rec.target = carrier.slot == 0 and -1 or carrier.target
    rec.heading = carrier.heading
    local spread = W.inaccuracy or 0
    if spread > 0 then rec.heading = rec.heading + w.random(2 * spread) - spread end
    thrustStep(rec, W.speed, topSpeed)
    local factor = carrier.slot == 0 and 0.5 or 1.75
    for _, slot in pairs(rec.weapons or {}) do slot.ammo = trunc(factor * slot.ammo) end
    local T = rec.target ~= -1 and S(w, rec.target)
    if T and (rec.leader == rec.target or (T.leader == rec.leader and rec.leader ~= -1)) then rec.target = -1 end
end

function AIRules.shipStep(w, ship, env)
    local disabled = AIRules.disabled
    local C = w.classes[ship.class]
    if ship.target ~= -1 and not S(w, ship.target).present then ship.target = -1 end
    for _, slot in pairs(ship.weapons or {}) do
        slot.reload = slot.reload <= 0 and 0 or single(slot.reload - 1)
    end
    if disabled(w, ship) then
        scale(ship, K995)
        if ship.mission == -1 and ship.defender == -1 and ship.leader == 0 then
            if C.inherent < 3 then call(w, "escortDropped", ship) end
            ship.leader, ship.boarded, ship.ai = -1, true, C.inherent
            call(w, "escortsChanged")
        end
    end
    if ship.ionized then -- the player's tractor beam pulls toward the player's velocity
        local k = single(0.25 * env.playerAccel)
        local player = S(w, 0)
        local function pull(v, p)
            if p + k < v then v = single(v - k) end
            if v < p - k then v = single(v + k) end
            if math.abs(single(v - p)) < k then v = p end
            return v
        end
        ship.vx, ship.vy = pull(ship.vx, player.vx), pull(ship.vy, player.vy)
    end
    ship.x, ship.y = single(ship.x + ship.vx), single(ship.y + ship.vy)
    local tr = env.turn
    if not disabled(w, ship) then
        if ship.timer < 1 then
            local want, head = ship.want, ship.heading
            if math.abs(want - head) <= tr then
                ship.heading = want
            else
                local e = want - head
                if e >= 360 then e = e - 360 end
                if e < 0 then e = e + 360 end
                ship.heading = e <= 180 and head + tr or head - tr
            end
        end
        local cap = env.shieldCap
        if ship.pool < cap and env.interval > 0 and w.frameCounter % env.interval == 0 then
            ship.pool = trunc(ship.pool + 0.01 * cap)
        end
    end
    if ship.heading > 359 then ship.heading = ship.heading - 360 end
    if ship.heading < 0 then ship.heading = ship.heading + 360 end
    -- The jump-out push moves the position, not the velocity (ai.md).
    local g, m = ship.goal, ship.maneuver
    local jumpingOut = (g == 2 or g == 3 or g == 11) and (m == 4 or m == 13)
    if ship.jump > 0 and not disabled(w, ship) and math.abs(ship.heading - ship.want) <= tr then
        if not jumpingOut then
            ship.jump = 0
        else
            scale(ship, K95)
            local t = w.tick() - ship.tick
            local jm = C.jumpMult
            local k = single(jm * t / 4.6 - 50 / jm)
            if 0 < k then ship.x, ship.y = along(ship.x, ship.y, ship.heading, k) end
        end
    end
    if ship.timer < 1 or ship.class == 63 then
        local thrust, limit = ship.thrust, ship.limit
        if thrust ~= 0 then
            if limit == 0 then
                thrustStep(ship, thrust, env.topSpeed(ship))
            elseif limit <= 0 then -- the hyperspace arrival ramp
                ship.vx, ship.vy = along(0, 0, ship.heading, math.abs(limit))
                local nl = single(limit + math.abs(thrust))
                ship.limit = nl
                local top = env.topSpeed(ship)
                local leader = ship.leader ~= -1 and env.leaderTopSpeed(ship.leader)
                if leader and leader <= top then top = leader end
                if -top <= nl then -- the end of the arrival (+0x9796)
                    if ship.goal ~= 9 then ship.goal, ship.maneuver = 0, 0 end
                    ship.dest, ship.jump, ship.thrust, ship.limit = -1, 0, 0, 0
                    if ship.leader == -1 then ship.timer = w.random(30) + 60 end
                end
            else
                thrustStep(ship, thrust, limit)
            end
        end
        fire(w, ship)
    else
        ship.timer = ship.timer - 1
    end
    if ship.dyingTimer > 0 then -- the breakup timer
        ship.dyingTimer = single(ship.dyingTimer - 1)
        if ship.leader == 0 then
            if ship.ai == 6 and C.inherent < 3 then
                call(w, "escortDropped", ship)
                call(w, "statusChanged")
            end
            ship.leader, ship.ai = -1, C.inherent
        end
    end
    local regen = C.fuelRegen
    if regen > 0 and w.random(regen) == 0 then ship.fuel = single(ship.fuel + 1) end
    if env.fuelCap < ship.fuel then ship.fuel = env.fuelCap end
    if ship.fuel < 0 then ship.fuel = 0 end
    ship.ionized = false
end
