-- WP6.4b: load the player's plug-ins over the base game.
-- Plug-ins are raw classic resource forks (.rsrc) in the Mods folder. They carry no
-- scenario ID, so the engine leaves them disabled; this enables the ones the player
-- listed and imports them after the base data, in list order. The engine gives the
-- newest import the win for a type and ID, so a later plug-in overrides an earlier one
-- (WP6.4a). The original game loaded every plug-in in its folder; the port loads only
-- the listed ones, so the Mod Manager can switch them on and off.

PluginLoader = PluginLoader or {}
PluginLoader.filename = "Plug-ins.txt"

local function baseName(path)
    return path:match("[^/\\]+$") or path
end

-- WP6.4f: the plug-ins that come with the game are in a Plug-ins folder beside Scenarios. There are hundreds, so they are
-- listed by name here and the engine opens only the switched-on ones (Files.addMod).
local function bundleFolder(files)
    local folder = os.getenv("EVO_PLUGIN_FOLDER")
    if folder and folder ~= "" then return (folder:gsub("\\", "/")) end
    return files.gameScenariosDirectory.path .. "/../Plug-ins"
end

-- { [file name] = path }
function PluginLoader.bundled(files)
    local list = {}
    local directory = Kestrel.Sandbox.DirectoryReference.usingPath(bundleFolder(files))
    if not directory then return list end
    local contents = directory:contents(false)
    for i = 1, contents.count do
        local path = contents:at(i).path
        if path:lower():match("%.rsrc$") then list[baseName(path)] = path end
    end
    return list
end

