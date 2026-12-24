-- WP6.1: the Main Screen, its opening animation, the intro sequences and the splash, as traced in
-- reverse-engineering/findings/presentation.md, "The Main Screen and the intro". Positions are in the
-- original's 640 x 480 layout; its top-left is (96, 72) on the 832 x 624 screen.
-- WP6.25: a Lua error in a callback records its traceback for the crash log (crash_log.lua).
local function guardCallback(fn) return CrashLog and CrashLog.guard(fn) or fn end
MainScreen = { width = 832, height = 624 }

local origin = { x = 96, y = 72 }
local tick = 1 / 60
MainScreen.origin = origin

-- Items 0-5 are the buttons and 6 the logo, as { left, top, right, bottom } (0x10046674, 0x10042A1C).
MainScreen.items = {
    { 0, 244, 240, 303 }, { 403, 241, 643, 300 },
    { 0, 315, 240, 374 }, { 403, 312, 643, 371 },
    { 0, 383, 240, 442 }, { 403, 380, 643, 439 },
    { 95, 70, 547, 160 },
}
MainScreen.names = { "new", "enter", "open", "prefs", "quit", "about", "logo" }
MainScreen.keys = { N = 1, E = 2, O = 3, P = 4, Q = 5, A = 6 }
-- The orbs' top-left points; the right column moves 1 and 2 px left on the lower rows.
MainScreen.orbs = { { 126, 261 }, { 496, 259 }, { 126, 332 }, { 495, 330 }, { 126, 400 }, { 494, 398 } }
MainScreen.box = { 277, 266, 369, 446 }
MainScreen.opening = { 265, 260, 380, 450 }
MainScreen.labelColor = { 0, 153, 0 }   -- RGB 0x0000, 0x9900, 0x0000 (0x10052A3C)
MainScreen.valueColor = { 0, 255, 0 }   -- RGB 0x0000, 0xFFFF, 0x0000

local function picture(id)
    local reference = Resource.Descriptor.typedIdentified("PICT", id)
    if not reference:valid() then return nil end
    return Legacy.Macintosh.Picture(reference)
end

-- Sounds are kept once loaded: the engine must not free one that is still playing.
local cues = {}
local function cue(id)
    if cues[id] then return cues[id] end
    local reference = Resource.Descriptor.typedIdentified("snd ", id)
    if not reference:valid() then return nil end
    cues[id] = Legacy.Macintosh.Sound(reference)
    return cues[id]
end

local function color(rgb, alpha) return Color(rgb[1], rgb[2], rgb[3], alpha or 255) end

-- The screen rectangle of a layout rectangle.
function MainScreen.screenRect(r)
    return { x = origin.x + r[1], y = origin.y + r[2], width = r[3] - r[1], height = r[4] - r[2] }
end

-- Item i (1-7) under a screen point, the last match winning as in the original's loop.
function MainScreen.itemAt(x, y)
    local found
    for index, r in ipairs(MainScreen.items) do
        local s = MainScreen.screenRect(r)
        if x >= s.x and y >= s.y and x < s.x + s.width and y < s.y + s.height then found = index end
    end
    return found
end

-- Where a button's pressed image goes, and its source in PICT 8002 (two 87-px columns, three 59-px rows).
function MainScreen.pressedFrame(index)
    local r = MainScreen.screenRect(MainScreen.items[index])
    local item = index - 1
    local x = item % 2 == 0 and r.x + r.width - 87 or r.x
    local y = r.y - (item <= 1 and 1 or 0)
    return { x = x, y = y, width = 87, height = 59 }, { x = (item % 2) * 87, y = math.floor(item / 2) * 59 }
end

-- The pilot box's rectangle is 92 pixels wide, and the black of the frame's picture goes a little further.
MainScreen.boxWidth = 95

