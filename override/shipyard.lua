-- The shipyard (DLOG and DITL 1004) and the detailed ship info (DLOG and DITL 1005). Item roles follow the
-- DITL positions and the manual's shipyard screenshot (Documentation PICT 2070): the ship grid on the left,
-- the description, prices and picture of the selected ship on the right, Info at the bottom left, and Buy
-- Ship and Leave at the bottom right. Items 2, 3, 4 and 11 lie outside the dialog.
Shipyard = {
    items = { buy = 1, grid = 5, description = 6, leave = 7, picture = 8, info = 9, infoButton = 10, up = 12, down = 13 },
    infoItems = { done = 1, title = 3, text = 5 },
}

local items, infoItems = Shipyard.items, Shipyard.infoItems
local white = Color(244, 244, 244, 255)
local textAt = ItemGrid.textAt
local grouped = Outfitter.grouped

local function resource(kind, id)
    return Resource.Descriptor.typedIdentified(kind, id)
end

local function cleanText(text)
    return (text:gsub("\r\n", "\n"):gsub("\r", "\n"))
end

-- Ships without a dësc 2000+ record (the 18 never sold) show their long name instead.
function Shipyard.description(ship, hire)
    -- WP6.28: hiring shows the captain's tour, dësc 2100 + index (CODE 5 0x005053D4), where buying uses 2000.
    local reader = Resource.Reader(resource("dësc", ShipyardRules.descriptionId(ship.id) + (hire and 100 or 0)))
    if hire and not reader.isValid then reader = Resource.Reader(resource("dësc", ShipyardRules.descriptionId(ship.id))) end
    if not reader.isValid then return ship.longName, false end
    return cleanText(reader:readCStr()), true
end

