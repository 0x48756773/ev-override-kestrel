CaptureDialog = {}

local black = Color(0, 0, 0, 255)
local grey = Color(221, 221, 221, 255)
local white = Color(255, 255, 255, 255)
local blue = Color(51, 92, 143, 255)

local function fill(canvas, color, x, y, width, height)
    canvas.penColor = color
    canvas:fillRect(Rect(x, y, width, height))
end

function CaptureDialog.choose(width, height, choose)
    local view = ClassicDialog.layout(1018, width, height)
    view.kind = "assignment"
    local canvas = Canvas(Size(view.width, view.height))
    canvas.font = ClassicDialog.font(10)
    fill(canvas, grey, 0, 0, view.width, view.height)
    fill(canvas, black, 1, 1, view.width - 2, view.height - 2)
    canvas.penColor = white
    local frame, line = view.itemFrames[3], ""
    local message = "Do you want to use this ship as an escort to yours, or would you rather trade places "
        .. "with its captain and use it as your own?"
    local y = frame.y
    for word in message:gmatch("%S+") do
        local nextLine = line == "" and word or line .. " " .. word
        if canvas:layoutText(nextLine).width > frame.width then
            ItemGrid.textAt(canvas, line, frame.x, y)
            y, line = y + 12, word
        else
            line = nextLine
        end
    end
    ItemGrid.textAt(canvas, line, frame.x, y)
    canvas:rebuildEntityTexture()
    view.layer = ClassicDialog.position(SceneEntity(canvas), view.left, view.top)
    ClassicDialog.pictureButton(view.layer, view.itemFrames[1], 7114, 7115, function() choose(1) end)
    ClassicDialog.pictureButton(view.layer, view.itemFrames[2], 7112, 7113, function() choose(2) end)
    function view.key(event)
        if event:hasType(Event.Type.KeyTyped) then
            local char = event.character
            if char == 77 or char == 109 then choose(1) -- M/m
            elseif char == 69 or char == 101 then choose(2) end -- E/e
        end
    end
    return view
end

-- prompt: the text above the name, wrapped to its item. New Pilot passes the christen prompt (WP3.6b).
function CaptureDialog.rename(width, height, className, beep, prompt)
    local view = ClassicDialog.layout(3001, width, height)
    view.kind = "rename"
    local panel = Canvas(Size(view.width, view.height))
    view.font = ClassicDialog.font(13)
    panel.font = view.font
    fill(panel, black, 0, 0, view.width, view.height)
    fill(panel, grey, 1, 1, view.width - 2, view.height - 2)
    local promptFrame = view.itemFrames[3]
    panel.penColor = black
    panel:layoutTextInBounds(prompt or "Now rename this captured ship:", Size(promptFrame.width, promptFrame.height))
    panel:drawText(Point(promptFrame.x, promptFrame.y))
    panel:rebuildEntityTexture()
    view.layer = ClassicDialog.position(SceneEntity(panel), view.left, view.top)
    local icon = Legacy.Macintosh.Picture(Resource.Descriptor.typedIdentified("PICT", 130))
    local iconFrame = view.itemFrames[4]
    ClassicDialog.attach(view.layer, SceneEntity(icon), iconFrame.x, iconFrame.y)
    local frame = view.itemFrames[5]
    local canvas = Canvas(Size(frame.width, frame.height))
    canvas.font = view.font
    local edit = ClassicDialog.attach(view.layer, SceneEntity(canvas), frame.x, frame.y)
    view.name = className
    local cursor, selected = #view.name, true

    local function draw()
        fill(canvas, black, 0, 0, frame.width, frame.height)
        fill(canvas, white, 1, 1, frame.width - 2, frame.height - 2)
        local start, finish = 1, #view.name
        while start <= cursor and canvas:layoutText(view.name:sub(start, cursor)).width > frame.width - 8 do
            start = start + 1
        end
        while finish > cursor and canvas:layoutText(view.name:sub(start, finish)).width > frame.width - 8 do
            finish = finish - 1
        end
        local prefix = canvas:layoutText(view.name:sub(start, cursor)).width
        local visible = view.name:sub(start, finish)
        if selected and visible ~= "" then
            fill(canvas, blue, 2, 1, canvas:layoutText(visible).width + 3, frame.height - 2)
        end
        canvas.penColor = selected and white or black
        if visible ~= "" then ItemGrid.textAt(canvas, visible, 3, 0) end
        if not selected then fill(canvas, black, 3 + math.floor(prefix), 2, 1, frame.height - 4) end
        canvas:rebuildEntityTexture()
    end

    local function replace(first, last, value)
        if selected then first, last = 1, #view.name end
        local name = view.name:sub(1, first - 1) .. value .. view.name:sub(last + 1)
        if #name > PilotSave.shipNameLimit and #name >= #view.name then
            beep:play()
            return
        end
        view.name, cursor, selected = name, first - 1 + #value, false
        draw()
    end

    local function accept()
        if PilotSave.validShipName(view.name) then
            view.action = "ok"
        else
            beep:play()
            selected = true
            draw()
        end
    end

    function view.key(event)
        if event:hasType(Event.Type.KeyTyped) then
            local char = event.character
            if char >= 32 and char <= 126 then replace(cursor + 1, cursor, string.char(char))
            elseif char >= 128 then beep:play() end
        elseif event:hasType(Event.Type.KeyDown) or event:hasType(Event.Type.KeyRepeat) then
            local key = event.key
            if key == Key.Enter then accept()
            elseif key == Key.Escape then view.action = "cancel"
            elseif key == Key.A and event:hasType(Event.Type.HasControlModifier) then
                selected = true
                draw()
            elseif key == Key.Backspace then
                if selected or cursor > 0 then replace(cursor, cursor, "") end
            elseif key == Key.Delete then
                if selected or cursor < #view.name then replace(cursor + 1, cursor + 1, "") end
            elseif key == Key.Left or key == Key.Right or key == Key.Home or key == Key.End then
                if key == Key.Home or (key == Key.Left and selected) then cursor = 0
                elseif key == Key.End or (key == Key.Right and selected) then cursor = #view.name
                elseif key == Key.Left then cursor = math.max(0, cursor - 1)
                else cursor = math.min(#view.name, cursor + 1) end
                selected = false
                draw()
            end
        end
    end
    edit:onMouseRelease(function(event)
        if ClassicDialog.inside(event, edit) then
            selected, cursor = false, #view.name
            draw()
        end
    end)
    ClassicDialog.textButton(view.layer, view.itemFrames[1], "OK", view.font, accept)
    ClassicDialog.textButton(view.layer, view.itemFrames[6], "Cancel", view.font, function() view.action = "cancel" end)
    draw()
    return view
end
