-- Tracks accepted mission instances on top of MissionState, and saves and restores
-- the bits and instances in a versioned text format. Requires mission_state.lua.
--
-- missions maps a mission ID to its rules: requirement, clearRequirement,
-- completion, additionalCompletion and failure, as classic mission bit words.
--
-- An instance may carry details, resolved when the mission is accepted:
--   destinationId   resolved turn-in resource ID, signed 16-bit. Required.
--   travelId        separate location to visit, signed 16-bit. Optional.
--   travelVisited   recorded visit to travelId. Initially false on routed missions.
--   cargoTypeId     cargo type ID, signed 16-bit. Required when cargoRequired is positive.
--   cargoRequired   cargo quantity, 0 to 2147483647. Required; 0 means no cargo.
--   cargoProgress   cargo delivered or loaded so far, 0 to cargoRequired. Defaults to 0.
--   deadlineDay     absolute in-game day, 0 to 2147483647, or nil for an untimed mission.
--   payment         agreed payment, signed 32-bit. Required.
--   specialShipName resolved special ship name. Optional.
--   offerShipName   offering ship name. Optional.
-- Instances accepted without details, and every instance from a version 1 save, have none.

MissionTracker = {}
MissionTracker.__index = MissionTracker

MissionTracker.saveHeader = "KESTREL-MISSIONS"
MissionTracker.saveVersion = 5
local readableVersions = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true }

local lastBit = 511
local largestInstance = 0x7fffffff
local smallestMission, largestMission = -32768, 32767
local ruleFields = { "requirement", "clearRequirement", "completion", "additionalCompletion", "failure" }
local outcomes = { completed = true, failed = true }
local statuses = { active = true, completed = true, failed = true }

local function isInteger(value)
    return type(value) == "number" and value % 1 == 0
end

-- MARK: - Mission details

local detailOrder = { "destinationId", "cargoTypeId", "cargoRequired", "cargoProgress", "deadlineDay", "payment", "travelId" }
local nameDetails = { special = "specialShipName", offering = "offerShipName" }
local detailRules = {
    destinationId = { low = -32768, high = 32767 },
    travelId = { low = -32768, high = 32767, optional = true },
    cargoTypeId = { low = -32768, high = 32767, optional = true },
    cargoRequired = { low = 0, high = 0x7fffffff },
    cargoProgress = { low = 0, high = 0x7fffffff, default = 0 },
    deadlineDay = { low = 0, high = 0x7fffffff, optional = true },
    payment = { low = -0x80000000, high = 0x7fffffff },
}

