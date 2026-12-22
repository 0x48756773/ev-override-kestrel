PilotSave = {
    filename = "ev-override.pilot", lastFilename = "last-pilot", defaultName = "Rick Hardslab",
    nameLimit = 31, shipNameLimit = 20, unknownDate = "0000-00-00",
}

local signature = "EVO-PILOT 6"
local idMin, idMax = -32768, 32767
local countersMax = 0x7fffffff
local recordLimit = 0x7fffffff
local fields = {
    { key = "shipId", name = "ship", minimum = idMin, maximum = idMax },
    { key = "systemId", name = "system", minimum = idMin, maximum = idMax },
    { key = "portId", name = "port", minimum = idMin, maximum = idMax },
    { key = "credits", name = "credits", minimum = 0, maximum = CommodityTrade.maxCredits },
    { key = "fuel", name = "fuel", minimum = 0, maximum = countersMax },
    { key = "days", name = "day", minimum = 0, maximum = countersMax },
    { key = "shields", name = "shields", minimum = 0, maximum = countersMax },
    { key = "armor", name = "armor", minimum = 0, maximum = countersMax },
}

local function inRange(value, low, high)
    return type(value) == "number" and value >= low and value <= high and value % 1 == 0
end

local function parseInteger(text, low, high)
    if not text or #text > 11 or not (text == "0" or text:match("^%-?[1-9]%d*$")) then return end
    local value = tonumber(text)
    if inRange(value, low, high) then return value end
end

function PilotSave.validateName(name)
    if type(name) ~= "string" or not name:find("[!-~]") then return nil, "Enter a pilot name." end
    if #name > PilotSave.nameLimit then return nil, "Use up to 31 characters." end
    if name:find("[^ -~]") then return nil, "Use printable ASCII characters." end
    if name:sub(1, 1) == " " or name:sub(-1) == " " then return nil, "Remove spaces at either end." end
    return true
end

function PilotSave.validShipName(name)
    return type(name) == "string" and #name <= PilotSave.shipNameLimit and not name:find("[^ -~]")
end

function PilotSave.fileName(name)
    local valid, problem = PilotSave.validateName(name)
    if not valid then return nil, problem end
    return "pilot-" .. name:lower():gsub("[^a-z0-9_-]", function(char)
        return string.format("~%02x", char:byte())
    end) .. ".pilot"
end

local function validDate(date)
    return date == PilotSave.unknownDate or PilotCalendar.parse(date) ~= nil
end

function PilotSave.creationDate(offset, calendar)
    local date = calendar or os.date("*t")
    local year = date.year + offset
    return string.format("%04d-%02d-%02d", year, date.month, math.min(date.day, PilotCalendar.daysInMonth(year, date.month)))
end

-- CRC-32 of the bytes after the version line.
local function checksum(text)
    local crc = -1
    for index = 1, #text do
        crc = bit.bxor(crc, text:byte(index))
        for _ = 1, 8 do
            local polynomial = bit.band(crc, 1) ~= 0 and 0xedb88320 or 0
            crc = bit.bxor(bit.rshift(crc, 1), polynomial)
        end
    end
    return bit.tohex(bit.bnot(crc))
end

function PilotSave.directory(files)
    -- WP6.5: the macOS app names its own folder; the engine's there is Application Support/Kestrel.
    local home = os.getenv("EVO_DATA_HOME")
    if home and home ~= "" then return Kestrel.Sandbox.DirectoryReference.usingPath(home):directory("Saves") end
    local directory = files.savesDirectory
    -- Kestrel has no Windows or Linux user root yet. Its empty root produces "/Saves".
    if directory.path == "/Saves" then
        directory = Kestrel.Sandbox.DirectoryReference.usingPath("."):directory("Saves")
    end
    return directory
end

-- catalog is the OutfitRules catalog. A new pilot starts with the ship's stock loadout.
function PilotSave.new(ship, systemId, missions, catalog, name, strict, created)
    local outfits = OutfitRules.stockLoadout(catalog, ship)
    local stats = OutfitRules.shipStats(catalog, ship, outfits)
    return {
        name = name or PilotSave.defaultName, strict = strict or false, dead = false,
        created = created or PilotSave.unknownDate, kills = 0, escorts = {}, escortHolds = 0, killedPersons = {},
        tribute = {},
        personGrudges = {}, -- PowerPC 0x10054B44: a new pilot starts with no grudges.
        shipId = ship.id, systemId = systemId, portId = false, explored = { [systemId] = true },
        -- Original application CODE 8 (Init), 0x17aa stores 10000 in the new pilot's cash field.
        credits = 10000, days = 0, fuel = stats.Fuel, shields = stats.Shield, armor = stats.Armor,
        cargo = {}, activePriceEvents = {}, outfits = outfits, legal = {},
        tracker = assert(MissionTracker.new(missions)), missionTons = 0,
        -- WP6.4d: the plug-ins loaded when the pilot was made (a port addition).
        plugins = PilotSave.loadedPlugins(),
    }
end

