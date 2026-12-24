-- WP4.1c: the player's weapons in flight: fire, shots, beams, hits, blasts and explosions.
-- Rules: resource-compatibility/gameplay-data/weapon_rules.lua. Findings: reverse-engineering/findings/weapons.md.
-- WP4.3c adds other ships' fire: FlightAI calls npcShot, npcBeam and npcSound when AIRules fires. Such shots
-- and beams carry their owner, can hit the player, and pass over the owner's friends (otherShotSkips).
-- WP4.1d: jamming, the cloak and decoys in guidance, missiles turning on their shooter (owner -1 after),
-- smoke puffs, and fighter bays (Guidance 99), which launch a ship through FlightAI.
-- WP6.33: shots burst on the system's asteroids (FlightAsteroids), and missiles are decoyed by them.
FlightWeapons = { maxShots = 128, maxBeams = 8, source = "player" }
FlightWeapons.__index = FlightWeapons

-- Beam colours (Bible, wëap Graphic for beams). Two-colour beams draw a second pass ProxRadius + 2 wide
-- (PowerPC 0x10022648). Port choice: the first colour named is the core and the second the wider pass.
local red, green, blue = { 255, 0, 0 }, { 0, 255, 0 }, { 0, 0, 255 }
local cyan, magenta, yellow = { 0, 255, 255 }, { 255, 0, 255 }, { 255, 255, 0 }
local beamColors = {
    [-2] = { red }, [-3] = { green }, [-4] = { blue }, [-5] = { cyan }, [-6] = { magenta }, [-7] = { yellow },
    [-8] = { magenta, red }, [-9] = { yellow, green }, [-10] = { cyan, blue },
}

local function trunc(value)
    return value < 0 and math.ceil(value) or math.floor(value)
end

