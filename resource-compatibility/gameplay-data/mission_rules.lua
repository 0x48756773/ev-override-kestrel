-- Mission offers, selectors, acceptance, cargo, completion and failure (Override Bible, mïsn and dësc; manual,
-- "Basic Missions" and "Spaceport Bar"). The rules work on decoded records in standalone LuaJIT on top of
-- MissionTracker, LegalRules and OutfitRules. MissionRules.load is the engine adapter.
MissionRules = {
    locations = { computer = 0, bar = 1, ship = 2 },
    -- Bible, mïsn: government selectors count gövt indexes from these bases (10000 is government 128).
    governmentBases = { government = 10000, ally = 15000, notGovernment = 20000, enemy = 25000 },
    flags = { autoAbort = 0x0001, noArrows = 0x0002, cannotRefuse = 0x0004, infiniteAux = 0x0010,
              removePrepaid = 0x0020, abortReversal = 0x0040, jettisonPenalty = 0x0080, greenArrow = 0x0100,
              shipArrow = 0x0200, critical = 0x1000, notCargoShips = 0x2000, notWarships = 0x4000 },
    descriptionBase = 4000,
    textFields = { "BriefText", "QuickBrief", "LoadCargText", "DropCargText", "CompText", "FailText", "RefuseText" },
    standardCargo = 1000,
    maxCredits = 0x7fffffff,
    noRoom = "You don't have enough cargo space for this mission.",
    slots = 8, full = "You’re already on %d missions - you’ll have to abort or finish one before you can accept another.",
}
MissionRules.__index = MissionRules

local band = bit.band
local landableFlag, stationFlag, uninhabitedFlag = 0x01, 0x10, 0x20

local function landable(object) return band(object.fields.Flags, landableFlag) ~= 0 end
local function inhabited(object) return band(object.fields.Flags, uninhabitedFlag) == 0 end

