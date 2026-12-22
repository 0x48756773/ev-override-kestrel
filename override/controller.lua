-- WP6.7: play with a gamepad (a port addition; the keyboard and mouse stay as they are).
--
-- The engine's Gamepad API reads the pads. This module turns their input into the key presses, pointer moves and
-- clicks that every screen already understands, so no screen needs its own pad code:
--   in flight, each pad input holds the key bound to its flight control (Preferences.bindings);
--   anywhere else, the left stick moves the pointer, the D-pad steps it between the things that can be clicked,
--   A clicks, B is Escape, and the rest are listed at Controller.menuKeys.
-- A screen whose rows are drawn on one canvas tells the D-pad where they are with Controller.hint.
Controller = { active = false, held = {}, sent = {}, blocked = {}, hints = {}, hintCount = 0, taps = {} }

-- MARK: - Inputs

-- GLFW's standard layout: buttons 0-14 and axes 0-5 (left x, left y, right x, right y, left and right trigger).
Controller.inputs = {
    { "a", "A", button = 0 }, { "b", "B", button = 1 }, { "x", "X", button = 2 }, { "y", "Y", button = 3 },
    { "lb", "Left Bumper", button = 4 }, { "rb", "Right Bumper", button = 5 },
    { "lt", "Left Trigger", axis = 4, sign = 1 }, { "rt", "Right Trigger", axis = 5, sign = 1 },
    { "back", "Back", button = 6 }, { "start", "Start", button = 7 },
    { "l3", "Left Stick Press", button = 9 }, { "r3", "Right Stick Press", button = 10 },
    { "dup", "D-pad Up", button = 11 }, { "dright", "D-pad Right", button = 12 },
    { "ddown", "D-pad Down", button = 13 }, { "dleft", "D-pad Left", button = 14 },
    { "lsleft", "Left Stick Left", axis = 0, sign = -1 }, { "lsright", "Left Stick Right", axis = 0, sign = 1 },
    { "lsup", "Left Stick Up", axis = 1, sign = -1 }, { "lsdown", "Left Stick Down", axis = 1, sign = 1 },
    { "rsleft", "Right Stick Left", axis = 2, sign = -1 }, { "rsright", "Right Stick Right", axis = 2, sign = 1 },
    { "rsup", "Right Stick Up", axis = 3, sign = -1 }, { "rsdown", "Right Stick Down", axis = 3, sign = 1 },
}
Controller.names = { none = "-" }
for _, input in ipairs(Controller.inputs) do Controller.names[input[1]] = input[2] end

-- A stick or trigger counts as pressed past the first value and released below the second, so one held near the edge
-- doesn't flicker. Triggers rest at -1.
Controller.stickPress, Controller.stickRelease = 0.5, 0.35
Controller.triggerPress, Controller.triggerRelease = -0.2, -0.5
Controller.deadZone = 0.2

-- Every connected pad counts, so it doesn't matter which one the player picks up.
function Controller.axis(source, index)
    local best = index >= 4 and -1 or 0
    for slot = 0, 15 do
        if source.isConnected(slot) then
            local value = source.axis(slot, index)
            if index >= 4 and value > best or index < 4 and math.abs(value) > math.abs(best) then best = value end
        end
    end
    return best
end

function Controller.read(source, before)
    local now = {}
    for _, input in ipairs(Controller.inputs) do
        local name = input[1]
        if input.button then
            for slot = 0, 15 do
                if source.isConnected(slot) and source.button(slot, input.button) then now[name] = true end
            end
        else
            local value = Controller.axis(source, input.axis) * input.sign
            local press, release = Controller.stickPress, Controller.stickRelease
            if input.axis >= 4 then press, release = Controller.triggerPress, Controller.triggerRelease end
            if value > (before[name] and release or press) then now[name] = true end
        end
    end
    return now
end

-- MARK: - Bindings

Controller.defaultButtons = {
    turnLeft = "lsleft", turnRight = "lsright", thrust = "a", reverse = "b", land = "x", target = "y",
    secondary = "lb", afterburner = "rb", primaryFire = "rt", secondaryFire = "lt",
    map = "back", leaveFlight = "start", hostileTarget = "l3", cloak = "r3",
    jump = "dup", nextDestination = "dright", board = "ddown", hail = "dleft",
    launch = "rsup", playerInfo = "rsdown", escortRecall = "rsleft", missionInfo = "rsright",
}

