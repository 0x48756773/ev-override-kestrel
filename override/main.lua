Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 58))

for id = 1, 3 do
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id))
end
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 5))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 6))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 8))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 9))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 10))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 12))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 18))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 13))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 19))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 20))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 15))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 22))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 25))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 23))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 26))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 27))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 29))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 31))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 237))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 32))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 34))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 35))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 38))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 39))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 40))
for id = 47, 48 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
for id = 43, 45 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
for id = 50, 52 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
for id = 59, 60 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
for id = 62, 63 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
for id = 295, 309, 2 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
for id = 313, 315, 2 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
for id = 64, 65 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
for id = 230, 232 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
for id = 234, 235 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 238))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 244))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 248))
for id = 240, 242 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
for id = 220, 222 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 255))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 259))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 260))
for id = 290, 291 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 300))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 262))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 264))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 266))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 268))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 263))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 265))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 270))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 272))
-- WP6.25: the crash log (crash_report.lua rules, crash_log.lua glue).
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 269))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 271))
-- WP6.12: difficulty levels.
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 275))
if os.getenv("EVO_EXTRAS_CHECK") then Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 223)) end

local files = Kestrel.Sandbox.Files
local scenarios = files.allScenarios()
local scenario
for i = 1, scenarios.count do
    local candidate = scenarios:at(i)
    if candidate.packageID == "ev-override" then scenario = candidate end
end
files.setActiveScenario(assert(scenario, "Missing ev-override scenario"))
Kestrel.loadScenarioData()
-- WP6.4b: the listed plug-ins load after the base data, so they override it.
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 257))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 286))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 258))
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 293))
-- EVO_UPDATE_CHECK=1 asks GitHub for real, prints the answer and quits: a test of the engine's part on each system.
if os.getenv("EVO_UPDATE_CHECK") then
    Kestrel.startUpdateCheck()
    local deadline = os.time() + 30
    while Kestrel.updateCheckState() == 1 and os.time() < deadline do end
    print(("UPDATE_CHECK_LIVE state %d, newest %s: %s"):format(Kestrel.updateCheckState(),
        tostring(UpdateCheck.newest(Kestrel.updateCheckReply())),
        table.concat(UpdateCheck.result(CrashReport.portVersion, Kestrel.updateCheckState(), Kestrel.updateCheckReply()), " ")))
    os.exit(0)
end
PluginLoader.load(files, PilotSave.directory(files))
PilotCalendar.load()

local function loadShip(id)
    return ClassicRecord.load(Resource.Descriptor.typedIdentified("shïp", id), OverrideLayouts["shïp"])
end

local galaxy = Galaxy.load()
local legal = LegalRules.load(galaxy)
local trade = CommodityTrade.load(galaxy.objects, legal)
local news = PilotNews.load()
local outfits = OutfitRules.load()
local ships = ShipyardRules.load(outfits)
if os.getenv("EVO_PLUGIN_CHECK") then
    -- WP6.4b: the whole data set has loaded with the plug-ins; report the plug-in's ship.
    local ship = assert(loadShip(139))
    print(string.format("PLUGIN_CHECK_OK loaded=%s shield=%d padded=%s",
        table.concat(PluginLoader.loaded, ","), ship.fields.Shield, tostring(ship.padded == true)))
    -- Whether the release package has its HD pictures (the packaging scripts' smoke tests).
    print("PLUGIN_CHECK_HD " .. tostring(SpriteIndex.hasHD()))
    -- WP6.4c: the Mod Manager reads the real plug-in's types without loading them, and builds its dialog.
    local model = ModManager.fromFiles(files, saves)
    local entry = model.entries[1]
    local view = ModManager.dialog(832, 624, model)
    print(string.format("MOD_MANAGER_CHECK_OK entries=%d first=%s on=%s summary=%s rows=%d",
        #model.entries, entry and entry.name or "none", tostring(entry and entry.enabled), entry and ModManager.summary(entry) or "",
        #view.rowButtons))
    if os.getenv("EVO_OPEN_MODS_CHECK") then
        ModManager.openFolder(files, model)
        print("OPEN_MODS_CHECK " .. model.notice)
    end
    -- WP6.4e: how much of the folder the catalogue recognises.
    local known, blocked = 0, 0
    for _, item in ipairs(model.entries) do
        if next(item.info) then known = known + 1 end
        if item.blocked then blocked = blocked + 1 end
        if os.getenv("EVO_PLUGIN_LIST") then print("PLUGIN_ENTRY " .. tostring(item.key) .. " | " .. item.name .. " | " .. ModManager.kind(item)) end
    end
    print(("PLUGIN_CATALOG_CHECK_OK known=%d blocked=%d"):format(known, blocked))
    -- WP6.4f: the plug-ins that come with the game: each can be read and switched on by itself, with what it needs.
    local bundled, alone = 0, ModManager.model({}, {}, nil)
    for name, path in pairs(PluginLoader.bundled(files)) do
        assert(ModManager.readFork(path), "Can't read the bundled plug-in " .. name)
        bundled = bundled + 1
    end
    if bundled > 0 then
        local listed = {}
        for name, path in pairs(PluginLoader.bundled(files)) do listed[#listed + 1] = { name = name, path = path } end
        alone = ModManager.model(listed, {})
        for _, item in ipairs(alone.entries) do assert(ModManager.plan(alone, item), "Can't be switched on: " .. item.name) end
    end
    print("PLUGIN_BUNDLE_CHECK_OK " .. bundled)
    -- Every plug-in in the catalogue has a description, and all its text fits its rows in the dialog's font.
    local canvas = Canvas(Size(16, 16))
    canvas.font = ClassicDialog.font(11)
    local function measure(text) return canvas:layoutText(text).width end
    local described = 0
    for key, info in pairs(PluginCatalog.entries) do
        assert(info.description, "No description for plug-in " .. key)
        for i, line in ipairs(ModManager.details({ name = key, info = info, types = {} })) do
            local count = i == 1 and 1 or 2
            assert(#ModManager.wrap(measure, line, ModManager.textWidth, 99) <= count, "Too long for the Mod Manager: " .. key .. ": " .. line)
        end
        described = described + 1
    end
    print("PLUGIN_DESCRIPTIONS_CHECK_OK " .. described)
    -- WP6.4e: every picture and sprite in the loaded plug-ins can be read.
    if os.getenv("EVO_PLUGIN_PICTURES") then
        local all = files.allMods()
        local pictures, sprites, failed = 0, 0, 0
        local function try(what, load)
            local ok, result, problem = pcall(load)
            if not ok or result == nil then
                failed = failed + 1
                print("PLUGIN_PICTURE_FAILED " .. what .. " " .. tostring(ok and problem or result))
            end
        end
        for i = 1, all.count do
            local types = all:at(i).isLoaded and ModManager.readTypes(all:at(i).path) or {}
            for _, id in ipairs(types["PICT"] or {}) do
                pictures = pictures + 1
                try("PICT " .. id, function() return Legacy.Macintosh.Picture.load(Resource.Descriptor.typedIdentified("PICT", id)) end)
            end
            for _, id in ipairs(types["spïn"] or {}) do
                sprites = sprites + 1
                try("spïn " .. id, function() return SpriteIndex.load(id, true) end)
            end
        end
        print(("PLUGIN_PICTURES pictures=%d sprites=%d failed=%d"):format(pictures, sprites, failed))
    end
    -- WP6.4d: a new pilot records the loaded plug-ins; a different set raises the warning.
    local made = PilotSave.new(assert(loadShip(128)), 128, {}, outfits)
    local differs, was, now = PilotSave.pluginMismatch(made, { "other.rsrc" })
    local warning = ModManager.pilotWarning(832, 624, made.name, was, now)
    print(string.format("PILOT_PLUGINS_CHECK_OK recorded=%s differs=%s same=%s warning=%s", table.concat(made.plugins, ","),
        tostring(differs), tostring(not PilotSave.pluginMismatch(made)), tostring(warning.open ~= nil)))
    os.exit(0)
end
local saves = PilotSave.directory(files)
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 279))
for id = 206, 208 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
Preferences.init(saves)
if os.getenv("EVO_PREFERENCES_CHECK") and os.getenv("EVO_PREFERENCES_START_MODE") then
    Preferences.data.mode = os.getenv("EVO_PREFERENCES_START_MODE")
    Preferences.applyMode(Preferences.data)
end
FlightControls.saves = saves
BibleDialog.catalog = BibleRules.catalog(ships.ships, outfits.outfits, FlightWeapons.loadWeapons(),
    FlightTraffic.spawnData(), galaxy, legal.governments)
if os.getenv("EVO_BIBLE_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 274))
end
Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 285))
MessageLog.loadSetting(saves:file("captions").path)
-- WP6.25: the crash log goes to Logs beside the saves; the session's message log feeds it.
CrashLog.start(saves, OriginalBehaviour.mode())
-- WP6.7: the engine's Gamepad API (run.ps1 -GamepadCheck).
if os.getenv("EVO_GAMEPAD_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 273))
    local ok, problem = xpcall(GamepadCheck.run, debug.traceback)
    if not ok then io.stderr:write(tostring(problem) .. "\n") end
    io.stdout:flush()
    os.exit(ok and 0 or 1)
end
PreferencesAudio.apply(Preferences.data.volume)
print("OVERRIDE_BEHAVIOUR_MODE " .. OriginalBehaviour.mode())
local missionCatalog = MissionRules.load(galaxy, legal, outfits)
missionCatalog.ships = ships.ships
local missions = missionCatalog:trackerRules()
local function decodePilot(text)
    return PilotSave.decode(text, galaxy, loadShip, missions, trade, outfits, legal, missionCatalog)
end
local scene = Scene.current
-- WP6.8: the logical screen (at least 832 x 624) and its scale come from the window; see display.lua.
local width, height
do
    local layout = Display.start()
    width, height = layout.width, layout.height
end
-- WP6.26: the font check needs only the window.
if os.getenv("EVO_FONT_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 261))
    local ok, problem = xpcall(FontCheck.run, debug.traceback)
    if not ok then io.stderr:write(tostring(problem) .. "\n") end
    io.stdout:flush()
    os.exit(ok and 0 or 1)
end
-- The screen in use re-lays out through this when the window changes: flight, or the Main Screen.
local screenRelayout
Display.onChange(function(layout, previous)
    width, height = layout.width, layout.height
    if screenRelayout then screenRelayout(layout, previous) end
end)

local namedCheckMode = os.getenv("EVO_NAMED_PILOT_CHECK")
-- The checks compare a save with the pilot some frames later; a second of play time between them is a difference.
playTimeStopped = os.getenv("EVO_NO_PLAY_TIME") == "1"
local damageCheckMode = os.getenv("EVO_DAMAGE_CHECK")
if damageCheckMode then Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 49)) end
local combatPanelCheckMode = os.getenv("EVO_COMBAT_PANEL_CHECK")
if combatPanelCheckMode then Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 53)) end
local namedCheck
if namedCheckMode then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 36))
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 37))
    namedCheck = NamedPilotCheck.open(namedCheckMode, os.getenv("EVO_NAMED_PILOT_STATE"), saves, loadShip,
        outfits, missionCatalog, decodePilot)
    namedCheck.seed()
end
local career
local careerDirectory = os.getenv("EVO_M3_CAREER_STATE")
if careerDirectory then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 42))
    career = M3Career.new(careerDirectory)
end

-- The flight scene is installed only after the startup dialog resolves.
-- WP6.1, leaving flight: FlightExit.leave(suspended) shows the Main Screen (set after mainScreen below).
-- FlightExit.current probes the flight for the live check, and FlightExit.hook runs each flight frame.
local FlightExit = {}

local function flyPilot(flightStatus, slot, saveNotice, saveEnabled)
    CrashLog.setPilot(flightStatus.name)
-- Entities after this hidden marker are this flight's, freed when it is discarded. (The engine's entity list
-- isn't readable from Lua, so the markers give the range.)
local function entityMarker()
    local marker = SceneEntity(Canvas(Size(1, 1)))
    marker.hidden = true
    return scene:addEntity(marker)
end
local firstEntity = entityMarker()
local debugUI = { enabled = os.getenv("EVO_MISSION_DEBUG") == "1" and not flightStatus.strict }
local textCheck = os.getenv("EVO_MISSION_TEXT_CHECK")
if debugUI.enabled or textCheck then
    for id = 54, 55 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
end
local system = assert(galaxy.systems[flightStatus.systemId], "Missing starting system")
local flightWidth = width - CombatPanelLayout.width
-- WP6.8: flight lays out in its view, in units of space, drawn into the flight area at Display's zoom.
-- Dialogs and the status line keep using flightWidth and height, in logical units.
local viewWidth, viewHeight, flightZoom = Display.layout.viewWidth, Display.layout.viewHeight, Display.layout.zoom
local function zoomFlight(entity)
    entity:setDrawZoom(flightZoom, Point(0, 0))
    return entity
end
local spawnCheckMode = os.getenv("EVO_SPAWN_CHECK")
if spawnCheckMode then flightStatus.portId = 128 end  -- Live fixture begins at Earth.
local checking = os.getenv("EVO_CHECK_SOL") == "1"
local pilotCheck = os.getenv("EVO_PILOT_CHECK")
local tradeCheck = os.getenv("EVO_TRADE_CHECK")
local outfitCheck = os.getenv("EVO_OUTFIT_CHECK")
-- Debug: the outfitter offers every outfit, regardless of tech level and mission bits.
local offerEverything = os.getenv("EVO_OUTFIT_ALL") == "1"
local shipyardCheck = os.getenv("EVO_SHIPYARD_CHECK")
local legalCheck = os.getenv("EVO_LEGAL_CHECK")
local missionCheck = os.getenv("EVO_MISSION_CHECK")
-- Mission availability rolls and offers draw from this; the mission check replaces it with a fixed source.
local missionRandom = math.random
-- Debug: the shipyard offers all 48 ships, regardless of tech level and mission bits.
local offerEveryShip = os.getenv("EVO_SHIPYARD_ALL") == "1"
if checking then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 7))
    local ok, problem = pcall(checkGalaxy, galaxy)
    if not ok then
        io.stderr:write(tostring(problem) .. "\n")
        os.exit(1)
    end
end
local shipClass = assert(loadShip(flightStatus.shipId))
flightStatus.shipName = flightStatus.customShipName or shipClass.name
missionCatalog:rollArrival(flightStatus, function(n) return missionRandom(n) end)
-- Effective ship stats: the shïp record plus installed outfits. Every capacity reads these, not shipClass.fields.
local shipStats
local shipSprite = assert(SpriteIndex.load(shipClass.id))
local savePath = saves:file(slot).path

local function makeSprite(sprite, frame)
    local entity = SceneEntity(sprite.picture)
    entity.anchorPoint = AxisOrigin.TopLeft
    entity:configureAnimation(sprite.frameCount)
    entity.size = Size(sprite.frameWidth, sprite.frameHeight)
    entity.currentFrame = frame
    return entity
end

local black = Canvas(Size(width, height))
black.penColor = Color(0, 0, 0, 255)
black:fillRect(Rect(0, 0, width, height))
black:rebuildEntityTexture()

local function blackLayer()
    local layer = SceneEntity(black)
    layer.anchorPoint = AxisOrigin.TopLeft
    return layer
end

local starSprite = assert(SpriteIndex.load(700))
local artGeneration = SpriteIndex.generation
local function buildSystem(target)
    local layer = zoomFlight(blackLayer())
    layer.size = Size(viewWidth, viewHeight)
    local stars, planets = {}, {}
    -- Repeat a system-seeded field of one-pixel stars as the camera follows the ship.
    local seed = target.id
    local function fraction()
        seed = seed * 48271 % 2147483647
        return seed / 2147483647
    end
    -- 120 stars over the original's 688 x 624 view; a larger view keeps the same density.
    local starCount = math.min(2000, math.max(120, math.floor(120 * viewWidth * viewHeight / (688 * 624) + 0.5)))
    for i = 1, starCount do
        local frame = (i - 1) % starSprite.frameCount
        local entity = makeSprite(starSprite, frame)
        layer:addChildEntity(entity)
        stars[i] = { entity = entity, x = fraction(), y = fraction(), parallax = frame == 0 and 0.75 or 0.35 }
    end

    for _, object in ipairs(target.objects) do
        local fields = object.fields
        local sprite = assert(SpriteIndex.load(300 + fields.Type))
        local entity = makeSprite(sprite, 0)
        layer:addChildEntity(entity)
        planets[object.id] = { entity = entity, sprite = sprite, x = fields.xPos, y = fields.yPos }
    end
    return layer, stars, planets
end

local layer, stars, planets = buildSystem(system)
local worldIndex = scene:addEntity(layer)
-- WP6.34: jettisoned cargo pods, above the planets and below the asteroids.
FlightJettison.podLayer = zoomFlight(FlightAsteroids.newLayer())
scene:addEntity(FlightJettison.podLayer)
-- WP6.33: the asteroids drift above the planets and below the ships.
local asteroidLayer = zoomFlight(FlightAsteroids.newLayer())
scene:addEntity(asteroidLayer)
local trafficCanvas = Canvas(Size(1, 1))
local function makeTrafficLayer()
    local entity = zoomFlight(SceneEntity(trafficCanvas))
    entity.anchorPoint = AxisOrigin.TopLeft
    return entity
end
local emptyTrafficLayer = makeTrafficLayer()
local shownTrafficLayer = emptyTrafficLayer
local trafficLayerIndex = scene:addEntity(emptyTrafficLayer)
-- The physics body lives on a hidden carrier entity, so a shipyard purchase can swap the visible sprite
-- without replacing the body that flight and the checks hold.
local carrier = zoomFlight(makeSprite(shipSprite, 0))
carrier.hidden = true
scene:addEntity(carrier)
local ship = zoomFlight(makeSprite(shipSprite, 0))
local shipIndex = scene:addEntity(ship)
local body = FlightMotion.attach(carrier.body)
body.collisionType = 1
body.hasInertia = true
local function applyShipStats(replaceCondition)
    shipStats = OutfitRules.shipStats(outfits, shipClass, flightStatus.outfits)
    local existing = not replaceCondition and flightStatus.condition
    flightStatus.condition = DamageRules.new(shipClass, { player = true, stats = shipStats,
        pool = existing and existing.pool or nil, snapshot = flightStatus })
    flightStatus.shields, flightStatus.armor = flightStatus.condition.shields, flightStatus.condition.armor
    body.collisionType = 1
    FlightMotion.applyStats(body, shipClass, shipStats, not flightStatus.strict)