function PilotSave.loadedPlugins()
    local list = {}
    for i, name in ipairs(PluginLoader and PluginLoader.loaded or {}) do list[i] = name end
    return list
end

-- WP6.4d: whether the pilot's plug-in set differs from the loaded one; with the two lists if so.
function PilotSave.pluginMismatch(pilot, loaded)
    local made = pilot.plugins or {}
    loaded = loaded or PilotSave.loadedPlugins()
    if table.concat(made, "\n") == table.concat(loaded, "\n") then return false end
    return true, made, loaded
end

local hiredFuelFields = { "dailyFee", "fuel" }
local escortFields = {
    hired = { "dailyFee" },
    mission = { "instanceId" },
    captured = { "shields", "armor", "fuel" },
}

local function validEscort(id, escort, tracker)
    if not inRange(id, 1, countersMax) or type(escort) ~= "table" then return false end
    local keys = escortFields[escort.kind]
    if not keys or not inRange(escort.shipId, idMin, idMax) then return false end
    for _, key in ipairs(keys) do
        if not inRange(escort[key], key == "instanceId" and 1 or 0, countersMax) then return false end
    end
    if escort.kind == "hired" and escort.fuel ~= nil and not inRange(escort.fuel, 0, countersMax) then return false end
    return escort.kind ~= "mission" or tracker:status(escort.instanceId) == "active"
end

local function escortHold(escorts, tracker, loadShip)
    local capacity = 0
    for id, escort in pairs(escorts) do
        if not validEscort(id, escort, tracker) then return nil, "Invalid escort" end
        local ship = loadShip(escort.shipId)
        if not ship then return nil, "Unknown escort ship" end
        local stats = ship.fields
        if escort.kind == "captured" and
           (escort.shields > stats.Shield or escort.armor > stats.Armor or escort.fuel > stats.Fuel) then
            return nil, "Captured escort exceeds ship capacity"
        end
        if escort.kind == "hired" and escort.fuel ~= nil and escort.fuel > stats.Fuel then
            return nil, "Hired escort exceeds fuel capacity"
        end
        capacity = capacity + math.abs(stats.Holds)
    end
    return capacity
end

-- Refresh after adding or removing escorts. Publish capacity only once the whole roster is valid.
function PilotSave.refreshEscortHold(pilot, loadShip)
    local capacity, problem = escortHold(pilot.escorts, pilot.tracker, loadShip)
    if not capacity then return nil, problem end
    pilot.escortHolds = capacity
    return capacity
end

function PilotSave.removeMissionEscorts(pilot, instanceId, loadShip)
    local owners = type(instanceId) == "table" and instanceId or { [instanceId] = true }
    local remaining = {}
    for id, escort in pairs(pilot.escorts) do
        if escort.kind ~= "mission" or not owners[escort.instanceId] then remaining[id] = escort end
    end
    local capacity, problem = escortHold(remaining, pilot.tracker, loadShip)
    if not capacity then return nil, problem end
    pilot.escorts, pilot.escortHolds = remaining, capacity
    return capacity
end

local bibleKinds = { ship = true, outfit = true, weapon = true }