function PluginLoader.isBundled(files, path)
    local folder = bundleFolder(files) .. "/"
    return path:sub(1, #folder) == folder
end

-- WP6.4f: changes made to particular plug-ins as they load, by catalogue key; the files stay as their authors made them.
-- bits: mission bits that another plug-in also uses for its own story, and the ones to use instead. Missions, systems and
-- the rest move together. The new ones are free: 394-398 in the game and in every known plug-in, 297 and 298 in all but F-25
-- Data 1, a new universe that can't be on with these.
PluginLoader.changes = {
    ["102enhancements#90"] = { bits = { [30] = 394, [31] = 395, [32] = 396, [33] = 397 } }, -- Ultima, Pilot Builder, Journey MF
    ["pilotbuilder#4"] = { bits = { [30] = 398 } },                                       -- Ultima, Journey MF
    ["aradar#101"] = { bits = { [510] = 298 } },                                         -- Shifter
    ["darkstation#207"] = { bits = { [411] = 297 } },                                    -- Zachit Missions
}

-- mod is not loaded yet. Returns the number of words changed.
function PluginLoader.change(mod, key)
    local change, words = PluginLoader.changes[key], 0
    if not change then return words end
    local fork = assert(ModManager.readFork(mod.path))
    local file = assert(io.open(mod.path, "rb"))
    for code, layout in pairs(OverrideLayouts) do
        for _, field in ipairs(fork[code] and layout or {}) do
            for part = 0, ClassicRecord.isBitField(field.label) and (field.format == "RECT" and 3 or 0) or -1 do
                local offset = field.offset + part * 2
                for id, resource in pairs(fork[code]) do
                    if offset + 2 <= resource.length then
                        file:seek("set", resource.offset + offset)
                        local high, low = file:read(2):byte(1, 2)
                        local word = high * 256 + low
                        local clear = word >= 1000 and word <= 1511 and 1000 or 0
                        local new = word <= 1511 and change.bits[word - clear]
                        if new then
                            assert(mod:setWord(code, id, offset, new + clear))
                            words = words + 1
                        end
                    end
                end
            end
        end
    end
    file:close()
    return words
end

-- One file name per line, in load order. Blank lines and lines starting with # are skipped.
function PluginLoader.parse(text)
    local names, seen = {}, {}
    for line in (text or ""):gmatch("[^\r\n]+") do
        local name = line:match("^%s*(.-)%s*$")
        if name ~= "" and name:sub(1, 1) ~= "#" and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    return names
end

-- The EVO_PLUGINS variable (names separated by ;) replaces the file, for checks.
function PluginLoader.listed(directory)
    local override = os.getenv("EVO_PLUGINS")
    if override then
        return PluginLoader.parse((override:gsub(";", "\n")))
    end
    local file = io.open(directory:file(PluginLoader.filename).path, "rb")
    if not file then return {} end
    local text = file:read("*a")
    file:close()
    return PluginLoader.parse(text)
end

-- WP6.4e: a plug-in that stops the game while it starts would also stop the player reaching the Mod Manager. So a
-- marker file stands from before the plug-ins load until the game is running (PluginLoader.started), and a start that
-- finds one leaves the plug-ins out, once.
PluginLoader.marker = "Plug-ins starting.txt"
PluginLoader.leftOutText = "The game stopped the last time it started with your plug-ins, so this time it has started without them.\n\n"
    .. "Press M on this screen to switch some off. If you don't, they will all load again the next time the game starts."

function PluginLoader.started(directory)
    if PluginLoader.marked then os.remove(directory:file(PluginLoader.marker).path) end
    PluginLoader.marked = nil
end

local function leaveOut(directory)
    local path = directory:file(PluginLoader.marker).path
    local file = io.open(path, "rb")
    if file then
        file:close()
        os.remove(path)
        return true
    end
    file = io.open(path, "wb")
    if file then
        file:write("The game is starting with plug-ins. This file goes away once it is running.\n")
        file:close()
        PluginLoader.marked = true
    end
    return false
end

function PluginLoader.load(files, directory)
    PluginLoader.loaded, PluginLoader.problems, PluginLoader.leftOut = {}, {}, false
    if not os.getenv("EVO_PLUGINS") and #PluginLoader.listed(directory) > 0 and leaveOut(directory) then
        PluginLoader.leftOut = true
        io.stderr:write("The last start with plug-ins did not finish. Starting without them.\n")
        print("PLUGINS_LEFT_OUT")
        return PluginLoader.loaded, PluginLoader.problems
    end
    local wanted = PluginLoader.listed(directory)
    local bundled = #wanted > 0 and PluginLoader.bundled(files) or {}
    local byName = {}
    local mods = files.allMods()
    for i = 1, mods.count do
        local mod = mods:at(i)
        if not mod.isScenario then byName[baseName(mod.path)] = mod end
    end
    local loaded, problems = {}, {}
    -- A list from before the clash rules, or written by hand, may hold plug-ins that clash: the earlier one loads.
    local refused = {}
    if not os.getenv("EVO_PLUGINS") and ModManager and #wanted > 1 then
        local list = {}
        for _, name in ipairs(wanted) do
            local path = byName[name] and byName[name].path or bundled[name]
            if path then list[#list + 1] = { name = name, path = path } end
        end
        for _, item in ipairs(ModManager.model(list, wanted).refused) do
            refused[item.entry.name] = ModManager.refusalText(item.entry, item.entry, item.other, item.reason)
        end
    end
    for _, name in ipairs(wanted) do
        local mod = byName[name]
        if not mod and bundled[name] and not refused[name] then
            mod = files.addMod(bundled[name])
            byName[name] = mod
        end
        local ok, problem = false, "not in the Mods folder"
        if refused[name] then
            problem = refused[name]
        elseif mod and mod.isLoaded then
            ok, problem = false, "already loaded"
        elseif mod then
            mod.enabled = true
            ok, problem = pcall(function()
                if ModManager then
                    local words = PluginLoader.change(mod, PluginCatalog.key(name, ModManager.readTypes(mod.path)))
                    if words > 0 then print(("PLUGIN_CHANGED %s words=%d"):format(name, words)) end
                end
                mod:loadResources()
            end)
        end
        if ok then
            loaded[#loaded + 1] = name
            print("PLUGIN_LOADED " .. name)
        else
            problems[#problems + 1] = name .. ": " .. tostring(problem)
            io.stderr:write("Plug-in skipped: " .. name .. ": " .. tostring(problem) .. "\n")
        end
    end
    PluginLoader.loaded, PluginLoader.problems, PluginLoader.paths = loaded, problems, {}
    for _, name in ipairs(loaded) do PluginLoader.paths[name] = byName[name].path end
    -- Plug-ins for earlier Override versions store shorter records; zero-fill them (classic_record.lua).
    if #loaded > 0 then ClassicRecord.padShortRecords = true end
    -- A plug-in's own artwork wins over the HD version of the original's.
    if SpriteIndex and ModManager then
        for _, name in ipairs(loaded) do SpriteIndex.replacedBy(ModManager.readTypes(byName[name].path)) end
    end
    return loaded, problems
end