end
applyShipStats()
body.rotation = Angle(270) -- Kestrel 0 faces right. Override frame 0 faces up.
if flightStatus.portId then
    local port = planets[flightStatus.portId]
    body.position = Point(port.x, port.y)
else
    local home = system.navDefaults[1] and planets[system.navDefaults[1].id]
    body.position = home and Point(home.x, home.y + home.sprite.frameHeight / 2 + shipSprite.frameHeight) or Point(0, 0)
end

Preferences.bind()

local function loadCue(id)
    local reference = Resource.Descriptor.typedIdentified("snd ", id)
    assert(reference:valid(), "Missing Override sound " .. id)
    return Legacy.Macintosh.Sound(reference)
end

-- WP6.9: the original plays no thrust sound (snd 200-263 are weapon sounds, PowerPC 0x10052D68).
local sounds = { warpUp = loadCue(128), warpOut = loadCue(130) }
-- WP6.15: the forklift egg. 0x10046348 plays snd 3000 only when it installs the forklift.
local function unlockForklift()
    if not OutfitRules.unlockForklift(flightStatus) then return false end
    sounds.forklift = sounds.forklift or loadCue(OutfitRules.forklift.sound)
    sounds.forklift:play()
    return true
end
local traffic = FlightTraffic.new({ width = viewWidth, height = viewHeight, makeSprite = makeSprite, makeLayer = makeTrafficLayer,
    showLayer = function(entity)
        shownTrafficLayer = entity or emptyTrafficLayer
        scene:replaceEntity(trafficLayerIndex, shownTrafficLayer)
    end,
    ships = ships.ships, governments = legal.governments, outfits = outfits,
    persons = FlightTraffic.loadPersons(),
})
traffic.damage = FlightDamage.new(traffic, flightStatus, legal, body)
-- WP6.14: a press on the full-screen world layer is queued while flight is running, and the flight update
-- applies it. Every entity under the pointer gets the event, so dialogs above flight pause it first.
local landed -- also the spaceport's state, below
local flightClick
local function listenForClicks(entity)
    entity:onMouseDown(function(event)
        if Preferences.data.mouseSelect and not traffic.paused and not landed then
            flightClick = { x = event.location.x, y = event.location.y }
        end
    end)
end
listenForClicks(layer)
traffic.cloak = FlightCloak.new(flightStatus, function() traffic.damage:syncPlayer() end, loadCue)
-- WP4.1: the player's weapons. Their layer sits above the ships and below the combat panel.
local weapons = FlightWeapons.new({ traffic = traffic, pilot = flightStatus, body = body, outfits = outfits,
    legal = legal, makeSprite = makeSprite, width = viewWidth, height = viewHeight, asteroidLayer = asteroidLayer,
    podLayer = FlightJettison.podLayer,
    ship = function() return shipClass, shipStats, shipSprite end })
