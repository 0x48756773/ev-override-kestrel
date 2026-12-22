-- WP4.3a: the AI's decision layer. The type routines pick a goal, target choice picks whom to attack, and
-- the goal step turns the goal into a maneuver. Steering and the ship step are WP4.3b.
-- Rules: reverse-engineering/findings/ai.md (CODE 1 +0x61E, +0xA2A to +0x1DF6, +0x7638, +0x8146 to +0x9F5E).
-- The RE harness ran each routine on the 68k against a model; test_ai_rules.lua replays its cases.
-- Bugs behind OriginalBehaviour keys: attackingFollowers, enemyOfMarks.
--
-- Pure: no engine calls. The caller passes a world:
--   ships[0..35]   ship records with the fields of AIRules.fields; slot 0 is the player. Empty slots have
--                  present = false. A missing slot reads as AIRules.none (ai.md, "Slot −1").
--   govts[g], systems[s], planets[p], persons[p], classes[c], missions[i]: 0-based, as in the original.
--     govt { flags, ally, enemy, crimeTol, shootPenalty }   system { govt, planets = { p0, p1, p2, p3 } }
--     planet { x, y, govt, flags }                 person { coward, flags, shieldFactor, hostile }
--     class { maneuver, armor, inherent, shield, flags, govt }
--     mission { active, shipGoal, behaviour, scanGovt, scanFlag }
--   legal          the player's legal record in the player's system
--   cloak          the player is cloaked
--   scanCount      the count person 511 compares with 31 (A5+0x3348E)
--   random(n)      0 .. n - 1
--   tick()         the tick count, advanced by one (TickCount)
--   turn(ship)     the ship's turn step T in whole degrees a frame
--   giveUp(ship)   the give-up test (CODE 1 +0x987E)
--   cry, quote, message, scan, launchFighters: optional hooks, each called with the ship.
--   grudge(p)      optional: AIRules.react marks person p as holding a grudge against the player
--     message(ship, kind, pick) has kind "scanMission", "scan511" or "boarded".
AIRules = {}

local band = bit.band

AIRules.fields = { "x", "y", "vx", "vy", "fuel", "dyingTimer", "timer", "planetPick", "dest", "target", "system",
    "class", "slot", "ai", "spawnMark", "defender", "scanned", "landed", "jump", "provoked", "govt", "leader",
    "tick", "pool", "present", "boarded", "goal", "maneuver", "aggression", "person", "mission" }
-- WP4.3b's fields (ai_steering.lua), and each ship's weapons[i] = { count, ammo, reload } for slots 0 to 63.
AIRules.fields2 = { "thrust", "limit", "heading", "want", "weaponSlot", "strafe", "fire", "charge", "incoming",
    "ionized", "toggle" }

local NONE = { x = 0, y = 0, vx = 0, vy = 0, fuel = 0, dyingTimer = 0, timer = 0, planetPick = 0, dest = -1,
    target = -1, system = -1, class = 0, slot = -1, ai = 0, spawnMark = -1, defender = -1, scanned = -1,
    landed = -1, jump = 0, provoked = 0, govt = -1, leader = -1, tick = 0, pool = 0, present = false,
    boarded = false, goal = 0, maneuver = 0, aggression = 0, person = -1, mission = -1,
    thrust = 0, limit = 0, heading = 0, want = 0, weaponSlot = -1, strafe = 0, fire = false, charge = false,
    incoming = 0, ionized = false, toggle = 1, weapons = {} }
AIRules.none = NONE
local NO_GOVT = { flags = 0, ally = -1, enemy = -1, crimeTol = 0, shootPenalty = 0 }
local NO_PERSON = { coward = 0, flags = 0, shieldFactor = 1, hostile = 0 }
local NO_MISSION = { active = false, shipGoal = -1, behaviour = -1, scanGovt = -1, scanFlag = false }
local NO_SYSTEM = { govt = -1, planets = { -1, -1, -1, -1 } }
-- Loops that draw Random until a candidate comes up stop after this many tries. The original would hang
-- where the count and the draw disagree (a candidate in another system); the port gives up instead.
local TRIES = 4096

local hasFFI, ffi = pcall(require, "ffi")
local float = hasFFI and ffi.new("float[1]")
local function single(value)
    if not float then return value end
    float[0] = value
    return float[0]
end

local function trunc(v) return v >= 0 and math.floor(v) or math.ceil(v) end
local function word(v)
    v = v % 65536
    return v >= 32768 and v - 65536 or v
end
-- |(short)(long)v| of a single, as the 68k takes a distance on one axis.
local function abs16(v)
    local i = word(trunc(v))
    return i == -32768 and i or math.abs(i)
end

local function S(w, s) return w.ships[s] or NONE end
local function govt(w, g) return w.govts[g] or NO_GOVT end
local function class(w, ship) return w.classes[ship.class] end
local function person(w, p) return w.persons[p] or NO_PERSON end
local function mission(w, i) return w.missions[i] or NO_MISSION end
local function system(w, s) return w.systems[s] or NO_SYSTEM end
local function call(w, name, ...)
    local hook = w[name]
    if hook then return hook(...) end
end

local function busy(goal)
    return goal == 5 or goal == 7 or goal == 9 or goal == 10 or goal == 11 or goal == 12
end

-- ---- predicates

function AIRules.disabled(w, ship)
    if ship.slot == 0 then return false end
    if ship.govt ~= -1 and band(govt(w, ship.govt).flags, 0x800) ~= 0 then return true end
    if ship.defender ~= -1 then return false end
    if ship.pool < 0 then
        local c = class(w, ship)
        local k = band(c.flags, 0x10) ~= 0 and -90 or -33.333
        local scaled = (ship.pool * 100) % 4294967296
        if scaled >= 2147483648 then scaled = scaled - 4294967296 end
        if scaled < k * c.armor then return true end
    end
    return false
end
local disabled = AIRules.disabled

function AIRules.dying(w, ship)
    if ship.dyingTimer > 0 then return true end
    return ship.pool < 0 and ship.pool < -class(w, ship).armor
