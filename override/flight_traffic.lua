-- Kestrel adapter for SpawnRules. All live ships and pending groups belong to
-- one entry into a system. With traffic.ai (FlightAI, WP4.3c) the AI flies every ship, and a ship
-- needs one of its 35 slots to appear. Without it, ships keep their controller.
FlightTraffic = {}
FlightTraffic.__index = FlightTraffic

-- Provisional until reverse-engineering/findings/spawning.md.
local schedule = { initialDivisor = 2, firstArrival = 1.5, interval = 2, fade = 0.85 }

local function load(kind)
    local records = {}
    for _, reference in ipairs(ClassicRecord.references(kind)) do
        local record = assert(ClassicRecord.load(reference, OverrideLayouts[kind]))
        records[record.id] = record
    end
    return records
end

local function debugForce(text)
    if not text or text == "" then return end
    local kind, id, system = text:match("^(%a+):(%d+)@(%d+)$")
    if not kind then kind, id = text:match("^(%a+):(%d+)$") end
    kind = ({ dude = "dude", flet = "fleet", pers = "person", fleet = "fleet", person = "person" })[kind]
    assert(kind and id, "EVO_SPAWN_FORCE must be dude:id, flet:id or pers:id, optionally followed by @system")
    return { kind = kind, id = tonumber(id), system = tonumber(system) }
end

local spawnData
function FlightTraffic.spawnData()
    if not spawnData then spawnData = { dudes = load("düde"), fleets = load("flët"), persons = load("përs") } end
    return spawnData
end

function FlightTraffic.new(options)
    local seedText = os.getenv("EVO_SPAWN_SEED")
    local seed = seedText and assert(tonumber(seedText), "EVO_SPAWN_SEED must be an integer") or os.time()
    assert(seed % 1 == 0, "EVO_SPAWN_SEED must be an integer")
    local force = debugForce(os.getenv("EVO_SPAWN_FORCE"))
    local records = FlightTraffic.spawnData()
    local rules = SpawnRules.new({ ships = options.ships, governments = options.governments,
        dudes = records.dudes, fleets = records.fleets, persons = options.persons })
    if force then
        local records = ({ dude = rules.data.dudes, fleet = rules.data.fleets, person = rules.data.persons })[force.kind]
        assert(records[force.id], "EVO_SPAWN_FORCE references a missing record")
    end
    -- The traffic stream keeps debug choices and NPC placement independent of mission rolls.
    return setmetatable({ rules = rules, random = SpawnRules.seededRandom(seed), force = force, options = options,
        ships = {}, pending = {}, sprites = {}, epoch = 0 }, FlightTraffic)
end

function FlightTraffic.loadPersons() return FlightTraffic.spawnData().persons end

local function hold(ship)
    -- The arrival brake, for traffic without the AI (checks that build FlightTraffic alone).
    local body, state = ship.body, ship.body.motion
    local target = FlightMotion.reverseTarget(state.vx, state.vy)
    if not target or body.rates.turn == 0
       or state.vx ^ 2 + state.vy ^ 2 <= body.rates.acceleration ^ 2 then
        body:halt()
        return
    end
    FlightMotion.move(body, 0, 0, state.heading == target, true)
end

function FlightTraffic:clear()
    self:snapshotCapturedEscorts()
    -- WP4.1d, port choice: the player's fighters still out when the player lands or jumps go back to their bays.
    for _, ship in ipairs(self.ships) do
        if ship.playerFighter and ship.bay and not ship.removed and not ship.condition.dying and self.weapons then
            self.weapons:fighterDocked(ship.bay)
        end
    end
    -- A lethal hit still counts if the pilot leaves before the explosion plays.
    if self.damage then
        for index = #self.ships, 1, -1 do
            local ship = self.ships[index]
            if ship.condition.dying then self.damage:finishNpc(ship) end
        end
    end
    if self.comms then self.comms:returnDefenders(self.ships) end
    for _, ship in ipairs(self.ships) do
        ship.body:halt()
        ship.body.collisionType = 0
        ship.removed = true
    end
    if self.layer then
        self.options.showLayer(nil)
    end
    if self.system then self.previousSystem = self.system end
    self.layer, self.system = nil, nil
    self.ships, self.pending, self.paused = {}, {}, false
    if self.ai then self.ai:reset(nil) end
