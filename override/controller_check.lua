-- WP6.7 live check (run.ps1 -ControllerCheck): a scripted pad flies the ship, works the map, Player Info and the
-- Controller settings page, and is unplugged. It replaces only the pad's readings; the key presses, pointer moves and
-- clicks go through the engine as in play. The real pointer moves while it runs.
ControllerCheck = {}

-- c: body, traffic, dialog() and map() -> the open view or nil.
function ControllerCheck.new(c)
    local directory = assert(os.getenv("EVO_CONTROLLER_STATE"))
    local sequence, started = 0, nil
    local buttons, axes, connected = {}, {}, true
    Controller.source = {
        poll = function() return connected and 1 or 0 end, takeEvent = function() return "" end,
        isConnected = function(slot) return connected and slot == 0 end,
        button = function(_, index) return buttons[index] == true end,
        axis = function(_, index) return axes[index] or (index >= 4 and -1 or 0) end,
    }
    Controller.repeatAt, Controller.ignoreFocus = {}, true
    local index = {}
    for _, input in ipairs(Controller.inputs) do index[input[1]] = input end

    local function request(phase)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint 0 0\nkey F12\n"):format(sequence, phase, Kestrel.scaleFactor()))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function frames(n) for _ = 1, n do coroutine.yield() end end
    local function waitFor(what, predicate)
        for _ = 1, 180 do
            if predicate() then return end
            coroutine.yield()
        end
        error("Timed out waiting for " .. what, 2)
    end
    local function set(name, down)
        local input = index[name]
        if input.button then buttons[input.button] = down or nil
        else axes[input.axis] = down and input.sign or nil end
    end
    local function press(name)
        set(name, true); frames(3)
        set(name, false); frames(3)
    end
    local function targets()
        return Controller.targets(Scene.current:clickTargets(), Controller.hints, nil, Display.layout.width,
            Display.layout.height)
    end
    -- Moves the pointer to a target with the left stick, as a player would.
    local function steerTo(x, y)
        for _ = 1, 400 do
            local dx, dy = x - Gamepad.pointerX(), y - Gamepad.pointerY()
            if math.abs(dx) < 4 and math.abs(dy) < 4 then break end
            local far = math.max(math.abs(dx), math.abs(dy))
            local tilt = math.max(0.25, math.min(1, math.sqrt(far / 60)))
            axes[0], axes[1] = dx / far * tilt, dy / far * tilt
            coroutine.yield()
        end
        axes[0], axes[1] = nil, nil
        frames(2)
        assert(math.abs(x - Gamepad.pointerX()) < 6 and math.abs(y - Gamepad.pointerY()) < 6,
            ("The stick left the pointer at %.0f,%.0f, not %.0f,%.0f"):format(Gamepad.pointerX(), Gamepad.pointerY(), x, y))
    end
    local function clickAt(view, frame)
        steerTo(view.left + frame.x + frame.width / 2, view.top + frame.y + frame.height / 2)
        press("a")
    end

    local steps = coroutine.create(function()
        frames(5)
        assert(Controller.flight.flying(), "The flight is not running")
        -- Flight: the stick turns, A thrusts, and letting go stops both.
        local heading = c.body.motion.heading
        set("lsright", true); frames(20); set("lsright", false); frames(4)
        local turned = (c.body.motion.heading - heading) % 360
        assert(turned > 0 and turned < 180, "The stick did not turn the ship right: " .. turned)
        heading = c.body.motion.heading; frames(10)
        assert(c.body.motion.heading == heading, "The ship kept turning")
        set("a", true); frames(30)
        assert(c.body.speed > 0, "A did not thrust")
        set("a", false); frames(4)
        assert(not Scene.current:keyDown(Preferences.bindings.thrust), "A stayed down")
        -- Point steering: hold the stick down, and the ship comes round to face down.
        Preferences.data.pad.steer = "point"
        set("lsdown", true)
        waitFor("the ship to face down", function() return math.abs(c.body.motion.heading - 180) <= c.body.rates.turn + 1 end)
        set("lsdown", false)
        Preferences.data.pad.steer = "turn"
        frames(4)

        -- The map: Back opens it, the D-pad finds a system, A selects it, and B closes the map.
        press("back")
        waitFor("the map", c.map)
        local map = c.map()
        frames(5)
        local system = map.galaxy.systems[map.currentId].fields
        local sx, sy = StarMap.project(map, system.xPos, system.yPos)
        steerTo(map.left + map.mapRect.x + sx, map.top + map.mapRect.y + sy)
        local moved
        for _, way in ipairs({ "dright", "dleft", "dup", "ddown" }) do
            press(way)
            local x, y = Gamepad.pointerX() - map.left - map.mapRect.x, Gamepad.pointerY() - map.top - map.mapRect.y
            moved = StarMap.systemAt(map, x, y)
            if moved and moved ~= map.currentId then break end
        end
        assert(moved and moved ~= map.currentId, "The D-pad reached no other system")
        press("a")
        waitFor("the map to select system " .. moved, function() return map.selectedId == moved end)
        request("controller-map"); frames(60)
        press("b")
        waitFor("the map to close", function() return not c.map() end)
        frames(10)
        assert(Controller.flight.flying(), "The flight did not resume after the map")

        -- Preferences and its Controller page, with the pointer alone.
        -- Opened outside this coroutine: the engine calls a dialog's handlers on the thread that made them, and running
        -- one on this thread while it waits would break it.
        coroutine.yield(Preferences.ui.open)
        frames(5)
        local ui = Preferences.ui
        assert(ui.view and not Controller.flight.flying(), "Preferences did not open")
        clickAt(ui.view, ui.view.itemFrames["tab:controller"])
        waitFor("the Controller page", function() return ui.view.tab == "controller" end)
        local page, pad = ui.view, ui.draft.pad
        assert(#targets() >= #Preferences.controls + 5, "The page's rows are out of the D-pad's reach")
        local pointer = Gamepad.pointerY()
        press("ddown")
        assert(Gamepad.pointerY() > pointer, "The D-pad did not move down from the tabs")
        request("controller-page"); frames(60)
        clickAt(page, page.itemFrames.thrust)
        waitFor("the page to ask for a button", function() return page.selected == "thrust" and Controller.capturing end)
        press("y")
        assert(pad.buttons.thrust == "y" and pad.buttons.target == "a" and not page.selected, "Rebinding failed")
        press("start")                                                      -- Enter: OK
        waitFor("Preferences to close", function() return not ui.view end)
        assert(Preferences.data.pad.buttons.thrust == "y", "The binding was not kept")
        local saved = assert(Preferences.decode(assert(MissionTracker.readSaveText(Preferences.path)), Preferences.byCode))
        assert(saved.pad.buttons.thrust == "y" and saved.pad.buttons.target == "a", "The binding was not saved")
        frames(10)
        set("y", true); frames(4)
        assert(Scene.current:keyDown(Preferences.bindings.thrust), "The new binding does not thrust")
        -- Unplugged while thrusting: the key is let go and Player Info stops the game.
        connected = false
        waitFor("Player Info", c.dialog)
        assert(not Scene.current:keyDown(Preferences.bindings.thrust), "Unplugging left the thrust key down")
        set("y", false)
        connected = true
        frames(5)
        press("b")
        waitFor("Player Info to close", function() return not c.dialog() end)
        print(("CONTROLLER_LIVE_OK turned %d degrees, selected system %d, rebound Accelerate"):format(turned, moved))
    end)
    return function(_, now)
        started = started or now
        assert(now - started < 90, "Controller check timed out")
        local ok, result = coroutine.resume(steps)
        if not ok then error(debug.traceback(steps, tostring(result))) end
        if type(result) == "function" then result() end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
