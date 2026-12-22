MissionTextCheck = {}

function MissionTextCheck.new(c)
    local root = assert(os.getenv("EVO_MISSION_TEXT_STATE"))
    local witness = "mission-name-witness.txt"
    local seq = 0
    local function wait(predicate)
        while not predicate() do coroutine.yield() end
    end
    local function request(phase, input, x, y)
        seq = seq + 1
        local path = ("%s/state-%d.txt"):format(root, seq)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n"):format(seq, phase, Kestrel.scaleFactor(),
            math.floor(x or 0), math.floor(y or 0), input or "clicks 1"))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function click(phase, view, frame)
        request(phase, nil, view.left + frame.x + frame.width / 2, view.top + frame.y + frame.height / 2)
        wait(function() return c.textView() ~= view end)
    end
    local function active(id)
        for _, view in ipairs(c.rules:active(c.pilot)) do if view.id == id then return view end end
    end
    local function console(phase)
        request(phase, "key Grave")
        wait(function() return c.console.open end)
    end
    local function command(phase, line, expected, edit)
        request(phase, (edit and "edit-command " or "command ") .. line)
        wait(expected)
    end
    local function text(offer)
        local current = c.textView()
        return current and (current.isOffer == true) == offer and current
    end
    local function hasOutput(fragment)
        for _, line in ipairs(c.console.lines) do if line:find(fragment, 1, true) then return true end end
    end
    local samples
    local steps = coroutine.create(function()
        assert(c.console and not c.pilot.strict, "Console fixture needs a new Standard Play pilot")
        assert(#c.keyNames == 128)
        local grave
        for index, name in ipairs(c.keyNames) do
            if name == Preferences.consoleKey then grave = index - 1 end
        end
        assert(grave and not Preferences.byCode[grave], "The console key ` can be bound to a game control")
        print("MISSION_CONSOLE_KEY_OK ` (STR# 129 code " .. grave .. ") held back from the game controls")
        if c.mode == "restore" then
            assert(c.pilot.lastPortId == nil, "Last takeoff was written to the pilot save")
            local file = assert(io.open(witness, "rb"))
            local expected = file:read("*a")
            file:close()
            local view = assert(active(155))
            assert(view.specialShipName == expected and view.name:find(expected, 1, true))
            assert(c.rules:missionText(view, "BriefText", c.pilot):find(expected, 1, true))
            assert(c.pilot.tracker:isSet(1) and c.pilot.tracker:isSet(100))
            print("MISSION_CONSOLE_COLD_RESTORE_OK")
            return
        end
        assert(not c.pilot.tracker:isSet(100) and #c.rules:active(c.pilot) == 0)
        samples = MissionTextAudit.check(c.rules, c.pilot)

        console("open")
        command("log-on", "log on", function() return c.console.log end)
        command("set-bits", "set 100 511", function() return c.pilot.tracker:isSet(100) and c.pilot.tracker:isSet(511) end)
        command("clear-bit", "clear 511x", function() return not c.pilot.tracker:isSet(511) end, true)
        command("go-earth", "go sol earth", function() return c.port() and c.port().object.id == 128 end)
        console("earth-console")
        command("diagnose", "mission 149", function() return hasOutput("No offer here") end)
        assert(hasOutput("100, bit 100 is set") and hasOutput("AvailRecord"))
        command("offer-story", "offer 149", function() return text(true) end)
        local offer = text(true)
        assert(offer.offer.id == 149 and offer.yes and offer.no)
        click("story-yes", offer, offer.itemFrames[MissionDialogs.offerItems.yes])
        wait(function() return text(false) end)
        local briefing, story = text(false), assert(active(149))
        assert(briefing.text == c.rules:missionText(story, "BriefText", c.pilot))
        click("story-briefing", briefing, briefing.itemFrames[MissionDialogs.textItems.okay])
        local credits = c.pilot.credits
        console("complete-console")
        command("complete-story", "complete 149", function() return text(false) end)
        local result = text(false)
        assert(not active(149) and c.pilot.tracker:isSet(1) and c.pilot.credits == credits + story.payment)
        assert(result.text == c.rules:missionText(story, "CompText", c.pilot) and result.text:find(c.pilot.name, 1, true))
        click("story-result", result, result.itemFrames[MissionDialogs.textItems.okay])

        console("outpost-console")
        local outpost = c.galaxy.objects[143]
        command("go-outpost", ("go %d 143"):format(outpost.fields.System),
            function() return c.port() and c.port().object.id == 143 end)
        assert(c.pilot.portId == 143 and c.pilot.lastPortId == 128)
        console("refuse-console")
        command("offer-refuse", "offer 155", function() return text(true) end)
        offer = text(true)
        click("refuse", offer, offer.itemFrames[MissionDialogs.offerItems.no])
        assert(not active(155))

        console("name-console")
        command("offer-name", "offer 155", function() return text(true) end)
        offer = text(true)
        local name = assert(offer.offer.specialShipName)
        assert(name ~= "" and offer.text:find(c.pilot.name, 1, true))
        assert(offer.name == (OriginalBehaviour.isFixed("snBeforeAccept") and "Destroy Voinian " .. name or "Destroy Voinian "))
        click("name-yes", offer, offer.itemFrames[MissionDialogs.offerItems.yes])
        wait(function() return text(false) end)
        briefing = text(false)
        assert(briefing.text:find(name, 1, true) and active(155).specialShipName == name)
        assert(not briefing.text:find("<SN>", 1, true))
        local file = assert(io.open(witness, "wb"))
        file:write(name)
        file:close()
        click("name-briefing", briefing, briefing.itemFrames[MissionDialogs.textItems.okay])
        console("log-console")
        command("log-off", "log off", function() return not c.console.log end)
        request("close", "key Grave")
        wait(function() return not c.console.open end)

        assert(#samples == 5)
        for index, sample in ipairs(samples) do
            assert(sample.field ~= "description" and sample.field ~= "QuickBrief", "Sample requires a different dialog")
            c.show({ sample.text })
            wait(function() return text(false) end)
            local view = text(false)
            local frame = view.itemFrames[MissionDialogs.textItems.text]
            assert(view.text == sample.text and view.dialog.interfaceList == 3003 and #view.pages == 1)
            assert(view.paragraphHeight <= frame.height and frame.y + view.paragraphHeight <= view.itemFrames[1].y,
                "Mission text is clipped or overlaps the buttons")
            print(("MISSION_TEXT_SAMPLE %d desc=%d mission=%d field=%s chars=%d height=%.1f frame=%d")
                :format(index, sample.id, sample.offer.id, sample.field, sample.length, view.paragraphHeight, frame.height))
            click("sample" .. index, view, view.itemFrames[MissionDialogs.textItems.okay])
        end
        print("MISSION_CONSOLE_LIVE_OK")
    end)
    return function()
        local ok, failure = coroutine.resume(steps)
        if not ok then error(debug.traceback(steps, failure), 0) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
