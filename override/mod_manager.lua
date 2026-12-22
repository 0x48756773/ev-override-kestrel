-- WP6.4c: the Mod Manager. A port addition (the original has none): M on the Main Screen lists
-- the plug-ins that come with the game and those in the Mods folder, switches them on and off and sets
-- their load order. Done writes Plug-ins.txt (plugins.lua), which applies on the next start of the game.
-- WP6.4f: plug-ins that interfere with each other can't be on together (ModManager.clash).

ModManager = ModManager or {}
ModManager.pageRows = 12
-- A plug-in with at least this many systems, planets or missions replaces the game's universe.
ModManager.conversionRecords = 50
ModManager.coreTypes = { "sÿst", "spöb", "mïsn" }

local function baseName(path) return path:match("[^/\\]+$") or path end
local function dirName(path) return path:match("^(.*)[/\\][^/\\]+$") or "." end

-- WP6.4e: what plugin_catalog.lua knows about particular plug-ins. An entry's fields, all optional but title:
--   kind         missions, fix, cheat, data (a changed copy of a game data file) or classic (made for the original EV)
--   version      the group it belongs to; only one of a group can be on
--   set          the download it came in; files of one set are meant to be used together
--   needs        the plug-ins that must be on, and earlier in the list; "a|b" is met by either
--   follows      the plug-ins whose story comes first
--   alone        all, or a resource type: no other plug-in, or none with that type, from outside its set
--   note, description
PluginCatalog = PluginCatalog or { entries = {} }
function PluginCatalog.simplify(name)
    -- The bundle adds [folder] to files that share a name (bundle.py).
    return (name:lower():gsub("%.rsr[cx]$", ""):gsub("%s%[[^%]]*%]$", ""):gsub("[^a-z0-9]", ""))
end
function PluginCatalog.key(name, types)
    local total = 0
    for _, ids in pairs(types) do total = total + #ids end
    return PluginCatalog.simplify(name) .. "#" .. total
end

ModManager.archives = { sit = true, sitx = true, sea = true, hqx = true, cpt = true, bin = true, zip = true }

-- A classic resource fork's list of resources, read from its map alone: { [type] = { [id] = { offset, length, name } } },
-- or nil for a damaged file or another format. Then { [type] = { id, ... } }, with an ID as often as the file has it. Most plug-ins are megabytes of pictures, and there are hundreds.
local macRoman = {}
do
    local high = 128
    for character in ("\195\132\195\133\195\135\195\137\195\145\195\150\195\156\195\161\195\160\195\162\195\164\195\163\195\165\195\167\195\169\195\168\195\170\195\171\195\173\195\172\195\174\195\175\195\177\195\179\195\178\195\180\195\182\195\181\195\186\195\185\195\187\195\188\226\128\160\194\176\194\162\194\163\194\167\226\128\162\194\182\195\159\194\174\194\169\226\132\162\194\180\194\168\226\137\160\195\134\195\152\226\136\158\194\177\226\137\164\226\137\165\194\165\194\181\226\136\130\226\136\145\226\136\143\207\128\226\136\171\194\170\194\186\206\169\195\166\195\184\194\191\194\161\194\172\226\136\154\198\146\226\137\136\226\136\134\194\171\194\187\226\128\166\194\160\195\128\195\131\195\149\197\146\197\147\226\128\147\226\128\148\226\128\156\226\128\157\226\128\152\226\128\153\195\183\226\151\138\195\191\197\184\226\129\132\226\130\172\226\128\185\226\128\186\239\172\129\239\172\130\226\128\161\194\183\226\128\154\226\128\158\226\128\176\195\130\195\138\195\129\195\139\195\136\195\141\195\142\195\143\195\140\195\147\195\148\239\163\191\195\146\195\154\195\155\195\153\196\177\203\134\203\156\194\175\203\152\203\153\203\154\194\184\203\157\203\155\203\135"):gmatch("[%z\1-\127\194-\244][\128-\191]*") do macRoman[high], high = character, high + 1 end
end
local function fromMacRoman(text)
    return (text:gsub("[\128-\255]", function(byte) return macRoman[byte:byte()] end))
