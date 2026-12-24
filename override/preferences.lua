-- shortcut opens Preferences; consoleKey (`, named "~" in STR# 129) toggles the debug console. Neither can be
-- assigned to a game control.
Preferences = { filename = "preferences", shortcut = "F10", consoleKey = "~" }

-- DITL 4001 items 3–33, in the order filled by PowerPC 0x1005BFC8.
Preferences.classicDefaults = {
    118, 117, 116, 115, 14, 8, 12, 34, 46, 58, 11, 0, 1, 57, 51, 5,
    9, 56, 7, 61, 44, 24, 45, 32, 3, 6, 10, 38, 43, 42, 40,
}
Preferences.controls = {
    { 3, "thrust", "Accelerate" }, { 4, "reverse", "Reverse Course" },
    { 5, "turnRight", "Rotate Right" }, { 6, "turnLeft", "Rotate Left" },
    { 7, "afterburner", "Afterburner" }, { 10, "nextDestination", "Hyper Select" },
    { 11, "jump", "Jump" }, { 16, "primaryFire", "Fire Primary" },
    { 17, "secondaryFire", "Fire Secondary" }, { 18, "secondary", "Select Secondary" },
    { 20, "target", "Target Select" }, { 23, "launch", "Acknowledge / Launch" },
    { 25, "land", "Land" }, { 27, "board", "Board" }, { 28, "eject", "Eject" },
    { 30, "map", "Map" }, { 31, "playerInfo", "Player Info" }, { 32, "missionInfo", "Mission Info" },
    { 43, "stellar1", "Stellar 1", 128 }, { 44, "stellar2", "Stellar 2", 129 },
    { 45, "stellar3", "Stellar 3", 130 }, { 46, "stellar4", "Stellar 4", 131 },
    { 33, "cloak", "Cloak" },
    { 24, "hail", "Hail" },
    { 13, "escortRetarget", "Escort Retarget" }, { 14, "escortRecall", "Recall" },
    { 15, "escortHold", "Hold Position" },
    -- WP6.1: DITL item 22 is the leave-flight key A5+0x2E2F4 (default 0x3D, Escape; timing.md).
    { 22, "leaveFlight", "Leave Flight" },
    { 47, "hostileTarget", "Target Hostile", 7 },
    { 48, "pause", "Pause / Player Info", 132 },
    { 26, "jettison", "Jettison" }, -- WP6.34, with Shift or Alt
    -- WP6.37. Nav Off's own key, `, opens the port's console, so it has N.
    { 8, "faceTarget", "Autopilot" }, { 9, "hyperMode", "Hyper Mode" }, { 12, "navOff", "Nav Off", 37 },
    { 19, "weaponSafety", "Weapon Safety" }, { 29, "selfDestruct", "Self-Destruct" }, -- with Shift
}

