-- WP4.1a: the weapon table, shot launch and the shot's per-frame step.
-- Rules: reverse-engineering/findings/weapons.md (CODE 9 +0x1AB0, CODE 1 +0x10380, CODE 1 +0x1E234).
-- WP4.1b: guidance, turret arcs and blind spots, beams, hits and flak (CODE 1 +0x1A9A6, +0x31234,
-- +0x3130A, +0x18978, +0x0AA30). Bugs behind OriginalBehaviour keys: angleOff180, beamWrap.
-- Pure: no engine calls. Random numbers come from the caller as random(n) -> 0 .. n - 1.
WeaponRules = {}

local hasFFI, ffi = pcall(require, "ffi")
local float = hasFFI and ffi.new("float[1]")
local function single(value)
    if not float then return value end
    float[0] = value
    return float[0]
end
WeaponRules.single = single

local sin, cos = {}, {}
local radiansPerDegree = 0.01745329 -- CODE 1 +0x29A60, as in flight_motion.lua
for heading = 0, 359 do
    local radians = single(heading * radiansPerDegree)
    sin[heading], cos[heading] = single(math.sin(radians)), single(math.cos(radians))
end

WeaponRules.sin, WeaponRules.cos = sin, cos -- the original's single-precision tables, by whole degree

local function trunc(value)
    return value < 0 and math.ceil(value) or math.floor(value)
end

local function along(x, y, heading, distance)
    heading = heading % 360
    return single(x + sin[heading] * distance), single(y - cos[heading] * distance)
end
WeaponRules.along = along

-- HeadingBetween: as FlightMotion.direction, except that the original gives 270 for a zero vector
-- (its table lookup reads index 0 and the quadrant rule turns that into 270).
local function headingTo(dx, dy)
    if dx == 0 and dy == 0 then return 270 end
    return FlightMotion.direction(dx, dy)
end
WeaponRules.headingTo = headingTo

local function hasFlag(value, flag)
    return value % (flag * 2) >= flag
end

-- What the loader stores for one wëap record (weapons.md, "The weapon table").
function WeaponRules.load(source, size)
    local record = source.fields or source
    local w = {
        id = source.id, count = record.Count, massDamage = record.MassDmg, energyDamage = record.EnergyDmg,
        guidance = record.Guidance, ammoType = record.AmmoType, graphic = record.Graphic,
        inaccuracy = record.Inaccuracy, sound = record.Sound, impact = record.Impact,
        explodeType = record.ExplodType, proxRadius = record.ProxRadius, blastRadius = record.BlastRadius,
        flags = record.MiscFlags % 65536, seeker = record.Seeker % 65536,
        smokeSet = record.SmokeSet or 0, decay = record.Decay or 0,
        speed = single(record.Speed / 100), reload = record.Reload,
    }
    if size and size < 0x34 then w.smokeSet, w.decay = 0, 0 end
    if w.smokeSet % 65536 >= 8 then w.smokeSet = 0 end
    if w.guidance == 2 then w.guidance, w.seeker = 1, 0x30FE end
    return w
end

local function isTurret(guidance)
    return guidance == 4 or guidance == 7 or guidance == 8
end

-- Aim with lead (CODE 1 +0x2C8FC): time = distance ÷ shot speed; aim at target + time × relative velocity.
function WeaponRules.leadHeading(shooter, target, speed)
    local dx, dy = target.x - shooter.x, target.y - shooter.y
    local time = single(single(math.sqrt(dx * dx + dy * dy)) / speed)
    local ax = single(time * (target.vx - shooter.vx) + target.x)
    local ay = single(time * (target.vy - shooter.vy) + target.y)
    return headingTo(single(ax - shooter.x), single(ay - shooter.y))
end

-- The gun x-offset (CODE 1 +0x31410), for Guidance -1 only.
function WeaponRules.gunOffset(weapon, xOffset, gunCount, toggle)
    if hasFlag(weapon.flags, 0x0080) or (xOffset or 0) < 1 or (gunCount or 1) < 2 then return 0 end
    return toggle >= 0 and -xOffset or xOffset
