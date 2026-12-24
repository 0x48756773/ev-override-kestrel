-- The outfitter (DLOG and DITL 1002). Item roles follow the DITL positions and the manual's "Upgrades"
-- screenshot (Documentation PICT 2067): a grid of icons with short names on the left, the description,
-- price and picture of the selected item on the right, and Buy, Sell and Leave along the bottom.
-- Item 3 (29×21, beside the scroll buttons) has no known role and stays empty. Items 2, 12 and 13 lie
-- outside the dialog.
Outfitter = {
    items = { leave = 1, sell = 4, grid = 5, description = 6, buy = 7, picture = 8, info = 9, up = 10, down = 11 },
    iconSheet = 6100,
}

local items = Outfitter.items
local white = Color(244, 244, 244, 255)

local function resource(kind, id)
    return Resource.Descriptor.typedIdentified(kind, id)
end

-- Override Bible, oütf: 100×100 pictures at PICT 6000 + index, with indexes 100–127 at 6300–6327 because
-- PICT 6100 is the icon sheet. Descriptions are dësc 3000 + index.
function Outfitter.pictureId(outfitId)
    local index = outfitId - 128
    return index < 100 and 6000 + index or 6200 + index
end

function Outfitter.description(outfitId)
    if OutfitRules.portDescriptions[outfitId] then return OutfitRules.portDescriptions[outfitId] end
    local reader = Resource.Reader(resource("dësc", 3000 + outfitId - 128))
    if not reader.isValid then return "" end
    return (reader:readCStr():gsub("\r\n", "\n"):gsub("\r", "\n"))
end

local function grouped(value)
    local text = tostring(math.floor(value))
    local sign, digits = text:match("^(%-?)(%d+)$")
    digits = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return sign .. digits
end
Outfitter.grouped = grouped

local textAt = ItemGrid.textAt

-- WP6.20 (port addition): what buying one more of the selected outfit changes on the pilot's ship, under the
-- description. Green is better, red is worse. It stops at the bottom of the description's item.
local better, worse = Color(110, 220, 110, 255), Color(240, 110, 110, 255)

function Outfitter.drawEffect(view, canvas, outfit, frame, y)
    local effect = ShopRules.outfitEffect(view.rules, outfit, view.pilot, view.ship)
    view.effect = effect
    if #effect == 0 then return end
    local limit = frame.y + frame.height
    canvas.penColor = white
    if y + 13 > limit then return end
    textAt(canvas, "One more changes:", frame.x, y)
    y = y + 13
    for _, entry in ipairs(effect) do
        if y + 13 > limit then break end
        canvas.penColor = white
        textAt(canvas, entry.label, frame.x, y)
        textAt(canvas, grouped(entry.now) .. " > " .. grouped(entry.new), frame.x + 84, y)
        canvas.penColor = entry.better > 0 and better or entry.better < 0 and worse or white
        textAt(canvas, "(" .. ShopRules.signed(entry.change) .. ")", frame.x + frame.width, y, "right")
        y = y + 13
    end
    canvas.penColor = white
end