end
local dying = AIRules.dying

function AIRules.maxShield(w, ship)
    local shield = class(w, ship).shield
    if ship.person ~= -1 then return trunc(shield * person(w, ship.person).shieldFactor) end
    return shield
end

function AIRules.attackingPlayer(w, ship)
    return ship.present and ship.timer < 1 and not disabled(w, ship) and ship.target == 0 and not busy(ship.goal)
end
local attackingPlayer = AIRules.attackingPlayer

-- Ship b attacks ship a (PowerPC 0x10007BC4). The original tests b's followers (attackingFollowers).
function AIRules.attacking(w, a, b)
    if not (b.present and not disabled(w, b) and b.leader ~= a.slot) then return false end
    if busy(b.goal) then return false end
    if b.target == a.slot then return true end
    local who = OriginalBehaviour.isFixed("attackingFollowers") and a.slot or b.slot
    for i = 1, 35 do
        local f = S(w, i)
        if who == f.leader and f.present and b.target == i and (i ~= b.slot or who == a.slot) then return true end
    end
    return false
end
local attacking = AIRules.attacking

function AIRules.threat(w, ship)
    if not (ship.present and not disabled(w, ship) and ship.leader ~= 0 and ship.target ~= -1) then return false end
    if ship.defender ~= -1 then return true end
    local g, t, timer = ship.goal, ship.target, ship.timer
    if t == 0 and timer < 1 and not busy(g) then return true end
    if S(w, t).leader == 0 and timer < 1 and not busy(g) then return true end
    for i = 1, 35 do
        local f = S(w, i)
        if ship.slot == f.leader and f.timer < 1 and f.present and not disabled(w, f) then
            local ti = f.target
            if ti == 0 and not busy(g) then return true end
            if ti ~= -1 and not busy(g) and S(w, ti).leader == 0 then return true end
        end
    end
    return false
end
local threat = AIRules.threat

-- Ship a counts ship b as an enemy (PowerPC 0x100084FC). The original clears its marks inside the loop, so
-- the enemy of a friend counts only from friends at or after b's government in the table (enemyOfMarks).
function AIRules.enemy(w, a, b)
    if a.slot == b.slot or not a.present or not b.present or b.person == 511 then return false end
    local ga, gb = a.govt, b.govt
    if ga == -1 or gb == -1 or ga == gb then return false end
    local A, B = govt(w, ga), govt(w, gb)
    if gb == A.enemy or ga == B.enemy or (band(B.flags, 1) ~= 0 and gb ~= A.ally and ga ~= B.ally) then
        return true
    end
    local from = OriginalBehaviour.isFixed("enemyOfMarks") and 0 or gb
    if gb < 0 or gb > 127 then return false end
    for i = from, 127 do
        local G = govt(w, i)
        if (ga == G.ally or i == A.ally) and G.enemy == gb then return true end
    end
    return false
end
local enemy = AIRules.enemy

function AIRules.friendly(w, ship)
    if threat(w, ship) then return false end
    if ship.leader == 0 then return true end
    local mi = ship.mission
    if mi == -1 then
        local g = ship.govt
        if g == -1 then return true end
        local flags = govt(w, g).flags
        local sg = system(w, S(w, 0).system).govt
        local r = w.legal
        if band(flags, 1) ~= 0 then
            if g == sg then
                if govt(w, sg).crimeTol < r then return true end
            elseif sg < 0 then
                if govt(w, 0).crimeTol < r then return false end
            elseif govt(w, sg).crimeTol < r then
                return false
            end
        end
        if sg < 0 then
            return band(flags, 2) == 0 or -govt(w, g).crimeTol <= r
        end
        local G, SG = govt(w, g), govt(w, sg)
        if g == SG.ally or G.ally == sg then return -SG.crimeTol <= r end
        if g == SG.enemy or G.enemy == sg then return r < -SG.crimeTol end
        return band(flags, 2) == 0 or -SG.crimeTol <= r
    end
    local m = mission(w, mi)
    if m.active then
        if m.shipGoal ~= 3 and m.shipGoal ~= 4 then return false end
        local beh = m.behaviour
        if beh == 1 or beh == 11 then return true end
    end
    return false
end

-- ---- shared steps

local function leave(w, ship)
    ship.goal, ship.jump, ship.target = 2, 1, -1
    ship.tick = w.tick()
end
AIRules.leave = leave

local function attackPlayer(w, ship)
    if not threat(w, ship) then
        local p = ship.person
        if p ~= -1 and ship.mission == -1 and band(person(w, p).flags, 0x10) ~= 0 then call(w, "quote", ship) end
    end
    ship.goal, ship.dest, ship.target = 4, -1, 0
end

local function plunder(w, ship)
    local t, g = ship.target, ship.govt
    if t > 0 and g ~= -1 and band(govt(w, g).flags, 0x1000) ~= 0 then
        local T = S(w, t)
        if T.ai < 3 and T.mission == -1 and not T.boarded then ship.goal = 13 end
    end
end

local function attackGoal(w, ship)
    ship.goal = 4
    plunder(w, ship)
end

local function visited(w, ship)
    local planets, any = system(w, ship.system).planets, false
    for i = 1, 4 do
        local p = planets[i]
        if p ~= -1 then
            any = true
            if ship.landed == p then return true end
        end
    end
    return not any
end

local function pickPlanet(w, ship)
    local planets, g = system(w, ship.system).planets, ship.govt
    local ok, n = {}, 0
    for i = 1, 4 do
        local p = planets[i]
        if p ~= -1 then
            local P = w.planets[p]
            local hostile = g ~= -1 and P.govt ~= -1 and (govt(w, g).enemy == P.govt or g == govt(w, P.govt).enemy)
            ok[i] = band(P.flags, 1) ~= 0 and band(P.flags, 0x20) == 0 and not hostile
            if ok[i] then n = n + 1 end
        end
    end
    if n == 0 then return end
    for _ = 1, TRIES do
        local k = w.random(4) + 1
        if ok[k] then
            ship.planetPick, ship.goal, ship.dest = 2, 1, planets[k]
            return
        end
    end