end

-- CreateShot (CODE 1 +0x10380). shooter: x, y, vx, vy, heading, system, isPlayer, leaderIsPlayer.
-- options: gameSpeed, random, noseHalfWidth (trunc(0.5 × frame width)), turretSlot (the ship's +0x54 after
-- the cycle), turretOffsets[0..3], xOffset, gunCount, toggle, goal13, interference.
-- Returns the shot, and true when AmmoType -999 destroys the shooter.
function WeaponRules.launch(weapon, shooter, target, options)
    local g, random, gs = weapon.guidance, options.random, options.gameSpeed or 1
    local x, y, vx, vy = shooter.x, shooter.y, shooter.vx, shooter.vy
    local h0 = shooter.heading
    if isTurret(g) then
        local offset = options.turretOffsets and options.turretOffsets[options.turretSlot or 0] or 0
        x, y = along(x, y, shooter.heading, offset)
        if target then h0 = WeaponRules.leadHeading(shooter, target, weapon.speed) end
    end
    local xo = g == -1 and WeaponRules.gunOffset(weapon, options.xOffset, options.gunCount, options.toggle or -1) or 0
    if shooter.isPlayer and g == 5 then
        vx, vy = single(vx * single(0.8)), single(vy * single(0.8))
    end
    local life = trunc(weapon.count / gs)
    if not shooter.isPlayer and not shooter.leaderIsPlayer then life = trunc(life * 1.5) end
    if xo == 0 then
        if g == 1 or g == -1 then x, y = along(x, y, h0, options.noseHalfWidth or 0) end
    else
        x, y = along(x, y, h0 + 90, xo)
    end
    -- WP6.12: options.extraSpread, the difficulty's added spread for a shooter hostile to the player.
    local h, spread = h0, weapon.inaccuracy + (options.extraSpread or 0)
    if spread > 0 and g ~= 5 then h = h0 + random(2 * spread) - spread end
    if g ~= 6 or not shooter.isPlayer then vx, vy = along(vx, vy, h, weapon.speed) end
    if spread > 0 and g == 5 then h = h0 + random(2 * spread) - spread end
    local shot = {
        x = x, y = y, vx = vx, vy = vy, heading = h, life = life,
        weapon = weapon, target = target, shooter = shooter, system = shooter.system,
        state = 0, decayStep = weapon.decay < 1 and -1 or 0, decayed = 0,
        spin = hasFlag(weapon.flags, 0x0004) and 0 or random(36),
        cantDestroy = not shooter.isPlayer and options.goal13 or false,
        proxRadius = weapon.proxRadius > 0 and weapon.proxRadius or 0,
        decoy = hasFlag(weapon.flags, 0x0020),
    }
    if hasFlag(weapon.seeker, 0x0008) and random(100) + 1 <= (options.interference or 0) then shot.state = 999 end
    return shot, weapon.ammoType == -999
end

-- One frame of the shot's move routine (CODE 1 +0x1E234), without guidance. Returns false once the
-- shot has ended (its life was 0 or less at the start of the frame); the caller then runs the end of life.
function WeaponRules.step(shot, gameSpeed)
    local before = shot.life
    shot.life = trunc(before - 1 / gameSpeed)
    if before <= 0 then
        shot.life = -2
        return false
    end
    shot.x = single(shot.x + gameSpeed * shot.vx)
    shot.y = single(shot.y + gameSpeed * shot.vy)
    local decay = shot.weapon.decay
    if decay > 0 then
        shot.decayStep = shot.decayStep + 1
        if decay < shot.decayStep then shot.decayStep, shot.decayed = 0, shot.decayed + 1 end
    end
    return true
end

-- Picture frame for a heading: h ÷ 10 clamped to 0-35 (the heading is not wrapped at launch).
function WeaponRules.frame(heading)
    return math.max(0, math.min(35, trunc(heading / 10)))
end

-- Frames a shot lives at a game speed.
function WeaponRules.life(weapon, gameSpeed, isPlayerSide)
    local life = trunc(weapon.count / gameSpeed)
    if not isPlayerSide then life = trunc(life * 1.5) end
    return life
