-- Preferences (F10, or P on the Main Screen). WP6.30: the port's own page in four tabs, in place of DLOG 4001 and 4002, whose
-- labels are a picture with room for no more settings and which show Mac controls the port has no use for. Changes are
-- made to a draft: OK keeps them and Cancel drops them, whichever tab is showing.
PreferencesDialog = { width = 660, height = 464, tab = "keys" }

local panelInk, edge, line = Color(34, 34, 34, 255), Color(104, 104, 104, 255), Color(68, 68, 68, 255)
local ink, muted, heading = Color(228, 228, 228, 255), Color(140, 140, 140, 255), Color(0, 200, 0, 255)
local field, chosen, chosenInk = Color(16, 16, 16, 255), Color(0, 96, 0, 255), Color(0, 255, 0, 255)
local errorInk = Color(255, 128, 104, 255)

local tabs = { { "keys", "Keys" }, { "controller", "Controller" }, { "game", "Game" }, { "display", "Display & Sound" } }
-- The keys and the controller's buttons share one arrangement: three columns, then the planet targets along the bottom.
local columns = {
    { { "Flight", { "thrust", "Accelerate" }, { "reverse", "Reverse" }, { "turnLeft", "Turn Left" }, { "turnRight", "Turn Right" },
        { "afterburner", "Afterburner" }, { "faceTarget", "Face Target" }, { "land", "Land" }, { "cloak", "Cloak" } },
      { "Escorts", { "escortRetarget", "Retarget" }, { "escortRecall", "Recall" }, { "escortHold", "Hold Position" } } },
    { { "Weapons", { "primaryFire", "Fire Primary" }, { "secondaryFire", "Fire Secondary" }, { "secondary", "Next Secondary" },
        { "weaponSafety", "Weapon Safety" }, { "target", "Next Target" }, { "hostileTarget", "Target Hostile" } },
      { "Navigation", { "nextDestination", "Hyper Select" }, { "hyperMode", "Hyper Mode" }, { "navOff", "Nav Off" }, { "jump", "Jump" },
        { "map", "Map" } } },
    { { "Ship", { "hail", "Hail" }, { "board", "Board" }, { "eject", "Eject (Ctrl +)" }, { "jettison", "Jettison (Shift +)" },
        { "selfDestruct", "Destruct (Shift +)" }, { "playerInfo", "Player Info" },
        { "missionInfo", "Mission Info" }, { "pause", "Pause / Info" }, { "launch", "Acknowledge" },
        { "leaveFlight", "Leave Flight" } } },
}

local function strings(id, first, last)
    local resource = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", id))
    assert(resource.isValid and resource:readShort() == last - first + 1)
    local list = {}
    for i = first, last do list[i] = resource:readPStr() end
    return list
end