-- The pilot box's lines: { text, x, y, rgb } in screen pixels (0x10043A8C). measure gives a text's width; with it, no
-- line is wider than the box: a value loses its indent, then a date its long month, and then the end is cut.
function MainScreen.pilotLines(info, measure)
    measure = measure or function() return 0 end
    local function cut(text)
        if measure(text) <= MainScreen.boxWidth then return text end
        while #text > 0 and measure(text .. "...") > MainScreen.boxWidth do text = text:gsub("[^\128-\191][\128-\191]*$", "") end
        return (text:gsub("%s+$", "")) .. "..."
    end
    local box = MainScreen.box
    local left, top = origin.x + box[1], origin.y + box[2]
    local middle = origin.y + math.floor((box[2] + box[4]) / 2)
    local lines = {}
    local function add(text, x, y, rgb) lines[#lines + 1] = { text = text, x = x, y = y, color = rgb, centred = false } end
    local function centred(text, y, rgb)
        lines[#lines + 1] = { text = cut(text), x = origin.x + math.floor((box[1] + box[3]) / 2), y = y, color = rgb, centred = true }
    end
    if not info then
        centred("No Pilot File Loaded", middle - 20, MainScreen.labelColor)
    elseif info.dead then
        if info.name:sub(1, 5) == "Kenny" then
            centred("Oh my God!", middle - 12, MainScreen.labelColor)
            centred("They killed Kenny!", middle, MainScreen.labelColor)
        else
            centred(info.name, middle - 12, MainScreen.labelColor)
            centred("has been killed", middle, MainScreen.labelColor)
        end
    else
        local rows = {
            { "Pilot Name:", info.name, 12 }, { "Ship Name:", info.shipName, 39 }, { "Ship Type:", info.shipType, 66 },
            -- Too wide for one line even in Geneva 9; the original leaves the room of a second one before Combat Rating.
            { "Legal status in", info.legal, 93, info.systemName .. " system:" },
            { "Combat Rating:", info.rating, 132 }, { "Current Date:", info.date, 159 },
        }
        for _, row in ipairs(rows) do
            local y, value = top + row[3], row[2] or ""
            add(row[1], left, y, MainScreen.labelColor)
            if row[4] then
                y = y + 12
                add(measure(row[4]) > MainScreen.boxWidth and cut(info.systemName .. ":") or row[4], left, y, MainScreen.labelColor)
            end
            if row[2] == info.date and measure(value) > MainScreen.boxWidth - 5 then
                value = value:gsub("^(%a%a%a)%a+ ", "%1 ")
            end
            add(cut(value), left + math.max(0, math.min(5, MainScreen.boxWidth - measure(value))), y + 12, MainScreen.valueColor)
        end
    end
    return lines
end

-- The original draws the pilot box in Geneva 9 (presentation.md). WP6.26: Coppet, bundled, has Geneva 9's
-- widths and is drawn 9 pixels high, so the lines fit the box as they did. It has only the 95 printable ASCII
-- characters; a line with any other character is drawn in the port's dialog face instead.
local boxFont, boxFallback
MainScreen.boxFace = "Coppet"

function MainScreen.boxFontFor(text)
    boxFont = boxFont or FontManager.addFont(Font.pixelFont(MainScreen.boxFace, 9))
    if text:find("[^\32-\126]") then
        boxFallback = boxFallback or ClassicDialog.font(10)
        return boxFallback
    end
    return boxFont
end

local ruler
function MainScreen.textWidth(text)
    ruler = ruler or Canvas(Size(1, 1))
    ruler.font = MainScreen.boxFontFor(text)
    return ruler:layoutText(text).width
end

local function drawScreen(canvas, info)
    local background = picture(8000)
    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(0, 0, 832, 624))
    if background then canvas:drawMacintoshPicture(background, Rect(0, 0, 832, 624)) end
    for _, line in ipairs(MainScreen.pilotLines(info, MainScreen.textWidth)) do
        canvas.font = MainScreen.boxFontFor(line.text)
        canvas.penColor = color(line.color)
        local size = canvas:layoutText(line.text)
        -- Lines are placed by their baseline in the original; this draws from the top, about 9 px above it.
        local x = line.centred and line.x - math.floor(size.width / 2) or line.x
        canvas:drawText(Point(x, line.y - 9))
    end
    canvas:rebuildEntityTexture()
end

-- One half of a 480 x 59 strip (PICT 8300-8316) or a part of PICT 8002, drawn into its own canvas.
local function partCanvas(width, height)
    local canvas = Canvas(Size(width, height))
    local entity = SceneEntity(canvas)
    entity.anchorPoint = AxisOrigin.TopLeft
    return canvas, entity
end

local function drawPart(canvas, pict, sourceX, sourceY, sourceWidth, sourceHeight)
    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(0, 0, sourceWidth, sourceHeight))
    if pict then canvas:drawMacintoshPicture(pict, Rect(-sourceX, -sourceY, sourceWidth, sourceHeight)) end
    canvas:rebuildEntityTexture()
end