weapons.onPlayerShot = function() traffic.cloak:stop() end
scene:addEntity(zoomFlight(weapons.layer))
local planetBox, shipBox = FlightTargetBox.new(scene, zoomFlight, viewWidth, viewHeight), FlightTargetBox.new(scene, zoomFlight, viewWidth, viewHeight)
traffic.weapons = weapons
-- WP4.3c: the AI flies the other ships and fires their weapons. The damage, combat panel, boarding and
-- spawn checks stage still ships in live traffic, and the named pilot check compares exact saves after a
-- flight (the AI changes escorts' fuel), so they run without it; ai_check.lua covers the AI.
if not (damageCheckMode or combatPanelCheckMode or spawnCheckMode or namedCheckMode
    or os.getenv("EVO_BOARDING_CHECK")) then
    traffic.ai = FlightAI.new({ traffic = traffic, pilot = flightStatus, body = body, legal = legal, galaxy = galaxy,
        classes = ships.ships, persons = traffic.rules.data.persons, weapons = weapons, missions = missionCatalog.missions,
        cry = FlightCommunications.hook(traffic, "cry"), quote = FlightCommunications.hook(traffic, "quote"),
        message = FlightCommunications.hook(traffic, "message"), scan = FlightCommunications.hook(traffic, "scan"),
        playerShip = function() return shipClass, shipStats end, playerJumping = function() return traffic.damage.playerJumping() end,
        playerTarget = function() return traffic.panel and traffic.panel.target end,
        playerCloaked = function() return flightStatus.playerCloaked == true end, scene = scene })
    traffic.damage.onProvoked = function(...) traffic.ai:react(...) end
end
local function exploding(target)
    return target == flightStatus and { body = body, sprite = shipSprite } or target
end
traffic.damage.onSmallExplosion = function(target) weapons:shipBreakup(exploding(target)) end
traffic.damage.onExplosion = function(target) weapons:shipExplodes(exploding(target)) end
-- OpenGL forwards the Backslash character even when its key-down mapping is absent.
-- A key that a dialog takes (Escape closing it) must not also leave flight in the same frame. The leave key
-- must be released first, also after Enter Ship. (FlightExit holds this flight's state: the frame function is
-- at Lua's upvalue limit.)
FlightExit.held = true
local function flightKeys(event)
    if FlightExit.bible then FlightExit.bible.key(event) FlightExit.held = true return end
    if FlightExit.mapKeys and FlightExit.mapKeys(event) then FlightExit.held = true return end
    if FlightExit.dialogKeys and FlightExit.dialogKeys(event) then FlightExit.held = true return end
    if FlightExit.naming then FlightExit.naming.key(event) FlightExit.held = true return end
    if traffic.boarding and traffic.boarding:key(event) then FlightExit.held = true return end
    if traffic.comms and traffic.comms:key(event) then FlightExit.held = true return end
    if Preferences.ui and Preferences.ui.key(event) then FlightExit.held = true return end
    if debugUI.console and debugUI.console:key(event) then FlightExit.held = true return end
    if FlightExit.portKeys and FlightExit.portKeys(event) then return end
    if event:hasType(Event.Type.KeyTyped) and event.character == 92 and not scene:keyDown(Key.BackSlash) then
        Preferences.backslashUntil = scene.currentTime + 1 / 30
    end
end
scene:onKeyEvent(CrashLog.guard(flightKeys))
local jumpHeld, cycleHeld = false, false
local visibleDestinations = {}
-- The hyperspace route: route[1] is the destination. The map plans longer routes.
local route = {}
local warp, stellarTarget
traffic.damage.playerJumping = function() return warp ~= nil end
traffic.damage.playerClass = function() return shipClass end
scene:onClose(function()
    for _, sound in pairs(sounds) do sound:stop() end
    traffic.panel:stop()
    traffic:clear()
end)

-- WP6.38: the navigation system has one mode at a time, as the original's (CombatPanel.nav). A selected stellar means
-- Stellar Navigation, so a new destination clears it. The route itself is kept in every mode, like the original's.
local function setRoute(ids)
    for index = #route, 1, -1 do route[index] = nil end
    for index, id in ipairs(ids) do route[index] = id end
    if route[1] then stellarTarget, traffic.panel.nav = nil, "hyperspace" end
end

local function updateDestinations()
    visibleDestinations = {}
    for _, link in ipairs(system.links) do
        local destination = galaxy.systems[link.systemId]
        if Galaxy.isVisible(destination, flightStatus.tracker.state) then
            visibleDestinations[#visibleDestinations + 1] = destination
        end
    end
    -- Override manual, "Exploring": after each jump of a planned route the next system becomes the
    -- destination. A route that no longer starts with a visible link of this system is dropped.
    if route[1] == system.id then table.remove(route, 1) end
    if route[1] and not StarMap.linked(galaxy, system.id, route[1], flightStatus.tracker.state) then setRoute({}) end
    -- The original turns the system off on arrival, unless the route goes on (PowerPC 0x10034B90).
    traffic.panel.nav = route[1] and "hyperspace" or nil
end

-- Returns the panel's text, and the reason for the Jump key's message.
local function jumpBlocker()
    if flightStatus.condition.dying then return "Breaking up" end
    if not route[1] then return "Select a destination", "destination" end
    if flightStatus.fuel < Hyperspace.fuelPerJump then return "Insufficient fuel", "fuel" end
    local position = body.position
    if Galaxy.hasNoJumpZone(system) and not Galaxy.outsideNoJumpZone(position.x, position.y, shipStats.noJumpRadius) then
        return "Fly beyond " .. Outfitter.grouped(shipStats.noJumpRadius) .. " px", "close"
    end
end

local function render()
    -- WP6.18: the camera and the ships are drawn between the last two game steps (flight_smooth.lua).
    local camera = FlightSmooth.camera(body.motion)
    for _, star in ipairs(stars) do
        star.entity.position = Point(math.floor((star.x * viewWidth - camera.x * star.parallax) % viewWidth),
                                     math.floor((star.y * viewHeight - camera.y * star.parallax) % viewHeight))
    end
    for _, planet in pairs(planets) do
        planet.entity.position = Point(viewWidth / 2 + planet.x - camera.x - planet.sprite.frameWidth / 2,
                                       viewHeight / 2 + planet.y - camera.y - planet.sprite.frameHeight / 2)
    end
    ship.position = Point((viewWidth - shipSprite.frameWidth) / 2, (viewHeight - shipSprite.frameHeight) / 2)
    ship.hidden = flightStatus.condition ~= nil and flightStatus.condition.destroyed
    ship.currentFrame = SpriteIndex.frameForHeading(shipSprite, FlightSmooth.heading(body.motion))
    traffic:render(camera)
    weapons:render(camera)
    -- Port addition: boxes on the selected planet and the targeted ship.
    -- Hidden while landed, when the spaceport screens cover the flight.
    local planet = not landed and stellarTarget and planets[stellarTarget.id]
    planetBox:show("planet", planet and planet.entity, planet and planet.sprite)
    local target = traffic.panel.target
    local live = not landed and target and target.entity and not target.removed and target.sprite
    shipBox:show(live and FlightTargetBox.kind(true, target), live and target.entity, live and target.sprite)
end

-- WP6.29: the HD Remaster was switched in Preferences, here or on the Main Screen. Everything in the flight that
-- keeps a picture loads it again.
function FlightExit.refreshArt()
    if artGeneration == SpriteIndex.generation then return end
    artGeneration = SpriteIndex.generation
    starSprite, shipSprite = assert(SpriteIndex.load(700)), assert(SpriteIndex.load(shipClass.id))
    local nextLayer, nextStars, nextPlanets = buildSystem(system)
    scene:replaceEntity(worldIndex, nextLayer)
    listenForClicks(nextLayer)
    layer, stars, planets = nextLayer, nextStars, nextPlanets
    ship = zoomFlight(makeSprite(shipSprite, 0))
    scene:replaceEntity(shipIndex, ship)
    traffic:refreshArt(FlightSmooth.camera(body.motion))
    weapons:refreshArt()
    traffic.panel:refreshArt()
    if landed then landed.refreshArt() end
    print("HD_REMASTER " .. (SpriteIndex.hd and "on" or "off"))
end

local function setSystem(destination, position, heading)
    traffic:clear()
    local nextLayer, nextStars, nextPlanets = buildSystem(destination)
    scene:replaceEntity(worldIndex, nextLayer)
    listenForClicks(nextLayer)
    layer, stars, planets = nextLayer, nextStars, nextPlanets
    system, stellarTarget = destination, nil
    flightStatus.systemId = system.id
    flightStatus.explored[system.id] = true
    body.position = position
    body.rotation = heading
    body:halt()
    body.motion.smoothFrame = nil
    updateDestinations()
    render()
    Kestrel.setGameWindowTitle(system.name .. " | Escape Velocity Override")
end

-- Port heading (0 = up) from a Kestrel angle (0 = right).
local function portHeading(angle) return math.floor(angle.degrees + 90.5) % 360 end

-- frame: the game step's frame number, or nil when no game step is due.
local function updateWarp(jump, cycle, frame)
    local startJump, nextDestination = jump and not jumpHeld, cycle and not cycleHeld
    jumpHeld, cycleHeld = jump, cycle
    if warp then
        -- WP6.10: the original's jump-out, a step at a time (Hyperspace.jumpStep). No fade: the camera
        -- follows the pushed ship, so the stars race past.
        local result = frame and Hyperspace.jumpStep(warp.jump, body.motion, body.rates, frame, scene.currentTime)
        if result then
            local motion = body.motion
            body.physics.rotation = Angle((motion.heading - 90) % 360)
            body.physics.position = Point(motion.x, motion.y)
        end
        if result == "start" then
            -- 0x10060928: Warp Up plays at the drive's rate m, so it ends as the jump does (500 / m ticks).
            sounds.warpUp:playAtRate(warp.jump.m)
        elseif result == "exit" then
                sounds.warpUp:stop()
                local hired = traffic.hired
                if hired then hired:jump() end
                setSystem(warp.destination, warp.position, warp.heading)
                PilotStats.add(flightStatus, "jumps")
                flightStatus.fuel = flightStatus.fuel - Hyperspace.fuelPerJump
                trade:advanceDays(flightStatus, Hyperspace.travelDays(shipClass.fields.Mass, shipStats.jumpDays))
                -- Missions past their deadline fail; AvailRandom is rolled again on arrival (Bible, mïsn).
                local due, texts = missionCatalog:advanceDay(flightStatus)
                debugUI.showTexts(texts)
                missionCatalog:rollArrival(flightStatus, function(n) return missionRandom(n) end)
                -- The player arrives at top speed along the heading, and flies on at once.
                local speed, radians = body.rates.speed, math.rad(body.motion.heading)
                body.motion.vx, body.motion.vy = math.sin(radians) * speed, -math.cos(radians) * speed
                traffic:enter(system, body.position, flightStatus)
                traffic.messages:arrived(system)
                if #due > 0 then traffic.messages:show(FlightMessageRules.timeLimit, FlightMessageRules.messageFrames, "refuse") end
                warp = nil
                sounds.warpOut:play()
        end
        return true
    end
    if nextDestination and #visibleDestinations > 0 then
        local index = 0
        for position, destination in ipairs(visibleDestinations) do
            if destination.id == route[1] then index = position end
        end
        setRoute({ visibleDestinations[index % #visibleDestinations + 1].id })
    end
    local blocked, reason = jumpBlocker()
    -- Port choice: the Jump key works in every mode, and shows where the ship is going.
    if startJump and route[1] then stellarTarget, traffic.panel.nav = nil, "hyperspace" end
    if startJump and blocked then traffic.messages:jump(false, reason) end
    if startJump and not blocked then
        traffic.messages:jump(true)
        local destination = galaxy.systems[route[1]]
        local position, heading = Hyperspace.arrival(system, destination)
        warp = { destination = destination, position = position, heading = heading,
            jump = Hyperspace.startJump(portHeading(heading), Hyperspace.multiplier(shipClass.fields.Flags)) }
        traffic.cloak:stop()
        -- The system carries on during the jump-out: other ships keep moving, attacking and firing until the
        -- player leaves (port bug fixed 2026-12-14: traffic used to pause here, freezing every hostile).
        return true
    end
    return false
end

FontManager.defaultFont = FontManager.addFont(Font.namedFont("Arimo", 16))
traffic.panel = CombatPanel.new(scene, width, height, outfits, loadCue)
local readouts = traffic.panel.readouts

local closedPortLayer = blackLayer()
closedPortLayer.hidden = true
local portIndex = scene:addEntity(closedPortLayer)
local pendingPortAction
local flightClock = {}
local landHeld, launchHeld = false, false

local closedExchangeLayer = blackLayer()
closedExchangeLayer.hidden = true
local exchangeIndex = scene:addEntity(closedExchangeLayer)
local exchangeView
local closedOutfitterLayer = blackLayer()
closedOutfitterLayer.hidden = true
local outfitterIndex = scene:addEntity(closedOutfitterLayer)
local outfitterView
local closedShipyardLayer = blackLayer()
closedShipyardLayer.hidden = true
local shipyardIndex = scene:addEntity(closedShipyardLayer)
local shipyardView
-- The mission, news and player screens share a slot. Texts and bar offers sit above them.
local closedMissionLayer = blackLayer()
closedMissionLayer.hidden = true
local missionIndex = scene:addEntity(closedMissionLayer)
local missionView, missionKind
local closedTextLayer = blackLayer()
closedTextLayer.hidden = true
local textIndex = scene:addEntity(closedTextLayer)
local textView
-- Queued texts ({ text = ... }) and bar offers ({ offer = ... }), shown one at a time.
local missionTexts = {}

-- The map sits above the flight and the spaceport. A closed map is swapped out of the scene, because
-- children of a hidden entity still receive mouse events.
local closedMapLayer = blackLayer()
closedMapLayer.hidden = true
local mapIndex = scene:addEntity(closedMapLayer)
local mapView, mapHeld, pausedVelocity = nil, false, nil
local infoHeld = false
-- WP6.17: the message log, in its own slot above the flight, opened with L.
local closedLogLayer = blackLayer()
closedLogLayer.hidden = true
local logIndex = scene:addEntity(closedLogLayer)
local playerUI = { held = false, newsRandom = CommodityTrade.randomSource(os.time()) }
-- The log's state lives in playerUI: the flight update is at LuaJIT's limit of 60 upvalues.
local logUI = { held = {} }
playerUI.log = logUI

-- Override manual, "Troubleshooting": the game pauses while a dialog is open. Flight stops with the
-- ship's velocity kept for when the map closes.
local function pauseFlight()
    flightClick = nil
    traffic:setPaused(true)
    if not landed then
        pausedVelocity = body.velocity
        body:halt()
    end
end

local function resumeFlight(velocity)
    traffic:setPaused(false)
    velocity = velocity or pausedVelocity
    if velocity then
        -- The force API updates both the velocity and the speed used by flight and docking.
        body:applyForce(velocity, true)
    end
    pausedVelocity = nil
end

local function openMap(options)
    if mapView or exchangeView or outfitterView or shipyardView or missionView or textView or warp then return end
    options = options or {}
    mapView = StarMap.open({
        galaxy = galaxy, pilot = flightStatus, route = route, width = width, height = height,
        revealAll = options.revealAll, missions = missionCatalog.missions,
        -- The map edits the route itself; a destination chosen there turns the panel to hyperspace, as setRoute does.
        onRoute = function() if route[1] then stellarTarget, traffic.panel.nav = nil, "hyperspace" end end,
        items = { outfit = outfits.outfits, ship = ships.ships, commodity = trade.commodities,
                  special = trade.special and trade.special.goods },
        standing = function(mapSystem)
            return legal:mapStanding(flightStatus, mapSystem, function(object)
                return CommunicationsRules.dominated(flightStatus, object)
            end)
        end,
    })
    scene:replaceEntity(mapIndex, mapView.layer)
    FlightExit.mapKeys = function(event) return MapTools.key(mapView, event) end
    pauseFlight()
    return mapView
end

local function closeMap()
    if not mapView then return end
    scene:replaceEntity(mapIndex, closedMapLayer)
    FlightExit.mapKeys = nil
    mapView = nil
    resumeFlight()
end

function logUI.close()
    if not logUI.view then return end
    scene:replaceEntity(logIndex, closedLogLayer)
    logUI.view = nil
    resumeFlight()
end

function logUI.open()
    if logUI.view or mapView or exchangeView or outfitterView or shipyardView or missionView or textView or warp or landed
       or #missionTexts > 0 then return end
    logUI.view = MessageLog.openView({ width = flightWidth, height = height, log = MessageLog.session,
        onToggleCaptions = function() MessageLog.saveSetting(saves, saves:file("captions").path, not MessageLog.captionsOn) end })
    scene:replaceEntity(logIndex, logUI.view.layer)
    pauseFlight()
    return logUI.view
end

-- An edge-triggered key, with repeat for the scrolling keys.
function logUI.edge(name, key, repeats)
    local down = scene:keyDown(key)
    local held = logUI.held[name] or 0
    logUI.held[name] = down and held + 1 or 0
    return down and (held == 0 or (repeats and held > 15 and held % 3 == 0))
end

local function targetStellar(position)
    if stellarTarget then return stellarTarget end
    local nearest, bestDistance
    for _, object in ipairs(system.objects) do
        local dx, dy = position.x - object.fields.xPos, position.y - object.fields.yPos
        local distance = dx * dx + dy * dy
        if not bestDistance or distance < bestDistance then
            nearest, bestDistance = object, distance
        end
    end
    return nearest
end

local function requestPortAction(action)
    -- Spaceport buttons beneath another dialog still see its clicks.
    if landed and not pendingPortAction and not (debugUI.console and debugUI.console.open)
       and not mapView and not exchangeView and not outfitterView
       and not shipyardView and not missionView and not textView then
        pendingPortAction = action
    end
end

-- backup is set by the landing save only, so the five backups are five landings (WP6.16).
local function savePilot(backup)
    if not saveEnabled then return saveNotice end
    BibleRules.observeOwned(BibleDialog.catalog, flightStatus)
    traffic:snapshotCapturedEscorts()
    if traffic.hired then traffic.hired:snapshotFuel() end
    trade:refreshNews(flightStatus)
    local saved, problem, backupProblem = PilotSave.write(saves, slot,
        traffic.comms and traffic.comms:saveState() or flightStatus, decodePilot, false, backup == true)
    if backupProblem then io.stderr:write("Pilot backup failed. " .. tostring(backupProblem) .. "\n") end
    if saved then
        saveNotice = nil
        flightStatus.migratedMissionNames = nil
    else
        saveNotice = "Pilot save failed"
        io.stderr:write(saveNotice .. ". " .. tostring(problem) .. "\n")
        if traffic.comms and not landed then traffic.comms:showNotice(saveNotice .. ".", 360) end
    end
    return saveNotice
end

local function updateExchange()
    if CommodityExchange.update(exchangeView, savePilot, saveNotice, { alt = scene:keyDown(Key.LeftAlt) or exchangeView.forceAlt }) then
        scene:replaceEntity(exchangeIndex, closedExchangeLayer)
        if exchangeView.mapIntelChanged then savePilot() end
        exchangeView = nil
        Spaceport.update(landed, flightStatus, shipStats, saveNotice)
        Kestrel.setGameWindowTitle(landed.object.name .. " | Spaceport")
    end
end

-- The checks pass a fixture ship or pilot and the debug offer. The game opens it with the defaults.
local function openOutfitter(ship, everything, pilot)
    if everything == nil then everything = offerEverything or Cheats.offersEverything("outfits", landed.object) end
    outfitterView = Outfitter.open({
        rules = outfits, pilot = pilot or flightStatus, ship = ship or shipClass, object = landed.object,
        galaxy = galaxy, legal = legal, width = flightWidth, height = height, everything = everything,
        onDisplay = not pilot and not everything and function(id)
            BibleRules.observe(BibleDialog.catalog, flightStatus, "outfit", id)
        end or nil,
    })
    if not pilot and not everything and MapIntel.observeStock(flightStatus, landed.object.id, "outfit", outfitterView.list) then
        savePilot()
    end
    scene:replaceEntity(outfitterIndex, outfitterView.layer)
    Kestrel.setGameWindowTitle(landed.object.name .. " | Outfitter")
    return outfitterView
end

local function updateOutfitter()
    -- Kestrel exposes only the left Shift and Control keys to Lua.
    local input = { shift = scene:keyDown(Key.LeftShift), control = scene:keyDown(Key.LeftControl),
                   alt = scene:keyDown(Key.LeftAlt) or outfitterView.forceAlt }
    local function changed()
        applyShipStats()
        return savePilot()
    end
    if Outfitter.update(outfitterView, input, changed, saveNotice) then
        scene:replaceEntity(outfitterIndex, closedOutfitterLayer)
        outfitterView = nil
        Spaceport.update(landed, flightStatus, shipStats, saveNotice)
        Kestrel.setGameWindowTitle(landed.object.name .. " | Spaceport")
    end
end

-- Replace the ship record, visible sprite and every stat read from it.
local function setPlayerShip(newShip)
    shipClass = newShip
    flightStatus.shipName = flightStatus.customShipName or newShip.name
    shipSprite = assert(SpriteIndex.load(newShip.id))
    ship = zoomFlight(makeSprite(shipSprite, 0))
    scene:replaceEntity(shipIndex, ship)
    applyShipStats(true)
    render()
end

-- The checks pass a fixture pilot and ship, and the debug offer. The game opens it with the defaults.
local function openShipyard(everything, pilot, currentShip)
    if everything == nil then everything = offerEveryShip or Cheats.offersEverything("ships", landed.object) end
    shipyardView = Shipyard.open({
        rules = ships, pilot = pilot or flightStatus, ship = currentShip or shipClass, object = landed.object,
        width = flightWidth, height = height, everything = everything, clock = function() return scene.currentTime end,
        onDisplay = not pilot and not everything and function(id)
            BibleRules.observe(BibleDialog.catalog, flightStatus, "ship", id)
        end or nil,
        -- WP6.1d: the original asks for the new ship's name before buying (CODE 5 0x005045BC-0x00504678):
        -- "Please name your new <long name>:", defaulting to the short name, a space and three random digits
        -- 1-9, at most 20 characters; Cancel buys nothing. The checks open the shipyard without it.
        nameShip = not pilot and function(newShip)
            local default = newShip.shortName:sub(1, 19) .. " "
            for _ = 1, 3 do default = default .. tostring(math.random(1, 9)) end
            local naming = CaptureDialog.rename(width, height, default, loadCue(150),
                "Please name your new " .. newShip.longName .. ":")
            if FlightExit.namingIndex then scene:replaceEntity(FlightExit.namingIndex, naming.layer)
            else FlightExit.namingIndex = scene:addEntity(naming.layer) end
            FlightExit.naming = naming
        end or nil,
    })
    if not pilot and not everything and MapIntel.observeStock(flightStatus, landed.object.id, "ship", shipyardView.list) then
        savePilot()
    end
    scene:replaceEntity(shipyardIndex, shipyardView.layer)
    Kestrel.setGameWindowTitle(landed.object.name .. " | Shipyard")
    return shipyardView
end

local function updateShipyard()
    local function purchased(newShip)
        if shipyardView.pilot ~= flightStatus then return saveNotice end
        setPlayerShip(newShip)
        return savePilot()
    end
    local naming = FlightExit.naming
    if naming then
        if not naming.action then return end
        local hidden = SceneEntity(Canvas(Size(1, 1)))
        hidden.hidden = true
        scene:replaceEntity(FlightExit.namingIndex, hidden)
        FlightExit.naming = nil
        if naming.action == "ok" then Shipyard.buy(shipyardView, purchased, saveNotice, naming.name)
        else shipyardView.actions = {} end
        return
    end
    if Shipyard.update(shipyardView, purchased, saveNotice) then
        scene:replaceEntity(shipyardIndex, closedShipyardLayer)
        shipyardView = nil
        Spaceport.update(landed, flightStatus, shipStats, saveNotice)
        Kestrel.setGameWindowTitle(landed.object.name .. " | Spaceport")
    end
end

local function showMissionTexts(texts)
    for index, text in ipairs(texts) do
        missionTexts[#missionTexts + 1] = { text = text, record = texts.records and texts.records[index] }
    end
end
debugUI.showTexts = showMissionTexts

-- Offers are rolled once per landing, so leaving and reopening the computer shows the same list.
local function rollPortOffers(port)
    local random = function(n) return missionRandom(n) end
    port.computerOffers = {}
    if port.services.missions then
        port.computerOffers = missionCatalog:offers(port.object, flightStatus, MissionRules.locations.computer, random,
            CommodityTrade.missionFreeHold(flightStatus, shipStats.Holds))
    end
    port.barOffer = nil
    if port.services.bar then
        port.barOffer = MissionRules.barOffer(
            missionCatalog:offers(port.object, flightStatus, MissionRules.locations.bar, random, 0), random)
    end
end

local function acceptMission(offer, bypassAvailability, onAnswer)
    local instance, result = missionCatalog:accept(offer, flightStatus, shipStats.Holds, bypassAvailability, missionRandom)
    if not instance then return nil, result end
    showMissionTexts(result)
    if onAnswer then onAnswer(instance) end
    savePilot()
    return instance
end

local function abortMission(instanceId)
    local ok, result = missionCatalog:abort(flightStatus, instanceId)
    if ok then showMissionTexts(result) end
    if landed then savePilot() end
end

local function openMissionDialog(kind, view, title)
    missionView, missionKind = view, kind
    scene:replaceEntity(missionIndex, view.layer)
    if title and landed then Kestrel.setGameWindowTitle(landed.object.name .. " | " .. title) end
    return view
end

-- WP6.24: keys in Player Info (S: statistics) and Mission Info (J: journal, M: the mission's map flag), only
-- while no mission text is over them.
FlightExit.dialogKeys = function(event)
    if not missionView or textView or #missionTexts > 0 or not event:hasType(Event.Type.KeyDown) then return false end
    if missionKind == "player" and missionView.rows and event.key == Key.S then
        missionView.actions[#missionView.actions + 1] = "stats"
        return true
    elseif missionKind == "info" and (event.key == Key.J or event.key == Key.M) then
        missionView.actions[#missionView.actions + 1] = { action = event.key == Key.J and "journal" or "map" }
        return true
    end
    return false
end

local function closeMissionDialog()
    scene:replaceEntity(missionIndex, closedMissionLayer)
    missionView, missionKind = nil, nil
    resumeFlight()
    if landed then
        Spaceport.update(landed, flightStatus, shipStats, saveNotice)
        Kestrel.setGameWindowTitle(landed.object.name .. " | Spaceport")
    end
end

-- Override manual, "Basic Missions": I shows the active missions. Flight pauses, as for the map.
local function openMissionInfo()
    if mapView or exchangeView or outfitterView or shipyardView or missionView or textView or warp then return end
    openMissionDialog("info", MissionDialogs.openInfo({ rules = missionCatalog, pilot = flightStatus,
        date = PilotCalendar.current(flightStatus), width = flightWidth, height = height,
        journal = {
            galaxy = galaxy, today = flightStatus.days,
            cargoName = function(typeId) return missionCatalog.cargoNames[typeId + 1] end,
            dateText = function(day) return PilotCalendar.deadline(flightStatus, day) end,
            carriedTons = function(instance) return missionCatalog:carriedTons(instance) end,
            flag = function(instance)
                return next(StarMap.missionMarks(galaxy, { instance }, missionCatalog.missions, flightStatus.tracker.state))
            end,
        } }), "Mission Info")
    pauseFlight()
    return missionView
end

function playerUI.openBible()
    if missionKind ~= "player" or not OriginalBehaviour.portOptIn("overrideBible") then return end
    playerUI.info = missionView
    BibleRules.observeOwned(BibleDialog.catalog, flightStatus)
    FlightExit.bible = BibleDialog.open(BibleDialog.catalog, flightStatus, Display.layout.width, Display.layout.height)
    openMissionDialog("bible", FlightExit.bible, "Override Bible")
    if BibleCheck then BibleCheck.flightDialog = FlightExit.bible end
end

function playerUI.open()
    if missionView or textView or warp then return end
    openMissionDialog("player", PilotDialogs.openInfo({ pilot = flightStatus, stats = shipStats, ship = shipClass,
        system = system, legal = legal, trade = trade, catalog = outfits, missions = missionCatalog,
        width = flightWidth, height = height, openBible = playerUI.openBible }), "Player Info")
    if BibleCheck then BibleCheck.playerInfo = missionView end
    pauseFlight()
end

function playerUI.press(down)
    local pressed = down and not playerUI.held
    playerUI.held = down
    return pressed
end

function playerUI.openNews()
    trade:refreshNews(flightStatus)
    playerUI.bar = missionView
    local pages = PilotNews.select(news, trade, flightStatus, function(limit)
        return math.floor(playerUI.newsRandom() * limit) + 1
    end)
    openMissionDialog("news", PilotDialogs.openNews(width, height, pages), "News")
end

local function closeText()
    scene:replaceEntity(textIndex, closedTextLayer)
    textView = nil
end

-- Shows the next queued text or bar offer, and handles its buttons. Returns false when nothing is queued.
local function updateMissionTexts(enter)
    if not textView then
        local nextText = table.remove(missionTexts, 1)
        if not nextText then return false end
        local offer = nextText.offer
        textView = MissionDialogs.openText({
            text = offer and offer.description or nextText.text, offer = offer ~= nil, width = flightWidth, height = height,
            refusable = offer and bit.band(offer.mission.fields.Flags, MissionRules.flags.cannotRefuse) == 0,
            name = nextText.bypassAvailability and offer.name,
        })
        textView.offer = offer
        textView.bypassAvailability, textView.onAnswer = nextText.bypassAvailability, nextText.onAnswer
        if offer then
            missionCatalog:report(flightStatus, "offer", offer, nextText.source or (nextText.bypassAvailability and "debug" or "bar"))
            if textView.name then missionCatalog:report(flightStatus, "text", offer, "name", nil, textView.name) end
            missionCatalog:report(flightStatus, "text", offer, "description", offer.descriptionId, offer.description)
        elseif nextText.record then
            local record = nextText.record
            missionCatalog:report(flightStatus, "text", record.view, record.field, record.id, nextText.text)
        end
        scene:replaceEntity(textIndex, textView.layer)
        return true
    end
    local pressed = MissionDialogs.updateText(textView, { enter = enter })
    if not pressed then return true end
    local offer, bypassAvailability, onAnswer = textView.offer, textView.bypassAvailability, textView.onAnswer
    closeText()
    if offer then
        if landed and landed.barOffer == offer then landed.barOffer = nil end
        if pressed == "no" then
            local refusal, id = missionCatalog:refuse(offer, flightStatus)
            if refusal then table.insert(missionTexts, 1, { text = refusal, record = { view = offer, field = "RefuseText", id = id } }) end
            if onAnswer then onAnswer(false) end
            if landed or bypassAvailability or onAnswer then savePilot() end
        else
            local accepted, problem = acceptMission(offer, bypassAvailability, onAnswer)
            if not accepted then
                if onAnswer then onAnswer(false); savePilot() end
                if problem then table.insert(missionTexts, 1, { text = problem }) end
            end
        end
        if landed and bypassAvailability then rollPortOffers(landed) end
    end
    if traffic.comms.personOfferOpen and #missionTexts == 0 then
        traffic.comms.personOfferOpen = nil
        resumeFlight()
    end
    return true
end

-- Texts and bar offers are modal above every other dialog; clicks on them also reach the dialog beneath, so its
-- requests are dropped. Returns true while a mission dialog or text is up. close: I or Escape closes Mission Info.
local function updateMissionDialogs(enter, close, playerPressed, escape)
    if textView or #missionTexts > 0 then
        if missionView then missionView.actions = {} end
        updateMissionTexts(enter)
        return true
    end
    if not missionView then return false end
    local done
    if missionKind == "select" then
        done = MissionDialogs.updateSelect(missionView, acceptMission)
    elseif missionKind == "bar" then
        local action = MissionDialogs.updateBar(missionView)
        if action == "news" then playerUI.openNews() end
        -- PowerPC 0x10009EAC: under 1,000 credits, Gamble only sounds 153.
        if action == "gamble" and flightStatus.credits < SlotMachine.bets[4] then
            traffic.cloak.refuse:play()
        elseif action == "gamble" then
            playerUI.bar = missionView
            openMissionDialog("slots", SlotMachine.open(flightWidth, height, flightStatus, savePilot, loadCue), "Slot Machine")
        end
        if action == "escort" and EscortHireRules.hasRoom(flightStatus) then
            playerUI.bar = missionView
            openMissionDialog("hire", EscortHireDialog.open(flightWidth, height, flightStatus, landed.object, ships,
                function() return scene.currentTime end), "Hire Escort")
        end
        done = action == "leave"
    elseif missionKind == "hire" then
        if EscortHireDialog.update(missionView, enter, escape, function(class)
            local before = flightStatus.credits
            local count = 0
            for _ in pairs(flightStatus.escorts) do count = count + 1 end
            local id, problem = EscortHireRules.hire(flightStatus, class, landed.object, loadShip, count < 33)
            if id or flightStatus.credits ~= before then savePilot() end
            return id, problem
        end) then
            playerUI.bar.escort.alpha = EscortHireRules.hasRoom(flightStatus) and 1 or 0.4
            openMissionDialog("bar", playerUI.bar, "Spaceport Bar")
            playerUI.bar = nil
        end
    elseif missionKind == "slots" then
        if SlotMachine.update(missionView, enter or escape) then
            openMissionDialog("bar", playerUI.bar, "Spaceport Bar")
            playerUI.bar = nil
        end
    elseif missionKind == "news" then
        if PilotDialogs.update(missionView, enter or escape) then
            openMissionDialog("bar", playerUI.bar, "Spaceport Bar")
            playerUI.bar = nil
        end
    elseif missionKind == "bible" then
        if missionView.action == "done" then
            FlightExit.bible = nil
            if BibleCheck then BibleCheck.flightDialog = nil end
            playerUI.bibleClosing = escape
            openMissionDialog("player", playerUI.info, "Player Info")
            playerUI.info = nil
        end
    elseif missionKind == "player" then
        if not escape then playerUI.bibleClosing = nil end
        done = PilotDialogs.update(missionView, enter or playerPressed or (escape and not playerUI.bibleClosing))
        if done and BibleCheck then BibleCheck.playerInfo = nil end
    else
        local result, flagSystem = MissionDialogs.updateInfo(missionView, abortMission)
        if result == "map" then
            -- WP6.24: M in Mission Info shows the selected mission's flag on the map.
            closeMissionDialog()
            local map = openMap()
            local target = map and galaxy.systems[flagSystem]
            if target then
                map.selectedId, map.centerX, map.centerY = flagSystem, target.fields.xPos, target.fields.yPos
                map.dirty = true
            end
            return true
        end
        done = result or close
    end
    if done then closeMissionDialog() end
    return true
end

local function openSpaceport(object, isLanding)
    traffic.cloak:stop()
    local port = Spaceport.open(system, object, width, height, requestPortAction, function()
        return select(2, legal:status(flightStatus, object.fields.System))
    end, width - CombatPanelLayout.width)
    body:halt()
    local present = traffic.missionFlight and traffic.missionFlight:present()
    if isLanding and traffic.hired then traffic.hired:snapshotFuel() end
    traffic:clear()
    flightStatus.portId = object.id
    MapIntel.visit(flightStatus, object.id, port.services)
    if isLanding then
        if traffic.hired then traffic.hired:land(port.services.refuel) end
        -- WP6.27: the original has no repair button or string: landing at an inhabited stellar repairs the
        -- ship, and fuel is bought with Refuel Ship.
        if port.services.repair then
            flightStatus.armor, flightStatus.shields = shipStats.Armor, shipStats.Shield
            applyShipStats(true)
        end
        -- Auto-refueller (ModType 19): "arranges for the spaceport to refuel your ship... it still costs the
        -- same to top off your tanks". The Bible says the ModType is ignored; the outfit's description is the
        -- only record of the behaviour, so it buys the same fuel the Refuel Ship button would.
        if shipStats.autoRefueller and port.services.refuel and flightStatus.fuel < shipStats.Fuel then
            local amount, cost = Spaceport.refuelPurchase(flightStatus.fuel, shipStats.Fuel, flightStatus.credits,
                CommunicationsRules.dominated(flightStatus, object))
            flightStatus.fuel, flightStatus.credits = flightStatus.fuel + amount, flightStatus.credits - cost
        end
        -- Travel visits, cargo and completions come before the offers, whose bits they may change.
        showMissionTexts(missionCatalog:arrive(flightStatus, object, shipStats.Holds, present))
        savePilot(true)
    end
    rollPortOffers(port)
    Spaceport.update(port, flightStatus, shipStats, saveNotice)
    scene:replaceEntity(portIndex, port.layer)
    landed = port
    planetBox:show(nil)
    shipBox:show(nil)
    Kestrel.setGameWindowTitle(object.name .. " | Spaceport")
end

local function updateLanding(pressed)
    local activated = pressed and not landHeld
    landHeld = pressed
    if not activated or warp or landed or flightStatus.condition.dying then return end
    local position = body.position
    local object = targetStellar(position)
    stellarTarget = object
    -- WP6.39: a request that was granted isn't judged again.
    local comms = traffic.comms
    local refusal = object and (flightStatus.playerCloaked and FlightCloak.landingRefusal
        or not CommunicationsRules.awaiting(comms.clearance, object.id, traffic.epoch) and comms:landingRefusal(object)) or nil
    if object and not refusal and Spaceport.canLand(object) then
        local answer = comms:requestLanding(object)
        if answer == "asked" then return "Landing requested" end
        if answer and not Spaceport.approach(object, position, body.speed) then
            comms.cues.refuse:play()
            return "Waiting for clearance"
        end
    end
    local blocker = Spaceport.approach(object, position, body.speed, refusal)
    if blocker == FlightCloak.landingRefusal then traffic.cloak.refuse:play() end
    -- As the original does, for 250 frames with the clearance's sound (PowerPC 0x10027830). The cloak has its own sound.
    if blocker and blocker == refusal then
        traffic.comms:showNotice(blocker, 250, blocker ~= FlightCloak.landingRefusal and "reply" or nil)
    elseif blocker then
        -- WP6.38: these were on the panel. The original says them on the status line.
        local text, frames = FlightMessageRules.landing(blocker, object)
        if text then traffic.messages:show(text, frames, "refuse") end
    end
    if blocker then return blocker end
    openSpaceport(object, true)
end

local function recoverPilot(outcome)
    body:halt()
    setRoute({})
    traffic:clear()
    -- damage.md, "After the player's breakup": 240 frames after the breakup the original sets the leave-flight
    -- flag, so a death ends on the Main Screen. A Strict pilot is checkpointed dead first and can't enter its ship;
    -- any other is read back from its last save, and Enter Ship flies on from there. The escape pod's rescue lands
    -- at a spaceport instead. Flights started before the Main Screen is defined keep the in-flight recovery.
    if outcome ~= "rescue" and FlightExit.leave then
        local pilot
        if outcome == "strict" then
            local notice = DamageRules.finishPlayer(flightStatus, outcome, savePilot)
            if notice then io.stderr:write(tostring(notice) .. "\n") end
            pilot = flightStatus
        else
            local restored, problem = PilotSave.read(saves, slot, decodePilot)
            if not restored then io.stderr:write("Could not resume pilot. " .. tostring(problem) .. "\n") end
            pilot = restored
        end
        FlightExit.leaveFlight(pilot or false)
        return
    end
    if outcome == "strict" then
        local notice = DamageRules.finishPlayer(flightStatus, outcome, savePilot)
        showMissionTexts({ notice or "This Strict pilot is dead." })
        return
    end

    if outcome == "restore" then
        local restored, problem = PilotSave.read(saves, slot, decodePilot)
        if not restored then
            io.stderr:write("Could not resume pilot. " .. tostring(problem) .. "\n")
            showMissionTexts({ "Could not resume the last pilot save." })
            return
        end
        for key in pairs(flightStatus) do flightStatus[key] = nil end
        for key, value in pairs(restored) do flightStatus[key] = value end
        if debugUI.console then debugUI.console:bindPilot() end
        if flightStatus.migratedMissionNames then savePilot() end
    else
        local shuttle = ships.ships[128]
        flightStatus.shipId, flightStatus.systemId, flightStatus.portId = shuttle.id, 128, 128
        flightStatus.customShipName = nil
        local replacement = OutfitRules.stockLoadout(outfits, shuttle)
        local stats = OutfitRules.shipStats(outfits, shuttle, replacement)
        flightStatus.fuel, flightStatus.shields, flightStatus.armor = stats.Fuel, stats.Shield, stats.Armor
        flightStatus.cargo = {}
        trade:advanceDays(flightStatus, 3)
        local _, texts = missionCatalog:advanceDay(flightStatus)
        showMissionTexts(texts)
        for id, escort in pairs(flightStatus.escorts) do
            if escort.kind == "mission" and flightStatus.tracker:status(escort.instanceId) ~= "active" then
                flightStatus.escorts[id] = nil
            end
        end
        assert(PilotSave.refreshEscortHold(flightStatus, loadShip))
        -- Keep any mission cargo that fits. Release newest loads first if the Shuttle is smaller.
        local active = missionCatalog:active(flightStatus)
        for index = #active, 1, -1 do
            if CommodityTrade.missionFreeHold(flightStatus, stats.Holds) >= 0 then break end
            local id = active[index].instanceId
            if missionCatalog:carriedTons(flightStatus.tracker.instances[id]) > 0 then
                local ok, result = missionCatalog:abort(flightStatus, id)
                assert(ok, result)
                showMissionTexts(result)
                assert(PilotSave.removeMissionEscorts(flightStatus, id, loadShip))
            end
        end
        flightStatus.outfits = replacement
        flightStatus.legal = {}
    end
    missionCatalog:rollArrival(flightStatus, missionRandom)
    setSystem(galaxy.systems[flightStatus.systemId], Point(0, 0), Angle(270))
    setPlayerShip(assert(loadShip(flightStatus.shipId)))
    if flightStatus.portId then
        local port = planets[flightStatus.portId]
        body.position = Point(port.x, port.y)
        if outcome == "rescue" then
            savePilot()
            showMissionTexts({ assert(missionCatalog.text(1900), "Missing escape pod dësc 1900") })
        end
        openSpaceport(galaxy.objects[flightStatus.portId], false)
    else
        local home = system.navDefaults[1] and planets[system.navDefaults[1].id]
        if home then body.position = Point(home.x, home.y + home.sprite.frameHeight / 2 + shipSprite.frameHeight) end
        traffic:enter(system, body.position, flightStatus)
    end
end
traffic.damage.onPlayerDeath = recoverPilot

-- WP6.27: the original spaceport's letter keys (Spaceport.keys).
FlightExit.portKeys = function(event)
    if not landed or (Preferences.ui and Preferences.ui.view) or not event:hasType(Event.Type.KeyTyped) or event.character < 33 or event.character > 126 then
        return false
    end
    local action = Spaceport.keys[string.char(event.character):lower()]
    if not action or not landed.services[action == "outfit" and "outfitter" or action] then return false end
    requestPortAction(action)
    return true
end

local function updateSpaceport()
    local action = pendingPortAction
    pendingPortAction = nil
    if action == "exchange" and landed.services.exchange then
        exchangeView = CommodityExchange.open(trade, flightStatus, landed.object, shipStats.Holds, flightWidth, height)
        scene:replaceEntity(exchangeIndex, exchangeView.layer)
        Kestrel.setGameWindowTitle(landed.object.name .. " | Commodity Exchange")
        return
    elseif action == "outfit" and landed.services.outfitter then
        openOutfitter()
        return
    elseif action == "shipyard" and landed.services.shipyard then
        openShipyard()
        return
    elseif action == "missions" and landed.services.missions then
        openMissionDialog("select", MissionDialogs.openSelect({ offers = landed.computerOffers, pilot = flightStatus,
            rules = missionCatalog,
            date = PilotCalendar.current(flightStatus), width = flightWidth, height = height }), "Mission Computer")
        return
    elseif action == "bar" and landed.services.bar then
        openMissionDialog("bar", MissionDialogs.openBar({ object = landed.object, width = flightWidth, height = height,
            hireAvailable = EscortHireRules.hasRoom(flightStatus) }),
            "Spaceport Bar")
        if landed.barOffer then table.insert(missionTexts, 1, { offer = landed.barOffer }) end
        return
    elseif action == "launch" then
        local planet = planets[landed.object.id]
        local offset = math.max(Docking.radius + 20, planet.sprite.frameHeight / 2 + shipSprite.frameHeight)
        body.position = Point(planet.x, planet.y + offset)
        body.rotation = Angle(90)
        body:halt()
        stellarTarget = nil
        if route[1] then traffic.panel.nav = "hyperspace" end
        scene:replaceEntity(portIndex, closedPortLayer)
        flightStatus.lastPortId = landed.object.id
        local left = landed.object
        landed = nil
        flightStatus.portId = false
        applyShipStats()
        traffic:enter(system, body.position, flightStatus)
        traffic.messages:launched(left)
        if saveNotice then traffic.comms:showNotice(saveNotice .. ".", 360) end
        render()
        Kestrel.setGameWindowTitle(system.name .. " | Escape Velocity Override")
        return
    end
    local capacity = shipStats
    if action == "refuel" and landed.services.refuel and flightStatus.fuel < capacity.Fuel then
        local amount, cost = Spaceport.refuelPurchase(flightStatus.fuel, capacity.Fuel, flightStatus.credits,
            CommunicationsRules.dominated(flightStatus, landed.object))
        if amount > 0 then
            flightStatus.fuel, flightStatus.credits = flightStatus.fuel + amount, flightStatus.credits - cost
            savePilot()
        end
    end
    Spaceport.update(landed, flightStatus, capacity, saveNotice)
end

if debugUI.enabled then
    debugUI.console = DebugConsole.new({
        scene = scene, width = width, pilot = flightStatus, rules = missionCatalog, galaxy = galaxy,
        path = assert(os.getenv("EVO_MISSION_LOG"), "Missing console log path"),
        pause = pauseFlight, resume = resumeFlight,
        available = function()
            return not (mapView or exchangeView or outfitterView or shipyardView or missionView or textView
                or #missionTexts > 0 or warp or flightStatus.condition.dying or flightStatus.condition.destroyed)
        end,
        port = function() return landed end,
        random = function(n) return missionRandom(n) end,
        forklift = unlockForklift,
        -- WP5.3b: refresh what a cheat changes (free mass and hold readouts, a full pool).
        cheatChanged = function()
            applyShipStats()
            local condition = flightStatus.condition
            if condition and condition.pool then DamageRules.setPool(condition, condition.pool) end
        end,
        freeHold = function() return CommodityTrade.missionFreeHold(flightStatus, shipStats.Holds) end,
        changed = function(refreshOffers)
            savePilot()
            if landed then
                if refreshOffers then rollPortOffers(landed) end
                Spaceport.update(landed, flightStatus, shipStats, saveNotice)
            end
        end,
        offer = function(offer)
            missionTexts[#missionTexts + 1] = { offer = offer, bypassAvailability = true }
        end,
        show = showMissionTexts,
        move = function(destination, object)
            pendingPortAction = nil
            if landed then
                flightStatus.lastPortId = landed.object.id
                scene:replaceEntity(portIndex, closedPortLayer)
                landed = nil
            end
            flightStatus.portId = false
            setRoute({})
            local position = object and Point(object.fields.xPos, object.fields.yPos) or Point(0, 0)
            setSystem(destination, position, Angle(270))
            missionCatalog:rollArrival(flightStatus, missionRandom)
            if object then openSpaceport(object, true)
            else traffic:enter(system, body.position, flightStatus); savePilot() end
        end,
    })
end

local boardingClosed = blackLayer()
boardingClosed.hidden = true
traffic.boarding = FlightBoarding.new({ scene = scene, width = width, height = height, closed = boardingClosed,
    body = body, pilot = flightStatus, traffic = traffic, legal = legal, outfits = outfits, beep = loadCue(150),
    cargoNames = missionCatalog.cargoNames, ship = function() return shipClass, shipStats end,
    statsChanged = applyShipStats, pause = pauseFlight, resume = resumeFlight,
    shipyard = ships, loadShip = loadShip, setPlayerShip = setPlayerShip,
    setShip = function(id) flightStatus.shipId = id; setPlayerShip(assert(loadShip(id))) end, -- boarding_check only
})
traffic.comms = FlightCommunications.new({ scene = scene, width = width, height = height, flightWidth = flightWidth,
    traffic = traffic, pilot = flightStatus, legal = legal, missions = missionCatalog, trade = trade, closed = boardingClosed,
    loadCue = loadCue, pause = pauseFlight, resume = resumeFlight, save = savePilot, showTexts = showMissionTexts,
    missionRandom = function(n) return missionRandom(n) end,
    offerPerson = function(offer, onAnswer)
        traffic.comms.personOfferOpen = true
        table.insert(missionTexts, 1, { offer = offer, source = "person", onAnswer = onAnswer })
        pauseFlight()
    end,
    loadShip = loadShip, stats = function() return shipStats end,
    blocked = function() return landed or warp or mapView or missionView or textView or #missionTexts > 0 end,
    stellarTarget = function() return targetStellar(body.position) end,
    selected = function() return stellarTarget end, select = function(object) stellarTarget = object end,
    position = function() return body.motion end,
    stellarIcon = function(id) return planets[id] and makeSprite(planets[id].sprite, 0) end })
if traffic.ai then
    traffic.missionFlight = FlightMissions.new(traffic, missionCatalog, flightStatus, { show = showMissionTexts, save = savePilot })
end
traffic.hired = FlightHiredEscorts.new(traffic, { pilot = flightStatus, body = body, loadShip = loadShip,
    capacity = function() return shipStats.Holds end, show = showMissionTexts })
trade.onDay = function(pilot)
    CommunicationsRules.tributeDay(pilot, galaxy.objects, galaxy.objectIds, traffic.comms.random)
end
traffic.panel.stellarLook = function(object, iff, scanner)
    return CombatPanelRules.radarStellar(object.fields, planets[object.id] and planets[object.id].sprite.frameWidth or 0, iff, scanner, iff and {
        dominated = CommunicationsRules.dominated(flightStatus, object), refused = legal:landingRefusal(flightStatus, object) ~= nil,
        record = legal:record(flightStatus, object.fields.System) })
end
traffic.messages = FlightMessages.new({ comms = traffic.comms, pilot = flightStatus,
    random = function(n) return missionRandom(n) - 1 end })
traffic.messages.jettison = function(keepMissions)
    return weapons.pods:jettison({ pilot = flightStatus, missions = missionCatalog, comms = traffic.comms, ships = traffic.ships,
        motion = body.motion, width = shipSprite.frameWidth, hold = shipStats.Holds, show = showMissionTexts }, keepMissions)
end
FlightKeys.current = FlightKeys.new({ scene = scene, bindings = function() return Preferences.bindings end,
    panel = traffic.panel, comms = traffic.comms, messages = traffic.messages, pilot = flightStatus,
    motion = function() return body.motion end, stellar = function() return stellarTarget end,
    setStellar = function(object) stellarTarget = object end, route = route, setRoute = setRoute,
    linked = function(id) return StarMap.linked(galaxy, system.id, id, flightStatus.tracker.state) end,
    -- As a hit that takes the last of the armor does.
    destroy = function()
        DamageRules.setPool(flightStatus.condition, -flightStatus.condition.maxArmor - 1)
        traffic.damage:syncPlayer()
    end })
Preferences.ui = PreferencesDialog.install(scene, width, height, function()
    return not (mapView or exchangeView or outfitterView or shipyardView or missionView or textView
        or #missionTexts > 0 or traffic.boarding.view or traffic.comms.view or warp or flightStatus.condition.dying
        or flightStatus.condition.destroyed or debugUI.console and debugUI.console.open)
end, pauseFlight, resumeFlight, loadCue(150))
-- WP6.7: the pad flies while the flight runs, and works the menus otherwise.
Controller.flight, Controller.screen = {
    flying = function() return not traffic.paused and not landed end,
    heading = function() return body.motion.heading end,
    turnStep = function() return body.rates.turn end,
}, nil

-- WP6.38: what the checks ask about besides what the panel shows. Worked out when a check reads it.
for name, text in pairs({
    speed = function() return ("%.0f px/s"):format(body.speed) end,
    date = function() return PilotCalendar.current(flightStatus) end,
    hold = function() return ("Free hold  %d tons"):format(CommodityTrade.freeHold(flightStatus, shipStats.Holds)) end,
    shields = function()
        return ("Shields  %d / %d"):format(flightStatus.condition.shields, flightStatus.condition.maxShields)
    end,
    fuel = function() return ("Fuel  %g jumps"):format(flightStatus.fuel / Hyperspace.fuelPerJump) end,
    warp = function()
        if warp then return "Warping out" end
        return jumpBlocker() or Preferences.keyName("jump") .. "  Jump"
    end,
    landing = function()
        local stellar = targetStellar(body.position)
        return Spaceport.approach(stellar, body.position, body.speed, stellar and traffic.comms:landingRefusal(stellar))
            or Preferences.keyName("land") .. "  Land"
    end,
}) do
    readouts[name] = setmetatable({}, { __index = function(_, key) return key == "text" and text() or nil end })
end

local function updatePanel()
    local panel = traffic.panel
    local condition = flightStatus.condition
    if stellarTarget then panel.nav = "stellar" end
    local destination = warp and warp.destination or galaxy.systems[route[1]]
    local name = panel.nav == "stellar" and stellarTarget and stellarTarget.name
        or panel.nav == "hyperspace" and destination and CombatPanelRules.systemName(destination, flightStatus.explored) or nil
    local position = body.position
    panel:drawNavigation(name, warp ~= nil, not Galaxy.hasNoJumpZone(system)
        or Galaxy.outsideNoJumpZone(position.x, position.y, shipStats.noJumpRadius))
    -- Port: the original leaves the eject key to its manual.
    if condition.dying and not panel.ejectHint and shipStats.escapePod and not shipStats.autoEject then
        traffic.comms:showNotice("Your ship is breaking up. Press Ctrl+E to eject.", 240)
    end
    panel.ejectHint = condition.dying
    panel:drawBars(flightStatus, shipStats)
    panel:drawRadar(system, traffic.ships, body.motion, shipStats.iff, shipStats.densityScanner, panel.nav == "hyperspace")
    panel:drawTarget(flightStatus)
    if panel.target ~= playerUI.lastBibleTarget then
        playerUI.lastBibleTarget = panel.target
        if panel.target and not traffic.force then
            BibleRules.observe(BibleDialog.catalog, flightStatus, "ship", panel.target.shipId)
        end
    end
    panel:drawWeapon(flightStatus, shipStats, shipClass)
    panel:drawCargo(flightStatus, missionCatalog, trade.special, CommodityTrade.freeHold(flightStatus, shipStats.Holds))
end

local landingCheck
local testLandingControls = {
    relocate = setSystem,
    choose = function(object) stellarTarget = object end,
    land = updateLanding,
    view = function() return landed end,
    legal = legal,
    -- Checks only: installs (count 1) or removes (count 0) the first outfit with a ModType and refreshes stats.
    setOutfitByModType = function(modType, count)
        for id, outfit in pairs(outfits.outfits) do
            if outfit.fields.ModType == modType then
                flightStatus.outfits[id] = count > 0 and count or nil
                applyShipStats()
                return id
            end
        end
    end,
    action = function(action)
        requestPortAction(action)
        updateSpaceport()
    end,
}
local tradeControls
if tradeCheck then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 21))
    tradeControls = {
        trade = trade, pilot = flightStatus, galaxy = galaxy, body = body, readouts = readouts,
        capacity = shipStats.Holds, port = testLandingControls,
        view = function() return exchangeView end, updateExchange = updateExchange,
        newPilot = function() return PilotSave.new(shipClass, 128, missions, outfits) end,
        path = savePath, statePath = os.getenv("EVO_TRADE_STATE"),
    }
end
local outfitControls
if outfitCheck then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 24))
    outfitControls = {
        rules = outfits, pilot = flightStatus, galaxy = galaxy, body = body, readouts = readouts,
        ship = shipClass, port = testLandingControls, stats = function() return shipStats end,
        view = function() return outfitterView end, open = openOutfitter, update = updateOutfitter, save = savePilot,
        travelDays = function() return Hyperspace.travelDays(shipClass.fields.Mass, shipStats.jumpDays) end,
        jumpBlocker = function() return jumpBlocker() end, loadShip = loadShip, applyStats = applyShipStats,
        newPilot = function() return PilotSave.new(shipClass, 128, missions, outfits) end,
        decode = function(text) return PilotSave.decode(text, galaxy, loadShip, missions, trade, outfits, legal, missionCatalog) end,
        path = savePath, statePath = os.getenv("EVO_OUTFIT_STATE"),
        everything = offerEverything,
    }
end
local shipyardControls
if shipyardCheck then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 28))
    shipyardControls = {
        ships = ships, rules = outfits, pilot = flightStatus, galaxy = galaxy, body = body, readouts = readouts,
        port = testLandingControls, stats = function() return shipStats end,
        current = function() return shipClass, shipSprite, ship end,
        view = function() return shipyardView end, open = openShipyard, update = updateShipyard,
        naming = function() return FlightExit.naming end,
        outfitter = function() return outfitterView end, openOutfitter = openOutfitter, updateOutfitter = updateOutfitter,
        travelDays = function() return Hyperspace.travelDays(shipClass.fields.Mass, shipStats.jumpDays) end,
        panel = updatePanel, loadShip = loadShip,
        newPilot = function() return PilotSave.new(ships.ships[128], 128, missions, outfits) end,
        decode = function(text) return PilotSave.decode(text, galaxy, loadShip, missions, trade, outfits, legal, missionCatalog) end,
        path = savePath, statePath = os.getenv("EVO_SHIPYARD_STATE"),
    }
end
local legalControls
if legalCheck then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 30))
    legalControls = {
        legal = legal, galaxy = galaxy, pilot = flightStatus, body = body, readouts = readouts, rules = outfits,
        landingRefusal = function(object) return traffic.comms:landingRefusal(object) end,
        notice = function() return not traffic.comms.noticeLayer.hidden and traffic.comms.noticeText or nil end,
        port = testLandingControls, ship = function() return shipClass end,
        openMap = openMap, closeMap = closeMap, map = function() return mapView end,
        outfitter = function() return outfitterView end, openOutfitter = openOutfitter, updateOutfitter = updateOutfitter,
        panel = updatePanel, keyName = Preferences.keyName("land"),
        keyDown = function() return Preferences.down(scene, Preferences.bindings.land) end,
        decode = function(text) return PilotSave.decode(text, galaxy, loadShip, missions, trade, outfits, legal, missionCatalog) end,
        path = savePath, statePath = os.getenv("EVO_LEGAL_STATE"),
    }
end
if checking then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 4))
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 11))
end
if checking or pilotCheck then Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 14)) end
local mapCheck = os.getenv("EVO_MAP_CHECK")
local mapControls
if mapCheck then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 16))
    mapControls = {
        galaxy = galaxy, pilot = flightStatus, route = route, body = body, readouts = readouts,
        open = openMap, close = closeMap, view = function() return mapView end,
        relocate = setSystem, land = function(object) stellarTarget = object; updateLanding(true) end,
        landed = function() return landed end, launch = function() requestPortAction("launch"); updateSpaceport() end,
        scale = Kestrel.scaleFactor(), left = 0, top = 0,
        statePath = os.getenv("EVO_MAP_STATE"), missions = missionCatalog,
    }
