-- The packaged app's test game (package-macos.sh --engine-only --smoke). The original game data isn't in git, so CI
-- starts the app with this in its place. It uses what the game needs from the package: the scenario folder, the
-- bundled fonts, the save folder and a window that draws.
local function run()
    for id = 1, 4 do Kestrel.importScript(Resource.Descriptor.typedIdentified("LuaS", id)) end
    local files = Kestrel.Sandbox.Files
    local scenarios, scenario = files.allScenarios(), nil
    for i = 1, scenarios.count do
        if scenarios:at(i).packageID == "ev-override" then scenario = scenarios:at(i) end
    end
    files.setActiveScenario(assert(scenario, "The scenario folder has no ev-override package"))
    Kestrel.loadScenarioData()

    local home = assert(os.getenv("EVO_DATA_HOME"), "The launcher didn't set EVO_DATA_HOME")
    local saves = PilotSave.directory(files)
    assert(saves.path == home .. "/Saves", "Saves would go to " .. saves.path)
    local path = saves:file("package-test.txt").path
    -- The game's own save code: a new file, a refused second one, a replacement, and reading it back.
    os.remove(path)
    assert(MissionTracker.writeSaveText(path, "first\n", true))
    assert(not MissionTracker.writeSaveText(path, "second\n", true), "A new save replaced an existing one")
    assert(MissionTracker.readSaveText(path) == "first\n", "The refused save changed the file")
    assert(MissionTracker.writeSaveText(path, "saved\n"))
    assert(MissionTracker.readSaveText(path) == "saved\n", "The save didn't read back")

    local width, height = 640, 240
    Kestrel.setGameWindowSize(Size(width, height))
    Kestrel.setGameWindowTitle("EV Override package test")
    local scene = Scene.current
    -- package-macos.sh looks for these two colours in the picture: a blue panel and white text on it.
    local canvas = Canvas(Size(width, height))
    canvas.penColor = Color(40, 60, 120, 255)
    canvas:fillRect(Rect(0, 0, width, height))
    canvas.penColor = Color(255, 255, 255, 255)
    for line, name in ipairs({ "Arimo", "Coppet", "Nimbus Roman" }) do
        canvas.font = assert(Font.namedFont(name, 32), "No font " .. name)
        canvas:layoutText("EV Override in " .. name)
        canvas:drawText(Point(40, 60 * line - 20))
    end
    canvas:rebuildEntityTexture()
    local panel = SceneEntity(canvas)
    panel.anchorPoint = AxisOrigin.TopLeft
    panel.position = Point(0, 0)
    scene:addEntity(panel)
    print("PACKAGE_TEST_LOADED saves=" .. saves.path)

    local frames, asked = 0, false
    scene:update(function()
        frames = frames + 1
        if not asked and scene.currentTime >= 0.5 then
            asked = true
            Renderer.saveScreenshot(home .. "/package-test.png")
        elseif asked and scene.currentTime >= 1.5 then
            print(("PACKAGE_TEST_OK %d frames drawn"):format(frames))
            io.stdout:flush()
            os.exit(0)
        end
    end)
end

local ok, problem = xpcall(run, debug.traceback)
if not ok then
    print("PACKAGE_TEST_FAILED " .. tostring(problem))
    io.stdout:flush()
    os.exit(1)
end
