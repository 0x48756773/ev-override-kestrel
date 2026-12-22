-- WP6.8: the window's layout. A port addition: the original runs only at 832 x 624.
--
-- The panel, dialogs, map and Main Screen are laid out in logical units and drawn at one UI factor, the
-- largest that fits 832 x 624 in the window (fractions allowed). Text is drawn at that factor, not stretched.
--
-- Bugs fixed: the logical screen is the window divided by the UI factor, so it is at least 832 x 624 and a
-- wider or taller window gives more room. The combat panel stays at the top-right corner, and flight fills
-- the rest. Flight is drawn at the Flight Scale, in window pixels per unit of space: at 100% one unit is one
-- pixel, as in the original, so a bigger window shows more space. Flight Scale only changes what is drawn.
--
-- Original behaviour: the screen is the original's 832 x 624, scaled up and centred with black bars, so flight
-- shows exactly the original's view and nobody sees ships or planets sooner. Flight Scale doesn't apply.
Display = {
    baseWidth = 832, baseHeight = 624, panelWidth = 144,
    -- Flight Scale steps, in percent. 0 in the preferences means automatic: the step whose view is closest
    -- to the original's.
    scaleSteps = { 100, 125, 150, 175, 200, 225, 250, 275, 300 },
    modes = { "windowed", "borderless", "fullscreen" },
}

local function nearestStep(percent)
    local best = Display.scaleSteps[1]
    for _, step in ipairs(Display.scaleSteps) do
        if math.abs(step - percent) < math.abs(best - percent) then best = step end
    end
    return best
end

-- The step that shows about the original's 624 units of height in a window this many pixels tall.
function Display.autoFlightScale(pixelHeight)
    return nearestStep(100 * pixelHeight / Display.baseHeight)
end

-- The layout for a window pixelWidth x pixelHeight. options.original keeps the original's screen;
-- options.flightScale is a step in percent, or 0 or nil for automatic.
function Display.compute(pixelWidth, pixelHeight, options)
    options = options or {}
    pixelWidth, pixelHeight = math.max(1, pixelWidth), math.max(1, pixelHeight)
    local scale = math.min(pixelWidth / Display.baseWidth, pixelHeight / Display.baseHeight)
    local layout = { pixelWidth = pixelWidth, pixelHeight = pixelHeight, scale = scale, original = options.original == true }
    if layout.original then
        layout.width, layout.height = Display.baseWidth, Display.baseHeight
    else
        -- Whole logical units; at most one unit of the window is left black.
        layout.width = math.max(Display.baseWidth, math.floor(pixelWidth / scale + 1e-6))
        layout.height = math.max(Display.baseHeight, math.floor(pixelHeight / scale + 1e-6))
    end
    layout.flightWidth, layout.flightHeight = layout.width - Display.panelWidth, layout.height
    if layout.original then
        layout.flightScale, layout.zoom = nil, 1
    else
        local percent = options.flightScale
        if not percent or percent == 0 then percent = Display.autoFlightScale(pixelHeight) end
        layout.flightScale = nearestStep(percent)
        -- Logical units per unit of space: window pixels per unit, divided by window pixels per logical unit.
        layout.zoom = layout.flightScale / 100 / scale
    end
    -- The flight view in units of space, the size the flight code lays out in.
    layout.viewWidth = layout.flightWidth / layout.zoom
    layout.viewHeight = layout.flightHeight / layout.zoom
    return layout
end

-- A point in the flight area (logical units) to the flight view, and back.
function Display.toView(layout, x, y) return x / layout.zoom, y / layout.zoom end
function Display.fromView(layout, x, y) return x * layout.zoom, y * layout.zoom end

function Display.modeIndex(name)
    for index, mode in ipairs(Display.modes) do
        if mode == name then return index - 1 end
    end
    return 2
end

-- Engine glue. Everything below needs Kestrel.

local listeners = {}
local lastCount, lastOriginal, lastScale