end

function FlightTraffic:snapshotCapturedEscorts()
    for _, ship in ipairs(self.ships) do
        local escort = ship.escortId and self.pilot.escorts[ship.escortId]
        if escort and escort.kind == "captured" and ship.playerEscort and not ship.condition.dying then
            local condition = ship.condition
            -- Older saves can record both damage and positive shields. Keep
            -- the saved pair until the actual signed pool changes in flight.
            if condition.pool ~= ship.escortPool then
                escort.shields = math.min(condition.shields, ship.class.fields.Shield)
                escort.armor, ship.escortPool = condition.armor, condition.pool
            end
            escort.fuel = math.floor(ship.fuel)
        end
    end
end

function FlightTraffic:positionOnScreen(ship, camera)
    -- WP6.18: drawn between the last two steps.
    local x, y = FlightSmooth.position(ship.body.motion)
    local sprite = ship.sprite
    ship.entity.position = Point(self.options.width / 2 + x - camera.x - sprite.frameWidth / 2,
        self.options.height / 2 + y - camera.y - sprite.frameHeight / 2)
    local frame = SpriteIndex.frameForHeading(sprite, FlightSmooth.heading(ship.body.motion))
    if ship.frame ~= frame then
        ship.entity.currentFrame, ship.frame = frame, frame
    end
end

-- WP6.29: the HD Remaster was switched. Each ship gets a new entity, in the old drawing order. Its body belongs to
-- the first one, which is kept.
function FlightTraffic:refreshArt(camera)
    self.sprites = {}
    if not self.layer then return end
    local ordered = {}
    for index, ship in ipairs(self.ships) do ordered[index] = ship end
    table.sort(ordered, function(a, b) return a.drawOrder < b.drawOrder end)
    for _, ship in ipairs(ordered) do
        local old = ship.entity
        ship.bodyEntity = ship.bodyEntity or old
        ship.sprite = self:sprite(ship.shipId)
        ship.entity, ship.frame = self.options.makeSprite(ship.sprite, 0), nil
        ship.entity.alpha, ship.entity.hidden = old.alpha, old.hidden
        old.hidden = true
        self.layer:removeChildEntity(old)
        self.layer:addChildEntity(ship.entity)
        self:positionOnScreen(ship, camera)
    end
end

function FlightTraffic:render(camera)
    for _, ship in ipairs(self.ships) do self:positionOnScreen(ship, camera) end
end

-- A ship class's sprite, built once. The first build of a class's sheet is slow, 26-67 ms with HD
-- (port-bugs.md bug 4, X3), so FlightTraffic:enter builds every class it has planned before flight starts.
function FlightTraffic:sprite(shipId)
    local sprite = self.sprites[shipId]
    if not sprite then
        sprite = assert(SpriteIndex.load(shipId))
        self.sprites[shipId] = sprite
    end
    return sprite
end