end
local previous = scene.currentTime
updateDestinations()
if flightStatus.portId then
    openSpaceport(galaxy.objects[flightStatus.portId], false)
else
    Kestrel.setGameWindowTitle(system.name .. " | Escape Velocity Override")
end
local missionControls
if missionCheck then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 33))
    missionControls = {
        rules = missionCatalog, galaxy = galaxy, pilot = flightStatus, body = body, readouts = readouts, legal = legal,
        port = testLandingControls, panel = updatePanel, stats = function() return shipStats end,
        view = function() return missionView, missionKind end, textView = function() return textView end,
        texts = missionTexts, update = function() return updateMissionDialogs(false, false) end,
        openInfo = openMissionInfo, setRandom = function(random) missionRandom = random end,
        rollArrival = function() missionCatalog:rollArrival(flightStatus, function(n) return missionRandom(n) end) end,
        advanceDays = function(days)
            trade:advanceDays(flightStatus, days)
            return missionCatalog:advanceDay(flightStatus)
        end,
        decode = function(text) return PilotSave.decode(text, galaxy, loadShip, missions, trade, outfits, legal, missionCatalog) end,
        path = savePath, statePath = os.getenv("EVO_MISSION_STATE"),
    }
end
local pilotUICheck = os.getenv("EVO_PILOT_UI_CHECK")
local pilotUIControls
if pilotUICheck then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 41))
    pilotUIControls = { traffic = traffic,
        pilot = flightStatus, galaxy = galaxy, body = body, legal = legal, trade = trade, rules = missionCatalog, news = news,
        port = testLandingControls, view = function() return missionView, missionKind end,
        hud = function() return readouts.date.text end, map = function() return mapView end,
        warp = function() return warp end, route = setRoute,
        refreshStats = function() applyShipStats(true); assert(PilotSave.refreshEscortHold(flightStatus, loadShip)) end,
        setNewsRandom = function(random) playerUI.newsRandom = random end, decode = decodePilot,
        path = savePath, statePath = os.getenv("EVO_PILOT_UI_STATE"),
    }