end

local function visitOrLeave(w, ship)
    if not visited(w, ship) then
        ship.dest = -1
        pickPlanet(w, ship)
        if ship.dest == -1 then leave(w, ship) end
    else
        leave(w, ship)
    end
end

local function defendPlayer(w, ship)
    local me, sys = ship.slot, ship.system
    local function ok(i)
        local o = S(w, i)
        return i ~= me and i ~= 0 and not disabled(w, o) and not dying(w, o) and sys == o.system
            and attackingPlayer(w, o)
    end
    local n = 0
    for i = 1, 35 do if ok(i) then n = n + 1 end end
    if n < 1 then
        ship.target = -1
        return
    end
    for _ = 1, TRIES do
        local k = w.random(35) + 1
        if ok(k) then
            ship.dest, ship.target, ship.goal = -1, k, 4
            return
        end
    end
end

local function defendLeader(w, ship)
    local me, ld, sys = ship.slot, ship.leader, ship.system
    local L = S(w, ld)
    local function ok(i)
        local o = S(w, i)
        if i == me or i == ld or disabled(w, o) or sys ~= o.system then return false end
        if i == 0 then return threat(w, L) end
        if ld == 0 then return threat(w, o) end
        return attacking(w, L, o)
    end
    local n = 0
    for i = 0, 35 do if ok(i) then n = n + 1 end end
    if n < 1 then
        ship.target = -1
        return
    end
    for _ = 1, TRIES do
        local k = w.random(36)
        if ok(k) then
            ship.dest, ship.target, ship.goal = -1, k, 4
            return
        end
    end
end

-- Does a warship of government g attack the player on the legal record here (ai.md, the table)?
function AIRules.legalAttack(w, g)
    local sg = system(w, S(w, 0).system).govt
    local r, G = w.legal, govt(w, g)
    local ct = G.crimeTol
    if g == sg then return r < -ct end
    if sg < 0 then return band(G.flags, 2) ~= 0 and r < ct * -2 end
    local SG = govt(w, sg)
    if G.enemy == sg or g == SG.enemy or band(SG.flags, 1) ~= 0 then return ct < r end
    if G.ally == sg or g == SG.ally then return r < 1.5 * -ct end
    return band(G.flags, 2) ~= 0 and r < ct * -2
end

local function xenoPlayerOk(w, g)
    if w.cloak or band(govt(w, g).flags, 0x40) ~= 0 then return false end
    if g == system(w, S(w, 0).system).govt then return w.legal < 1 end
    return true
end

function AIRules.chooseTarget(w, ship)
    local t = ship.target
    if t ~= -1 and S(w, t).present then return end
    local p = ship.person
    if p ~= -1 then
        if p == 510 then return attackPlayer(w, ship) end
        local P = person(w, p)
        if band(P.flags, 1) ~= 0 and P.hostile ~= 0 then return attackPlayer(w, ship) end
    end
    local mi = ship.mission
    if mi ~= -1 and mission(w, mi).active then
        local beh = mission(w, mi).behaviour
        if (beh == 0 or beh == 10) and not w.cloak then return attackPlayer(w, ship) end
        if beh == 1 or beh == 11 then
            if ship.target == 0 then ship.target = -1 end
            if ship.target ~= -1 then return end
            defendPlayer(w, ship)
            if ship.target == -1 then ship.goal, ship.dest = 12, 0 end
            return
        end
    end
    local g = ship.govt
    local me, sys = ship.slot, ship.system
    if g ~= -1 then
        local G = govt(w, g)
        local player = S(w, 0)
        if band(G.flags, 1) == 0 then
            if ship.target == -1 then
                local reach = word(ship.aggression * 600)
                local near = math.abs(single(ship.x - player.x)) <= reach
                    and math.abs(single(ship.y - player.y)) <= reach and not w.cloak and not dying(w, player)
                if near and band(G.flags, 0x40) == 0 and AIRules.legalAttack(w, g) then
                    return attackPlayer(w, ship)
                end
            end
            if ship.target == -1 and ship.leader ~= 0 and ship.mission == -1 and ship.spawnMark == -1 then
                local pc = class(w, player).govt
                if pc ~= -1 and (G.enemy == pc or g == govt(w, pc).enemy) and w.random(50) == 0
                   and not dying(w, player) then
                    return attackPlayer(w, ship)
                end
            end
        else
            local function eligible(i, o)
                return i ~= me and o.present and not disabled(w, o) and me ~= o.leader and sys == o.system
                    and o.defender == -1 and o.person ~= 511 and o.class ~= 63
            end
            local n = 0
            for i = 0, 35 do
                local o = S(w, i)
                if not dying(w, o) and o.class ~= 63 then
                    if i == 0 then
                        if xenoPlayerOk(w, g) then n = n + 1 end
                    elseif eligible(i, o) and enemy(w, ship, o) then
                        n = n + 1
                    end
                end
            end
            if n > 0 then
                for _ = 1, TRIES do
                    if ship.target ~= -1 then break end
                    local k = w.random(36)
                    local o = S(w, k)
                    if eligible(k, o) and not dying(w, o) then
                        local ok
                        if k == 0 then ok = xenoPlayerOk(w, g) else ok = enemy(w, ship, o) end
                        if ok then
                            ship.target = k
                            if k == 0 then attackPlayer(w, ship) end
                            return
                        end
                    end
                end
            end
        end
        for i = 1, 35 do
            local o = S(w, i)
            if i ~= me and o.present and not disabled(w, o) and enemy(w, ship, o) then
                ship.target = i
                return
            end
        end
    end
    if ship.ai == 6 then
        local lslot = S(w, ship.leader).slot
        local function ok(i)
            local o = S(w, i)
            return o.present and i ~= me and i ~= lslot and attackingPlayer(w, o) and sys == o.system
        end
        local n = 0
        for i = 1, 35 do if ok(i) then n = n + 1 end end
        if n > 0 then
            for _ = 1, TRIES do
                local k = w.random(36)
                if ok(k) then
                    ship.target, ship.goal = k, 4
                    break
                end
            end
        end
    end