-- The credits scroller (0x10041BA0): returns a state table stepped by MainScreen.stepCredits.
-- lines: the STR# list's strings, or nil when it doesn't exist (the sequence then ends at once).
function MainScreen.credits(lines, width, height)
    if not lines or #lines == 0 then return nil end
    local count = math.min(#lines, 128)
    -- Times 24 (presentation.md). WP6.26: Nimbus Roman, bundled, has Times's widths, at 24 pixels.
    local font = FontManager.addFont(Font.pixelFont("Nimbus Roman", 24))
    local measure = Canvas(Size(1, 1))
    measure.font = font
    local widest = 32
    for index = 1, count do widest = math.max(widest, measure:layoutText(lines[index]).width) end
    local cx, cy = math.floor(width / 2), math.floor(height / 2)
    -- The column: the centre point inset by half the widest line + 8 across and 160 down, then 10 px left.
    local column = { left = cx - math.floor(widest / 2) - 8 - 10, right = cx + math.floor(widest / 2) + 8 - 10,
        top = cy - 160, bottom = cy + 160 }
    return { lines = lines, count = count, font = font, column = column, offset = 0, width = width, height = height,
        total = count * 30 + (column.bottom - column.top) }
end

-- The grey level of a line whose baseline is at y: lines fade within 32 px of the column's edges
-- (black at the edge). nil: not drawn.
function MainScreen.creditAlpha(column, y)
    if y < column.top or y > column.bottom + 24 then return nil end
    if y >= column.bottom then return nil end
    if y <= column.top + 24 then return nil end
    local fromBottom, fromTop = column.bottom - y, y - (column.top + 24)
    local level = 1
    if fromBottom <= 32 then level = math.min(level, fromBottom / 32) end
    if fromTop <= 32 then level = math.min(level, fromTop / 32) end
    return level
end

function MainScreen.drawCredits(canvas, state)
    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(0, 0, state.width, state.height))
    canvas.font = state.font
    local column = state.column
    for index = 1, state.count do
        local y = column.bottom - state.offset + (index - 1) * 30
        local level = MainScreen.creditAlpha(column, y)
        if level then
            local grey = math.floor(255 * level + 0.5)
            canvas.penColor = Color(grey, grey, grey, 255)
            canvas:layoutText(state.lines[index])
            canvas:drawText(Point(column.left + 10, y - 22))
        end
    end
    canvas:rebuildEntityTexture()
end

-- The STR#'s strings, or nil.
function MainScreen.readStrings(id)
    local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", id))
    if not reader.isValid then return nil end
    local lines = {}
    for index = 1, reader:readShort() do lines[index] = reader:readPStr() end
    return lines
end

-- The drum music (0x100423F4): Drum Intro, then Drum Loop until stopped.
local function drumMusic()
    local intro, loop = cue(30001), cue(30002)
    local music = { intro = intro, loop = loop, looping = false }
    if intro then intro:play() end
    function music.step()
        if not music.looping and loop and (not intro or intro.playingCount == 0) then
            loop:playLooping()
            music.looping = true
        end
    end
    function music.stop()
        if intro then intro:stop() end
        if loop then loop:stop() end
    end
    return music
end
MainScreen.drumMusic = drumMusic

--[[ MainScreen.install(options) shows the screen and runs it until an action leaves it.
options:
  scene, width, height
  info()          -> the loaded pilot's box values ({ name, shipName, shipType, systemName, legal, rating,
                     date, dead }) or nil
  canEnter()      -> whether Enter Ship can start (a live pilot is loaded)
  actions.new(done), actions.open(done), actions.prefs(done): run a dialog, then call done()
  actions.enter(): leave the screen for flight
  actions.quit()
  heldKeys()      -> { option, command, capsLock, f, control } for About's branches (0x10042628)
  forklift()      -> run the forklift unlock (0x10046348); returns whether it was granted
  haiku(done)     -> show the haikus (X), then call done()
  mods(done)      -> show the Mod Manager (M or the Mods button, a port addition), then call done()
  updates(done)   -> show Check for Updates (U or its button, a port addition), then call done()
  animate         -> run the opening animation now (startup, after About, back from flight)
  titleMusic      -> the playing title music, stopped by Enter Ship and About
  intro()         -> whether Enter Ship owes the loaded pilot its intro screen (a pilot new this session)