-- options: missions (mïsn records by ID), galaxy, legal (LegalRules), catalog (OutfitRules), cargoNames (STR# 4001),
-- text(id) returning a dësc's text or nil, nameList(id) returning the strings in a STR# or nil.
function MissionRules.new(options)
    local rules = setmetatable({}, MissionRules)
    for key, value in pairs(options) do rules[key] = value end
    rules.ids = {}
    for id in pairs(rules.missions) do rules.ids[#rules.ids + 1] = id end
    table.sort(rules.ids)
    rules.objectIds = {}
    for id in pairs(rules.galaxy.objects) do rules.objectIds[#rules.objectIds + 1] = id end
    table.sort(rules.objectIds)
    return rules
end

local function readText(id)
    local reader = Resource.Reader(Resource.Descriptor.typedIdentified("dësc", id))
    if not reader.isValid then return nil end
    return (reader:readCStr():gsub("\r\n", "\n"):gsub("\r", "\n"))
end

local function strings(id)
    local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", id))
    if not reader.isValid then return nil end
    local values = {}
    for index = 1, reader:readShort() do values[index] = reader:readPStr() end
    return values
end

function MissionRules.load(galaxy, legal, catalog)
    local missions = {}
    local matches = Resource.Descriptor.typed("mïsn"):matchingResources()
    for index = 1, matches.count do
        local mission = assert(ClassicRecord.load(matches:at(index), OverrideLayouts["mïsn"]))
        missions[mission.id] = mission
    end
    return MissionRules.new({
        missions = missions, galaxy = galaxy, legal = legal, catalog = catalog, shipRules = MissionShipRules,
        cargoNames = assert(strings(4001), "Missing cargo names"), text = readText,
        nameList = strings,
    })
end

-- The rules the tracker checks and applies itself. The other bit fields are applied here.
function MissionRules:trackerRules()
    local out = {}
    for _, id in ipairs(self.ids) do
        local fields = self.missions[id].fields
        out[id] = { requirement = fields.AvailBitSet, clearRequirement = fields.AvailBitClr,
                    completion = fields.CompBitSet, additionalCompletion = fields.CompBitSet2, failure = fields.FailBitSet,
                    shipCount = math.max(0, fields.ShipCount or 0), auxCount = math.max(0, fields.AuxShipCount or 0) }
    end
    return out
end

-- MARK: - Selectors

-- A government selector's government ID and kind, or nil.
function MissionRules.governmentSelector(value)
    for kind, base in pairs(MissionRules.governmentBases) do
        if value >= base - 1 and value <= base + 127 then return 128 + value - base, kind end
    end
end

-- The port's landing offer catalog. Ship-linked offers are dispatched by FlightCommunications.
function MissionRules:isOfferable(mission)
    local fields = mission.fields
    if not self.shipRules then
        if fields.ShipCount > 0 and fields.ShipGoal ~= -1 then return false, "special ships with a goal (WP4)" end
        if fields.PickupMode == 2 then return false, "cargo from a special ship (WP4)" end
    end
    if fields.AvailLoc == MissionRules.locations.ship then return false, "offered from a ship (WP4)" end
    return true
end

local function visible(self, systemId, state)
    return not state or Galaxy.isVisible(self.galaxy.systems[systemId], state)
end

local function governmentMatch(self, kind, govtId, objectGovt)
    local govt = self.legal:government(govtId)
    if not govt then return false end
    if kind == "government" then return objectGovt == govtId end
    if kind == "notGovernment" then return objectGovt ~= govtId end
    if kind == "ally" then return govt.fields.Ally ~= -1 and objectGovt == govt.fields.Ally end
    return govt.fields.Enemy ~= -1 and objectGovt == govt.fields.Enemy
end

-- Stellar IDs a selector allows. purpose: "avail", "travel" or "return". context: { state = MissionState for system
-- visibility, origin = the initial stellar }. Random picks exclude the initial stellar.
function MissionRules:stellarCandidates(selector, purpose, context)
    context = context or {}
    local objects, out = self.galaxy.objects, {}
    local origin = context.origin
    if selector >= 128 and selector <= 1627 then
        if objects[selector] then out[1] = selector end
        return out
    end
    if selector == -4 then
        if purpose == "return" and origin then out[1] = origin.id end
        return out
    end
    local test
    local govtId, kind = MissionRules.governmentSelector(selector)
    if selector == -1 then
        if purpose ~= "avail" then return out end
        test = function(object) return inhabited(object) end
    elseif selector == -2 and purpose ~= "avail" then
        test = function(object) return inhabited(object) end
    elseif selector == -3 and purpose ~= "avail" then
        test = function(object) return not inhabited(object) and (purpose == "return" or band(object.fields.Flags, stationFlag) == 0) end
    elseif govtId then
        test = function(object) return inhabited(object) and governmentMatch(self, kind, govtId, object.fields.Govt) end
    elseif selector >= 5000 and selector <= 5999 and purpose == "avail" then
        -- Bible: "stellar in a system adjacent to specific system"; system index from 5000, as the governments.
        local system = self.galaxy.systems[128 + selector - 5000]
        if not system then return out end
        local adjacent = {}
        for _, link in ipairs(system.links) do adjacent[link.systemId] = true end
        test = function(object) return inhabited(object) and adjacent[object.fields.System] end
    else
        return out
    end
    for _, id in ipairs(self.objectIds) do
        local object = objects[id]
        if landable(object) and test(object) and visible(self, object.fields.System, context.state)
           and (purpose == "avail" or not origin or id ~= origin.id) then
            out[#out + 1] = id
        end
    end
    return out
end

-- System IDs a ShipSyst or AuxShipSyst selector allows. Relative selectors (the initial, travel or return system,
-- the player's system, adjacent systems) depend on the mission and return "relative".
function MissionRules:systemCandidates(selector, field)
    local systems, out = self.galaxy.systems, {}
    if selector < 0 then return "relative" end
    if selector >= 128 and selector <= 1127 then
        if systems[selector] then out[1] = selector end
        return out
    end
    if field == "AuxShipSyst" and selector >= 5000 and selector <= 5999 then
        local system = systems[128 + selector - 5000]
        if system then
            out[1] = system.id
            for _, link in ipairs(system.links) do out[#out + 1] = link.systemId end
        end
        return out
    end
    local govtId, kind = MissionRules.governmentSelector(selector)
    if not govtId then return out end
    for _, id in ipairs(self.galaxy.systemIds) do
        if governmentMatch(self, kind, govtId, systems[id].fields.Govt) then out[#out + 1] = id end
    end
    return out
end

-- MARK: - Availability and offers

-- Bible, mïsn AvailRandom: "recalculated each time you warp into a system". random(n) returns 1..n.
function MissionRules:rollArrival(pilot, random)
    pilot.missionRolls = {}
    for _, id in ipairs(self.ids) do
        local chance = self.missions[id].fields.AvailRandom
        pilot.missionRolls[id] = chance >= 100 or random(100) <= chance
    end
end

local function activeMissions(pilot)
    local active = {}
    for _, instance in pairs(pilot.tracker.instances) do
        if instance.status == "active" then active[instance.mission] = true end
    end
    return active
end

-- Why the mission isn't offered at the stellar, or nil. The console can observe every predicate.
function MissionRules:unavailable(mission, object, pilot, location, observe)
    local fields = mission.fields
    if not observe and fields.AvailLoc ~= location then return "location" end
    local failed
    local function check(label, passed, value, reason)
        if observe then observe(label, passed, value) end
        if not passed and not failed then failed = reason or label end
    end
    check("AvailLoc", fields.AvailLoc == location, fields.AvailLoc, "location")
    local shipOffer = location == MissionRules.locations.ship and not object
    local offerable, reason = self:isOfferable(mission)
    if not observe and not offerable and not shipOffer then return reason end
    check("Port support", offerable or shipOffer, reason or "implemented", reason)
    local here = shipOffer and fields.AvailStel >= -31999
    if not shipOffer then
        for _, id in ipairs(self:stellarCandidates(fields.AvailStel, "avail")) do
            if object and id == object.id then here = true; break end
        end
    end
    check("AvailStel", here, ("%d, here %s"):format(fields.AvailStel, object and object.id or "in flight"), "stellar")
    local tracker = pilot.tracker
    if observe then
        local function bitValue(word)
            return word == -1 and "ignored" or ("%d, bit %d is %s"):format(word, word % 1000,
                tracker:isSet(word % 1000) and "set" or "clear")
        end
        check("AvailBitSet", tracker.state:allows(fields.AvailBitSet, -1), bitValue(fields.AvailBitSet), "mission bits")
        check("AvailBitClr", tracker.state:allows(-1, fields.AvailBitClr), bitValue(fields.AvailBitClr), "mission bits")
    else
        check("mission bits", tracker:canOffer(mission.id) == true)
    end
    local record, required = self.legal:record(pilot, object and object.fields.System or pilot.systemId), fields.AvailRecord
    local legal = required == 0 or required > 0 and record >= required or required < 0 and record <= required
    if required <= -32000 and not shipOffer then
        legal = false
        if required == -32000 and object then
            local tribute = (pilot.tribute or {})[object.id]
            legal = tribute ~= nil and tribute.days ~= nil
        elseif required == -32001 then
            for _, tribute in pairs(pilot.tribute or {}) do
                if tribute.days ~= nil then legal = true; break end
            end
        end
    end
    check("AvailRecord", legal, ("%d, here %d"):format(required, record), "legal record")
    local kills = pilot.kills or 0
    check("AvailRating", fields.AvailRating <= kills, ("%d, pilot %d"):format(fields.AvailRating, kills), "combat rating")
    local passed = not pilot.missionRolls or pilot.missionRolls[mission.id] ~= false
    check("AvailRandom", passed, ("%d%%, arrival %s"):format(fields.AvailRandom, passed and "pass" or "fail"), "random")
    local ship = self.ships and self.ships[pilot.shipId]
    local shipType = fields.AvailShipType
    local shipMatch = true
    local validSelector = not shipOffer or shipType <= 192 or shipType >= 1128 and shipType <= 1192
        or shipType >= 2128 and shipType <= 2256 or shipType >= 3128 and shipType <= 3256
    if ship and shipType >= 128 and validSelector then
        if shipType < 1128 then shipMatch = ship.id == shipType
        elseif shipType < 2128 then shipMatch = ship.id ~= shipType - 1000
        elseif shipType < 3128 then shipMatch = ship.fields.InherentGovt == shipType - 2000
        else shipMatch = ship.fields.InherentGovt ~= shipType - 3000 end
    end
    check("AvailShipType", shipMatch, ("%d, ship %s, government %s"):format(shipType, pilot.shipId or "-", ship and ship.fields.InherentGovt or "-"))
    local ai = ship and ship.fields.InherentAI or -1
    local cargoFlag, warshipFlag = MissionRules.flags.notCargoShips, MissionRules.flags.notWarships
    -- PowerPC 0x1004D8B8 tests 0x2000 against both groups. Use distinct masks in both modes so a
    -- ship restriction cannot make a linked mission unavailable to every class.
    local cargoAllowed = ai < 0 or ai >= 3 or band(fields.Flags, cargoFlag) == 0
    local warshipAllowed = ai <= 2 or band(fields.Flags, warshipFlag) == 0
    check("Ship flags", cargoAllowed and warshipAllowed, ("0x%04x, inherent AI %d"):format(fields.Flags, ai))
    local active = activeMissions(pilot)[mission.id]
    check("Active instance", not active, active and "active" or "none", "already accepted")
    return failed
end

function MissionRules:linkedAvailable(id, pilot, freeHold)
    local mission = self.missions[id]
    if not mission or mission.fields.AvailRandom < 1 or self:unavailable(mission, nil, pilot, MissionRules.locations.ship) then return end
    if mission.fields.CargoQty > freeHold and mission.fields.CargoQty > 0 then return end
    return mission
end

local function pick(list, random)
    if #list <= 1 then return list[1] end
    return list[random(#list)]
end

-- Bible, CargoQty: n tons, or abs(n) ± 50% for −2 and below.
function MissionRules.cargoQuantity(value, random)
    if value < 0 and value > -2 then return 0 end
    if value >= 0 then return value end
    local base = -value
    local low, high = math.ceil(base * 0.5), math.floor(base * 1.5)
    return low + random(high - low + 1) - 1
end

-- Rolls the offer's destinations and cargo so that what the player reads is what they accept. Returns nil when a
-- selector has no candidate.
function MissionRules:rollOffer(mission, object, pilot, random, offerShipName)
    local fields = mission.fields
    local origin = object
    if not origin and fields.AvailLoc == MissionRules.locations.ship then
        -- 0x100487E8 uses the first of the system's four nav defaults, or stellar index 0.
        local system = self.galaxy.systems[pilot.systemId]
        local nav = system and system.navDefaults or {}
        origin = nav[1] or nav[2] or nav[3] or nav[4] or self.galaxy.objects[128]
    end
    local context = { state = pilot.tracker.state, origin = origin }
    local offer = { mission = mission, id = mission.id, isOffer = true }
    if fields.TravelStel ~= -1 then
        offer.travelId = pick(self:stellarCandidates(fields.TravelStel, "travel", context), random)
        if not offer.travelId then return nil end
    end
    if fields.ReturnStel ~= -1 then
        offer.returnId = pick(self:stellarCandidates(fields.ReturnStel, "return", context), random)
        if not offer.returnId then return nil end
    else
        offer.returnId = offer.travelId
    end
    if not offer.travelId and not offer.returnId and fields.AvailLoc ~= MissionRules.locations.ship then return nil end
    if fields.CargoType ~= -1 then
        offer.cargoType = fields.CargoType == MissionRules.standardCargo and random(6) - 1 or fields.CargoType
        offer.cargoQuantity = MissionRules.cargoQuantity(fields.CargoQty, random)
    else
        offer.cargoQuantity = 0
    end
    offer.payment = Difficulty and Difficulty.pay(pilot, fields.PayVal) or fields.PayVal
    if fields.TimeLimit > 0 then offer.deadlineDay = pilot.days + fields.TimeLimit end
    offer.originId = object and object.id
    offer.offerShipName = offerShipName
    offer.specialShipName = self:rollSpecialShipName(mission, random)
    offer.name = self:substitute(mission.name, offer, pilot)
    offer.description, offer.descriptionId = self:missionText(offer, "description", pilot)
    offer.description = offer.description or ""
    return offer
end

-- Offers at the stellar. The computer hides missions whose cargo doesn't fit (manual, "Basic Missions").
-- freeHold: the hold left for mission cargo loaded at the start.
function MissionRules:offers(object, pilot, location, random, freeHold)
    local out = {}
    for _, id in ipairs(self.ids) do
        local mission = self.missions[id]
        if not self:unavailable(mission, object, pilot, location) then
            local offer = self:rollOffer(mission, object, pilot, random)
            local loadsNow = offer and mission.fields.PickupMode == 0 and offer.cargoQuantity or 0
            if offer and (location ~= MissionRules.locations.computer or loadsNow <= freeHold) then
                out[#out + 1] = offer
            end
        end
    end
    return out
end

-- The bar offers one mission per visit: a critical mission (Flags 0x1000) first, otherwise a random one.
function MissionRules.barOffer(offers, random)
    local critical = {}
    for _, offer in ipairs(offers) do
        if band(offer.mission.fields.Flags, MissionRules.flags.critical) ~= 0 then critical[#critical + 1] = offer end
    end
    if #critical > 0 then return critical[1] end
    return pick(offers, random)
end

-- MARK: - Text

function MissionRules:rollSpecialShipName(mission, random)
    if (mission.fields.ShipNameID or -1) < 128 then return nil end
    local names = self.nameList(mission.fields.ShipNameID)
    return names and pick(names, random) or ""
end

-- The audit can observe missing values and the mode-dependent repair for a missing travel stellar.
function MissionRules:substitute(text, details, pilot, onMissingValue)
    local objects, systems = self.galaxy.objects, self.galaxy.systems
    local noTravel = details.mission and details.mission.fields.TravelStel == -1
    local travel = not noTravel and objects[details.travelId] or nil
    if noTravel and pilot and OriginalBehaviour.isFixed("noTravelStellarName") then
        travel = objects[pilot.portId] or objects[pilot.lastPortId]
    end
    local turnIn = objects[details.returnId]
    local function systemName(object)
        local system = object and systems[object.fields.System]
        return system and system.name or ""
    end
    local cargo = details.cargoType and self.cargoNames[details.cargoType + 1]
    local cargoQuantity = cargo and details.cargoQuantity and details.cargoQuantity > 0 and tostring(details.cargoQuantity)
    local hideSpecialName = details.isOffer and not OriginalBehaviour.isFixed("snBeforeAccept")
    local values = {
        DST = travel and travel.name or "", DSY = systemName(travel),
        RST = turnIn and turnIn.name or "", RSY = systemName(turnIn),
        CT = cargo or "", CQ = cargoQuantity or "",
        DL = details.deadlineDay and PilotCalendar.deadline(pilot, details.deadlineDay) or "",
        PN = pilot and pilot.name or "", PSN = pilot and pilot.shipName or "",
        OSN = details.offerShipName or "", SN = details.specialShipName or "",
    }
    return (text:gsub("<([A-Z]+)>", function(key)
        local value = values[key]
        if value == nil then return nil end
        if key == "SN" and hideSpecialName then return "" end
        if onMissingValue then
            if noTravel and (key == "DST" or key == "DSY") then
                onMissingValue(key, value ~= "" and "stellar" or "deleted", "noTravelStellarName", travel)
            elseif value == "" then
                onMissingValue(key, "empty")
            end
        end
        return value
    end))
end

-- The offer-shaped view of an accepted instance: its stellars, cargo and deadline, for texts and the info dialog.
function MissionRules:instanceView(pilot, instanceId)
    local status, missionId = pilot.tracker:status(instanceId)
    local details = pilot.tracker:details(instanceId)
    local mission = self.missions[missionId]
    if not status or not details then return nil end
    local view = { id = missionId, instanceId = instanceId, status = status, mission = mission,
                   cargoType = details.cargoTypeId, cargoQuantity = details.cargoRequired,
                   deadlineDay = details.deadlineDay, payment = details.payment, details = details,
                   specialShipName = details.specialShipName, offerShipName = details.offerShipName }
    if mission.fields.ReturnStel == -1 then
        view.travelId, view.returnId = details.destinationId, details.destinationId
    else
        view.travelId, view.returnId = details.travelId, details.destinationId
    end
    view.name = self:substitute(mission.name, view, pilot)
    return view
end

-- Ships can supply a mission-related desc ID directly when WP5.1 adds ship outcomes.
function MissionRules:renderText(view, id, pilot, onMissingValue)
    if not id or id < 128 then return nil end
    local text = self.text(id)
    if text then return self:substitute(text, view, pilot, onMissingValue), id end
end

function MissionRules:missionText(view, field, pilot, onMissingValue)
    local id = field == "description" and (MissionRules.descriptionBase + view.id - 128) or view.mission.fields[field]
    return self:renderText(view, id, pilot, onMissingValue)
end

-- Optional observer for the UI's debug trace. A console binds it only to its loaded pilot.
function MissionRules:report(pilot, event, view, field, id, text)
    if pilot.tracker.onMission then pilot.tracker.onMission(event, view, field, id, text) end
end

function MissionRules:addText(texts, view, field, pilot)
    local text, id = self:missionText(view, field, pilot)
    if not text then return end
    texts[#texts + 1] = text
    texts.records = texts.records or {}
    texts.records[#texts] = { view = view, field = field, id = id }
end

-- Active instances in ascending order.
function MissionRules:active(pilot)
    local ids = {}
    for id, instance in pairs(pilot.tracker.instances) do
        if instance.status == "active" and instance.details then ids[#ids + 1] = id end
    end
    table.sort(ids)
    local out = {}
    for _, id in ipairs(ids) do out[#out + 1] = self:instanceView(pilot, id) end
    return out
end

-- MARK: - Cargo

-- Mission cargo in the hold: loaded and not yet unloaded. Dropoff mode 0 unloads at the travel stellar when the
-- mission returns elsewhere for payment.
function MissionRules:carriedTons(instance)
    local details = instance.details
    if instance.status ~= "active" or not details or details.cargoProgress == 0 then return 0 end
    local fields = self.missions[instance.mission].fields
    if fields.DropoffMode == 0 and details.travelId and details.travelVisited then return 0 end
    return details.cargoProgress
end

-- The STR# 4001 and 4002 index of a mission's cargo while it is on board, or nil. Orders and messages weigh nothing.
function MissionRules:cargoAboard(instance)
    local details = instance.details
    local kind = instance.status == "active" and details and details.cargoTypeId
    if not kind or kind < 0 then return nil end
    if details.cargoRequired and details.cargoRequired > 0 then return self:carriedTons(instance) > 0 and kind or nil end
    local fields, visited = self.missions[instance.mission].fields, details.travelId and details.travelVisited
    if fields.DropoffMode == 0 and visited or fields.PickupMode == 1 and not visited then return nil end
    return fields.PickupMode ~= 2 and kind or nil
end

function MissionRules:cargoTons(pilot)
    local tons = 0
    for _, instance in pairs(pilot.tracker.instances) do
        tons = tons + self:carriedTons(instance)
    end
    return tons
end

-- PowerPC 0x10000210 scans loaded mission cargo. The flight driver supplies an in-range scanner.
function MissionRules:scanCargo(pilot, government, aiType)
    if pilot.playerCloaked or (aiType ~= 3 and aiType ~= 4) then return end
    local govt = self.legal and self.legal.governments[government]
    if not govt or (govt.fields.SmugPenalty or 0) == 0 then return end
    local first, fails
    for id, instance in pairs(pilot.tracker.instances) do
        if (not first or id < first) and self:carriedTons(instance) > 0 then
            local fields = self.missions[instance.mission].fields
            if fields.ScanGovt == government and (instance.details.cargoTypeId or -1) >= 0 then
                first, fails = id, (fields.FailIfScan or 0) ~= 0
            end
        end
    end
    if first then return first, fails, govt.fields.SmugPenalty end
end

-- Keeps pilot.missionTons, which CommodityTrade.freeHold subtracts, in step with the tracker.
function MissionRules:refreshCargo(pilot)
    pilot.missionTons = self:cargoTons(pilot)
    return pilot.missionTons
end

-- MARK: - Accept, refuse, land, fail

local function applyBits(pilot, words)
    local list = {}
    for _, word in ipairs(words) do if word ~= -1 then list[#list + 1] = word end end
    return assert(pilot.tracker:applyBits(list))
end

local function giveItem(self, pilot, outfitId)
    local outfit = self.catalog and self.catalog.outfits[outfitId]
    if outfit and (pilot.outfits[outfitId] or 0) < outfit.fields.Max then
        pilot.outfits[outfitId] = (pilot.outfits[outfitId] or 0) + 1
    end
end

function MissionRules:shipProgress(pilot, fields, travelId, returnId, random)
    if not self.shipRules or (fields.ShipCount or 0) < 1 and (fields.AuxShipCount or 0) < 1 then return end
    local system = self.shipRules.roaming
    if fields.ShipCount > 0 then
        system = self.shipRules.resolveMain(self.galaxy, self.legal, fields.ShipSyst, pilot.systemId,
            travelId, returnId, pilot.tracker.state, random)
        if not system then return nil, "The mission has no reachable encounter system." end
    end
    return self.shipRules.newProgress(fields, system)
end

-- Accepts an offer. capacity: the ship's hold. Returns the instance ID and the texts to show, or nil and a refusal.
function MissionRules:accept(offer, pilot, capacity, bypassAvailability, random)
    local fields = offer.mission.fields
    -- The original has eight mission slots. 0x1004A570 looks at them when the player accepts a ship's offer, after it
    -- has been shown, and 0x10047814 at the mission computer.
    local active = #self:active(pilot)
    if not bypassAvailability and active >= MissionRules.slots then return nil, MissionRules.full:format(active) end
    local loadsNow = fields.PickupMode == 0 and offer.cargoQuantity or 0
    if loadsNow > CommodityTrade.missionFreeHold(pilot, capacity) then return nil, MissionRules.noRoom end
    local details = {
        destinationId = offer.returnId or offer.travelId or -1,
        -- An implied return uses the travel stellar as the sole stop in the tracker.
        travelId = fields.ReturnStel ~= -1 and offer.travelId or nil,
        cargoTypeId = offer.cargoType, cargoRequired = offer.cargoQuantity, cargoProgress = loadsNow,
        deadlineDay = offer.deadlineDay, payment = offer.payment,
        specialShipName = offer.specialShipName, offerShipName = offer.offerShipName,
    }
    local progress, encounterProblem = self:shipProgress(pilot, fields, offer.travelId, offer.returnId or offer.travelId,
        random or math.random)
    if encounterProblem then return nil, encounterProblem end
    local instanceId, problem = pilot.tracker:accept(offer.id, details, bypassAvailability)
    if not instanceId then return nil, problem end
    pilot.tracker.instances[instanceId].shipProgress = progress
    applyBits(pilot, { fields.StartBitSet })
    if offer.payment <= -30128 and offer.payment >= -30255 then giveItem(self, pilot, -offer.payment - 30000) end
    self:refreshCargo(pilot)
    local texts = {}
    local view = self:instanceView(pilot, instanceId)
    self:report(pilot, "accept", view)
    self:addText(texts, view, "BriefText", pilot)
    return instanceId, texts
end

-- Refusing a bar offer: RefuseBitSet and RefuseText.
function MissionRules:refuse(offer, pilot)
    applyBits(pilot, { offer.mission.fields.RefuseBitSet })
    self:report(pilot, "refuse", offer)
    return self:missionText(offer, "RefuseText", pilot)
end

local function payout(self, pilot, view)
    local pay = view.payment
    if pay > 0 then
        pilot.credits = math.min(MissionRules.maxCredits, pilot.credits + pay)
    elseif pay <= -10128 and pay >= -10255 then
        self.legal:clean(pilot, -pay - 10000)
    elseif pay <= -20128 and pay >= -20255 then
        giveItem(self, pilot, -pay - 20000)
    elseif pay <= -40001 and pay >= -40099 then
        pilot.credits = pilot.credits - math.floor(pilot.credits * (-pay - 40000) / 100)
    end
    local fields = view.mission.fields
    if fields.CompGovt >= 0 then self.legal:missionReward(pilot, 128 + fields.CompGovt, fields.CompReward) end
    applyBits(pilot, { fields.CompBitSet3, fields.CompBitSet4 })
end

-- A linked escort can provide commodity hold while its tracker instance is open. Reconcile the roster before
-- checkpointing the outcome. Mission cargo always fits aboard the player's own hull.
function MissionRules:closeMissionEscorts(pilot, texts)
    if not self.ships then return end
    local owners = {}
    for _, escort in pairs(pilot.escorts or {}) do
        local instance = escort.kind == "mission" and pilot.tracker.instances[escort.instanceId]
        if instance and instance.status ~= "active" then
            owners[escort.instanceId] = true
        end
    end
    if not next(owners) then return end
    assert(PilotSave.removeMissionEscorts(pilot, owners, function(shipId) return self.ships[shipId] end))
    local holds = math.abs(self.ships[pilot.shipId].fields.Holds)
    local overflow = -CommodityTrade.freeHold(pilot, holds)
    if overflow <= 0 then return end
    local commodities = {}
    for id in pairs(pilot.cargo) do commodities[#commodities + 1] = id end
    table.sort(commodities, function(a, b) return a > b end)
    for _, commodity in ipairs(commodities) do
        local removed = math.min(pilot.cargo[commodity] or 0, overflow)
        if removed > 0 then
            pilot.cargo[commodity] = pilot.cargo[commodity] - removed
            overflow = overflow - removed
        end
        if overflow == 0 then break end
    end
    texts[#texts + 1] = "Some commodity cargo was lost with the mission escort."
end

-- Forced completion skips the destination, deadline and cargo objectives; rewards and text are shared.
function MissionRules:complete(pilot, instanceId, objectId, bypassObjectives, texts, view, present)
    view = view or self:instanceView(pilot, instanceId)
    if not view or view.status ~= "active" then return nil, "Not an active mission" end
    local progress = pilot.tracker.instances[instanceId].shipProgress
    if progress and not bypassObjectives
        and self.shipRules.goalState(view.mission.fields.ShipGoal, progress, pilot.systemId, present or 0) ~= "ready" then
        return nil, "The ship objective is still open."
    end
    local ok, problem = pilot.tracker:complete(instanceId, objectId, pilot.days, bypassObjectives)
    if not ok then return nil, problem end
    if PilotStats then PilotStats.add(pilot, "completed") end
    payout(self, pilot, view)
    self:refreshCargo(pilot)
    self:report(pilot, "complete", view)
    texts = texts or {}
    local details, fields = view.details, view.mission.fields
    if details.cargoProgress > 0 and (fields.DropoffMode == 1 or not details.travelId) then
        self:addText(texts, view, "DropCargText", pilot)
    end
    self:addText(texts, view, "CompText", pilot)
    self:closeMissionEscorts(pilot, texts)
    return true, texts
end

-- Landing at a stellar: travel visits, cargo loading and unloading, and completions. Returns the texts to show, in
-- order. capacity: the ship's hold.
function MissionRules:arrive(pilot, object, capacity, present)
    local texts = {}
    for _, view in ipairs(self:active(pilot)) do
        local details, fields, id = view.details, view.mission.fields, view.instanceId
        if details.travelId == object.id and not details.travelVisited then
            local loads = fields.PickupMode == 1 and details.cargoRequired or 0
            if loads > CommodityTrade.missionFreeHold(pilot, capacity) then
                texts[#texts + 1] = MissionRules.noRoom
            elseif pilot.tracker:recordArrival(id, object.id, pilot.days) then
                if loads > 0 then
                    assert(pilot.tracker:setCargoProgress(id, loads))
                    self:addText(texts, view, "LoadCargText", pilot)
                end
                if fields.DropoffMode == 0 and details.cargoProgress > 0 then self:addText(texts, view, "DropCargText", pilot) end
            end
        end
        if details.destinationId == object.id then
            self:complete(pilot, id, object.id, false, texts, view, present and present[id])
        end
    end
    self:refreshCargo(pilot)
    return texts
end

-- 0x10027830 loads PickupMode 2 cargo once. A second ship can still contribute its own boarding credit.
-- Returns true, the texts and the name of the cargo that came aboard, or nil and a refusal.
function MissionRules:boardCargo(pilot, instanceId, capacity)
    local view = self:instanceView(pilot, instanceId)
    if not view or view.status ~= "active" then return true end
    local details, fields = view.details, view.mission.fields
    local progress = pilot.tracker.instances[instanceId].shipProgress
    if fields.PickupMode ~= 2 or progress.boarded > 0 then return true end
    local required = details.cargoRequired - details.cargoProgress
    local cargo
    if required > 0 then
        if required > CommodityTrade.missionFreeHold(pilot, capacity) then return nil, MissionRules.noRoom end
        assert(pilot.tracker:setCargoProgress(instanceId, details.cargoRequired))
        cargo = self.cargoNames[(details.cargoTypeId or -1) + 1]
    end
    self:refreshCargo(pilot)
    local texts = {}
    self:addText(texts, view, "LoadCargText", pilot)
    return true, texts, cargo
end

-- 0x10051C90 retires one-shot encounters after their ships appear without a landing or payout.
function MissionRules:finishSpawn(pilot, instanceId, texts)
    local view = self:instanceView(pilot, instanceId)
    if not view or view.status ~= "active" then return end
    if not pilot.tracker:complete(instanceId, nil, pilot.days, true) then return end
    local fields = view.mission.fields
    applyBits(pilot, { fields.CompBitSet3, fields.CompBitSet4 })
    self:refreshCargo(pilot)
    self:closeMissionEscorts(pilot, texts)
    self:report(pilot, "complete", view)
end

local function failureEffects(self, pilot, view, aborted)
    local fields = view.mission.fields
    applyBits(pilot, { fields.FailBitSet2 })
    if fields.CompGovt >= 0 then
        -- Bible: failing costs half of CompReward; Flags 0x0040 applies a −5× reversal on abort.
        local loss = aborted and band(fields.Flags, MissionRules.flags.abortReversal) ~= 0 and 5 * fields.CompReward
            or (fields.CompReward < 0 and math.ceil or math.floor)(fields.CompReward / 2)
        self.legal:adjustGovernment(pilot, 128 + fields.CompGovt, -loss)
    end
    local pay = view.payment
    if band(fields.Flags, MissionRules.flags.removePrepaid) ~= 0 and pay <= -30128 and pay >= -30255 then
        local outfitId = -pay - 30000
        local count = pilot.outfits[outfitId] or 0
        pilot.outfits[outfitId] = count > 1 and count - 1 or nil
    end
    self:report(pilot, "fail", view, aborted and "abort" or nil)
end

-- Port choice: aborting counts as failing (FailBitSet 1 and 2, the record loss, the pre-paid item).
function MissionRules:fail(pilot, instanceId, aborted)
    local view = self:instanceView(pilot, instanceId)
    if not view or view.status ~= "active" then return nil, "Not an active mission" end
    assert(pilot.tracker:fail(instanceId))
    if PilotStats then PilotStats.add(pilot, aborted and "aborted" or "failed") end
    failureEffects(self, pilot, view, aborted)
    self:refreshCargo(pilot)
    local texts = {}
    self:addText(texts, view, "FailText", pilot)
    self:closeMissionEscorts(pilot, texts)
    return true, texts
end

function MissionRules:abort(pilot, instanceId)
    return self:fail(pilot, instanceId, true)
end

-- After the day advances: missions past their deadline fail. Returns the failed instance IDs.
function MissionRules:advanceDay(pilot)
    local views = {}
    for _, view in ipairs(self:active(pilot)) do views[view.instanceId] = view end
    local due = assert(pilot.tracker:expireDue(pilot.days))
    local texts = {}
    for _, id in ipairs(due) do
        -- WP6.24: a missed deadline counts as a failed mission, once per expired instance.
        if PilotStats then PilotStats.add(pilot, "failed") end
        failureEffects(self, pilot, views[id], false)
        self:addText(texts, views[id], "FailText", pilot)
    end
    self:refreshCargo(pilot)
    self:closeMissionEscorts(pilot, texts)
    return due, texts
end