end
function ModManager.readFork(path)
    local file = path and io.open(path, "rb")
    if not file then return end
    local size = file:seek("end")
    local function read(offset, length)
        if offset < 0 or length < 0 or offset + length > size then return end
        file:seek("set", offset)
        local text = length == 0 and "" or file:read(length)
        return text and #text == length and text or nil
    end
    local function parse()
        local header = read(0, 16)
        if not header then return end
        local function long(text, at)
            local a, b, c, d = text:byte(at + 1, at + 4)
            if d then return ((a * 256 + b) * 256 + c) * 256 + d end
        end
        local function short(text, at)
            local a, b = text:byte(at + 1, at + 2)
            if b then return a * 256 + b end
        end
        local dataAt, mapAt, dataSize, mapSize = long(header, 0), long(header, 4), long(header, 8), long(header, 12)
        if dataAt < 16 or mapSize < 30 or dataAt + dataSize > size then return end
        local map = read(mapAt, mapSize)
        if not map then return end
        local typesAt, namesAt = short(map, 24), short(map, 26)
        local count = short(map, typesAt)
        if not count then return end
        count = (count + 1) % 65536
        local fork, types = {}, {}
        for t = 0, count - 1 do
            local at = typesAt + 2 + t * 8
            local code, records, listAt = map:sub(at + 1, at + 4), short(map, at + 4), short(map, at + 6)
            if not listAt then return end
            code = fromMacRoman(code)
            local list = fork[code] or {}
            fork[code], types[code] = list, types[code] or {}
            for r = 0, records do
                local entry = typesAt + listAt + r * 12
                local id, nameAt, place = short(map, entry), short(map, entry + 2), long(map, entry + 4)
                if not place then return end
                if id >= 32768 then id = id - 65536 end
                local offset = dataAt + place % 16777216
                local lengthText = read(offset, 4)
                local length = lengthText and long(lengthText, 0)
                if not length or offset + 4 + length > dataAt + dataSize then return end
                local name
                if nameAt ~= 65535 then
                    local letters = map:byte(namesAt + nameAt + 1)
                    name = letters and letters > 0 and fromMacRoman(map:sub(namesAt + nameAt + 2, namesAt + nameAt + 1 + letters)) or nil
                end
                table.insert(types[code], id)
                list[id] = list[id] or { offset = offset + 4, length = length, name = name }
            end
        end
        return fork, types
    end
    local fork, types = parse()
    file:close()
    return fork, types
end