end
-- Dialog checks run at the top of each frame and return "done" to exit.
local dialogChecks = {}
if textCheck then
    for id = 56, 57 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
    dialogChecks[#dialogChecks + 1] = { run = MissionTextCheck.new({
        mode = textCheck, console = debugUI.console, keyNames = (function()
            -- STR# 129's 128 key names, 1-based as the check reads them (Preferences.names counts from 0).
            local names = {}
            for code = 0, 127 do names[code + 1] = Preferences.names[code] end
            return names
        end)(), rules = missionCatalog, galaxy = galaxy,
        pilot = flightStatus, port = function() return landed end, textView = function() return textView end,
        show = showMissionTexts,
    }) }
end
for _, check in ipairs({
    { tradeCheck, checkCommodityTrade, tradeControls }, { outfitCheck, checkOutfitter, outfitControls },
    { shipyardCheck, checkShipyard, shipyardControls }, { legalCheck, checkLegal, legalControls },
    { missionCheck, checkMissions, missionControls },
    { pilotUICheck, checkPilotUI, pilotUIControls },
}) do
    if check[1] then dialogChecks[#dialogChecks + 1] = { mode = check[1], run = check[2], controls = check[3] } end
end
if spawnCheckMode then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 46))
    dialogChecks[#dialogChecks + 1] = { run = SpawnCheck.new({
        traffic = traffic, body = body, pilot = flightStatus, setRoute = setRoute,
        port = function() return landed end, warp = function() return warp end,
    }) }
end
if damageCheckMode then
    dialogChecks[#dialogChecks + 1] = { run = DamageCheck.new(damageCheckMode, {
        traffic = traffic, body = body, pilot = flightStatus, legal = legal, jumpBlocker = jumpBlocker,
        port = function() return landed end, warp = function() return warp end,
        stats = function() return shipStats end, text = function() return textView end,
        pendingText = function() return #missionTexts > 0 end,
        tryLanding = function()
            local planet = planets[128]
            body.position = Point(planet.x, planet.y)
            stellarTarget = galaxy.objects[128]
            updateLanding(false)
            return updateLanding(true)
        end,
        landEarth = function()
            local planet = planets[128]
            body.position = Point(planet.x, planet.y)
            -- The combat penalties bar the fixture from normal landing clearance.
            openSpaceport(galaxy.objects[128], true)
        end,
        readSave = function() return PilotSave.read(saves, slot, decodePilot) end,
        -- After a death: the flight left for the Main Screen, and the pilot shown there.
        afterDeath = function() return FlightExit.afterDeath end,
        mainScreen = function() return FlightExit.afterDeath and MainScreen.current end,
    }) }
end
if combatPanelCheckMode then
    dialogChecks[#dialogChecks + 1] = { run = CombatPanelCheck.new({
        traffic = traffic, pilot = flightStatus, body = body,
        stats = function() return shipStats end, statsChanged = applyShipStats,
    }) }
end
if os.getenv("EVO_BOARDING_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 61))
    dialogChecks[#dialogChecks + 1] = { run = BoardingCheck.new(traffic, flightStatus, body, legal, Preferences.keyName("board"),
        function()
            local earth = planets[128]
            body:halt()
            body.position = Point(earth.x, earth.y)
            stellarTarget = galaxy.objects[128]
            flightStatus.legal[flightStatus.systemId] = nil
        end,
        function() return PilotSave.read(saves, slot, decodePilot) end) }
end
if os.getenv("EVO_PREFERENCES_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 209))
    dialogChecks[#dialogChecks + 1] = { run = PreferencesCheck.new(body, weapons) }
end
if os.getenv("EVO_FLIGHT_CONTROLS_CHECK") then
    dialogChecks[#dialogChecks + 1] = { run = FlightControls.check({
        body = body, traffic = traffic, pilot = flightStatus,
        playerInfo = function() return missionKind == "player" end,
        frame = function() return flightClock.frame or 0 end,
        prompt = function() return FlightExit.prompt end,
        abandonedFlight = function() return FlightExit.afterDeath end,
        savedCredits = function()
            local saved = assert(PilotSave.read(saves, slot, decodePilot))
            return saved.credits
        end,
    }) }
end
if os.getenv("EVO_BETTER_MAP_CHECK") then
    dialogChecks[#dialogChecks + 1] = { run = MapTools.check({
        pilot = flightStatus, open = openMap, map = function() return mapView end,
        observe = function()
            local object = galaxy.objects[128]
            openSpaceport(object, true)
            openOutfitter()
            outfitterView.request("leave")
            updateOutfitter()
            openShipyard()
            shipyardView.request("leave")
            updateShipyard()
            requestPortAction("exchange")
            updateSpaceport()
            exchangeView.request("leave")
            updateExchange()
            return object, trade.commodities
        end,
    }) }
end
if os.getenv("EVO_JOURNAL_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 267))
    dialogChecks[#dialogChecks + 1] = { run = JournalCheck.new({
        pilot = flightStatus, legal = legal, galaxy = galaxy, rules = missionCatalog,
        openPlayer = function() playerUI.open() end, openMissionInfo = function() return openMissionInfo() end,
        dialog = function() return missionView, missionKind end, map = function() return mapView end,
    }) }
end
if os.getenv("EVO_DIFFICULTY_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 277))
    dialogChecks[#dialogChecks + 1] = { run = DifficultyCheck.new({
        pilot = flightStatus, traffic = traffic, body = body, width = Display.layout.width, height = Display.layout.height,
        openPlayer = function() playerUI.open() end, dialog = function() return missionView end,
    }) }
end
if os.getenv("EVO_CONTROLLER_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 281))
    dialogChecks[#dialogChecks + 1] = { run = ControllerCheck.new({ body = body, traffic = traffic,
        dialog = function() return missionView end, map = function() return mapView end,
    }) }
end
if os.getenv("EVO_PROFILE_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 250))
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 251))
    dialogChecks[#dialogChecks + 1] = { run = ProfileCheck.new({ traffic = traffic, body = body, pilot = flightStatus,
        weapons = weapons }) }
end
if os.getenv("EVO_CHEATS_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 249))
    dialogChecks[#dialogChecks + 1] = { run = CheatsCheck.new({
        console = assert(debugUI.console, "The cheats check needs the debug console"),
        traffic = traffic, body = body, pilot = flightStatus, galaxy = galaxy, outfits = outfits, ships = ships,
        trade = trade, openSpaceport = openSpaceport, openOutfitter = openOutfitter, openShipyard = openShipyard,
        port = function() return landed end, system = function() return system end,
        stats = function() return shipStats end, shipClass = function() return shipClass end,
        statsChanged = applyShipStats, setShip = setPlayerShip,
        save = function() return savePilot() == nil end,
        closeViews = function()
            if outfitterView then scene:replaceEntity(outfitterIndex, closedOutfitterLayer); outfitterView = nil end
            if shipyardView then scene:replaceEntity(shipyardIndex, closedShipyardLayer); shipyardView = nil end
        end,
    }) }
end
if os.getenv("EVO_FORKLIFT_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 247))
    dialogChecks[#dialogChecks + 1] = { run = ForkliftCheck.new({ traffic = traffic, body = body, weapons = weapons,
        pilot = flightStatus, sounds = sounds, unlock = unlockForklift,
        port = function() return landed end, warp = function() return warp end }) }
end
if os.getenv("EVO_JUMP_VISUAL_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 246))
    dialogChecks[#dialogChecks + 1] = { run = JumpVisualCheck.new({ body = body, sounds = sounds, galaxy = galaxy, pilot = flightStatus,
        traffic = traffic, system = function() return system end, warp = function() return warp end,
        route = setRoute, flightWidth = flightWidth, height = height }) }
end
if os.getenv("EVO_JUMP_COMBAT_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 254))
    dialogChecks[#dialogChecks + 1] = { run = JumpCombatCheck.new({ body = body, sounds = sounds, galaxy = galaxy, pilot = flightStatus,
        traffic = traffic, system = function() return system end, warp = function() return warp end,
        port = function() return landed end, route = setRoute, flightWidth = flightWidth, height = height }) }
end
if os.getenv("EVO_MOUSE_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 245))
    dialogChecks[#dialogChecks + 1] = { run = MouseSelectCheck.new({ traffic = traffic, body = body, galaxy = galaxy,
        system = function() return system end, planets = function() return planets end,
        stellar = function() return stellarTarget end, setStellar = function(object) stellarTarget = object end,
        flightWidth = flightWidth, height = height }) }
end
if os.getenv("EVO_EXTRAS_CHECK") == "flight" then
    dialogChecks[#dialogChecks + 1] = { run = ExtrasCheck.flight({
        pilot = flightStatus, outfits = outfits, cloak = traffic.cloak, applyStats = applyShipStats, weapons = weapons, traffic = traffic,
        readSave = function() return assert(PilotSave.read(saves, slot, decodePilot)) end,
        port = function() return landed end, exchange = function() return exchangeView end,
        dialog = function() return missionView, missionKind end,
        launch = function() testLandingControls.action("launch") end,
        land = function(id)
            local object = galaxy.objects[id]
            setSystem(galaxy.systems[object.fields.System], Point(0, 0), Angle(270))
            openSpaceport(object, true)
        end,
    }) }
end
if os.getenv("EVO_AI_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 233))
    dialogChecks[#dialogChecks + 1] = { run = AICheck.new({ traffic = traffic, body = body, pilot = flightStatus,
        weapons = weapons, legal = legal, port = function() return landed end, warp = function() return warp end }) }