-- X3: what a system's planned ships will show, sorted: their classes, the classes of the fighters their bays
-- launch (a weapon whose AmmoType is a ship class), and their weapons' shot graphics (spïn 200 + graphic,
-- FlightWeapons:sprite), from shïp and pers WeapType. FlightTraffic:enter builds them all before flight, so a
-- ship arriving, a fighter launching or a first shot builds no sprite sheet mid-flight.
function FlightTraffic:plannedSprites(groups)
    local classes, graphics, seen = {}, {}, {}
    local catalog = self.weapons and self.weapons.weapons
    local ships = self.rules.data.ships
    local function add(list, key, id)
        if not seen[key .. id] then
            seen[key .. id] = true
            list[#list + 1] = id
            return true
        end
    end
    local function arm(types)
        for _, id in ipairs(types or {}) do
            local weapon = catalog and catalog[id]
            if weapon then
                if weapon.graphic and weapon.graphic >= 0 then add(graphics, "g", 200 + weapon.graphic) end
                local fighter = ships[weapon.ammoType]
                if fighter and add(classes, "c", weapon.ammoType) then arm(fighter.fields.WeapType) end
            end
        end
    end
    for _, group in ipairs(groups) do
        for _, ship in ipairs(group) do
            local class = ships[ship.shipId]
            if class and add(classes, "c", ship.shipId) then arm(class.fields.WeapType) end
            if ship.person then arm(ship.person.fields.WeapType) end
        end
    end
    table.sort(classes)
    table.sort(graphics)
    return classes, graphics
end

function FlightTraffic:spawn(group, camera, arriving)
    local angle = (self.random(360) - 1) * math.pi / 180
    local x, y = math.cos(angle), math.sin(angle)
    -- Stage arrivals near the viewport edge. Source systems and the classical
    -- entrance geometry are provisional until the spawning investigation.
    local distance = arriving and math.min(self.options.width, self.options.height) / 2 - 90
        or 90 + self.random(100)
    for index, ship in ipairs(group) do
        if self.ai and not self.ai:hasRoom() then break end
        local sprite = self:sprite(ship.shipId)
        ship.sprite = sprite
        ship.entity = self.options.makeSprite(sprite, 0)
        ship.body = FlightMotion.attach(ship.entity.body)
        ship.body.collisionType, ship.body.hasInertia = 1, true
        ship.motionStats = ship.outfits and OutfitRules.shipStats(self.options.outfits, ship.class, ship.outfits)
        ship.skill = FlightMotion.skill(ship.class, self.random)
        FlightMotion.applyStats(ship.body, ship.class, ship.motionStats, (ship.playerEscort or ship.playerFighter) and not self.pilot.strict, ship.skill)
        local spacing = ((index - 1) % 5 - math.min(#group - 1, 4) / 2) * 30
        local depth = distance + math.floor((index - 1) / 5) * 32
        local placement = ship.missionPlacement
        if placement then
            ship.body.position, ship.body.rotation = placement.position, placement.rotation
            if placement.velocity then
                if self.paused then ship.pausedVelocity = placement.velocity else ship.body.velocity = placement.velocity end
            end
            ship.missionPlacement = nil
        elseif not ship.launched then
            ship.body.position = Point(camera.x + x * depth - y * spacing, camera.y + y * depth + x * spacing)
            ship.body.rotation = Angle(math.deg(angle) + 180)
        end
        if placement then
            -- Mission ships have an explicit position before the arrival ramp.
        elseif ship.launched then
            -- WP4.1d: a fighter leaving its carrier. FlightAI sets its place and motion.
        elseif self.ai and arriving then
            -- Port choice until spawning.md: the arrival ramp ends at the staged point, so the ship starts
            -- the ramp's distance back along its heading, at rest.
            local motion = ship.body.motion
            local back = FlightAI.arrivalDistance(ship.body.rates.speed)
            local sx, sy = WeaponRules.along(motion.x, motion.y, motion.heading, -back)
            ship.body.position = Point(sx, sy)
        else
            ship.body:applyForce(ship.body:forceVectorValue(math.min(80, ship.body.maximumSpeed / 4)), false)
        end
        -- With the AI, a controller marks a ship that a check steers itself. AI type 0 never comes from
        -- the data (SpawnRules uses the class's InherentAI for it): checks use it for ships that keep still.
        if not self.ai or ship.aiType == 0 then ship.controller = ship.controller or hold end
        ship.forced, ship.entry = group.forced, self.epoch
        ship.fuel = ship.fuel or ship.class.fields.Fuel
        self.damage:attach(ship)
        if ship.missionDisabled then
            local condition = ship.condition
            DamageRules.setPool(condition, -math.max(condition.disableDamage, math.floor(condition.maxArmor * condition.damageCap)))
            ship.missionDisabled = nil
        end
        if self.ai then
            -- Port choice until spawning.md: a fleet's escorts follow its flagship as AI type 6.
            local flagship = group[1]
            local leader
            if ship.fleet and not ship.flagship and flagship.flagship and flagship.slot then
                ship.aiType, leader = 6, flagship.slot
            end
            if ship.launched then leader = ship.carrierSlot end
            self.ai:join(ship, leader, arriving)
        end
        ship.arriving = arriving and schedule.fade or nil
        if arriving then ship.entity.alpha = 1 - schedule.fade end
        self.layer:addChildEntity(ship.entity)
        -- WP6.14: children draw in the order they were added; removals reorder self.ships, not the layer.
        self.drawSequence = (self.drawSequence or 0) + 1
        ship.drawOrder = self.drawSequence
        self.ships[#self.ships + 1] = ship
        self:positionOnScreen(ship, camera)
    end
    -- Port choice (player request 2026-12-15): other ships arrive in silence. Only the player's own jump plays
    -- the jump sounds.
    if arriving then self.arrived = self.arrived + #group end
end

function FlightTraffic:defenderCount(stellarId)
    local count = 0
    for _, ship in ipairs(self.ships) do
        if ship.defenseStellar and ship.defenseStellar.id == stellarId and not ship.removed then count = count + 1 end
    end
    return count
end

function FlightTraffic:pickDudeShip(id)
    local dude = self.rules.data.dudes[id]
    if not dude then return end
    local options = self.rules:dudeOptions(dude, self.system, self.pilot.tracker.state)
    -- 0x1006615C and 0x100664BC select a class here. Negative fleet references are normal traffic only.
    for i = #options, 1, -1 do
        if options[i].value.fleet then
            options.total = options.total - options[i].weight
            table.remove(options, i)
        end
    end
    local group = self.rules:dudeGroup(dude, options, self.random)
    return group and group[1]
end

function FlightTraffic:launchDefender(stellar)
    if not self.system or not self.ai or not self.ai:hasRoom() then return false end
    local fields = stellar.fields
    local ship = self:pickDudeShip(fields.DefDude)
    if not ship then return false end
    ship.fleet, ship.flagship = nil, nil
    ship.govt, ship.aiType, ship.boarded, ship.defenseStellar = fields.Govt, 3, true, stellar
    local position = Point(fields.xPos + self.random(80) - 41, fields.yPos + self.random(80) - 41)
    self:spawn({ ship }, position, false)
    ship.body.position, ship.body.rotation = position, Angle(self.random(360) - 1)
    ship.body:halt()
    ship.body:applyForce(ship.body:forceVectorValue(ship.body.maximumSpeed), true)
    if self.paused then
        ship.pausedVelocity = ship.body.velocity
        ship.body:halt()
    end
    ship.ai.defender, ship.ai.goal, ship.ai.target = stellar.id - 128, 4, 0
    self.ai:pull(ship)
    self:positionOnScreen(ship, self.camera or position)
    return true
end

-- WP4.1d: a fighter from a carrier's bay (FlightAI:launchFighter). carrier: the traffic ship, or nil for the
-- player (slot 0).
function FlightTraffic:launchFighter(id, carrier, slot)
    if not self.system or not self.camera then return nil end
    local ship = { shipId = id, class = self.rules.data.ships[id], govt = carrier and carrier.govt or -1, aiType = 5,
        launched = true, carrierSlot = slot, playerFighter = slot == 0 or nil }
    if not ship.class then return nil end
    self:spawn({ ship }, self.camera, false)
    return ship
end

function FlightTraffic:spawnCaptured(id, escort, camera)
    local ship = { shipId = escort.shipId, class = self.rules.data.ships[escort.shipId],
        govt = -1, aiType = 6, playerEscort = true, boarded = true, escortId = id, fuel = escort.fuel }
    self:spawn({ ship }, camera, false)
    local condition = ship.condition
    local pool = escort.armor < condition.maxArmor and escort.armor - condition.maxArmor or escort.shields
    DamageRules.setPool(condition, pool)
    ship.escortPool = condition.pool
    return ship
end

function FlightTraffic:enter(system, camera, pilot)
    self:clear()
    self.layer, self.system, self.pilot, self.camera = self.options.makeLayer(), system, pilot, camera
    if self.ai then self.ai:reset(system.id) end
    self.options.showLayer(self.layer)
    self.epoch, self.elapsed = self.epoch + 1, 0
    self.initial, self.arrived, self.planned, self.nextGroup = 0, 0, 0, 1
    local force = self.force
    if force and force.system and force.system ~= system.id then force = nil end
    local profile = self.rules:prepare(system, pilot.tracker.state, pilot.killedPersons)
    local groups = self.rules:plan(profile, self.random, force)
    if self.missionFlight then self.missionFlight:enter() end
    if self.hired then self.hired:enter(camera) end
    local classes, graphics = self:plannedSprites(groups)
    for _, id in ipairs(classes) do self:sprite(id) end
    local weapons = self.weapons
    if weapons then for _, id in ipairs(graphics) do weapons:sprite(id) end end
    local initialGroups = math.ceil(#groups / schedule.initialDivisor)
    for index, group in ipairs(groups) do
        self.planned = self.planned + #group
        if index <= initialGroups or group.forced then
            self:spawn(group, camera, false)
            self.initial = self.initial + #group
        else
            self.pending[#self.pending + 1] = group
        end
    end
    local captured = {}
    for id, escort in pairs(pilot.escorts) do
        if escort.kind == "captured" then captured[#captured + 1] = id end
    end
    table.sort(captured)
    for _, id in ipairs(captured) do self:spawnCaptured(id, pilot.escorts[id], camera) end
    self.nextTime = schedule.firstArrival
    if self.comms then self.comms:tryBountyHunter(camera) end
end

function FlightTraffic:setPaused(paused)
    if self.paused == paused then return end
    self.paused = paused
    for _, ship in ipairs(self.ships) do
        if paused then
            ship.pausedVelocity = ship.body.velocity
            ship.body:halt()
        elseif ship.pausedVelocity then
            ship.body:applyForce(ship.pausedVelocity, true)
            ship.pausedVelocity = nil
        end
    end
end

function FlightTraffic:update(dt, camera, frame)
    self.camera = camera
    if not self.system or self.paused then return end
    self.elapsed = self.elapsed + dt
    while self.nextGroup <= #self.pending and self.elapsed >= self.nextTime do
        local group = self.pending[self.nextGroup]
        self.pending[self.nextGroup] = false -- Retain the array slot, release the arrived group.
        self:spawn(group, camera, true)
        self.nextGroup = self.nextGroup + 1
        self.nextTime = self.nextTime + schedule.interval
    end
    for index = #self.ships, 1, -1 do
        local ship = self.ships[index]
        if not self.damage:updateNpc(ship, frame) then
            if self.ai and not ship.controller then
                -- FlightAI:step below moves the ship.
            elseif ship.condition.disabled then
                FlightMotion.move(ship.body, 0, 0, false, false, false, nil, true)
            else
                ship.controller(ship, dt, self)
            end
            if ship.arriving then
                ship.arriving = ship.arriving - dt
                ship.entity.alpha = 1 - math.max(0, ship.arriving)
                if ship.arriving <= 0 then ship.arriving = nil end
            end
        end
    end
    if self.missionFlight then self.missionFlight:step(true) end
    if self.comms then self.comms:stepDefense() end
    if self.ai then self.ai:step(frame) end
end

-- The damage package calls this on confirmed kills. Leaving and landing clear
-- ship instances without changing the pilot's killed-person record.
function FlightTraffic:remove(ship, killed)
    for index, active in ipairs(self.ships) do
        if active == ship then
            ship.body:halt()
            ship.body.collisionType, ship.removed = 0, true
            if self.ai then self.ai:leave(ship) end
            ship.entity.hidden = true
            self.layer:removeChildEntity(ship.entity)
            self.ships[index] = self.ships[#self.ships]
            self.ships[#self.ships] = nil
            if killed and self.missionFlight then self.missionFlight:event(ship, "destroyed") end
            if self.hired then self.hired:lose(ship) end
            if killed and ship.person then
                self.pilot.killedPersons = self.pilot.killedPersons or {}
                self.pilot.killedPersons[ship.person.id] = true
            end
            return true
        end
    end
    return false
end
