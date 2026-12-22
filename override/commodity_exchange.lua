CommodityExchange = { items = { leave = 1, header = 3, firstRow = 4, lastRow = 11, buy = 13, sell = 14, event = 15 } }

local items = CommodityExchange.items

local function rowItem(quote, row)
    return items.firstRow + (quote.exchangeRow or row) - 1
end

local function drawText(canvas, text, x, y, height, right)
    local size = canvas:layoutText(text)
    canvas:drawText(Point(right and x - math.ceil(size.width) or x, y + math.floor((height - size.height) / 2)))
end

function CommodityExchange.open(trade, pilot, object, capacity, width, height)
    local view = ClassicDialog.layout(1001, width, height)
    view.trade, view.pilot, view.object, view.capacity = trade, pilot, object, capacity
    view.selected, view.actions = 1, {}
    view.font = ClassicDialog.font(10)
    view.chrome = Canvas(Size(view.width, view.height))
    view.layer = ClassicDialog.position(SceneEntity(view.chrome), view.left, view.top)
    view.request = function(action, row) view.actions[#view.actions + 1] = { action = action, row = row } end

    local frames = view.itemFrames
    -- The list ends at item 11, leaving two slots beyond the six standard goods.
    -- The last slot in the manual is used for jünk (WP5.5).
    view.listBottom = frames[items.lastRow].y + frames[items.lastRow].height
    view.layer:onMouseRelease(function(event)
        local point = event.location
        for row = #view.rows, 1, -1 do
            local frame = frames[rowItem(view.rows[row], row)]
            if point.x >= frame.x and point.x < frame.x + frame.width
               and point.y >= frame.y and point.y < frame.y + frame.height then
                view.request("select", row)
                return
            end
        end
    end)
    if Controller then
        Controller.hint(view.layer, function()
            local rows = {}
            for row, quote in ipairs(view.rows) do rows[row] = frames[rowItem(quote, row)] end
            return rows
        end)
    end

    local function button(item, normal, pressed, action)
        return ClassicDialog.pictureButton(view.layer, frames[item], normal, pressed, function() view.request(action) end)
    end
    view.buy = button(items.buy, 7002, 7003, "buy")
    view.sell = button(items.sell, 7004, 7005, "sell")
    button(items.leave, 7000, 7001, "leave")
    CommodityExchange.refresh(view)
    return view
end

function CommodityExchange.refresh(view, saveNotice)
    local frames, canvas = view.itemFrames, view.chrome
    local header, event = frames[items.header], frames[items.event]
    local x = header.x
    view.rows = view.trade:quotes(view.object, view.pilot)
    if MapIntel and MapIntel.observePrices(view.pilot, view.object.id, view.rows, view.trade.commodities) then
        view.mapIntelChanged = true
    end
    local selected = view.rows[view.selected]
    view.buy.alpha = CommodityTrade.quantity("buy", selected, view.pilot, view.capacity) > 0 and 1 or 0.4
    view.sell.alpha = CommodityTrade.quantity("sell", selected, view.pilot, view.capacity) > 0 and 1 or 0.4

    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(0, 0, view.width, view.height))
    canvas.penColor = Color(136, 136, 136, 255)
    canvas:drawRect(Rect(0, 0, view.width - 1, view.height - 1))

    canvas.font = view.font
    local text, border = Color(244, 244, 244, 255), Color(83, 83, 83, 255)
    canvas.penColor = text
    drawText(canvas, "Commodity:", x + 5, header.y, header.height)
    drawText(canvas, "In Hold:", x + 77, header.y, header.height)
    drawText(canvas, "Price:", x + 126, header.y, header.height)
    local message
    for row, quote in ipairs(view.rows) do
        local index = rowItem(quote, row)
        local frame = frames[index]
        local nextRow = index < items.lastRow and frames[index + 1].y or view.listBottom
        local height = nextRow - frame.y
        if row == view.selected then
            canvas.penColor = Color(0, 100, 0, 255)
            canvas:fillRect(Rect(frame.x + 1, frame.y, frame.width - 2, height))
        end
        canvas.penColor = text
        local goods = view.trade.commodities[quote.commodity] or view.trade.special.goods[quote.commodity]
        drawText(canvas, goods.name, x + 5, frame.y, height)
        local held = view.pilot.cargo[quote.commodity]
        if held then drawText(canvas, tostring(held), x + 100, frame.y, height, true) end
        drawText(canvas, quote.status, x + 126, frame.y, height)
        drawText(canvas, tostring(quote.price), x + 190, frame.y, height, true)
        message = message or quote.message
    end
    canvas.penColor = border
    canvas:drawRect(Rect(x, header.y, header.width - 1, view.listBottom - header.y - 1))
    local divider = frames[items.firstRow].y - 1
    canvas:drawLine(Point(x, divider), Point(x + header.width - 1, divider), 1)

    -- WP6.20: Alt-click buys or sells the most.
    canvas.penColor = Color(150, 150, 150, 255)
    canvas:layoutTextInBounds("Alt-click Buy or Sell: the most possible", Size(header.width, 16))
    canvas:drawText(Point(x + 1, view.listBottom + 4))
    view.eventMessage = (selected and selected.message) or message
    canvas.penColor = text
    if view.eventMessage then
        canvas:layoutTextInBounds(view.eventMessage, Size(event.width - 2, event.height))
        canvas:drawText(Point(event.x + 1, event.y))
    end
    if saveNotice then drawText(canvas, saveNotice, x + 1, event.y - 20, 16) end
    canvas:rebuildEntityTexture()
end

-- input.alt (WP6.20): Alt-click buys or sells as many as the hold, the credits and the credit ceiling allow.
function CommodityExchange.update(view, savePilot, notice, input)
    local actions = view.actions
    view.actions = {}
    for _, request in ipairs(actions) do
        local action = request.action
        if action == "leave" then return true end
        if action == "select" and view.rows[request.row] then
            view.selected = request.row
        elseif action == "buy" or action == "sell" then
            local quote = view.rows[view.selected]
            local lot = input and input.alt and math.huge or nil
            if quote and view.trade:transact(action, view.object, quote.commodity, view.pilot, view.capacity, lot) > 0 then
                notice = savePilot()
            end
        end
    end
    if #actions > 0 then CommodityExchange.refresh(view, notice) end
end