end
if os.getenv("EVO_COMMUNICATIONS_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 236))
    dialogChecks[#dialogChecks + 1] = { run = CommunicationsCheck.new({ traffic = traffic, pilot = flightStatus,
        legal = legal, body = body, galaxy = galaxy, port = function() return landed end,
        text = function() return textView end,
        advanceDay = function() trade:advanceDays(flightStatus, 1); savePilot() end,
        savedPilot = function() return PilotSave.read(saves, slot, decodePilot) end,
        launch = function() testLandingControls.action("launch") end,
        select = function(object) stellarTarget = object end }) }
end
if os.getenv("EVO_HIRE_ESCORT_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 243))
    dialogChecks[#dialogChecks + 1] = { run = EscortHireCheck.new({ traffic = traffic, body = body, pilot = flightStatus,
        galaxy = galaxy, select = testLandingControls.choose, port = testLandingControls.view,
        dialog = function() return missionView, missionKind end, route = setRoute, warp = function() return warp end,
        savedPilot = function() return PilotSave.read(saves, slot, decodePilot) end }) }
end
if os.getenv("EVO_MISSION_SHIPS_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 239))
    dialogChecks[#dialogChecks + 1] = { run = MissionShipCheck.new({ traffic = traffic, body = body, pilot = flightStatus,
        catalog = missionCatalog, galaxy = galaxy, legal = legal, select = testLandingControls.choose,
        port = testLandingControls.view, text = function() return textView end,
        atPort = function(object)
            setSystem(galaxy.systems[object.fields.System], Point(0, 0), Angle(270))
            openSpaceport(object, false)
        end,
        inSystem = function(id)
            setSystem(galaxy.systems[id], Point(0, 0), Angle(270))
            traffic:enter(system, body.position, flightStatus)
        end,
        offer = function(offer) missionTexts[#missionTexts + 1] = { offer = offer, source = "fixture" } end,
        finishTexts = function()
            if textView then closeText() end
            for i = #missionTexts, 1, -1 do missionTexts[i] = nil end
        end,
        savedPilot = function() return PilotSave.read(saves, slot, decodePilot) end,
        launch = function() testLandingControls.action("launch") end }) }
end
if os.getenv("EVO_STORYLINE_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 253))
    dialogChecks[#dialogChecks + 1] = { run = StorylineCheck.new({ traffic = traffic, body = body, pilot = flightStatus,
        catalog = missionCatalog, galaxy = galaxy, legal = legal,
        port = testLandingControls.view, texts = function() return missionTexts end,
        atPort = function(object)
            setSystem(galaxy.systems[object.fields.System], Point(0, 0), Angle(270))
            openSpaceport(object, false)
        end,
        land = function(object)
            -- From flight in the same system, so the mission ships still with the player count at the landing.
            if landed or system.id ~= object.fields.System then
                setSystem(galaxy.systems[object.fields.System], Point(0, 0), Angle(270))
            end
            openSpaceport(object, true)
        end,
        inSystem = function(id)
            setSystem(galaxy.systems[id], Point(0, 0), Angle(270))
            traffic:enter(system, body.position, flightStatus)
        end,
        accept = function(offer) return acceptMission(offer, false) end,
        board = function() traffic.boarding:tryBoard() end,
        advanceDays = function(days)
            trade:advanceDays(flightStatus, days)
            local due, texts = missionCatalog:advanceDay(flightStatus)
            showMissionTexts(texts)
            return due
        end,
        finishTexts = function()
            if textView then closeText() end
            for i = #missionTexts, 1, -1 do missionTexts[i] = nil end
        end,
        savedPilot = function() return PilotSave.read(saves, slot, decodePilot) end,
        launch = function() testLandingControls.action("launch") end }) }
end
if os.getenv("EVO_MESSAGES_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 311))
    dialogChecks[#dialogChecks + 1] = { run = MessagesCheck.new({ weapons = weapons, traffic = traffic, body = body,
        pilot = flightStatus, missions = missionCatalog, systems = galaxy.systems, setRoute = setRoute, applyStats = applyShipStats,
        open = function(object) openSpaceport(object, false) end,
        launch = function() testLandingControls.action("launch") end,
        jumpKey = function() jumpHeld = false; updateWarp(true, false, nil) end,
        port = function() return landed end, warp = function() return warp end }) }
end
if os.getenv("EVO_KEYS_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 317))
    dialogChecks[#dialogChecks + 1] = { run = KeysCheck.new({ weapons = weapons, traffic = traffic, body = body,
        pilot = flightStatus, missions = missionCatalog, galaxy = galaxy, outfits = outfits, route = route, setRoute = setRoute,
        applyStats = applyShipStats, stellar = function() return stellarTarget end,
        setStellar = function(object) stellarTarget = object end,
        port = function() return landed end, warp = function() return warp end }) }
end
if os.getenv("EVO_HAZARD_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 301))
    dialogChecks[#dialogChecks + 1] = { run = HazardCheck.new({ weapons = weapons, traffic = traffic, body = body,
        pilot = flightStatus, stats = function() return shipStats end, applyStats = applyShipStats,
        port = function() return landed end, warp = function() return warp end }) }
end
if os.getenv("EVO_WEAPON_KILL_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 252))
    dialogChecks[#dialogChecks + 1] = { run = WeaponKillCheck.new({ weapons = weapons, traffic = traffic, body = body,
        pilot = flightStatus, port = function() return landed end, warp = function() return warp end }) }
end
if os.getenv("EVO_WEAPON_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 66))
    dialogChecks[#dialogChecks + 1] = { run = WeaponCheck.new({ weapons = weapons, traffic = traffic, body = body,
        pilot = flightStatus, ship = function() return shipClass, shipStats end,
        port = function() return landed end, warp = function() return warp end }) }
end
if career then
    local careerControls = {
        pilot = flightStatus, body = body, galaxy = galaxy, legal = legal, rules = missionCatalog, trade = trade,
        outfits = outfits, ships = ships, savePath = savePath,
        port = function() return landed end, warp = function() return warp end,
        missionView = function() return missionView end, kind = function() return missionKind end,
        text = function() return textView end, hasTexts = function() return #missionTexts > 0 end,
        exchange = function() return exchangeView end, outfitter = function() return outfitterView end,
        shipyard = function() return shipyardView end, ship = function() return shipClass end,
        stats = function() return shipStats end, date = function() return readouts.date.text end,
        hud = function() return { hold = readouts.hold.text, credits = readouts.credits.text, shields = readouts.shields.text } end,
        route = function() return route[1] end, jumpBlocker = jumpBlocker,
        naming = function() return FlightExit.naming end,
    }
    dialogChecks[#dialogChecks + 1] = { run = function() career:tick(careerControls) end }
end
local jumpCheck
local jumpRequests = os.getenv("EVO_JUMP_CHECK")
if jumpRequests then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 17))
    jumpCheck = makeJumpCheck(jumpRequests, galaxy, flightStatus, function() return shipClass.fields.Mass end, body)
end
if not landed then traffic:enter(system, body.position, flightStatus) end
if flightStatus.migratedMissionNames then savePilot() end
render()
updatePanel()
-- WP6.21: the autopilot outfit's view of the flight (flight_autopilot.lua).
FlightAutopilot.env = {
    scene = scene, bindings = function() return Preferences.bindings end,
    stats = function() return shipStats end,
    motion = function() return body.motion end, rates = function() return body.rates end,
    target = function() return targetStellar(body.position) end,
    landBlocker = function(object)
        if not Spaceport.canLand(object) then return "Landing unavailable." end
        return flightStatus.playerCloaked and FlightCloak.landingRefusal or traffic.comms:landingRefusal(object)
    end,
    askLanding = function(object) stellarTarget = object; traffic.comms:requestLanding(object) end,
    route = function() return route[1] end, jumpBlocker = jumpBlocker,
    warping = function() return warp ~= nil end, landed = function() return landed ~= nil and landed ~= false end,
    dying = function() return flightStatus.condition.dying or flightStatus.condition.destroyed end,
    pool = function() return flightStatus.condition.pool end,
    hostiles = function()
        local list = {}
        for _, other in ipairs(traffic.ships) do
            local rec = other.ai
            if rec and rec.target == 0 and rec.present and other.body and not other.condition.disabled
               and (rec.maneuver == 6 or rec.maneuver == 7 or rec.maneuver == 16 or rec.maneuver == 17) then
                list[#list + 1] = { x = other.body.motion.x, y = other.body.motion.y }
            end
        end
        return list
    end,
    notice = function(text) traffic.comms:showNotice(text, 120) end,
}
if os.getenv("EVO_PLUGIN_FLIGHT_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 287))
    dialogChecks[#dialogChecks + 1] = { run = PluginFlightCheck.new({ galaxy = galaxy, pilot = flightStatus,
        system = function() return system end, port = function() return landed end, ships = function() return #traffic.ships end,
        canLand = Spaceport.canLand, land = function(object) openSpaceport(object, true) end,
        launch = function() requestPortAction("launch") end, openMap = openMap, closeMap = closeMap,
        enter = function(destination)
            setSystem(destination, Point(0, 0), Angle(270))
            flightStatus.systemId = destination.id
            traffic:enter(system, body.position, flightStatus)
        end }) }
end
if os.getenv("EVO_AUTOPILOT_CHECK") then
    Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 292))
    dialogChecks[#dialogChecks + 1] = { run = AutopilotCheck.new({ traffic = traffic, body = body, galaxy = galaxy,
        env = FlightAutopilot.env, port = function() return landed end, system = function() return system end,
        setStellar = function(object) stellarTarget = object end, route = function() return route[1] end,
        setRoute = setRoute, launch = function() requestPortAction("launch") end,
        grant = function()
            flightStatus.outfits[OutfitRules.autopilotId] = 1
            shipStats = OutfitRules.shipStats(outfits, shipClass, flightStatus.outfits)
        end }) }
end
FlightExit.prompt, FlightExit.promptIndex = nil, nil
function FlightExit.handlePrompt()
    local view = FlightExit.prompt
    if not view then return false end
    if view.action then
        view.layer.hidden = true
        FlightExit.prompt = nil
        scene:onKeyEvent(CrashLog.guard(flightKeys))
        if view.action == "ok" then
            FlightExit.leaveFlight(PilotSave.read(saves, slot, decodePilot) or false)
        else
            resumeFlight()
        end
    end
    return true
end

function FlightExit.requestLeave()
    if not OriginalBehaviour.isFixed("confirmLeaveFlight") and not Preferences.data.flightExtras then
        FlightExit.leaveFlight()
        return
    end
    local view = NewPilotDialog.confirmReplace(Display.layout.width, Display.layout.height,
        "Progress since your last landing will be lost")
    FlightExit.prompt = view
    if FlightExit.promptIndex then scene:replaceEntity(FlightExit.promptIndex, view.layer)
    else FlightExit.promptIndex = scene:addEntity(view.layer) end
    scene:onKeyEvent(CrashLog.guard(view.key))
    pauseFlight()
end

local function flightFrame()
    if FlightExit.hook then FlightExit.hook() end
    if BibleCheck then BibleCheck.step() end
    if namedCheck then namedCheck.flight(flightStatus, slot, body, galaxy, testLandingControls) end
    if landingCheck or pilotCheck then
        local ok, problem = xpcall(function()
            local path = savePath
            if landingCheck then
                checkLanding(galaxy, body, flightStatus, testLandingControls)
                checkPilotWrite(galaxy, body, flightStatus, testLandingControls, path)
            else
                checkPilotStartup(pilotCheck, galaxy, body, flightStatus, testLandingControls, path, saveNotice, shipClass)
            end
        end, debug.traceback)
        if not ok then
            io.stderr:write(tostring(problem) .. "\n")
            os.exit(1)
        end
        os.exit(0)
    end
    local now = scene.currentTime
    local dt = math.max(0, now - previous)
    previous = now
    -- WP6.24 statistics: time played and the credits balance's movements.
    if not playTimeStopped then PilotStats.tick(flightStatus, dt) end
    PilotStats.observeCredits(flightStatus)
    CrashLog.checkFrame(flightStatus.name)
    FlightExit.refreshArt()
    render()
    trade:refreshNews(flightStatus)
    updatePanel()
    for _, check in ipairs(dialogChecks) do
        local ok, result = xpcall(check.run, debug.traceback, check.mode, now, check.controls)
        if not ok then
            io.stderr:write(tostring(result) .. "\n")
            os.exit(1)
        end
        if result == "done" then os.exit(0) end
    end
    local activeBindings = Preferences.bindings
    local left = Preferences.down(scene, activeBindings.turnLeft)
    local right = Preferences.down(scene, activeBindings.turnRight)
    local thrust = Preferences.down(scene, activeBindings.thrust)
    local reverse = Preferences.down(scene, activeBindings.reverse)
    local jump = Preferences.down(scene, activeBindings.jump)
    local cycle = Preferences.down(scene, activeBindings.nextDestination)
    local land = Preferences.down(scene, activeBindings.land)
    local boardPressed = traffic.boarding:press(Preferences.down(scene, activeBindings.board))
    local launch = Preferences.down(scene, activeBindings.launch)
    local launchPressed = launch and not launchHeld
    launchHeld = launch
    if jumpCheck then
        local ok, result = pcall(jumpCheck, now, system, planets, layer, ship, route, sounds, landed,
            { jump = jump, cycle = cycle, land = land, launch = launch })
        if not ok then
            io.stderr:write(tostring(result) .. "\n")
            os.exit(1)
        end
        if result == "done" then os.exit(0) end
    end
    local mapKey = Preferences.down(scene, activeBindings.map)
    local mapPressed = mapKey and not mapHeld
    mapHeld = mapKey
    local infoKey = Preferences.down(scene, activeBindings.missionInfo)
    local infoPressed = infoKey and not infoHeld
    infoHeld = infoKey
    local leaveKey = Preferences.down(scene, activeBindings.leaveFlight)
    local leavePressed = leaveKey and not FlightExit.held
    FlightExit.held = leaveKey
    local playerPressed = playerUI.press(Preferences.down(scene, activeBindings.playerInfo)
        or (not landed and Preferences.flightExtrasEnabled() and Preferences.down(scene, activeBindings.pause)))
    if FlightExit.handlePrompt() then
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if Preferences.ui.update() then
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if traffic.boarding.view then
        traffic.boarding:finishRename()
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if debugUI.console and debugUI.console:update() then
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if traffic.comms:step(flightClock.frame) then
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if mapCheck then
        local ok, result = xpcall(checkStarMap, debug.traceback, mapCheck, now, mapControls)
        if not ok then
            io.stderr:write(tostring(result) .. "\n")
            os.exit(1)
        end
        if result == "done" then os.exit(0) end
    end
    local logUI = playerUI.log
    local edge = logUI.edge
    local logKey = edge("open", Key.L) and not Preferences.boundTo(Key.L)
    if logUI.view then
        local closing = logKey or edge("esc", Key.Escape) or edge("enter", Key.Enter)
        if logUI.view.update({ close = closing, up = edge("up", Key.Up, true), down = edge("down", Key.Down, true),
            pageUp = edge("pgup", Key.PageUp, true), pageDown = edge("pgdn", Key.PageDown, true),
            home = edge("home", Key.Home), ["end"] = edge("end", Key.End), toggle = edge("caps", Key.C) }) then
            logUI.close()
        end
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if mapView then
        -- Override manual: M opens and closes the map, Tab cycles the destination, C re-centres.
        -- Port choice: Escape and Return also close it, and - and = zoom like its buttons.
        local close = StarMap.update(mapView, {
            close = mapKey or launch or scene:keyDown(Key.Escape),
            cycle = cycle or Preferences.down(scene, activeBindings.target), recenter = scene:keyDown(Key.C),
            zoomIn = scene:keyDown(Key.Equal), zoomOut = scene:keyDown(Key.Minus),
        })
        if close then closeMap() end
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    local escape = scene:keyDown(Key.Escape)
    if updateMissionDialogs(launchPressed, infoPressed or escape, playerPressed, escape) then
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if exchangeView then
        updateExchange()
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if outfitterView then
        updateOutfitter()
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if shipyardView then
        updateShipyard()
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if logKey and not checking then
        logUI.open()
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if mapPressed and not checking then
        openMap()
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if infoPressed and not checking then
        openMissionInfo()
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    if playerPressed and not checking then
        playerUI.open()
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        return
    end
    -- CODE 1 +0x10A628: the leave-flight key ends the flight loop unless the player is jumping (+0x58 above 0),
    -- in the escape pod (class 63, ship 191), breaking up (+0x1C above 0), has no sprite (+0x6C), or the
    -- jump-arrival countdown A5+0x83AB4 is running. There is no confirmation. Flights that the isolated checks
    -- start before the Main Screen is defined have none to return to.
    if leavePressed and FlightExit.leave and not checking and not landed and not warp and shipClass.id ~= 191
        and not flightStatus.condition.dying and not flightStatus.condition.destroyed then
        FlightExit.requestLeave()
        return
    end
    if checking then
        local ok, turn
        ok, turn, thrust, reverse, jump, cycle = pcall(checkSolFlight, now, system, planets, ship, body,
            activeBindings, readouts, sounds, flightStatus, layer)
        if not ok then
            io.stderr:write(tostring(turn) .. "\n")
            os.exit(1)
        end
        if turn == "checkLanding" then
            landingCheck = true
            return
        end
        left, right = turn < 0, turn > 0
    end
    do -- WP6.21
        local auto = FlightAutopilot.update(FlightAutopilot.env,
            { left = left, right = right, thrust = thrust, reverse = reverse, jump = jump, land = land })
        left, right, thrust, reverse, jump, land = auto.left, auto.right, auto.thrust, auto.reverse, auto.jump, auto.land
    end
    if not landed and not warp then
        if flightClick then
            local hit = FlightSelect.pick(FlightSelect.candidates(system, planets, traffic.ships),
                flightClick.x, flightClick.y, FlightSelect.opaque)
            stellarTarget = FlightSelect.apply(hit, traffic.panel) or stellarTarget
            if FlightSelect.onPick then FlightSelect.onPick(hit, flightClick) end
            flightClick = nil
        end
        traffic.panel:input(scene, activeBindings, traffic, body.motion, flightStatus, shipStats, shipClass)
        FlightKeys.current:input()
        if boardPressed then
            traffic.boarding:tryBoard()
            if traffic.boarding.view or traffic.comms.personOfferOpen then
                landHeld, jumpHeld, cycleHeld = land, jump, cycle
                return
            end
        end
        for slot, key in ipairs(activeBindings.stellar) do
            if Preferences.down(scene, key) then stellarTarget = system.navDefaults[slot] end
        end
    end
    local stepTime = math.min(dt, 1 / DamageRules.framesPerSecond) * Preferences.data.speed / 100
    local thrusting = false
    if landed then
        FlightKeys.current.sequence = nil
        landHeld, jumpHeld, cycleHeld = land, jump, cycle
        if launchPressed then requestPortAction("launch") end
        updateSpaceport()
    else
        repeat
            local stepSlice = math.min(stepTime, 1 / DamageRules.framesPerSecond)
            local gameStep = FlightMotion.tick(flightClock, stepSlice)
            if gameStep then FlightSmooth.beginStep(flightClock.frame) end
            local condition = flightStatus.condition
            -- A player destroyed during the jump-out can't finish it. (The original never disables the player:
            -- damage.md, "The player is never disabled".)
            if condition.dying and warp then
                warp = nil
                sounds.warpUp:stop()
                sounds.warpOut:stop()
            end
            local eject = condition.dying and scene:keyDown(Key.LeftControl) and Preferences.down(scene, activeBindings.eject)
            traffic.damage:requestEject(shipStats, eject)
            if gameStep then
                local finished = traffic.damage:updatePlayer(flightClock.frame, shipStats)
                traffic.panel:step(flightClock.frame, traffic, condition, warp ~= nil, shipStats.interference)
                if not warp and not condition.dying then
                    traffic.messages:step(flightClock.frame, system, body.motion)
                    -- WP6.34: the original's Command-K and Command-Option-K. Not on Ctrl: that is Fire Secondary's key.
                    local keep = scene:keyDown(Key.LeftAlt)
                    local empty = (keep or scene:keyDown(Key.LeftShift)) and Preferences.down(scene, activeBindings.jettison)
                    if empty and not weapons.pods.held then traffic.messages.jettison(keep) end
                    weapons.pods.held = empty
                end
                FlightKeys.current:step(flightClock.frame, warp ~= nil)
                weapons:step(Preferences.down(scene, activeBindings.primaryFire), Preferences.down(scene, activeBindings.secondaryFire),
                    traffic.panel.target, traffic.panel.secondary, warp ~= nil, condition.dying or condition.disabled)
                traffic.cloak:step(ship, flightClock.frame, shipStats.cloak,
                    Preferences.down(scene, activeBindings.cloak), warp ~= nil)
                flightStatus.fuel = OutfitRules.stepFuel(shipStats, flightStatus.fuel, warp ~= nil)
                SpecialGoods.grow(trade.special, flightStatus, shipStats.Holds, flightClock.frame)
                if finished then return end
            end
            updateLanding(land)
            if not landed and not updateWarp(jump, cycle, gameStep and flightClock.frame) then
                local burner = Preferences.down(scene, activeBindings.afterburner)
                thrusting = not condition.dying and (thrust or burner and shipStats.outfitAfterburner == true and flightStatus.fuel > 0)
                if gameStep then
                    if not condition.destroyed then
                        thrusting = FlightMotion.move(body, flightClock.frame, (right and 1 or 0) - (left and 1 or 0),
                            thrust, reverse, burner, flightStatus, condition.dying,
                            not FlightAutopilot.active() and FlightKeys.current:face() or nil)
                    end
                end
            end
            -- Other ships fly and fight on while the player jumps out (port bug fixed 2026-12-14: they froze).
            if gameStep and not landed then traffic:update(gameStep, body.position, flightClock.frame) end
            dt, stepTime = 0, stepTime - stepSlice
        until landed or stepTime <= 0
        -- WP6.18: draw this frame part of the way to the newest step.
        FlightSmooth.setTime(flightClock.remainder, 1 / DamageRules.framesPerSecond)
        render()
    end