function FlightWeapons.loadWeapons()
    local weapons = {}
    for _, reference in ipairs(ClassicRecord.references("wëap")) do
        local reader = Resource.Reader(reference)
        local bytes = {}
        while reader.bytesAvailable do bytes[#bytes + 1] = string.char(reader:readByte()) end
        local data = table.concat(bytes)
        local record = assert(ClassicRecord.decode(data, OverrideLayouts["wëap"]))
        record.id = reader.id
        local weapon = WeaponRules.load(record, #data)
        weapon.name, weapon.secondary = reader.name, weapon.flags % 4 >= 2
        weapons[weapon.id] = weapon
    end
    return weapons
end

-- options: traffic, pilot, body, outfits (the OutfitRules catalog), makeSprite, width (the flight view),
-- height, ship() -> class, stats, sprite, asteroidLayer and podLayer (below the ships).
function FlightWeapons.new(options)
    local self = setmetatable({
        options = options, weapons = FlightWeapons.loadWeapons(), sprites = {}, cues = {},
        shots = {}, beams = {}, effects = {}, reload = {}, looping = {}, slots = {}, puffs = {}, icons = {},
        toggle = -1, turretSlot = 0, counter = 0,
        totals = { launched = 0, beams = 0, hits = 0, beamHits = 0, blasts = 0, explosions = 0, sounds = 0 },
    }, FlightWeapons)
    -- WeaponRules draws 0 .. n - 1; traffic draws 1 .. n.
    self.random = function(n) return options.traffic.random(n) - 1 end
    self.asteroids = FlightAsteroids.new({ layer = options.asteroidLayer, makeSprite = options.makeSprite, random = self.random })
    self.pods = FlightJettison.new({ layer = options.podLayer, makeSprite = options.makeSprite, random = self.random })
    local base = Canvas(Size(1, 1))
    self.layer = SceneEntity(base)
    self.layer.anchorPoint = AxisOrigin.TopLeft
    -- Smoke puffs are pooled sprites in their own layer, under the beams as when both shared one canvas.
    -- Redrawing and re-uploading a canvas the size of the view each frame for them took most of a frame at
    -- full screen (plans/port-bugs.md, fixed item 4).
    self.puffLayer = SceneEntity(Canvas(Size(1, 1)))
    self.puffLayer.anchorPoint = AxisOrigin.TopLeft
    self.layer:addChildEntity(self.puffLayer)
    self.puffPool, self.puffImages = {}, {}
    self.beamCanvas = Canvas(Size(options.width, options.height))
    self.beamEntity = SceneEntity(self.beamCanvas)
    self.beamEntity.anchorPoint = AxisOrigin.TopLeft
    self.beamEntity.hidden = true
    self.layer:addChildEntity(self.beamEntity)
    return self
end

-- WP6.8: the flight view changed size; beams are drawn into a canvas the size of the view.
function FlightWeapons:resize(width, height)
    self.options.width, self.options.height = width, height
    local old = self.beamEntity
    self.beamCanvas = Canvas(Size(width, height))
    self.beamEntity = SceneEntity(self.beamCanvas)
    self.beamEntity.anchorPoint = AxisOrigin.TopLeft
    self.beamEntity.hidden = true
    self.layer:removeChildEntity(old)
    self.layer:addChildEntity(self.beamEntity)
end

function FlightWeapons:sprite(id)
    local sprite = self.sprites[id]
    if sprite == nil then
        sprite = SpriteIndex.load(id) or false
        self.sprites[id] = sprite
    end
    return sprite or nil
end

function FlightWeapons:cue(id)
    local cue = self.cues[id]
    if cue == nil then
        local reference = Resource.Descriptor.typedIdentified("snd ", id)
        cue = reference:valid() and Legacy.Macintosh.Sound(reference) or false
        self.cues[id] = cue
    end
    return cue or nil
end

function FlightWeapons:play(id)
    local cue = id and self:cue(id)
    if cue then
        cue:play()
        self.totals.sounds = self.totals.sounds + 1
    end
end

-- The player's weapons and their live ammunition, indexed by wëap ID: installed outfits plus the class's
-- stock weapons that have no outfit (as the combat panel counts them). The panel reads the same table.
function FlightWeapons:state()
    local class, stats = self.options.ship()
    local pilot = self.options.pilot
    -- A table someone else supplied (a check's fixture) is kept; this module's own follows the stats.
    if not pilot.weaponState or (pilot.weaponState == self.built and self.statsRef ~= stats) then
        local state = { weapons = {}, ammunition = {}, builtIn = {} }
        for id, count in pairs(stats.weapons) do state.weapons[id] = count end
        for id, count in pairs(stats.ammunition) do state.ammunition[id] = count end
        local fields = class.fields
        for slot, id in ipairs(fields.WeapType) do
            local count = fields.WeapCount[slot]
            if self.weapons[id] and not self.options.outfits.weaponOutfit[id] and count > 0 then
                state.weapons[id] = (state.weapons[id] or 0) + count
                state.ammunition[id] = (state.ammunition[id] or 0) + math.max(0, fields.AmmoLoad[slot])
                state.builtIn[id] = true
            end
        end
        OutfitRules.applyForklift(pilot, state, pilot.weaponState ~= nil)
        pilot.weaponState, self.statsRef, self.built = state, stats, state
    end
    return pilot.weaponState
end

-- Ammunition is spent from the live table, and from the ammunition outfits so that landing and saving keep it.
function FlightWeapons:spendAmmunition(id, left)
    local state, pilot = self:state(), self.options.pilot
    local spent = (state.ammunition[id] or 0) - left
    state.ammunition[id] = left
    local outfitId = self.options.outfits.ammoOutfit[id]
    local _, stats = self.options.ship()
    while spent > 0 and outfitId and (pilot.outfits[outfitId] or 0) > 0 do
        pilot.outfits[outfitId] = pilot.outfits[outfitId] - 1
        if pilot.outfits[outfitId] == 0 then pilot.outfits[outfitId] = nil end
        if stats.ammunition[id] then stats.ammunition[id] = math.max(0, stats.ammunition[id] - 1) end
        spent = spent - 1
    end
end

local function position(body)
    local m = body.motion
    return m.x, m.y, m.vx, m.vy, m.heading
end

function FlightWeapons:shooter()
    local x, y, vx, vy, heading = position(self.options.body)
    return { x = x, y = y, vx = vx, vy = vy, heading = heading, isPlayer = true, system = self.system }
end

local function targetPoint(target)
    if not target or target == -1 or target.removed then return nil end
    local x, y, vx, vy = position(target.body)
    return { x = x, y = y, vx = vx, vy = vy }
end

-- Fire one weapon if its reload allows (weapons.md, "Player fire"). target: the panel's target or nil.
function FlightWeapons:fire(id, target, jumping)
    local weapon, state = self.weapons[id], self:state()
    local installed = state.weapons[id] or 0
    local pilot = self.options.pilot
    if not weapon or installed <= 0 or jumping or (self.reload[id] or 0) > 0 then return 0 end
    local g = weapon.guidance
    if not WeaponRules.canPlayerFire(weapon, state.ammunition[id], pilot.fuel) then return 0 end
    local class, stats, sprite = self.options.ship()
    local shooter = self:shooter()
    local aim = targetPoint(target)
    local bearing = aim and WeaponRules.headingTo(aim.x - shooter.x, aim.y - shooter.y)
    local shotTarget = g == 1 and target or nil
    if g == 3 or g == 4 then
        if not aim or WeaponRules.blindSpot(shooter.heading, bearing, weapon.flags, class.fields.Flags) then return 0 end
        shotTarget = target
    elseif g == 7 or g == 8 then
        local fires, inArc = WeaponRules.quadrantTurret(g, shooter.heading, bearing)
        if not fires then return 0 end
        shotTarget = inArc and target or nil
    end
    local made = 0
    for _ = 1, WeaponRules.playerShots(weapon, installed) do
        if g == 99 then
            -- A bay launches its fighter (PowerPC 0x1002F710 calls 0x10067BA4) and fires like any other weapon.
            local ai = self.options.traffic.ai
            if ai then ai:syncPlayer() end
            if ai and ai:launchFighter(ai:player(), id - 128) then made = made + 1 end
        elseif g == 0 or g == 3 then
            if self:startBeam(weapon, shotTarget, stats, sprite, installed) then made = made + 1 end
        elseif #self.shots < FlightWeapons.maxShots then
            if g == 4 or g == 7 or g == 8 then self.turretSlot = (self.turretSlot + 1) % 4 end
            local offsets = class.fields.TurretYDisp or {}
            local shot, destroys = WeaponRules.launch(weapon, shooter, shotTarget and targetPoint(shotTarget), {
                gameSpeed = 1, random = self.random, noseHalfWidth = trunc(0.5 * sprite.frameWidth),
                turretSlot = self.turretSlot,
                turretOffsets = { [0] = offsets[1] or 0, offsets[2] or 0, offsets[3] or 0, offsets[4] or 0 },
                xOffset = stats.shotOffset, gunCount = installed, toggle = self.toggle,
                interference = self.interference,
            })
            shot.target = shotTarget or -1
            self:addShot(shot)
            made = made + 1
            if destroys then
                DamageRules.setPool(pilot.condition, -32000)
                self.options.traffic.damage:syncPlayer()
            end
        end
    end
    if made == 0 then return 0 end
    self.toggle = -1 - self.toggle
    local ammo, fuel
    self.reload[id], ammo, fuel = WeaponRules.afterPlayerFire(weapon, installed, made, state.ammunition[id], pilot.fuel)
    if weapon.ammoType >= 1 then self:spendAmmunition(id, ammo) end
    pilot.fuel = fuel
    if weapon.sound >= 0 then
        if weapon.flags % 0x20 >= 0x10 then
            if not self.looping[id] then
                local cue = self:cue(200 + weapon.sound)
                if cue then
                    cue:playLooping()
                    self.looping[id] = cue
                    self.totals.sounds = self.totals.sounds + 1
                end
            end
        else
            self:play(200 + weapon.sound)
        end
    end
    return made
end

function FlightWeapons:addShot(shot)
    -- The original's shot slots: the first free one (life -2 or below). Decoy searches run in slot order.
    for n = 0, FlightWeapons.maxShots - 1 do
        local old = self.slots[n]
        if not old or old.removed then
            shot.shotSlot, self.slots[n] = n, shot
            break
        end
    end
    local sprite = self:sprite(200 + shot.weapon.graphic)
    shot.sprite = sprite
    if sprite then
        shot.entity = self.options.makeSprite(sprite, 0)
        self.layer:addChildEntity(shot.entity)
    end
    self.shots[#self.shots + 1] = shot
    self.totals.launched = self.totals.launched + 1
end

function FlightWeapons:removeShot(index)
    local shot = self.shots[index]
    shot.removed = true
    if shot.entity then
        shot.entity.hidden = true
        self.layer:removeChildEntity(shot.entity)
    end
    table.remove(self.shots, index)
end

-- Beams (weapons.md, "Beams"). Port choice: the player's beams start at the gun offset when it applies,
-- else at the nose.
function FlightWeapons:startBeam(weapon, target, stats, sprite, installed)
    local count = 0
    for _, beam in ipairs(self.beams) do if not beam.owner then count = count + 1 end end
    if count >= FlightWeapons.maxBeams then return false end
    local xOffset = WeaponRules.gunOffset(weapon, stats.shotOffset, installed, self.toggle)
    self.beams[#self.beams + 1] = { weapon = weapon, life = weapon.count, target = weapon.guidance == 3 and target or nil,
        xOffset = xOffset, nose = xOffset == 0, frameHeight = sprite.frameHeight }
    self.totals.beams = self.totals.beams + 1
    return true
end

-- An explosion of type 0, 1 or 2 (spïn 400-402), after delay frames.
function FlightWeapons:explode(kind, x, y, delay, silent)
    local sprite = self:sprite(400 + kind)
    if not sprite then return end
    -- WP4.7: finished explosions are kept hidden in the layer and reused, as making and removing an engine
    -- entity per explosion was the busiest part of a large fight. Port choice: a reused one keeps its old
    -- place in the layer's drawing order.
    self.effectPool = self.effectPool or {}
    local pool = self.effectPool[sprite]
    local entity = pool and table.remove(pool)
    if not entity then
        entity = self.options.makeSprite(sprite, 0)
        self.layer:addChildEntity(entity)
    end
    entity.hidden = true
    self.effects[#self.effects + 1] = { x = x, y = y, sprite = sprite, entity = entity, frame = -1, delay = delay or 0 }
    self.totals.explosions = self.totals.explosions + 1
    if not silent then self:play(WeaponRules.explosionSound[kind]) end
end

-- The impact explosion (PowerPC 0x10062960). Type 2 scatters more explosions over the blast radius, with
-- the original's delays: type 1 after 4-11 frames, type 0 after 8-23. Port choice: the scatter counts
-- (BlastRadius ÷ 15 and ÷ 8) and spread (±BlastRadius ÷ 4), whose constants were not read.
function FlightWeapons:impact(weapon, x, y)
    local kind = weapon.explodeType
    if kind < 0 then return end
    kind = math.min(kind, 2)
    self:explode(kind, x, y)
    if kind == 2 and weapon.blastRadius > 0 then
        local r = weapon.blastRadius
        local spread = math.max(1, trunc(r / 2))
        local function near(v) return v + self.random(spread) - trunc(r / 4) end
        for _ = 1, trunc(r / 15) do self:explode(1, near(x), near(y), self.random(8) + 4, true) end
        for _ = 1, trunc(r / 8) do self:explode(0, near(x), near(y), self.random(16) + 8, true) end
    end
end

-- The player as a shot's target or a ship struck: it has the player's body, and hits go to the pilot.
function FlightWeapons:playerTarget()
    self.player = self.player or { body = self.options.body, isPlayer = true }
    return self.player
end

-- source: the shooter (a traffic ship), or the player when nil. intended: the shot's target was the ship.
-- cantDestroy: a raider's shot (goal 13), which stops at a disabled ship. blast: the AI doesn't react to one.
function FlightWeapons:hit(ship, mass, energy, impact, x, y, source, intended, cantDestroy, blast)
    local damage = self.options.traffic.damage
    self.struck = ship
    damage:hit(source or FlightWeapons.source, ship.isPlayer and self.options.pilot or ship, mass, energy,
        { impact = impact, sourceX = x, sourceY = y, provoke = not blast, intended = intended == true,
            cantDestroy = cantDestroy })
end

-- A blast (flak, or an impact with BlastRadius): full damage in the square, the hit ship excepted.
-- The player is caught unless the weapon has Flags 0x0100. The flags are the original's (CODE 1 +0x0B944, +0x1F0EE).
function FlightWeapons:blast(weapon, x, y, except, owner, cantDestroy)
    if weapon.blastRadius <= 0 then return end
    self.totals.blasts = self.totals.blasts + 1
    local traffic = self.options.traffic
    local ships = {}
    for index = 1, math.min(36, #traffic.ships) do ships[index] = traffic.ships[index] end
    for _, ship in ipairs(ships) do
        if ship ~= except and not ship.removed then
            local sx, sy = position(ship.body)
            if WeaponRules.blastHits(weapon, sx - x, sy - y, ship == owner, owner == nil) then
                self:hit(ship, weapon.massDamage, weapon.energyDamage, weapon.impact, x, y, owner, false, cantDestroy, true)
            end
        end
    end
    local px, py = position(self.options.body)
    if owner then
        local player = self:playerTarget()
        if except ~= player and self:playerPresent() and WeaponRules.blastHits(weapon, px - x, py - y, false, false) then
            self:hit(player, weapon.massDamage, weapon.energyDamage, weapon.impact, x, y, owner, false, cantDestroy, true)
        end
    elseif WeaponRules.blastHits(weapon, px - x, py - y, true, true) then
        -- Not credited as a player hit: the player's own blast raises no legal event.
        self.totals.ownBlasts = (self.totals.ownBlasts or 0) + 1
        traffic.damage:hit("own blast", self.options.pilot, weapon.massDamage, weapon.energyDamage,
            { impact = weapon.impact, sourceX = x, sourceY = y })
    end
end

function FlightWeapons:neverHit(ship)
    local legal = self.options.legal
    return legal ~= nil and ship.govt ~= nil and ship.govt >= 0 and legal:hasFlag(ship.govt, "neverAttacks")
end

function FlightWeapons:playerPresent()
    local condition = self.options.pilot.condition
    return not (condition and condition.destroyed) and not self.options.pilot.portId
end

-- Whether a shot or beam passes over a ship (a traffic ship or the player).
function FlightWeapons:skips(shot, ship)
    local owner = shot.owner
    -- A missile that turned on its shooter has none (-1): it hits only its target.
    if owner == -1 then owner = { ai = AIRules.none } end
    if not owner then
        return ship.isPlayer or WeaponRules.playerShotSkips(shot, ship, self:neverHit(ship))
    end
    local ai = self.options.traffic.ai
    local rec = ship.isPlayer and ai and ai:player() or ship.ai
    if not owner.ai or not rec then return true end
    if ship.isPlayer and not self:playerPresent() then return true end
    local target = shot.target
    local slot = (target == nil or target == -1) and -1 or target.isPlayer and 0 or target.slot or -1
    return WeaponRules.otherShotSkips(shot.weapon.guidance, slot, owner.ai, rec, not ship.isPlayer and self:neverHit(ship))
end

-- The first ship a shot touches: the traffic in order, then the player.
function FlightWeapons:shotHit(shot)
    local frameWidth = shot.sprite and shot.sprite.frameWidth or 0
    local frameHeight = shot.sprite and shot.sprite.frameHeight or 0
    -- WP4.7: the box test first. skips() has no side effects, so the first ship that both touches and
    -- isn't skipped is the same, and most pairs are rejected by arithmetic alone.
    local touchesAt = WeaponRules.touchesAt
    for _, ship in ipairs(self.options.traffic.ships) do
        if not ship.removed then
            local m, sprite = ship.body.motion, ship.sprite
            if touchesAt(shot, frameWidth, frameHeight, m.x, m.y, sprite.frameWidth, sprite.frameHeight)
               and not self:skips(shot, ship) then
                return ship
            end
        end
    end
    local player = self:playerTarget()
    if shot.owner and not self:skips(shot, player) then
        local px, py = position(self.options.body)
        local _, _, sprite = self.options.ship()
        if WeaponRules.touches(shot, frameWidth, frameHeight, { x = px, y = py }, sprite.frameWidth, sprite.frameHeight) then
            return player
        end
    end
end

function FlightWeapons:stepShots()
    local ordered = {}
    for n = 0, FlightWeapons.maxShots - 1 do
        local s = self.slots[n]
        if s and not s.removed then ordered[#ordered + 1] = s end
    end
    local player = self:playerTarget()
    local options = {
        random = self.random,
        jamLevel = function(target, i) return self:jamLevel(target, i) end,
        cloaked = function(target) return target == player and self.options.pilot.playerCloaked == true end,
        retarget = function(s)
            -- The original's shooter slot: the player's shots have shooter 0.
            s.target, s.owner = s.owner or player, -1
            local p = targetPoint(s.target)
            if p then return p.x, p.y end
        end,
        asteroids = self.asteroids.list,
        shots = ordered,
        decoyPoint = function(s) return self:decoyPoint(s) end,
    }
    for index = #self.shots, 1, -1 do
        local shot = self.shots[index]
        local weapon = shot.weapon
        local point = (shot.state or 0) == 0 and shot.target ~= -1 and targetPoint(shot.target)
        if FlightSmooth then FlightSmooth.mark(shot) end
        WeaponRules.guide(shot, weapon, point and point.x, point and point.y, 1, self.counter, options)
        if not WeaponRules.step(shot, 1) then
            local ending = WeaponRules.endOfLife(weapon)
            if ending == "flak" then
                self:impact(weapon, shot.x, shot.y)
                self:blast(weapon, shot.x, shot.y, nil, shot.owner, shot.cantDestroy)
            elseif ending == "explode" then
                self:impact(weapon, shot.x, shot.y)
            end
            self:removeShot(index)
        else
            self:smoke(shot)
            local ship = self:shotHit(shot)
            if ship then
                self.totals.hits = self.totals.hits + 1
                self:impact(weapon, shot.x, shot.y)
                local mass, energy = WeaponRules.hitDamage(shot)
                local wasDisabled = ship.condition and ship.condition.disabled
                -- A shot that strikes the player ends the cloak (PowerPC 0x10062960). Beams and blasts don't.
                if ship.isPlayer and self.onPlayerShot then self.onPlayerShot() end
                self:hit(ship, mass, energy, weapon.impact, shot.x, shot.y, shot.owner, ship == shot.target,
                    shot.cantDestroy)
                self:afterShotHit(ship, wasDisabled, shot.owner)
                self:blast(weapon, shot.x, shot.y, ship, shot.owner, shot.cantDestroy)
                self:removeShot(index)
            elseif self.asteroids:hit(shot, shot.sprite and shot.sprite.frameWidth or 0, shot.sprite and shot.sprite.frameHeight or 0) then
                -- WP6.33 (PowerPC 0x1006AA7C): the shot shows its explosion and is gone. Its blast hurts no one, and
                -- nothing breaks an asteroid.
                self.totals.asteroidHits = (self.totals.asteroidHits or 0) + 1
                self:impact(weapon, shot.x, shot.y)
                self:removeShot(index)
            end
        end
    end
end

function FlightWeapons:stepBeams()
    local traffic = self.options.traffic
    for index = #self.beams, 1, -1 do
        local beam = self.beams[index]
        local weapon, owner = beam.weapon, beam.owner
        beam.life = beam.life - 1
        if beam.life < 0 or (owner and owner.removed) then
            table.remove(self.beams, index)
        else
            local sx, sy, _, _, heading = position(owner and owner.body or self.options.body)
            local h = heading
            local point = beam.target and targetPoint(beam.target)
            if point then h = WeaponRules.headingTo(point.x - sx, point.y - sy) end
            local spread = weapon.inaccuracy
            if owner and Difficulty then spread = spread + Difficulty.extraSpread(self.options.pilot, owner.hostileToPlayer) end
            if spread > 0 then h = h + self.random(2 * spread) - spread end
            local startX, startY = WeaponRules.beamStart(sx, sy, h, beam.xOffset, beam.nose, beam.frameHeight)
            local candidates = {}
            local probe = { weapon = weapon, owner = owner, target = beam.target or -1 }
            for slot = 1, math.min(36, #traffic.ships) do
                local ship = traffic.ships[slot]
                if not ship.removed and not self:skips(probe, ship) then
                    local x, y = position(ship.body)
                    candidates[#candidates + 1] = { x = x, y = y, frameHeight = ship.sprite.frameHeight, ship = ship }
                end
            end
            local player = self:playerTarget()
            if owner and not self:skips(probe, player) then
                local x, y = position(self.options.body)
                local _, _, sprite = self.options.ship()
                candidates[#candidates + 1] = { x = x, y = y, frameHeight = sprite.frameHeight, ship = player }
            end
            local hit, length = WeaponRules.beamHit({ startX = startX, startY = startY, shooterX = sx, shooterY = sy,
                heading = h, speed = weapon.speed }, candidates)
            beam.startX, beam.startY, beam.heading, beam.length = startX, startY, h, length
            if hit then
                self.totals.beamHits = self.totals.beamHits + 1
                if weapon.explodeType >= 0 then
                    self:explode(math.min(weapon.explodeType, 2), hit.x + self.random(51) - 25, hit.y + self.random(51) - 25)
                end
                local ship = hit.ship
                self:hit(ship, weapon.massDamage, weapon.energyDamage, math.max(0, weapon.impact), sx, sy, owner,
                    ship == beam.target)
                -- WP4.3d: the player's damaging beams call the piracy police (PowerPC 0x10020FFC).
                local ai = self.options.traffic.ai
                if owner == nil and ai and not ship.isPlayer and (weapon.massDamage > 0 or weapon.energyDamage > 0) then
                    ai:samaritan(ship)
                end
                -- A negative Impact is a tractor beam: the knockback toward the shooter.
                if weapon.impact < 0 and not ship.isPlayer and not ship.removed and ship.condition.mass > 0 then
                    FlightMotion.knockback(ship.body, ship.class, sx, sy, weapon.impact)
                end
            end
        end
    end
end

-- WP4.1d: a ship's jamming of type i (WeaponRules.jamLevel): the player's from owned ModType 10 outfits,
-- another ship's from its government's InherentJam, a level less for traders when it has 0x100.
function FlightWeapons:jamLevel(target, i)
    if target == nil or target == -1 or target.removed then return 0 end
    if target.isPlayer then
        local catalog = self.options.outfits
        self.outfitFields = self.outfitFields or setmetatable({}, { __index = function(_, id)
            local outfit = catalog.outfits[id]
            return outfit and outfit.fields
        end })
        return WeaponRules.jamLevel(WeaponRules.playerJamBits(self.options.pilot.outfits, self.outfitFields), i, false, self.random)
    end
    local legal = self.options.legal
    local govt = legal and target.govt and legal.governments[target.govt]
    local bits = govt and (govt.fields.InherentJam or 0) % 65536 or 0
    local ai = target.ai and target.ai.ai
    return WeaponRules.jamLevel(bits, i, ai == 1 or ai == 2, self.random)
end

-- A decoyed shot's decoy (state 1: an asteroid; state 2: a decoy shot), or nil once it is lost. Original
-- behaviour (decoyShipSlot): the original tests the ship slot with the decoy shot's number for presence,
-- and reads the position from whichever shot holds that slot now. Bugs fixed: the decoy shot itself.
function FlightWeapons:decoyPoint(shot)
    local d = shot.target
    if type(d) ~= "table" then return nil end
    if shot.state == 1 then
        if d.active then return d.x, d.y end
        return nil
    end
    if OriginalBehaviour.isFixed("decoyShipSlot") then
        if d.removed or d.life <= 0 then return nil end
        return d.x, d.y
    end
    local n, ai = d.shotSlot, self.options.traffic.ai
    local present = n == 0 and self:playerPresent() or (ai ~= nil and n ~= nil and ai.bySlot[n] ~= nil)
    if not present then return nil end
    local holder = self.slots[n] or d
    return holder.x, holder.y
end

-- Smoke (WeaponRules.smokeKind): a puff where the shot is, every third frame, at most 64.
function FlightWeapons:smoke(shot)
    local kind = WeaponRules.smokeKind(shot.weapon.flags)
    if not kind or not WeaponRules.smokeFrame(self.counter) or #self.puffs >= WeaponRules.maxPuffs then return end
    self.puffs[#self.puffs + 1] = { x = trunc(shot.x), y = trunc(shot.y), kind = kind, set = shot.weapon.smokeSet,
        age = 0, picture = 0 }
    self.totals.puffs = (self.totals.puffs or 0) + 1
end

function FlightWeapons:stepPuffs()
    local ages = WeaponRules.smokeFrame(self.counter)
    for index = #self.puffs, 1, -1 do
        local puff = self.puffs[index]
        puff.picture = WeaponRules.puffPicture(puff.kind, puff.age)
        if not puff.picture then
            self:releasePuff(puff)
            table.remove(self.puffs, index)
        elseif ages then
            puff.age = puff.age + 1
        end
    end
end

-- A hidden puff entity, pooled by cicn. puffImages holds each cicn's picture.
function FlightWeapons:puffEntity(id)
    local pool = self.puffPool[id]
    local entity = pool and table.remove(pool)
    if entity then return entity end
    local puffImage = self.puffImages[id]
    if puffImage == nil then
        local icon = self:smokeIcon(id)
        if icon then
            local size = icon.size
            -- HD: the dithered puff smoothed into alpha (hd_pack.py, sïmg 30000 + the cïcn's ID), port bug 10.
            local image = SpriteIndex.hdPicture(30000 + id, size.width, size.height)
            if not image then
                image = Canvas(size)
                image:drawColorIcon(icon, Point(0, 0), size)
            end
            puffImage = { image = image, size = size }
        end
        self.puffImages[id] = puffImage or false
    end
    if not puffImage then return nil end
    entity = SceneEntity(puffImage.image)
    entity.anchorPoint = AxisOrigin.TopLeft
    entity.size = puffImage.size
    entity.hidden = true
    self.puffLayer:addChildEntity(entity)
    return entity
end

-- Back to its pool, hidden.
function FlightWeapons:releasePuff(puff)
    local entity = puff.entity
    if not entity then return end
    entity.hidden = true
    local pool = self.puffPool[puff.iconId] or {}
    self.puffPool[puff.iconId] = pool
    pool[#pool + 1] = entity
    puff.entity, puff.iconId = nil, nil
end

function FlightWeapons:smokeIcon(id)
    local icon = self.icons[id]
    if icon == nil then
        local ok, loaded = pcall(function()
            return Legacy.Macintosh.ColorIcon(Resource.Descriptor.typedIdentified("cicn", id))
        end)
        icon = ok and loaded or false
        self.icons[id] = icon
    end
    return icon or nil
end

-- WP4.1d: one of the player's fighters is back in its bay (ai.md, "Fighters landing"): one more round of the
-- bay's ammunition, kept in the ammunition outfit as spending does.
function FlightWeapons:fighterDocked(id)
    local state, pilot = self:state(), self.options.pilot
    state.ammunition[id] = (state.ammunition[id] or 0) + 1
    local outfitId = self.options.outfits.ammoOutfit[id]
    if outfitId then
        pilot.outfits[outfitId] = (pilot.outfits[outfitId] or 0) + 1
        local _, stats = self.options.ship()
        stats.ammunition[id] = (stats.ammunition[id] or 0) + 1
    end
    self.totals.docked = (self.totals.docked or 0) + 1
end

-- WP4.3d, after a shot's hit (PowerPC 0x10062960): a ship newly disabled while one of the player's ships
-- attacks it brings the victory cue, and the player's shots call the piracy police. owner nil: the player.
function FlightWeapons:afterShotHit(ship, wasDisabled, owner)
    local ai = self.options.traffic.ai
    if not ai or ship.isPlayer or not ship.ai then return end
    if not wasDisabled and ship.condition and ship.condition.disabled then ai:victory(ship) end
    if owner == nil then ai:samaritan(ship) end
end

-- WP4.3d: the bay a boarded ship of class classId can join (PowerPC 0x1005F0B8): the player's first fighter
-- bay carrying that class, when its ammunition outfit's Max is above the fighters stored plus the out
-- fighters still out. Returns the bay's weapon ID, or nil.
function FlightWeapons:bayFor(classId, out)
    local state, ids = self:state(), {}
    for id, count in pairs(state.weapons) do
        if count > 0 then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local weapon = self.weapons[id]
        if weapon and weapon.guidance == 99 and weapon.ammoType == classId then
            local outfitId = self.options.outfits.ammoOutfit[id]
            local outfit = outfitId and self.options.outfits.outfits[outfitId]
            if not outfit then return nil end
            return (state.ammunition[id] or 0) + out < outfit.fields.Max and id or nil
        end
    end
    return nil
end

function FlightWeapons:stepEffects()
    for index = #self.effects, 1, -1 do
        local effect = self.effects[index]
        if effect.delay > 0 then
            effect.delay = effect.delay - 1
        else
            -- Port choice: one picture frame per step.
            effect.frame = effect.frame + 1
            if effect.frame >= effect.sprite.frameCount then
                effect.entity.hidden = true
                local pools = self.effectPool or {}
                self.effectPool = pools
                pools[effect.sprite] = pools[effect.sprite] or {}
                table.insert(pools[effect.sprite], effect.entity)
                table.remove(self.effects, index)
            else
                effect.entity.hidden = false
                effect.entity.currentFrame = effect.frame
            end
        end
    end
end

-- WP6.29: the HD Remaster was switched. Shots, explosions and smoke in flight change picture.
function FlightWeapons:refreshArt()
    local function swap(item, id)
        local old = item.entity
        item.sprite = self:sprite(id)
        item.entity = self.options.makeSprite(item.sprite, math.max(0, item.frame or old.currentFrame))
        item.entity.hidden = old.hidden
        old.hidden = true
        self.layer:removeChildEntity(old)
        self.layer:addChildEntity(item.entity)
    end
    self.sprites = {}
    self.asteroids:refreshArt()
    self.pods:refreshArt()
    for _, shot in ipairs(self.shots) do if shot.entity then swap(shot, shot.sprite.id) end end
    for _, effect in ipairs(self.effects) do swap(effect, effect.sprite.id) end
    for _, pool in pairs(self.effectPool or {}) do
        for _, entity in ipairs(pool) do self.layer:removeChildEntity(entity) end
    end
    for _, puff in ipairs(self.puffs) do self:releasePuff(puff) end
    for _, pool in pairs(self.puffPool) do
        for _, entity in ipairs(pool) do self.puffLayer:removeChildEntity(entity) end
    end
    self.effectPool, self.puffPool, self.puffImages = {}, {}, {}
end

function FlightWeapons:clear()
    self.asteroids:clear()
    self.pods:clear()
    for index = #self.shots, 1, -1 do self:removeShot(index) end
    for _, puff in ipairs(self.puffs) do self:releasePuff(puff) end
    for _, effect in ipairs(self.effects) do
        effect.entity.hidden = true
        self.layer:removeChildEntity(effect.entity)
    end
    for _, pool in pairs(self.effectPool or {}) do
        for _, entity in ipairs(pool) do self.layer:removeChildEntity(entity) end
    end
    self.beams, self.effects, self.puffs, self.slots, self.effectPool = {}, {}, {}, {}, {}
    self:stopLoops()
end

function FlightWeapons:stopLoops()
    for id, cue in pairs(self.looping) do
        cue:stop()
        self.looping[id] = nil
    end
end

-- One 30-step frame. primary/secondary: whether each trigger is held. target: the panel's target.
-- secondaryId: the panel's selected secondary weapon.
function FlightWeapons:step(primary, secondary, target, secondaryId, jumping, disabled)
    local traffic = self.options.traffic
    if not traffic.system then return end
    if self.epoch ~= traffic.epoch then
        self:clear()
        self.epoch, self.system = traffic.epoch, traffic.system.id
        local fields = traffic.system.fields or traffic.system
        self.interference = fields.Interference or 0
        self.asteroids:enter(fields.Asteroids, self.options.body.motion, self.options.width, self.options.height)
    end
    if traffic.paused then return end
    self.counter = self.counter + 1
    self.asteroids:step(self.counter, self.options.body.motion, self.options.width, self.options.height)
    self.pods:step()
    for id, timer in pairs(self.reload) do self.reload[id] = WeaponRules.tickReload(timer) end
    local state = self:state()
    local firing = {}
    -- A cloaked player can't fire: both fire paths skip while the cloak flag is set (CODE 1 +0x220A8, +0x22112).
    if not disabled and not self.options.pilot.playerCloaked then
        for id in pairs(state.weapons) do
            local weapon = self.weapons[id]
            if weapon and ((primary and not weapon.secondary) or (secondary and weapon.secondary and id == secondaryId)) then
                firing[id] = true
                self:fire(id, target, jumping)
            end
        end
    end
    for id, cue in pairs(self.looping) do
        if not firing[id] then cue:stop(); self.looping[id] = nil end
    end
    self:stepPuffs()
    self:stepShots()
    self:stepBeams()
    self:stepEffects()
end

function FlightWeapons:render(camera)
    local w, h = self.options.width, self.options.height
    local function place(entity, sprite, x, y)
        entity.position = Point(w / 2 + x - camera.x - sprite.frameWidth / 2, h / 2 + y - camera.y - sprite.frameHeight / 2)
    end
    self.asteroids:render(camera, w, h)
    self.pods:render(camera, w, h)
    for _, shot in ipairs(self.shots) do
        if shot.entity then
            local frames = shot.sprite.frameCount
            local frame
            if shot.weapon.flags % 2 == 1 then
                frame = (shot.spin + self.counter) % frames
            else
                frame = math.min(frames - 1, WeaponRules.frame(FlightSmooth.heading(shot)))
            end
            shot.entity.currentFrame = frame
            -- WP6.18: drawn between the last two steps.
            place(shot.entity, shot.sprite, FlightSmooth.position(shot))
        end
    end
    for _, effect in ipairs(self.effects) do place(effect.entity, effect.sprite, effect.x, effect.y) end
    for _, puff in ipairs(self.puffs) do
        local id = 1000 + 8 * puff.set + puff.picture
        if puff.iconId ~= id then
            self:releasePuff(puff)
            puff.entity, puff.iconId = self:puffEntity(id), id
        end
        local entity = puff.entity
        if entity then
            local size = entity.size
            entity.position = Point(trunc(w / 2 + puff.x - camera.x - size.width / 2),
                                    trunc(h / 2 + puff.y - camera.y - size.height / 2))
            entity.hidden = false
        end
    end
    -- The beam canvas is redrawn only while beams show, and once more to clear the last of them.
    if #self.beams == 0 and not self.beamsShown then return end
    local canvas, drawn = self.beamCanvas, false
    canvas:clear()
    for _, beam in ipairs(self.beams) do
        if beam.length then
            local colors = beamColors[beam.weapon.graphic] or { red }
            local width = math.max(1, beam.weapon.proxRadius)
            local x1, y1 = w / 2 + beam.startX - camera.x, h / 2 + beam.startY - camera.y
            local ex, ey = WeaponRules.along(beam.startX, beam.startY, beam.heading, beam.length)
            local x2, y2 = w / 2 + ex - camera.x, h / 2 + ey - camera.y
            for pass = #colors, 1, -1 do
                local c = colors[pass]
                canvas.penColor = Color(c[1], c[2], c[3], 255)
                canvas:drawLine(Point(x1, y1), Point(x2, y2), pass == 1 and width or width + 2)
            end
            drawn = true
        end
    end
    canvas:rebuildEntityTexture()
    self.beamEntity.hidden, self.beamsShown = not drawn, drawn
end

-- WP4.3c: another ship's shot, when AIRules fires (ai.md, "Other ships' fire"). The AI has already
-- checked range, arc, reload and ammunition. guns: the ship's count of this weapon.
function FlightWeapons:npcShot(ship, target, id, guns)
    local weapon = self.weapons[id]
    if not weapon or #self.shots >= FlightWeapons.maxShots then return end
    local x, y, vx, vy, heading = position(ship.body)
    local rec, fields = ship.ai, ship.class.fields
    local g = weapon.guidance
    if g == 4 or g == 7 or g == 8 then ship.turretSlot = ((ship.turretSlot or 0) + 1) % 4 end
    local offsets = fields.TurretYDisp or {}
    local shot, destroys = WeaponRules.launch(weapon,
        { x = x, y = y, vx = vx, vy = vy, heading = heading, system = self.system, isPlayer = false,
          leaderIsPlayer = rec.leader == 0 },
        target and targetPoint(target), {
            gameSpeed = 1, random = self.random, noseHalfWidth = trunc(0.5 * ship.sprite.frameWidth),
            turretSlot = ship.turretSlot or 0,
            turretOffsets = { [0] = offsets[1] or 0, offsets[2] or 0, offsets[3] or 0, offsets[4] or 0 },
            xOffset = fields.ShotXOffset, gunCount = guns, toggle = rec.toggle, goal13 = rec.goal == 13,
            interference = self.interference,
            extraSpread = Difficulty and Difficulty.extraSpread(self.options.pilot, ship.hostileToPlayer) or 0,
        })
    shot.target, shot.owner = target or -1, ship
    self:addShot(shot)
    if destroys then DamageRules.setPool(ship.condition, -32000) end
end

-- Another ship's beam. heading is the AI's aim at fire time; like the player's, the beam re-aims each frame.
function FlightWeapons:npcBeam(ship, target, id, guns, heading, nose, xOffset)
    local weapon = self.weapons[id]
    if not weapon then return end
    local count = 0
    for _, beam in ipairs(self.beams) do if beam.owner then count = count + 1 end end
    -- Port choice: other ships' beams have their own 8 places, so they never crowd out the player's.
    if count >= FlightWeapons.maxBeams then return end
    self.beams[#self.beams + 1] = { weapon = weapon, life = weapon.count, owner = ship,
        target = weapon.guidance == 3 and target or nil, xOffset = xOffset or 0, nose = nose == true,
        frameHeight = ship.sprite.frameHeight }
    self.totals.beams = self.totals.beams + 1
end

-- Port choice: other ships' weapon sounds play only for ships on the screen.
function FlightWeapons:npcSound(ship, id)
    local weapon = self.weapons[id]
    if not weapon or weapon.sound < 0 then return end
    local x, y = position(ship.body)
    local px, py = position(self.options.body)
    if math.abs(x - px) <= self.options.width / 2 and math.abs(y - py) <= self.options.height / 2 then
        self:play(200 + weapon.sound)
    end
end

-- Ship explosions from the damage package. Port choice (the types were not read): breakup explosions are
-- small and silent, somewhere on the ship's picture; the final explosion is large, with snd 303.
function FlightWeapons:shipBreakup(ship)
    local x, y = position(ship.body)
    local sprite = ship.sprite
    self:explode(0, x + self.random(sprite.frameWidth) - trunc(sprite.frameWidth / 2),
        y + self.random(sprite.frameHeight) - trunc(sprite.frameHeight / 2), 0, true)
end

function FlightWeapons:shipExplodes(ship)
    local x, y = position(ship.body)
    self:explode(2, x, y, 0, true)
    self:play(303)
end