end
local chooseTarget = AIRules.chooseTarget

-- The retreat threshold of the warship routine. A person uses the PowerPC's double arithmetic (ai.md,
-- "For the port"); the 68k's extended can come out one lower.
function AIRules.retreatThreshold(w, ship)
    local ms = AIRules.maxShield(w, ship)
    if ship.person ~= -1 then return trunc(0.01 * person(w, ship.person).coward * ms) end
    local a = ship.aggression
    if a == 1 then return trunc(0.3 * ms) end
    if a == 2 then return trunc(0.15 * ms) end
    return -0x7FFF
end

-- ---- the type routines

local function wimpy(w, ship)
    if disabled(w, ship) or ship.goal == 9 then return end
    if ship.goal == 0 then visitOrLeave(w, ship) end
    if ship.provoked > 0 and ship.target ~= -1 then
        if ship.leader == 0 then ship.goal, ship.dest = 10, 0 else ship.goal = 3 end
    end
    if ship.goal == 3 then call(w, "cry", ship) end
end

local function brave(w, ship)
    if disabled(w, ship) or ship.goal == 9 then return end
    if ship.goal == 0 then visitOrLeave(w, ship) end
    local t = ship.target
    if ship.provoked > 0 and t ~= -1 then
        local T = S(w, t)
        if abs16(single(ship.x - T.x)) < 0x4E3 and abs16(single(ship.y - T.y)) < 0x4E3 then
            if ship.jump < 1 then ship.goal = 4 end
        elseif ship.leader == 0 then
            ship.goal, ship.dest = 10, 0
        else
            ship.goal = 3
        end
    end
    t = ship.target
    if ship.goal == 3 then
        call(w, "cry", ship)
    elseif ship.goal == 4 and t ~= -1 and t ~= 0 and S(w, t).ai > 2 then
        call(w, "cry", ship)
    end
end

local function govtFlagStep(w, ship)
    local g, j = ship.govt, ship.jump
    if g ~= -1 and -900 < j and j < 1 then
        local flags = govt(w, g).flags
        if band(flags, 4) == 0 then
            if band(flags, 0x40) ~= 0 and attackingPlayer(w, ship) then ship.target, ship.goal = -1, 0 end
        elseif not attackingPlayer(w, ship) then
            attackPlayer(w, ship)
            ship.target, ship.provoked = 0, 1
        end
    end
end

local function followers(w, ship, fighters)
    local me, n = ship.slot, 0
    for i = 1, 35 do
        local o = S(w, i)
        if me == o.leader and (not fighters or o.ai == 5) and o.present and o.defender == -1
           and not disabled(w, o) then
            n = n + 1
        end
    end
    return n
end

local function warship(w, ship)
    if disabled(w, ship) or ship.goal == 9 then return end
    govtFlagStep(w, ship)
    if ship.goal == 0 then
        if ship.target == -1 then
            if ship.jump < 1 and ship.goal ~= 3 then
                chooseTarget(w, ship)
                if ship.target == -1 then visitOrLeave(w, ship) else attackGoal(w, ship) end
            end
        elseif ship.jump < 1 and ship.goal ~= 7 then
            attackGoal(w, ship)
        end
    end
    local g = ship.goal
    if ship.provoked > 0 and ship.target ~= -1 and ship.jump < 1 and g ~= 7 and g ~= 3 then attackGoal(w, ship) end
    g = ship.goal
    if g == 1 or g == 2 then
        if ship.target == -1 then
            chooseTarget(w, ship)
            if ship.target == -1 then
                if followers(w, ship, true) > 0 then ship.goal = 6 end
            elseif ship.jump < 1 then
                attackGoal(w, ship)
            end
        elseif ship.jump < 1 and ship.goal ~= 7 then
            attackGoal(w, ship)
        end
    end
    if ship.goal == 6 then
        ship.target = -1
        chooseTarget(w, ship)
        if ship.target == -1 and followers(w, ship, false) == 0 then ship.goal = 0 end
    end
    local gv = ship.govt
    if ship.provoked > 0 and ship.target ~= -1 and ship.jump < 1 then
        if gv ~= -1 and ship.pool <= 0.25 * AIRules.maxShield(w, ship) and band(govt(w, gv).flags, 0x100) ~= 0 then
            ship.goal = 3
        end
        g = ship.goal
        if g == 2 or (g ~= 7 and g ~= 3 and g ~= 11) then attackGoal(w, ship) end
    end
    if ship.target ~= -1 and ship.goal ~= 7 then
        if ship.jump < 1 then attackGoal(w, ship) end
        if ship.pool < AIRules.retreatThreshold(w, ship) and ship.leader == -1 then
            g = ship.goal
            if gv ~= -1 and band(govt(w, gv).flags, 0x10) ~= 0 and g ~= 2 and g ~= 3 and g ~= 11 then ship.goal = 3 end
        end
    end
end

