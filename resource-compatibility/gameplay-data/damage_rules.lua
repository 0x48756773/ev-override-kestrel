-- RE4 damage. Pool, thresholds and timers use whole points and nominal game frames.
DamageRules = { framesPerSecond = 30, counterPeriod = 1025, deathWait = 240 }

local function hasFlag(flags, mask)
    return math.floor((flags or 0) / mask) % 2 == 1
end

local function trunc(value)
    return value < 0 and math.ceil(value) or math.floor(value)
end

function DamageRules.interval(shieldRe, other, gameSpeed)
    if other then shieldRe = math.floor(shieldRe * 0.65) end
    return math.max(1, trunc(shieldRe / (gameSpeed or 1)))
end

-- WP5.3b: the player's cheats (cheats.lua), or nil when they're off or not loaded.
local function playerCheat(condition, name)
    local cheats = condition.player and rawget(_G, "Cheats")
    return cheats and cheats.on(name)
end
DamageRules.playerCheat = playerCheat

function DamageRules.setPool(condition, pool)
    -- god: the pool never falls. shields: shields stay full. armor: the pool stays at or above 0, so armour
    -- stays full while shields still drain.
    if playerCheat(condition, "god") and condition.pool and pool < condition.pool then pool = condition.pool end
    if playerCheat(condition, "shields") and condition.maxShields then pool = math.max(pool, condition.maxShields) end
    if playerCheat(condition, "armor") then pool = math.max(pool, 0) end
    condition.pool = trunc(pool)
    condition.shields = math.max(condition.pool, 0)
    condition.armor = condition.maxArmor + math.min(condition.pool, 0)
    condition.disabled = not condition.player and (condition.derelict or -condition.pool >= condition.disableDamage)
    if not condition.dying and condition.pool < -condition.maxArmor then
        condition.dying = true
        condition.deathRemaining = condition.deathDelay * (condition.player and 3 or 1)
    end
end

function DamageRules.new(class, options)
    options = options or {}
    local fields = class.fields
    local player = options.player == true
    local stats = player and options.stats or fields
    local maxShields, maxArmor = stats.Shield, stats.Armor
    if options.person and not player then
        maxShields = math.max(0, trunc(fields.Shield * options.person.fields.ShieldMod / 100))
    end
    local flags = fields.Flags
    local tough = hasFlag(flags, 0x0010)
    local shieldRe = stats.raw and stats.raw.ShieldRe or stats.ShieldRe
    local condition = {
        player = player, derelict = options.derelict == true,
        maxShields = maxShields, maxArmor = maxArmor,
        disableDamage = 1 + math.floor(maxArmor * (tough and 9 or 33333) / (tough and 10 or 100000)),
        damageCap = tough and 0.85 or 0.60,
        shieldRe = shieldRe, shieldGain = 0.01 * maxShields,
        rechargeInterval = DamageRules.interval(shieldRe, not player and not options.escort),
        deathDelay = math.max(0, fields.DeathDelay), mass = fields.Mass, crew = math.max(1, fields.Crew or 0),
        immune = class.id == 191, armorOnTarget = hasFlag(flags, 0x0100),
        dying = false, destroyed = false,
    }
    local pool = maxShields
    if options.pool ~= nil then
        pool = math.max(-maxArmor, math.min(maxShields, options.pool))
    elseif options.snapshot then
        local snapshot = options.snapshot
        pool = snapshot.armor < maxArmor and math.max(0, snapshot.armor) - maxArmor
            or math.min(maxShields, math.max(0, snapshot.shields))
    elseif options.derelict and options.person and not player then
        pool = trunc(-maxArmor * condition.damageCap)
    end
    DamageRules.setPool(condition, pool)
    return condition
end

function DamageRules.amount(armor, mass, energy)
    local damage = trunc(armor and mass + energy / 4 or mass / 4 + energy)
    return math.max((mass > 0 or energy > 0) and 1 or 0, damage)
end