end

-- Leaving flight (presentation.md, "Leaving flight"): the original keeps the pilot in memory and reads no file,
-- so Enter Ship carries on from here. The flight is paused, and the Main Screen, opaque and added after it,
-- covers it.
function FlightExit.leaveFlight(afterDeath)
    pauseFlight()
    FlightCloak.tint(nil) -- the next step in flight puts it back
    for _, sound in pairs(sounds) do sound:stop() end
    traffic.panel:stop()
    scene:onKeyEvent(function() end)
    local last = entityMarker()
    local suspended = { pilot = flightStatus, slot = slot }
    -- Death or confirmed abandonment replaces this flight with the saved pilot (false means no saved pilot).
    if afterDeath ~= nil then
        suspended.pilot, suspended.ended = afterDeath or nil, true
        -- A check that killed the player goes on stepping on the Main Screen.
        if #dialogChecks > 0 then
            FlightExit.afterDeath = suspended
            FlightExit.screenChecks = function(now)
                for _, check in ipairs(dialogChecks) do
                    local ok, result = xpcall(check.run, debug.traceback, check.mode, now, check.controls)
                    if not ok then
                        io.stderr:write(tostring(result) .. "\n")
                        os.exit(1)
                    end
                    if result == "done" then os.exit(0) end
                end
            end
        end
    end
    FlightExit.current.suspended = true
    function suspended.resume()
        FlightExit.current.suspended = false
        scene:onMouseEvent(function() end)
        scene:onKeyEvent(CrashLog.guard(flightKeys))
        previous = scene.currentTime
        FlightExit.held = true
        resumeFlight()
        Kestrel.setGameWindowTitle(system.name .. " | Escape Velocity Override")
        screenRelayout = FlightExit.relayout
        Display.poll()
        if Display.layout ~= FlightExit.layout then FlightExit.relayout(Display.layout) end
        scene:update(CrashLog.guard(Display.frame(flightFrame)))
    end
    -- Another pilot replaces this flight: free its entities and silence it.
    function suspended.discard()
        traffic.panel:stop()
        traffic:clear()
        weapons:clear()
        body.collisionType = 0
        for i = firstEntity, last do
            local hidden = SceneEntity(Canvas(Size(1, 1)))
            hidden.hidden = true
            scene:replaceEntity(i, hidden)
        end
        suspended.discarded = true
    end
    FlightExit.leave(suspended)
end
FlightExit.current = { status = flightStatus, frame = function() return flightClock.frame or 0 end,
    position = function() return body.position end, systemName = function() return system.name end,
    landed = function() return landed ~= nil end, suspended = false,
    -- For the checks: move onto the nearest stellar, stop and land through the normal clearance.
    land = function()
        local object = targetStellar(body.position)
        local planet = object and planets[object.id]
        if planet then body.position = Point(planet.x, planet.y) end
        body:halt()
        updateLanding(false)
        return updateLanding(true)
    end }
-- WP6.8: the window changed while flying: re-lay out the view, the zoom, the panel and the status line.
-- Dialogs already open keep their place; the next one opens centred on the new flight area.
FlightExit.layout = Display.layout
function FlightExit.relayout(layout)
    FlightExit.layout = layout
    flightWidth = layout.flightWidth
    viewWidth, viewHeight, flightZoom = layout.viewWidth, layout.viewHeight, layout.zoom
    layer.size = Size(viewWidth, viewHeight)
    for _, entity in ipairs({ layer, emptyTrafficLayer, shownTrafficLayer, carrier, ship, weapons.layer, weapons.asteroids.layer, weapons.pods.layer }) do
        zoomFlight(entity)
    end
    traffic.options.width, traffic.options.height = viewWidth, viewHeight
    weapons:resize(viewWidth, viewHeight)
    planetBox:relayout(viewWidth, viewHeight)
    shipBox:relayout(viewWidth, viewHeight)
    traffic.panel:relayout(layout.width, layout.height)
    if traffic.comms then traffic.comms:relayout(flightWidth, layout.height) end
    if Preferences.ui then PreferencesDialog.relayout(Preferences.ui, layout.width, layout.height) end
    if FlightExit.bible then BibleDialog.place(FlightExit.bible, layout.width, layout.height) end
    render()
end
screenRelayout = FlightExit.relayout
scene:update(CrashLog.guard(Display.frame(flightFrame)))
end

-- Pilots made by New Pilot this session that have not entered their ship yet. The original plays Enter Ship's
-- intro only for these: New Pilot clears the flag A5+0x3312F (CODE 8 +0x239E), opening a pilot file sets it
-- (CODE 9 +0x4ADC, +0x5570), and the first Enter Ship sets it. A pilot read from its file is a new table, so it
-- never has the intro.
local introOwed = setmetatable({}, { __mode = "k" })
local function freshPilot(name, strict, date, difficulty)
    local pilot = PilotSave.new(assert(loadShip(128)), 128, missions, outfits, name, strict, date)
    Difficulty.set(pilot, difficulty or Difficulty.default)
    introOwed[pilot] = true
    return pilot
end

-- Previous live and logic checks still use their isolated single-slot checkpoints.
local lateCheckFlight
local isolatedCheck = os.getenv("EVO_FLIGHT_CONTROLS_CHECK") or os.getenv("EVO_CRASH_CHECK") or os.getenv("EVO_BETTER_MAP_CHECK") or os.getenv("EVO_JOURNAL_CHECK") or os.getenv("EVO_DIFFICULTY_CHECK") or os.getenv("EVO_CONTROLLER_CHECK") or not namedCheck and not os.getenv("EVO_MAIN_SCREEN_CHECK") and (os.getenv("EVO_CHECK_SOL") == "1" or os.getenv("EVO_PILOT_CHECK")
    or os.getenv("EVO_MAP_CHECK") or os.getenv("EVO_JUMP_CHECK") or os.getenv("EVO_TRADE_CHECK")
    or os.getenv("EVO_OUTFIT_CHECK") or os.getenv("EVO_SHIPYARD_CHECK") or os.getenv("EVO_LEGAL_CHECK")
    or os.getenv("EVO_MISSION_CHECK") or os.getenv("EVO_PILOT_UI_CHECK") or os.getenv("EVO_SPAWN_CHECK")
    or os.getenv("EVO_MISSION_TEXT_CHECK") or os.getenv("EVO_BOARDING_CHECK") or os.getenv("EVO_WEAPON_CHECK") or os.getenv("EVO_WEAPON_KILL_CHECK") or os.getenv("EVO_KEYS_CHECK") or os.getenv("EVO_HAZARD_CHECK") or os.getenv("EVO_MESSAGES_CHECK") or os.getenv("EVO_STORYLINE_CHECK") or os.getenv("EVO_JUMP_COMBAT_CHECK")
    or os.getenv("EVO_PREFERENCES_CHECK") or os.getenv("EVO_EXTRAS_CHECK") == "flight" or os.getenv("EVO_AI_CHECK")
    or os.getenv("EVO_COMMUNICATIONS_CHECK") or os.getenv("EVO_MISSION_SHIPS_CHECK") or os.getenv("EVO_HIRE_ESCORT_CHECK")
    or os.getenv("EVO_MOUSE_CHECK") or os.getenv("EVO_JUMP_VISUAL_CHECK") or os.getenv("EVO_FORKLIFT_CHECK") or os.getenv("EVO_AUTOPILOT_CHECK")
    or os.getenv("EVO_PLUGIN_FLIGHT_CHECK")
    or os.getenv("EVO_CHEATS_CHECK") or os.getenv("EVO_PROFILE_CHECK") or combatPanelCheckMode or damageCheckMode and damageCheckMode ~= "strict-restore")
if isolatedCheck then
    local pilot, problem, missing = PilotSave.read(saves, PilotSave.filename, decodePilot)
    local notice = not pilot and not missing and "Pilot save rejected" or nil
    if notice then io.stderr:write(notice .. ". " .. tostring(problem) .. "\n") end
    if os.getenv("EVO_CRASH_CHECK") and missing then
        pilot = freshPilot("Crash Fixture")
    end
    if os.getenv("EVO_FLIGHT_CONTROLS_CHECK") and missing then
        pilot = freshPilot("Flight Controls Fixture")
        assert(PilotSave.write(saves, PilotSave.filename, pilot, decodePilot))
    end
    if damageCheckMode and missing then
        assert(damageCheckMode ~= "combat-restore", "Missing live damage checkpoint")
        pilot = freshPilot("Damage Fixture", damageCheckMode == "strict")
        pilot.portId = 128
        if damageCheckMode == "pod" then pilot.outfits[154] = 1 end
        assert(PilotSave.write(saves, PilotSave.filename, pilot, decodePilot))
    end
    local function fly()
        local ok, failure = xpcall(flyPilot, debug.traceback, pilot or freshPilot(), PilotSave.filename, notice, not notice)
        if not ok then
            io.stderr:write(tostring(failure) .. "\n")
            os.exit(1)
        end
    end
    -- Checks that leave flight need the Main Screen callback before they start.
    if damageCheckMode == "standard" or damageCheckMode == "strict" or os.getenv("EVO_FLIGHT_CONTROLS_CHECK") then
        lateCheckFlight = fly
    else
        fly()
        return
    end
end

local function readPilot(slot)
    if slot.problem then
        io.stderr:write("Pilot save rejected. " .. slot.problem .. "\n")
        return nil, "Pilot save rejected."
    end
    local pilot, problem = PilotSave.read(saves, slot.filename, decodePilot)
    if not pilot then
        io.stderr:write("Pilot save rejected. " .. tostring(problem) .. "\n")
        return nil, "Pilot save rejected."
    end
    if pilot.dead then return nil, "This Strict pilot is dead." end
    return pilot
end

local function openPilot(pilot, filename)
    local remembered, problem = PilotSave.remember(saves, pilot.name)
    if not remembered then io.stderr:write("Could not remember pilot. " .. tostring(problem) .. "\n") end
    flyPilot(pilot, filename, not remembered and "Could not remember pilot" or nil, true)
end

local slots = PilotSave.list(saves)
local requested = os.getenv("EVO_OPEN_PILOT")
local forceNew = os.getenv("EVO_NEW_PILOT") == "1"
local last, lastProblem = PilotSave.lastName(saves)
local name = requested or last
local preferred, message
if name then
    preferred, message = PilotSave.find(slots, name)
    if not preferred then message = message or "Pilot not found." end
elseif lastProblem then
    io.stderr:write("Last Pilot record rejected. " .. lastProblem .. "\n")
    message = "Last Pilot record rejected."
end

local fallback, fallbackSlot
if preferred then
    local problem
    fallback, problem = readPilot(preferred)
    if fallback then fallbackSlot = preferred else message = problem end
end
if not fallback then
    -- With no Last Pilot record, the legacy slot sorts before the generated pilot names.
    for _, slot in ipairs(slots) do
        if slot ~= preferred then
            local pilot, problem
            if not slot.name or PilotSave.find(slots, slot.name) then
                pilot, problem = readPilot(slot)
            else
                problem = "More than one save uses that pilot name."
            end
            if pilot then fallback, fallbackSlot = pilot, slot; break end
            message = message or problem
        end
    end
end

local function startPilot()
PluginLoader.started(saves)
local replacing
if fallback and not forceNew and not message then
    openPilot(fallback, fallbackSlot.filename)
    return
end

local defaultNames = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", 128))
assert(defaultNames.isValid and defaultNames:readShort() == 6, "Missing default pilot names")
local defaultName = defaultNames:readPStr()
local yearOffset = Resource.Reader(Resource.Descriptor.typedIdentified("yëä®", 128))
assert(yearOffset.isValid, "Missing pilot year offset")
local offset = yearOffset:readSignedShort()
local view = NewPilotDialog.open(width, height, defaultName, message)
local checkDeathRefusal = damageCheckMode == "strict-restore" and DamageCheck.rejected(view)
local dialogIndex = scene:addEntity(view.layer)
if not namedCheck and not career and not checkDeathRefusal then PreferencesAudio.startIntro() end
Kestrel.setGameWindowTitle("New Pilot | Escape Velocity Override")
scene:onKeyEvent(CrashLog.guard(view.key))
scene:update(CrashLog.guard(Display.frame(function()
    if namedCheck then namedCheck.dialog(view, replacing and replacing.confirm) end
    if career then career:dialog(view) end
    if checkDeathRefusal then checkDeathRefusal(scene.currentTime) end
    local action
    if replacing then
        local answer = replacing.confirm.action
        if not answer then return end
        local closedConfirm = SceneEntity(Canvas(Size(1, 1)))
        closedConfirm.hidden = true
        scene:replaceEntity(replacing.index, closedConfirm)
        scene:onKeyEvent(view.key)
        local pilot = replacing.pilot
        replacing = nil
        if answer ~= "ok" then return end
        local filename, problem, detail = PilotSave.create(saves, pilot, decodePilot, true)
        if not filename then
            if detail then io.stderr:write(problem .. " " .. detail .. "\n") end
            view.setMessage(problem)
            return
        end
        fallback, fallbackSlot = pilot, { filename = filename }
        action = "replaced"
    else
        action = view.action
        view.action = nil
    end
    if action == "ok" then
        local pilot = freshPilot(view.name, view.strict, PilotSave.creationDate(offset), view.difficulty)
        local filename, problem, detail, taken = PilotSave.create(saves, pilot, decodePilot)
        if taken then
            -- The name is in use: ask whether to replace that pilot, as the original does. Cancel returns to the name.
            local confirm = NewPilotDialog.confirmReplace(width, height)
            local confirmIndex = scene:addEntity(confirm.layer)
            scene:onKeyEvent(confirm.key)
            replacing = { pilot = pilot, confirm = confirm, index = confirmIndex }
            return
        end
        if not filename then
            if detail then io.stderr:write(problem .. " " .. detail .. "\n") end
            view.setMessage(problem)
            return
        end
        fallback, fallbackSlot = pilot, { filename = filename }
    elseif action ~= "cancel" and action ~= "replaced" then
        return
    end
    if not fallback then os.exit(0) end
    PreferencesAudio.stopIntro()
    scene:onKeyEvent(function() end)
    local closed = SceneEntity(Canvas(Size(1, 1)))
    closed.hidden = true
    scene:replaceEntity(dialogIndex, closed)
    openPilot(fallback, fallbackSlot.filename)
end)))
end