-- Validates details and returns a copy holding only the known fields, or nil and a problem.
-- Accepting a mission and reading a save both use it, so they enforce the same rules.
local function copyDetails(details)
    if type(details) ~= "table" then
        return nil, "mission details must be a table"
    end
    for key in pairs(details) do
        if not detailRules[key] and key ~= "travelVisited" and key ~= "specialShipName" and key ~= "offerShipName" then
            return nil, string.format("unknown mission detail %s", tostring(key))
        end
    end
    local copy = {}
    for _, name in ipairs(detailOrder) do
        local rule, value = detailRules[name], details[name]
        if value == nil then
            value = rule.default
        end
        if value == nil then
            if not rule.optional then
                return nil, string.format("mission detail %s is required", name)
            end
        elseif not isInteger(value) or value < rule.low or value > rule.high then
            return nil, string.format("mission detail %s must be an integer from %d to %d", name, rule.low, rule.high)
        end
        copy[name] = value
    end
    if copy.cargoProgress > copy.cargoRequired then
        return nil, string.format("cargo progress %d exceeds the required %d", copy.cargoProgress, copy.cargoRequired)
    end
    if copy.cargoRequired > 0 and copy.cargoTypeId == nil then
        return nil, "mission detail cargoTypeId is required when cargo is required"
    end
    if details.travelVisited ~= nil and (type(details.travelVisited) ~= "boolean" or copy.travelId == nil) then
        return nil, "mission detail travelVisited needs a travelId and a boolean value"
    end
    if copy.travelId ~= nil then copy.travelVisited = details.travelVisited == true end
    for _, key in pairs(nameDetails) do
        local name = details[key]
        if name ~= nil and (type(name) ~= "string" or #name > 1024 or name:find("[%z\r\n]")) then
            return nil, "Invalid mission detail " .. key
        end
        copy[key] = name
    end
    return copy
end

function MissionTracker.new(missions)
    if type(missions) ~= "table" then
        return nil, "Mission tracker needs a table of missions"
    end
    for id, rules in pairs(missions) do
        if not isInteger(id) or id < smallestMission or id > largestMission or type(rules) ~= "table" then
            return nil, string.format("Invalid mission entry %s", tostring(id))
        end
        for _, field in ipairs(ruleFields) do
            if not isInteger(rules[field]) then
                return nil, string.format("Mission %d has no %s word", id, field)
            end
        end
    end
    return setmetatable({
        missions = missions,
        state = MissionState.new(),
        instances = {},
        nextInstance = 1,
    }, MissionTracker)
end

function MissionTracker:isSet(index)
    return self.state:isSet(index)
end

function MissionTracker:applyBits(words)
    return self.state:apply(words)
end

-- True or false, or nil and a problem for an unknown mission or invalid condition.
function MissionTracker:canOffer(missionId)
    local rules = self.missions[missionId]
    if not rules then
        return nil, string.format("Unknown mission %s", tostring(missionId))
    end
    local allowed, problem = self.state:allows(rules.requirement, rules.clearRequirement)
    if allowed == nil then
        return nil, string.format("Mission %d offer: %s", missionId, problem)
    end
    return allowed
end

-- Evaluates the offer conditions now and returns the new instance ID. details is optional;
-- it is validated and copied before the instance exists, so later changes to the caller's
-- table don't reach the instance.
function MissionTracker:accept(missionId, details, bypassAvailability)
    local copy
    if details ~= nil then
        local problem
        copy, problem = copyDetails(details)
        if not copy then
            return nil, string.format("Mission %s details: %s", tostring(missionId), problem)
        end
        if copy.travelVisited then return nil, "A new mission cannot already have visited its travel location" end
    end
    local allowed, problem = self:canOffer(missionId)
    if allowed == nil then
        return nil, problem
    end
    if not allowed and not bypassAvailability then
        return nil, string.format("Mission %d is not offered", missionId)
    end
    local id = self.nextInstance
    if id > largestInstance then
        return nil, "No mission instance IDs left"
    end
    self.instances[id] = { mission = missionId, status = "active", details = copy }
    self.nextInstance = id + 1
    return id
end

-- Returns the instance's status and mission ID, or nil for an unknown instance.
function MissionTracker:status(instanceId)
    local instance = self.instances[instanceId]
    if not instance then
        return nil
    end
    return instance.status, instance.mission
end

-- Returns a copy of the instance's details, false if it has none, or nil and a problem
-- for an unknown instance.
function MissionTracker:details(instanceId)
    local instance = self.instances[instanceId]
    if not instance then
        return nil, string.format("Unknown mission instance %s", tostring(instanceId))
    end
    if not instance.details then
        return false
    end
    local copy = {}
    for name, value in pairs(instance.details) do
        copy[name] = value
    end
    return copy
end

local function activeInstance(tracker, instanceId)
    local instance = tracker.instances[instanceId]
    if not instance then
        return nil, string.format("Unknown mission instance %s", tostring(instanceId))
    end
    if instance.status ~= "active" then
        return nil, string.format("Mission instance %d is already %s", instanceId, instance.status)
    end
    return instance
end

-- Sets the cargo progress of an active instance with details, from 0 to its required quantity.
function MissionTracker:setCargoProgress(instanceId, progress)
    local instance, problem = activeInstance(self, instanceId)
    if not instance then return nil, problem end
    local details = instance.details
    if not details then
        return nil, string.format("Mission instance %d has no details", instanceId)
    end
    if not isInteger(progress) or progress < 0 or progress > details.cargoRequired then
        return nil, string.format("Mission instance %d cargo progress must be an integer from 0 to %d",
                                  instanceId, details.cargoRequired)
    end
    details.cargoProgress = progress
    return true
end

local function finish(self, instanceId, instance, outcome)
    local rules = self.missions[instance.mission]
    local updates
    if outcome == "completed" then
        updates = { rules.completion, rules.additionalCompletion }
    else
        updates = { rules.failure }
    end
    -- MissionState validates every word before it changes a bit.
    local applied, problem = self.state:apply(updates)
    if not applied then
        return nil, string.format("Mission instance %d %s: %s", instanceId,
                                  outcome == "completed" and "completion" or "failure", problem)
    end
    instance.status = outcome
    return true
end

local function validDay(day)
    local rule = detailRules.deadlineDay
    return isInteger(day) and day >= rule.low and day <= rule.high
end

local function missedDeadline(instance, currentDay)
    local deadline = instance.details and instance.details.deadlineDay
    return instance.status == "active" and deadline ~= nil and currentDay > deadline
end

local function checkDeadline(details, instanceId, currentDay)
    if details.deadlineDay ~= nil then
        if not validDay(currentDay) then return nil, "A valid current mission day is required" end
        if currentDay > details.deadlineDay then
            return nil, string.format("Mission instance %d is past its deadline", instanceId)
        end
    end
    return true
end

function MissionTracker:recordArrival(instanceId, locationId, currentDay)
    local instance, problem = activeInstance(self, instanceId)
    if not instance then return nil, problem end
    local details = instance.details
    if not details or details.travelId == nil then return nil, "Mission has no travel location" end
    if locationId ~= details.travelId then
        return nil, string.format("Mission instance %d must visit travel location %d", instanceId, details.travelId)
    end
    local withinDeadline, deadlineProblem = checkDeadline(details, instanceId, currentDay)
    if not withinDeadline then return nil, deadlineProblem end
    details.travelVisited = true
    return true
end

function MissionTracker:complete(instanceId, locationId, currentDay, bypassObjectives)
    local instance, problem = activeInstance(self, instanceId)
    if not instance then return nil, problem end
    local details = instance.details
    if details and not bypassObjectives then
        if locationId ~= details.destinationId then
            return nil, string.format("Mission instance %d must be turned in at destination %d",
                                      instanceId, details.destinationId)
        end
        local withinDeadline, deadlineProblem = checkDeadline(details, instanceId, currentDay)
        if not withinDeadline then return nil, deadlineProblem end
        if details.travelId ~= nil and not details.travelVisited then
            return nil, string.format("Mission instance %d must visit travel location %d", instanceId, details.travelId)
        end
        if details.cargoProgress < details.cargoRequired then
            return nil, string.format("Mission instance %d cargo progress is %d of %d",
                                      instanceId, details.cargoProgress, details.cargoRequired)
        end
    end
    local completed, completionProblem = finish(self, instanceId, instance, "completed")
    if completed and details and bypassObjectives then
        if details.travelId ~= nil then details.travelVisited = true end
        details.cargoProgress = details.cargoRequired
    end
    return completed, completionProblem
end

function MissionTracker:fail(instanceId)
    local instance, problem = activeInstance(self, instanceId)
    if not instance then return nil, problem end
    return finish(self, instanceId, instance, "failed")
end

-- True when the deadline fails an active mission, false when no deadline fires.
function MissionTracker:expire(instanceId, currentDay)
    local instance = self.instances[instanceId]
    if not instance then
        return nil, string.format("Unknown mission instance %s", tostring(instanceId))
    end
    if not validDay(currentDay) then return nil, "A valid current mission day is required" end
    if not missedDeadline(instance, currentDay) then return false end
    return finish(self, instanceId, instance, "failed")
end

-- Applies due failures as one batch in ascending instance ID order.
function MissionTracker:expireDue(currentDay)
    if not validDay(currentDay) then return nil, "A valid current mission day is required" end

    local due = {}
    for id, instance in pairs(self.instances) do
        if missedDeadline(instance, currentDay) then due[#due + 1] = id end
    end
    table.sort(due)

    local updates = {}
    for index, id in ipairs(due) do
        updates[index] = self.missions[self.instances[id].mission].failure
    end
    local applied, problem = self.state:apply(updates)
    if not applied then return nil, "Mission deadline sweep: " .. problem end

    for _, id in ipairs(due) do self.instances[id].status = "failed" end
    return due
end

-- A read-only amount derived from the saved terminal state rather than a credit transfer.
function MissionTracker:earnedPayment(instanceId)
    local instance = self.instances[instanceId]
    if not instance then
        return nil, string.format("Unknown mission instance %s", tostring(instanceId))
    end
    if instance.status == "completed" and instance.details then
        return instance.details.payment
    end
    return false
end

-- MARK: - Save format
--
-- KESTREL-MISSIONS 2 (3 with travel, 4 with a ship name, 5 with encounter state)
-- next <next instance ID>
-- bits [<set bit> ...]                      ascending, 0-511
-- instance <instance ID> <mission ID> <active|completed|failed>   ascending IDs
-- details destination <ID> cargo <ID|none> required <n> progress <n> deadline <day|none> payment <n> [travel <ID> visited <0|1>] [special <hex|->] [offering <hex|->]
-- ships <system ID|-6> <required> <spawned> <aux losses> <observed 0|1> <one hex flag per target|->
-- end
--
-- A details line belongs to the instance line directly above it. An instance without one
-- has no details. Version 1 is the same without details lines; it is still read, and its
-- instances have no details. Every line ends with a line feed. Numbers are canonical
-- decimal integers.

local function optionalNumber(value)
    return value == nil and "none" or string.format("%d", value)
end

function MissionTracker:serialize()
    local version = 2
    local lines = { "" }
    lines[#lines + 1] = string.format("next %d", self.nextInstance)

    local bits = { "bits" }
    for index = 0, lastBit do
        if self.state:isSet(index) then
            bits[#bits + 1] = string.format("%d", index)
        end
    end
    lines[#lines + 1] = table.concat(bits, " ")

    local ids = {}
    for id in pairs(self.instances) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local instance = self.instances[id]
        lines[#lines + 1] = string.format("instance %d %d %s", id, instance.mission, instance.status)
        local details = instance.details
        if details then
            local line = string.format(
                "details destination %d cargo %s required %d progress %d deadline %s payment %d",
                details.destinationId, optionalNumber(details.cargoTypeId), details.cargoRequired,
                details.cargoProgress, optionalNumber(details.deadlineDay), details.payment)
            if details.travelId ~= nil then
                version = math.max(version, 3)
                line = line .. string.format(" travel %d visited %d", details.travelId, details.travelVisited and 1 or 0)
            end
            for _, key in ipairs({ "special", "offering" }) do
                local name = details[nameDetails[key]]
                if name ~= nil then
                    version = math.max(version, 4)
                    local encoded = name == "" and "-" or name:gsub(".", function(char)
                        return string.format("%02x", char:byte())
                    end)
                    line = line .. " " .. key .. " " .. encoded
                end
            end
            lines[#lines + 1] = line
        end
        local progress = instance.shipProgress
        if progress then
            version = 5
            local flags = {}
            for target = 1, progress.required do flags[target] = string.format("%x", progress.targets[target] or 0) end
            lines[#lines + 1] = string.format("ships %d %d %d %d %d %s", progress.system, progress.required,
                progress.spawned, progress.auxLost, progress.observed and 1 or 0, #flags == 0 and "-" or table.concat(flags))
        end
    end

    lines[1] = string.format("%s %d", MissionTracker.saveHeader, version)
    lines[#lines + 1] = "end"
    return table.concat(lines, "\n") .. "\n"
end

local function canonicalInteger(text, low, high)
    if type(text) ~= "string" or #text > 11 then
        return nil
    end
    if not (text == "0" or text:match("^%-?[1-9]%d*$")) then
        return nil
    end
    local value = tonumber(text)
    if value < low or value > high then
        return nil
    end
    return value
end

local function words(line)
    local result = {}
    for word in line:gmatch("[^ ]+") do
        result[#result + 1] = word
    end
    return result
end

-- The keys of a details line, in order, and the detail each value fills.
local detailKeys = {
    { "destination", "destinationId" },
    { "cargo", "cargoTypeId" },
    { "required", "cargoRequired" },
    { "progress", "cargoProgress" },
    { "deadline", "deadlineDay" },
    { "payment", "payment" },
}

-- Reads one details line into a validated details table, or nil and a problem.
local function parseDetails(fields, version)
    local baseFieldCount = 1 + 2 * #detailKeys
    local hasTravel = version >= 3 and fields[baseFieldCount + 1] == "travel"
    if #fields < baseFieldCount or (version < 4 and #fields ~= baseFieldCount + (hasTravel and 4 or 0)) then
        return nil, "expected details destination, cargo, required, progress, deadline and payment"
    end
    local details = {}
    for position, key in ipairs(detailKeys) do
        local name, text = fields[2 * position], fields[2 * position + 1]
        if name ~= key[1] then
            return nil, string.format("expected %s, found %s", key[1], name)
        end
        local rule = detailRules[key[2]]
        if text == "none" and rule.optional then
            details[key[2]] = nil
        else
            -- Range checks are left to copyDetails, which reports them the same way as accept.
            local value = canonicalInteger(text, -0x80000000, 0x7fffffff)
            if not value then
                return nil, string.format("invalid %s %s", key[1], text)
            end
            details[key[2]] = value
        end
    end
    if hasTravel then
        local travel = canonicalInteger(fields[baseFieldCount + 2], -32768, 32767)
        local visited = fields[baseFieldCount + 4]
        if fields[baseFieldCount + 1] ~= "travel" or travel == nil
            or fields[baseFieldCount + 3] ~= "visited" or (visited ~= "0" and visited ~= "1") then
            return nil, "expected a signed 16-bit travel ID and visited 0 or 1"
        end
        details.travelId, details.travelVisited = travel, visited == "1"
    end
    local position = baseFieldCount + (hasTravel and 4 or 0) + 1
    for _, key in ipairs({ "special", "offering" }) do
        if version >= 4 and fields[position] == key then
            local encoded = fields[position + 1]
            if not encoded or (encoded ~= "-" and (#encoded % 2 ~= 0 or #encoded > 2048 or not encoded:match("^[0-9a-f]+$"))) then
                return nil, "Invalid mission detail " .. key
            end
            details[nameDetails[key]] = encoded == "-" and "" or encoded:gsub("..", function(pair)
                return string.char(tonumber(pair, 16))
            end)
            position = position + 2
        end
    end
    if position <= #fields then return nil, "Unexpected mission detail " .. fields[position] end
    return copyDetails(details)
end

local function parseShips(fields, rules)
    local system = canonicalInteger(fields[2], -6, 32767)
    local required = canonicalInteger(fields[3], 0, 32767)
    local spawned = canonicalInteger(fields[4], 0, required or 0)
    local auxLost = canonicalInteger(fields[5], 0, rules.auxCount or 32767)
    local observed, flags = fields[6], fields[7]
    if #fields ~= 7 or not system or system ~= -6 and system < 128
        or not required or required ~= (rules.shipCount or required) or not spawned or not auxLost
        or observed ~= "0" and observed ~= "1"
        or (required == 0 and flags ~= "-" or required > 0 and (#flags ~= required or not flags:match("^[0-9a-f]+$"))) then
        return nil, "invalid ship progress"
    end
    local p = { system = system, required = required, remaining = required, spawned = spawned, auxLost = auxLost,
        observed = observed == "1", targets = {}, destroyed = 0, disabled = 0, boarded = 0, escaped = 0,
        lostUnboarded = false }
    for i = 1, required do
        local value = tonumber(flags:sub(i, i), 16)
        if value >= 12 then return nil, "a mission ship cannot be both destroyed and escaped" end
        p.targets[i] = value
        if bit.band(value, 1) ~= 0 then p.disabled = p.disabled + 1 end
        if bit.band(value, 2) ~= 0 then p.boarded = p.boarded + 1 end
        if bit.band(value, 4) ~= 0 then
            p.destroyed = p.destroyed + 1
            p.lostUnboarded = p.lostUnboarded or bit.band(value, 2) == 0
        end
        if bit.band(value, 8) ~= 0 then p.escaped = p.escaped + 1 end
    end
    p.remaining = required - p.destroyed - p.escaped
    return p
end

-- Reads a whole save into staged state without touching the tracker.
local function parse(text, missions)
    if type(text) ~= "string" or text == "" then
        return nil, "Mission save is empty"
    end
    if text:sub(-1) ~= "\n" then
        return nil, "Mission save is truncated: no final line feed"
    end

    local lines = {}
    for line in text:gmatch("([^\n]*)\n") do
        lines[#lines + 1] = line
    end
    local function fault(number, problem)
        return nil, string.format("Mission save line %d: %s", number, problem)
    end
    for number, line in ipairs(lines) do
        if line:find("[^%w %-]") or line:find("  ", 1, true) or line:find("^ ") or line:find(" $") then
            return fault(number, "unexpected characters or spacing")
        end
    end

    local header = words(lines[1])
    if #header ~= 2 or header[1] ~= MissionTracker.saveHeader then
        return nil, "Not a Kestrel mission save"
    end
    local version = canonicalInteger(header[2], 0, largestInstance)
    if not readableVersions[version] then
        return nil, string.format("Unsupported mission save version %s", header[2])
    end

    local nextLine = words(lines[2] or "")
    local nextInstance = nextLine[1] == "next" and #nextLine == 2
        and canonicalInteger(nextLine[2], 1, largestInstance + 1)
    if not nextInstance then
        return fault(2, "expected next and an instance ID")
    end

    local bitLine = words(lines[3] or "")
    if bitLine[1] ~= "bits" then
        return fault(3, "expected bits")
    end
    local bits = {}
    for position = 2, #bitLine do
        local index = canonicalInteger(bitLine[position], 0, lastBit)
        if not index then
            return fault(3, string.format("invalid mission bit %s", bitLine[position]))
        end
        if #bits > 0 and index <= bits[#bits] then
            return fault(3, "mission bits must be unique and ascending")
        end
        bits[#bits + 1] = index
    end

    local instances = {}
    local hasRoute = false
    local previous = 0
    local number = 4
    while lines[number] and lines[number] ~= "end" do
        local fields = words(lines[number])
        if fields[1] == "details" then
            if version < 2 then
                return fault(number, string.format("details lines need version 2, not %d", version))
            end
            return fault(number, "a details line must directly follow its instance line")
        end
        if fields[1] ~= "instance" or #fields ~= 4 then
            return fault(number, "expected instance or end")
        end
        local id = canonicalInteger(fields[2], 1, largestInstance)
        if not id then
            return fault(number, string.format("invalid instance ID %s", fields[2]))
        end
        if id <= previous then
            return fault(number, "instance IDs must be unique and ascending")
        end
        if id >= nextInstance then
            return fault(number, string.format("instance %d is not below next %d", id, nextInstance))
        end
        local mission = canonicalInteger(fields[3], smallestMission, largestMission)
        if not mission or not missions[mission] then
            return fault(number, string.format("unknown mission %s", fields[3]))
        end
        if not statuses[fields[4]] then
            return fault(number, string.format("unknown status %s", fields[4]))
        end
        local details
        local detailFields = words(lines[number + 1] or "")
        if version >= 2 and detailFields[1] == "details" then
            local problem
            details, problem = parseDetails(detailFields, version)
            if not details then
                return fault(number + 1, problem)
            end
            if fields[4] == "completed" and details.travelId ~= nil and not details.travelVisited then
                return fault(number + 1, "completed mission has not visited its travel location")
            end
            hasRoute = hasRoute or details.travelId ~= nil
            number = number + 1
        end
        local ships, shipFields = nil, words(lines[number + 1] or "")
        if version >= 5 and shipFields[1] == "ships" then
            local problem
            ships, problem = parseShips(shipFields, missions[mission])
            if not ships then return fault(number + 1, problem) end
            number = number + 1
        end
        instances[id] = { mission = mission, status = fields[4], details = details, shipProgress = ships }
        previous = id
        number = number + 1
    end
    if lines[number] ~= "end" then
        return nil, "Mission save is truncated: no end line"
    end
    if number ~= #lines then
        return fault(number + 1, "data after end")
    end
    if version == 3 and not hasRoute then return nil, "Version 3 mission save has no travel location" end

    local state = MissionState.new()
    local applied, problem = state:apply(bits)
    if not applied then
        return fault(3, problem)
    end
    return { state = state, instances = instances, nextInstance = nextInstance }
end

-- Installs a save only after the whole of it has been validated.
function MissionTracker:restore(text)
    local staged, problem = parse(text, self.missions)
    if not staged then
        return nil, problem
    end
    self.state = staged.state
    self.instances = staged.instances
    self.nextInstance = staged.nextInstance
    return true
end

-- MARK: - Save files
--
-- writeSave writes the whole save to a staging file in the same folder, flushes and closes it,
-- then replaces <path> with it in one rename. A failure at any step deletes the temporary
-- file and leaves <path> as it was.
--
-- MissionTracker.saveFiles holds the file operations writeSave uses. Each returns a value,
-- or nil and a diagnostic. Checks may wrap one to inject a failure.

local function windowsSaveFiles(ffi)
    local declarations = {
        { "GetLastError", "uint32_t GetLastError(void);" },
        { "GetCurrentProcessId", "uint32_t GetCurrentProcessId(void);" },
        { "FormatMessageA", [[uint32_t FormatMessageA(uint32_t flags, const void *source, uint32_t message,
            uint32_t language, char *buffer, uint32_t size, void *arguments);]] },
        { "MultiByteToWideChar", [[int MultiByteToWideChar(uint32_t codePage, uint32_t flags, const char *text,
            int bytes, uint16_t *wide, int wideCount);]] },
        { "CreateFileW", [[void *CreateFileW(const uint16_t *name, uint32_t access, uint32_t share,
            void *security, uint32_t disposition, uint32_t attributes, void *templateFile);]] },
        { "WriteFile", "int WriteFile(void *file, const void *data, uint32_t bytes, uint32_t *written, void *overlapped);" },
        { "FlushFileBuffers", "int FlushFileBuffers(void *file);" },
        { "CloseHandle", "int CloseHandle(void *handle);" },
        { "MoveFileExW", "int MoveFileExW(const uint16_t *from, const uint16_t *to, uint32_t flags);" },
        { "DeleteFileW", "int DeleteFileW(const uint16_t *name);" },
    }
    local C = ffi.C
    for _, declaration in ipairs(declarations) do
        if not pcall(function() return C[declaration[1]] end) then
            ffi.cdef(declaration[2])
        end
    end

    local invalidHandle = ffi.cast("void *", -1)
    local GENERIC_WRITE, CREATE_NEW, FILE_ATTRIBUTE_NORMAL = 0x40000000, 1, 0x80
    local MOVEFILE_REPLACE_EXISTING, MOVEFILE_WRITE_THROUGH = 0x1, 0x8
    -- The ANSI code page, as Lua's io.open uses, so readSave opens the same file.
    local CP_ACP, MB_ERR_INVALID_CHARS = 0, 0x8

    -- Call straight after the failing function. LuaJIT preserves the last error across VM work.
    local function lastError()
        local code = C.GetLastError()
        local buffer = ffi.new("char[512]")
        local length = C.FormatMessageA(0x1200, nil, code, 0, buffer, 512, nil)
        local text = length > 0 and (ffi.string(buffer, length):gsub("[%s%.]+$", "")) or "Unknown error"
        return string.format("%s (Windows error %d)", text, code)
    end

    local function wide(text)
        local count = C.MultiByteToWideChar(CP_ACP, MB_ERR_INVALID_CHARS, text, #text + 1, nil, 0)
        if count == 0 then
            return nil, lastError()
        end
        local buffer = ffi.new("uint16_t[?]", count)
        if C.MultiByteToWideChar(CP_ACP, MB_ERR_INVALID_CHARS, text, #text + 1, buffer, count) == 0 then
            return nil, lastError()
        end
        return buffer
    end

    local processId = C.GetCurrentProcessId()
    local sequence = 0
    return {
        temporaryPath = function(path)
            sequence = sequence + 1
            return string.format("%s.tmp.%d.%d", path, processId, sequence)
        end,
        create = function(path)
            local name, problem = wide(path)
            if not name then return nil, problem end
            local handle = C.CreateFileW(name, GENERIC_WRITE, 0, nil, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nil)
            if handle == invalidHandle then return nil, lastError() end
            return handle
        end,
        write = function(handle, text)
            local data = ffi.cast("const char *", text)
            local written = ffi.new("uint32_t[1]")
            local offset = 0
            while offset < #text do
                if C.WriteFile(handle, data + offset, #text - offset, written, nil) == 0 then
                    return nil, lastError()
                end
                if written[0] == 0 then return nil, "No bytes were written" end
                offset = offset + written[0]
            end
            return true
        end,
        -- Puts the data on the disk before the rename can make it the live save.
        flush = function(handle)
            if C.FlushFileBuffers(handle) == 0 then return nil, lastError() end
            return true
        end,
        close = function(handle)
            if C.CloseHandle(handle) == 0 then return nil, lastError() end
            return true
        end,
        -- One rename within the folder. It replaces an existing save, and on failure changes nothing.
        replace = function(from, to, exclusive)
            local source, problem = wide(from)
            if not source then return nil, problem end
            local destination, destinationProblem = wide(to)
            if not destination then return nil, destinationProblem end
            local flags = MOVEFILE_WRITE_THROUGH + (exclusive and 0 or MOVEFILE_REPLACE_EXISTING)
            if C.MoveFileExW(source, destination, flags) == 0 then
                return nil, lastError()
            end
            return true
        end,
        remove = function(path)
            local name, problem = wide(path)
            if not name then return nil, problem end
            if C.DeleteFileW(name) == 0 then return nil, lastError() end
            return true
        end,
    }
end

-- POSIX rename replaces an existing file in one step. Not built or tested yet.
local function posixSaveFiles(ffi)
    local sequence, processId = 0, nil
    if ffi then
        if not pcall(function() return ffi.C.link end) then ffi.cdef("int link(const char *, const char *);") end
        if not pcall(function() return ffi.C.getpid end) then ffi.cdef("int getpid(void);") end
        processId = ffi.C.getpid()
    end
    return {
        temporaryPath = function(path)
            if not processId then return path .. ".tmp" end
            sequence = sequence + 1
            return string.format("%s.tmp.%d.%d", path, processId, sequence)
        end,
        create = function(path)
            local file, problem = io.open(path, "wb")
            if not file then return nil, tostring(problem) end
            return file
        end,
        write = function(file, text)
            local written, problem = file:write(text)
            if not written then return nil, tostring(problem) end
            return true
        end,
        flush = function(file)
            local flushed, problem = file:flush()
            if not flushed then return nil, tostring(problem) end
            return true
        end,
        close = function(file)
            local closed, problem = file:close()
            if not closed then return nil, tostring(problem) end
            return true
        end,
        replace = function(from, to, exclusive)
            if exclusive then
                if not ffi then return nil, "Exclusive publication needs LuaJIT FFI" end
                if ffi.C.link(from, to) ~= 0 then return nil, "Could not link the new save (errno " .. ffi.errno() .. ")" end
                os.remove(from)
                return true
            end
            local renamed, problem = os.rename(from, to)
            if not renamed then return nil, tostring(problem) end
            return true
        end,
        remove = function(path)
            local removed, problem = os.remove(path)
            if not removed then return nil, tostring(problem) end
            return true
        end,
    }
end

local saveFilesProblem
do
    local hasFFI, ffi = pcall(require, "ffi")
    if hasFFI and ffi.os == "Windows" then
        MissionTracker.saveFiles = windowsSaveFiles(ffi)
    elseif package.config:sub(1, 1) == "\\" then
        saveFilesProblem = "safe replacement on Windows needs the LuaJIT FFI"
    else
        MissionTracker.saveFiles = posixSaveFiles(hasFFI and ffi or nil)
    end
end

-- Publishes a complete payload for the tracker or for a player save containing it.
function MissionTracker.writeSaveText(path, payload, exclusive)
    if type(path) ~= "string" or path == "" or path:find("\0", 1, true) then
        return nil, "Cannot write mission save: invalid path"
    end
    if type(payload) ~= "string" then
        return nil, "Cannot write mission save: expected text"
    end
    local files = MissionTracker.saveFiles
    if not files then
        return nil, string.format("Cannot write mission save: %s", saveFilesProblem)
    end

    local temporary = files.temporaryPath(path)
    local handle, problem = files.create(temporary)
    if not handle then
        return nil, string.format("Cannot write mission save: creating %s: %s", temporary, problem)
    end
    local step, target = "writing", temporary
    local done
    done, problem = files.write(handle, payload)
    if done then
        step = "flushing"
        done, problem = files.flush(handle)
    end
    local closed, closeProblem = files.close(handle)
    if done and not closed then
        step, done, problem = "closing", nil, closeProblem
    end
    if done then
        step, target = "replacing", path
        done, problem = files.replace(temporary, path, exclusive)
    end
    if not done then
        local diagnostic = string.format("Cannot write mission save: %s %s: %s", step, target, problem)
        local removed, removeProblem = files.remove(temporary)
        if not removed then
            diagnostic = string.format("%s. The temporary file %s was left: %s", diagnostic, temporary, removeProblem)
        end
        return nil, diagnostic
    end
    return true
end

function MissionTracker:writeSave(path)
    return MissionTracker.writeSaveText(path, self:serialize())
end

function MissionTracker.readSaveText(path)
    if type(path) ~= "string" or path == "" or path:find("\0", 1, true) then
        return nil, "Cannot read mission save: invalid path"
    end
    local file, problem, code = io.open(path, "rb")
    if not file then
        return nil, string.format("Cannot read mission save: %s", tostring(problem)), code == 2
    end
    local text, readProblem = file:read("*a")
    file:close()
    if not text then
        return nil, string.format("Cannot read mission save: %s", tostring(readProblem))
    end
    return text
end

function MissionTracker:readSave(path)
    local text, problem = MissionTracker.readSaveText(path)
    if not text then return nil, problem end
    return self:restore(text)
end
