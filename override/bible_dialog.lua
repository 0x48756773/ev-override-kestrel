-- The optional reference uses the classic dialog controls and a searchable catalogue.
BibleDialog = {}

local width, height, pageSize = 698, 436, 13
local ink = Color(244, 244, 244, 255)
local muted = Color(177, 192, 188, 255)
local green = Color(116, 235, 174, 255)
local background = Color(15, 23, 24, 255)
local edge = Color(86, 102, 100, 255)

local function centre(view, screenWidth, screenHeight)
    ClassicDialog.position(view.layer, (screenWidth - width) / 2, (screenHeight - height) / 2)
end
BibleDialog.place = centre

local function label(canvas, value, x, y, maxWidth)
    if maxWidth then
        canvas:layoutTextInBounds(value, Size(maxWidth, 56))
        canvas:drawText(Point(x, y))
    else
        ItemGrid.textAt(canvas, value, x, y)
    end
end

local function draw(view)
    local canvas = view.canvas
    canvas.penColor = edge
    canvas:fillRect(Rect(0, 0, width, height))
    canvas.penColor = background
    canvas:fillRect(Rect(1, 1, width - 2, height - 2))
    canvas.penColor = ink
    canvas.font = view.title
    label(canvas, "Override Bible", 16, 10)
    canvas.font = view.font
    canvas.penColor = edge
    canvas:drawRect(Rect(16, 45, 667, 29))
    canvas.penColor = green
    local query = view.query
    while canvas:layoutText(query).width > 570 do query = query:gsub("^[%z\1-\127\194-\244][\128-\191]*", "", 1) end
    label(canvas, "Search  " .. query .. "_", 24, 51)
    canvas.penColor = edge
    canvas:drawRect(Rect(16, 112, 248, 270))
    canvas:drawRect(Rect(274, 112, 409, 270))

    local first = (view.page - 1) * pageSize + 1
    for index = first, math.min(#view.results, first + pageSize - 1) do
        local entry = view.results[index]
        local y = 115 + (index - first) * 20
        if index == view.selected then
            canvas.penColor = Color(37, 65, 54, 255)
            canvas:fillRect(Rect(19, y, 242, 20))
        end
        canvas.penColor = index == view.selected and green or ink
        local caption = entry.shortName
        if canvas:layoutText(caption).width > 174 then
            repeat
                caption = caption:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
            until canvas:layoutText(caption .. "...").width <= 174
            caption = caption .. "..."
        end
        label(canvas, caption, 25, y + 1)
        canvas.penColor = muted
        ItemGrid.textAt(canvas, entry.kind, 253, y + 2, "right")
    end

    local entry = view.results[view.selected]
    if entry then
        canvas.font = view.title
        canvas.penColor = ink
        label(canvas, entry.name, 290, 126, 372)
        canvas.font = view.font
        local y = 177
        for _, line in ipairs(BibleRules.lines(entry, view.catalog, view.pilot, view.filter)) do
            local size = canvas:layoutTextInBounds(line, Size(372, 56))
            canvas:drawText(Point(290, y))
            y = y + math.max(22, math.ceil(size.height) + 5)
        end
    else
        canvas.penColor = muted
        label(canvas, "No matching entries.", 25, 124)
    end

    canvas.penColor = muted
    label(canvas, ("%d entries   Page %d of %d"):format(#view.results, view.page, view.pages), 17, 396)
    canvas.penColor = view.filter and green or muted
    label(canvas, view.filter and "ON" or "OFF", 548, 85)
    for _, tab in ipairs(view.tabs) do tab.button.alpha = tab.kind == view.kind and 0.6 or 1 end
    view.previous.alpha = view.page > 1 and 1 or 0.4
    view.next.alpha = view.page < view.pages and 1 or 0.4
    canvas:rebuildEntityTexture()
end

local function refresh(view)
    view.results = BibleRules.search(view.catalog, view.pilot, view.query, view.kind, view.filter, view.showPort)
    view.pages = math.max(1, math.ceil(#view.results / pageSize))
    view.page, view.selected = 1, 1
    draw(view)
end

local function selectRow(view, index)
    if #view.results == 0 then return end
    view.selected = math.min(#view.results, math.max(1, index))
    view.page = math.floor((view.selected - 1) / pageSize) + 1
    draw(view)
end

local function typed(code)
    if code >= 32 and code <= 126 then return string.char(code) end
    if code >= 160 and code <= 2047 then return string.char(192 + math.floor(code / 64), 128 + code % 64) end
    if code >= 2048 and code < 65536 and (code < 55296 or code > 57343) then
        return string.char(224 + math.floor(code / 4096), 128 + math.floor(code / 64) % 64, 128 + code % 64)
    end
end

function BibleDialog.open(catalog, pilot, screenWidth, screenHeight)
    local view = { catalog = catalog, pilot = pilot, filter = true, query = "", tabs = {} }
    local canvas = Canvas(Size(width, height))
    view.canvas, view.layer = canvas, SceneEntity(canvas)
    view.showPort = OutfitRules.portOutfitsOn()
    view.title, view.font = ClassicDialog.font(18), ClassicDialog.font(13)
    centre(view, screenWidth, screenHeight)

    local function button(text, x, y, w, action)
        return ClassicDialog.textButton(view.layer, { x = x, y = y, width = w, height = 23 }, text, view.font, action)
    end
    for i, caption in ipairs({ "All", "Ships", "Outfits", "Weapons" }) do
        local kind = BibleRules.kinds[i - 1]
        view.tabs[i] = { kind = kind, button = button(caption, 16 + (i - 1) * 79, 80, 75, function()
            view.kind = kind
            refresh(view)
        end) }
    end
    view.spoilers = button("Hide unseen storyline items", 330, 80, 207, function()
        view.filter = not view.filter
        refresh(view)
    end)
    view.previous = button("Previous", 272, 392, 80, function() selectRow(view, (view.page - 2) * pageSize + 1) end)
    view.next = button("Next", 360, 392, 80, function() selectRow(view, view.page * pageSize + 1) end)
    view.done = button("Done", 594, 392, 89, function() view.action = "done" end)

    view.layer:onMouseRelease(function(event)
        local point = event.location
        if point.x >= 19 and point.x < 261 and point.y >= 115 and point.y < 375 then
            local index = (view.page - 1) * pageSize + math.floor((point.y - 115) / 20) + 1
            if view.results[index] then selectRow(view, index) end
        end
    end)
    if Controller then
        Controller.hint(view.layer, function()
            local rows = {}
            for row = 1, math.min(pageSize, #view.results - (view.page - 1) * pageSize) do
                rows[row] = { x = 19, y = 115 + (row - 1) * 20, width = 242, height = 20 }
            end
            return rows
        end)
    end

    function view.key(event)
        if event:hasType(Event.Type.KeyTyped) then
            local character = typed(event.character)
            if character and #view.query + #character <= 120 then
                view.query = view.query .. character
                refresh(view)
            end
        elseif event:hasType(Event.Type.KeyDown) then
            local key = event.key
            if key == Key.Escape then view.action = "done"
            elseif key == Key.Backspace then
                view.query = view.query:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
                refresh(view)
            elseif key == Key.Up then selectRow(view, view.selected - 1)
            elseif key == Key.Down then selectRow(view, view.selected + 1)
            elseif key == Key.PageUp and view.page > 1 then selectRow(view, (view.page - 2) * pageSize + 1)
            elseif key == Key.PageDown and view.page < view.pages then selectRow(view, view.page * pageSize + 1)
            end
        end
    end
    refresh(view)
    return view
end