local function interceptor(w, ship)
    if disabled(w, ship) then return end
    if ship.person == 511 then
        if ship.jump < 1 and ship.timer < 1 then
            if ship.scanned == 0 then
                if ship.goal ~= 4 then leave(w, ship) end
            else
                ship.goal, ship.target = 7, 0
            end
        end
        return
    end
    if ship.goal == 9 then return end
    govtFlagStep(w, ship)
    local g = ship.goal
    if ship.provoked > 0 and ship.target ~= -1 and g ~= 7 and g ~= 9 and ship.jump < 1 then ship.goal = 4 end
    if ship.scanned >= 0 and ship.scanned <= 35 and not S(w, ship.scanned).present then ship.scanned = -1 end
    g = ship.goal
    if (g == 0 or g == 1) and ship.timer < 1 then
        if ship.target == -1 then
            chooseTarget(w, ship)
            if ship.target ~= -1 and ship.jump < 1 then ship.goal = 4 end
        elseif ship.jump < 1 and S(w, ship.target).present and ship.provoked > 0 then
            ship.goal = 4
        end
        if ship.target == -1 then
            local me, sys = ship.slot, ship.system
            local function ok(i)
                local o = S(w, i)
                return i ~= me and o.present and i ~= ship.scanned and o.ai ~= 4 and (i ~= 0 or not w.cloak)
                    and sys == o.system
            end
            local n = 0
            for i = 0, 35 do if ok(i) then n = n + 1 end end
            if n > 0 then
                for _ = 1, TRIES do
                    if ship.target ~= -1 then break end
                    local k = w.random(36)
                    if ok(k) then
                        ship.target, ship.scanned, ship.goal = k, k, 7
                        if k == 0 then
                            for i = 0, 7 do
                                local m = mission(w, i)
                                if m.active and m.scanFlag and m.scanGovt ~= -1 and ship.govt == m.scanGovt then
                                    call(w, "message", ship, "scanMission", w.random(3))
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
        if ship.target == -1 and ship.goal == 0 then
            ship.landed = -2
            local p0 = system(w, ship.system).planets[1]
            if p0 == -1 then ship.goal = 6 else ship.dest, ship.goal = p0, 1 end
        end
    end
end

local function fighter(w, ship)
    if not disabled(w, ship) then
        local t, ld = ship.target, ship.leader
        if t >= 0 and t ~= ld then
            ship.goal = 4
            if ld ~= -1 and S(w, ld).leader == 0 then
                ship.target, ship.goal, ship.maneuver = -1, 0, 0
                defendPlayer(w, ship)
                if ship.target == -1 then defendLeader(w, ship) end
                if ship.target == -1 then ship.target, ship.goal = ship.leader, 5 end
            end
        end
        local g = ship.goal
        ld = ship.leader
        if ship.target == -1 and g ~= 6 and g ~= 5 and ld ~= -1 and ship.defender == -1 then
            local L = S(w, ld)
            if L.target == -1 and ld ~= 0 then
                ship.goal, ship.dest = 5, ld
            elseif ld == 0 then
                ship.goal, ship.dest = 10, ld
            elseif L.ai == 3 and ship.slot ~= L.target then
                ship.goal, ship.target = 4, L.target
            end
        end
        if S(w, ship.leader).jump > 0 then ship.goal = 11 end
    elseif ship.leader == -1 or ship.defender ~= -1 then
        ship.goal = 6
    else
        ship.goal, ship.maneuver, ship.dest = 5, 0, ship.leader
    end
end

local function jumpingOut(ship)
    local g, m = ship.goal, ship.maneuver
    return (g == 2 or g == 11 or g == 3) and (m == 4 or m == 13)
end

local function escort(w, ship)
    local ld, inh = ship.leader, class(w, ship).inherent
    if ld == -1 or not S(w, ld).present or disabled(w, S(w, ld)) then
        ship.leader, ship.ai, ship.goal, ship.maneuver = -1, inh, 0, 0
        return
    end
    if ld == 0 or not jumpingOut(S(w, ld)) then
        local g, t = ship.goal, ship.target
        if (t == -1 or g == 0 or g == 10) and (g == 10 or g == 12) and inh > 2 and ship.timer < 1 then
            if t == -1 or t == ld then ship.provoked = 0 end
            if ld == 0 then defendPlayer(w, ship) else defendLeader(w, ship) end
        end
        t = ship.target
        if ship.provoked > 0 and t ~= -1 and t ~= ship.leader then
            if inh < 3 then
                local T = S(w, t)
                if abs16(single(ship.x - T.x)) < 0xFB and abs16(single(ship.y - T.y)) < 0xFB then
                    g = ship.goal
                    if inh == 1 and g ~= 2 and g ~= 3 and g ~= 11 then ship.goal = 3 end
                    if inh == 2 then ship.goal = 4 end
                else
                    ship.provoked, ship.goal, ship.dest, ship.target = 0, 10, ship.leader, -1
                end
            else
                ship.goal = 4
                ld = ship.leader
                if ld ~= -1 and S(w, ld).leader == 0 then ship.target, ship.goal, ship.maneuver = -1, 0, 0 end
            end
        end
        g = ship.goal
        if ship.target == -1 and g ~= 6 and g ~= 11 then ship.goal, ship.dest = 10, ship.leader end
        if ship.goal == 10 and ship.leader == 0 then
            defendPlayer(w, ship)
            ship.goal, ship.dest = 10, 0
        end
    else
        for i = 1, 35 do
            local o = S(w, i)
            if threat(w, o) and o.leader ~= 0 then
                ship.goal, ship.target = 4, o.slot
                return
            end
        end
    end
end

local function defender(w, ship)
    ship.timer, ship.dest, ship.goal = 0, -1, 4
    local t = ship.target
    if t == -1 or (t ~= 0 and S(w, t).leader ~= 0) then ship.target = 0 end
end

AIRules.routines = { wimpy, brave, warship, interceptor, fighter, escort, defender = defender }

-- ---- the goal step

local function within(ship, o, r)
    return math.abs(single(ship.x - o.x)) <= r and math.abs(single(ship.y - o.y)) <= r
end
local function moving(ship, v)
    return math.abs(ship.vx) >= v or math.abs(ship.vy) >= v
end
local function nearCentre(ship)
    local dx, dy = math.abs(ship.x), math.abs(ship.y)
    return single(dx * dx + single(dy * dy)) <= 1000000
end

-- Goals 4 and 13: true when the step ends here.
local function leaderTests(w, ship)
    local ld, t = ship.leader, ship.target
    if ld ~= -1 then
        local tl = S(w, t).leader
        local drop = t == ld or ld == tl
        if not drop and tl ~= -1 and S(w, tl).leader ~= -1 then
            local ll = S(w, ld).leader
            drop = tl == S(w, tl).leader or (ll ~= -1 and S(w, ll).leader == S(w, tl).leader)
        end
        if drop then
            ship.goal, ship.maneuver, ship.target = 0, 0, -1
            return true
        end
    end
    if ld == ship.target and ship.defender == -1 then ship.provoked, ship.target, ship.goal = 0, -1, 0 end
    return false