end

local function fixed(key)
    return OriginalBehaviour ~= nil and OriginalBehaviour.isFixed(key)
end

local function wrapOnce(h)
    if h > 359 then h = h - 360 end
    if h < 0 then h = h + 360 end
    return h
end

local function toward(heading, speed)
    local vx, vy = along(0, 0, heading, speed)
    if vx > speed then vx = speed elseif vx < -speed then vx = -speed end
    if vy > speed then vy = speed elseif vy < -speed then vy = -speed end
    return vx, vy
end

-- Degrees per frame a homing weapon turns: 1, +2 with Seeker 0x1000, +4 with Seeker 0x2000.
function WeaponRules.turnRate(weapon)
    if weapon.guidance ~= 1 then return 0 end
    return 1 + (hasFlag(weapon.seeker, 0x1000) and 2 or 0) + (hasFlag(weapon.seeker, 0x2000) and 4 or 0)
end

-- WP4.1d: the jamming a ship carries of type i (0-3), as 0, 1 or 2 (CODE 1 +0x2C306, PowerPC 0x1005A940).
-- bits: the player's ModType 10 values from every outfit owned (playerJamBits), or another ship's
-- government's InherentJam (0 for independents). Bits 0x01-0x08 give types 0-3 at level 1, 0x10-0x80
-- level 2. trader: the ship has AI type 1 or 2; with bit 0x100 its government's jamming drops a level.
-- Level 1 jams on random(2) = 0 each time it is asked.
function WeaponRules.jamLevel(bits, i, trader, random)
    local level = 0
    if hasFlag(bits, 2 ^ i) then level = 1 end
    if hasFlag(bits, 0x10 * 2 ^ i) then level = 2 end
    if trader and hasFlag(bits, 0x100) then level = math.max(0, level - 1) end
    if level == 2 then return 2 end
    if level == 1 and random(2) == 0 then return 1 end
    return 0
end

-- The player's jamming bits: every outfit owned whose ModType or ModType2 is 10 adds its value.
-- records[id]: the outfit's fields (ModType, ModVal, ModType2, ModVal2).
function WeaponRules.playerJamBits(owned, records)
    local bits = 0
    for id, count in pairs(owned or {}) do
        local f = records[id]
        if f and count > 0 then
            if f.ModType == 10 then bits = bit.bor(bits, f.ModVal % 65536) end
            if f.ModType2 == 10 then bits = bit.bor(bits, (f.ModVal2 or 0) % 65536) end
        end
    end
    return bits
end

local function near(dx, dy, r)
    local function word(v) v = trunc(v) % 65536; return v >= 32768 and v - 65536 or v end
    return math.abs(word(dx)) < r and math.abs(word(dy)) < r
end