-- options: rules (ShipyardRules), pilot, ship (the current shïp record), object, width, height (the
-- window's), everything (debug: offer every ship), clock (seconds, for double-clicks).
-- WP6.28: mode "hire" is the original's Hire An Escort (the same routine with A5p_4568 set, from CODE 2
-- 0x00200352): offers (the ship records for hire), terms(ship) returning price and daily fee, and
-- onHire(ship) returning the escort id or nil and a problem.
function Shipyard.open(options)
    local view = ClassicDialog.layout(1004, options.width, options.height)
    for key, value in pairs(options) do
        if key ~= "width" and key ~= "height" then view[key] = value end
    end
    view.windowWidth, view.windowHeight = options.width, options.height
    view.actions = {}
    view.font = ClassicDialog.font(10)
    view.smallFonts = { ClassicDialog.font(10), ClassicDialog.font(9), ClassicDialog.font(8) }
    view.chrome = Canvas(Size(view.width, view.height))
    view.layer = ClassicDialog.position(SceneEntity(view.chrome), view.left, view.top)
    view.request = function(action, value) view.actions[#view.actions + 1] = { action = action, value = value } end

    local frames = view.itemFrames
    view.grid = ItemGrid.new(view.layer, frames[items.grid], ShipyardRules.iconSheet, function(id, double)
        view.request("select", id)
        if double then view.request("info") end
    end, options.clock)
    local function button(item, normal, pressed, action)
        return ClassicDialog.pictureButton(view.layer, frames[item], normal, pressed, function() view.request(action) end)
    end
    -- PICT 7006–7009 are Buy Ship and Leave (121×25); 7116 and 7117 are Info (61×25), item 10.
    -- Hiring loads PICT 7072-7075, Select and Cancel, in their place (CODE 5 0x00504412).
    local hiring = options.mode == "hire"
    view.hiring = hiring
    view.buy = button(items.buy, hiring and 7072 or 7006, hiring and 7073 or 7007, "buy")
    view.leave = button(items.leave, hiring and 7074 or 7008, hiring and 7075 or 7009, "leave")
    view.up = button(items.up, 7028, 7029, "up")
    view.down = button(items.down, 7030, 7031, "down")
    view.infoButton = button(items.infoButton, 7116, 7117, "info")

    view.list = hiring and options.offers or view.rules:offered(view.object, view.pilot.tracker.state, view.everything)
    view.grid.list = view.list
    -- The original's hire screen opens with nothing selected.
    view.selected = not hiring and view.list[1] and view.list[1].id or nil
    Shipyard.refresh(view)
    return view
end

function Shipyard.context(view)
    return { object = view.object, everything = view.everything }
end

function Shipyard.cellFrame(view, shipId)
    return ItemGrid.cellFrame(view.grid, shipId)
end

-- The figures the screenshot shows for the selected ship.
function Shipyard.figures(view)
    local ship = view.selected and view.rules.ships[view.selected]
    if not ship then return end
    if view.hiring then
        local price, fee = view.terms(ship)
        return { price = price, fee = fee, credits = view.pilot.credits }
    end
    local tradeIn = view.rules:tradeIn(view.pilot, view.ship)
    return { cost = ship.fields.Cost, tradeIn = tradeIn, price = ship.fields.Cost - tradeIn, credits = view.pilot.credits }
end

function Shipyard.refresh(view, saveNotice)
    local frames, canvas = view.itemFrames, view.chrome
    local rules, pilot = view.rules, view.pilot
    local ship = view.selected and rules.ships[view.selected]
    view.refusal = "Nothing selected."
    if ship and view.hiring then
        -- Port choice: the original hides Select (as Buy Ship) when the pilot can't pay; the wording is the port's.
        view.refusal = pilot.credits < view.terms(ship) and "You can't afford this escort!" or nil
    elseif ship then
        view.refusal = rules:refusal(ship, pilot, view.ship, Shipyard.context(view))
    end
    -- The screenshot, where the pilot can't afford the Scoutship, has no Buy Ship button.
    view.buy.hidden = view.refusal ~= nil
    view.buy.alpha = view.refusal and 0.4 or 1
    view.up.alpha = view.grid.scroll > 0 and 1 or 0.4
    view.down.alpha = view.grid.scroll < ItemGrid.maximumScroll(view.grid) and 1 or 0.4
    view.infoButton.alpha = ship and 1 or 0.4

    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(0, 0, view.width, view.height))
    canvas.penColor = Color(136, 136, 136, 255)
    canvas:drawRect(Rect(0, 0, view.width - 1, view.height - 1))
    ItemGrid.draw(view.grid, canvas, view.selected, view.smallFonts, nil, view.onDisplay)

    canvas.font = view.font
    canvas.penColor = white
    view.messageText, view.figures = nil, Shipyard.figures(view)
    if ship then
        local description = frames[items.description]
        canvas:layoutTextInBounds((Shipyard.description(ship, view.hiring)), Size(description.width, description.height))
        canvas:drawText(Point(description.x, description.y))
        local pictureId = ShipyardRules.pictureId(ship.id)
        local picture = frames[items.picture]
        SpriteIndex.drawPicture(canvas, pictureId, Rect(picture.x, picture.y, picture.width, picture.height))
        local info, figures = frames[items.info], view.figures
        -- Port choice: a trade-in worth more than the new ship shows what the pilot receives.
        local final = figures.price >= 0 and { "Final Price:", grouped(figures.price) .. " cr" }
            or { "You Receive:", grouped(-figures.price) .. " cr" }
        -- Hiring shows "Hiring Price:" (from DATA 0, beside the shipyard's labels) and "You Have:".
        local rows = view.hiring and {
            { 0, "Hiring Price:", grouped(figures.price) .. " cr" },
            { 19, "You Have:", CommodityTrade.creditsText(figures.credits, grouped) .. " cr" },
        } or {
            { 0, "Ship Price:", grouped(figures.cost) .. " cr" },
            { 13, "Trade-In:", grouped(figures.tradeIn) .. " cr" },
            { 32, final[1], final[2] },
            { 51, "You Have:", CommodityTrade.creditsText(figures.credits, grouped) .. " cr" },
        }
        for _, row in ipairs(rows) do
            textAt(canvas, row[2], info.x, info.y + row[1])
            textAt(canvas, row[3], info.x + 66, info.y + row[1])
        end
        -- Port choice: the reason the ship can't be bought sits below the figures, as in the outfitter.
        view.messageText = view.message or view.refusal
        if view.messageText then
            canvas:layoutTextInBounds(view.messageText, Size(info.width, 30))
            canvas:drawText(Point(info.x, info.y + 70))
        end
    end
    if saveNotice then textAt(canvas, saveNotice, frames[items.grid].x, frames[items.grid].y + frames[items.grid].height + 2) end
    canvas:rebuildEntityTexture()
end

-- WP6.20 (port addition): the ship info compares the ship with the pilot's own, as equipped now, and shows
-- the price after the trade-in. Green is better, red is worse. Fuel is left to the outfit screen.
local better, worse = Color(110, 220, 110, 255), Color(240, 110, 110, 255)
local skipped = { ["Fuel:"] = true }

function Shipyard.drawComparison(view, info, canvas, ship, text, y)
    local comparison = ShopRules.compareShip(view.rules, ship, view.pilot, view.ship)
    info.comparison = comparison
    local x1, x2, x3 = text.x + math.floor(text.width * 0.56), text.x + math.floor(text.width * 0.77), text.x + text.width
    canvas.penColor = white
    textAt(canvas, "Yours", x1, y, "right")
    textAt(canvas, "This", x2, y, "right")
    textAt(canvas, "Change", x3, y, "right")
    y = y + 13
    info.lines = {}
    for _, entry in ipairs(comparison.rows) do
        if not skipped[entry.label] then
            canvas.penColor = white
            textAt(canvas, entry.label, text.x, y)
            textAt(canvas, grouped(entry.now), x1, y, "right")
            textAt(canvas, grouped(entry.new), x2, y, "right")
            canvas.penColor = entry.better > 0 and better or entry.better < 0 and worse or white
            textAt(canvas, entry.change == 0 and "-" or ShopRules.signed(entry.change), x3, y, "right")
            info.lines[#info.lines + 1] = { entry.label, entry.now, entry.new, entry.change }
            y = y + 13
        end
    end
    canvas.penColor = white
    y = y + 4
    local price = comparison.price
    textAt(canvas, price < 0 and "You receive:" or "Price after trade-in:", text.x, y)
    textAt(canvas, grouped(math.abs(price)) .. " cr", x3, y, "right")
    info.lines[#info.lines + 1] = { "Price:", price }
    return y + 13
end

-- The detailed ship info. The original's labels are hard-coded and unquoted; these are the port's.
function Shipyard.infoLines(rules, ship)
    local fields = ship.fields
    local stats = OutfitRules.shipStats(rules.catalog, ship, OutfitRules.stockLoadout(rules.catalog, ship))
    return {
        { "Cargo space:", grouped(stats.Holds) .. " tons" },
        { "Free mass:", grouped(stats.freeMass) .. " tons" },
        { "Shields:", grouped(stats.Shield) },
        { "Armor:", grouped(stats.Armor) },
        { "Top speed:", grouped(stats.Speed) },
        { "Acceleration:", grouped(stats.Accel) },
        { "Turn rate:", grouped(stats.Maneuver * 30) .. "°/sec" },
        { "Fuel:", string.format("%g jumps", stats.Fuel / Hyperspace.fuelPerJump) },
        { "Guns / turrets:", string.format("%d / %d", stats.MaxGun, stats.MaxTur) },
        { "Crew:", grouped(fields.Crew) },
        { "Length:", grouped(fields.Length) .. " m" },
        { "Mass:", grouped(fields.Mass) .. " tons" },
    }
end

function Shipyard.openInfo(view)
    local ship = view.selected and view.rules.ships[view.selected]
    if not ship or view.info then return end
    local info = ClassicDialog.layout(1005, view.windowWidth, view.windowHeight)
    local canvas = Canvas(Size(info.width, info.height))
    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(0, 0, info.width, info.height))
    canvas.penColor = Color(136, 136, 136, 255)
    canvas:drawRect(Rect(0, 0, info.width - 1, info.height - 1))
    canvas.penColor = white
    local title, text = info.itemFrames[infoItems.title], info.itemFrames[infoItems.text]
    canvas.font = ClassicDialog.font(13)
    textAt(canvas, ship.shortName, title.x + math.floor(title.width / 2), title.y + 3, "center")
    canvas.font = ClassicDialog.font(10)
    local nameSize = canvas:layoutTextInBounds(ship.longName, Size(text.width, 40))
    canvas:drawText(Point(text.x, text.y))
    local y = text.y + math.ceil(nameSize.height) + 6
    info.lines = Shipyard.infoLines(view.rules, ship)
    if view.hiring then
        for _, line in ipairs(info.lines) do
            textAt(canvas, line[1], text.x, y)
            textAt(canvas, line[2], text.x + 92, y)
            y = y + 13
        end
    else
        y = Shipyard.drawComparison(view, info, canvas, ship, text, y)
    end
    info.textBottom = y
    canvas:rebuildEntityTexture()
    info.shipId = ship.id
    info.layer = ClassicDialog.attach(view.layer, SceneEntity(canvas), info.left - view.left, info.top - view.top)
    -- PICT 7010 and 7011 are Done (121×25).
    info.done = ClassicDialog.pictureButton(info.layer, info.itemFrames[infoItems.done], 7010, 7011,
        function() view.request("done") end)
    view.info = info
end

function Shipyard.closeInfo(view)
    if not view.info then return end
    local layer = view.info.layer
    layer.hidden = true
    pcall(function() view.layer:removeChildEntity(layer) end)
    view.info = nil
end

-- Buys the selected ship. shipName, when given, becomes the pilot's ship name (WP6.1d).
function Shipyard.buy(view, onPurchase, notice, shipName)
    local newShip, refusal = view.rules:purchase(view.selected, view.pilot, view.ship, Shipyard.context(view))
    view.message = refusal
    if newShip then
        if shipName then view.pilot.customShipName = shipName end
        view.ship, view.lastPurchase = newShip, newShip.id
        notice = onPurchase(newShip)
    end
    view.actions = {}
    Shipyard.refresh(view, notice)
    return notice
end

-- onPurchase(newShip) replaces the player's ship and saves; it returns a notice for failed saves.
-- view.nameShip(ship), when set, asks for the new ship's name first and later calls Shipyard.buy.
-- Returns true when Leave was pressed.
function Shipyard.update(view, onPurchase, notice)
    local actions = view.actions
    view.actions = {}
    -- The info dialog is modal: while it is open only Done counts, and the rest of the batch is dropped,
    -- because the release on Done can also reach the grid beneath it.
    if view.info then
        for _, request in ipairs(actions) do
            if request.action == "done" then
                Shipyard.closeInfo(view)
                Shipyard.refresh(view, notice)
                return
            end
        end
        return
    end
    for _, request in ipairs(actions) do
        local action = request.action
        if action == "leave" then
            return true
        elseif action == "select" and view.rules.ships[request.value] then
            view.selected, view.message = request.value, nil
        elseif action == "info" then
            Shipyard.openInfo(view)
        elseif action == "up" then
            ItemGrid.scrollBy(view.grid, -1)
        elseif action == "down" then
            ItemGrid.scrollBy(view.grid, 1)
        elseif action == "buy" and view.selected and view.hiring then
            if not view.refusal then
                local accepted, problem = view.onHire(view.rules.ships[view.selected])
                if accepted then return true end
                view.message = problem
            end
        elseif action == "buy" and view.selected and view.nameShip and not view.refusal then
            view.nameShip(view.rules.ships[view.selected])
            return
        elseif action == "buy" and view.selected then
            local newShip, refusal = view.rules:purchase(view.selected, view.pilot, view.ship, Shipyard.context(view))
            view.message = refusal
            if newShip then
                view.ship, view.lastPurchase = newShip, newShip.id
                notice = onPurchase(newShip)
            end
        end
    end
    if #actions > 0 then Shipyard.refresh(view, notice) end
end