function PilotSave.encode(pilot)
    local named, problem = PilotSave.validateName(pilot.name)
    if not named then return nil, problem end
    if type(pilot.strict) ~= "boolean" or type(pilot.dead) ~= "boolean" or (pilot.dead and not pilot.strict) then
        return nil, "Invalid Strict Play or death flag"
    end
    if not validDate(pilot.created) then return nil, "Invalid pilot creation date" end
    if not inRange(pilot.kills, 0, countersMax) then return nil, "Invalid pilot kills" end
    local lines = {
        "name " .. pilot.name, pilot.strict and "strict 1" or "strict 0", pilot.dead and "dead 1" or "dead 0",
        "created " .. pilot.created, string.format("kills %d", pilot.kills),
    }
    if pilot.customShipName ~= nil then
        if not PilotSave.validShipName(pilot.customShipName) then return nil, "Invalid ship name" end
        lines[#lines + 1] = "ship-name " .. pilot.customShipName
    end
    for _, field in ipairs(fields) do
        local value = pilot[field.key]
        if field.key == "portId" and not value then value = -1 end
        if not inRange(value, field.minimum, field.maximum) then
            return nil, "Invalid pilot " .. field.name
        end
        lines[#lines + 1] = string.format("%s %d", field.name, value)
    end
    local systems = {}
    for id, explored in pairs(pilot.explored) do
        if explored ~= true or not inRange(id, idMin, idMax) then return nil, "Invalid explored system" end
        systems[#systems + 1] = id
    end
    if not pilot.explored[pilot.systemId] then return nil, "The current system has not been explored" end
    table.sort(systems)
    lines[#lines + 1] = "explored " .. table.concat(systems, " ")
    local cargo, special = {}, {}
    for commodity, tons in pairs(pilot.cargo) do
        if not (inRange(commodity, 1, CommodityTrade.count) or SpecialGoods.isId(commodity))
            or not inRange(tons, 0, countersMax) then
            return nil, "Invalid commodity cargo"
        end
        if commodity > CommodityTrade.count and tons > 0 then special[#special + 1] = commodity end
    end
    for commodity = 1, CommodityTrade.count do cargo[commodity] = pilot.cargo[commodity] or 0 end
    lines[#lines + 1] = "cargo " .. table.concat(cargo, " ")
    table.sort(special)
    for _, id in ipairs(special) do lines[#lines + 1] = string.format("junk %d %d", id, pilot.cargo[id]) end
    local eventIds = {}
    for id, occurrence in pairs(pilot.activePriceEvents) do
        local earliest = occurrence.stellarId == CommodityTrade.newsTarget and 1 or pilot.days + 1
        if not inRange(id, idMin, idMax) or not inRange(occurrence.stellarId, 0, idMax)
           or not inRange(occurrence.endDay, earliest, countersMax) then
            return nil, "Invalid active price event"
        end
        eventIds[#eventIds + 1] = id
    end
    table.sort(eventIds)
    for _, id in ipairs(eventIds) do
        local occurrence = pilot.activePriceEvents[id]
        lines[#lines + 1] = string.format("price-event %d %d %d", id, occurrence.stellarId, occurrence.endDay)
    end
    local outfitIds = {}
    for id, count in pairs(pilot.outfits) do
        if not inRange(id, idMin, idMax) or not inRange(count, 1, countersMax) then return nil, "Invalid outfit" end
        outfitIds[#outfitIds + 1] = id
    end
    table.sort(outfitIds)
    for _, id in ipairs(outfitIds) do
        lines[#lines + 1] = string.format("outfit %d %d", id, pilot.outfits[id])
    end
    local legalIds = {}
    for id, record in pairs(pilot.legal or {}) do
        if not inRange(id, idMin, idMax) or not inRange(record, -0x80000000, recordLimit) then
            return nil, "Invalid legal record"
        end
        legalIds[#legalIds + 1] = id
    end
    table.sort(legalIds)
    for _, id in ipairs(legalIds) do
        lines[#lines + 1] = string.format("legal %d %d", id, pilot.legal[id])
    end
    local escortIds, hasHiredFuel = {}, false
    for id, escort in pairs(pilot.escorts) do
        if not validEscort(id, escort, pilot.tracker) then return nil, "Invalid escort" end
        escortIds[#escortIds + 1] = id
    end
    table.sort(escortIds)
    for _, id in ipairs(escortIds) do
        local escort = pilot.escorts[id]
        local words = { "escort", id, escort.kind, escort.shipId }
        local keys = escortFields[escort.kind]
        if escort.kind == "hired" and escort.fuel ~= nil then keys, hasHiredFuel = hiredFuelFields, true end
        for _, key in ipairs(keys) do words[#words + 1] = escort[key] end
        lines[#lines + 1] = table.concat(words, " ")
    end
    local killedIds = {}
    for id, killed in pairs(pilot.killedPersons or {}) do
        if killed ~= true or not inRange(id, idMin, idMax) then return nil, "Invalid killed person" end
        killedIds[#killedIds + 1] = id
    end
    table.sort(killedIds)
    for _, id in ipairs(killedIds) do lines[#lines + 1] = "killed-person " .. id end
    -- WP4.3d: persons holding a grudge against the player (përs flag 0x0001; PowerPC 0x1001A868 saves
    -- the byte only for a person still alive).
    local grudgeIds = {}
    for id, grudge in pairs(pilot.personGrudges or {}) do
        if grudge ~= true or not inRange(id, idMin, idMax) then return nil, "Invalid person grudge" end
        if not (pilot.killedPersons or {})[id] then grudgeIds[#grudgeIds + 1] = id end
    end
    table.sort(grudgeIds)
    for _, id in ipairs(grudgeIds) do lines[#lines + 1] = "grudge-person " .. id end
    local tributeIds = {}
    for id, state in pairs(pilot.tribute or {}) do
        if not inRange(id, 128, idMax) or type(state) ~= "table" or not inRange(state.remaining, 0, idMax)
            or state.days ~= nil and not inRange(state.days, 0, countersMax) then return nil, "Invalid tribute state" end
        tributeIds[#tributeIds + 1] = id
    end
    table.sort(tributeIds)
    for _, id in ipairs(tributeIds) do
        local state = pilot.tribute[id]
        lines[#lines + 1] = string.format("tribute %d %d %d", id, state.remaining, state.days or -1)
    end
    -- WP6.15: the forklift, kept with the pilot as the original keeps weapon slot 63 (0x1001A868).
    if pilot.forklift then lines[#lines + 1] = "forklift" end
    -- WP5.3b: a pilot who used the cargo cheat may hold more than the ship's capacity.
    if pilot.cargoCheat then lines[#lines + 1] = "cargo-cheat" end
    for _, name in ipairs(pilot.plugins or {}) do
        if type(name) ~= "string" or name == "" or name:find("[\r\n]") then return nil, "Invalid plug-in name" end
        lines[#lines + 1] = "plug-in " .. name
    end
    local mapLines
    if next(pilot.mapIntel or {}) then
        local problem
        mapLines, problem = MapIntel.encode(pilot.mapIntel, pilot.days)
        if not mapLines then return nil, problem end
        for _, line in ipairs(mapLines) do lines[#lines + 1] = line end
    end
    -- WP6.24: pilot statistics (pilot_stats.lua), after the map records.
    local statLines, statProblem = {}, nil
    if PilotStats then statLines, statProblem = PilotStats.encode(pilot) end
    if not statLines then return nil, statProblem end
    for _, line in ipairs(statLines) do lines[#lines + 1] = line end
    local discoveries = {}
    for kind, seen in pairs(pilot.bibleSeen or {}) do
        if not bibleKinds[kind] or type(seen) ~= "table" then return nil, "Invalid reference discovery" end
        for id, known in pairs(seen) do
            if not inRange(id, -32768, 32767) or known ~= true then return nil, "Invalid reference discovery" end
            discoveries[#discoveries + 1] = ("bible %s %d"):format(kind, id)
        end
    end
    table.sort(discoveries)
    for _, discovery in ipairs(discoveries) do lines[#lines + 1] = discovery end
    -- WP6.12: the difficulty level, written only when it is not Normal (v20).
    if pilot.difficulty ~= nil then
        if not Difficulty or not Difficulty.valid(pilot.difficulty) or pilot.difficulty == Difficulty.default then
            return nil, "Invalid difficulty"
        end
        lines[#lines + 1] = "difficulty " .. pilot.difficulty
    end
    lines[#lines + 1] = "tracker"
    local trackerText = pilot.tracker:serialize()
    local payload = table.concat(lines, "\n") .. "\n" .. trackerText
    local header = #killedIds == 0 and signature or "EVO-PILOT 7"
    if trackerText:match("^KESTREL%-MISSIONS [45]\n") then header = "EVO-PILOT 8" end
    if pilot.customShipName ~= nil then header = "EVO-PILOT 9" end
    if #special > 0 then header = "EVO-PILOT 10" end
    if #grudgeIds > 0 then header = "EVO-PILOT 11" end
    if #tributeIds > 0 then header = "EVO-PILOT 12" end
    if hasHiredFuel then header = "EVO-PILOT 13" end
    if pilot.forklift then header = "EVO-PILOT 14" end
    if pilot.cargoCheat then header = "EVO-PILOT 15" end
    if #(pilot.plugins or {}) > 0 then header = "EVO-PILOT 16" end
    if mapLines then header = "EVO-PILOT 17" end
    if #statLines > 0 then header = "EVO-PILOT 18" end
    if #discoveries > 0 then header = "EVO-PILOT 19" end
    if pilot.difficulty ~= nil then header = "EVO-PILOT 20" end
    return header .. " " .. checksum(payload) .. "\n" .. payload
end

local function checkedPayload(text)
    if type(text) ~= "string" then return nil, "Invalid pilot text" end
    local version, digest, payload = text:match("^EVO%-PILOT (%d+) ([0-9a-f]+)\n(.*)$")
    if not digest or #digest ~= 8 or (version ~= "10" and version ~= "11" and version ~= "12" and version ~= "13" and version ~= "14" and version ~= "15" and version ~= "16" and version ~= "17" and version ~= "18" and version ~= "19" and version ~= "20" and not version:match("^[1-9]$")) then
        return nil, "Invalid or unsupported pilot header"
    end
    if checksum(payload) ~= digest then return nil, "Pilot checksum mismatch" end
    return tonumber(version), payload
end

-- Versions 1–4 have no identity. The legacy slot has the first default name and an unknown date.
function PilotSave.savedName(text)
    local version, payload = checkedPayload(text)
    if not version then return nil, payload end
    if version < 5 then return PilotSave.defaultName end
    local name = payload:match("^name ([^\n]+)\n")
    if PilotSave.validateName(name) then return name end
    return nil, "Invalid pilot name"
end

-- Versions 2, 3 and 4 add commodities and price events, outfits, and legal records, respectively.
function PilotSave.decode(text, galaxy, loadShip, missions, trade, catalog, legal, missionRules)
    local version, payload = checkedPayload(text)
    if not version then return nil, payload end

    local position = 1
    local function nextLine()
        local finish = payload:find("\n", position, true)
        if not finish then return "" end
        local line = payload:sub(position, finish - 1)
        position = finish + 1
        return line
    end

    local pilot = { explored = {}, cargo = {}, activePriceEvents = {}, outfits = {}, legal = {}, escorts = {}, killedPersons = {},
                    personGrudges = {}, tribute = {},
                    name = PilotSave.defaultName, strict = false, dead = false, created = PilotSave.unknownDate,
                    kills = 0, escortHolds = 0, missionTons = 0 }
    if version >= 5 then
        pilot.name = nextLine():match("^name (.+)$")
        if not PilotSave.validateName(pilot.name) then return nil, "Invalid pilot name" end
        local strict = nextLine():match("^strict ([01])$")
        local dead = nextLine():match("^dead ([01])$")
        if not strict or not dead or (dead == "1" and strict == "0") then return nil, "Invalid Strict Play or death flag" end
        pilot.strict, pilot.dead = strict == "1", dead == "1"
        pilot.created = nextLine():match("^created (.+)$")
        if not validDate(pilot.created) then return nil, "Invalid pilot creation date" end
        pilot.kills = parseInteger(nextLine():match("^kills (.+)$"), 0, countersMax)
        if not pilot.kills then return nil, "Invalid pilot kills" end
    end
    if version >= 9 then
        local start = position
        pilot.customShipName = nextLine():match("^ship%-name (.*)$")
        if pilot.customShipName == nil and version >= 10 then position = start
        elseif not PilotSave.validShipName(pilot.customShipName) then return nil, "Invalid ship name" end
    end
    for _, field in ipairs(fields) do
        local value = parseInteger(nextLine():match("^" .. field.name .. " ([^ ]+)$"), field.minimum, field.maximum)
        if not value then return nil, "Invalid pilot " .. field.name end
        pilot[field.key] = value
    end
    local ship = loadShip(pilot.shipId)
    local system, port = galaxy.systems[pilot.systemId], galaxy.objects[pilot.portId]
    if not ship then return nil, "Unknown pilot ship" end
    if version >= 5 and pilot.portId == -1 then pilot.portId = false end
    if not system or (pilot.portId and (not port or port.fields.System ~= system.id or not Spaceport.canLand(port))) then
        return nil, "Invalid pilot landing location"
    end
    local explored = nextLine():match("^explored ([^ ].*)$")
    if not explored or explored:find("  ", 1, true) or explored:sub(-1) == " " then
        return nil, "Invalid explored systems line"
    end
    local previous = idMin - 1
    for word in explored:gmatch("[^ ]+") do
        local id = parseInteger(word, idMin, idMax)
        if not id or id <= previous or not galaxy.systems[id] then return nil, "Invalid explored system" end
        pilot.explored[id], previous = true, id
    end
    if not pilot.explored[system.id] then return nil, "The current system has not been explored" end
    local line = nextLine()
    if version >= 2 then
        local cargo = line:match("^cargo ([^ ].*)$")
        if not cargo or cargo:find("  ", 1, true) or cargo:sub(-1) == " " then return nil, "Invalid cargo line" end
        local count = 0
        for word in cargo:gmatch("[^ ]+") do
            count = count + 1
            local tons = parseInteger(word, 0, countersMax)
            if not tons then return nil, "Invalid commodity cargo" end
            if tons > 0 then pilot.cargo[count] = tons end
        end
        if count ~= CommodityTrade.count then return nil, "Invalid cargo quantity" end
        line, previous = nextLine(), idMin - 1
        while version >= 10 and line:match("^junk ") do
            local idText, tonsText = line:match("^junk ([^ ]+) ([^ ]+)$")
            local id = parseInteger(idText, 128, 255)
            local tons = parseInteger(tonsText, 1, countersMax)
            if not id or id <= previous or not tons or not trade.special or not trade.special.goods[id] then
                return nil, "Invalid special cargo"
            end
            pilot.cargo[id], previous = tons, id
            line = nextLine()
        end
        previous = idMin - 1
        while line:match("^price%-event ") do
            local eventText, stellarText, endText = line:match("^price%-event ([^ ]+) ([^ ]+) ([^ ]+)$")
            local id = parseInteger(eventText, idMin, idMax)
            local stellarId = parseInteger(stellarText, 0, idMax)
            local endDay = parseInteger(endText, 1, countersMax)
            local event = trade.events[id]
            if not id or id <= previous or not stellarId or not endDay or not event
               or not trade:validOccurrence(event, stellarId, endDay, pilot.days, version >= 6) then
                return nil, "Invalid active price event"
            end
            pilot.activePriceEvents[id], previous = { stellarId = stellarId, endDay = endDay }, id
            line = nextLine()
        end
    end
    local stock = OutfitRules.stockLoadout(catalog, ship)
    if version >= 3 then
        previous = idMin - 1
        while line:match("^outfit ") do
            local idText, countText = line:match("^outfit ([^ ]+) ([^ ]+)$")
            local id, count = parseInteger(idText, idMin, idMax), parseInteger(countText, 1, countersMax)
            local outfit = id and catalog and catalog.outfits[id]
            if not outfit or id <= previous or not count or count > math.max(outfit.fields.Max, stock[id] or 0) then
                return nil, "Invalid outfit"
            end
            pilot.outfits[id], previous = count, id
            line = nextLine()
        end
    else
        pilot.outfits = stock
    end
    previous = idMin - 1
    while version >= 4 and line:match("^legal ") do
        local idText, recordText = line:match("^legal ([^ ]+) ([^ ]+)$")
        local minimum = version >= 5 and -0x80000000 or -recordLimit
        local id, record = parseInteger(idText, idMin, idMax), parseInteger(recordText, minimum, recordLimit)
        if not legal then return nil, "Legal records need the government rules" end
        if not id or id <= previous or not galaxy.systems[id] or not record or record == legal:initialRecord(id) then
            return nil, "Invalid legal record"
        end
        pilot.legal[id], previous = record, id
        line = nextLine()
    end
    local stats = OutfitRules.shipStats(catalog, ship, pilot.outfits)
    if stats.freeMass < 0 then return nil, "Pilot outfits exceed the ship's free mass" end
    -- Versions 1–7 can contain WP4.2's extra five percent of the base shield.
    local legacyShieldLimit = stats.Shield + math.floor(ship.fields.Shield / 20)
    if pilot.fuel > stats.Fuel or pilot.shields > legacyShieldLimit or pilot.armor > stats.Armor then
        return nil, "Pilot fuel, shields or armor exceeds ship capacity"
    end
    pilot.shields = math.min(pilot.shields, stats.Shield)
    previous = 0
    while version >= 5 and line:match("^escort ") do
        local idText, kind, shipText, arguments = line:match("^escort ([^ ]+) ([^ ]+) ([^ ]+) ([^ ].*)$")
        local id, shipId = parseInteger(idText, 1, countersMax), parseInteger(shipText, idMin, idMax)
        local keys = escortFields[kind]
        if version >= 13 and kind == "hired" and arguments:find(" ", 1, true) then keys = hiredFuelFields end
        if not id or id <= previous or not shipId or not keys
           or arguments:find("  ", 1, true) or arguments:sub(-1) == " " then
            return nil, "Invalid escort line"
        end
        local escort, count = { kind = kind, shipId = shipId }, 0
        for word in arguments:gmatch("[^ ]+") do
            count = count + 1
            local key = keys[count]
            local value = parseInteger(word, key == "instanceId" and 1 or 0, countersMax)
            if not key or not value then return nil, "Invalid escort state" end
            escort[key] = value
        end
        if count ~= #keys then return nil, "Incomplete escort state" end
        pilot.escorts[id], previous = escort, id
        line = nextLine()
    end
    previous = idMin - 1
    while version >= 7 and line:match("^killed%-person ") do
        local id = parseInteger(line:match("^killed%-person ([^ ]+)$"), idMin, idMax)
        if not id or id <= previous then return nil, "Invalid killed person line" end
        pilot.killedPersons[id], previous = true, id
        line = nextLine()
    end
    previous = idMin - 1
    while version >= 11 and line:match("^grudge%-person ") do
        local id = parseInteger(line:match("^grudge%-person ([^ ]+)$"), idMin, idMax)
        if not id or id <= previous or pilot.killedPersons[id] then return nil, "Invalid person grudge line" end
        pilot.personGrudges[id], previous = true, id
        line = nextLine()
    end
    previous = 127
    while version >= 12 and line:match("^tribute ") do
        local idText, reserveText, daysText = line:match("^tribute ([^ ]+) ([^ ]+) ([^ ]+)$")
        local id = parseInteger(idText, 128, idMax)
        local reserve, days = parseInteger(reserveText, 0, idMax), parseInteger(daysText, -1, countersMax)
        if not id or id <= previous or not galaxy.objects[id] or not reserve or not days then
            return nil, "Invalid tribute line"
        end
        pilot.tribute[id], previous = { remaining = reserve, days = days >= 0 and days or nil }, id
        line = nextLine()
    end
    if version >= 14 and line == "forklift" then
        pilot.forklift = true
        line = nextLine()
    end
    if version >= 15 and line == "cargo-cheat" then
        pilot.cargoCheat = true
        line = nextLine()
    end
    pilot.plugins = {}
    while version >= 16 and line:match("^plug%-in .") do
        pilot.plugins[#pilot.plugins + 1] = line:sub(9)
        line = nextLine()
    end
    if version >= 17 then
        pilot.mapIntel = {}
        while line:match("^map%-") do
            if not MapIntel.decode(pilot.mapIntel, line, galaxy, pilot.days) then return nil, "Invalid map record" end
            line = nextLine()
        end
    end
    if version >= 18 then
        while line:match("^stats") do
            if not PilotStats.decode(pilot, line) then return nil, "Invalid pilot statistics" end
            line = nextLine()
        end
        if version == 18 and not pilot.stats then return nil, "Missing pilot statistics" end
    end
    while version >= 19 and line:match("^bible ") do
        local kind, id = line:match("^bible (%a+) (-?%d+)$")
        id = tonumber(id)
        if not bibleKinds[kind] or not inRange(id, -32768, 32767) then return nil, "Invalid reference discovery" end
        pilot.bibleSeen = pilot.bibleSeen or {}
        pilot.bibleSeen[kind] = pilot.bibleSeen[kind] or {}
        if pilot.bibleSeen[kind][id] then return nil, "Duplicate reference discovery" end
        pilot.bibleSeen[kind][id] = true
        line = nextLine()
    end
    if version >= 20 then
        local key = line:match("^difficulty (%a+)$")
        if not key or not Difficulty or not Difficulty.valid(key) or key == Difficulty.default then
            return nil, "Invalid difficulty"
        end
        pilot.difficulty = key
        line = nextLine()
    end
    if line ~= "tracker" then return nil, "Missing pilot mission tracker" end
    local tracker = assert(MissionTracker.new(missions))
    local restored, problem = tracker:restore(payload:sub(position))
    if not restored then return nil, problem end
    for _, instance in pairs(tracker.instances) do
        local progress = instance.shipProgress
        if progress and progress.system >= 128 and not galaxy.systems[progress.system] then
            return nil, "Invalid mission encounter system"
        end
    end
    pilot.tracker = tracker
    local hold, escortProblem = PilotSave.refreshEscortHold(pilot, loadShip)
    if not hold then return nil, escortProblem end
    if missionRules then missionRules:refreshCargo(pilot) end
    if not pilot.cargoCheat and CommodityTrade.missionFreeHold(pilot, stats.Holds) < 0 then
        return nil, "Invalid cargo quantity or capacity"
    end
    if version < 8 and missionRules then
        for _, instance in pairs(tracker.instances) do
            local details = instance.details
            local mission = missionRules.missions[instance.mission]
            if details and details.specialShipName == nil and (mission.fields.ShipNameID or -1) >= 128 then
                details.specialShipName = missionRules:rollSpecialShipName(mission, math.random)
                pilot.migratedMissionNames = true
            end
        end
    end
    return pilot
end

function PilotSave.read(directory, filename, decode)
    local text, problem, missing = MissionTracker.readSaveText(directory:file(filename).path)
    if not text then return nil, problem, missing end
    return decode(text)
end

local function ensureDirectory(directory)
    if not directory.exists then
        local created, creationProblem = pcall(function() directory:createDirectory(true) end)
        if not created and not directory.exists then return nil, tostring(creationProblem) end
    end
    return true
end

-- With backup set (the landing save), the file being replaced is kept first (WP6.16). A failed backup
-- doesn't stop the save; its problem is the third result.
function PilotSave.write(directory, filename, pilot, decode, exclusive, backup)
    -- WP6.24: count a balance change made since the last frame (a trade, a purchase) before it is saved,
    -- so a save made in the same frame as the transaction carries its credits earned or spent.
    if PilotStats and pilot.stats then PilotStats.observeCredits(pilot) end
    local text, problem = PilotSave.encode(pilot)
    if not text then return nil, problem end
    local verified, reason = decode(text)
    if not verified then return nil, reason end
    local ready, directoryProblem = ensureDirectory(directory)
    if not ready then return nil, directoryProblem end
    local backupProblem
    if backup then
        local kept, keepProblem = PilotSave.keepBackup(directory, filename)
        if not kept then backupProblem = keepProblem end
    end
    local written, writeProblem = MissionTracker.writeSaveText(directory:file(filename).path, text, exclusive)
    if not written then return nil, writeProblem end
    return true, nil, backupProblem
end

function PilotSave.list(directory)
    local slots = {}
    local contents = directory:contents(false)
    for index = 1, contents.count do
        local file = contents:at(index)
        local filename = file.name
        -- FileReference.name and path come from this directory's enumeration.
        if filename:lower():match("%.pilot$") and not file.is_directory then
            local text, problem = MissionTracker.readSaveText(file.path)
            local name
            if text then name, problem = PilotSave.savedName(text) end
            slots[#slots + 1] = { filename = filename, name = name, problem = problem }
        end
    end
    table.sort(slots, function(a, b) return a.filename < b.filename end)
    return slots
end

function PilotSave.find(slots, name)
    local key, found = name:lower()
    for _, slot in ipairs(slots) do
        if slot.name and slot.name:lower() == key then
            if found then return nil, "More than one save uses that pilot name." end
            found = slot
        end
    end
    return found
end

function PilotSave.lastName(directory)
    local text, problem, missing = MissionTracker.readSaveText(directory:file(PilotSave.lastFilename).path)
    if not text then return nil, not missing and problem or nil end
    local name = text:match("^EVO%-LAST%-PILOT 1\nname ([^\n]+)\n$")
    if PilotSave.validateName(name) then return name end
    return nil, "Invalid Last Pilot record."
end

function PilotSave.remember(directory, name)
    local valid, problem = PilotSave.validateName(name)
    if not valid then return nil, problem end
    return MissionTracker.writeSaveText(directory:file(PilotSave.lastFilename).path, "EVO-LAST-PILOT 1\nname " .. name .. "\n")
end

-- WP6.16: before a landing save replaces a pilot file, the old file is copied to Saves/Backups as
-- "<pilot file>@<yyyymmdd-hhmmss>-<n>.pilot", and only the newest PilotSave.backupLimit copies are kept.
-- The original has no backups; saving stays at landing only, as in the original.
PilotSave.backupLimit = 5

function PilotSave.backupDirectory(directory) return directory:directory("Backups") end

local function backupStem(filename) return (filename:gsub("%.pilot$", "")) end

function PilotSave.backupName(filename, time, count)
    return backupStem(filename) .. "@" .. os.date("%Y%m%d-%H%M%S", time) .. "-" .. tostring(count or 1) .. ".pilot"
end

-- Returns the "yyyymmdd-hhmmss" stamp and count of one of this pilot file's backups, or nil.
function PilotSave.parseBackup(name, filename)
    local stem = backupStem(filename)
    if name:sub(1, #stem + 1) ~= stem .. "@" then return nil end
    local stamp, count = name:sub(#stem + 2):match("^(%d%d%d%d%d%d%d%d%-%d%d%d%d%d%d)%-(%d+)%.pilot$")
    if not stamp then return nil end
    return stamp, tonumber(count)
end

-- "20261215-140312" -> "2026-12-15 14:03:12"
function PilotSave.backupTime(stamp)
    local y, mo, d, h, mi, s = stamp:match("^(%d%d%d%d)(%d%d)(%d%d)%-(%d%d)(%d%d)(%d%d)$")
    if not y then return stamp end
    return string.format("%s-%s-%s %s:%s:%s", y, mo, d, h, mi, s)
end

-- Newest first: { filename, path, stamp, count }.
function PilotSave.backups(directory, filename)
    local folder = PilotSave.backupDirectory(directory)
    local found = {}
    if not folder.exists then return found end
    local contents = folder:contents(false)
    for index = 1, contents.count do
        local file = contents:at(index)
        if not file.is_directory then
            local stamp, count = PilotSave.parseBackup(file.name, filename)
            if stamp then found[#found + 1] = { filename = file.name, path = file.path, stamp = stamp, count = count } end
        end
    end
    table.sort(found, function(a, b)
        if a.stamp ~= b.stamp then return a.stamp > b.stamp end
        return a.count > b.count
    end)
    return found
end

local function exists(path)
    local handle = io.open(path, "rb")
    if handle then handle:close() return true end
    return false
end

-- Copies the current pilot file into the backups and prunes the oldest. A missing file needs no backup.
function PilotSave.keepBackup(directory, filename, time)
    local text, problem, missing = MissionTracker.readSaveText(directory:file(filename).path)
    if not text then
        if missing then return true end
        return nil, problem
    end
    local folder = PilotSave.backupDirectory(directory)
    local ready, directoryProblem = ensureDirectory(folder)
    if not ready then return nil, directoryProblem end
    time = time or os.time()
    -- Pruning frees low counts, so a backup in the same second follows the highest count used.
    local stamp, count = os.date("%Y%m%d-%H%M%S", time), 1
    for _, backup in ipairs(PilotSave.backups(directory, filename)) do
        if backup.stamp == stamp and backup.count >= count then count = backup.count + 1 end
    end
    local path = folder:file(PilotSave.backupName(filename, time, count)).path
    while exists(path) do
        count = count + 1
        path = folder:file(PilotSave.backupName(filename, time, count)).path
    end
    local written, writeProblem = MissionTracker.writeSaveText(path, text)
    if not written then return nil, writeProblem end
    local kept = PilotSave.backups(directory, filename)
    for index = PilotSave.backupLimit + 1, #kept do os.remove(kept[index].path) end
    return true
end

-- Makes a backup the pilot file again. The current file is kept as a backup first, so a restore can be
-- undone from the same list.
function PilotSave.restore(directory, filename, backup, decode, expectedName, time)
    local text, problem = MissionTracker.readSaveText(backup.path)
    if not text then return nil, problem end
    local name = PilotSave.savedName(text)
    if expectedName and (not name or name:lower() ~= expectedName:lower()) then
        return nil, "That backup belongs to another pilot."
    end
    local pilot, reason = decode(text)
    if not pilot then return nil, reason end
    local kept, keepProblem = PilotSave.keepBackup(directory, filename, time)
    if not kept then return nil, keepProblem end
    local written, writeProblem = MissionTracker.writeSaveText(directory:file(filename).path, text)
    if not written then return nil, writeProblem end
    return pilot
end

-- With replace set, a pilot already holding the name is overwritten (the old file is kept as a backup first,
-- WP6.16). Without it, an existing name is refused and the fourth result is true, so the caller can ask.
function PilotSave.create(directory, pilot, decode, replace)
    local filename, problem = PilotSave.fileName(pilot.name)
    if not filename then return nil, problem end
    local existing
    for _, slot in ipairs(PilotSave.list(directory)) do
        if (slot.name and slot.name:lower() == pilot.name:lower()) or slot.filename:lower() == filename then
            existing = slot
            break
        end
    end
    if existing and not replace then return nil, "That pilot name is already in use.", nil, true end
    if existing then filename = existing.filename end
    local written, writeProblem, backupProblem = PilotSave.write(directory, filename, pilot, decode, not existing, existing and true)
    if not written then return nil, "Could not create pilot.", writeProblem end
    return filename, nil, backupProblem
end
