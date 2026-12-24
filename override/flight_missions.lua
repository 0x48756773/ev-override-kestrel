-- WP5.1. Main targets retain an instance ID and a logical target number across visits.
FlightMissions = {}
FlightMissions.__index = FlightMissions
local Rules, band = MissionShipRules, bit.band

function FlightMissions.new(traffic, catalog, pilot, options)
    return setmetatable({ traffic = traffic, catalog = catalog, pilot = pilot, options = options, waves = {} }, FlightMissions)
end

function FlightMissions:mission(id)
    local instance = id and self.pilot.tracker.instances[id]
    if instance and instance.status == "active" then
        return instance, self.catalog.missions[instance.mission].fields
    end
end

function FlightMissions:wave(id)
    local wave = self.waves[id]
    if wave then return wave end
    local instance, fields = self:mission(id)
    if not instance or (fields.ShipCount < 1 and fields.AuxShipCount < 1) then return end
    local traffic = self.traffic
    local progress = instance.shipProgress
    if not progress then
        local view = self.catalog:instanceView(self.pilot, id)
        if not view then return end
        progress = self.catalog:shipProgress(self.pilot, fields, view.travelId, view.returnId, traffic.random)
        instance.shipProgress = progress
    end
    if not progress then return end
    wave = { progress = progress, fields = fields, launched = {}, mainDelay = Rules.mainDelay(fields, traffic.random),
        auxDelay = Rules.auxDelay(traffic.random) }
    self.waves[id] = wave
    return wave
end

-- PowerPC 0x10066904. A wave shares one bearing. Individual offsets spread out its ships.
function FlightMissions:arrivalCenter(fromPrevious)
    local traffic, random = self.traffic, self.traffic.random
    local heading = random(360) - 1
    local from = fromPrevious and traffic.previousSystem
    if from and from ~= traffic.system then
        heading = FlightMotion.direction(from.fields.xPos - traffic.system.fields.xPos,
            from.fields.yPos - traffic.system.fields.yPos)
    end
    local x, y = WeaponRules.along(0, 0, heading, 1000 + FlightAI.arrivalDistance(0))
    return Point(x, y)
end

function FlightMissions:arrival(center)
    local random = self.traffic.random
    local x, y = center.x + random(512) - 257, center.y + random(512) - 257
    local heading = FlightMotion.direction(-x, -y)
    return { position = Point(x, y), rotation = Angle((heading - 90) % 360) }
end

