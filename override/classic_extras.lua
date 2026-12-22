-- WP6.3: the bar's slot machine, DLOG 1015 (PowerPC 0x1000AF9C; constants in the PowerPC data). One spin a
-- visit, as in the original: a bet of 1,000 or 5,000 credits, three reels of six symbols, the bet times 1.3 back
-- for a pair and times 3 for three of a kind. Sounds: 460 as a reel passes a symbol, 461 as one stops, 300 for a
-- pair, 303 for three of a kind, 153 for a bet the player can't cover.
-- WP6.25: a Lua error in a callback records its traceback for the crash log (crash_log.lua).
local function guardCallback(fn) return CrashLog and CrashLog.guard(fn) or fn end
SlotMachine = { bets = { [4] = 1000, [5] = 5000 }, symbols = 6, symbolHeight = 64, pair = 1.3, three = 3.0,
    -- Port choice: the original's spin loop runs as fast as it can draw; the port runs two passes an update.
    passesPerUpdate = 2 }

local function trunc(x) return x >= 0 and math.floor(x) or math.ceil(x) end

-- The reels as the dialog opens: random(6) symbols in, and random(200) + 200 passes of spin. random(n)
-- returns 0 to n - 1.
function SlotMachine.reels(random)
    local reels = {}
    for index = 1, 3 do
        local position = random(SlotMachine.symbols) * SlotMachine.symbolHeight
        reels[index] = { position = position, count = random(200) + 200 }
    end
    return reels
end

-- One pass of the spin loop. A reel moves 8 pixels while its count is 100 or more, then 8 × count / 100,
-- then 1 until it lines up on a symbol. Returns whether any reel moved, and whether one passed or reached
-- a symbol (the two sounds).
function SlotMachine.pass(reels)
    local strip = SlotMachine.symbols * SlotMachine.symbolHeight
    local moving, passed, stopped = false, false, false
    for _, reel in ipairs(reels) do
        if reel.count > 0 or reel.position % SlotMachine.symbolHeight > 1 then
            if reel.position % SlotMachine.symbolHeight < 2 then passed = true end
            if reel.count >= 100 then
                reel.position = reel.position - 8
            elseif reel.count >= 2 then
                reel.position = trunc(reel.position - 8 * (reel.count / 100))
            else
                reel.position = reel.position - 1
            end
            if reel.position < 0 then reel.position = reel.position + strip end
            reel.count = reel.count - 1
            moving = true
            if reel.count < 1 and reel.position % SlotMachine.symbolHeight < 2 then stopped = true end
        end
    end
    return moving, passed, stopped
end

function SlotMachine.symbol(reel)
    return math.max(0, math.min(SlotMachine.symbols - 1, math.floor(reel.position / SlotMachine.symbolHeight)))
end

-- The win: the payout and its sound, or 0.
function SlotMachine.payout(bet, symbols)
    local counts = {}
    for symbol = 0, SlotMachine.symbols - 1 do counts[symbol] = 0 end
    for _, symbol in ipairs(symbols) do counts[symbol] = counts[symbol] + 1 end
    for symbol = 0, SlotMachine.symbols - 1 do
        if counts[symbol] == 2 then return trunc(bet * SlotMachine.pair), 300 end
        if counts[symbol] == 3 then return trunc(bet * SlotMachine.three), 303 end
    end
    return 0
end

function SlotMachine.winText(payout)
    return ("Congratulations - you win %d,%03d credits!"):format(math.floor(payout / 1000), payout % 1000)
end

-- Runs a whole spin without drawing: the symbols and the passes it took.
function SlotMachine.spinOut(reels)
    local passes = 0
    while SlotMachine.pass(reels) do passes = passes + 1 end
    local symbols = {}
    for index, reel in ipairs(reels) do symbols[index] = SlotMachine.symbol(reel) end
    return symbols, passes
end

local function picture(id)
    return Legacy.Macintosh.Picture(Resource.Descriptor.typedIdentified("PICT", id))
end

