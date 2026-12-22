NewPilotDialog = {}

local black = Color(0, 0, 0, 255)
local white = Color(255, 255, 255, 255)
local gray = Color(221, 221, 221, 255)

local function fill(canvas, color, x, y, width, height)
    canvas.penColor = color
    canvas:fillRect(Rect(x, y, width, height))
end

local function text(canvas, color, caption, x, y)
    canvas.penColor = color
    canvas:layoutText(caption)
    canvas:drawText(Point(x, y))
end

-- The words of PICT 129.
NewPilotDialog.strictCaption = "If you check this box, when you're dead, you're dead. No reincarnation allowed."

function NewPilotDialog.open(width, height, initialName, message)
    local view = ClassicDialog.layout(3100, width, height)
    local frames = view.itemFrames
    local font = ClassicDialog.font(13)
    local panel = Canvas(Size(view.width, view.height))
    fill(panel, black, 0, 0, view.width, view.height)
    fill(panel, gray, 1, 1, view.width - 2, view.height - 2)
    panel.font = font
    text(panel, black, "Enter your name, pilot:", frames[3].x, frames[3].y)
    panel:rebuildEntityTexture()
    view.layer = ClassicDialog.position(SceneEntity(panel), view.left, view.top)
    do
        local frame = frames[4]
        local resource = Legacy.Macintosh.Picture(Resource.Descriptor.typedIdentified("PICT", 130))
        ClassicDialog.attach(view.layer, SceneEntity(resource), frame.x, frame.y)
    end
    -- PICT 129 (item 7) is this caption set in the Mac's Geneva 9 bitmap font. Drawn as art it stays a 1-bit
    -- bitmap, which a scaled screen blows up pixel by pixel (WP6.8). The port sets it as text in its dialog font,
    -- on the picture's white box, as it does every other dialog label.
    do
        local frame = frames[7]
        local caption = Canvas(Size(frame.width, frame.height))
        fill(caption, white, 0, 0, frame.width, frame.height)
        caption.penColor = black
        -- The largest size whose wrapped text fits the picture's box (two lines, as the picture has).
        for pixels = 10, 7, -1 do
            caption.font = ClassicDialog.font(pixels)
            local size = caption:layoutTextInBounds(NewPilotDialog.strictCaption, Size(frame.width - 2, 1000))
            if size.height <= frame.height then break end
        end
        caption:layoutTextInBounds(NewPilotDialog.strictCaption, Size(frame.width - 2, frame.height))
        caption:drawText(Point(1, 0))
        caption:rebuildEntityTexture()
        ClassicDialog.attach(view.layer, SceneEntity(caption), frame.x, frame.y)
    end
    local function attachCanvas(frame)
        local canvas = Canvas(Size(frame.width, frame.height))
        canvas.font = font
        local entity = ClassicDialog.attach(view.layer, SceneEntity(canvas), frame.x, frame.y)
        return canvas, entity
    end
    local edit, editEntity = attachCanvas(frames[5])
    local checkbox, checkboxEntity = attachCanvas(frames[2])
    local notice = attachCanvas({ x = 8, y = 104, width = view.width - 16, height = 14 })
    notice.font = ClassicDialog.font(11)
    view.name, view.strict, view.selected = initialName, false, true
    -- WP6.12: the difficulty level (difficulty.lua), left of Cancel. A click steps to the next level.
    view.difficulty = Difficulty.default
    local levelFrame = { x = 8, y = frames[6].y, width = frames[6].x - 14, height = frames[6].height }
    local level, levelEntity = attachCanvas(levelFrame)
    level.font = ClassicDialog.font(11)
    local cursor = #view.name

    local function drawEdit()
        local frame = frames[5]
        fill(edit, black, 0, 0, frame.width, frame.height)
        fill(edit, white, 1, 1, frame.width - 2, frame.height - 2)
        local start, finish = 1, #view.name
        local max = frame.width - 8
        while start <= cursor and edit:layoutText(view.name:sub(start, cursor)).width > max do
            start = start + 1
        end
        while finish > cursor and edit:layoutText(view.name:sub(start, finish)).width > max do
            finish = finish - 1
        end
        local prefix = edit:layoutText(view.name:sub(start, cursor)).width
        local visible = view.name:sub(start, finish)
        if view.selected and visible ~= "" then
            fill(edit, Color(51, 92, 143, 255), 2, 1, edit:layoutText(visible).width + 3, frame.height - 2)
        end
        if visible ~= "" then text(edit, view.selected and white or black, visible, 3, 0) end
        if not view.selected then fill(edit, black, 3 + math.floor(prefix), 2, 1, frame.height - 4) end
        edit:rebuildEntityTexture()
    end

    local function drawCheck()
        local frame = frames[2]
        fill(checkbox, gray, 0, 0, frame.width, frame.height)
        fill(checkbox, black, 0, 2, 13, 13)
        fill(checkbox, white, 1, 3, 11, 11)
        if view.strict then text(checkbox, black, "X", 2, 0) end
        text(checkbox, black, "Strict Play", 19, 0)
        checkbox:rebuildEntityTexture()
    end

    local function drawLevel()
        fill(level, black, 0, 0, levelFrame.width, levelFrame.height)
        fill(level, white, 1, 1, levelFrame.width - 2, levelFrame.height - 2)
        text(level, black, "Difficulty: " .. Difficulty.byKey[view.difficulty].name, 5, 3)
        level:rebuildEntityTexture()
    end
    function view.cycleDifficulty()
        view.difficulty = Difficulty.nextKey(view.difficulty)
        drawLevel()
    end

    function view.setMessage(value)
        view.message = value
        fill(notice, gray, 0, 0, view.width - 16, 14)
        if value then text(notice, Color(153, 0, 0, 255), value, 0, 0)
        elseif Controller and Controller.active then text(notice, black, "Y suggests a name.", 0, 0) end
        notice:rebuildEntityTexture()
    end

    local function replace(first, last, value)
        if view.selected then first, last = 1, #view.name end
        if #view.name - (last - first + 1) + #value > PilotSave.nameLimit then
            view.setMessage("Use up to 31 characters.")
            return
        end
        view.name = view.name:sub(1, first - 1) .. value .. view.name:sub(last + 1)
        view.selected, cursor = false, first - 1 + #value
        view.setMessage(nil)
        drawEdit()
    end

    function view.key(event)
        if event:hasType(Event.Type.KeyTyped) then
            local char = event.character
            if char >= 32 and char <= 126 then
                replace(cursor + 1, cursor, string.char(char))
            elseif char >= 128 then
                view.setMessage("Use printable ASCII characters.")
            end
        elseif event:hasType(Event.Type.KeyDown) or event:hasType(Event.Type.KeyRepeat) then
            local key = event.key
            if key == Key.Enter then view.action = "ok"
            elseif key == Key.Escape then view.action = "cancel"
            elseif key == Key.A and event:hasType(Event.Type.HasControlModifier) then
                view.selected = true
                drawEdit()
            elseif key == Key.Backspace then
                if view.selected or cursor > 0 then replace(cursor, cursor, "") end
            elseif key == Key.Delete then
                if view.selected or cursor < #view.name then replace(cursor + 1, cursor + 1, "") end
            elseif key == Key.Left or key == Key.Right or key == Key.Home or key == Key.End then
                if key == Key.Home or (key == Key.Left and view.selected) then cursor = 0
                elseif key == Key.End or (key == Key.Right and view.selected) then cursor = #view.name
                elseif key == Key.Left then cursor = math.max(0, cursor - 1)
                else cursor = math.min(#view.name, cursor + 1) end
                view.selected = false
                drawEdit()
            end
        end
    end

    -- WP6.7: a pad has no letters, so its Y button steps through these names.
    function view.suggestName()
        local names, index = NewPilotDialog.suggestions, 0
        for i, name in ipairs(names) do if name == view.name then index = i end end
        view.name = names[index % #names + 1]
        view.selected, cursor = true, #view.name
        view.setMessage(nil)
        drawEdit()
    end
    if Controller then Controller.nameView = view end

    checkboxEntity:onMouseRelease(function(event)
        if ClassicDialog.inside(event, checkboxEntity) then view.strict = not view.strict; drawCheck() end
    end)
    levelEntity:onMouseRelease(function(event)
        if ClassicDialog.inside(event, levelEntity) then view.cycleDifficulty() end
    end)
    editEntity:onMouseRelease(function(event)
        if ClassicDialog.inside(event, editEntity) then view.selected, cursor = false, #view.name; drawEdit() end
    end)
    ClassicDialog.textButton(view.layer, frames[1], "OK", font, function() view.action = "ok" end)
    ClassicDialog.textButton(view.layer, frames[6], "Cancel", font, function() view.action = "cancel" end)
    drawEdit()
    drawCheck()
    drawLevel()
    view.setMessage(message)
    return view
end

NewPilotDialog.suggestions = { "Captain Vega", "Captain Orion", "Captain Lyra", "Captain Rigel", "Captain Corvus",
    "Captain Altair", "Captain Carina", "Captain Draco", "Captain Mira", "Captain Perseus" }

-- The original's alert when a new pilot's name is taken: "A pilot file by that name already exists. Is it
-- okay to replace it with this new pilot?" with Cancel and OK (the default). view.action is "ok" or "cancel".
NewPilotDialog.replaceText = "A pilot file by that name already exists. Is it okay to replace it with this new pilot?"

function NewPilotDialog.confirmReplace(width, height, message)
    local w, h = 440, 130
    local panel = Canvas(Size(w, h))
    fill(panel, black, 0, 0, w, h)
    fill(panel, white, 1, 1, w - 2, h - 2)
    local font = ClassicDialog.font(13)
    panel.font = font
    panel.penColor = black
    panel:layoutTextInBounds(message or NewPilotDialog.replaceText, Size(w - 28, 70))
    panel:drawText(Point(14, 14))
    panel:rebuildEntityTexture()
    local view = {}
    view.layer = ClassicDialog.position(SceneEntity(panel), math.floor((width - w) / 2), math.floor((height - h) / 2))
    ClassicDialog.textButton(view.layer, { x = w - 190, y = h - 36, width = 80, height = 22 }, "Cancel", font,
        function() view.action = "cancel" end)
    ClassicDialog.textButton(view.layer, { x = w - 94, y = h - 36, width = 80, height = 22 }, "OK", font,
        function() view.action = "ok" end)
    function view.key(event)
        if not event:hasType(Event.Type.KeyDown) then return end
        if event.key == Key.Escape then view.action = "cancel" elseif event.key == Key.Enter then view.action = "ok" end
    end
    return view
end