-- Called after every change of layout with (layout, previous).
function Display.onChange(listener) listeners[#listeners + 1] = listener end

local function options()
    local data = Preferences and Preferences.data or {}
    return { original = OriginalBehaviour and OriginalBehaviour.mode() == "original" or false, flightScale = data.flightScale }
end

function Display.apply()
    local pixels = Kestrel.framebufferSize()
    local previous = Display.layout
    local layout = Display.compute(pixels.width, pixels.height, options())
    Display.layout = layout
    Kestrel.setPresentation(Size(layout.width, layout.height), layout.scale)
    lastCount = Kestrel.resizeCount()
    lastOriginal, lastScale = layout.original, Preferences and Preferences.data and Preferences.data.flightScale
    if previous then
        for _, listener in ipairs(listeners) do listener(layout, previous) end
    end
    return layout
end

-- The display mode from the environment (EVO_DISPLAY, which the checks set to windowed) or the preferences.
function Display.preferredMode()
    local forced = os.getenv("EVO_DISPLAY")
    if forced and forced ~= "" then return forced end
    return Preferences and Preferences.data and Preferences.data.displayMode or "fullscreen"
end

-- WP6.18: the frame rate. With VSync on, buffer swaps wait for the display, so frames follow its refresh rate
-- (60-144 Hz or more); the limit is only a guard for drivers that ignore VSync. With VSync off, frames run up to
-- the limit. EVO_FRAME_PACING=legacy restores the engine's old 60 frames a second with VSync.
function Display.framePacing(vsync, refresh, legacy)
    if legacy then return true, 60 end
    return vsync ~= false, math.max(300, 2 * (refresh or 60))
end

function Display.applyFramePacing()
    local data = Preferences and Preferences.data
    local vsync, limit = Display.framePacing(not (data and data.vsync == false), Kestrel.refreshRate(),
        os.getenv("EVO_FRAME_PACING") == "legacy")
    Kestrel.setVSync(vsync)
    Kestrel.setFrameRateLimit(limit)
end

-- Opens the window at 832 x 624 times the screen's own scale, then enters the preferred mode.
function Display.start()
    Kestrel.setGameWindowSize(Size(Display.baseWidth, Display.baseHeight))
    Kestrel.setDisplayMode(Display.modeIndex(Display.preferredMode()))
    Display.applyFramePacing()
    return Display.apply()
end

-- Each frame: re-lays out when the window has changed size, or the behaviour mode or Flight Scale has changed.
function Display.poll()
    local data = Preferences and Preferences.data
    local original = OriginalBehaviour and OriginalBehaviour.mode() == "original" or false
    if Kestrel.resizeCount() ~= lastCount or original ~= lastOriginal or (data and data.flightScale) ~= lastScale then
        return Display.apply()
    end
end

-- The fullscreen toggle: Alt+Enter (Windows and Linux) or Control+Command+F (macOS); both work everywhere.
local toggleWasHeld = false
local function toggleHeld(scene)
    local function down(key) return key ~= nil and scene:keyDown(key) end
    if (down(Key.LeftAlt) or down(Key.RightAlt)) and (down(Key.Enter) or down(Key.KeypadEnter)) then return true end
    return (down(Key.LeftSuper) or down(Key.RightSuper)) and (down(Key.LeftControl) or down(Key.RightControl)) and down(Key.F)
end

-- Wraps a scene's frame callback so each frame first checks the window and the toggle key.
-- EVO_FRAME_STATS=1 prints the frame rate and the shortest and longest frame every two seconds, to measure
-- smoothness (WP6.18).
local stats = os.getenv("EVO_FRAME_STATS") == "1" and { frames = 0 } or nil
local function countFrame(scene)
    local now = scene and scene.currentTime
    if not now then return end
    if stats.last then
        local gap = now - stats.last
        stats.shortest, stats.longest = math.min(stats.shortest or gap, gap), math.max(stats.longest or gap, gap)
        stats.frames = stats.frames + 1
    end
    stats.last, stats.start = now, stats.start or now
    if now - stats.start >= 2 and stats.frames > 0 then
        print(("FRAME_STATS fps=%.1f refresh=%d vsync=%s limit=%d shortest=%.1fms longest=%.1fms"):format(
            stats.frames / (now - stats.start), Kestrel.refreshRate(), tostring(Kestrel.vsync()), Kestrel.frameRateLimit(),
            stats.shortest * 1000, stats.longest * 1000))
        io.stdout:flush()
        stats.frames, stats.start, stats.shortest, stats.longest = 0, now, nil, nil
    end
end

function Display.frame(callback)
    return function(...)
        if PreferencesAudio and Preferences.data then PreferencesAudio.update() end
        if FlightControls then FlightControls.screenshotKey(Scene.current) end
        if stats then countFrame(Scene.current) end
        if Controller and Display.layout then Controller.update(Scene.current) end
        if Display.layout then
            local scene = Scene.current
            local held = scene ~= nil and toggleHeld(scene)
            if held and not toggleWasHeld then Display.toggleFullscreen() end
            toggleWasHeld = held
            Display.poll()
        end
        return callback(...)
    end
end

-- The toggle key switches between windowed and the fullscreen kind in the preferences (fullscreen unless
-- borderless was chosen). The choice is saved.
function Display.toggleFullscreen()
    local data = Preferences and Preferences.data
    local fullKind = data and data.displayMode == "borderless" and "borderless" or "fullscreen"
    local target = Kestrel.displayMode() == 0 and fullKind or "windowed"
    Kestrel.setDisplayMode(Display.modeIndex(target))
    -- A fullscreen mode can be on a monitor with another refresh rate.
    Display.applyFramePacing()
    if data and Preferences.save then
        local settings = {}
        for key, value in pairs(data) do settings[key] = value end
        settings.displayMode = target
        Preferences.save(settings)
    end
    return Display.apply()
end