-- WP4.1d: smoke (the shot step's smoke call, PowerPC 0x100269A4; the puff, 0x100698E4 and 0x1001FE88).
-- Every third frame (the frame counter A5+0x3348A divisible by 3) a moving shot whose Flags have 0x0200
-- (kind 1) or else 0x0400 (kind 0) leaves a puff where it is; 0x0800 adds 2, which halves the puff's pace.
-- There are at most 64 puffs. A puff stays where it was made and ages on the same third frames.
WeaponRules.maxPuffs = 64
function WeaponRules.smokeFrame(counter) return counter % 3 == 0 end
function WeaponRules.smokeKind(flags)
    local kind = hasFlag(flags, 0x200) and 1 or hasFlag(flags, 0x400) and 0 or nil
    if kind and hasFlag(flags, 0x800) then kind = kind + 2 end
    return kind
end
-- A puff's picture for its age: 0-7 within its smoke set (cicn 1000 + 8 x SmokeSet + picture), or nil once
-- it has gone. Kinds 0 and 2 run 0 to 7; kinds 1 and 3 run 0, 1, 2, 2, 1, 0.
function WeaponRules.puffPicture(kind, age)
    local a = kind >= 2 and math.floor(age / 2) or age
    if kind == 1 or kind == 3 then
        if a < 3 then return a end
        if a < 6 then return 5 - a end
        return nil
    end
    if a < 8 then return a end
    return nil
end

-- One frame of guidance for a live shot (CODE 1 +0x1A9A6, PowerPC 0x100233BC), before it moves.
-- targetX/targetY: the target's position when the shot has a valid target (shot.target not -1, the target
-- present in the shot's system), else nil. counter: the frame counter (A5+0x3348A).
-- options (optional; WP4.1d):
--   random                  random(n) -> 0 .. n - 1
--   jamLevel(target, i)     the target's jamming of type i (WeaponRules.jamLevel)
--   cloaked(target)         whether the target is the player and the player is cloaked
--   retarget(shot)          the shot turns on its shooter: target = the shooter, shooter = none (-1).
--                           Returns the new target's x, y. Only called while shot.owner is not -1.
--   asteroids               the system's asteroids in slot order: { x, y, active }
--   shots                   shots in slot order, for decoys: { x, y, life, owner, decoy }
--   decoyPoint(shot)        a decoyed shot's decoy position, or nil once it is lost
-- States: 0 tracking, 1 decoyed by an asteroid, 2 decoyed by a decoy shot, 999 confused.
function WeaponRules.guide(shot, weapon, targetX, targetY, gameSpeed, counter, options)
    options = options or {}
    -- Without a random source every draw is taken as nonzero: no decoy is picked and 50% jamming never bites.
    local random = options.random or function() return 1 end
    local h, speed, g, seeker = shot.heading, weapon.speed, weapon.guidance, weapon.seeker
    local state = shot.state or 0
    local function retarget()
        local x, y = options.retarget(shot)
        targetX, targetY = x, y
    end
    if state == 0 then
        local hasTarget = shot.target ~= -1 and targetX ~= nil
        if g == 1 and (shot.target == -1 or hasTarget) then
            local desired = hasTarget and headingTo(single(targetX - shot.x), single(targetY - shot.y)) or h
            if 15 * gameSpeed < 1.5 * weapon.count - shot.life then
                local rate = WeaponRules.turnRate(weapon)
                -- Jamming turns the missile away; one rate change however many types jam. With Seeker
                -- 0x8000 a jammed missile may turn on its own shooter.
                if shot.target ~= -1 and options.jamLevel then
                    for i = 0, 3 do
                        if hasFlag(seeker, 0x10 * 2 ^ i) and options.jamLevel(shot.target, i) ~= 0 and random(2) == 0 then
                            if rate > 0 then rate = -rate end
                            if hasFlag(seeker, 0x8000) and random(1000) == 0 and shot.owner ~= -1 then retarget() end
                        end
                        if hasFlag(seeker, 0x100 * 2 ^ i) and options.jamLevel(shot.target, i) ~= 0 then
                            if rate > 0 then rate = -rate end
                            if hasFlag(seeker, 0x8000) and random(500) == 0 and shot.owner ~= -1 then retarget() end
                        end
                    end
                end
                -- A cloaked player can't be followed (A5+0x3312B).
                if options.cloaked and shot.target ~= -1 and options.cloaked(shot.target) then
                    rate = 0
                    if hasFlag(seeker, 0x8000) and random(1000) == 0 and shot.owner ~= -1 then retarget() end
                end
                if hasFlag(seeker, 0x4000) and shot.target ~= -1 and targetX ~= nil then
                    local dx, dy = single(targetX - shot.x), single(targetY - shot.y)
                    if near(dx, dy, 250) and math.abs(headingTo(dx, dy) - h) % 360 > 45 then
                        shot.target = -1
                    end
                end
                local raw = desired - h
                if math.abs(rate) < math.abs(raw) then
                    local d = wrapOnce(raw)
                    h = d < 181 and trunc(rate * gameSpeed + h) or trunc(h - rate * gameSpeed)
                end
            end
            h = wrapOnce(h)
            shot.vx, shot.vy = toward(h, speed)
        end
        -- Decoys: the first asteroid, then the first decoy shot of another shooter, within 200 and ahead.
        if g == 1 and hasFlag(seeker, 0x2) and random(10) == 0 then
            for _, a in ipairs(options.asteroids or {}) do
                local dx, dy = single(a.x - shot.x), single(a.y - shot.y)
                if a.active and near(dx, dy, 200) and math.abs(headingTo(dx, dy) - h) % 360 < 16 then
                    shot.state, shot.target = 1, a
                    break
                end
            end
        end
        if (shot.state or 0) == 0 and hasFlag(seeker, 0x4) and g == 1 and random(15) == 0 then
            for _, s in ipairs(options.shots or {}) do
                local dx, dy = single(s.x - shot.x), single(s.y - shot.y)
                if s.life > 0 and s.owner ~= shot.owner and s.decoy and near(dx, dy, 200)
                   and math.abs(headingTo(dx, dy) - h) % 360 < 11 then
                    shot.state, shot.target = 2, s
                    break
                end
            end
        end
    elseif state == 999 then
        -- The confused spiral's gate has no Game Speed factor.
        if 15 < 1.5 * weapon.count - shot.life then
            local rate = WeaponRules.turnRate(weapon)
            h = counter % 200 < 100 and h - rate or h + rate
        end
        h = wrapOnce(h)
        shot.vx, shot.vy = toward(h, speed)
        if hasFlag(seeker, 0x8000) and random(1000) == 0 and shot.owner ~= -1 then
            shot.state = 0
            retarget()
        end
    else
        -- Decoyed: steer at the decoy by the turn rate, with no Game Speed factor, jamming or lock loss.
        -- Port choice: on the frame the decoy is lost the original steers by a stale register; the
        -- port holds its heading.
        local desired = h
        if shot.target ~= -1 then
            local x, y
            if options.decoyPoint then x, y = options.decoyPoint(shot) end
            if x then desired = headingTo(single(x - shot.x), single(y - shot.y)) else shot.target = -1 end
        end
        if 15 < 1.5 * weapon.count - shot.life then
            local rate = WeaponRules.turnRate(weapon)
            if rate < math.abs(desired - h) then
                h = wrapOnce(desired - h) < 181 and h + rate or h - rate
            end
        end
        h = wrapOnce(h)
        shot.vx, shot.vy = toward(h, speed)
    end
    if g == 6 then
        local lx, ly = along(0, 0, h, speed)
        shot.vx = single(0.01 * (95 * shot.vx + 5 * lx))
        shot.vy = single(0.01 * (95 * shot.vy + 5 * ly))
    elseif g == 5 then
        local dir = headingTo(single(1000 * shot.vx), single(1000 * shot.vy))
        if dir ~= h then h = h + (wrapOnce(dir - h) < 181 and 1 or -1) end
    end
    shot.heading = h
end

-- The angle between two headings (CODE 1 +0x31234). Original behaviour: wrong when the headings lie
-- either side of 180 (angleOff180). Bugs fixed: the true angle.
function WeaponRules.angleOff(a, b)
    local d = math.abs(a - b)
    if fixed("angleOff180") then
        d = d % 360
        return math.min(d, 360 - d)
    end
    if (a >= 180) ~= (b >= 180) then return 360 - d end
    return d
end

-- Turret blind spots (CODE 1 +0x3130A). The mod 180 counts a target dead astern as in front, in both modes.
function WeaponRules.blindSpot(shipHeading, bearing, weaponFlags, classFlags)
    local off = WeaponRules.angleOff(shipHeading, bearing) % 180
    local zone = off <= 45 and 0x1000 or off <= 135 and 0x2000 or 0x4000
    return hasFlag(weaponFlags, zone) or hasFlag(classFlags or 0, zone)
end

-- The player's quadrant turrets (read in the PowerPC build). Returns whether to fire and whether to aim
-- at the target: Guidance 7 fires at a target within 45 degrees of the heading, else straight ahead;
-- Guidance 8 covers heading + 180 and fires only at a target within it.
function WeaponRules.quadrantTurret(guidance, heading, bearing)
    if guidance == 7 then
        local inArc = bearing ~= nil and WeaponRules.angleOff(heading, bearing) < 46
        return true, inArc
    elseif guidance == 8 then
        local inArc = bearing ~= nil and WeaponRules.angleOff((heading + 180) % 360, bearing) < 46
        return inArc, inArc
    end
    return true, false
end

-- Beams (CODE 1 +0x18978). Life is Count frames, not scaled by Game Speed; a beam hits while its life
-- after the decrement is 0 or more.
function WeaponRules.beamReach(frameHeight, speed)
    local r = trunc(0.66 * frameHeight)
    return trunc(single(trunc(r / 2) + 2 * speed)), trunc(10 * r / 32)
end

-- Which ship a beam hits this frame. beam: startX, startY (the beam's start), shooterX, shooterY, heading,
-- speed (px/frame). candidates: ships left after the skip rules, in slot order, each { x, y, frameHeight }.
-- Returns the hit candidate or nil, and the drawn length.
function WeaponRules.beamHit(beam, candidates)
    local best, bestDistance
    for _, ship in ipairs(candidates) do
        local reach, tolerance = WeaponRules.beamReach(ship.frameHeight, beam.speed)
        local sx, sy = single(ship.x - beam.startX), single(ship.y - beam.startY)
        local reach2 = single(sx * sx + sy * sy)
        local bearing = headingTo(single(ship.x - beam.shooterX), single(ship.y - beam.shooterY))
        local d = math.abs(bearing - beam.heading)
        if fixed("beamWrap") then d = math.min(d % 360, 360 - d % 360) end
        if reach2 <= single(reach * reach) and d <= tolerance then
            local cx, cy = single(ship.x - beam.shooterX), single(ship.y - beam.shooterY)
            local distance = trunc(single(cx * cx + cy * cy))
            if not bestDistance or distance < bestDistance then best, bestDistance = ship, distance end
        end
    end
    if best then
        return best, trunc(math.sqrt(bestDistance) - 0.3 * best.frameHeight)
    end
    return nil, trunc(2 * beam.speed)
end

-- A shot's hit rectangle relative to its sprite: the graphic's frame grown by ProxRadius on each side.
function WeaponRules.hitRect(weapon, frameWidth, frameHeight)
    local p = weapon.proxRadius > 0 and weapon.proxRadius or 0
    return -p, -p, frameWidth + p, frameHeight + p
end

-- The damage a shot does on a hit: both damages less the decay so far, stopping at 0.
function WeaponRules.hitDamage(shot)
    local w = shot.weapon
    return math.max(0, w.massDamage - shot.decayed), math.max(0, w.energyDamage - shot.decayed)
end

-- What a shot does when its life runs out: "flak" (Flags 0x8000), "explode" (ExplodType > 0) or nil.
function WeaponRules.endOfLife(weapon)
    if hasFlag(weapon.flags, 0x8000) then return "flak" end
    if weapon.explodeType > 0 then return "explode" end
    return nil
end

-- Whether a blast (flak, or an impact blast) reaches a ship: the square |dx| <= R, |dy| <= R. The shooter
-- is spared unless it is the player and the weapon lacks Flags 0x0100.
function WeaponRules.blastHits(weapon, dx, dy, isShooter, shooterIsPlayer)
    local r = weapon.blastRadius
    if r <= 0 or math.abs(dx) > r or math.abs(dy) > r then return false end
    if isShooter and (hasFlag(weapon.flags, 0x0100) or not shooterIsPlayer) then return false end
    return true
end

-- WP4.1c: the player's fire (PowerPC 0x1002F710, weapons.md "Player fire").
-- Reload timers drop by 1 a frame, with no Game Speed factor, and stop at 0.
function WeaponRules.tickReload(timer)
    if timer > 0 then timer = timer - 1 end
    return timer > 0 and timer or 0
end

-- Port choice: the original's ammunition test before firing was only partly read. A weapon with
-- ammunition needs some left, and a fuel weapon needs its fuel cost.
function WeaponRules.canPlayerFire(weapon, ammunition, fuel)
    local t = weapon.ammoType
    if t >= 1 then return (ammunition or 0) > 0 end
    if t < -1000 then return fuel >= -t - 1000 end
    return true
end

-- Shots or beams per trigger: one, or one per weapon installed with Flags 0x0040.
function WeaponRules.playerShots(weapon, installed)
    return hasFlag(weapon.flags, 0x0040) and installed or 1
end

-- After the player fires: the new reload timer, ammunition and fuel. AmmoType 1 or more takes one
-- from the firing weapon's own ammunition; -1001 and below take |AmmoType| - 1000 fuel.
function WeaponRules.afterPlayerFire(weapon, installed, shots, ammunition, fuel)
    local t = weapon.ammoType
    if t >= 1 then
        ammunition = math.max(0, (ammunition or 0) - 1)
    elseif t < -1000 then
        fuel = math.max(0, fuel - (-t - 1000))
    end
    return single(shots * weapon.reload / installed), ammunition, fuel
end

-- Whether a player's shot passes over a ship (CODE 1 +0x0AA30's skips, for shots the player fires):
-- escape pods (shïp 191), person 511, the player's escorts and fighters, governments with flag
-- 0x0040, and, for homing shots, every ship but the target.
function WeaponRules.playerShotSkips(shot, ship, neverHit)
    if ship.shipId == 191 or (ship.person and ship.person.id == 511) then return true end
    if ship.playerEscort or ship.playerFighter or neverHit then return true end
    return shot.weapon.guidance == 1 and shot.target ~= ship
end

-- WP4.3c: whether another ship's shot or beam passes over a ship (CODE 1 +0x0AA30's skips). owner and
-- ship are AI records (slot, class, person, govt, leader, defender); the player is slot 0. target: the
-- shot's target slot, -1 for none. neverHit: the ship's government has flag 0x0040. The skips are those
-- weapons.md lists; their order in the PowerPC listing was not needed, since each one skips.
function WeaponRules.otherShotSkips(guidance, target, owner, ship, neverHit)
    if ship.class == 63 or ship.person == 511 or ship.slot == owner.slot then return true end
    if guidance == 1 and target ~= ship.slot then return true end
    if neverHit then return true end
    if owner.leader ~= -1 and owner.leader == ship.leader then return true end
    if owner.govt ~= -1 and owner.govt == ship.govt then return true end
    if owner.defender ~= -1 and owner.defender == ship.defender then return true end
    -- The player's escorts spare the player and each other.
    return owner.leader == 0 and (ship.slot == 0 or ship.leader == 0)
