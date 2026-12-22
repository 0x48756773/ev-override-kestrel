-- WP6.24 live check (run.ps1 -JournalCheck): the statistics hooks and Player Info's statistics page (S), then
-- Mission Info's journal (J) and its map flag (M), driven by real key presses.
JournalCheck = {}

-- c: pilot, legal, galaxy, rules (MissionRules), openPlayer(), openMissionInfo(), dialog() -> view, kind,
-- map() -> the open map view, refresh() (ship stats after setup).
function JournalCheck.new(c)
    local directory = assert(os.getenv("EVO_JOURNAL_STATE"))
    local sequence, started = 0, nil
    local function request(phase, input)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint 0 0\n%s\n"):format(sequence, phase, Kestrel.scaleFactor(),
            input or ""))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function waitFor(predicate)
        while not predicate() do coroutine.yield() end
    end
    local function frames(n)
        for _ = 1, n do coroutine.yield() end
    end
    local steps = coroutine.create(function()
        local pilot = c.pilot
        frames(2)
        local before = PilotStats.ensure(pilot)
        local earned, kills = before.earned, before.kills[129] or 0
        -- Hooks: the real kill and disable credit, a mission completed and one aborted, and a credit movement.
        local ship = { govt = 129, condition = { pool = -1000, maxArmor = 100, maxShields = 100, crew = 1 } }
        DamageRules.creditHit(pilot, c.legal, pilot.systemId, ship, "player", true, true)
        DamageRules.creditHit(pilot, c.legal, pilot.systemId, ship, "player", false, false)
        assert(pilot.stats.kills[129] == kills + 1, "A second hit on the same wreck counted again")
        assert(pilot.stats.disables[129] == 1)
        local aborted = assert(pilot.tracker:accept(150, { destinationId = 144, cargoTypeId = 0, cargoRequired = 3,
            cargoProgress = 0, deadlineDay = pilot.days + 5, payment = 100 }))
        assert(c.rules:abort(pilot, aborted))
        assert(pilot.stats.aborted == 1)
        assert(pilot.tracker:accept(150, { destinationId = 144, cargoTypeId = 0, cargoRequired = 3, cargoProgress = 3,
            deadlineDay = pilot.days + 30, payment = 500 }))
        c.rules:refreshCargo(pilot)
        pilot.credits = pilot.credits + 1500
        frames(2)
        assert(pilot.stats.earned == earned + 1500, "Credits earned did not follow the balance")
        local seconds = pilot.stats.seconds

        -- Player Info: S shows the statistics page and toggles back.
        c.openPlayer()
        local view = select(1, c.dialog())
        assert(view and view.rows and view.tab == "general")
        request("stats", "key S")
        waitFor(function() return view.tab == "stats" end)
        local values = {}
        for _, row in ipairs(view.rows.stats) do values[row[1]] = row[2] end
        assert(values["Ships destroyed"] == tostring(kills + 1) and values["Ships disabled"] == "1"
            and values["Missions aborted"] == "1", "Statistics page: " .. tostring(values["Ships destroyed"]))
        request("stats-shown", nil)
        frames(10)
        request("general", "key S")
        waitFor(function() return view.tab == "general" end)
        request("close-player", "key Escape")
        waitFor(function() return not c.dialog() end)
        -- The Escape that closed Player Info is still down for a few frames; a dialog opened now would close too.
        frames(30)

        -- Mission Info: J shows the journal, M the mission's flag on the map.
        c.openMissionInfo()
        local info, kind = c.dialog()
        assert(kind == "info" and info.selected)
        request("journal", "key J")
        waitFor(function() return info.journalEntry end)
        local entry = info.journalEntry
        local text = table.concat(entry.lines, "|")
        assert(text:find("Next stop: ", 1, true) and text:find("Deadline: ", 1, true)
            and text:find("Cargo: 3 tons of ", 1, true) and text:find("aboard", 1, true), text)
        assert(entry.flagSystem, "The mission has no map flag: " .. text)
        request("journal-shown", nil)
        frames(10)
        request("map", "key M")
        waitFor(function() return c.map() end)
        local map = c.map()
        assert(not c.dialog(), "Mission Info stayed open under the map")
        assert(map.selectedId == entry.flagSystem and map.marks[entry.flagSystem], "The map is not on the flag")
        request("map-shown", nil)
        frames(10)
        request("close-map", "key Escape")
        waitFor(function() return not c.map() end)
        assert(pilot.stats.seconds >= seconds, "Time played went back")
        print(("JOURNAL_LIVE_OK statistics page, journal (%d lines), map flag %d"):format(#entry.lines,
            entry.flagSystem))
    end)
    return function(_, now)
        started = started or now
        assert(now - started < 60, "Journal check timed out at request " .. sequence)
        local ok, problem = coroutine.resume(steps)
        if not ok then error(debug.traceback(steps, tostring(problem))) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