-- options: rules, pilot, ship, object, galaxy, legal, width, height, everything (debug: offer every outfit)
function Outfitter.open(options)
    local view = ClassicDialog.layout(1002, options.width, options.height)
    -- options.width and height are the window's; view.width and height stay the dialog's.
    for key, value in pairs(options) do
        if key ~= "width" and key ~= "height" then view[key] = value end
    end
    view.actions, view.scroll, view.visit = {}, 0, {}
    view.font = ClassicDialog.font(10)
    view.smallFonts = { ClassicDialog.font(10), ClassicDialog.font(9), ClassicDialog.font(8) }
    view.chrome = Canvas(Size(view.width, view.height))
    view.layer = ClassicDialog.position(SceneEntity(view.chrome), view.left, view.top)
    view.request = function(action, value) view.actions[#view.actions + 1] = { action = action, value = value } end

    local frames = view.itemFrames
    view.grid = ItemGrid.new(view.layer, frames[items.grid], Outfitter.iconSheet, function(id) view.request("select", id) end)
    local function button(item, normal, pressed, action)
        return ClassicDialog.pictureButton(view.layer, frames[item], normal, pressed, function() view.request(action) end)
    end
    view.buy = button(items.buy, 7002, 7003, "buy")
    view.sell = button(items.sell, 7004, 7005, "sell")
    view.leave = button(items.leave, 7000, 7001, "leave")
    view.up = button(items.up, 7028, 7029, "up")
    view.down = button(items.down, 7030, 7031, "down")

    view.list = view.rules:offered(view.object, view.pilot.tracker.state, view.everything)
    view.grid.list = view.list
    view.selected = view.list[1] and view.list[1].id
    Outfitter.refresh(view)
    return view
end

function Outfitter.context(view)
    return { object = view.object, galaxy = view.galaxy, legal = view.legal, everything = view.everything,
        visit = view.visit }
end

-- The visible cell of an outfit, in dialog coordinates.
function Outfitter.cellFrame(view, outfitId)
    return ItemGrid.cellFrame(view.grid, outfitId)
end

function Outfitter.refresh(view, saveNotice)
    local frames, canvas = view.itemFrames, view.chrome
    local grid = frames[items.grid]
    local rules, pilot, ship = view.rules, view.pilot, view.ship
    view.scroll = view.grid.scroll
    local context = Outfitter.context(view)
    local selected = view.selected and rules.outfits[view.selected]
    view.stats = OutfitRules.shipStats(rules, ship, pilot.outfits)
    view.buyRefusal, view.sellRefusal = "Nothing selected.", "Nothing selected."
    if selected then
        view.buyRefusal = rules:refusal("buy", selected, pilot, ship, context)
        view.sellRefusal = rules:refusal("sell", selected, pilot, ship, context)
    end
    view.buy.alpha = view.buyRefusal and 0.4 or 1
    view.sell.alpha = view.sellRefusal and 0.4 or 1
    view.up.alpha = view.scroll > 0 and 1 or 0.4
    view.down.alpha = view.scroll < ItemGrid.maximumScroll(view.grid) and 1 or 0.4

    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(0, 0, view.width, view.height))
    canvas.penColor = Color(136, 136, 136, 255)
    canvas:drawRect(Rect(0, 0, view.width - 1, view.height - 1))

    -- The grid: cell lines, names, owned counts and the selection frame.
    ItemGrid.draw(view.grid, canvas, view.selected, view.smallFonts, function(id)
        return OutfitRules.shownCount(rules.outfits[id], pilot.outfits[id])
    end, view.onDisplay)

    canvas.font = view.font
    canvas.penColor = white
    view.messageText = nil
    if selected then
        local description = frames[items.description]
        local text = Outfitter.description(selected.id)
        if text ~= "" then
            local size = canvas:layoutTextInBounds(text, Size(description.width, description.height))
            canvas:drawText(Point(description.x, description.y))
            Outfitter.drawEffect(view, canvas, selected, description, description.y + math.ceil(size.height) + 6)
        end
        local pictureId = Outfitter.pictureId(selected.id)
        if resource("PICT", pictureId):valid() then
            local picture = frames[items.picture]
            canvas:drawMacintoshPicture(Legacy.Macintosh.Picture(resource("PICT", pictureId)),
                Rect(picture.x, picture.y, picture.width, picture.height))
        end
        local info = frames[items.info]
        local rows = {
            { "Item Price:", grouped(selected.fields.Cost) .. " cr" },
            { "You Have:", CommodityTrade.creditsText(pilot.credits, grouped) .. " cr" },
            { "Item Mass:", grouped(selected.fields.Mass) .. " tons" },
            { "Available:", grouped(view.stats.freeMass) .. " tons" },
        }
        for row, pair in ipairs(rows) do
            local y = info.y + (row - 1) * 13
            textAt(canvas, pair[1], info.x, y)
            textAt(canvas, pair[2], info.x + 62, y)
        end
        -- The screenshot shows why the selected item can't be bought below the figures.
        view.messageText = view.message or view.buyRefusal
        if view.messageText then
            canvas:layoutTextInBounds(view.messageText, Size(info.width, 30))
            canvas:drawText(Point(info.x, info.y + 62))
        end
    end
    -- WP6.20: Alt-click buys or sells the most.
    canvas.penColor = Color(150, 150, 150, 255)
    canvas:layoutTextInBounds("Alt-click Buy or Sell: the most possible", Size(frames[items.description].width, 16))
    canvas:drawText(Point(frames[items.description].x, frames[items.buy].y - 16))
    canvas.penColor = white
    if saveNotice then textAt(canvas, saveNotice, grid.x, grid.y + grid.height + 2) end
    canvas:rebuildEntityTexture()
end

-- input: { shift = bool, control = bool } for the click multiples. onChange saves the pilot after a
-- purchase or sale and returns a notice for failed saves. Returns true when Leave was pressed.
function Outfitter.update(view, input, onChange, notice)
    local actions = view.actions
    view.actions = {}
    for _, request in ipairs(actions) do
        local action = request.action
        if action == "leave" then return true end
        if action == "select" and view.rules.outfits[request.value] then
            view.selected, view.message = request.value, nil
        elseif action == "up" then
            ItemGrid.scrollBy(view.grid, -1)
        elseif action == "down" then
            ItemGrid.scrollBy(view.grid, 1)
        elseif (action == "buy" or action == "sell") and view.selected then
            local moved, refusal
            if input and input.alt and not request.value then
                -- WP6.20: Alt-click buys or sells as many as the rules allow.
                moved, refusal = ShopRules.outfitMax(view.rules, action, view.selected, view.pilot, view.ship,
                    Outfitter.context(view))
                view.message = moved > 0 and ((action == "buy" and "Bought " or "Sold ") .. moved .. ". " .. (refusal or ""))
                    or refusal
            else
                local quantity = request.value or OutfitRules.clickQuantity(input and input.shift, input and input.control)
                moved, refusal = view.rules:transact(action, view.selected, view.pilot, view.ship, quantity,
                    Outfitter.context(view))
                view.message = refusal
            end
            view.lastMoved = moved
            if moved > 0 then notice = onChange() end
        end
    end
    if #actions > 0 then Outfitter.refresh(view, notice) end
end
