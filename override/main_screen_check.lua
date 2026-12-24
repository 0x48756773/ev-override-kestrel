-- WP6.1 live check: the splash and the Main Screen from a fresh directory, with real keys and clicks.
-- It follows the opening animation, the empty pilot box, a refused Enter Ship, New Pilot, the orbs, About and
-- its Option branch with the forklift, the haikus, Set Prefs, and the new pilot's Enter Ship intro screen
-- into flight. Then Escape leaves flight, Enter Ship resumes it, and the pilot opened from its file replaces it
-- with no intro screen.
-- Captures: main-empty.png, main-pilot.png, about.png, intro-screen.png, main-plugins.png, main-return.png.
MainScreenCheck = {}

function MainScreenCheck.new(c)
    local directory = assert(os.getenv("EVO_MAIN_SCREEN_STATE"))
    local sequence = 0
    local function request(name, x, y, input)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n"):format(sequence, name, Kestrel.scaleFactor(),
            math.floor(x or 4), math.floor(y or 4), input or "clicks 1"))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function centre(item)
        local r = MainScreen.screenRect(MainScreen.items[item])
        return r.x + r.width / 2, r.y + r.height / 2
    end
    local function has(event)
        for _, e in ipairs(MainScreen.current.state().events) do if e == event then return true end end
        return false
    end
    local function waitFor(predicate, what)
        local start = os.clock()
        while not predicate() do
            assert(os.clock() - start < 60, "Main Screen check timed out waiting for " .. what)
            coroutine.yield()
        end
    end
    local function ready() return MainScreen.current.state().phase == "ready" end
    local function newScreen(old)
        return function() return not c.inFlight and MainScreen.current ~= old and ready() end
    end

    local steps = coroutine.create(function()
        -- This fixture covers the original suspend-and-resume path. WP6.22 tests confirmed loss separately.
        OriginalBehaviour.setOverride("confirmLeaveFlight", false)
        waitFor(function() return MainScreen.current end, "the Main Screen")
        local screen = MainScreen.current
        waitFor(function() return screen.state().animating end, "the opening animation")
        -- The cover stays inside the box, and goes from the middle outwards.
        local covered, height = screen.covered()
        assert(#covered == height / 5, "The box isn't covered while the bars open")
        request("opening-capture", nil, nil, "clicks 0")
        local steps, left = 0, #covered
        waitFor(function()
            local rows = screen.covered()
            for i, row in ipairs(rows) do
                assert(row[1] > -1 and row[2] < height + 1, "The cover is outside the box")
                assert(math.abs(row[1] + rows[#rows + 1 - i][2] - height) < 2, "The box opens off its middle")
            end
            assert(#rows <= left, "The box closed again")
            if #rows < left then steps, left = steps + 1, #rows end
            return ready()
        end, "the opening animation to end")
        assert(has("opened") and #screen.covered() == 0 and steps > 3, "The box did not open in steps")
        request("capture", nil, nil, "clicks 0")
        print("MAIN_SCREEN_OPENING_OK the bars and the pilot box opened")

        -- No pilot: the box says so, and Enter Ship is refused.
        local lines = MainScreen.pilotLines(c.info())
        assert(#lines == 1 and lines[1].text == "No Pilot File Loaded", "Unexpected empty box")
        request("enter-refused", nil, nil, "key E")
        waitFor(function() return has("enter refused") end, "the refused Enter Ship")

        -- New Pilot by its button, accepting the default name.
        request("new-pilot", centre(1))
        waitFor(function() return screen.state().phase == "new" end, "the New Pilot dialog")
        request("new-pilot-ok", nil, nil, "key Enter")
        -- Then the ship's name, as in the original: one of STR# 128's three ship names by default.
        waitFor(function() return c.christen() ~= nil end, "the ship name dialog")
        local shipName = c.christen().name
        assert(({ Starseeker = true, Adventurer = true, Journeyman = true })[shipName], "Unexpected default ship name " .. shipName)
        request("christen-capture", nil, nil, "clicks 0")
        request("christen-ok", nil, nil, "key Enter")
        waitFor(ready, "the new pilot")
        local info = assert(c.info(), "No pilot loaded after New Pilot")
        assert(info.shipType and info.systemName and info.date, "Incomplete pilot box")
        assert(info.shipName == shipName and c.pilot().customShipName == shipName, "The ship name was not kept")
        lines = MainScreen.pilotLines(info)
        assert(#lines == 13 and lines[1].text == "Pilot Name:" and lines[2].text == info.name)
        -- The box holds every system, ship and rank of the game, and every month.
        local fits, cuts = 0, {}
        local function fit(field, value)
            local was = info[field]
            info[field] = value
            for _, line in ipairs(MainScreen.pilotLines(info, MainScreen.textWidth)) do
                assert(MainScreen.textWidth(line.text) + line.x - lines[1].x <= MainScreen.boxWidth, "Outside the pilot box: " .. line.text)
                if line.text:find("...", 1, true) and not cuts[value] then cuts[value], cuts[#cuts + 1] = true, value end
            end
            info[field], fits = was, fits + 1
        end
        for field, kind in pairs({ systemName = "s\195\191st", shipType = "sh\195\175p" }) do
            local found = Resource.Descriptor.typed(kind):matchingResources()
            for index = 1, found.count do fit(field, Resource.Reader(found:at(index)).name) end
        end
        for _, month in ipairs({ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
            "November", "December" }) do fit("date", month .. " 28th, 2178") end
        print(("MAIN_SCREEN_BOX_OK %d names fit; %d cut: %s"):format(fits, #cuts, table.concat(cuts, ", ")))
        request("pilot", nil, nil, "clicks 0")
        print(("MAIN_SCREEN_NEW_PILOT_OK %s in a %s at %s, %s"):format(info.name, info.shipType, info.systemName, info.date))

        -- The pointer over Open Pilot turns its orb.
        local x, y = centre(3)
        request("hover", x, y, "clicks 0")
        waitFor(function() return has("hover 3") end, "the hover over Open Pilot")
        screen.hover = 3
        local frames = {}
        waitFor(function()
            local s = screen.state()
            if s.orb then
                frames[s.orbFrame] = true
                -- On the 832 x 624 screen, at an orb's point plus the original's (96, 72) corner, in any window size.
                -- (The pointer left over New Pilot can turn that orb for a frame, so any of the six counts.)
                local placed = false
                for _, want in ipairs(MainScreen.orbs) do
                    placed = placed or math.abs(s.orbPosition.x - (MainScreen.origin.x + want[1])) < 1
                        and math.abs(s.orbPosition.y - (MainScreen.origin.y + want[2])) < 1
                end
                assert(placed, ("The orb is at %.1f, %.1f"):format(s.orbPosition.x, s.orbPosition.y))
            end
            local count = 0
            for _ in pairs(frames) do count = count + 1 end
            return count == 4
        end, "the orb's four frames")
        screen.hover = nil
        print("MAIN_SCREEN_ORB_OK all four frames over Open Pilot, at its place on the screen")

        -- About by the logo: the About Text scrolls; Escape ends it and the screen opens again.
        request("about", centre(7))
        waitFor(function() return screen.state().overlay == "credits" end, "the About Text")
        waitFor(function() return (screen.state().offset or 0) > 120 end, "the About Text to scroll")
        request("about-capture", nil, nil, "clicks 0")
        request("about-skip", nil, nil, "key Escape")
        waitFor(function() return has("opened") and screen.state().phase == "ready" and screen.state().overlay == nil end,
            "the screen after About")
        print("MAIN_SCREEN_ABOUT_OK STR# 20001 scrolled, Escape ended it")

        -- Option held: STR# 20002; with F, Control and Command held as it finishes, the forklift unlocks.
        c.held = { option = true }
        request("about-option", nil, nil, "key A")
        waitFor(function() return has("credits 20002") end, "STR# 20002")
        c.held = { f = true, control = true, command = true }
        screen.fastForward()
        waitFor(function() return has("forklift true") end, "the forklift")
        c.held = nil
        assert(c.pilot().forklift, "The loaded pilot has no forklift")
        waitFor(ready, "the screen after the Option sequence")
        print("MAIN_SCREEN_FORKLIFT_OK the Option sequence finished with F, Control and Command held")

        -- X: the haikus; Escape closes them.
        request("haikus", nil, nil, "key X")
        waitFor(function() return c.haiku() end, "the haikus")
        request("haikus-close", nil, nil, "key Escape")
        waitFor(function() return not c.haiku() and ready() end, "the haikus to close")

        -- Set Prefs opens the preferences; Escape closes them.
        request("prefs", nil, nil, "key P")
        waitFor(function() return screen.state().phase == "prefs" end, "the preferences")
        -- The dialog must draw above the Main Screen, which is added after it (a player-found bug).
        assert(c.prefsOnTop(), "The preferences opened beneath the Main Screen")
        request("prefs-capture", nil, nil, "clicks 0")
        -- The Volume bars play a preview here as well as in flight (a player-found crash).
        local function clickPrefs(name, item, xOffset)
            local view = c.prefs().view
            local frame = assert(view.itemFrames[item], "No preferences item " .. item)
            request(name, view.left + frame.x + (xOffset or frame.width / 2), view.top + frame.y + frame.height / 2)
        end
        clickPrefs("prefs-display", "tab:display")
        waitFor(function() return c.prefs().view.tab == "display" end, "the Display & Sound tab")
        local bar = c.prefs().draft.volume == 4 and 5 or 4
        clickPrefs("prefs-volume", "volume", bar * 18 + 7)
        waitFor(function() return c.prefs().draft.volume == bar end, "the new volume")
        waitFor(function() return c.prefs().preview.playingCount > 0 end, "the volume preview")
        request("prefs-close", nil, nil, "key Escape")
        waitFor(ready, "the preferences to close")
        -- The Mods button opens the Mod Manager, and Escape closes it. So does the M key, below.
        local button = MainScreen.current.modsButton
        waitFor(function() return not button.hidden end, "the Mods button")
        request("mods-button", button.position.x + button.size.width / 2, button.position.y + button.size.height / 2)
        waitFor(function() return c.mods() end, "the Mods button to open the Mod Manager")
        request("mods-button-close", nil, nil, "key Escape")
        waitFor(function() return not c.mods() and ready() and not button.hidden end, "the Mod Manager to close")
        -- Check for Updates: waiting, the latest version, a newer one, and no answer. The check answers for GitHub.
        local updates = c.updates
        local function updatesSay(text)
            local view = c.updateDialog()
            return view and table.concat(view.lines, " "):find(text, 1, true) and view
        end
        local function clickUpdates(name, which)
            local view = c.updateDialog()
            local item = assert(view.buttons[which], "No " .. which .. " button")
            request(name, view.x + item.position.x + item.size.width / 2, view.y + item.position.y + item.size.height / 2)
        end
        button = MainScreen.current.updatesButton
        request("updates-button", button.position.x + button.size.width / 2, button.position.y + button.size.height / 2)
        waitFor(function() return updatesSay("Checking for updates") end, "Check for Updates")
        assert(updates.started == 1 and not c.updateDialog().download, "The update check did not start once")
        updates.state, updates.reply = 2, '[{"tag_name":"v' .. CrashReport.portVersion .. '"}]'
        waitFor(function() return updatesSay("You have the latest version") end, "the latest version")
        request("updates-latest", nil, nil, "key Escape")
        waitFor(function() return not c.updateDialog() and ready() end, "Check for Updates to close")
        updates.reply = '[{"tag_name":"v99.0.0"}]'
        request("updates", nil, nil, "key U")
        waitFor(function() return updatesSay("Version 99.0.0 is available") end, "the newer version")
        request("updates-capture", nil, nil, "clicks 0")
        clickUpdates("updates-no-browser", "download")
        waitFor(function() return updatesSay("could not be opened") end, "the page's address")
        clickUpdates("updates-close", "close")
        waitFor(function() return not c.updateDialog() and ready() end, "the address to close")
        updates.state, updates.reply = 3, ""
        request("updates-failed", nil, nil, "key U")
        waitFor(function() return updatesSay("could not check") end, "the failed check")
        clickUpdates("updates-download", "download")
        waitFor(function() return updates.opened == 2 and not c.updateDialog() and ready() end, "the download page")
        assert(updates.started == 3, "The update check started " .. updates.started .. " times")
        print("MAIN_SCREEN_UPDATES_OK the latest version, a newer one, no answer and no browser")
        request("mods", nil, nil, "key M")
        waitFor(function() return c.mods() end, "the Mod Manager")
        -- WP6.4f: run.ps1 made three plug-ins, of which Alpha and Beta clash. The M isn't typed into the search. Space
        -- switches Alpha on; the search finds Beta, which stays selected when Escape clears it, and is refused.
        local function mods() return assert(c.mods(), "The Mod Manager closed").model end
        local model = mods()
        assert(#model.shown == 3 and model.query == "" and #model.order == 0, "Unexpected plug-in list")
        request("mods-on", nil, nil, "key Space")
        waitFor(function() return #mods().order == 1 end, "Alpha to be switched on")
        assert(mods().query == "" and mods().order[1].name == "Alpha test.rsrc")
        request("mods-search", nil, nil, "type beta")
        waitFor(function() return mods().query == "beta" end, "the search")
        assert(#mods().shown == 1 and mods().shown[1].name == "Beta test.rsrc")
        request("mods-clear", nil, nil, "key Escape")
        waitFor(function() return mods().query == "" end, "Escape to clear the search")
        request("mods-refused", nil, nil, "key Space")
        waitFor(function() return mods().notice end, "the refusal")
        assert(mods().notice == "Beta test can't be used with Alpha test: both change text list 20000.", mods().notice)
        assert(#mods().order == 1 and #mods().shown == 3)
        request("mods-capture", nil, nil, "clicks 0")
        request("mods-folder", c.mods().x + c.mods().width - 74, c.mods().y + 18)
        waitFor(c.folderOpened, "Open Mods Folder")
        waitFor(function() return (mods().notice or ""):find("open in another window", 1, true) end, "word of the Mods folder")
        request("mods-folder-capture", nil, nil, "clicks 0")
        request("mods-filter", nil, nil, "key Tab")
        waitFor(function() return mods().filter == "on" and #mods().shown == 1 end, "the switched-on filter")
        request("mods-close", nil, nil, "key Enter")
        waitFor(function() return not c.mods() and ready() end, "the Mod Manager to close")
        local saved = assert(io.open("Saves/Plug-ins.txt", "rb"), "No plug-in list was saved")
        assert(saved:read("*a"):find("\nAlpha test.rsrc\n$"), "Wrong plug-in list")
        saved:close()
        print("MAIN_SCREEN_DIALOGS_OK haikus, preferences and the Mod Manager")

        -- Enter Ship: a new pilot's first launch shows the intro screen, then flight.
        request("enter", centre(2))
        waitFor(function() return screen.state().overlay == "intro" end, "the intro screen")
        waitFor(function() return (screen.state().introAlpha or 0) >= 1 end, "the intro screen's fade")
        request("intro-capture", nil, nil, "clicks 0")
        -- Then the Intro Text (STR# 20000) scrolls; Escape ends it and flight starts.
        request("intro-skip", 416, 312)
        waitFor(function() return screen.state().overlay == "credits" and (screen.state().offset or 0) > 60 end,
            "the Intro Text")
        print("MAIN_SCREEN_INTRO_TEXT_OK STR# 20000 scrolled")
        request("intro-text-skip", nil, nil, "key Escape")
        waitFor(function() return c.inFlight end, "flight")
        local flight = c.flight()

        -- A new pilot starts landed: launch (Return), then fly a second.
        request("launch", nil, nil, "key Enter")
        waitFor(function() return not flight.landed() end, "the launch")
        local frame = flight.frame()
        waitFor(function() return flight.frame() >= frame + 30 end, "a second of flight")

        -- Escape leaves flight for the Main Screen, which opens again with the pilot loaded.
        local systemName = flight.systemName()
        request("leave", nil, nil, "key Escape")
        -- The closed box hides the pilot's lines.
        waitFor(function() return MainScreen.current ~= screen and MainScreen.current.state().animating end, "the opening after Escape")
        request("return-opening", nil, nil, "clicks 0")
        waitFor(newScreen(screen), "the Main Screen after Escape")
        screen = MainScreen.current
        assert(flight.suspended, "Flight wasn't suspended behind the Main Screen")
        assert(c.info().name == info.name and c.info().systemName == systemName, "The pilot box lost the pilot")
        assert(has("opened"), "The opening animation didn't run after flight")
        request("leave-capture", nil, nil, "clicks 0")
        print("MAIN_SCREEN_LEAVE_OK Escape left flight in " .. systemName)

        -- Enter Ship resumes the same flight where it was, with no intro screen.
        frame = flight.frame()
        local at = flight.position()
        request("resume", nil, nil, "key E")
        waitFor(function() return c.inFlight end, "flight to resume")
        assert(c.flight() == flight, "Enter Ship started a new flight instead of resuming")
        assert(not has("intro screen"), "The intro screen showed again for the same pilot")
        local now = flight.position()
        assert(math.abs(now.x - at.x) + math.abs(now.y - at.y) < 20, "The ship moved while flight was suspended")
        assert(flight.frame() >= frame and not flight.suspended, "Flight didn't carry on")
        waitFor(function() return flight.frame() >= frame + 30 end, "a second of resumed flight")
        print("MAIN_SCREEN_RESUME_OK the same flight carried on from frame " .. frame)

        -- Leave again and open the pilot from its file: Enter Ship then starts a new flight, and the old one goes.
        -- A pilot opened from its file has no intro screen, as in the original (opening sets the flag).
        request("leave-again", nil, nil, "key Escape")
        waitFor(newScreen(screen), "the Main Screen after the second Escape")
        screen = MainScreen.current
        request("open-again", nil, nil, "key O")
        waitFor(function() return screen.state().phase == "open" end, "the Open Pilot list")
        local button = assert(c.openButton(1), "The saved pilot isn't listed")
        request("open-again-choose", button.x, button.y)
        waitFor(ready, "the pilot from its file")
        assert(c.info().name == info.name)
        print("MAIN_SCREEN_OPEN_OK " .. info.name)
        request("enter-again", nil, nil, "key E")
        waitFor(function() return c.inFlight and c.flight() ~= flight end, "the new flight")
        assert(not has("intro screen"), "A pilot opened from its file showed the intro screen")
        print("MAIN_SCREEN_REPLACE_OK the pilot opened from its file started a new flight, with no intro screen")

        -- WP6.16: a landing keeps the file it replaces; Open Pilot lists it and restores it.
        flight = c.flight()
        local before = #c.backups()
        if flight.landed() then
            request("launch-again", nil, nil, "key Enter")
            waitFor(function() return not flight.landed() end, "the second launch")
        else
            request("launch-again", nil, nil, "clicks 0")
        end
        local refusal = flight.land()
        assert(flight.landed(), "The landing was refused: " .. tostring(refusal))
        local kept = c.backups()
        assert(#kept == math.min(before + 1, PilotSave.backupLimit), "The landing kept " .. #kept - before .. " backups")
        local newest = assert(MissionTracker.readSaveText(kept[1].path))
        -- Escape leaves for the Main Screen only in flight, as in the original.
        request("launch-landed", nil, nil, "key Enter")
        waitFor(function() return not flight.landed() end, "the launch after landing")
        request("leave-landed", nil, nil, "key Escape")
        waitFor(newScreen(screen), "the Main Screen after landing")
        screen = MainScreen.current
        request("open-backups", nil, nil, "key O")
        waitFor(function() return screen.state().phase == "open" end, "the Open Pilot list")
        button = assert(c.backupButton(1), "The pilot has no Backups button")
        request("backups", button.x, button.y)
        waitFor(function() return c.backupList() end, "the backup list")
        assert(#c.backupList().backups == #kept, "The backup list doesn't match the folder")
        request("backups-capture", nil, nil, "clicks 0")
        button = assert(c.openButton(1), "The newest backup isn't listed")
        request("restore", button.x, button.y)
        waitFor(ready, "the restored pilot")
        assert(MissionTracker.readSaveText(c.pilotFile()) == newest, "The pilot file isn't the restored backup")
        local after = c.backups()
        assert(#after == math.min(#kept + 1, PilotSave.backupLimit), "The restore didn't keep the replaced file")
        print("MAIN_SCREEN_BACKUP_OK the landing kept a backup and Open Pilot restored it (" .. #after .. " kept)")
        print("MAIN_SCREEN_LIVE_OK")
        os.exit(0)
    end)

    return function()
        local ok, problem = coroutine.resume(steps)
        if not ok then
            io.stderr:write(tostring(problem) .. "\n")
            os.exit(1)
        end
    end
end