end

-- Whether a shot's hit box (its graphic grown by ProxRadius, centred on the shot) touches a ship's
-- picture frame, centred on the ship.
function WeaponRules.touches(shot, frameWidth, frameHeight, ship, shipWidth, shipHeight)
    return WeaponRules.touchesAt(shot, frameWidth, frameHeight, ship.x, ship.y, shipWidth, shipHeight)
end

-- The same test with the ship's centre as numbers (WP4.7: no table per shot and ship).
function WeaponRules.touchesAt(shot, frameWidth, frameHeight, x, y, shipWidth, shipHeight)
    local p = shot.proxRadius
    return math.abs(shot.x - x) * 2 <= frameWidth + 2 * p + shipWidth
        and math.abs(shot.y - y) * 2 <= frameHeight + 2 * p + shipHeight
end

-- A beam's start (weapons.md, beams, step 4): the shooter's centre, moved along h + 90 by the x-offset
-- when there is one, or along h by half the picture height for a nose beam.
function WeaponRules.beamStart(x, y, heading, xOffset, nose, frameHeight)
    if xOffset and xOffset ~= 0 then return along(x, y, heading + 90, xOffset) end
    if nose then return along(x, y, heading, 0.5 * frameHeight) end
    return x, y
end

-- Explosion sounds: type 1 plays snd 301 and type 2 snd 300; type 0 is silent (PowerPC 0x10062960,
-- with the sound table loaded at 0x10052D68).
WeaponRules.explosionSound = { [1] = 301, [2] = 300 }

