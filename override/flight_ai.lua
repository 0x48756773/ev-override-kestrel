-- WP4.3c: other ships fly by the AI. FlightAI keeps AIRules' world for the player's system: slot 0 is the
-- player and slots 1 to 35 the traffic, as in the original's ship table. Each game step it brings the
-- port's state into the records, runs think and steer for each ship in slot order, then the ship step
-- for each, and hands the motion back to the bodies. Rules: ai_rules.lua and ai_steering.lua (ai.md).
-- DamageRules keeps the pool, recharge and breakup; FlightWeapons fires the shots and beams.
FlightAI = { slots = 35 }
FlightAI.__index = FlightAI

local band, bxor = bit.band, bit.bxor
local single = WeaponRules.single

local function index(id) return id and id >= 128 and id - 128 or -1 end

local function copyNone()
    local record = {}
    for key, value in pairs(AIRules.none) do record[key] = value end
    record.weapons = {}
    return record
end

-- The loader's jump-speed multiplier (timing.md): shïp Flags 0x1, 0x2 and 0x4.
local function jumpMultiplier(flags)
    if band(flags, 0x1) ~= 0 then return single(0.7) end
    if band(flags, 0x2) ~= 0 then return single(1.3) end
    if band(flags, 0x4) ~= 0 then return single(1.6) end
    return 1
end