-- steer: "turn" (the stick's sides are the turn keys) or "point" (the ship turns to where the stick points).
function Controller.defaults(controls)
    local pad = { enabled = true, steer = "turn", buttons = {} }
    for _, control in ipairs(controls) do pad.buttons[control[2]] = Controller.defaultButtons[control[2]] or "none" end
    return pad
end

-- Gives an input to a control. A control that had it takes this one's old input, so none is left without by surprise.
function Controller.assign(pad, action, input)
    if not Controller.names[input] or pad.buttons[action] == nil then return false end
    if input ~= "none" then
        for other, bound in pairs(pad.buttons) do
            if other ~= action and bound == input then pad.buttons[other] = pad.buttons[action] end
        end
    end
    pad.buttons[action] = input
    return true
end

function Controller.encode(pad, controls)
    local lines = { "pad " .. (pad.enabled and "1" or "0"), "pad-steer " .. pad.steer }
    for _, control in ipairs(controls) do lines[#lines + 1] = "pad-" .. control[2] .. " " .. pad.buttons[control[2]] end
    return lines
end

-- read() returns the preference file's next line. Returns nil when a line is wrong or two controls share an input.
function Controller.decode(read, controls)
    local enabled = (read() or ""):match("^pad ([01])$")
    local steer = (read() or ""):match("^pad%-steer (%a+)$")
    if not enabled or (steer ~= "turn" and steer ~= "point") then return nil end
    local pad, used = { enabled = enabled == "1", steer = steer, buttons = {} }, {}
    for _, control in ipairs(controls) do
        local input = (read() or ""):match("^pad%-" .. control[2] .. " (%l+%d?)$")
        if not input or not Controller.names[input] or used[input] then return nil end
        if input ~= "none" then used[input] = true end
        pad.buttons[control[2]] = input
    end
    return pad
end

-- The turn that brings the ship to where the stick points: -1 left, 1 right, 0 none. Headings are in degrees
-- clockwise from up, and step is how far the ship turns in one game step.
function Controller.pointTurn(x, y, heading, step)
    if x * x + y * y < Controller.stickPress * Controller.stickPress then return 0 end
    local wanted = math.deg(math.atan2(x, -y))
    local off = (wanted - heading + 540) % 360 - 180
    if math.abs(off) <= math.max(step or 0, 1) then return 0 end
    return off < 0 and -1 or 1
end

-- MARK: - What the D-pad can reach

-- Names a drawn list's rows, or a grid's cells, for the D-pad. frames() returns { x, y, width, height } rectangles in
-- the entity's own coordinates. Only the newest hints are kept: closed dialogs must not stay in memory.
function Controller.hint(entity, frames)
    Controller.hintCount = Controller.hintCount + 1
    entity.id = "pad-hint-" .. Controller.hintCount
    Controller.hints[entity.id] = frames
    Controller.hints["pad-hint-" .. (Controller.hintCount - 32)] = nil
end

-- text: the engine's scene:clickTargets(). screen: rectangles of a screen that handles its own mouse (the Main
-- Screen's buttons), or nil. Returns the frontmost group's targets. "chrome" marks the Preferences button that
-- lies over everything; it counts only with nothing else in front or beside the Main Screen's buttons.
function Controller.targets(text, hints, screen, width, height)
    local groups, order = {}, {}
    for group, x, y, w, h, id in text:gmatch("(%d+) (%S+) (%S+) (%S+) (%S+) ([^\n]*)\n") do
        group, x, y, w, h = tonumber(group), tonumber(x), tonumber(y), tonumber(w), tonumber(h)
        if not groups[group] then groups[group] = { rows = {} }; order[#order + 1] = group end
        local list, frames = groups[group].rows, hints[id]
        if frames then
            for _, frame in ipairs(frames() or {}) do
                list[#list + 1] = { x = x + frame.x, y = y + frame.y, width = frame.width, height = frame.height }
            end
        elseif id == "chrome" then
            groups[group].chrome = { x = x, y = y, width = w, height = h }
        elseif w < width * 0.9 or h < height * 0.9 then
            list[#list + 1] = { x = x, y = y, width = w, height = h }
        end
    end
    table.sort(order, function(a, b) return a > b end)
    local found, chrome = {}, nil
    for _, group in ipairs(order) do
        chrome = chrome or groups[group].chrome
        if #found == 0 then found = groups[group].rows end
    end
    if screen then
        for _, frame in ipairs(screen) do found[#found + 1] = frame end
    end
    if chrome and (screen or #found == 0) then found[#found + 1] = chrome end
    return found
end

-- The nearest target's centre in a direction (dx, dy is one of the four unit steps), or nil. Sideways distance counts
-- double, so the pointer keeps to its row or column when it can.
function Controller.step(targets, x, y, dx, dy)
    local best, bestScore
    for _, target in ipairs(targets) do
        local cx, cy = target.x + target.width / 2, target.y + target.height / 2
        local along = (cx - x) * dx + (cy - y) * dy
        local across = math.abs((cx - x) * dy) + math.abs((cy - y) * dx)
        if along > 3 then
            local score = along + 2 * across
            if not bestScore or score < bestScore then best, bestScore = target, score end
        end
    end
    if best then return best.x + best.width / 2, best.y + best.height / 2 end
end

-- MARK: - Sending keys

local function sendKey(key, phase)
    if key then Gamepad.sendKey(key, phase) end
end

-- owner names what holds the key, so two inputs can hold one key and the last release lets it go.
local function hold(owner, key)
    if Controller.sent[owner] == key then return end
    local old = Controller.sent[owner]
    Controller.sent[owner] = key
    local function others(which)
        for name, held in pairs(Controller.sent) do if name ~= owner and held == which then return true end end
    end
    if old and not others(old) then sendKey(old, 0) end
    if key and not others(key) then sendKey(key, 1) end
end

function Controller.releaseAll()
    local released = {}
    for _, key in pairs(Controller.sent) do
        if not released[key] then released[key] = true; sendKey(key, 0) end
    end
    Controller.sent = {}
    if Controller.clicking then
        Controller.clicking = nil
        Gamepad.sendPointer(0, Controller.x or 0, Controller.y or 0, 0)
    end
end

-- Presses a key for one frame.
local function tap(key)
    if key then sendKey(key, 1); Controller.taps[#Controller.taps + 1] = key end
end

-- MARK: - Flight

-- Controller.flight: { flying(), heading(), turnStep() }, set when a flight starts and cleared by the Main Screen.
local function flightInput(now)
    local pad, bindings = Preferences.data.pad, Preferences.bindings
    if not bindings then return end
    local turn
    if pad.steer == "point" then
        turn = Controller.pointTurn(Controller.axis(Controller.source, 0), Controller.axis(Controller.source, 1),
            Controller.flight.heading(), Controller.flight.turnStep())
    end
    for action, input in pairs(pad.buttons) do
        local down = now[input] == true
        if turn and input:sub(1, 2) == "ls" then down = false end
        if turn and action == "turnLeft" then down = down or turn < 0 end
        if turn and action == "turnRight" then down = down or turn > 0 end
        hold(action, down and bindings[action] or nil)
    end
end

-- MARK: - Menus

-- Held keys, except where noted. Left Bumper is Shift (plan a route on the map, buy ten) and Right Bumper Alt (buy
-- the most). Y suggests a name in the New Pilot dialog and otherwise opens the map's tools.
Controller.menuKeys = { b = "Escape", back = "Escape", x = "Enter", start = "Enter", y = "F6", lt = "Minus", rt = "Equal",
    lb = "LeftShift", rb = "LeftAlt", rsup = "Up", rsdown = "Down", rsleft = "Left", rsright = "Right" }
local repeats = { rsup = true, rsdown = true, rsleft = true, rsright = true,
    dup = true, ddown = true, dleft = true, dright = true }
local steps = { dup = { 0, -1 }, ddown = { 0, 1 }, dleft = { -1, 0 }, dright = { 1, 0 } }
Controller.repeatDelay, Controller.repeatEvery = 0.4, 0.1
Controller.pointerSpeed = 620    -- logical pixels a second at full tilt

local function menuInput(scene, now, pressed, time, elapsed)
    local width, height = Display.layout.width, Display.layout.height
    local x, y = Gamepad.pointerX(), Gamepad.pointerY()
    if Controller.x and Controller.moved then x, y = Controller.x, Controller.y end
    Controller.moved = nil

    local function due(name)
        if pressed[name] then
            Controller.repeatAt[name] = time + Controller.repeatDelay
            return "press"
        elseif now[name] and repeats[name] and time >= (Controller.repeatAt[name] or math.huge) then
            Controller.repeatAt[name] = time + Controller.repeatEvery
            return "repeat"
        end
    end

    for name, key in pairs(Controller.menuKeys) do
        local view = name == "y" and Controller.nameView
        if view and not view.action and view.suggestName then
            if pressed.y then view.suggestName() end
        else
            hold(name, now[name] and Key[key] or nil)
            if due(name) == "repeat" then sendKey(Key[key], 2) end
        end
    end

    local moved = false
    for name, step in pairs(steps) do
        if due(name) then
            local screen = Controller.screen and Controller.screen()
            local nx, ny = Controller.step(Controller.targets(scene:clickTargets(), Controller.hints, screen, width, height),
                x, y, step[1], step[2])
            if nx then x, y, moved = nx, ny, true end
        end
    end
    local sx, sy = Controller.axis(Controller.source, 0), Controller.axis(Controller.source, 1)
    local tilt = math.min(1, math.sqrt(sx * sx + sy * sy))
    local blocked = Controller.blocked      -- a stick still held from flight
    if tilt > Controller.deadZone and not (blocked.lsleft or blocked.lsright or blocked.lsup or blocked.lsdown) then
        -- Squared, so a light touch places the pointer finely.
        local speed = Controller.pointerSpeed * tilt * elapsed
        x, y, moved = x + sx * speed, y + sy * speed, true
    end
    x, y = math.max(0, math.min(width - 1, x)), math.max(0, math.min(height - 1, y))
    local modifiers = (now.lb and 1 or 0) + (now.rb and 4 or 0)
    if moved then Gamepad.sendPointer(2, x, y, modifiers) end
    if pressed.a then
        Controller.clicking = true
        Gamepad.sendPointer(1, x, y, modifiers)
    elseif Controller.clicking and not now.a then
        Controller.clicking = nil
        Gamepad.sendPointer(0, x, y, modifiers)
    end
    -- The engine takes the move on the next frame; until then this is where the pointer is.
    Controller.x, Controller.y, Controller.moved = x, y, moved
end

-- MARK: - Each frame

-- The next press goes to callback(input) instead of the game: the Controller page's "Press a button". The callback
-- gets nil if the pad is unplugged first.
function Controller.capture(callback)
    Controller.capturing = callback
    for name in pairs(Controller.held) do Controller.blocked[name] = true end
end

-- Called once a frame, before the scene's own update (Display.frame).
function Controller.update(scene)
    if not scene or not Preferences or not Preferences.data then return end
    for _, key in ipairs(Controller.taps) do sendKey(key, 0) end
    Controller.taps = {}
    if Controller.source == nil then
        -- The checks run without the player's own pad: a nudged stick must not fail them.
        Controller.source = Gamepad and Gamepad.sendKey and scene.clickTargets and os.getenv("EVO_NO_GAMEPAD") ~= "1"
            and Gamepad or false
        Controller.repeatAt = {}
    end
    local source = Controller.source
    if not source then return end
    local time = scene.currentTime
    local elapsed = math.min(0.1, math.max(0, time - (Controller.time or time)))
    Controller.time = time

    local connected = source.poll() > 0
    while source.takeEvent() ~= "" do end
    local flying = Controller.flight ~= nil and Controller.flight.flying()
    if not connected then
        if Controller.connected then
            Controller.releaseAll()
            local callback = Controller.capturing
            Controller.held, Controller.blocked, Controller.capturing = {}, {}, nil
            if callback then callback(nil) end
            -- The pad in use went away mid-flight (a flat battery): stop the game on Player Info.
            if flying and Controller.active and Preferences.data.pad.enabled then tap(Preferences.bindings.playerInfo) end
        end
        Controller.connected, Controller.active = false, false
        return
    end
    Controller.connected = true
    local pad = Preferences.data.pad
    if not Controller.capturing and not pad.enabled or not Controller.ignoreFocus and not Renderer.windowFocused then
        Controller.releaseAll()
        Controller.held = {}
        return
    end

    local raw = Controller.read(source, Controller.held)
    local now, pressed = {}, {}
    for name in pairs(raw) do
        Controller.active = true
        if not Controller.blocked[name] then
            now[name] = true
            if not Controller.held[name] then pressed[name] = true end
        end
    end
    for name in pairs(Controller.blocked) do if not raw[name] then Controller.blocked[name] = nil end end
    Controller.held = raw

    if Controller.capturing then
        Controller.releaseAll()
        for _, input in ipairs(Controller.inputs) do
            if pressed[input[1]] then
                local callback = Controller.capturing
                Controller.capturing = nil
                Controller.blocked[input[1]] = true
                callback(input[1])
                break
            end
        end
        return
    end

    -- Between flight and a menu, a button still held from one must not act in the other.
    if flying ~= Controller.wasFlying then
        Controller.wasFlying = flying
        Controller.releaseAll()
        for name in pairs(raw) do Controller.blocked[name] = true end
        return
    end
    if flying then flightInput(now) else menuInput(scene, now, pressed, time, elapsed) end
end