-- scale: WP6.12's difficulty multiplier (difficulty.lua), nil on Normal.
function DamageRules.hit(condition, source, mass, energy, options, scale)
    if condition.immune or condition.destroyed or playerCheat(condition, "god") then return end
    local pool, disabled, dying = condition.pool, condition.disabled, condition.dying
    local damage = DamageRules.amount(pool < 0, mass, energy)
    if scale and damage > 0 then damage = math.max(1, trunc(damage * scale)) end
    if options then
        if options.cantDestroy and pool - damage < -condition.maxArmor then
            damage = trunc(pool + condition.damageCap * condition.maxArmor)
        end
        if options.noCarryover and pool >= 0 and pool - damage < 0 then damage = pool end
    end
    condition.lastHit = source
    DamageRules.setPool(condition, pool - math.max(0, damage))
    return not disabled and condition.disabled, not dying and condition.dying
end

function DamageRules.blast(mass)
    if mass >= 100 then
        return trunc(50 + 0.15 * mass), trunc(25 + 0.075 * mass)
    end
end

function DamageRules.inBlast(dx, dy, halfWidth)
    return math.abs(dx) <= halfWidth and math.abs(dy) <= halfWidth
end

-- The small-explosion signal is consumed by the effects hook. The descriptor
-- marks the frame on which the ship is no longer present.
function DamageRules.update(condition, frame, random)
    if condition.destroyed then
        if condition.outcomeRemaining and condition.outcomeRemaining > 0 then
            condition.outcomeRemaining = condition.outcomeRemaining - 1
            if condition.outcomeRemaining == 0 then return "outcome" end
        end
    elseif condition.dying then
        local timer = condition.deathRemaining - 1
        condition.deathRemaining = timer
        if timer <= 2 then
            condition.destroyed = true
            if condition.player then condition.outcomeRemaining = DamageRules.deathWait end
            return { mass = condition.mass, deathDelay = condition.deathDelay }
        end
        local denominator = timer < 20 and 1 or timer < 40 and 2 or timer < 60 and 4 or 8
        if random(denominator) == 1 then return "small" end
    elseif not condition.disabled and condition.pool < condition.maxShields
       and frame % DamageRules.counterPeriod % condition.rechargeInterval == 0 then
        local gain = condition.shieldGain
        if gain < 1 and OriginalBehaviour.isFixed("smallShieldStall") then gain = 1 end
        local pool = trunc(condition.pool + gain)
        if condition.player then pool = math.min(condition.maxShields, pool) end
        if pool ~= condition.pool then DamageRules.setPool(condition, pool) end
    end
end

function DamageRules.personEscapes(person, legal, government)
    return person ~= nil and (hasFlag(person.fields.Flags, 0x0002) or legal:hasFlag(government, "noEscapePods"))
end

function DamageRules.creditHit(pilot, legal, system, ship, source, newlyDisabled, firstLethal)
    -- The player and ships following the player (leader 0): escorts and, from WP4.1d, the player's fighters.
    if source ~= "player" and not (type(source) == "table" and (source.playerEscort or source.playerFighter)) then return end
    local mission = ship.missionShip or ship.mission
    if newlyDisabled and not mission then
        legal:adjust(pilot, system, -legal:penalty(ship.govt, "Disab"))
    end
    -- WP6.24 statistics: each ship counts once, whichever setting repeatKillCredit has.
    if PilotStats and newlyDisabled then PilotStats.disable(pilot, ship.govt or -1) end
    if PilotStats and firstLethal and ship.condition.pool < -ship.condition.maxArmor then
        PilotStats.kill(pilot, ship.govt or -1)
    end
    if ship.condition.pool < -ship.condition.maxArmor
       and (firstLethal or not OriginalBehaviour.isFixed("repeatKillCredit")) then
        local kills = pilot.kills + ship.condition.crew
        if kills >= 1 and kills <= 31999 then pilot.kills = kills end
        if not mission then legal:adjust(pilot, system, -legal:penalty(ship.govt, "Kill")) end
    end
end

function DamageRules.playerOutcome(pilot, stats, manualEject)
    if stats.escapePod and (stats.autoEject or manualEject) then return "rescue" end
    return pilot.strict and "strict" or "restore"
end

function DamageRules.finishPlayer(pilot, outcome, save)
    if outcome == "strict" then
        pilot.dead = true
        return save()
    end
end
