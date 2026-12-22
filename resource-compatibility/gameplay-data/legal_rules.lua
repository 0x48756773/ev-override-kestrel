-- Governments and the player's legal record (Override Bible: gövt, sÿst Govt, spöb Govt and MinCoolness,
-- Appendix II). The rules work on decoded records in standalone LuaJIT. LegalRules.load is the engine adapter.
LegalRules = {
    -- Appendix II: independent systems use the first government's crime tolerance.
    independentGovernment = 128,
    recordLimit = 0x7fffffff,
    recordMinimum = -0x80000000,
    stationFlag = 0x10,
    -- Hard-coded in the original's CODE resources, next to "Landing request received" and the clearances.
    landingDenied = "Landing request denied.",
    dockingDenied = "Docking request denied.",
    -- Override Bible, gövt Flags.
    flags = {
        xenophobic = 0x0001, attacksCriminalsAbroad = 0x0002, alwaysAttacks = 0x0004, retreats = 0x0010,
        ignoredBySamaritans = 0x0020, neverAttacks = 0x0040, noEscapePods = 0x0100, warshipBribes = 0x0200,
        noHail = 0x0400, derelict = 0x0800, plunders = 0x1000, freighterBribes = 0x2000, planetBribes = 0x4000,
        greedy = 0x8000,
    },
    -- STR# 134 "Legal Status", in order. The static check compares it with the resource.
    statusNames = {
        "N/A", "Clean", "Offender", "Criminal", "Felon", "Fugitive", "Most Wanted", "Public Enemy", "Prime Evil",
        "Galactic Scourge", "Decent Individual", "Good Egg", "Upstanding Citizen", "Role Model", "Pillar of Society",
        "Honored Leader", "Usurper", "Overlord",
    },
    -- Appendix II bands, in units of the government's crime tolerance, with their STR# 134 index.
    -- Port choice: Most Wanted is in STR# 134 but not in the Bible's table; it takes 128, between Fugitive (64)
    -- and Public Enemy (256). Usurper and Overlord belong to planet domination, which nothing plans yet.
    evilBands = { { 4096, 10 }, { 1024, 9 }, { 256, 8 }, { 128, 7 }, { 64, 6 }, { 16, 5 }, { 4, 4 }, { 1, 3 } },
    goodBands = { { 4096, 16 }, { 1024, 15 }, { 256, 14 }, { 64, 13 }, { 16, 12 }, { 4, 11 } },
    notApplicableStatus = 1,
    cleanStatus = 2,
}
LegalRules.__index = LegalRules

local band = bit and bit.band or function(a, b)
    local result, place = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then result = result + place end
        a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
    end
    return result
end

