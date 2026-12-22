-- Live adapter for WP4.1 weapons. Keep sources stable for the life of a shot.
FlightDamage = { playerSource = "player" }
FlightDamage.__index = FlightDamage

function FlightDamage.new(traffic, pilot, legal, body)
    return setmetatable({ traffic = traffic, pilot = pilot, legal = legal, playerBody = body }, FlightDamage)
end

function FlightDamage:attach(ship)
    ship.condition = DamageRules.new(ship.class, { person = ship.person,
        derelict = self.legal:hasFlag(ship.govt, "derelict"), escort = ship.playerEscort or ship.playerFighter })
    ship.shields, ship.armor, ship.maxShields, ship.maxArmor = nil, nil, nil, nil
end

function FlightDamage:syncPlayer()
    local condition = self.pilot.condition
    self.pilot.shields, self.pilot.armor = condition.shields, math.max(0, condition.armor)
end

function FlightDamage:releaseEscort(ship)
    if not ship.playerEscort then return end
    ship.playerEscort, ship.aiType = nil, ship.class.fields.InherentAI
    ship.condition.rechargeInterval = DamageRules.interval(ship.condition.shieldRe, true)
    FlightMotion.applyStats(ship.body, ship.class, ship.motionStats, false, ship.skill)
    if self.traffic.hired then self.traffic.hired:lose(ship) end
    if self.onEscortReleased then self.onEscortReleased(ship) end
end

-- target is the pilot or a current traffic record. For a decoded weapon the
-- options table may occupy the energy argument. Raw hits take it as argument five.
function FlightDamage:hit(source, target, weaponOrMass, energy, options)
    assert(source ~= nil, "A hit needs a named source")
    local system = self.traffic.system
    if not system or target.removed then return end
    local player = target == self.pilot
    if player and (target.portId or target.dead) then return end
    if not player and target.entry ~= self.traffic.epoch then return end
    local condition = target.condition
    if condition.immune or condition.destroyed or DamageRules.playerCheat(condition, "god") then return end

    local mass, impact = weaponOrMass, 0
    if type(weaponOrMass) == "table" then
        local fields = weaponOrMass.fields or weaponOrMass
        options = options or (type(energy) == "table" and energy or nil)
        mass, energy, impact = fields.MassDmg, fields.EnergyDmg, fields.Impact or 0
    end
    if options then
        impact = options.impact or impact
        local jumping = player and self.playerJumping() or target.jumping
        if impact > 0 and options.sourceX and options.sourceY and not jumping and condition.mass > 0 then
            FlightMotion.knockback(player and self.playerBody or target.body,
                player and self.playerClass() or target.class, options.sourceX, options.sourceY, impact)
        end
    end

    local pool = condition.pool
    -- WP6.12: the difficulty level scales hits on the player and on ships hostile to the player.
    local scale = Difficulty and Difficulty.damageScale(self.pilot, player, not player and target.hostileToPlayer)
    local disabled, firstLethal = DamageRules.hit(condition, source, mass, energy, options, scale)
    DamageRules.creditHit(self.pilot, self.legal, system.id, target, source, disabled, firstLethal)
    local missions = self.traffic.missionFlight
    if not player and disabled and missions then missions:event(target, "disabled") end
    if player then
        self:syncPlayer()
        if condition.pool < pool and self.onPlayerHit then self.onPlayerHit() end
    elseif condition.disabled then
        self:releaseEscort(target)
    end
    if disabled and self.onDisabled then self.onDisabled(target, source) end
    if options and options.provoke and not player and self.onProvoked then
        self.onProvoked(target, source, mass, energy, options.intended)
    end
    return true
end

function FlightDamage:blast(source, body, mass)
    local halfWidth, amount = DamageRules.blast(mass)
    if not halfWidth then return end
    local position = body.position
    local options = { impact = 1000, sourceX = position.x, sourceY = position.y, cantDestroy = true, noCarryover = true }
    local function hitInRange(target, targetBody)
        local point = targetBody.position
        if target ~= source and DamageRules.inBlast(point.x - position.x, point.y - position.y, halfWidth) then
            self:hit(source, target, amount, amount, options)
        end
    end
    for _, ship in ipairs(self.traffic.ships) do hitInRange(ship, ship.body) end
    hitInRange(self.pilot, self.playerBody)
end

function FlightDamage:finishNpc(ship, explosion)
    local escaped = DamageRules.personEscapes(ship.person, self.legal, ship.govt)
    self.traffic:remove(ship, not escaped)
    if explosion then
        self:blast(ship, ship.body, explosion.mass)
        if self.onExplosion then self.onExplosion(ship, explosion, escaped) end
    end
end

function FlightDamage:updateNpc(ship, frame)
    local event = DamageRules.update(ship.condition, frame, self.traffic.random)
    if event == "small" then
        if self.onSmallExplosion then self.onSmallExplosion(ship) end
    elseif event then
        self:finishNpc(ship, event)
        return true
    end
    if ship.condition.disabled then self:releaseEscort(ship) end
end

function FlightDamage:requestEject(stats, eject)
    local condition = self.pilot.condition
    if condition.dying and not condition.destroyed and stats.escapePod and (stats.autoEject or eject) then
        condition.ejected = true
    end
end

function FlightDamage:updatePlayer(frame, stats)
    self.frame = frame
    local condition = self.pilot.condition
    local event = DamageRules.update(condition, frame, self.traffic.random)
    self:syncPlayer()
    if event == "small" then
        if self.onSmallExplosion then self.onSmallExplosion(self.pilot) end
    elseif event == "outcome" then
        self.onPlayerDeath(DamageRules.playerOutcome(self.pilot, stats, condition.ejected))
        return true
    elseif event then
        self.playerBody:halt()
        self.playerBody.collisionType = 0
        self:blast(self.pilot, self.playerBody, event.mass)
        if self.onExplosion then self.onExplosion(self.pilot, event, condition.ejected or false) end
    end
end