local function savedEscorts(pilot, owner)
    local roster = {}
    for id, escort in pairs(pilot.escorts) do
        if escort.kind == "mission" and escort.instanceId == owner then roster[#roster + 1] = id end
    end
    table.sort(roster)
    return roster
end

function FlightMissions:placement(fields, source, arrivalCenter)
    local random = self.traffic.random
    if source then
        return { position = source.body.position, rotation = source.body.rotation,
            velocity = source.pausedVelocity or source.body.velocity }
    end
    if arrivalCenter then return self:arrival(arrivalCenter) end
    -- 0x1006E344 places fresh records within 750 units of each axis. 0x10064B58 tightens escort placement.
    local spread = fields.ShipGoal == 3 and 256 or 750
    local x, y = random(spread * 2) - spread - 1, random(spread * 2) - spread - 1
    return { position = Point(x, y), rotation = Angle(random(360) - 1) }
end

function FlightMissions:mainShip(id, wave, target, rosterId, source, arrivalCenter)
    local traffic, fields = self.traffic, wave.fields
    if not traffic.ai:hasRoom() then return end
    local record = rosterId and self.pilot.escorts[rosterId]
    local ship
    if record then
        local class = traffic.rules.data.ships[record.shipId]
        local dude = traffic.rules.data.dudes[fields.ShipDude]
        ship = { class = class, shipId = class.id, govt = dude and dude.fields.Govt or class.fields.InherentGovt,
            aiType = 6, escortId = rosterId }
    else
        ship = traffic:pickDudeShip(fields.ShipDude)
    end
    if not ship then return end

    local behaviour = fields.ShipBehav
    local escort = behaviour >= 0 and behaviour % 10 == 1
    ship.mission, ship.missionTarget, ship.missionShip = id, target, true
    ship.playerEscort = escort or nil
    if escort then ship.aiType = 6 end
    ship.missionPlacement = self:placement(fields, source, arrivalCenter)
    local flags = wave.progress.targets[target] or 0
    ship.missionDisabled = (not arrivalCenter and not source and fields.ShipGoal == 5) or band(flags, 1) ~= 0
    ship.boarded = band(flags, 2) ~= 0
    ship.extraMissionAmmo = behaviour == 0 or behaviour == 10
    traffic:spawn({ ship }, traffic.camera, arrivalCenter ~= nil)
    if ship.extraMissionAmmo then
        ship.ai.goal, ship.ai.target = 4, 0
    elseif escort then
        ship.ai.goal, ship.ai.dest = 12, 0
    end
    if escort and not record then
        ship.escortId = assert(CaptureRules.addEscort(self.pilot, { kind = "mission", instanceId = id, shipId = ship.shipId },
            function(shipId) return traffic.rules.data.ships[shipId] end))
    end
    wave.launched[target] = true
    if source then
        local targeted = traffic.panel.target == source
        traffic:remove(source, false)
        if targeted then traffic.panel.target = ship end
    end
    return ship
end

local function liveShips(traffic, owner)
    local aux, present = 0, 0
    for _, ship in ipairs(traffic.ships) do
        if ship.mission == owner and ship.missionTarget then
            if not ship.condition.dying and not ship.arriving then present = present + 1 end
        elseif ship.auxMission == owner then aux = aux + 1 end
    end
    return aux, present
end

function FlightMissions:launchMain(id, wave, arriving, returning)
    local p = wave.progress
    local roster = savedEscorts(self.pilot, id)
    local rosterIndex, launched = 0, 0
    for target = 1, p.required do
        if (p.targets[target] or 0) < 4 then
            rosterIndex = rosterIndex + 1
            if not wave.launched[target] and (not returning or roster[rosterIndex]) then
                if arriving and not wave.mainCenter then wave.mainCenter = self:arrivalCenter(true) end
                if not self:mainShip(id, wave, target, roster[rosterIndex], nil, arriving and wave.mainCenter or nil) then break end
                launched = launched + 1
            end
        end
    end
    local accounted = p.destroyed + p.escaped
    for target in pairs(wave.launched) do
        if (p.targets[target] or 0) < 4 then accounted = accounted + 1 end
    end
    p.spawned = math.max(p.spawned, accounted)
    return launched
end

function FlightMissions:launchAux(id, wave, live)
    local fields, p, traffic = wave.fields, wave.progress, self.traffic
    if fields.AuxShipDude < 128 or fields.AuxShipCount < 1 then return end
    local view = self.catalog:instanceView(self.pilot, id)
    if not Rules.auxEligible(self.catalog.galaxy, self.catalog.legal, fields.AuxShipSyst,
        traffic.system, view.travelId, view.returnId) then return end
    local infinite = band(fields.Flags, MissionRules.flags.infiniteAux) ~= 0
    local reserve = infinite and fields.AuxShipCount or fields.AuxShipCount - p.auxLost - live
    local count = Rules.auxWave(fields, reserve, live)
    if count == 0 then return end
    local center
    local launched = 0
    for _ = 1, count do
        if not traffic.ai:hasRoom() then break end
        local ship = traffic:pickDudeShip(fields.AuxShipDude)
        if not ship then break end
        center = center or self:arrivalCenter(false)
        ship.auxMission = id
        ship.missionPlacement = self:arrival(center)
        traffic:spawn({ ship }, traffic.camera, true)
        launched = launched + 1
    end
    return launched
end

function FlightMissions:finishSpawn(id, fields)
    if band(fields.Flags, MissionRules.flags.autoAbort) == 0 then return false end
    local texts = {}
    self.catalog:finishSpawn(self.pilot, id, texts)
    self.options.show(texts)
    self.options.save()
    return true
end

function FlightMissions:start(id, source)
    local traffic, wave = self.traffic, self:wave(id)
    if not traffic.system or not traffic.ai or not wave then return end
    if source and wave.progress.required == 1 then
        if self:mainShip(id, wave, 1, nil, source) then wave.progress.spawned = 1 end
    end
    self:updateWave(id, wave, false)
end

function FlightMissions:updateWave(id, wave, tick)
    local traffic, p, fields = self.traffic, wave.progress, wave.fields
    local auxiliaries, present = liveShips(traffic, id)
    local matches = Rules.inMainSystem(p, traffic.system.id)
    if not tick and wave.mainDelay and #savedEscorts(self.pilot, id) > 0 then
        present = present + self:launchMain(id, wave, false, true)
    end
    if tick then
        if wave.auxDelay == 0 then
            local launched = self:launchAux(id, wave, auxiliaries)
            if launched and launched > 0 and self:finishSpawn(id, fields) then return end
        else
            wave.auxDelay = wave.auxDelay - 1
        end
        if matches and wave.mainDelay and wave.mainDelay > 0 then wave.mainDelay = wave.mainDelay - 1 end
    end
    if matches and (not wave.mainDelay or wave.mainDelay == 0) and p.remaining > 0 then
        local launched = self:launchMain(id, wave, wave.mainDelay ~= nil)
        if p.spawned == p.required and self:finishSpawn(id, fields) then return end
        if launched > 0 and not wave.mainDelay then present = present + launched end
    end
    Rules.goalState(fields.ShipGoal, p, traffic.system.id, present)
end

function FlightMissions:step(tick)
    local ids = {}
    for id, instance in pairs(self.pilot.tracker.instances) do
        if instance.status == "active" then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local wave = self:wave(id)
        if wave then self:updateWave(id, wave, tick) end
    end
end

function FlightMissions:enter()
    self.waves = {}
    if self.traffic.ai then self:step(false) end
end

function FlightMissions:event(ship, event)
    if ship.auxMission and event == "destroyed" and not ship.auxLossCounted then
        ship.auxLossCounted = true
        local instance, fields = self:mission(ship.auxMission)
        if instance and band(fields.Flags, MissionRules.flags.infiniteAux) == 0 then
            local p = instance.shipProgress
            p.auxLost = math.min(fields.AuxShipCount, p.auxLost + 1)
        end
    end
    local owner, target = ship.mission, ship.missionTarget
    local instance, fields = self:mission(owner)
    if not (instance and target) then return end
    local progress = instance.shipProgress
    if not Rules.noteTarget(progress, target, event) then return end
    if Rules.goalState(fields.ShipGoal, progress, self.traffic.system.id, 0) == "failed" then
        local ok, texts = self.catalog:fail(self.pilot, owner)
        if ok then
            self.options.show(texts)
            self.options.save()
        end
    end
end

-- Returns true, nil and the name of the cargo taken aboard, if any; or nil and why the cargo can't be loaded.
function FlightMissions:board(ship, capacity)
    local instance = self:mission(ship.mission)
    if not instance or not ship.missionTarget then return true end
    local ok, result, cargo = self.catalog:boardCargo(self.pilot, ship.mission, capacity)
    if not ok then return nil, result end
    if result then self.options.show(result) end
    self:event(ship, "boarded")
    return true, nil, cargo
end

function FlightMissions:present()
    local counts = {}
    for _, ship in ipairs(self.traffic.ships) do
        if ship.mission and ship.missionTarget and not ship.condition.dying and not ship.arriving then
            counts[ship.mission] = (counts[ship.mission] or 0) + 1
        end
    end
    return counts
end