-- random(n) returns 0 to n - 1 (the game's random number); math.random when the caller passes none.
function SlotMachine.open(width, height, pilot, onSave, loadCue, random)
    local view = ClassicDialog.layout(1015, width, height)
    local canvas = Canvas(Size(view.width, view.height))
    view.canvas, view.pilot, view.save = canvas, pilot, onSave
    view.random = random or function(n) return math.random(n) - 1 end
    view.layer = ClassicDialog.position(SceneEntity(canvas), view.left, view.top)
    view.flip, view.lock, view.refuse = loadCue(460), loadCue(461), loadCue(153)
    view.wins = { [300] = loadCue(300), [303] = loadCue(303) }
    view.font = ClassicDialog.font(9)
    view.reels, view.sprites, view.buttons = SlotMachine.reels(view.random), {}, {}
    local sheet = picture(9001)
    sheet:layoutSprites(Size(64, 64))
    for index = 1, 3 do
        local frame = view.itemFrames[index]
        local reel = SceneEntity(sheet)
        reel:configureAnimation(sheet.spriteCount)
        reel.size = Size(64, 64)
        reel.currentFrame = SlotMachine.symbol(view.reels[index])
        view.sprites[index] = ClassicDialog.attach(view.layer, reel,
            frame.x + (frame.width - 64) / 2, frame.y + (frame.height - 64) / 2)
    end
    for index = 4, 5 do
        local normal = 7104 + (index - 4) * 2
        view.buttons[index] = ClassicDialog.pictureButton(view.layer, view.itemFrames[index], normal, normal + 1,
            function() view.requested = index end)
    end
    view.layer:onMouseRelease(function(event)
        if view.result and ClassicDialog.inside(event, view.layer) then view.dismiss = true end
    end)
    SlotMachine.draw(view)
    return view
end

-- The result replaces the bet buttons: the original paints the box from item 4 to item 5's right edge black
-- and sets the text in it, Geneva 9, white (TETextBox, then InvertRect). Before the result: the reels only.
function SlotMachine.draw(view)
    local canvas = view.canvas
    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(0, 0, view.width, view.height))
    canvas.penColor = Color(136, 136, 136, 255)
    canvas:drawRect(Rect(0, 0, view.width - 1, view.height - 1))
    for index = 1, 3 do
        local frame = view.itemFrames[index]
        canvas:drawRect(Rect(frame.x, frame.y, frame.width, frame.height))
    end
    if view.result then
        local first, last = view.itemFrames[4], view.itemFrames[5]
        for index = 4, 5 do view.buttons[index].alpha = 0 end
        canvas.font = view.font
        canvas.penColor = Color(255, 255, 255, 255)
        canvas:layoutTextInBounds(view.result, Size(last.x + last.width - first.x, first.height))
        canvas:drawText(Point(first.x, first.y))
    end
    canvas:rebuildEntityTexture()
end

local function finish(view)
    local symbols = {}
    for index, reel in ipairs(view.reels) do symbols[index] = SlotMachine.symbol(reel) end
    -- The losing line is drawn first, from the first three strings of STR# 8152.
    local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", 8152))
    local pick, text = view.random(3) + 1, ""
    if reader.isValid then
        local count = reader:readShort()
        for _ = 1, math.min(pick, count) do text = reader:readPStr() end
    end
    local payout, sound = SlotMachine.payout(view.spinning, symbols)
    if payout > 0 then
        view.pilot.credits = math.min(CommodityTrade.maxCredits, view.pilot.credits + payout)
        view.wins[sound]:play()
        text = SlotMachine.winText(payout)
    end
    view.result, view.payout, view.symbols, view.spinning = text, payout, symbols, nil
    view.save()
    SlotMachine.draw(view)
end

-- Returns true when the player goes back to the bar: Esc or Enter before a bet, or a click, Esc or Enter
-- after the spin.
function SlotMachine.update(view, close)
    local requested = view.requested
    view.requested = nil
    if view.result then return close or view.dismiss end
    if not view.spinning then
        if requested then
            local bet = SlotMachine.bets[requested]
            if view.pilot.credits < bet then
                view.refuse:play()
            else
                view.pilot.credits = view.pilot.credits - bet
                view.spinning = bet
            end
        end
        return not view.spinning and close
    end
    for _ = 1, SlotMachine.passesPerUpdate do
        local moving, passed, stopped = SlotMachine.pass(view.reels)
        if passed then view.flip:play() end
        if stopped then view.lock:play() end
        for index, reel in ipairs(view.reels) do view.sprites[index].currentFrame = SlotMachine.symbol(reel) end
        if not moving then
            finish(view)
            break
        end
    end
    return false
end

-- WP6.3: the haikus. On the title screen, X shows PICT 8011 (PowerPC 0x10043900 calls 0x10042864): the one
-- picture, with sound 350, until a click. The original opens it with a ten-step vertical wipe; the port shows it
-- at once (port choice), and Esc or Enter also close it.
Haiku = {}

function Haiku.choose()
    return 8011
end

-- The main-title package can call the same panel when it replaces this entry screen.
function Haiku.installTitle(scene, width, height, continue, loadCue)
    local sound = loadCue and loadCue(350)
    local function panel(id)
        local image = picture(id)
        return ClassicDialog.position(SceneEntity(image),
            (width - image.size.width) / 2, (height - image.size.height) / 2)
    end
    local title, showing = panel(8000), false
    local index = scene:addEntity(title)
    local function showTitle()
        showing = false
        scene:replaceEntity(index, title)
        Kestrel.setGameWindowTitle("Escape Velocity Override")
    end
    local function proceed()
        scene:onKeyEvent(function() end)
        local hidden = SceneEntity(Canvas(Size(1, 1)))
        hidden.hidden = true
        scene:replaceEntity(index, hidden)
        continue()
    end
    local font = ClassicDialog.font(13)
    ClassicDialog.textButton(title, { x = 244, y = 364, width = 144, height = 27 }, "Continue", font, proceed)
    showTitle()
    scene:onKeyEvent(guardCallback(function(event)
        if not event:hasType(Event.Type.KeyDown) then return end
        if showing then
            if event.key == Key.Escape or event.key == Key.Enter then showTitle() end
        elseif event.key == Key.X then
            local poems = panel(Haiku.choose())
            if sound then sound:play() end
            poems:onMouseRelease(showTitle)
            showing = true
            scene:replaceEntity(index, poems)
            Kestrel.setGameWindowTitle("Haikus | Escape Velocity Override")
        elseif event.key == Key.Enter then
            proceed()
        end
    end))
    return function() return showing end
end