end

local function chase(w, ship, plundering)
    if not within(ship, S(w, ship.target), 165) then
        if not w.giveUp(ship) then
            if ship.maneuver ~= 17 then ship.maneuver = 7 end
        elseif ship.ai < 3 then
            ship.goal, ship.maneuver = 3, 5
        else
            ship.maneuver = 14
        end
    else
        local m = ship.maneuver
        if m ~= 16 and not (plundering and m == 17) then ship.maneuver = 6 end
    end
end

function AIRules.goalStep(w, ship)
    if ship.timer > 0 and ship.goal ~= 10 then return end
    if ship.target ~= -1 and not S(w, ship.target).present then ship.target = -1 end
    local g = ship.goal
    if g ~= 11 and g ~= 2 and g ~= 3 then ship.jump = 0 end
    if ship.jump > 0 then
        if ship.leader == 0 then ship.goal = 11
        elseif ship.target == -1 then ship.goal = 2
        else ship.goal = 3 end
    end
    local mi = ship.mission
    g = ship.goal
    if mi ~= -1 and g ~= 8 and g ~= 11 then
        local m = mission(w, mi)
        local v = m.behaviour
        while v > 8 do v = v - 10 end
        if v == 1 then
            if not m.active or disabled(w, ship) then
                ship.ai, ship.leader = class(w, ship).inherent, -1
            else
                ship.ai, ship.leader = 6, 0
            end
        end
        if v == 0 then attackPlayer(w, ship) end
    end
    if ship.target == 0 and w.cloak then
        if ship.ai > 2 then
            ship.goal, ship.maneuver, ship.jump, ship.dest = 6, 1, 0, -1
            return
        end
        leave(w, ship)
    end
    local turn = w.turn(ship)
    local man = class(w, ship).maneuver
    if ship.goal == 1 and ship.dest ~= -1 then
        ship.jump = 0
        local P = w.planets[ship.dest]
        local dx = word(trunc(single(P.x - ship.x)))
        local dy = word(trunc(single(P.y - ship.y)))
        local r = word((8 - turn) * 0x30)
        if math.abs(dx) <= r and math.abs(dy) <= r then
            if moving(ship, 0.35) then
                ship.maneuver = 1
            else
                ship.vx, ship.vy = 0, 0
                ship.landed, ship.maneuver, ship.goal = ship.dest, 0, 0
                ship.timer = w.random(200) + 300
            end
        else
            ship.maneuver = 2
        end
    end
    if ship.goal == 2 then
        if nearCentre(ship) then ship.maneuver = 3
        elseif moving(ship, 0.7) then ship.maneuver = 1
        else ship.maneuver = 4 end
    end
    if ship.goal == 11 then ship.dest, ship.maneuver = S(w, ship.leader).dest, 13 end
    if ship.goal == 3 then
        if ship.jump < 1 then
            if ship.target == -1 then
                ship.goal, ship.provoked = 0, 0
            else
                local T = S(w, ship.target)
                if abs16(single(ship.x - T.x)) < 0xFB and abs16(single(ship.y - T.y)) < 0xFB and ship.maneuver ~= 4 then
                    ship.maneuver = 5
                elseif nearCentre(ship) then ship.maneuver = 3
                elseif moving(ship, 0.35) then ship.maneuver = 1
                else ship.maneuver = 4 end
            end
        elseif nearCentre(ship) then
            ship.jump, ship.maneuver = 0, 3
        else
            ship.maneuver = 4
        end
    end
    if ship.goal == 4 then
        ship.jump = 0
        if ship.target == -1 or ship.timer > 0 then
            ship.goal = 0
        else
            if leaderTests(w, ship) then return end
            local T = S(w, ship.target)
            if not T.present or dying(w, T) then
                ship.target, ship.provoked, ship.goal = -1, 0, 0
            else
                chase(w, ship, false)
                if not disabled(w, ship) then call(w, "launchFighters", ship) end
            end
        end
    end
    if ship.goal == 13 then
        ship.jump = 0
        if ship.target == -1 or ship.timer > 0 then
            ship.goal = 0
        else
            if leaderTests(w, ship) then return end
            local t = ship.target
            local T = S(w, t)
            if not T.present then
                ship.target, ship.dest, ship.provoked, ship.goal = -1, -1, 0, 0
            elseif not disabled(w, T) then
                ship.dest = -1
                chase(w, ship, true)
            elseif not T.boarded then
                ship.dest = t
                local r = word((10 - man) * 0x1E)
                if within(ship, T, r) then ship.maneuver = 15
                elseif within(ship, T, word(r * 2)) then ship.maneuver = 11
                else ship.maneuver = 9 end
            else
                ship.goal, ship.maneuver, ship.target, ship.dest = 0, 0, -1, -1
            end
        end
    end
    local ld = ship.leader
    if ship.goal == 5 and ld ~= -1 and ship.defender == -1 then
        ship.dest = ld
        ship.maneuver = within(ship, S(w, ld), word((10 - man) * 0x32)) and 8 or 11
        if ld == 0 and w.cloak then ship.maneuver = 1 end
    end
    ld = ship.leader
    if ship.goal == 10 and ld ~= -1 and ship.defender == -1 then
        ship.dest = ld
        local r = word((10 - man) * 0x1E)
        if ld == 0 and w.cloak then ship.maneuver = 1
        elseif within(ship, S(w, ld), r) then ship.maneuver = 12
        elseif within(ship, S(w, ld), word(r * 2)) then ship.maneuver = 11
        else ship.maneuver = 9 end
    end
    if ship.goal == 12 then
        ship.jump, ship.dest, ship.target = 0, 0, -1
        local player = S(w, 0)
        if player.jump < 1 then
            if w.cloak then ship.maneuver = 1
            elseif within(ship, player, word((10 - man) * 0x1E)) then ship.maneuver = 12
            elseif within(ship, player, word((10 - man) * 0x3C)) then ship.maneuver = 11
            else ship.maneuver = 9 end
        else
            ship.goal = 11
        end
    end
    if ship.goal == 6 then ship.jump, ship.maneuver = 0, 1 end
    if ship.goal == 7 then
        local t = ship.target
        if t == -1 or ship.timer > 0 then
            ship.goal = 0
        elseif not S(w, t).present then
            ship.target, ship.goal = -1, 0
        elseif not within(ship, S(w, t), 180) then
            ship.maneuver = 9
        elseif t == 0 then
            local customs = ship.person == 511
            local player = S(w, 0)
            local rx, ry = 0, 0
            if not customs then rx, ry = single(ship.vx - player.vx), single(ship.vy - player.vy) end
            if math.abs(rx) >= 0.35 or math.abs(ry) >= 0.35 then
                ship.dest, ship.maneuver = 0, 12
            elseif customs then
                ship.scanned = 0
                call(w, "message", ship, "scan511", w.random(3))
                if w.scanCount < 0x1F then
                    leave(w, ship)
                else
                    ship.goal, ship.target, ship.dest, ship.provoked = 4, 0, -1, 1
                end
            else
                ship.dest, ship.target, ship.goal, ship.maneuver = -1, -1, 0, 0
                call(w, "scan", ship)
            end
        else
            ship.goal, ship.target = 0, -1
        end
    end
    if ship.goal == 8 then ship.jump, ship.maneuver = -999, 10 end
    if ship.goal == 9 and ship.target ~= -1 then
        local t = ship.target
        local T = S(w, t)
        ship.maneuver = 11
        if within(ship, T, 180) then
            if moving(ship, 0.35) then
                ship.maneuver = 1
            else
                ship.vx, ship.vy = 0, 0
                if T.fuel >= 100 then
                    if t == 0 then call(w, "message", ship, "boarded") end
                    ship.goal, ship.maneuver, ship.target, ship.dest = 0, 0, -1, -1
                else
                    T.fuel = single(T.fuel + 1)
                end
            end
        end
    end
    if ship.goal == 0 then ship.maneuver = 0 end