-- options: traffic, pilot, body (the player's), legal, galaxy, classes (shïp by ID), persons (përs by ID),
-- weapons (FlightWeapons), playerShip() -> class, stats, playerJumping(), playerTarget(), playerCloaked().
-- Optional: scene, for the escort keys (Preferences.bindings escortRetarget, escortRecall, escortHold).
function FlightAI.new(options)
    local self = setmetatable({ options = options, bySlot = {}, ticks = 0, voiceState = -1, voiceCounts = {} }, FlightAI)
    local w = { ships = {}, govts = {}, systems = {}, planets = {}, persons = {}, classes = {}, missions = {},
        weapons = {}, legal = 0, cloak = false, scanCount = 0, rating = 0, frameCounter = 0 }
    self.w, self.missionSlots = w, {}
    for id, govt in pairs(options.legal.governments) do
        local f = govt.fields
        w.govts[index(id)] = { flags = f.Flags % 65536, ally = index(f.Ally), enemy = index(f.Enemy),
            crimeTol = f.CrimeTol, shootPenalty = f.ShootPenalty or 0 }
    end
    for id, system in pairs(options.galaxy.systems) do
        local f = system.fields
        w.systems[index(id)] = { govt = index(f.Govt),
            planets = { index(f.Nav1), index(f.Nav2), index(f.Nav3), index(f.Nav4) } }
    end
    for id, object in pairs(options.galaxy.objects) do
        local f = object.fields
        w.planets[index(id)] = { x = f.xPos, y = f.yPos, govt = index(f.Govt), flags = f.Flags % 65536 }
    end
    for id, class in pairs(options.classes) do
        local f = class.fields
        w.classes[index(id)] = { mass = f.Mass, jumpMult = jumpMultiplier(f.Flags), gunX = f.ShotXOffset or 0,
            fuelRegen = f.FuelRegen or 0, maneuver = f.Maneuver, armor = f.Armor, inherent = f.InherentAI,
            shield = f.Shield, flags = f.Flags % 65536, govt = index(f.InherentGovt), speed = f.Speed,
            fuel = f.Fuel }
    end
    for id, person in pairs(options.persons) do
        local f = person.fields
        w.persons[index(id)] = { coward = f.Coward, flags = f.Flags % 65536, shieldFactor = single(f.ShieldMod / 100),
            hostile = 0, id = id }
    end
    local inert = { count = 0, massDmg = 0, energyDmg = 0, guidance = -999, ammoType = 0, sound = -1, prox = 0,
        flags = 0, seeker = 0, speed = 0, reload = 0 }
    for i = 0, 63 do
        local W = options.weapons.weapons[128 + i]
        w.weapons[i] = W and { count = W.count, massDmg = W.massDamage, energyDmg = W.energyDamage,
            guidance = W.guidance, ammoType = W.ammoType, sound = W.sound, prox = W.proxRadius, flags = W.flags,
            seeker = W.seeker, speed = W.speed, reload = W.reload, inaccuracy = W.inaccuracy, record = W } or inert
    end
    w.random = function(n) return options.traffic.random(n) - 1 end
    w.tick = function() return self.ticks end
    w.turn = function(rec) return self:rates(rec.slot).turn end
    w.giveUp = function(rec) return AIRules.giveUp(w, rec, self:rates(rec.target).turn) end
    w.frameWidth = function(rec)
        -- The player (slot 0) is a carrier too: its fighters land within its frame (WP4.1d).
        if rec.slot == 0 then
            local _, _, sprite = options.weapons.options.ship()
            return sprite and sprite.frameWidth or 0
        end
        local ship = self.bySlot[rec.slot]
        return ship and ship.sprite.frameWidth or 0
    end
    w.grudge = function(p) self:grudge(p) end
    w.shot = function(rec, t, ws) self:fire(rec, t, ws) end
    w.beam = function(rec, t, ws, heading, centred, xOffset) self:fire(rec, t, ws, heading, centred == 1, xOffset) end
    w.fireSound = function(rec, ws) self:sound(rec, ws) end
    -- WP4.1d: fighter bays. LaunchFighters for a ship, the carried ship's creation, and the player's
    -- fighters back in their bays.
    w.launchFighters = function(rec) AIRules.launchFighters(w, rec) end
    w.createFighter = function(rec, bay) return self:launchFighter(rec, bay) end
    w.fighterDocked = function(rec, carrier, bay) options.weapons:fighterDocked(128 + bay) end
    for _, name in ipairs({ "cry", "quote", "message", "scan" }) do
        local hook = options[name]
        if hook then
            w[name] = function(rec, ...)
                local ship = self.bySlot[rec.slot]
                if ship then hook(ship, rec, ...) end
            end
        end
    end
    return self
end

-- 0x1000F4F8 and 0x10008C14: become a wimpy trader and begin departure.
function FlightAI:acceptBribe(ship)
    CommunicationsRules.paidDeparture(ship.ai, self.ticks)
end

-- The player's record is rebuilt each step; it keeps its own table so that references stay valid.
function FlightAI:player()
    local rec = self.w.ships[0]
    if not rec then
        rec = copyNone()
        rec.slot = 0
        self.w.ships[0] = rec
    end
    return rec
end

function FlightAI:rates(slot)
    if slot == 0 then return self.options.body.rates end
    local ship = self.bySlot[slot]
    return ship and ship.body.rates or { turn = 0, acceleration = 0, speed = 0 }
end

function FlightAI:grudge(p)
    local pilot = self.options.pilot
    pilot.personGrudges = pilot.personGrudges or {}
    pilot.personGrudges[self.w.persons[p].id] = true
end

function FlightAI:reset(systemId)
    for slot in pairs(self.bySlot) do self.w.ships[slot] = nil end
    self.bySlot, self.systemIndex = {}, index(systemId)
    local grudges = self.options.pilot.personGrudges or {}
    for _, person in pairs(self.w.persons) do person.hostile = grudges[person.id] and 1 or 0 end
end

function FlightAI:hasRoom()
    for slot = 1, FlightAI.slots do
        if not self.bySlot[slot] then return true end
    end
    return false
end

local function freeSlot(self)
    for slot = 1, FlightAI.slots do
        if not self.bySlot[slot] then return slot end
    end
end

-- Aggression (ai.md, "For the port"): ordinary ships Random(3) XOR 2, people their Agress clamped to 1-3
-- with 3 read as 4, the player's escorts 2. aggressionXor's fix is the Bible's 1 to 3.
local function aggression(self, ship)
    local random = self.w.random
    if ship.playerEscort then return 2 end
    if ship.person then
        local a = math.max(1, math.min(3, ship.person.fields.Aggress))
        return a == 3 and 4 or a
    end
    if OriginalBehaviour.isFixed("aggressionXor") then return random(3) + 1 end
    return bxor(random(3), 2)
end

local function addWeapons(rec, types, counts, ammo)
    for i, id in ipairs(types or {}) do
        local n = counts[i] or 0
        if id >= 128 and id <= 191 and n > 0 then
            local slot = rec.weapons[id - 128] or { count = 0, ammo = 0, reload = 0 }
            slot.count, slot.ammo = slot.count + n, slot.ammo + math.max(0, ammo[i] or 0)
            rec.weapons[id - 128] = slot
        end
    end
end

-- A new ship in the system. leader: the slot it follows (the player is 0), or nil. arriving: it enters
-- from hyperspace (jump state -999, so goal 8 and the arrival ramp).
function FlightAI:join(ship, leader, arriving)
    local slot = freeSlot(self)
    if not slot then return false end
    local rec, f = copyNone(), ship.class.fields
    rec.slot, rec.class, rec.govt, rec.ai = slot, index(ship.shipId), index(ship.govt), ship.aiType or f.InherentAI
    rec.person = ship.person and index(ship.person.id) or -1
    rec.present, rec.system, rec.fuel = true, self.systemIndex, single(ship.fuel or f.Fuel)
    rec.leader = ship.playerEscort and 0 or leader or -1
    rec.aggression = aggression(self, ship)
    -- The charge flag (PowerPC 0x100610C0, read): shïp Flags 0x0040, or 0x0020 and a kill-score draw.
    local flags = f.Flags % 65536
    rec.charge = band(flags, 0x40) ~= 0
        or (band(flags, 0x20) ~= 0 and self.w.random(1344) + 256 <= (self.options.pilot.kills or 0))
    addWeapons(rec, f.WeapType, f.WeapCount, f.AmmoLoad)
    if ship.person then
        local p = ship.person.fields
        addWeapons(rec, p.WeapType, p.WeapCount, p.AmmoLoad)
    end
    if ship.extraMissionAmmo then
        for id, arm in pairs(rec.weapons) do
            if self.w.weapons[id].guidance ~= 99 then arm.ammo = math.modf(arm.ammo * 1.75) end
        end
    end
    if arriving then rec.jump, rec.tick = -999, self.ticks end
    ship.slot, ship.ai = slot, rec
    self.bySlot[slot], self.w.ships[slot] = ship, rec
    if ship.mission then self:syncMissions() end
    self:pull(ship)
    return true
end

-- WP4.1d: the carried ship (PowerPC 0x10067BA4). carrier: the launching record (the player is slot 0);
-- bay: its weapon slot, whose AmmoType names the fighter's class. The traffic makes the ship and
-- AIRules.newFighter sets its start. False when the class is missing or the system is full.
function FlightAI:launchFighter(carrier, bay)
    local o = self.options
    local id = self.w.weapons[bay].ammoType
    if not o.classes[id] or not self:hasRoom() then return false end
    local ship = o.traffic:launchFighter(id, carrier.slot == 0 and nil or self.bySlot[carrier.slot], carrier.slot)
    if not ship or not ship.ai then return false end
    ship.bay = 128 + bay
    AIRules.newFighter(self.w, ship.ai, carrier, bay, ship.body.rates.speed)
    self:push(ship, true)
    return true
end

-- ---- WP4.3d: the escort keys, the voice cues, the piracy police and boarded fighters

-- 0x10027830 displays the order for 120 frames. The voice queue plays separately.
function FlightAI:notice(text)
    self.options.traffic.comms:showNotice(text, 120)
end

-- An escort order (AIRules.escortCommand): the message and the voice cue when any ship took it.
function FlightAI:escortCommand(cmd)
    self:syncPlayer()
    local count = AIRules.escortCommand(self.w, cmd)
    if count > 0 then
        self:notice(AIRules.escortMessages[cmd])
        self:voice(AIRules.escortCues[cmd])
    end
    return count
end

-- The three escort keys, once per press (PowerPC 0x10027830): Escort Retarget (2), Recall (1, or 0 with
-- Option) and Hold Position (3), the later winning. None acts while the player's jump is under way.
function FlightAI:escortKeys(retarget, recall, hold, option)
    if not (retarget or recall or hold) then
        self.escortLatch = false
        return
    end
    if self.escortLatch or self.options.playerJumping() then return end
    self.escortLatch = true
    local cmd = recall and (option and 0 or 1) or -1
    if retarget then cmd = 2 end
    if hold then cmd = 3 end
    self:escortCommand(cmd)
end

local function pollEscortKeys(self)
    local scene, bindings = self.options.scene, Preferences and Preferences.bindings
    if not scene or not bindings or not (bindings.escortRetarget or bindings.escortRecall or bindings.escortHold) then
        return
    end
    local function down(key) return key ~= nil and Preferences.down(scene, key) end
    local option = Preferences.byCode and Preferences.byCode[50] -- STR# 129 code 50: Option
    self:escortKeys(down(bindings.escortRetarget), down(bindings.escortRecall), down(bindings.escortHold), down(option))
end

-- The voice cues (PowerPC 0x1006F080 sets, 0x10023064 plays): 0 acknowledged, 1 new target, 2 victory,
-- 3 holding. One plays when no other is playing: snd 700 + 10 × cue + Random(count), where count is the
-- run of snd resources from 700 + 10 × cue (at most 9).
function FlightAI:voice(cue)
    self.voiceState = cue
end

function FlightAI:voiceCount(cue)
    local count = self.voiceCounts[cue]
    if not count then
        count = 0
        while count < 9 and self.options.weapons:cue(700 + 10 * cue + count) do count = count + 1 end
        self.voiceCounts[cue] = count
    end
    return count
end

function FlightAI:stepVoice()
    local cue = self.voiceState
    if cue == -1 then return end
    local playing = self.voicePlaying
    if playing and (playing.playingCount or 0) > 0 then return end
    self.voicePlaying = nil
    local count = cue >= 0 and cue < 4 and self:voiceCount(cue) or 0
    if count > 0 then
        local id = 700 + 10 * cue + self.w.random(count)
        local sound = self.options.weapons:cue(id)
        sound:play()
        self.voicePlaying, self.lastVoice = sound, id
        local caption = MessageLog.caption(id) -- WP6.17: only with captions on and the clip's text entered
        if caption then self.options.traffic.comms:caption(caption) end
        self.voicesPlayed = (self.voicesPlayed or 0) + 1
        self.voicesHeard = self.voicesHeard or {}
        self.voicesHeard[math.floor(id / 10)] = id -- for checks: the last of each cue
    end
    self.voiceState = -1
end

-- The piracy police for victim ship (AIRules.samaritan), the player the aggressor.
function FlightAI:samaritan(ship)
    if not ship.ai or self.bySlot[ship.slot] ~= ship then return end
    self:syncPlayer()
    AIRules.samaritan(self.w, ship.ai, self:player())
end

-- A ship newly disabled by a shot: the victory cue when one of the player's ships was attacking it.
function FlightAI:victory(ship)
    if self.bySlot[ship.slot] == ship and AIRules.escortVictory(self.w, ship.slot) then self:voice(2) end
end

-- A boarded ship that joins the player's fighter bay (PowerPC 0x10027830 with 0x1005F0B8): AI type 5,
-- leader the player, pool 0, recalled to land. False when no bay has room for its class.
function FlightAI:recoverFighter(ship)
    local rec = ship.ai
    if not rec or self.bySlot[ship.slot] ~= ship then return false end
    local bay = self.options.weapons:bayFor(ship.shipId, AIRules.fightersOut(self.w, rec.class))
    if not bay then return false end
    ship.playerFighter, ship.carrierSlot, ship.bay = true, 0, bay
    rec.ai, rec.leader, rec.dest = 5, 0, -1
    DamageRules.setPool(ship.condition, 0)
    ship.condition.rechargeInterval = DamageRules.interval(ship.condition.shieldRe, false)
    rec.pool = ship.condition.pool
    AIRules.recall(rec)
    -- The escort speed bonus, as for the player's other fighters (FlightTraffic:spawn).
    FlightMotion.applyStats(ship.body, ship.class, ship.motionStats, not self.options.pilot.strict, ship.skill)
    return true
end

function FlightAI:leave(ship)
    if ship.slot and self.bySlot[ship.slot] == ship then
        self.bySlot[ship.slot], self.w.ships[ship.slot] = nil, nil
    end
end

-- How far the arrival ramp carries a ship of top speed s: 50 a frame, 1.165 less each frame, until the
-- limit reaches -s (ai.md, "The ship step").
function FlightAI.arrivalDistance(speed)
    local limit, step, distance = -50, single(1.165), 0
    while limit < -speed do
        distance = distance + math.abs(limit)
        limit = single(limit + step)
    end
    return distance
end

-- The port's state into a ship's record: motion (knockback and pushes act on the body), the pool, dying
-- and the escort state that FlightDamage keeps.
function FlightAI:pull(ship)
    local rec, motion, condition = ship.ai, ship.body.motion, ship.condition
    rec.x, rec.y, rec.vx, rec.vy, rec.heading = motion.x, motion.y, motion.vx, motion.vy, motion.heading
    rec.pool = condition.pool
    rec.dyingTimer = condition.dying and 1 or 0
    rec.boarded = rec.boarded or ship.boarded == true
    -- -2 is a missing AI slot so AIRules sees a finished mission and dismisses its former followers.
    rec.mission = ship.mission and (self.missionSlots[ship.mission] or -2) or -1
    if rec.leader == 0 and not ship.playerEscort and not ship.playerFighter then rec.leader, rec.ai = -1, ship.class.fields.InherentAI end
    if ship.playerEscort then rec.leader = 0 end
    rec.fuel = single(ship.fuel or rec.fuel)
end

-- place: the ship's first position (a launched fighter), drawn where it is rather than slid in from its
-- fresh body's origin; its next step is smoothed from there.
function FlightAI:push(ship, place)
    local rec, body = ship.ai, ship.body
    local motion = body.motion
    local heading = motion.heading
    -- WP6.18 (port bug 11): note where the ship was before this step, so it is drawn between its last two steps
    -- like the player's ship and the camera. Unmarked, an AI ship drew at the end of its step while the camera
    -- moved smoothly, so a ship flying alongside the player jumped back and forth each frame and showed double.
    if place then
        motion.smoothFrame, motion.fromX, motion.fromY, motion.fromHeading = nil, nil, nil, nil
    elseif FlightSmooth then
        FlightSmooth.mark(motion)
    end
    motion.x, motion.y, motion.vx, motion.vy, motion.heading = rec.x, rec.y, rec.vx, rec.vy, rec.heading
    body.physics.position = Point(rec.x, rec.y)
    if heading ~= rec.heading then body.physics.rotation = Angle((rec.heading - 90) % 360) end
    ship.fuel, ship.boarded = rec.fuel, rec.boarded or ship.boarded
    if ship.mission and rec.mission == -1 then
        ship.mission, ship.missionShip, ship.missionTarget, ship.escortId = nil, nil, nil, nil
    end
    if ship.playerEscort and rec.leader ~= 0 then self.options.traffic.damage:releaseEscort(ship) end
end

function FlightAI:syncPlayer()
    local o, w = self.options, self.w
    local rec, motion, pilot = self:player(), o.body.motion, o.pilot
    local class = o.playerShip()
    rec.x, rec.y, rec.vx, rec.vy, rec.heading = motion.x, motion.y, motion.vx, motion.vy, motion.heading
    rec.pool = pilot.condition.pool
    rec.dyingTimer = pilot.condition.dying and 1 or 0
    rec.present, rec.system, rec.class = not pilot.condition.destroyed, self.systemIndex, index(class.id)
    rec.jump = o.playerJumping() and 1 or 0
    local target = o.playerTarget()
    rec.target = target and target.slot or -1
    rec.ai = 0
    w.legal = o.legal:record(pilot, o.traffic.system.id)
    w.cloak = o.playerCloaked and o.playerCloaked() or false
    w.rating = pilot.kills or 0
end

function FlightAI:syncMissions()
    local o = self.options
    if o.missions then self.missionSlots, self.w.missions = MissionShipRules.aiSlots(o.pilot.tracker.instances, o.missions) end
end

-- A ship flown by the AI. A check can steer a ship itself by giving it a controller.
local function flown(ship) return ship and ship.ai.present and not ship.controller end

-- One game step for every ship in the system. The original's TickCount runs at 60 a second; the port
-- counts 2 a game step, so hyperspace timings follow game time (port choice).
function FlightAI:step(frame)
    local o, w = self.options, self.w
    self.ticks, w.frameCounter = self.ticks + 2, frame
    self:syncPlayer()
    self:syncMissions()
    pollEscortKeys(self)
    self:stepVoice()
    for slot = 1, FlightAI.slots do
        local ship = self.bySlot[slot]
        if ship then self:pull(ship) end
    end
    for slot = 1, FlightAI.slots do
        local ship = self.bySlot[slot]
        if flown(ship) then
            local rec, rates = ship.ai, ship.body.rates
            AIRules.think(w, rec)
            local mission = w.missions[rec.mission]
            local escaped = mission and mission.word36
            AIRules.steer(w, rec, { turn = rates.turn, accel = rates.acceleration, speed = rates.speed,
                targetTurn = self:rates(rec.target).turn })
            if escaped and mission.word36 > escaped and o.traffic.missionFlight then
                o.traffic.missionFlight:event(ship, "escaped")
            end
        end
    end
    local playerAccel = o.body.rates.acceleration
    for slot = 1, FlightAI.slots do
        local ship = self.bySlot[slot]
        if flown(ship) then
            local rec, rates = ship.ai, ship.body.rates
            -- interval 0: DamageRules recharges the pool, not the ship step.
            AIRules.shipStep(w, rec, { turn = rates.turn, playerAccel = playerAccel, shieldCap = 0, interval = 0,
                fuelCap = ship.class.fields.Fuel, topSpeed = function() return rates.speed end,
                leaderTopSpeed = function(s) return self:rates(s).speed end })
        end
    end
    for slot = 1, FlightAI.slots do
        local ship = self.bySlot[slot]
        if ship and ship.ai.present and o.traffic.comms then o.traffic.comms:personHail(ship, ship.ai) end
        if ship and not ship.controller then
            self:push(ship)
            -- The radar's IFF colour, the target box and the red alert: the original's threat to the player's side.
            ship.hostileToPlayer = AIRules.threat(w, ship.ai)
            -- Jumped out, or a fighter back in its bay.
            if not ship.ai.present then o.traffic:remove(ship, false) end
        end
    end
end

-- A hit that provokes (FlightDamage's onProvoked): the AI's reaction.
function FlightAI:react(target, source, mass, energy, intended)
    if not target.ai or not self.bySlot[target.slot] then return end
    local s = -1
    if source == "player" then
        s = 0
    elseif type(source) == "table" and source.slot and self.bySlot[source.slot] == source then
        s = source.slot
    end
    self:syncPlayer()
    AIRules.react(self.w, target.ai, s, (mass or 0) + (energy or 0), intended == true)
end

function FlightAI:shipAt(slot)
    if slot == 0 then return self.options.weapons:playerTarget() end
    return self.bySlot[slot]
end

function FlightAI:fire(rec, t, ws, heading, beam, xOffset)
    local ship = self.bySlot[rec.slot]
    if not ship then return end
    local target = t ~= -1 and self:shipAt(t) or nil
    if beam ~= nil then
        self.options.weapons:npcBeam(ship, target, 128 + ws, rec.weapons[ws].count, heading, beam, xOffset)
    else
        self.options.weapons:npcShot(ship, target, 128 + ws, rec.weapons[ws].count)
    end
end

function FlightAI:sound(rec, ws)
    local ship = self.bySlot[rec.slot]
    if ship then self.options.weapons:npcSound(ship, 128 + ws) end
end