-- WP6.1: the splash, then the Main Screen (presentation.md, "The Main Screen and the intro"). Checks that
-- open a pilot directly skip both.
-- suspendedFlight: the flight left with Escape, resumed by Enter Ship with the same pilot. mainCheck: the live
-- check, which runs across visits to the screen.
local suspendedFlight, mainCheck
local function mainScreen(returning)
    -- flyPilot's loadCue is local to flight. Sounds are kept, so none is collected while it plays.
    local cues = {}
    local function loadCue(id)
        if cues[id] then return cues[id] end
        local reference = Resource.Descriptor.typedIdentified("snd ", id)
        assert(reference:valid(), "Missing Override sound " .. id)
        cues[id] = Legacy.Macintosh.Sound(reference)
        return cues[id]
    end
    -- The Last Pilot is loaded on the Main Screen, alive or dead; a dead one can't enter its ship.
    local loaded, loadedSlot = fallback, fallbackSlot
    if preferred and fallbackSlot ~= preferred then
        local pilot = PilotSave.read(saves, preferred.filename, decodePilot)
        if pilot and pilot.dead then loaded, loadedSlot = pilot, preferred end
    end
    if returning then loaded, loadedSlot = returning.pilot, { filename = returning.slot } end
    local function pilotInfo()
        if not loaded then return nil end
        local ship = loadShip(loaded.shipId)
        local here = galaxy.systems[loaded.systemId]
        local _, status = legal:status(loaded, loaded.systemId)
        local _, rating = CombatRating.fromKills(loaded.kills)
        return { name = loaded.name, dead = loaded.dead, shipName = loaded.customShipName or (ship and ship.name),
            shipType = ship and ship.name, systemName = here and here.name or "Unknown", legal = status,
            rating = rating, date = PilotCalendar.current(loaded) }
    end
    local dialog, dialogIndex
    local function showDialog(layer)
        if dialogIndex then scene:replaceEntity(dialogIndex, layer) else dialogIndex = scene:addEntity(layer) end
    end
    local function closeDialog()
        local hidden = SceneEntity(Canvas(Size(1, 1)))
        hidden.hidden = true
        showDialog(hidden)
        dialog = nil
    end
    local prefsUI = PreferencesDialog.install(scene, width, height, function() return true end, function() end,
        function() end, loadCue(150))
    prefsUI.button.hidden = true
    local haikuShowing = false
    local extrasHook, checkControls
    local options = {
        scene = scene, width = width, height = height, info = pilotInfo,
        canEnter = function() return loaded ~= nil and not loaded.dead end,
        -- Port choice: the title music starts with the game only; leaving flight doesn't restart it.
        titleMusic = not returning and PreferencesAudio.startIntro() or nil, intro = function() return loaded ~= nil and introOwed[loaded] == true end,
        heldKeys = function()
            if checkControls and checkControls.held then return checkControls.held end
            -- The engine names only the left modifier keys. Option is Alt and Command the Super key.
            return { option = scene:keyDown(Key.LeftAlt), command = scene:keyDown(Key.LeftSuper),
                capsLock = false, f = scene:keyDown(Key.F), control = scene:keyDown(Key.LeftControl) }
        end,
        forklift = function()
            -- 0x10046348 grants it to the loaded pilot and plays snd 3000; the next save keeps it.
            if not loaded or not OutfitRules.unlockForklift(loaded) then return false end
            local sound = loadCue(3000)
            sound:play()
            return true
        end,
        update = function(now)
            if extrasHook then extrasHook() end
            if prefsUI.view then prefsUI.update() end
            if not dialog then return end
            if dialog.poll then dialog.poll() end
            local action = dialog.view.action
            dialog.view.action = nil
            if action then dialog.finish(action) end
        end,
        actions = {},
    }
    -- WP6.25: the crash log the last run left, once. Returns false when there is none.
    function options.startNotice(done, handle)
        PluginLoader.started(saves)
        local path, stamp = CrashLog.unseen()
        if not path and not PluginLoader.leftOut then return false end
        local text = PluginLoader.leftOut and PluginLoader.leftOutText or CrashReport.notice(path)
        if PluginLoader.leftOut and path then text = text .. "\n\n" .. CrashReport.notice(path) end
        local view = MissionDialogs.openText({ text = text, width = width, height = height })
        local enter = false
        showDialog(view.layer)
        handle.busyKey = function(event)
            if event:hasType(Event.Type.KeyDown) and (event.key == Key.Enter or event.key == Key.Escape) then enter = true end
        end
        if os.getenv("EVO_CRASH_NOTICE_CHECK") then print("CRASH_NOTICE_OK " .. tostring(path)); enter = true end
        dialog = { view = view, poll = function()
            local pressed = MissionDialogs.updateText(view, { enter = enter })
            enter = false
            if pressed then view.action = pressed end
        end, finish = function()
            if path then CrashLog.markSeen(stamp) end
            closeDialog()
            done()
            if os.getenv("EVO_CRASH_NOTICE_CHECK") then print("CRASH_NOTICE_CLOSED_OK"); os.exit(0) end
        end }
        return true
    end
    function options.haiku(done, handle)
        local image = Legacy.Macintosh.Picture(Resource.Descriptor.typedIdentified("PICT", Haiku.choose()))
        local panel = ClassicDialog.position(SceneEntity(image), (width - image.size.width) / 2,
            (height - image.size.height) / 2)
        local sound = loadCue(350)
        sound:play()
        haikuShowing = true
        local function close()
            haikuShowing = false
            closeDialog()
            Kestrel.setGameWindowTitle("Escape Velocity Override")
            done()
        end
        panel:onMouseRelease(close)
        showDialog(panel)
        Kestrel.setGameWindowTitle("Haikus | Escape Velocity Override")
        handle.busyKey = function(event)
            if event:hasType(Event.Type.KeyDown) and (event.key == Key.Escape or event.key == Key.Enter) then close() end
        end
    end
    function options.actions.new(done, handle)
        local defaultNames = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", 128))
        assert(defaultNames.isValid and defaultNames:readShort() == 6, "Missing default pilot names")
        local defaultName = defaultNames:readPStr()
        local yearOffset = Resource.Reader(Resource.Descriptor.typedIdentified("yëä®", 128))
        assert(yearOffset.isValid, "Missing pilot year offset")
        local offset = yearOffset:readSignedShort()
        local view = NewPilotDialog.open(width, height, defaultName, nil)
        showDialog(view.layer)
        handle.busyKey = view.key
        Kestrel.setGameWindowTitle("New Pilot | Escape Velocity Override")
        local function finished()
            closeDialog()
            Kestrel.setGameWindowTitle("Escape Velocity Override")
            done()
        end
        local nameDialog
        nameDialog = { view = view, finish = function(action)
            if action == "cancel" then finished() return end
            if action ~= "ok" then return end
            -- WP3.6b: the original then asks for the ship's name (CODE 4 0x0040277C-0x004027B0). The prompt
            -- ends with the ship's long name; the default is STR# 128 entry 4-6 at random, at most 20
            -- characters; Cancel abandons the new pilot.
            local name, strict, difficulty = view.name, view.strict, view.difficulty
            local shuttle = ships.ships[128]
            local shipNames = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", 128))
            assert(shipNames.isValid and shipNames:readShort() == 6, "Missing default ship names")
            local pick, shipName = math.random(4, 6)
            for _ = 1, pick do shipName = shipNames:readPStr() end
            local christen = CaptureDialog.rename(width, height, shipName, loadCue(150),
                "Now, please christen your brand-new " .. shuttle.longName .. ":")
            showDialog(christen.layer)
            handle.busyKey = christen.key
            dialog = { view = christen, finish = function(choice)
                if choice ~= "ok" then finished() return end
                local pilot = freshPilot(name, strict, PilotSave.creationDate(offset), difficulty)
                pilot.customShipName = christen.name
                local filename, problem, detail, taken = PilotSave.create(saves, pilot, decodePilot)
                local function backToName()
                    view = NewPilotDialog.open(width, height, name, problem)
                    showDialog(view.layer)
                    handle.busyKey = view.key
                    nameDialog.view = view
                    dialog = nameDialog
                end
                if taken then
                    -- The name is in use: ask whether to replace that pilot, as the original does.
                    local confirm = NewPilotDialog.confirmReplace(width, height)
                    showDialog(confirm.layer)
                    handle.busyKey = confirm.key
                    dialog = { view = confirm, finish = function(answer)
                        if answer ~= "ok" then problem = nil; backToName() return end
                        local replaced, replaceProblem, replaceDetail = PilotSave.create(saves, pilot, decodePilot, true)
                        if not replaced then
                            if replaceDetail then io.stderr:write(replaceProblem .. " " .. replaceDetail .. "\n") end
                            problem = replaceProblem
                            backToName()
                            return
                        end
                        loaded, loadedSlot = pilot, { filename = replaced }
                        finished()
                    end }
                    return
                end
                if not filename then
                    -- Back to the name, with the reason (a port choice: the original checked the file later).
                    if detail then io.stderr:write(problem .. " " .. detail .. "\n") end
                    view = NewPilotDialog.open(width, height, name, problem)
                    showDialog(view.layer)
                    handle.busyKey = view.key
                    nameDialog.view = view
                    dialog = nameDialog
                    return
                end
                loaded, loadedSlot = pilot, { filename = filename }
                finished()
            end }
        end }
        dialog = nameDialog
    end
    -- WP6.16: "In <system>, <date>, <credits> cr" for a backup's row.
    local function describeBackup(backup)
        local text = MissionTracker.readSaveText(backup.path)
        local pilot = text and decodePilot(text)
        if not pilot then return "(unreadable)" end
        local here = galaxy.systems[pilot.systemId]
        return string.format("%s, %s, %s cr", here and here.name or "Unknown", PilotCalendar.current(pilot),
            tostring(pilot.credits))
    end
    function options.actions.open(done, handle)
        local function opened(pilot, slot)
            -- WP6.4d: a pilot made with a different plug-in set asks first.
            local differs, made, now = false
            if pilot then differs, made, now = PilotSave.pluginMismatch(pilot) end
            if differs then
                local warning = ModManager.pilotWarning(width, height, pilot.name, made, now)
                showDialog(warning.layer)
                handle.busyKey = warning.key
                dialog = { view = warning, finish = function(choice)
                    if choice == "open" then loaded, loadedSlot = pilot, slot end
                    closeDialog()
                    done()
                end }
                return
            end
            if pilot then loaded, loadedSlot = pilot, slot end
            closeDialog()
            done()
        end
        local showList
        local function showBackups(slot)
            local view = MainScreen.backupDialog(width, height, slot, PilotSave.backups(saves, slot.filename), describeBackup)
            showDialog(view.layer)
            handle.busyKey = view.key
            dialog = { view = view, finish = function(action)
                if action == "restore" then
                    local pilot, problem = PilotSave.restore(saves, slot.filename, view.backup, decodePilot, slot.name)
                    if not pilot then
                        io.stderr:write("Backup not restored: " .. tostring(problem) .. "\n")
                        showList()
                        return
                    end
                    -- A paused flight belongs to the replaced file.
                    if suspendedFlight then suspendedFlight.discard(); suspendedFlight = nil end
                    opened(pilot, slot)
                    return
                end
                showList()
            end }
        end
        showList = function()
            local view = MainScreen.openPilotDialog(width, height, PilotSave.list(saves),
                function(slot) return #PilotSave.backups(saves, slot.filename) end)
            showDialog(view.layer)
            handle.busyKey = view.key
            dialog = { view = view, finish = function(action)
                if action == "open" then
                    local slot = view.slot
                    opened(not slot.problem and PilotSave.read(saves, slot.filename, decodePilot) or nil, slot)
                    return
                elseif action == "backups" then
                    showBackups(view.slot)
                    return
                end
                closeDialog()
                done()
            end }
        end
        showList()
    end
    -- WP6.4c: the Mod Manager (M). Done writes Plug-ins.txt; it applies on the next start.
    function options.bible(done, handle)
        if loaded then BibleRules.observeOwned(BibleDialog.catalog, loaded) end
        local view = BibleDialog.open(BibleDialog.catalog, loaded, Display.layout.width, Display.layout.height)
        showDialog(view.layer)
        handle.busyKey = view.key
        dialog = { view = view, finish = function()
            closeDialog()
            done()
        end }
    end
    function options.mods(done, handle)
        local model = ModManager.fromFiles(files, saves)
        model.opening = true
        local function show()
            local view = ModManager.dialog(width, height, model)
            showDialog(view.layer)
            handle.busyKey = view.key
            dialog = { view = view, finish = function(action)
                if action == "done" or action == "cancel" then
                    if action == "done" then
                        local ok, problem = ModManager.save(model, saves)
                        if not ok then io.stderr:write("Plug-in list not saved: " .. tostring(problem) .. "\n") end
                    end
                    closeDialog()
                    done()
                    return
                end
                if action == "folder" then ModManager.openFolder(mainCheck and mainCheck.files or files, model)
                else ModManager.apply(model, action) end
                show()
            end }
        end
        show()
    end
    -- Check for Updates. An engine built before it has no button.
    options.updates = UpdateCheck.available(Kestrel) and function(done, handle)
        local engine = mainCheck and mainCheck.updates or Kestrel
        local state
        engine.startUpdateCheck()
        local function show()
            state = engine.updateCheckState()
            local lines, download = UpdateCheck.result(CrashReport.portVersion, state, engine.updateCheckReply())
            local view = UpdateCheck.dialog(width, height, lines, download)
            showDialog(view.layer)
            handle.busyKey = view.key
            dialog = { view = view, poll = function()
                if engine.updateCheckState() ~= state then show() end
            end, finish = function(action)
                if action == "download" and not engine.openDownloadPage() then
                    local failed = UpdateCheck.dialog(width, height, { "Your web browser could not be opened. The page is",
                        UpdateCheck.address }, false)
                    showDialog(failed.layer)
                    handle.busyKey, dialog.view = failed.key, failed
                    return
                end
                closeDialog()
                done()
            end }
        end
        show()
    end or nil
    function options.actions.prefs(done, handle)
        prefsUI.open()
        handle.busyKey = function(event) prefsUI.key(event) end
        local wait
        wait = function()
            if prefsUI.view then return end
            options.prefsWait = nil
            done()
        end
        options.prefsWait = wait
    end
    function options.actions.enter()
        local pilot, slot = loaded, loadedSlot
        if pilot then introOwed[pilot] = nil end
        local paused = suspendedFlight
        suspendedFlight = nil
        if paused and paused.pilot == pilot and not paused.ended then paused.resume() return end
        if paused then paused.discard() end
        openPilot(pilot, slot.filename)
    end
    function options.actions.quit() os.exit(0) end
    if os.getenv("EVO_MAIN_SCREEN_CHECK") then
        if not mainCheck then
            Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", 256))
            mainCheck = { controls = { flight = function() return FlightExit.current end } }
            -- The check presses Open Mods Folder without a window opening.
            mainCheck.files = { openModsFolder = function() mainCheck.folderOpened = true return true end }
            mainCheck.controls.folderOpened = function() return mainCheck.folderOpened end
            -- The check answers for GitHub, and opens no web page.
            local updates = { state = 1, reply = "", opened = 0, started = 0 }
            mainCheck.controls.updates = updates
            mainCheck.updates = {
                startUpdateCheck = function() updates.started = updates.started + 1 end,
                updateCheckState = function() return updates.state end,
                updateCheckReply = function() return updates.reply end,
                openDownloadPage = function() updates.opened = updates.opened + 1 return updates.opened > 1 end,
            }
            mainCheck.step = MainScreenCheck.new(mainCheck.controls)
        end
        checkControls = mainCheck.controls
        checkControls.info, checkControls.pilot = pilotInfo, function() return loaded end
        checkControls.haiku = function() return haikuShowing end
        checkControls.mods = function()
            local view = dialog and dialog.view
            return view and view.rowButtons and view or nil
        end
        checkControls.updateDialog = function()
            local view = dialog and dialog.view
            return view and view.kind == "updates" and view or nil
        end
        checkControls.christen = function()
            local view = dialog and dialog.view
            return view and view.kind == "rename" and view or nil
        end
        checkControls.prefs = function() return prefsUI end
        checkControls.prefsOnTop = function()
            return prefsUI.view ~= nil and prefsUI.index > MainScreen.current.index
        end
        -- WP6.16: the loaded pilot's backups, the Backups buttons and the backup list.
        checkControls.backups = function() return loadedSlot and PilotSave.backups(saves, loadedSlot.filename) or {} end
        checkControls.pilotFile = function() return saves:file(loadedSlot.filename).path end
        checkControls.backupList = function()
            local view = dialog and dialog.view
            return view and view.backups and view or nil
        end
        checkControls.backupButton = function(index)
            local view = dialog and dialog.view
            local button = view and view.backupButtons and view.backupButtons[index]
            if not button then return nil end
            return { x = view.layer.position.x + button.position.x + button.size.width / 2,
                y = view.layer.position.y + button.position.y + button.size.height / 2 }
        end
        checkControls.openButton = function(index)
            local view = dialog and dialog.view
            local button = view and view.buttons and view.buttons[index]
            if not button then return nil end
            return { x = view.layer.position.x + button.position.x + button.size.width / 2,
                y = view.layer.position.y + button.position.y + button.size.height / 2 }
        end
        local step = mainCheck.step
        local hook = extrasHook
        extrasHook = function() if hook then hook() end checkControls.inFlight = false step() end
        local enter = options.actions.enter
        options.actions.enter = function()
            enter()
            if not mainCheck.entered then
                mainCheck.entered = true
                print("MAIN_SCREEN_ENTER_OK the intro screen, then flight in " .. galaxy.systems[loaded.systemId].name)
            end
            FlightExit.hook = function() checkControls.inFlight = true step() end
        end
    end
    local baseUpdate = options.update
    options.update = function(now)
        baseUpdate(now)
        if FlightExit.screenChecks then FlightExit.screenChecks(now) end
        if options.prefsWait then options.prefsWait() end
        if BibleCheck and MainScreen.current then
            BibleCheck.titleDialog = dialog and dialog.view
            BibleCheck.step()
        end
    end
    Kestrel.setGameWindowTitle("Escape Velocity Override")
    if os.getenv("EVO_EXTRAS_CHECK") == "haiku" then
        ExtrasCheck.title(scene, function() return haikuShowing end, function(step) extrasHook = step end)
    end
    MainScreen.current = MainScreen.install(options)
    -- WP6.8: a resized window re-centres the Main Screen.
    screenRelayout = function(layout)
        if MainScreen.current and MainScreen.current.place then MainScreen.current.place(layout.width, layout.height) end
        PreferencesDialog.relayout(prefsUI, layout.width, layout.height)
        if dialog and dialog.view.catalog == BibleDialog.catalog then
            BibleDialog.place(dialog.view, layout.width, layout.height)
        end
    end
end
FlightExit.leave = function(suspended)
    suspendedFlight = suspended
    mainScreen(suspended)
end

if lateCheckFlight then
    lateCheckFlight()
elseif namedCheck or career or requested or forceNew or damageCheckMode then
    startPilot()
else
    MainScreen.splash(scene, width, height, mainScreen)
end