end

-- The type routine for the ship, as the AI routine calls it each frame (the defender routine for a
-- planetary defender).
function AIRules.typeRoutine(w, ship)
    if ship.defender ~= -1 then return defender(w, ship) end
    return AIRules.routines[math.max(1, math.min(6, ship.ai))](w, ship)
end

-- The AI routine's decision half for one ship (CODE 1 +0x61E, before steering). Escape pods (class 63)
-- are WP4.3b's.
-- The reaction to a hit (the end of HitShip, CODE 1 +0xC09C to +0xC5CC). T is the ship hit, s the
-- shooter's slot (-1 for none), damage the hit's MassDmg + EnergyDmg, and intended whether the shot's
-- target was T. Call it only for hits that provoke (ai.md, "The reaction to a hit").
function AIRules.react(w, T, s, damage, intended)
    if T.ai <= 0 then return end
    local Sh, player = S(w, s), S(w, 0)
    if s == T.slot and Sh.defender == -1 and T.defender == -1 then return end
    local react = false
    if T.defender ~= -1 or Sh.defender ~= -1 then
        react = not (T.defender ~= -1 and Sh.defender ~= -1)
    else
        if T.govt ~= Sh.govt then react = true end
        if T.leader ~= -1 then
            if T.leader ~= s then react = true end
            if Sh.leader ~= -1 and Sh.leader ~= T.leader then react = true end
        end
        local playerSide = s == 0 or Sh.leader == 0
        if T.govt == -1 then
            if playerSide then react = true end
        else
            -- A stray shot from the player's side at a government ship, while the player stands well there.
            if system(w, player.system).govt >= 0 and playerSide and player.target ~= T.slot
               and w.legal >= word(2 * govt(w, T.govt).crimeTol) then
                react = false
            end
            if T.govt == Sh.govt then react = false end
        end
        if react and not intended then
            if s == 0 then
                local pt = player.target
                if pt == T.slot then
                    react = true
                elseif pt ~= -1 then
                    if enemy(w, T, S(w, pt)) then react = false elseif w.random(50) ~= 0 then react = false end
                end
            elseif s > 0 and Sh.target ~= T.slot then
                react = false
            end
        end
        if react and T.govt ~= -1 and s == 0 and govt(w, T.govt).shootPenalty <= 0 and w.random(25) ~= 0 then
            react = false
        end
        if s ~= -1 then
            -- The player's fighter does not draw off a ship attacking the player near the player.
            if Sh.leader == 0 and Sh.ai == 5 and T.target == 0
               and math.abs(single(T.x - player.x)) <= 320 and math.abs(single(T.y - player.y)) <= 320 then
                react = false
            end
            if T.leader ~= -1 and T.leader == Sh.leader then react = false end
        end
        if T.jump > 0 then react = false end
        local a = T.leader ~= -1 and S(w, T.leader).leader or -1
        local b = (Sh.leader ~= -1 and s ~= 0) and S(w, Sh.leader).leader or -1
        if a == b and a ~= -1 then react = false end
    end
    if not react then return end
    if T.defender == -1 then
        T.provoked, T.target = word(T.provoked + damage), s
    else
        T.provoked, T.target = word(T.provoked + word(30 * damage)), 0
    end
    if s == 0 then attackPlayer(w, T) end
    if T.timer > 20 then T.timer = 20 end
    if s == 0 and T.defender == -1 then
        if T.person ~= -1 and band(person(w, T.person).flags, 1) ~= 0 then call(w, "grudge", T.person) end
        if T.goal == 9 then T.dest, T.target, T.timer, T.goal, T.maneuver = -1, -1, 0, 0, 0 end
        T.target = 0
    end