-- { [type] = { id, ... } } for a plug-in file, read without loading it into the game. The engine reads what readFork
-- doesn't: other formats, and damaged files, which it refuses.
function ModManager.readTypes(path)
    local _, found = ModManager.readFork(path)
    if found then return found end
    local types = {}
    local ok = pcall(function()
        local directory = Kestrel.Sandbox.DirectoryReference.usingPath(dirName(path))
        local file = directory:file(baseName(path)):openResourceFile()
        if not file then return end
        local list = file.resourceTypes
        for i = 1, list.count do
            local descriptor = list:at(i)
            local ids = {}
            local resources = descriptor:matchingResources()
            for j = 1, resources.count do ids[#ids + 1] = resources:at(j).id end
            types[descriptor.type] = ids
        end
    end)
    return ok and types or {}
end

function ModManager.title(entry)
    if not entry.info.title then return (entry.name:gsub("%.[^.]+$", "")) end
    -- Two that share a name and a size share a catalogue entry too: the folder the bundle added tells them apart.
    local folder = entry.name:match("%[([^%]]+)%]%.[^.]+$")
    if folder and not entry.info.title:find(folder, 1, true) then return entry.info.title .. " (" .. folder .. ")" end
    return entry.info.title
end

-- mods: { { name, path } } of every plug-in, a later one replacing an earlier one of the same name; listed:
-- Plug-ins.txt's names in order. archives: names of files in the folder that still need converting.
-- entries is every plug-in by title, with those that can't be used last; order is the switched-on ones in load order;
-- shown is what the filter and the search leave, and selected a place in it.
function ModManager.model(mods, listed, readTypes, archives)
    readTypes = readTypes or ModManager.readTypes
    local byName, entries, blocked = {}, {}, {}
    for _, mod in ipairs(mods) do byName[mod.name] = mod end
    for name, mod in pairs(byName) do
        local entry = { name = name, path = mod.path, enabled = false, types = readTypes(mod.path) }
        entry.key = PluginCatalog.key(entry.name, entry.types)
        entry.info = PluginCatalog.entries[entry.key] or {}
        if next(entry.types) == nil then entry.blocked = "empty or damaged"
        elseif entry.info.kind == "classic" then entry.blocked = "made for the original EV" end
        local list = entry.blocked and blocked or entries
        list[#list + 1] = entry
        byName[name] = entry
    end
    local function before(a, b)
        -- By the first letter or digit: many names start with bullets, which set the load order on the Mac.
        local first, second = ModManager.title(a):lower(), ModManager.title(b):lower()
        first, second = first:match("%w.*") or first, second:match("%w.*") or second
        if first == second then return a.name < b.name end
        return first < second
    end
    table.sort(entries, before)
    table.sort(blocked, before)
    for _, entry in ipairs(blocked) do entries[#entries + 1] = entry end
    for _, name in ipairs(archives or {}) do
        entries[#entries + 1] = { name = name, enabled = false, types = {}, info = {}, blocked = "an archive: convert it to .rsrc first" }
    end
    local model = { entries = entries, byKey = {}, order = {}, filter = "all", query = "", page = 1, refused = {} }
    for _, entry in ipairs(entries) do
        if entry.key and not entry.blocked then model.byKey[entry.key] = model.byKey[entry.key] or entry end
    end
    -- The list may be older than the clash rules, or written by hand: the earlier of two plug-ins that clash stays on.
    for _, name in ipairs(listed) do
        local entry = byName[name]
        if entry and entry.key and not entry.blocked and not entry.enabled then
            local other, reason
            for _, on in ipairs(model.order) do
                reason = ModManager.clash(entry, on)
                if reason then other = on break end
            end
            if other then
                model.refused[#model.refused + 1] = { entry = entry, other = other, reason = reason }
            else
                entry.enabled = true
                model.order[#model.order + 1] = entry
            end
        end
    end
    if #model.refused > 0 then
        local first = model.refused[1]
        model.notice = "Switched off: " .. ModManager.refusalText(first.entry, first.entry, first.other, first.reason)
    end
    ModManager.show(model)
    return model
end

-- The filters, by ModManager.kind. "on" shows the load order.
ModManager.filters = { "all", "on", "missions", "ships", "outfits", "replaces the universe", "changes game data", "graphics",
    "sounds", "fix", "cheat" }
ModManager.filterNames = { all = "all", on = "switched on", fix = "fixes", cheat = "cheats" }

-- Works out model.shown, keeping the selected plug-in selected if it is still there.
function ModManager.show(model, keep)
    keep = keep or model.shown and model.shown[model.selected]
    local words = {}
    for word in model.query:lower():gmatch("%S+") do words[#words + 1] = word end
    model.shown, model.selected = {}, nil
    for _, entry in ipairs(model.filter == "on" and model.order or model.entries) do
        local kind = ModManager.kind(entry)
        local wanted = model.filter == "all" or model.filter == "on" or kind == model.filter
        if wanted and #words > 0 then
            entry.searchText = entry.searchText
                or (ModManager.title(entry) .. " " .. entry.name .. " " .. kind .. " " .. (entry.info.description or "")):lower()
            for _, word in ipairs(words) do wanted = wanted and entry.searchText:find(word, 1, true) end
        end
        if wanted then
            model.shown[#model.shown + 1] = entry
            if entry == keep then model.selected = #model.shown end
        end
    end
    model.selected = model.selected or #model.shown > 0 and 1 or nil
    model.page = model.selected and math.floor((model.selected - 1) / ModManager.pageRows) + 1 or 1
end

function ModManager.fromFiles(files, directory)
    -- The game's own come first, so a file in the Mods folder replaces one of the same name.
    local mods = {}
    for name, path in pairs(PluginLoader.bundled(files)) do mods[#mods + 1] = { name = name, path = path } end
    local all = files.allMods()
    for i = 1, all.count do
        local mod = all:at(i)
        if not mod.isScenario and not PluginLoader.isBundled(files, mod.path) then mods[#mods + 1] = { name = baseName(mod.path), path = mod.path } end
    end
    -- allMods reads the game's own Mods folder and the player's.
    local archives = {}
    for _, folder in ipairs({ "gameModsDirectory", "modsDirectory" }) do
        pcall(function()
            local contents = files[folder]:contents(false)
            for i = 1, contents.count do
                local name = baseName(contents:at(i).path)
                if ModManager.archives[(name:match("%.([^.]+)$") or ""):lower()] then archives[#archives + 1] = name end
            end
        end)
    end
    table.sort(archives)
    return ModManager.model(mods, PluginLoader.listed(directory), nil, archives)
end

ModManager.contents = { { "shïp", "ship" }, { "oütf", "outfit" }, { "wëap", "weapon" }, { "sÿst", "system" }, { "spöb", "planet" },
    { "gövt", "government" }, { "mïsn", "mission" }, { "përs", "character" }, { "PICT", "picture" }, { "snd ", "sound" } }

-- "Includes 2 ships, 1 outfit." or nil.
function ModManager.includes(entry)
    local parts = {}
    for _, content in ipairs(ModManager.contents) do
        local count = #(entry.types[content[1]] or {})
        if count > 0 then parts[#parts + 1] = ("%d %s%s"):format(count, content[2], count == 1 and "" or "s") end
    end
    return #parts > 0 and "Includes " .. table.concat(parts, ", ") .. "." or nil
end

ModManager.kinds = { missions = "missions", fix = "fix", cheat = "cheat", data = "changed game data" }

-- What sort of plug-in it is, from the catalogue or else from what is in it.
function ModManager.kind(entry)
    if entry.blocked then return entry.blocked end
    if ModManager.kinds[entry.info.kind] then return ModManager.kinds[entry.info.kind] end
    local function count(code) return #(entry.types[code] or {}) end
    local function has(code) return count(code) > 0 end
    if ModManager.isConversion(entry) and (has("sÿst") or has("spöb")) then return "replaces the universe" end
    -- Whichever it has most of; the earlier one wins a tie.
    local most, best = 0, nil
    for _, choice in ipairs({ { "missions", count("mïsn") }, { "ships", count("shïp") },
                              { "outfits", math.max(count("oütf"), count("wëap")) },
                              { "changes game data", math.max(count("sÿst"), count("spöb"), count("gövt")) } }) do
        if choice[2] > most then best, most = choice[1], choice[2] end
    end
    if best then return best end
    for _, code in ipairs({ "sÿst", "spöb", "përs", "gövt", "düde", "flët", "jünk", "öops", "dëqt" }) do
        if has(code) then return "changes game data" end
    end
    if has("spïn") or has("PICT") or has("cicn") then return "graphics" end
    if has("snd ") then return "sounds" end
    return "other changes"
end

-- "shïp 1, wëap 3", largest first.
function ModManager.summary(entry)
    local parts = {}
    for code, ids in pairs(entry.types) do parts[#parts + 1] = { code = code, count = #ids } end
    table.sort(parts, function(a, b) if a.count ~= b.count then return a.count > b.count end return a.code < b.code end)
    local text = {}
    for i = 1, math.min(#parts, 4) do text[i] = parts[i].code .. " " .. parts[i].count end
    if #parts > 4 then text[#text + 1] = "..." end
    return #text > 0 and table.concat(text, ", ") or "no resources read"
end

function ModManager.isConversion(entry)
    if entry.info.kind == "missions" then return false end
    for _, code in ipairs(ModManager.coreTypes) do
        if #(entry.types[code] or {}) >= ModManager.conversionRecords then return true end
    end
    return false
end

local function contains(list, value)
    for _, item in ipairs(list or {}) do
        for choice in item:gmatch("[^|]+") do if choice == value then return true end end
    end
    return false
end

-- The choice of a need that is in the list, or nil.
local function met(need, place)
    for choice in need:gmatch("[^|]+") do if place[choice] then return choice end end
end

-- Whether a needs b, itself or through what it needs.
local function builds(a, b, seen)
    seen = seen or {}
    if not a or seen[a] then return false end
    seen[a] = true
    local info = PluginCatalog.entries[a]
    for _, field in ipairs({ "needs", "follows" }) do
        for _, need in ipairs(info and info[field] or {}) do
            for choice in need:gmatch("[^|]+") do
                if choice == b or builds(choice, b, seen) then return true end
            end
        end
    end
    return false
end

-- Whether two plug-ins may change the same things: one builds on the other, or a third needs both.
local pairsNeeded
function ModManager.together(a, b)
    if not a.key or not b.key then return false end
    if builds(a.key, b.key) or builds(b.key, a.key) then return true end
    if not pairsNeeded then
        pairsNeeded = {}
        for _, info in pairs(PluginCatalog.entries) do
            for i, first in ipairs(info.needs or {}) do
                for j, second in ipairs(info.needs) do
                    if i ~= j then
                        for one in first:gmatch("[^|]+") do
                            for two in second:gmatch("[^|]+") do pairsNeeded[one .. "/" .. two] = true end
                        end
                    end
                end
            end
        end
    end
    return pairsNeeded[a.key .. "/" .. b.key] == true
end

-- Whether two plug-ins are meant to be used together: from one download, or one builds on the other.
function ModManager.belong(a, b)
    return a.info.set ~= nil and a.info.set == b.info.set or ModManager.together(a, b)
end

-- What the game reads from a plug-in, with a word for one of it. Two plug-ins with their own version of any of these
-- interfere: the later one would undo part of the earlier one. Icons, version numbers and editor templates don't count.
ModManager.gameTypes = { { "shïp", "ship" }, { "oütf", "outfit" }, { "wëap", "weapon" }, { "sÿst", "system" }, { "spöb", "planet" },
    { "mïsn", "mission" }, { "gövt", "government" }, { "përs", "character" }, { "düde", "ship group" }, { "flët", "fleet" },
    { "jünk", "cargo type" }, { "öops", "disaster" }, { "nëbu", "nebula" }, { "crön", "event" }, { "röid", "asteroid" },
    { "bööm", "explosion" }, { "spïn", "sprite" }, { "PICT", "picture" }, { "sïmg", "picture" }, { "cicn", "icon" },
    { "snd ", "sound" }, { "dësc", "description" }, { "STR#", "text list" }, { "DLOG", "dialog" }, { "DITL", "dialog" },
    { "yëä®", "intro picture" }, { "ïntf", "status bar" }, { "MENU", "menu" } }
ModManager.recordTypes = 16 -- The first ones are the game's own records; the rest are artwork, sounds and text.

-- { word, count, id, name } for the first type that both plug-ins define differently, and how many, or nil.
function ModManager.overlap(a, b)
    local forkA, forkB, fileA, fileB
    local result
    local function data(file, record)
        file:seek("set", record.offset)
        return record.length == 0 and "" or file:read(record.length)
    end
    for _, kind in ipairs(ModManager.gameTypes) do
        local code = kind[1]
        if a.types[code] and b.types[code] then
            local other, count, first = {}, 0, nil
            for _, id in ipairs(b.types[code]) do other[id] = true end
            for _, id in ipairs(a.types[code]) do
                if other[id] then
                    other[id] = nil
                    if forkA == nil then
                        forkA, forkB = ModManager.readFork(a.path) or false, ModManager.readFork(b.path) or false
                        fileA, fileB = forkA and io.open(a.path, "rb"), forkB and io.open(b.path, "rb")
                    end
                    -- Two copies of the same thing do no harm. What can't be compared counts as different.
                    local one, two = forkA and forkA[code] and forkA[code][id], forkB and forkB[code] and forkB[code][id]
                    if not (one and two and fileA and fileB and one.length == two.length and data(fileA, one) == data(fileB, two)) then
                        count = count + 1
                        first = first or { id = id, name = one and one.name or two and two.name }
                    end
                end
            end
            if count > 0 then
                result = { word = kind[2], count = count, id = first.id, name = first.name }
                break
            end
        end
    end
    if fileA then fileA:close() end
    if fileB then fileB:close() end
    return result
end

local function changesRecords(entry)
    for i = 1, ModManager.recordTypes do
        if #(entry.types[ModManager.gameTypes[i][1]] or {}) > 0 then return true end
    end
    return false
end

local function rule(a, b)
    if a.info.version and a.info.version == b.info.version then return "only one version of " .. a.info.version .. " can be on" end
    if not ModManager.belong(a, b) then
        for _, pair in ipairs({ { a, b }, { b, a } }) do
            local one, other = pair[1], pair[2]
            local alone = one.info.alone
            if alone == "all" then return ModManager.title(one) .. " is to be used alone" end
            if alone and #(other.types[alone] or {}) > 0 then
                return ModManager.title(one) .. (alone == "mïsn" and " can't be used with other mission plug-ins"
                    or alone == "oütf" and " can't be used with other outfit plug-ins" or " is to be used alone")
            end
            -- Artwork, sounds and text on their own still suit another universe.
            if ModManager.isConversion(one) and changesRecords(other) then
                return ModManager.title(one) .. (ModManager.kind(one) == "missions" and " replaces most missions" or " replaces the universe")
            end
        end
    end
    if ModManager.together(a, b) then return end
    local overlap = ModManager.overlap(a, b)
    if overlap then
        local name = overlap.name and overlap.name:match("^%s*(.-)%s*$")
        if name == "" or name and #name > 40 then name = nil end
        if overlap.count == 1 then return "both change " .. (name and "the " or "") .. overlap.word .. " " .. (name or overlap.id) end
        return ("both change %d %ss"):format(overlap.count, overlap.word) .. (name and ", such as " .. name or "")
    end
end

-- Why two plug-ins can't both be on, or nil. The answer is kept: comparing them reads both files.
local answers = setmetatable({}, { __mode = "k" })
function ModManager.clash(a, b)
    answers[a] = answers[a] or setmetatable({}, { __mode = "k" })
    if answers[a][b] == nil then
        local reason = rule(a, b) or false
        answers[b] = answers[b] or setmetatable({}, { __mode = "k" })
        answers[a][b], answers[b][a] = reason, reason
    end
    return answers[a][b] or nil
end

local function title(key)
    return (key:gsub("[^|]+", function(choice)
        return PluginCatalog.entries[choice] and PluginCatalog.entries[choice].title or choice
    end):gsub("|", " or "))
end

function ModManager.refusalText(entry, part, other, reason)
    local text = ModManager.title(entry)
    if part ~= entry then text = text .. " needs " .. ModManager.title(part) .. ", which" end
    return text .. " can't be used with " .. ModManager.title(other) .. ": " .. reason .. "."
end

-- What switching a plug-in on takes: the plug-ins to add, those it needs first, or nil and why it can't be on.
function ModManager.plan(model, entry)
    if entry.blocked then return nil, ModManager.title(entry) .. " can't be switched on: " .. entry.blocked .. "." end
    local adding, seen = {}, {}
    local function clashes(part)
        for _, list in ipairs({ model.order, adding }) do
            for _, other in ipairs(list) do
                local reason = other ~= part and ModManager.clash(part, other)
                if reason then return other, reason end
            end
        end
    end
    local function add(part)
        if part.enabled or seen[part] then return true end
        seen[part] = true
        for _, need in ipairs(part.info.needs or {}) do
            local have, choice, any
            for key in need:gmatch("[^|]+") do
                local candidate = model.byKey[key]
                if candidate then
                    if candidate.enabled or seen[candidate] then have = true end
                    any = any or candidate
                    if not choice and not clashes(candidate) then choice = candidate end
                end
            end
            -- One that isn't there at all is a warning, not a refusal: it may be there under another name.
            if not have and any then
                local fine, why = add(choice or any)
                if not fine then return nil, why end
            end
        end
        local other, reason = clashes(part)
        if other then return nil, ModManager.refusalText(entry, part, other, reason) end
        adding[#adding + 1] = part
        return true
    end
    local fine, why = add(entry)
    if fine then return adding end
    return nil, why
end

-- Warnings for the switched-on set: a plug-in it needs is missing or loads later.
function ModManager.warnings(model)
    local warnings, place = {}, {}
    for index, entry in ipairs(model.order) do place[entry.key] = place[entry.key] or index end
    for index, entry in ipairs(model.order) do
        for _, need in ipairs(entry.info.needs or {}) do
            local key = met(need, place)
            if not key then
                warnings[#warnings + 1] = ModManager.title(entry) .. " needs " .. title(need) .. "."
            elseif place[key] > index and not builds(key, entry.key) then
                warnings[#warnings + 1] = ModManager.title(entry) .. " must come after " .. title(key) .. "."
            end
        end
        for _, key in ipairs(entry.info.follows or {}) do
            if not place[key] then
                warnings[#warnings + 1] = ModManager.title(entry) .. " needs " .. title(key) .. ", or a pilot who has finished it."
            end
        end
    end
    return warnings
end

local function listTitles(list)
    local names = {}
    for i = 1, math.min(#list, 3) do names[i] = ModManager.title(list[i]) end
    return table.concat(names, ", ") .. (#list > 3 and (" and %d more"):format(#list - 3) or "")
end

function ModManager.switchOn(model, entry)
    local adding, why = ModManager.plan(model, entry)
    if not adding then
        model.notice = why
        return false
    end
    local others = {}
    for _, part in ipairs(adding) do
        part.enabled = true
        model.order[#model.order + 1] = part
        if part ~= entry then others[#others + 1] = part end
    end
    if #others > 0 then model.notice = "Also switched on, because it is needed: " .. listTitles(others) .. "." end
    return true
end

-- Switches a plug-in off, with those that can't do without it.
function ModManager.switchOff(model, entry)
    local others = {}
    entry.enabled = false
    local changed = true
    while changed do
        changed = false
        for _, part in ipairs(model.order) do
            for _, need in ipairs(part.enabled and part.info.needs or {}) do
                local have, was = false, false
                for key in need:gmatch("[^|]+") do
                    local other = model.byKey[key]
                    have = have or other and other.enabled
                    was = was or other == entry or contains({ need }, entry.key)
                    for _, gone in ipairs(others) do was = was or other == gone end
                end
                if was and not have and part.enabled then
                    part.enabled, changed = false, true
                    others[#others + 1] = part
                end
            end
        end
    end
    local order = {}
    for _, part in ipairs(model.order) do if part.enabled then order[#order + 1] = part end end
    model.order = order
    if #others > 0 then model.notice = "Also switched off, because it needs this one: " .. listTitles(others) .. "." end
end

-- toggle, up, down, previous, next, filter, unfilter, select:N, type:X, erase or clear. Returns whether the model changed.
function ModManager.apply(model, action)
    local rows = ModManager.pageRows
    local pages = math.max(1, math.ceil(#model.shown / rows))
    local row, typed = action:match("^select:(%-?%d+)$"), action:match("^type:(.+)$")
    local entry = model.shown[model.selected]
    model.notice = nil
    if row then
        local index = (model.page - 1) * rows + tonumber(row)
        if not model.shown[index] then return false end
        model.selected = index
        model.page = math.floor((index - 1) / rows) + 1
    elseif action == "toggle" and entry then
        if entry.enabled then ModManager.switchOff(model, entry) else ModManager.switchOn(model, entry) end
        if model.filter == "on" then ModManager.show(model) end
    elseif (action == "up" or action == "down") and entry then
        if model.filter ~= "on" or model.query ~= "" then
            model.notice = "To change the load order, press Show until it lists the plug-ins that are switched on."
            return true
        end
        local other = model.selected + (action == "up" and -1 or 1)
        if not model.order[other] then return false end
        model.order[model.selected], model.order[other] = model.order[other], model.order[model.selected]
        ModManager.show(model, entry)
    elseif action == "previous" and model.page > 1 then
        model.page = model.page - 1
        model.selected = (model.page - 1) * rows + 1
    elseif action == "next" and model.page < pages then
        model.page = model.page + 1
        model.selected = (model.page - 1) * rows + 1
    elseif action == "filter" or action == "unfilter" then
        local place = 1
        for i, name in ipairs(ModManager.filters) do if name == model.filter then place = i end end
        model.filter = ModManager.filters[(place - 1 + (action == "filter" and 1 or -1)) % #ModManager.filters + 1]
        ModManager.show(model)
    elseif typed and #model.query < 40 then
        model.query = model.query .. typed
        ModManager.show(model)
    elseif action == "erase" and model.query ~= "" then
        model.query = model.query:sub(1, -2)
        ModManager.show(model)
    elseif action == "clear" then
        model.query = ""
        ModManager.show(model)
    else
        return false
    end
    return true
end

-- WP6.31: shows the Mods folder in the system's file manager.
function ModManager.openFolder(files, model)
    if files.openModsFolder() then
        model.notice = "The Mods folder is open in another window. Plug-ins you add to it are listed when the game next starts."
    else
        model.notice = "The Mods folder could not be opened. It is " .. files.gameModsDirectory.path
    end
end

function ModManager.encode(model)
    local lines = { "# Plug-ins to load, in order; the later one wins a clash. Written by the Mod Manager." }
    for _, entry in ipairs(model.order) do lines[#lines + 1] = entry.name end
    return table.concat(lines, "\n") .. "\n"
end

function ModManager.save(model, directory)
    return MissionTracker.writeSaveText(directory:file(PluginLoader.filename).path, ModManager.encode(model))
end

-- The dialog. view.action becomes one of ModManager.apply's actions, "done" or "cancel".
-- text cut into lines no wider than width, at most count of them.
function ModManager.wrap(measure, text, width, count)
    local lines, line = {}, ""
    for word in text:gmatch("%S+") do
        local longer = line == "" and word or line .. " " .. word
        if line ~= "" and measure(longer) > width then
            lines[#lines + 1] = line
            line = word
        else
            line = longer
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    if #lines > count then
        lines[count] = lines[count] .. " ..."
        for i = #lines, count + 1, -1 do lines[i] = nil end
    end
    return lines
end

-- The selected plug-in's lines: what it is, its description, what it includes, and what to know before using it.
-- The dialog gives the first line one row and each other line two.
function ModManager.details(entry)
    local info = entry.info
    local lines = { (info.title or entry.name:gsub("%.[^.]+$", "")) .. ": " .. ModManager.kind(entry) .. "." }
    if info.version then lines[1] = lines[1] .. " One of several versions of " .. info.version .. "." end
    if info.description then lines[#lines + 1] = info.description end
    lines[#lines + 1] = ModManager.includes(entry)
    local more = {}
    if info.needs then
        local names = {}
        for i, key in ipairs(info.needs) do names[i] = title(key) end
        more[#more + 1] = "Needs " .. table.concat(names, " and ") .. "."
    end
    if info.follows then more[#more + 1] = "Continues " .. title(info.follows[1]) .. "." end
    if info.alone then
        more[#more + 1] = info.alone == "mïsn" and "Don't use it with other mission plug-ins."
            or info.alone == "oütf" and "Don't use it with other outfit plug-ins." or "Use it alone."
    end
    if info.note then more[#more + 1] = info.note end
    if #more > 0 then lines[#lines + 1] = table.concat(more, " ") end
    return lines
end

ModManager.textWidth = 572
function ModManager.dialog(width, height, model)
    local w, h = ModManager.textWidth + 28, 572
    local panel = Canvas(Size(w, h))
    panel.penColor = Color(0, 0, 0, 255)
    panel:fillRect(Rect(0, 0, w, h))
    panel.penColor = Color(136, 136, 136, 255)
    panel:fillRect(Rect(1, 1, w - 2, h - 2))
    local font = ClassicDialog.font(13)
    local small = ClassicDialog.font(11)
    panel.font = font
    panel.penColor = Color(0, 0, 0, 255)
    local entries, rows = model.shown, ModManager.pageRows
    local pages = math.max(1, math.ceil(#entries / rows))
    panel:layoutText(#model.entries > 0 and string.format("Plug-ins: %d of %d on. Changes apply when the game next starts.", #model.order, #model.entries)
        or "There are no plug-ins. Put classic .rsrc plug-ins in the Mods folder.")
    panel:drawText(Point(14, 10))
    panel.font = small
    if #model.entries > 0 then
        panel:layoutText(model.query ~= "" and "Search: " .. model.query .. "_" or "Type to search.")
        panel:drawText(Point(230, 37))
        panel:layoutText(#entries == 0 and "None found" or ("Page %d of %d"):format(model.page, pages))
        panel:drawText(Point(w - 110, 37))
    end
    local function measure(text) return panel:layoutText(text).width end
    local function write(text, y, count)
        for _, line in ipairs(ModManager.wrap(measure, text, ModManager.textWidth, count)) do
            panel:layoutText(line)
            panel:drawText(Point(14, y))
            y = y + 14
        end
        return y
    end
    if model.selected then
        local y = 356
        for i, line in ipairs(ModManager.details(entries[model.selected])) do y = write(line, y, i == 1 and 1 or 2) end
    end
    local warnings = ModManager.warnings(model)
    local y, shown = 458, 0
    local notice = model.notice
    if not notice and model.selected and not entries[model.selected].enabled and not entries[model.selected].blocked then
        local possible, why = ModManager.plan(model, entries[model.selected])
        if not possible then notice = why end
    end
    if notice then y = write(notice, y, 2) end
    for i = 1, #warnings do
        if y > 500 then break end
        y, shown = write(warnings[i], y, 1), i
    end
    if shown < #warnings then write(("... and %d more."):format(#warnings - shown), y, 1) end
    panel:rebuildEntityTexture()
    local view = { model = model, warnings = warnings, rowButtons = {} }
    view.x, view.y, view.width = math.floor((width - w) / 2), math.floor((height - h) / 2), w
    view.layer = ClassicDialog.position(SceneEntity(panel), view.x, view.y)
    local first = (model.page - 1) * rows
    for row = 1, math.min(rows, #entries - first) do
        local index = first + row
        local entry = entries[index]
        local possible = entry.enabled or ModManager.plan(model, entry) ~= nil
        local caption = string.format("%s%s %s%s  (%s)", index == model.selected and "> " or "",
            entry.enabled and "[on]" or possible and "[off]" or "[--]", model.filter == "on" and index .. ". " or "",
            ModManager.title(entry), ModManager.kind(entry))
        view.rowButtons[row] = ClassicDialog.textButton(view.layer, { x = 14, y = 62 + (row - 1) * 24, width = w - 28, height = 20 },
            caption, small, function() view.action = "select:" .. row end)
        if not possible then view.rowButtons[row].alpha = 0.5 end
    end
    if #model.entries > 0 then
        view.filter = ClassicDialog.textButton(view.layer, { x = 14, y = 34, width = 200, height = 20 },
            "Show: " .. (ModManager.filterNames[model.filter] or model.filter), small, function() view.action = "filter" end)
    end
    view.folder = ClassicDialog.textButton(view.layer, { x = w - 134, y = 8, width = 120, height = 20 }, "Open Mods Folder", small,
        function() view.action = "folder" end)
    local buttons = { { "On/Off", "toggle" }, { "Up", "up" }, { "Down", "down" }, { "Previous", "previous" },
                      { "Next", "next" }, { "Cancel", "cancel" }, { "Done", "done" } }
    view.buttons = {}
    for i, button in ipairs(buttons) do
        view.buttons[button[2]] = ClassicDialog.textButton(view.layer, { x = 14 + (i - 1) * 82, y = h - 32, width = 76, height = 20 },
            button[1], font, function() view.action = button[2] end)
    end
    function view.key(event)
        if event:hasType(Event.Type.KeyTyped) then
            local code = event.character
            -- The M that opened the dialog is typed after it opens. A space on its own switches the plug-in on or off.
            if model.opening then model.opening = nil return end
            if code < 32 or code > 126 or code == 32 and model.query == "" and not view.typed then return end
            view.typed = (view.typed or "") .. string.char(code)
            view.action = "type:" .. view.typed
            return
        end
        if not event:hasType(Event.Type.KeyDown) then return end
        model.opening = nil
        if event.key == Key.Escape then view.action = model.query ~= "" and "clear" or "cancel"
        elseif event.key == Key.Enter then view.action = "done"
        elseif event.key == Key.Space then
            if model.query == "" then view.action = "toggle" end
        elseif event.key == Key.Backspace then view.action = "erase"
        elseif event.key == Key.Tab then view.action = event:hasType(Event.Type.HasShiftModifier) and "unfilter" or "filter"
        elseif event.key == Key.Up and model.selected and model.selected > 1 then
            view.action = "select:" .. (model.selected - 1 - first)
        elseif event.key == Key.Down and model.selected and model.selected < #entries then
            view.action = "select:" .. (model.selected + 1 - first)
        end
    end
    return view
end

-- WP6.4d: Open Pilot warns when the pilot was made with a different plug-in set.
-- view.action becomes "open" or "cancel".
function ModManager.describeSet(list)
    if #list == 0 then return "no plug-ins" end
    local shown = {}
    for i = 1, math.min(#list, 3) do shown[i] = list[i] end
    local text = table.concat(shown, ", ")
    if #list > 3 then text = text .. string.format(" and %d more", #list - 3) end
    return text
end

function ModManager.pilotWarning(width, height, pilotName, made, loaded)
    local w, h = 520, 150
    local panel = Canvas(Size(w, h))
    panel.penColor = Color(0, 0, 0, 255)
    panel:fillRect(Rect(0, 0, w, h))
    panel.penColor = Color(136, 136, 136, 255)
    panel:fillRect(Rect(1, 1, w - 2, h - 2))
    local font, small = ClassicDialog.font(13), ClassicDialog.font(11)
    panel.penColor = Color(0, 0, 0, 255)
    panel.font = font
    panel:layoutText(pilotName .. " was made with different plug-ins.")
    panel:drawText(Point(14, 10))
    panel.font = small
    panel:layoutText("Made with: " .. ModManager.describeSet(made))
    panel:drawText(Point(14, 40))
    panel:layoutText("Loaded now: " .. ModManager.describeSet(loaded))
    panel:drawText(Point(14, 58))
    panel:layoutText("Its ships, outfits or missions may be missing. Change the set with M.")
    panel:drawText(Point(14, 80))
    panel:rebuildEntityTexture()
    local view = {}
    view.layer = ClassicDialog.position(SceneEntity(panel), math.floor((width - w) / 2), math.floor((height - h) / 2))
    view.cancel = ClassicDialog.textButton(view.layer, { x = w - 214, y = h - 32, width = 90, height = 20 }, "Cancel", font,
        function() view.action = "cancel" end)
    view.open = ClassicDialog.textButton(view.layer, { x = w - 114, y = h - 32, width = 100, height = 20 }, "Open Anyway", font,
        function() view.action = "open" end)
    function view.key(event)
        if not event:hasType(Event.Type.KeyDown) then return end
        if event.key == Key.Escape then view.action = "cancel" elseif event.key == Key.Enter then view.action = "open" end
    end
    return view
end