Returns a handle: { refresh(), state(), press(index) } for checks.
]]
function MainScreen.install(options)
    local scene, width, height = options.scene, options.width, options.height
    local layer = SceneEntity(Canvas(Size(1, 1)))
    -- WP6.8: the screen keeps the original's 832 x 624, centred on a larger logical screen. Overlays (credits,
    -- the intro, dialogs) centre themselves on the whole screen.
    local screen = Canvas(Size(MainScreen.width, MainScreen.height))
    local root = SceneEntity(screen)
    root.anchorPoint = AxisOrigin.TopLeft
    -- Where the 832 x 624 screen sits on the logical screen; not the module's origin, the 640 x 480 corner.
    local offset = { x = 0, y = 0 }
    -- The logical screen now. Overlays (credits, the intro) cover all of it, so they size from here, not from the
    -- install's width and height: a window resized or made fullscreen after install left them at the old size,
    -- with the menu showing beside the About text.
    local current = { width = width, height = height }
    local relayoutOverlay
    local busy = false
    local function place(w, h)
        current.width, current.height = w, h
        offset.x, offset.y = math.floor((w - MainScreen.width) / 2), math.floor((h - MainScreen.height) / 2)
        root:setDrawZoom(1, Point(offset.x, offset.y))
        if relayoutOverlay then relayoutOverlay() end
    end
    place(width, height)
    local index = scene:addEntity(root)
    local handle = { phase = "opening", hover = nil, pressed = nil, events = {} }
    handle.index = index
    handle.place = place

    local function log(event) handle.events[#handle.events + 1] = event end

    local function refresh() drawScreen(screen, options.info()) end
    handle.refresh = refresh

    -- Pressed images.
    local pressedPict = picture(8002)
    local pressed = {}
    for i = 1, 6 do
        local frame, source = MainScreen.pressedFrame(i)
        local canvas, entity = partCanvas(87, 59)
        drawPart(canvas, pressedPict, source.x, source.y, 174, 177)
        ClassicDialog.attach(root, entity, frame.x, frame.y)
        entity.hidden = true
        pressed[i] = entity
    end

    -- The orb sprite.
    local orbSprite = SpriteIndex.load(900)
    local orb
    if orbSprite then
        orb = SceneEntity(orbSprite.picture)
        orb.anchorPoint = AxisOrigin.TopLeft
        orb:configureAnimation(orbSprite.frameCount)
        orb.size = Size(orbSprite.frameWidth, orbSprite.frameHeight)
        orb.hidden = true
        root:addChildEntity(orb)
    end
    local orbFrame, orbNext, orbArt = 0, 0, SpriteIndex.generation

    -- The opening animation's strips and the pilot box cover.
    local strips = {}
    for i = 1, 6 do
        local r = MainScreen.screenRect(MainScreen.items[i])
        -- A black row below the button, clear of the bars at the screen's sides: at a scale such as 1.5 the button's last row would show under it.
        local canvas, entity = partCanvas(240, 60)
        canvas.penColor = Color(0, 0, 0, 255); canvas:fillRect(Rect(i % 2 == 1 and 110 or 0, 59, 130, 1))
        ClassicDialog.attach(root, entity, r.x, r.y)
        entity.hidden = true
        strips[i] = { canvas = canvas, entity = entity }
    end
    local o = MainScreen.screenRect(MainScreen.opening)
    -- The cover is a pile of 5-px bars, so that it goes from the middle outwards and is never outside the box.
    -- Each also covers the next one out, or a scale such as 1.5 leaves gaps between them with the text showing.
    local cover, half = {}, math.floor(o.height / 2)
    for y = 0, o.height - 1, 5 do
        local top = y < half and math.max(0, y - 5) or y
        local height = (y < half and y + 5 or math.min(o.height, y + 10)) - top
        local canvas, entity = partCanvas(o.width, height)
        canvas.penColor = Color(0, 0, 0, 255); canvas:fillRect(Rect(0, 0, o.width, height)); canvas:rebuildEntityTexture()
        ClassicDialog.attach(root, entity, o.x, o.y + top)
        entity.hidden = true
        cover[#cover + 1] = { entity = entity, y = y, height = height }
    end
    -- open: how far the box has opened each way from its middle.
    local function setCover(open)
        for _, bar in ipairs(cover) do bar.entity.hidden = bar.y + 5 > half - open and bar.y < half + open end
    end

    local function drawStrip(row, pictId)
        local pict = picture(pictId)
        -- The strip's right half goes on the left button, its left half on the right (0x10046DA0).
        drawPart(strips[row * 2 + 1].canvas, pict, 240, 0, 480, 59)
        drawPart(strips[row * 2 + 2].canvas, pict, 0, 0, 480, 59)
        strips[row * 2 + 1].entity.hidden, strips[row * 2 + 2].entity.hidden = false, false
    end

    local clickCue, rowCue, endCue = cue(600), cue(601), cue(602)
    local animation
    local function finishAnimation()
        for _, s in ipairs(strips) do s.entity.hidden = true end
        setCover(half)
        if rowCue then rowCue:stop() end
        animation = nil
        handle.phase = "ready"
        log("opened")
        -- WP6.25: a crash log left by the last run is announced once, over the ready screen.
        if options.startNotice and not handle.noticeShown then
            handle.noticeShown = true
            busy = true
            if not options.startNotice(function() busy = false; handle.busyKey = nil end, handle) then busy = false end
        end
    end
    local function startAnimation()
        for row = 0, 2 do drawStrip(row, 8300) end
        setCover(0)
        animation = { row = 0, frame = 0, next = scene.currentTime, opening = nil }
        handle.phase = "opening"
    end
    local function stepAnimation(now)
        local a = animation
        if a.opening then
            -- The box opens from its middle, 5 px each way a step.
            a.opening = a.opening + 5
            setCover(a.opening)
            if a.opening >= half then finishAnimation() end
            return
        end
        if now < a.next then return end
        a.next = now + 2 * tick
        if a.frame == 0 and rowCue then rowCue:play() end
        a.frame = a.frame + 1
        if a.frame == 12 and endCue then endCue:play() end
        if a.frame == 14 and rowCue then rowCue:stop() end
        if a.frame <= 16 then
            drawStrip(a.row, 8300 + a.frame)
        else
            strips[a.row * 2 + 1].entity.hidden, strips[a.row * 2 + 2].entity.hidden = true, true
            a.row, a.frame = a.row + 1, 0
            if a.row > 2 then a.opening = 0 end
        end
    end

    -- Overlays: credits, the intro screen, dialogs.
    local overlay
    local overlayIndex = scene:addEntity(layer)
    layer.hidden = true
    local function openBible()
        if busy or animation or overlay or handle.phase ~= "ready" then return end
        if not OriginalBehaviour.portOptIn("overrideBible") then return end
        busy = true
        options.bible(function() busy = false; handle.busyKey = nil end, handle)
    end
    if options.bible then
        options.bibleButton = ClassicDialog.textButton(root, { x = 342, y = 541, width = 148, height = 23 },
            "Override Bible (B)", ClassicDialog.font(13), openBible)
        options.bibleButton.hidden = true
        handle.bibleButton = options.bibleButton
        place(width, height)
    end
    local function openMods()
        if busy or animation or overlay or handle.phase ~= "ready" then return end
        busy = true
        options.mods(function() busy = false; handle.busyKey = nil end, handle)
    end
    if options.mods then
        handle.modsButton = ClassicDialog.textButton(root, { x = 342, y = 568, width = 148, height = 23 },
            "Mods (M)", ClassicDialog.font(13), openMods)
        handle.modsButton.hidden = true
        place(width, height)
    end
    local function openUpdates()
        if busy or animation or overlay or handle.phase ~= "ready" then return end
        busy = true
        options.updates(function() busy = false; handle.busyKey = nil end, handle)
    end
    if options.updates then
        handle.updatesButton = ClassicDialog.textButton(root, { x = 342, y = 595, width = 148, height = 23 },
            "Check for Updates (U)", ClassicDialog.font(13), openUpdates)
        handle.updatesButton.hidden = true
        place(width, height)
    end
    local function showOverlay(entity)
        if entity then
            scene:replaceEntity(overlayIndex, entity)
        else
            local hidden = SceneEntity(Canvas(Size(1, 1)))
            hidden.hidden = true
            scene:replaceEntity(overlayIndex, hidden)
        end
    end

    local function stopTitleMusic()
        if options.titleMusic then options.titleMusic:stop(); options.titleMusic = nil end
    end

    -- A credits sequence over the whole screen; done(finished) when it ends.
    local function creditsCanvas(state)
        local canvas = Canvas(Size(state.width, state.height))
        local entity = SceneEntity(canvas)
        entity.anchorPoint = AxisOrigin.TopLeft
        showOverlay(entity)
        MainScreen.drawCredits(canvas, state)
        return canvas
    end
    local function runCredits(id, music, done)
        local lines = MainScreen.readStrings(id)
        local state = MainScreen.credits(lines, current.width, current.height)
        if not state then
            if music then music.stop() end
            done(false)
            return
        end
        overlay = { kind = "credits", state = state, music = music, next = scene.currentTime, done = done, id = id,
            lines = lines }
        overlay.canvas = creditsCanvas(state)
        handle.phase = "credits"
        log("credits " .. id)
    end
    local function endCredits(finished)
        local o2 = overlay
        overlay = nil
        if o2.music then o2.music.stop() end
        showOverlay(nil)
        o2.done(finished)
    end

    local function afterIntro()
        refresh()
        startAnimation()
    end

    local function about()
        stopTitleMusic()
        local held = options.heldKeys and options.heldKeys() or {}
        if held.option then
            runCredits(20002, drumMusic(), function(finished)
                local now = options.heldKeys and options.heldKeys() or {}
                if finished and now.f and now.control and now.command and options.forklift then
                    log("forklift " .. tostring(options.forklift()))
                end
                afterIntro()
            end)
        elseif held.command then
            runCredits(20003, nil, function() afterIntro() end)
        elseif held.capsLock and not MainScreen.capsShown then
            -- A one-time message (TOC -0x1D51); its text is not traced yet.
            MainScreen.capsShown = true
            log("caps-lock message")
        else
            runCredits(20001, drumMusic(), function() afterIntro() end)
        end
    end

    -- Enter Ship's intro screen (0x100463F0), on a new pilot's first Enter Ship.
    local function introEntity(pict, alpha)
        local w, h = current.width, current.height
        local canvas = Canvas(Size(w, h))
        canvas.penColor = Color(0, 0, 0, 255)
        canvas:fillRect(Rect(0, 0, w, h))
        canvas:drawMacintoshPicture(pict, Rect(math.floor((w - 640) / 2), math.floor((h - 480) / 2), 640, 480))
        canvas:rebuildEntityTexture()
        local entity = SceneEntity(canvas)
        entity.anchorPoint = AxisOrigin.TopLeft
        entity.alpha = alpha
        showOverlay(entity)
        return entity
    end
    local function introScreen(done)
        local pict = picture(8200)
        if not pict then done() return end
        local entity = introEntity(pict, 0)
        local transition = cue(30003)
        if transition then transition:play() end
        -- The clut fade takes 384 ticks, or 16 with the mouse down; the screen then holds up to 600 ticks.
        overlay = { kind = "intro", entity = entity, start = scene.currentTime, fade = 384 * tick,
            hold = 600 * tick, done = done, sound = transition, pict = pict }
        handle.phase = "intro"
        log("intro screen")
    end

    -- A resized window redraws an open overlay at the new size; the credits keep their place in the scroll.
    relayoutOverlay = function()
        if not overlay then return end
        if overlay.kind == "credits" then
            local state = MainScreen.credits(overlay.lines, current.width, current.height)
            state.offset = overlay.state.offset
            overlay.state = state
            overlay.canvas = creditsCanvas(state)
        elseif overlay.kind == "intro" then
            overlay.entity = introEntity(overlay.pict, overlay.entity.alpha)
        end
    end

    local function leave(action)
        log("leave")
        scene:onKeyEvent(function() end)
        scene:onMouseEvent(function() end)
        handle.phase = "left"
        local hidden = SceneEntity(Canvas(Size(1, 1)))
        hidden.hidden = true
        scene:replaceEntity(index, hidden)
        showOverlay(nil)
        action()
    end

    local function act(item)
        if busy or animation or overlay then return end
        log("press " .. MainScreen.names[item])
        if item <= 6 and clickCue then clickCue:play() end
        local name = MainScreen.names[item]
        if name == "new" or name == "open" or name == "prefs" then
            busy = true
            handle.phase = name
            options.actions[name](function()
                busy = false
                handle.busyKey = nil
                handle.phase = "ready"
                refresh()
            end, handle)
        elseif name == "enter" then
            if not options.canEnter() then log("enter refused") return end
            stopTitleMusic()
            if options.intro and options.intro() then
                introScreen(function()
                    -- The drum music and STR# 20000, the Intro Text (Override Data 1).
                    runCredits(20000, drumMusic(), function() leave(options.actions.enter) end)
                end)
            else
                leave(options.actions.enter)
            end
        elseif name == "quit" then
            options.actions.quit()
        elseif name == "about" or name == "logo" then
            about()
        end
    end
    handle.press = act

    local function skip()
        if animation then
            finishAnimation()
        elseif overlay and overlay.kind == "credits" then
            endCredits(false)
        elseif overlay and overlay.kind == "intro" then
            local o2 = overlay
            if scene.currentTime - o2.start < o2.fade then
                -- A click during the fade finishes it quickly (16 ticks) rather than ending the screen.
                o2.fade = (scene.currentTime - o2.start) + 16 * tick
            else
                overlay = nil
                showOverlay(nil)
                o2.done()
            end
        end
    end

    -- WP6.7: this screen finds its buttons by the pointer's place, so it names them for the pad's D-pad.
    if Controller then
        Controller.flight = nil
        Controller.screen = function()
            if busy or animation or overlay or handle.phase ~= "ready" then return end
            local frames = {}
            for i = 1, 6 do
                local r = MainScreen.screenRect(MainScreen.items[i])
                frames[i] = { x = r.x + offset.x, y = r.y + offset.y, width = r.width, height = r.height }
            end
            return frames
        end
    end

    local mouseDown
    handle.addOverlay = function(entity) showOverlay(entity) end
    local function pointer(event)
        local p = event.location
        return p.x - offset.x, p.y - offset.y
    end
    scene:onMouseEvent(guardCallback(function(event)
        if busy then return end
        local x, y = pointer(event)
        if event:hasType(Event.Type.MouseMoved) or event:hasType(Event.Type.MouseDragged) then
            local hover = MainScreen.itemAt(x, y)
            if hover and hover ~= handle.hover then log("hover " .. hover) end
            handle.hover = hover
            if mouseDown then
                for i = 1, 6 do pressed[i].hidden = not (mouseDown == i and handle.hover == i) end
            end
        elseif event:hasType(Event.Type.LeftMouseDown) then
            if animation or overlay then skip() return end
            mouseDown = MainScreen.itemAt(x, y)
            if mouseDown and mouseDown <= 6 then pressed[mouseDown].hidden = false end
        elseif event:hasType(Event.Type.LeftMouseUp) then
            local down = mouseDown
            mouseDown = nil
            for i = 1, 6 do pressed[i].hidden = true end
            if down and MainScreen.itemAt(x, y) == down then act(down) end
        end
    end))

    scene:onKeyEvent(guardCallback(function(event)
        if busy then
            if handle.busyKey then handle.busyKey(event) end
            return
        end
        if not event:hasType(Event.Type.KeyDown) then return end
        if animation or overlay then
            -- The original's sequence keys 0x2C and 0x39 (Escape and Return here) end a sequence early.
            if event.key == Key.Escape or event.key == Key.Enter or event.key == Key.Space then skip() end
            return
        end
        if event.key == Key.B and options.bible then openBible() return end
        if event.key == Key.X and options.haiku then
            busy = true
            options.haiku(function() busy = false; handle.busyKey = nil end, handle)
            return
        end
        if event.key == Key.M and options.mods then openMods() return end
        if event.key == Key.U and options.updates then openUpdates() return end
        for name, item in pairs(MainScreen.keys) do
            if event.key == Key[name] then act(item) return end
        end
    end))

    scene:update(guardCallback(Display.frame(function()
        local now = scene.currentTime
        if options.update then options.update(now) end
        if handle.bibleButton then handle.bibleButton.hidden = busy or animation ~= nil or overlay ~= nil end
        if handle.modsButton then handle.modsButton.hidden = busy or animation ~= nil or overlay ~= nil end
        if handle.updatesButton then handle.updatesButton.hidden = busy or animation ~= nil or overlay ~= nil end
        if animation then stepAnimation(now) end
        if overlay and overlay.kind == "credits" then
            if overlay.music then overlay.music.step() end
            local moved = false
            while now >= overlay.next and overlay do
                overlay.next = overlay.next + 2 * tick
                overlay.state.offset = overlay.state.offset + 1
                moved = true
                if overlay.state.offset > overlay.state.total then endCredits(true) break end
            end
            -- The text moves a pixel every 2 ticks: redraw only then, not every frame.
            if moved and overlay and overlay.kind == "credits" then MainScreen.drawCredits(overlay.canvas, overlay.state) end
        elseif overlay and overlay.kind == "intro" then
            local elapsed = now - overlay.start
            overlay.entity.alpha = math.min(1, elapsed / overlay.fade)
            if elapsed >= overlay.fade + overlay.hold then
                local o2 = overlay
                overlay = nil
                showOverlay(nil)
                o2.done()
            end
        end
        -- The hovered button's orb turns, a frame every 2 ticks (0x100468A8).
        if orb then
            -- WP6.29: the HD Remaster was switched.
            if orbArt ~= SpriteIndex.generation then
                orbArt, orbSprite = SpriteIndex.generation, SpriteIndex.load(900) or orbSprite
                orb:setSprite(orbSprite.picture)
                orb.size = Size(orbSprite.frameWidth, orbSprite.frameHeight)
                orb.currentFrame = orbFrame
            end
            local hover = handle.phase == "ready" and not busy and handle.hover
            if hover and hover <= 6 then
                if now >= orbNext then
                    orbNext = now + 2 * tick
                    orbFrame = (orbFrame + 1) % 4
                    orb.currentFrame = orbFrame
                end
                local point = MainScreen.orbs[hover]
                -- WP6.8's centring offset hid the module's origin here and put the orb 96 px left.
                ClassicDialog.position(orb, MainScreen.origin.x + point[1], MainScreen.origin.y + point[2])
                orb.hidden = false
            else
                orb.hidden = true
            end
        end
    end)))

    refresh()
    if options.animate ~= false then startAnimation() else handle.phase = "ready" end
    -- The parts of the box still covered, as { top, bottom } from its top, for the live check.
    function handle.covered()
        local rows = {}
        for _, bar in ipairs(cover) do
            if not bar.entity.hidden then
                local top = bar.entity.position.y - o.y
                rows[#rows + 1] = { top, top + bar.height }
            end
        end
        return rows, o.height
    end
    function handle.state()
        return { phase = handle.phase, overlay = overlay and overlay.kind, offset = overlay and overlay.state and
            overlay.state.offset, animating = animation ~= nil, orb = orb and not orb.hidden, orbFrame = orbFrame,
            orbPosition = orb and { x = orb.position.x, y = orb.position.y },
            introAlpha = overlay and overlay.kind == "intro" and overlay.entity.alpha, events = handle.events }
    end
    -- Checks: run a credits sequence to its last step.
    function handle.fastForward()
        if overlay and overlay.state then overlay.state.offset = overlay.state.total - 1 end
    end
    function handle.skip() skip() end
    handle.about = about
    return handle
end

-- The splash (0x100414A0): PICT 131 fades in over 16 ticks while the game loads. The port loads at once,
-- so it holds the splash for a second (a port choice) or until a click or key, then calls done().
function MainScreen.splash(scene, width, height, done)
    local pict = picture(131)
    if not pict then done() return end
    local w, h = MainScreen.width, MainScreen.height
    local canvas = Canvas(Size(w, h))
    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(0, 0, w, h))
    canvas:drawMacintoshPicture(pict, Rect(0, 0, w, h))
    canvas:rebuildEntityTexture()
    local entity = SceneEntity(canvas)
    entity.anchorPoint = AxisOrigin.TopLeft
    -- WP6.8: centred on a larger logical screen.
    entity:setDrawZoom(1, Point(math.floor((width - w) / 2), math.floor((height - h) / 2)))
    entity.alpha = 0
    local index = scene:addEntity(entity)
    local start = scene.currentTime
    local finished = false
    local function finish()
        if finished then return end
        finished = true
        scene:onKeyEvent(function() end)
        scene:onMouseEvent(function() end)
        local hidden = SceneEntity(Canvas(Size(1, 1)))
        hidden.hidden = true
        scene:replaceEntity(index, hidden)
        done()
    end
    scene:onKeyEvent(guardCallback(function(event) if event:hasType(Event.Type.KeyDown) then finish() end end))
    scene:onMouseEvent(guardCallback(function(event) if event:hasType(Event.Type.LeftMouseDown) then finish() end end))
    scene:update(guardCallback(Display.frame(function()
        local elapsed = scene.currentTime - start
        entity.alpha = math.min(1, elapsed / (16 * tick))
        if elapsed >= MainScreen.splashSeconds then finish() end
    end)))
end
MainScreen.splashSeconds = 1.0

-- Open Pilot: the original used the Mac's Standard File dialog. The port lists the saved pilots
-- (a port choice). slots: PilotSave.list's entries. view.action becomes "open" (view.slot set) or "cancel".
function MainScreen.openPilotDialog(width, height, slots, backupCount)
    local named = {}
    for _, slot in ipairs(slots) do if slot.name then named[#named + 1] = slot end end
    local rows = math.max(1, #named)
    local w, h = 360, 70 + rows * 24
    local panel = Canvas(Size(w, h))
    panel.penColor = Color(0, 0, 0, 255)
    panel:fillRect(Rect(0, 0, w, h))
    panel.penColor = Color(136, 136, 136, 255)
    panel:fillRect(Rect(1, 1, w - 2, h - 2))
    local font = ClassicDialog.font(13)
    panel.font = font
    panel.penColor = Color(0, 0, 0, 255)
    panel:layoutText(#named > 0 and "Open which pilot?" or "There are no saved pilots.")
    panel:drawText(Point(14, 10))
    panel:rebuildEntityTexture()
    local view = { slots = named }
    view.layer = ClassicDialog.position(SceneEntity(panel), math.floor((width - w) / 2), math.floor((height - h) / 2))
    view.buttons = {}
    -- WP6.16: a pilot with backups gets a Backups button beside its name.
    view.backupButtons = {}
    for index, slot in ipairs(named) do
        local y = 36 + (index - 1) * 24
        local count = backupCount and backupCount(slot) or 0
        local nameWidth = count > 0 and w - 28 - 100 or w - 28
        view.buttons[index] = ClassicDialog.textButton(view.layer, { x = 14, y = y, width = nameWidth, height = 20 },
            slot.name, font, function() view.action, view.slot = "open", slot end)
        if count > 0 then
            view.backupButtons[index] = ClassicDialog.textButton(view.layer, { x = w - 104, y = y, width = 90, height = 20 },
                "Backups (" .. count .. ")", font, function() view.action, view.slot = "backups", slot end)
        end
    end
    view.cancel = ClassicDialog.textButton(view.layer, { x = w - 104, y = h - 30, width = 90, height = 20 }, "Cancel", font,
        function() view.action = "cancel" end)
    function view.key(event)
        if event:hasType(Event.Type.KeyDown) and event.key == Key.Escape then view.action = "cancel" end
    end
    return view
end


-- WP6.16: the backups of one pilot, newest first. describe(backup) adds the pilot's date and place.
function MainScreen.backupDialog(width, height, slot, backups, describe)
    local rows = math.max(1, #backups)
    local w, h = 560, 70 + rows * 24
    local panel = Canvas(Size(w, h))
    panel.penColor = Color(0, 0, 0, 255)
    panel:fillRect(Rect(0, 0, w, h))
    panel.penColor = Color(136, 136, 136, 255)
    panel:fillRect(Rect(1, 1, w - 2, h - 2))
    local font = ClassicDialog.font(13)
    panel.font = font
    panel.penColor = Color(0, 0, 0, 255)
    panel:layoutText(#backups > 0 and ("Restore which backup of " .. slot.name .. "?") or "There are no backups.")
    panel:drawText(Point(14, 10))
    panel:rebuildEntityTexture()
    local view = { slot = slot, backups = backups, labels = {} }
    view.layer = ClassicDialog.position(SceneEntity(panel), math.floor((width - w) / 2), math.floor((height - h) / 2))
    view.buttons = {}
    for index, backup in ipairs(backups) do
        local extra = describe and describe(backup)
        local label = PilotSave.backupTime(backup.stamp) .. (extra and ("   " .. extra) or "")
        view.labels[index] = label
        view.buttons[index] = ClassicDialog.textButton(view.layer, { x = 14, y = 36 + (index - 1) * 24, width = w - 28, height = 20 },
            label, font, function() view.action, view.backup = "restore", backup end)
    end
    view.back = ClassicDialog.textButton(view.layer, { x = w - 104, y = h - 30, width = 90, height = 20 }, "Back", font,
        function() view.action = "back" end)
    function view.key(event)
        if event:hasType(Event.Type.KeyDown) and event.key == Key.Escape then view.action = "back" end
    end
    return view
end