end

function AIRules.think(w, ship)
    if ship.mission ~= -1 and not mission(w, ship.mission).active then
        ship.mission = -1
        if ship.leader ~= -1 then
            ship.ai, ship.leader = class(w, ship).inherent, -1
            leave(w, ship)
        end
    end
    if ship.jump < -900 then
        ship.goal = 8
    elseif ship.maneuver ~= 4 and ship.maneuver ~= 13 then
        AIRules.typeRoutine(w, ship)
    end
    AIRules.goalStep(w, ship)
end

-- ---- WP4.3d: the player's orders, the piracy police and the bay

-- A fighter's recall (PowerPC 0x10009470): back to its leader to land.
function AIRules.recall(ship)
    ship.target, ship.dest, ship.goal = -1, ship.leader, 5
end

-- Form up (PowerPC 0x1000948C): follow the leader (goal 12 for the player's escorts), and recall the ship's
-- own fighters.
function AIRules.formUp(w, ship)
    ship.target, ship.dest = -1, ship.leader
    if ship.ai == 5 then ship.goal = 10 elseif ship.leader == 0 then ship.goal = 12 else ship.goal = 10 end
    for s = 1, 35 do
        local f = w.ships[s]
        if f and f.present and s ~= ship.slot and f.leader == ship.slot and f.ai == 5 then AIRules.recall(f) end
    end
end

-- The escort keys (PowerPC 0x10027830, the player's step). cmd 0: recall fighters (Recall with Option);
-- 1: form up (Recall); 2: fighters attack the player's target (Escort Retarget); 3: hold position.
-- Each ship following the player and not in hyperspace takes the order unless it has that goal already.
-- Returns how many ships took it; the caller shows the message and queues the voice cue.
function AIRules.escortCommand(w, cmd)
    local P, count = S(w, 0), 0
    for s = 1, 35 do
        local ship = w.ships[s]
        if ship and ship.present and ship.leader == 0 and ship.jump > -900 and ship.jump < 1 then
            if cmd == 0 and ship.goal ~= 5 and ship.ai == 5 then
                AIRules.recall(ship)
                count = count + 1
            elseif cmd == 1 and ship.goal ~= 10 then
                AIRules.formUp(w, ship)
                if ship.ai == 6 then ship.timer = w.random(150) + 100 end
                count = count + 1
            elseif cmd == 2 and ship.goal ~= 4 and ship.ai == 5 and P.target ~= -1 and P.target ~= 0
                    and S(w, P.target).leader ~= 0 then
                ship.goal, ship.target = 4, P.target
                count = count + 1
            elseif cmd == 3 and ship.goal ~= 6 then
                ship.goal, ship.target, ship.dest = 6, -1, -1
                count = count + 1
            end
        end
    end
    return count
end
AIRules.escortMessages = {
    [0] = "Acknowledged - fighters returning to mothership.",
    "Acknowledged - escorts returning to formation.",
    "Affirmative - fighters engaging new target.",
    "Affirmative - escorts holding position.",
}
-- The voice cue for each order (PowerPC 0x1006F080): snd 700 + 10 × cue + Random(count).
AIRules.escortCues = { [0] = 0, 0, 1, 3 }

-- A shot that newly disables ship slot t (PowerPC 0x10062960): true when one of the player's ships (AI type
-- above 2) is attacking it, for the victory cue (2).
function AIRules.escortVictory(w, t)
    for s = 1, 35 do
        local ship = w.ships[s]
        if ship and ship.present and s ~= t and ship.leader == 0 and ship.target == t and ship.ai > 2
                and ship.goal == 4 then
            return true
        end
    end
    return false
end

-- DoGoodSamaritan, the piracy police (PowerPC 0x1000870C; boarding.md): warships and interceptors that
-- are not attacking go after the aggressor A for attacking victim V. Original behaviour (samaritanStops):
-- the first of them that counts V as an enemy stops the whole search.
function AIRules.samaritan(w, V, A)
    if V.person == 511 or A.person == 510 then return end
    local vg, ag = V.govt, A.govt
    local VG = govt(w, vg)
    if vg ~= -1 and band(VG.flags, 0x800) ~= 0 then return end
    local stops = not OriginalBehaviour.isFixed("samaritanStops")
    for s = 1, 35 do
        local ship = w.ships[s]
        if ship and ship.present and (ship.ai == 3 or ship.ai == 4) and ship.goal ~= 4 then
            local help = ship.person ~= 511
            if enemy(w, ship, V) then
                if stops then return end
                help = false
            end
            local sg = ship.govt
            local SG = govt(w, sg)
            if sg ~= -1 and vg ~= -1 then
                help = help and VG.enemy ~= sg and vg ~= SG.enemy
                if band(VG.flags, 1) ~= 0 and vg ~= sg then help = false end
                local related = vg == sg or (SG.ally ~= -1 and SG.ally == vg) or (VG.ally ~= -1 and VG.ally == sg)
                if band(SG.flags, 2) == 0 and not related then help = false end
                if SG.ally ~= -1 and ag == SG.ally then help = false end
                if ag ~= -1 and govt(w, ag).ally ~= -1 and govt(w, ag).ally == sg then help = false end
            end
            if sg ~= -1 and vg == -1 and band(SG.flags, 2) == 0 then help = false end
            if vg ~= -1 and band(VG.flags, 0x820) ~= 0 then help = false end
            if sg == -1 and vg ~= -1 and band(VG.flags, 1) ~= 0 then help = false end
            if help then ship.goal, ship.target = 4, A.slot end
        end
    end
end

-- The player's fighters of class c still out (PowerPC 0x1005F0B8): present, leader 0, AI type 5 and no
-- mission.
function AIRules.fightersOut(w, c)
    local count = 0
    for s = 1, 35 do
        local ship = w.ships[s]
        if ship and ship.present and ship.class == c and ship.leader == 0 and ship.ai == 5 and ship.mission == -1 then
            count = count + 1
        end
    end
    return count
end