local previousCount = #Preferences.controls - 8
local controlCounts = { previousCount - 6, previousCount - 5, previousCount - 4,
    previousCount - 1, previousCount - 1, previousCount, previousCount, previousCount, previousCount + 2, previousCount + 2,
    previousCount + 2, previousCount + 3, #Preferences.controls }
local flightControlsVersion = 9
-- Version 5 adds mouse-select (WP6.14, a port addition); earlier files load with it on.
local mouseSelectVersion = 5
-- Version 7 adds the display mode and Flight Scale (WP6.8, port additions); earlier files load with
-- fullscreen and the automatic Flight Scale (0).
local displayVersion = 7
-- Version 8 adds VSync (WP6.18, a port addition); earlier files load with it on.
local vsyncVersion = 8
-- Version 10 adds the gamepad's settings (WP6.7, a port addition); earlier files load with Controller.defaults.
local controllerVersion = 10
-- Version 11 adds the HD Remaster switch (WP6.29, a port addition); it is off by default,
-- and earlier files load with it off.
local hdVersion = 11
-- Version 12 adds the Jettison key (WP6.34); earlier files load with K, or the first free key if K is taken.
local jettisonVersion = 12
-- Version 13 adds the five keys of WP6.37, in the same way.
local flightKeysVersion = 13

-- The controls that a file of this version holds.
local function controlsOf(version)
    local list = {}
    for i = 1, controlCounts[version] do list[i] = Preferences.controls[i] end
    return list
end

-- EVO_HD=1 is run.ps1 -HD: the checks that look at the HD pictures start with them on.
function Preferences.defaults()
    local result = { mode = "original", volume = 3, speed = 100, introMusic = true, mouseSelect = true,
        displayMode = "fullscreen", flightScale = 0, vsync = true, flightExtras = false, backgroundMute = true,
        hdRemaster = os.getenv("EVO_HD") == "1",
        keys = {}, pad = Controller.defaults(Preferences.controls) }
    for _, control in ipairs(Preferences.controls) do
        result.keys[control[2]] = control[4] or Preferences.classicDefaults[control[1] - 2]
    end
    return result
end

local aliases = {
    ["="] = "Equal", ["-"] = "Minus", ["["] = "LeftBracket", ["]"] = "RightBracket",
    [";"] = "Semicolon", [","] = "Comma", ["/"] = "Slash", ["."] = "Period",
    ["~"] = "GraveAccent", Backslash = "BackSlash", Return = "Enter",
    Shift = "LeftShift", Control = "LeftControl", Option = "LeftAlt", Command = "LeftSuper",
    Delete = "Backspace", Del = "Delete", Ins = "Insert", ["Page Dn"] = "PageDown", ["Page Up"] = "PageUp",
}
local keypad = { ["/"] = 331, ["*"] = 332, ["-"] = 333, ["+"] = 334, Ent = 335, ["="] = 336, ["."] = 330 }

function Preferences.keyTable(names, engineKeys)
    local byCode, byKey = {}, {}
    for code = 0, 132 do
        local name = names[code]
        if code >= 128 then name = ("F%d"):format(code - 127); names[code] = name end
        local key
        if name and name ~= "" and name ~= Preferences.shortcut and name ~= Preferences.consoleKey then
            local pad = name:match("^Kpd (.+)$")
            local number = name:match("^%d$") and tonumber(name)
            if pad then key = keypad[pad] or engineKeys["N" .. pad]
            elseif number then key = 48 + number
            elseif code == 47 then key = engineKeys.Apostrophe -- STR# 129 uses MacRoman.
            elseif name == "End" then key = 269
            else key = engineKeys[aliases[name] or name] end
        end
        if key and key ~= engineKeys.Null then
            byCode[code], byKey[key] = key, code
        end
    end
    return byCode, byKey
end

function Preferences.assign(settings, action, code, available)
    if not code or not available[code] then return nil, "That key is unavailable." end
    for _, control in ipairs(Preferences.controls) do
        if control[2] ~= action and settings.keys[control[2]] == code then
            return nil, "Already assigned to " .. control[3] .. "."
        end
    end
    settings.keys[action] = code
    return true
end

local function checksum(text)
    local a, b = 1, 0
    for i = 1, #text do
        a = (a + text:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return string.format("%08x", b * 65536 + a)
end

local function encode(settings, version)
    local lines = { "mode " .. settings.mode, "volume " .. settings.volume, "speed " .. settings.speed,
        "intro-music " .. (settings.introMusic and "1" or "0") }
    if version >= mouseSelectVersion then lines[#lines + 1] = "mouse-select " .. (settings.mouseSelect and "1" or "0") end
    if version >= displayVersion then
        lines[#lines + 1] = "display " .. settings.displayMode
        lines[#lines + 1] = "flight-scale " .. settings.flightScale
    end
    if version >= vsyncVersion then lines[#lines + 1] = "vsync " .. (settings.vsync == false and "0" or "1") end
    if version >= flightControlsVersion then
        lines[#lines + 1] = "flight-extras " .. (settings.flightExtras and "1" or "0")
        lines[#lines + 1] = "background-mute " .. (settings.backgroundMute == false and "0" or "1")
    end
    if version >= hdVersion then lines[#lines + 1] = "hd-remaster " .. (settings.hdRemaster and "1" or "0") end
    local count = controlCounts[version]
    for i = 1, count do
        local action = Preferences.controls[i][2]
        lines[#lines + 1] = action .. " " .. settings.keys[action]
    end
    if version >= controllerVersion then
        for _, line in ipairs(Controller.encode(settings.pad, controlsOf(version))) do lines[#lines + 1] = line end
    end
    local payload = table.concat(lines, "\n") .. "\n"
    return "EVO-PREFS " .. version .. " " .. checksum(payload) .. "\n" .. payload
end

function Preferences.encode(settings)
    return encode(settings, flightKeysVersion)
end

function Preferences.decode(text, available)
    local version, digest, payload = text:match("^EVO%-PREFS (%d%d?) ([0-9a-f]+)\n(.*)$")
    if not digest or checksum(payload) ~= digest then return nil, "Invalid preference file checksum or version" end
    version = tonumber(version)
    if not controlCounts[version] then return nil, "Invalid preference file checksum or version" end
    local read = payload:gmatch("([^\n]*)\n")
    local mode = (read() or ""):match("^mode (%a+)$")
    local volume = tonumber((read() or ""):match("^volume ([0-8])$"))
    local speed = tonumber((read() or ""):match("^speed (%d%d%d?)$"))
    local intro = (read() or ""):match("^intro%-music ([01])$")
    if (mode ~= "original" and mode ~= "fixed") or not volume or not speed or speed < 50 or speed > 225 or not intro then
        return nil, "Invalid preference values"
    end
    local mouse = "1"
    if version >= mouseSelectVersion then
        mouse = (read() or ""):match("^mouse%-select ([01])$")
        if not mouse then return nil, "Invalid preference values" end
    end
    local display, flightScale = "fullscreen", 0
    if version >= displayVersion then
        display = (read() or ""):match("^display (%a+)$")
        flightScale = tonumber((read() or ""):match("^flight%-scale (%d+)$"))
        local valid = flightScale == 0 or (flightScale and flightScale >= 100 and flightScale <= 300 and flightScale % 25 == 0)
        if (display ~= "windowed" and display ~= "borderless" and display ~= "fullscreen") or not valid then
            return nil, "Invalid preference values"
        end
    end
    local vsync = "1"
    if version >= vsyncVersion then
        vsync = (read() or ""):match("^vsync ([01])$")
        if not vsync then return nil, "Invalid preference values" end
    end
    local flightExtras, backgroundMute = "0", "1"
    if version >= flightControlsVersion then
        flightExtras = (read() or ""):match("^flight%-extras ([01])$")
        backgroundMute = (read() or ""):match("^background%-mute ([01])$")
        if not flightExtras or not backgroundMute then return nil, "Invalid preference values" end
    end
    local hd = "0"
    if version >= hdVersion then
        hd = (read() or ""):match("^hd%-remaster ([01])$")
        if not hd then return nil, "Invalid preference values" end
    end
    local settings = { mode = mode, volume = volume, speed = speed, introMusic = intro == "1",
        mouseSelect = mouse == "1", displayMode = display, flightScale = flightScale,
        vsync = vsync == "1", flightExtras = flightExtras == "1", backgroundMute = backgroundMute == "1",
        hdRemaster = hd == "1", keys = {} }
    local count = controlCounts[version]
    for i = 1, count do
        local action = Preferences.controls[i][2]
        local code = tonumber((read() or ""):match("^" .. action .. " (%d+)$"))
        local ok, problem = Preferences.assign(settings, action, code, available)
        if not ok then return nil, problem end
    end
    settings.pad = Controller.defaults(Preferences.controls)
    if version >= controllerVersion then
        settings.pad = Controller.decode(read, controlsOf(version))
        if not settings.pad then return nil, "Invalid controller settings" end
        for i = count + 1, #Preferences.controls do settings.pad.buttons[Preferences.controls[i][2]] = "none" end
    end
    if encode(settings, version) ~= text then return nil, "Unexpected preference data" end
    for i = count + 1, #Preferences.controls do
        local item, action, _, default = unpack(Preferences.controls[i])
        Preferences.assign(settings, action, default or Preferences.classicDefaults[item - 2], available)
    end
    -- Give each new control its classic key before assigning fallbacks for occupied defaults.
    for i = count + 1, #Preferences.controls do
        local action = Preferences.controls[i][2]
        if not settings.keys[action] then
            for code = 0, 132 do
                if Preferences.assign(settings, action, code, available) then break end
            end
            if not settings.keys[action] then return nil, "No key available for " .. action end
        end
    end
    return settings
end

function Preferences.load(path, available, notice)
    local text, problem, missing = MissionTracker.readSaveText(path)
    if text then
        local settings
        settings, problem = Preferences.decode(text, available)
        if settings then return settings end
    end
    notice(missing and "Preferences file missing. Using defaults."
        or "Preferences rejected. Using defaults. " .. tostring(problem))
    return Preferences.defaults()
end

function Preferences.applyMode(settings, override)
    OriginalBehaviour.setMode(override or settings.mode)
    return OriginalBehaviour.mode()
end

function Preferences.init(directory)
    local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", 129))
    assert(reader.isValid and reader:readShort() == 128, "Missing Override key names")
    local names = {}
    for code = 0, 127 do names[code] = reader:readPStr() end
    Preferences.names = names
    Preferences.byCode, Preferences.byKey = Preferences.keyTable(names, Key)
    Preferences.directory = directory
    Preferences.path = directory:file(Preferences.filename).path
    Preferences.override = os.getenv("EVO_BEHAVIOUR_MODE")
    Preferences.data = Preferences.load(Preferences.path, Preferences.byCode, function(message)
        io.stderr:write(message .. "\n")
    end)
    Preferences.applyMode(Preferences.data, Preferences.override)
    SpriteIndex.setHD(Preferences.data.hdRemaster)
end

local function refreshBindings(bindings)
    for action, code in pairs(Preferences.data.keys) do
        bindings[action] = assert(Preferences.byCode[code], "Unmapped Override key for " .. action)
    end
    bindings.stellar = { bindings.stellar1, bindings.stellar2, bindings.stellar3, bindings.stellar4 }
end

function Preferences.bind()
    Preferences.bindings = {}
    refreshBindings(Preferences.bindings)
end

-- WP6.17: whether a game control uses this key (the message log's L is held back when one does).
function Preferences.boundTo(key)
    for _, bound in pairs(Preferences.bindings or {}) do
        if bound == key then return true end
    end
    return false
end

function Preferences.keyName(action)
    return Preferences.names[Preferences.data.keys[action]]
end

function Preferences.flightExtrasEnabled()
    return Preferences.data.flightExtras or OriginalBehaviour.mode() == "fixed"
end

function Preferences.down(scene, key)
    return scene:keyDown(key) or (key == Key.BackSlash and (Preferences.backslashUntil or 0) > scene.currentTime)
end

function Preferences.save(settings)
    Preferences.directory:createDirectory(true)
    local ok, problem = MissionTracker.writeSaveText(Preferences.path, Preferences.encode(settings))
    if not ok then return nil, problem end
    Preferences.data = settings
    Preferences.applyMode(settings, Preferences.override)
    -- WP6.29: flight and the Main Screen see the switch on their next frame.
    SpriteIndex.setHD(settings.hdRemaster)
    -- Nothing is bound until the first flight, when bind() reads these settings: the Main Screen saves before that.
    if Preferences.bindings then refreshBindings(Preferences.bindings) end
    return true
end
