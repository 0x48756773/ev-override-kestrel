PreferencesCheck = {}

function PreferencesCheck.new(body, weapons)
    local directory = assert(os.getenv("EVO_PREFERENCES_STATE"))
    local ui, scene = Preferences.ui, Scene.current
    local sequence = 0
    local function request(phase, view, item, input, xOffset)
        sequence = sequence + 1
        local x, y = 0, 0
        if item then
            local frame = assert(view.itemFrames[item])
            x = view.left + frame.x + (xOffset or frame.width / 2)
            y = view.top + frame.y + (xOffset and frame.height - 8 or frame.height / 2)
        end
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n"):format(sequence, phase,
            Kestrel.scaleFactor(), math.floor(x), math.floor(y), input or "clicks 1"))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end

    local function waitFor(predicate)
        while not predicate() do coroutine.yield() end
    end

    local steps = coroutine.create(function()
        local startingMode = os.getenv("EVO_PREFERENCES_START_MODE") or "original"
        local endingMode = startingMode == "fixed" and "original" or "fixed"
        assert(not Preferences.override and OriginalBehaviour.mode() == startingMode)
        assert(Preferences.data.volume == 3 and PreferencesAudio.readGain() == 3 / 8)
        local music = assert(PreferencesAudio.startIntro())
        assert(music.playingCount == 1)
        request("open-prefs", nil, nil, "key F10")
        waitFor(function() return ui.view end)
        -- Every control has a box on the Keys tab.
        for _, control in ipairs(Preferences.controls) do assert(ui.view.itemFrames[control[2]], "No box for " .. control[2]) end
        request("prefs", ui.view, "thrust")
        waitFor(function() return ui.view.selected == "thrust" end)
        request("duplicate", nil, nil, "key Space")
        waitFor(function() return ui.view.message end)
        assert(ui.draft.keys.thrust == 118 and ui.view.message:find("Fire Primary", 1, true))
        request("set-thrust", nil, nil, "key G")
        waitFor(function() return ui.draft.keys.thrust == 13 end)
        request("select-fire", ui.view, "primaryFire")
        waitFor(function() return ui.view.selected == "primaryFire" end)
        request("set-fire", nil, nil, "key H")
        waitFor(function() return ui.draft.keys.primaryFire == 12 end)
        request("tab-display", ui.view, "tab:display")
        waitFor(function() return ui.view.tab == "display" end)
        request("volume", ui.view, "volume", nil, 4 * 18 + 7)
        waitFor(function() return ui.draft.volume == 4 end)
        assert(PreferencesAudio.readGain() == 0.5 and music.playingCount == 1)
        request("tab-controller", nil, nil, "keys Tab Tab")
        waitFor(function() return ui.view.tab == "controller" end)
        for _, control in ipairs(Preferences.controls) do assert(ui.view.itemFrames[control[2]], "No button for " .. control[2]) end
        request("tab-game", ui.view, "tab:game")
        waitFor(function() return ui.view.tab == "game" end)
        request("speed-slider", ui.view, "speed", nil, 79)
        waitFor(function() return ui.draft.speed ~= 100 end)
        assert(ui.draft.speed >= 123 and ui.draft.speed <= 126)
        request("bugs-fixed", ui.view, "mode:" .. endingMode)
        waitFor(function() return ui.draft.mode == endingMode end)
        assert(OriginalBehaviour.mode() == startingMode)
        request("apply", ui.view, "ok")
        waitFor(function() return not ui.view end)
        assert(OriginalBehaviour.mode() == endingMode
            and OriginalBehaviour.isFixed("boardHeadingWrap") == (endingMode == "fixed"))
        assert(Preferences.bindings.primaryFire == Key.H and Preferences.bindings.thrust == Key.G)
        local saved = assert(Preferences.decode(assert(MissionTracker.readSaveText(Preferences.path)), Preferences.byCode))
        assert(Preferences.encode(saved) == Preferences.encode(Preferences.data))
        PreferencesAudio.stopIntro()
        assert(music.playingCount == 0)
        print("PREFERENCES_DIALOGS_OK")

        body:halt()
        local shots = weapons.totals.launched
        request("old-keys", nil, nil, "keys Up Space")
        waitFor(function() return scene:keyDown(Key.Space) end)
        waitFor(function() return not scene:keyDown(Key.Space) end)
        assert(body.speed == 0 and weapons.totals.launched == shots)
        request("fly", nil, nil, "key G")
        waitFor(function() return body.speed > 0 end)
        request("fire", nil, nil, "key H")
        waitFor(function() return weapons.totals.launched > shots end)
        print("PREFERENCES_FLIGHT_OK")

        -- WP6.29: the HD Remaster is switched off and on in flight (run.ps1 -PreferencesCheck -HD).
        if not SpriteIndex.hasHD() then return end
        local traffic = weapons.options.traffic
        local panel, panelColors = traffic.panel
        local function follows(on)
            assert(SpriteIndex.hd == on and Preferences.data.hdRemaster == on)
            assert(panel.colors ~= panelColors)
            panelColors = panel.colors
            local class, _, sprite = weapons.options.ship()
            assert(sprite.picture == SpriteIndex.load(class.id).picture, "The player's ship kept its picture")
            for _, ship in ipairs(traffic.ships) do
                assert(ship.sprite.picture == SpriteIndex.load(ship.shipId).picture, "A ship kept its picture")
                assert(ship.body.physics and not ship.entity.hidden)
            end
        end
        local function switch(on, open, click, apply)
            local before, generation = {}, SpriteIndex.generation
            request(open, nil, nil, "key F10")
            waitFor(function() return ui.view end)
            for _, ship in ipairs(traffic.ships) do before[ship] = { ship.body.motion.x, ship.body.motion.y, ship.entity } end
            if ui.view.tab ~= "display" then ui.view.show("display") end
            request(click, ui.view, "hdRemaster:" .. tostring(on))
            waitFor(function() return ui.draft.hdRemaster == on end)
            assert(SpriteIndex.hd ~= on, "The switch waits for OK")
            request(apply, ui.view, "ok")
            waitFor(function() return not ui.view and SpriteIndex.generation == generation + 1 end)
            coroutine.yield()
            follows(on)
            for ship, old in pairs(before) do
                local motion = ship.body.motion
                assert(ship.removed or ship.entity ~= old[3])
                assert(old[3].hidden, "A ship's old picture is still drawn")
                assert(ship.removed or math.abs(motion.x - old[1]) + math.abs(motion.y - old[2]) < 200, "A ship jumped")
            end
        end
        follows(true)
        -- The landing screen redraws its picture when the switch is used at a port.
        local port = Spaceport.open(traffic.system, traffic.system.objects[1], 832, 624, function() end,
            function() return "" end, 688)
        local landingHD = port.pictureHD
        assert(landingHD == Resource.Descriptor.typedIdentified("sïmg", port.pictureId):valid())
        switch(false, "hd-before", "hd-off", "hd-off-apply")
        port.refreshArt()
        assert(not port.pictureHD, "The landing picture stayed HD")
        switch(true, "hd-classic", "hd-on", "hd-on-apply")
        port.refreshArt()
        assert(port.pictureHD == landingHD)
        request("hd-after", nil, nil, "key H")
        waitFor(function() return scene:keyDown(Key.H) end)
        print(("PREFERENCES_HD_OK ships=%d landing=%s"):format(#traffic.ships, tostring(landingHD)))
    end)
    return function()
        local ok, issue = coroutine.resume(steps)
        if not ok then error(debug.traceback(steps, issue), 0) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
