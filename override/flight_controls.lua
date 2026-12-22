FlightControls = { screenshotNumber = 0 }

function FlightControls.screenshotKey(scene)
    local held = scene and scene:keyDown(Key.F12)
    local pressed = held and not FlightControls.screenshotHeld
    FlightControls.screenshotHeld = held
    if not pressed or not Preferences.flightExtrasEnabled() or not Renderer.saveScreenshot then return end
    local parent = FlightControls.saves.path:match("^(.*)[/\\][^/\\]+$") or "."
    local directory = assert(Kestrel.Sandbox.DirectoryReference.usingPath(parent)):directory("Screenshots")
    local stamp = os.date("%Y-%m-%d_%H-%M-%S")
    local file
    repeat
        FlightControls.screenshotNumber = FlightControls.screenshotNumber + 1
        file = directory:file(("%s-%03d.png"):format(stamp, FlightControls.screenshotNumber))
    until not file.exists
    Renderer.saveScreenshot(file.path)
    FlightControls.lastScreenshot = file.path
end

function FlightControls.check(c)
    local directory = assert(os.getenv("EVO_FLIGHT_CONTROLS_STATE"))
    local count, started = 0, nil
    local function request(phase, key)
        count = count + 1
        local path = ("%s/state-%d.txt"):format(directory, count)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint 0 0\nkey %s\n"):format(
            count, phase, Kestrel.scaleFactor(), key))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function waitFor(predicate)
        while not predicate() do coroutine.yield() end
    end
    local steps = coroutine.create(function()
        local traffic = c.traffic
        waitFor(function() return c.frame() > 0 end)
        local fixed = OriginalBehaviour.mode() == "fixed"
        assert(Preferences.flightExtrasEnabled() == fixed)
        assert(OriginalBehaviour.isFixed("confirmLeaveFlight") == fixed)
        Preferences.data.flightExtras = not fixed
        assert(Preferences.assign(Preferences.data, "hostileTarget", Preferences.byKey[Key.G], Preferences.byCode))
        assert(Preferences.save(Preferences.data))
        assert(type(Renderer.windowFocused) == "boolean", "Missing native window focus API")
        local gain = Preferences.data.volume / 8
        PreferencesAudio.update(false)
        assert(PreferencesAudio.readGain() == 0, "Background gain did not mute")
        PreferencesAudio.update(true)
        assert(PreferencesAudio.readGain() == gain, "Volume did not return on focus")
        Preferences.data.backgroundMute = false
        PreferencesAudio.update(false)
        assert(PreferencesAudio.readGain() == gain, "Mute preference did not disable muting")
        Preferences.data.backgroundMute = true
        print("FLIGHT_CONTROLS_MUTE_OK")

        traffic.pending = {}
        while #traffic.ships > 0 do traffic:remove(traffic.ships[#traffic.ships]) end
        c.body:halt()
        local function place(distance, hostile)
            local target = { shipId = 128, class = traffic.rules.data.ships[128], govt = 128, aiType = 0 }
            traffic:spawn({ target }, c.body.position, false)
            target.body.position = Point(c.body.position.x + distance, c.body.position.y)
            target.controller = function() target.body:halt(); target.hostileToPlayer = hostile end
            target.hostileToPlayer = hostile
            return target
        end
        place(40, false)
        local near, far = place(100, true), place(180, true)
        traffic.panel.target = far
        for _, step in ipairs({ {"hostile-first", near}, {"hostile-next", far}, {"hostile-wrap", near} }) do
            request(step[1], "G")
            waitFor(function() return traffic.panel.target == step[2] end)
        end
        print("FLIGHT_CONTROLS_TARGET_OK")

        request("pause", "F5")
        waitFor(c.playerInfo)
        assert(traffic.paused)
        local frame, since = c.frame(), Scene.current.currentTime
        waitFor(function() return Scene.current.currentTime - since > 0.35 end)
        assert(c.frame() == frame and c.playerInfo())
        request("unpause", "Escape")
        waitFor(function() return not c.playerInfo() and c.frame() > frame end)
        print("FLIGHT_CONTROLS_PAUSE_OK")

        request("screenshot", "F12")
        waitFor(function()
            local path = FlightControls.lastScreenshot
            local png = path and io.open(path, "rb")
            if not png then return false end
            local valid = png:read(8) == "\137PNG\r\n\26\n"
            png:close()
            return valid
        end)
        print("FLIGHT_CONTROLS_SCREENSHOT_OK " .. FlightControls.lastScreenshot)

        request("prompt", "Escape")
        waitFor(c.prompt)
        assert(traffic.paused)
        request("cancel", "Escape")
        waitFor(function() return not c.prompt() and not traffic.paused end)
        c.pilot.credits = c.savedCredits() + 10
        request("confirm-prompt", "Escape")
        waitFor(c.prompt)
        request("confirm", "Enter")
        waitFor(function() return c.abandonedFlight() end)
        assert(c.abandonedFlight().pilot.credits == c.savedCredits())
        print("FLIGHT_CONTROLS_ESCAPE_OK")
    end)
    return function(_, now)
        started = started or now
        assert(now - started < 45, "Flight controls check timed out at request " .. count)
        local ok, failure = coroutine.resume(steps)
        if not ok then error(debug.traceback(steps, tostring(failure))) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