-- governments: gövt records by ID. systems: sÿst records by ID (fields.Govt). statusNames: STR# 134.
function LegalRules.new(governments, systems, statusNames)
    local rules = setmetatable({ governments = governments, systems = systems,
                                 statusNames = statusNames or LegalRules.statusNames,
                                 governmentIds = {}, systemIds = {}, systemsByGovernment = {} }, LegalRules)
    for id in pairs(governments) do rules.governmentIds[#rules.governmentIds + 1] = id end
    table.sort(rules.governmentIds)
    for id in pairs(systems) do rules.systemIds[#rules.systemIds + 1] = id end
    table.sort(rules.systemIds)
    for _, id in ipairs(rules.systemIds) do
        local govt = systems[id].fields.Govt
        local list = rules.systemsByGovernment[govt] or {}
        list[#list + 1] = id
        rules.systemsByGovernment[govt] = list
    end
    return rules
end

-- galaxy: from Galaxy.load. Names: the resource name, STR# 6001 comm short names and 6000 transponder codes by
-- ID − 127.
function LegalRules.load(galaxy)
    local function strings(id)
        local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", id))
        assert(reader.isValid, "Missing government STR# " .. id)
        local values = {}
        for index = 1, reader:readShort() do values[index] = reader:readPStr() end
        return values
    end
    local short, codes = strings(6001), strings(6000)
    local governments = {}
    local matches = Resource.Descriptor.typed("gövt"):matchingResources()
    for index = 1, matches.count do
        local govt = assert(ClassicRecord.load(matches:at(index), OverrideLayouts["gövt"]))
        local slot = govt.id - 127
        govt.shortName = short[slot] ~= "" and short[slot] or govt.name
        govt.code = codes[slot] ~= "" and codes[slot] or govt.shortName
        governments[govt.id] = govt
    end
    return LegalRules.new(governments, galaxy.systems, strings(134))
end

function LegalRules:government(id)
    return self.governments[id]
end

function LegalRules:hasFlag(govtId, flag)
    local govt = self.governments[govtId]
    return govt ~= nil and band(govt.fields.Flags, LegalRules.flags[flag]) ~= 0
end

function LegalRules:isAlly(a, b)
    local govt = self.governments[a]
    return govt ~= nil and (a == b or govt.fields.Ally == b)
end

function LegalRules:isEnemy(a, b)
    local govt = self.governments[a]
    return govt ~= nil and govt.fields.Enemy == b
end

-- kind: "Smug", "Disab", "Board", "Kill" or "Shoot" (ignored by the original).
function LegalRules:penalty(govtId, kind)
    local govt = self.governments[govtId]
    return govt and govt.fields[kind .. "Penalty"] or 0
end

-- The government that controls the system, or nil when it is independent.
function LegalRules:systemGovernment(systemId)
    local system = assert(self.systems[systemId], "Unknown system " .. tostring(systemId))
    return self.governments[system.fields.Govt]
end

-- Override Bible, gövt InitialRec: the record in systems controlled by the government. Independent systems
-- start at 0.
function LegalRules:initialRecord(systemId)
    local govt = self:systemGovernment(systemId)
    return govt and govt.fields.InitialRec or 0
end

-- The pilot keeps only the records that differ from the initial ones.
function LegalRules:record(pilot, systemId)
    local stored = pilot.legal and pilot.legal[systemId]
    if stored then return stored end
    return self:initialRecord(systemId)
end

function LegalRules:setRecord(pilot, systemId, value)
    value = math.max(LegalRules.recordMinimum, math.min(LegalRules.recordLimit, math.floor(value)))
    pilot.legal = pilot.legal or {}
    if value == self:initialRecord(systemId) then pilot.legal[systemId] = nil else pilot.legal[systemId] = value end
    return value
end

function LegalRules:adjust(pilot, systemId, delta)
    return self:setRecord(pilot, systemId, self:record(pilot, systemId) + delta)
end

-- Every system the government controls. For mission CompGovt and CompReward (WP3.5) and penalties (WP4).
function LegalRules:adjustGovernment(pilot, govtId, delta)
    for _, systemId in ipairs(self.systemsByGovernment[govtId] or {}) do self:adjust(pilot, systemId, delta) end
end

-- Override Bible, oütf ModType 21 and mïsn PayVal −10128…: clean the legal record with a government, or with
-- every system for −1. Port choice: negative records rise to 0 and positive records are kept.
function LegalRules:clean(pilot, govtId)
    local ids = govtId == -1 and self.systemIds or self.systemsByGovernment[govtId] or {}
    local cleaned = 0
    for _, systemId in ipairs(ids) do
        if self:record(pilot, systemId) < 0 then
            self:setRecord(pilot, systemId, 0)
            cleaned = cleaned + 1
        end
    end
    return cleaned
end

-- The crime tolerance that scales the system's legal status (Appendix II).
function LegalRules:tolerance(systemId)
    local govt = self:systemGovernment(systemId) or self.governments[LegalRules.independentGovernment]
    return govt and govt.fields.CrimeTol or 0
end

-- Appendix II. Returns the STR# 134 index and its text. Port choice: a government with a crime tolerance of 0 or
-- less (the Council, the Renegades) has no scale, so the status is N/A.
function LegalRules:status(pilot, systemId)
    local record, tolerance = self:record(pilot, systemId), self:tolerance(systemId)
    local index = LegalRules.cleanStatus
    if tolerance <= 0 then
        index = LegalRules.notApplicableStatus
    elseif record < 0 then
        for _, entry in ipairs(LegalRules.evilBands) do
            if -record >= entry[1] * tolerance then index = entry[2]; break end
        end
    else
        for _, entry in ipairs(LegalRules.goodBands) do
            if record >= entry[1] * tolerance then index = entry[2]; break end
        end
    end
    return index, self.statusNames[index]
end

-- Whether the system's warships attack the player (gövt Flags and CrimeTol, "the maximum amount of evilness the
-- player can accumulate before warships of this govt start to beat on him"). Independent systems are not hostile.
-- The map draws these systems red.
function LegalRules:isHostile(pilot, systemId)
    local govt = self:systemGovernment(systemId)
    if not govt then return false end
    if self:hasFlag(govt.id, "neverAttacks") then return false end
    if self:hasFlag(govt.id, "alwaysAttacks") or self:hasFlag(govt.id, "xenophobic") then return true end
    return -self:record(pilot, systemId) > govt.fields.CrimeTol
end

-- Override Bible, spöb MinCoolness: "the point on your record in the current system that you'll be denied landing
-- clearance". A record below it is refused.
function LegalRules:landingRefusal(pilot, object)
    if self:record(pilot, object.fields.System) >= object.fields.MinCoolness then return nil end
    return band(object.fields.Flags, LegalRules.stationFlag) ~= 0 and LegalRules.dockingDenied
        or LegalRules.landingDenied
end