local function preferencesDialog(ui)
    local view = { width = PreferencesDialog.width, height = PreferencesDialog.height, tab = PreferencesDialog.tab }
    view.left, view.top = math.floor((ui.width - view.width) / 2), math.floor((ui.height - view.height) / 2)
    local font, small = ClassicDialog.font(12), ClassicDialog.font(11)
    local volumes = strings(136, 0, 8)
    local hasHD, forced = SpriteIndex.hasHD(), os.getenv("EVO_DISPLAY")
    forced = forced ~= nil and forced ~= ""
    local canvas, painters
    local build

    local function draw()
        local function fill(color, x, y, width, height)
            canvas.penColor = color
            canvas:fillRect(Rect(x, y, width, height))
        end
        fill(edge, 0, 0, view.width, view.height)
        fill(panelInk, 1, 1, view.width - 2, view.height - 2)
        for _, paint in ipairs(painters) do paint(fill) end
        canvas:rebuildEntityTexture()
    end
    -- Text in a box: centred on its height, and from the left, the right or the middle.
    local function write(value, frame, color, align, face)
        canvas.font = face or font
        canvas.penColor = color or ink
        local size = canvas:layoutText(value)
        local x = align == "middle" and (frame.width - size.width) / 2 or align == "right" and frame.width - size.width or 0
        canvas:drawText(Point(math.floor(frame.x + x), math.floor(frame.y + (frame.height - size.height) / 2)))
    end
    local function paint(painter) painters[#painters + 1] = painter end
    local function label(value, x, y, width, color, align, face)
        paint(function() write(type(value) == "function" and value() or value, { x = x, y = y, width = width, height = 20 }, color, align, face) end)
    end
    local function clickable(name, frame, action)
        view.itemFrames[name] = frame
        local hit = ClassicDialog.attach(view.layer, SceneEntity(Canvas(Size(frame.width, frame.height))), frame.x, frame.y)
        hit:onMouseRelease(function(event) if ClassicDialog.inside(event, hit) then action(event) end end)
        return hit
    end
    local function box(fill, frame, on, border)
        fill(border or edge, frame.x, frame.y, frame.width, frame.height)
        fill(on and chosen or field, frame.x + 1, frame.y + 1, frame.width - 2, frame.height - 2)
    end
    -- A row of choices with the current one lit. usable() is false while something else decides the setting.
    local function choice(name, x, y, width, options, get, set, usable)
        for i, option in ipairs(options) do
            local frame = { x = x + (i - 1) * (width - 1), y = y, width = width, height = 22 }
            paint(function(fill)
                local on, able = get() == option[1], not usable or usable()
                box(fill, frame, on and able)
                write(option[2], frame, able and (on and chosenInk or ink) or on and ink or muted, "middle")
            end)
            clickable(name .. ":" .. tostring(option[1]), frame, function()
                if usable and not usable() then return end
                view.message = nil
                set(option[1])
                draw()
            end)
        end
    end
    local onOff = { { false, "Off" }, { true, "On" } }
    local function switch(name, title, note, x, y, usable)
        label(title, 24, y + 1, 150)
        choice(name, x, y, 64, onOff, function() return ui.draft[name] ~= false end, function(on) ui.draft[name] = on end, usable)
        if note then label(note, x + 146, y + 1, 300, muted, nil, small) end
    end
    local function release() view.selected, Controller.capturing = nil, nil end

    -- One box for each control; value(action) is what it shows, and pick(action) is a click on it.
    local function bindings(value, prompt, pick)
        local function row(control, title, x, y, titleWidth)
            local frame = { x = x + titleWidth, y = y, width = 104, height = 20 }
            label(title, x, y, titleWidth)
            paint(function(fill)
                local selected = view.selected == control
                box(fill, frame, selected)
                local shown, unset = value(control)
                write(selected and prompt or shown, frame, selected and chosenInk or unset and muted or ink, "middle")
            end)
            clickable(control, frame, function() release(); view.selected, view.message = control, nil; pick(control); draw() end)
        end
        for i, groups in ipairs(columns) do
            local x, y = 20 + (i - 1) * 210, 48
            for _, group in ipairs(groups) do
                label(group[1], x, y, 200, heading)
                for j = 2, #group do row(group[j][1], group[j][2], x, y + (j - 1) * 23, 96) end
                y = y + #group * 23 + 8
            end
        end
        label("Planet Targets", 20, 358, 96, heading)
        for i = 1, 4 do row("stellar" .. i, tostring(i), 116 + math.floor((i - 1) * 404 / 3 + 0.5), 358, 16) end
    end

    local pages = {}
    function pages.keys()
        bindings(function(action) return Preferences.names[ui.draft.keys[action]] end, "Press a key", function() end)
        view.hint = function() return view.selected and "Press the new key." or "Click a control to change its key." end
    end
    function pages.controller()
        local pad = ui.draft.pad
        bindings(function(action) return Controller.names[pad.buttons[action]], pad.buttons[action] == "none" end, "Press a button",
            function(action)
                Controller.capture(function(input)
                    if input then Controller.assign(pad, action, input) end
                    view.selected = nil
                    draw()
                end)
            end)
        label("Controller", 20, 387, 96, heading)
        choice("pad", 116, 386, 52, onOff, function() return pad.enabled end, function(on) release(); pad.enabled = on end)
        label("Left Stick", 240, 387, 64)
        choice("steer", 306, 386, 116, { { "turn", "Turns the ship" }, { "point", "Points the ship" } },
            function() return pad.steer end, function(steer) release(); pad.steer = steer end)
        view.hint = function()
            if view.selected then return "Press a button on the controller. Delete clears it; Escape keeps it." end
            for slot = 0, 15 do
                if Gamepad and Gamepad.isConnected(slot) then return "Connected: " .. Gamepad.name(slot) end
            end
            return "No controller connected."
        end
        ClassicDialog.textButton(view.layer, { x = 544, y = 386, width = 96, height = 22 }, "Defaults", font, function()
            release()
            pad.buttons = Controller.defaults(Preferences.controls).buttons
            draw()
        end)
    end
    function pages.game()
        local free = function() return not Preferences.override end
        label("Behaviour", 24, 57, 150)
        choice("mode", 180, 56, 130, { { "original", "Original" }, { "fixed", "Bugs fixed" } },
            function() return Preferences.override or ui.draft.mode end, function(mode) ui.draft.mode = mode end, free)
        label(free() and "Bugs fixed corrects known faults in the original game." or "Set by the launch option for this session.",
            180, 80, 400, muted, nil, small)
        local function fixed() return (Preferences.override or ui.draft.mode) == "fixed" end
        label("Extra Flight Controls", 24, 119, 150)
        choice("flightExtras", 180, 118, 64, onOff, function() return fixed() or ui.draft.flightExtras end,
            function(on) ui.draft.flightExtras = on end, function() return not fixed() end)
        label("Target Hostile steps through them all; Pause / Info; F12 screenshots. Always on with Bugs fixed.", 180, 142, 470, muted, nil, small)
        switch("mouseSelect", "Click to Target", nil, 180, 180)
        label("Click a ship or planet in flight to target it.", 180, 204, 440, muted, nil, small)
        -- 50% to 225%, a pixel for each, as in DLOG 4002.
        label("Game Speed", 24, 243, 150)
        label(function() return ui.draft.speed .. "%" end, 384, 243, 60)
        local track = { x = 180, y = 242, width = 184, height = 22 }
        paint(function(fill)
            fill(edge, track.x + 4, track.y + 9, 176, 4)
            fill(chosen, track.x + 4, track.y + 9, ui.draft.speed - 50, 4)
            fill(line, track.x + 54, track.y + 4, 1, 14)
            fill(ink, track.x + ui.draft.speed - 50, track.y + 2, 9, 18)
        end)
        local function drag(event)
            ui.draft.speed = 50 + math.max(0, math.min(175, math.floor(event.location.x - 4.5)))
            draw()
        end
        local hit = clickable("speed", track, function() view.dragging = nil end)
        hit:onMouseDown(function(event) view.dragging = true; drag(event) end)
        hit:onMouseDrag(function(event) if view.dragging then drag(event) end end)
        label("The mark is normal speed. The Left and Right keys make small changes.", 180, 266, 440, muted, nil, small)
    end
    function pages.display()
        label("Display", 24, 48, 150, heading)
        label("Screen", 24, 75, 150)
        choice("displayMode", 180, 74, 96, { { "fullscreen", "Fullscreen" }, { "borderless", "Borderless" }, { "windowed", "Windowed" } },
            function() return ui.draft.displayMode end, function(mode) ui.draft.displayMode = mode end, function() return not forced end)
        local function originalView() return (Preferences.override or ui.draft.mode) == "original" end
        label("Flight Scale", 24, 107, 150)
        local steps = { 0 }
        for _, step in ipairs(Display.scaleSteps) do steps[#steps + 1] = step end
        local shown = { x = 201, y = 106, width = 122, height = 22 }
        paint(function(fill)
            box(fill, shown)
            local layout, scale = Display.layout, ui.draft.flightScale
            write(originalView() and "Original view" or scale > 0 and scale .. "%"
                or ("Auto (%d%%)"):format(layout and Display.autoFlightScale(layout.pixelHeight) or 100), shown, originalView() and muted or ink, "middle")
        end)
        for _, arrow in ipairs({ { "<", 180, -1 }, { ">", 322, 1 } }) do
            local frame = { x = arrow[2], y = 106, width = 22, height = 22 }
            paint(function(fill) box(fill, frame); write(arrow[1], frame, originalView() and muted or ink, "middle") end)
            clickable("flightScale:" .. arrow[3], frame, function()
                if originalView() then return end
                for i, step in ipairs(steps) do
                    if step == ui.draft.flightScale then ui.draft.flightScale = steps[(i - 1 + arrow[3]) % #steps + 1] break end
                end
                draw()
            end)
        end
        paint(function() if originalView() then write("Needs Bugs fixed, on the Game tab.", { x = 356, y = 107, width = 280, height = 20 }, muted, nil, small) end end)
        switch("vsync", "VSync", nil, 180, 138)
        switch("hdRemaster", "HD Remaster", not hasHD and "The HD pictures are not installed." or nil, 180, 170, function() return hasHD end)
        label("Sound", 24, 214, 150, heading)
        label("Volume", 24, 241, 150)
        local bars = { x = 180, y = 240, width = 162, height = 22 }
        local function setVolume(volume)
            ui.draft.volume = math.max(0, math.min(8, volume))
            PreferencesAudio.apply(ui.draft.volume)
            ui.preview:play()
            draw()
        end
        paint(function(fill)
            for i = 0, 8 do
                local on, tall = i <= ui.draft.volume, 4 + i * 2
                fill(on and (i == 0 and edge or heading) or line, bars.x + i * 18, bars.y + 21 - tall, 14, tall)
            end
        end)
        clickable("volume", bars, function(event) setVolume(math.floor(event.location.x / 18)) end)
        label(function() return volumes[ui.draft.volume] end, 356, 241, 200)
        switch("introMusic", "Intro Music", nil, 180, 272)
        switch("backgroundMute", "Mute in Background", nil, 180, 304)
    end

    local function finish(accept)
        release()
        if accept then
            local ok, problem = Preferences.save(ui.draft)
            if not ok then view.message = "Could not save preferences."; io.stderr:write(problem .. "\n"); draw(); return end
            -- WP6.8: a new display mode takes effect now; a new Flight Scale or behaviour on the next frame.
            if Display.layout and not forced then
                Kestrel.setDisplayMode(Display.modeIndex(Preferences.data.displayMode))
            end
            Display.applyFramePacing()
        end
        PreferencesAudio.apply(Preferences.data.volume)
        ui.view, ui.draft = nil, nil
        ui.scene:replaceEntity(ui.index, ui.closed)
        ui.resume()
    end
    function build()
        canvas, painters = Canvas(Size(view.width, view.height)), {}
        view.itemFrames, view.hint = {}, nil
        view.layer = ClassicDialog.position(SceneEntity(canvas), view.left, view.top)
        paint(function(fill) fill(line, 1, 36, view.width - 2, 1); fill(line, 1, 416, view.width - 2, 1) end)
        for i, tab in ipairs(tabs) do
            local frame = { x = 12 + (i - 1) * 124, y = 6, width = 120, height = 30 }
            paint(function(fill)
                local on = view.tab == tab[1]
                if on then fill(heading, frame.x, frame.y + 28, frame.width, 3) end
                write(tab[2], frame, on and chosenInk or ink, "middle")
            end)
            clickable("tab:" .. tab[1], frame, function() view.show(tab[1]) end)
        end
        pages[view.tab]()
        paint(function()
            local text = view.message or view.hint and view.hint()
            if text then write(text, { x = 20, y = 430, width = 420, height = 20 }, view.message and errorInk or muted, nil, small) end
        end)
        view.itemFrames.cancel = { x = 468, y = 428, width = 80, height = 24 }
        view.itemFrames.ok = { x = 560, y = 428, width = 80, height = 24 }
        ClassicDialog.textButton(view.layer, view.itemFrames.cancel, "Cancel", font, function() finish(false) end)
        ClassicDialog.textButton(view.layer, view.itemFrames.ok, "OK", font, function() finish(true) end)
        draw()
    end
    -- The tab last used opens again next time.
    function view.show(tab)
        release()
        view.tab, view.message, view.dragging, PreferencesDialog.tab = tab, nil, nil, tab
        build()
        ui.scene:replaceEntity(ui.index, view.layer)
    end
    function view.key(event)
        local code
        if event:hasType(Event.Type.KeyDown) or event:hasType(Event.Type.KeyRepeat) then
            local change = event.key == Key.Left and -1 or event.key == Key.Right and 1
            if change and view.tab == "game" then
                ui.draft.speed = math.max(50, math.min(225, ui.draft.speed + change))
                draw()
                return
            end
        end
        if event:hasType(Event.Type.KeyDown) then
            if not view.selected then
                if event.key == Key.Enter then finish(true)
                elseif event.key == Key.Escape or event.key == Key.F10 then finish(false)
                elseif event.key == Key.Tab then
                    local step = event:hasType(Event.Type.HasShiftModifier) and -1 or 1
                    for i, tab in ipairs(tabs) do
                        if tab[1] == view.tab then view.show(tabs[(i - 1 + step) % #tabs + 1][1]) break end
                    end
                end
                return
            end
            if view.tab == "controller" then
                if event.key == Key.Delete or event.key == Key.Backspace then
                    Controller.assign(ui.draft.pad, view.selected, "none")
                elseif event.key ~= Key.Escape then return end
                release()
                draw()
                return
            end
            code = Preferences.byKey[event.key]
            if not code and event.key == Key.Null then return end
        elseif view.selected and view.tab == "keys" and event:hasType(Event.Type.KeyTyped) and event.character == 92 then
            code = 34
        else
            return
        end
        local ok, problem = Preferences.assign(ui.draft, view.selected, code, Preferences.byCode)
        if ok then view.selected = nil end
        view.message = problem
        draw()
    end
    build()
    return view
end

-- WP6.8: the screen changed size. The button keeps the bottom-right corner (its layer is translated), and the
-- dialog opens centred on the new size.
function PreferencesDialog.relayout(ui, width, height)
    ui.width, ui.height = width, height
    ui.layer:setDrawZoom(1, Point(width - ui.installWidth, height - ui.installHeight))
end

function PreferencesDialog.install(scene, width, height, available, pause, resume, preview)
    local ui = { scene = scene, width = width, height = height, available = available, pause = pause,
        resume = resume, preview = preview }
    local layer = SceneEntity(Canvas(Size(width, height)))
    layer.anchorPoint = AxisOrigin.TopLeft
    scene:addEntity(layer)
    ui.layer, ui.installWidth, ui.installHeight = layer, width, height
    ui.closed = SceneEntity(Canvas(Size(1, 1)))
    ui.closed.hidden = true
    ui.index = scene:addEntity(ui.closed)
    local function open()
        if ui.view or not ui.available() then return end
        ui.draft = assert(Preferences.decode(Preferences.encode(Preferences.data), Preferences.byCode))
        ui.view = preferencesDialog(ui)
        -- Bring the dialog to the front. The Main Screen is added after this install (and again on
        -- each return from flight), so the old slot drew the dialog beneath it.
        local spare = SceneEntity(Canvas(Size(1, 1)))
        spare.hidden = true
        scene:replaceEntity(ui.index, spare)
        ui.index = scene:addEntity(ui.view.layer)
        ui.pause()
    end
    ui.open = open
    ui.button = ClassicDialog.textButton(layer, { x = width - 132, y = height - 28, width = 122, height = 20 },
        "Preferences  F10", ClassicDialog.font(11), open)
    ui.button.id = "chrome"     -- it lies over every screen, so the pad's D-pad reaches it only when nothing else is up
    function ui.key(event)
        if ui.view then
            ui.view.key(event)
            return true
        elseif event:hasType(Event.Type.KeyDown) and event.key == Key.F10 then
            open()
            return true
        end
    end
    function ui.update()
        ui.button.hidden = ui.view ~= nil or not ui.available()
        return ui.view ~= nil
    end
    return ui
end
