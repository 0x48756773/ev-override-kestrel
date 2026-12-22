-- The icon grid shared by the outfitter (DITL 1002 item 5) and the shipyard (DITL 1004 item 5). Both items
-- are 333×271: exactly 4 columns of 83 and 6 rows of 45, plus a closing line. Icons are the 32×32 tiles
-- of a sheet PICT (6100 for outfits, 5100 for ships), 8 per row, indexed by ID − 128.
ItemGrid = {
    columns = 4, rows = 6, cellWidth = 83, cellHeight = 45, iconSize = 32,
    -- Two releases on one cell within this many seconds open it (about the classic Mac default).
    doubleClickSeconds = 0.5,
}

local white, navy, green = Color(244, 244, 244, 255), Color(28, 36, 112, 255), Color(0, 210, 0, 255)

local function textAt(canvas, text, x, y, align)
    local size = canvas:layoutText(text)
    if align == "right" then x = x - math.ceil(size.width)
    elseif align == "center" then x = x - math.floor(size.width / 2) end
    canvas:drawText(Point(x, y))
    return size
end
ItemGrid.textAt = textAt

-- layer: the dialog's entity; frame: the grid item; onSelect(id, double): a click on an item's cell.
-- clock returns seconds for double-click timing.
function ItemGrid.new(layer, frame, sheetId, onSelect, clock)
    local grid = { frame = frame, scroll = 0, list = {} }
    layer:onMouseRelease(function(event)
        local id = ItemGrid.idAt(grid, event.location)
        if not id then return end
        local now = clock and clock() or 0
        local double = grid.lastClick and grid.lastClick.id == id and now - grid.lastClick.time <= ItemGrid.doubleClickSeconds
        grid.lastClick = not double and { id = id, time = now } or nil
        onSelect(id, double)
    end)
    if Controller then
        Controller.hint(layer, function()
            local frames = {}
            for _, entry in ipairs(grid.list) do
                local cell = ItemGrid.cellFrame(grid, entry.id)
                if cell.visible then frames[#frames + 1] = cell end
            end
            return frames
        end)
    end
    grid.sheet = Legacy.Macintosh.Picture(Resource.Descriptor.typedIdentified("PICT", sheetId))
    grid.sheet:layoutSprites(Size(ItemGrid.iconSize, ItemGrid.iconSize))
    grid.icons = {}
    for slot = 1, ItemGrid.columns * ItemGrid.rows do
        local column, row = (slot - 1) % ItemGrid.columns, math.floor((slot - 1) / ItemGrid.columns)
        local icon = SceneEntity(grid.sheet)
        icon:configureAnimation(grid.sheet.spriteCount)
        icon.size = Size(ItemGrid.iconSize, ItemGrid.iconSize)
        ClassicDialog.attach(layer, icon, frame.x + column * ItemGrid.cellWidth + 26, frame.y + row * ItemGrid.cellHeight + 3)
        icon.hidden = true
        grid.icons[slot] = icon
    end
    return grid
end

function ItemGrid.idAt(grid, point)
    local frame = grid.frame
    if point.x < frame.x or point.y < frame.y then return end
    local column = math.floor((point.x - frame.x) / ItemGrid.cellWidth)
    local row = math.floor((point.y - frame.y) / ItemGrid.cellHeight)
    if column >= ItemGrid.columns or row >= ItemGrid.rows then return end
    local entry = grid.list[(grid.scroll + row) * ItemGrid.columns + column + 1]
    return entry and entry.id
end

-- The cell of an item, in dialog coordinates, and whether it is scrolled into view.
function ItemGrid.cellFrame(grid, id)
    for index, entry in ipairs(grid.list) do
        if entry.id == id then
            local row = math.floor((index - 1) / ItemGrid.columns)
            return {
                x = grid.frame.x + (index - 1) % ItemGrid.columns * ItemGrid.cellWidth,
                y = grid.frame.y + (row - grid.scroll) * ItemGrid.cellHeight,
                width = ItemGrid.cellWidth, height = ItemGrid.cellHeight,
                visible = row >= grid.scroll and row < grid.scroll + ItemGrid.rows,
            }
        end
    end
end

function ItemGrid.maximumScroll(grid)
    return math.max(0, math.ceil(#grid.list / ItemGrid.columns) - ItemGrid.rows)
end

function ItemGrid.scrollBy(grid, rows)
    grid.scroll = math.max(0, math.min(ItemGrid.maximumScroll(grid), grid.scroll + rows))
end

-- Draws cell lines, icons, short names (shrinking through fonts to fit), the count from countOf(id) at
-- the top right, and a green frame on the selected item.
function ItemGrid.draw(grid, canvas, selected, fonts, countOf, onDisplay)
    local frame = grid.frame
    canvas.penColor = navy
    for column = 0, ItemGrid.columns do
        canvas:fillRect(Rect(frame.x + column * ItemGrid.cellWidth, frame.y, 1, ItemGrid.rows * ItemGrid.cellHeight + 1))
    end
    for row = 0, ItemGrid.rows do
        canvas:fillRect(Rect(frame.x, frame.y + row * ItemGrid.cellHeight, ItemGrid.columns * ItemGrid.cellWidth + 1, 1))
    end
    for slot, icon in ipairs(grid.icons) do
        local entry = grid.list[grid.scroll * ItemGrid.columns + slot]
        local index = entry and entry.id - 128
        icon.hidden = not index or index < 0 or index >= grid.sheet.spriteCount
        if not icon.hidden then icon.currentFrame = index end
        if entry then
            if onDisplay then onDisplay(entry.id) end
            local column, row = (slot - 1) % ItemGrid.columns, math.floor((slot - 1) / ItemGrid.columns)
            local x, y = frame.x + column * ItemGrid.cellWidth, frame.y + row * ItemGrid.cellHeight
            canvas.penColor = white
            local name = entry.shortName
            for _, font in ipairs(fonts) do
                canvas.font = font
                if canvas:layoutText(name).width <= ItemGrid.cellWidth - 4 then break end
            end
            canvas:setClippingRect(Rect(x + 1, y + 1, ItemGrid.cellWidth - 1, ItemGrid.cellHeight - 1))
            textAt(canvas, name, x + math.floor(ItemGrid.cellWidth / 2), y + 33, "center")
            canvas:clearClippingRect()
            canvas.font = fonts[1]
            local count = countOf and countOf(entry.id)
            if count then textAt(canvas, tostring(count), x + ItemGrid.cellWidth - 4, y + 2, "right") end
            if entry.id == selected then
                canvas.penColor = green
                canvas:drawRect(Rect(x, y, ItemGrid.cellWidth, ItemGrid.cellHeight))
            end
        end
    end
end
