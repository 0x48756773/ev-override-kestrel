-- Player Info (DLOG 1017, Documentation PICT 2059) and the UEN screen (DLOG 1014, Titles PICT 9000).
PilotDialogs = { infoItems = { done = 1, general = 2, cargo = 3, extras = 4, content = 6 } }
local black, white, grey = Color(0, 0, 0, 255), Color(244, 244, 244, 255), Color(136, 136, 136, 255)
local textAt = ItemGrid.textAt

local function picture(id)
    return Legacy.Macintosh.Picture(Resource.Descriptor.typedIdentified("PICT", id))
end

local function request(view, action)
    return function() view.actions[#view.actions + 1] = action end
end

local function addPager(view, x, y)
    local font = ClassicDialog.font(12)
    view.backFrame = { x = x, y = y, width = 72, height = 25 }
    view.nextFrame = { x = x + 77, y = y, width = 72, height = 25 }
    view.back = ClassicDialog.textButton(view.layer, view.backFrame, "Previous", font, request(view, "back"))
    view.next = ClassicDialog.textButton(view.layer, view.nextFrame, "Next", font, request(view, "next"))
end

local function setPager(view, count)
    view.pageCount = count
    view.back.alpha = count > 1 and (view.page > 1 and 1 or 0.4) or 0
    view.next.alpha = count > 1 and (view.page < count and 1 or 0.4) or 0
end

local function integer(value)
    local text = string.format("%.0f", value)
    local grouped = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (grouped:gsub("^,", ""):gsub("^%-,", "-"))
end

local function percentage(value, capacity)
    return string.format("%d%%", capacity > 0 and math.floor(100 * value / capacity) or 0)
end

local function general(context)
    local pilot, stats, legal = context.pilot, context.stats, context.legal
    local rates = FlightMotion.rates(context.ship, stats, not pilot.strict)
    local steps = DamageRules.framesPerSecond
    local _, rating = CombatRating.fromKills(pilot.kills)
    local _, status = legal:status(pilot, pilot.systemId)
    local pay = 0
    for _, escort in pairs(pilot.escorts) do
        if escort.kind == "hired" then pay = pay + escort.dailyFee end
    end
    local jumps = math.floor(pilot.fuel / Hyperspace.fuelPerJump)
    return {
        { "Pilot Name", pilot.name },
        { "Current Date", PilotCalendar.current(pilot) },
        { "System", context.system.name },
        { "Legal Status", status },
        { "Combat Rating", rating },
        { "Shield Status", percentage(pilot.shields, stats.Shield) },
        { "Fuel Status", string.format("%s (%d %s)", percentage(pilot.fuel, stats.Fuel),
            jumps, jumps == 1 and "jump" or "jumps") },
        { "Strict Play", pilot.strict and "Yes" or "No" },
        { "Escort Pay", integer(pay) .. " credits/day" },
    }, {
        { "Ship Name", pilot.shipName },
        { "Ship Class", context.ship.name },
        { "Turn Rate", string.format("%d°/sec", rates.turn * steps) },
        { "Accel Rate", string.format("%g px/s²", rates.acceleration * steps ^ 2) },
        { "Max Speed", string.format("%g px/s", rates.speed * steps) },
        { "Credits", CommodityTrade.creditsText(pilot.credits, integer) },
        { "Armor Status", percentage(pilot.armor, stats.Armor) },
        { "Legal Record", integer(legal:record(pilot, pilot.systemId)) },
        -- WP6.12: the difficulty level, in the right column's free row (the Difficulty button steps it).
        { "Difficulty", Difficulty.name(pilot) },
    }
end

local function cargo(context)
    local pilot, rows = context.pilot, {}
    for index, good in ipairs(context.trade.commodities) do
        rows[#rows + 1] = { good.name, (pilot.cargo[index] or 0) .. " t" }
    end
    local market = context.trade.special
    for _, id in ipairs(market and market.ids or {}) do
        local tons = pilot.cargo[id] or 0
        if tons > 0 then rows[#rows + 1] = { market.goods[id].name, tons .. " t" } end
    end
    rows[#rows + 1] = { "Mission Cargo", pilot.missionTons .. " t" }
    rows[#rows + 1] = { "Free Hold", CommodityTrade.freeHold(pilot, context.stats.Holds) .. " t" }
    for _, view in ipairs(context.missions:active(pilot)) do
        local tons = context.missions:carriedTons(pilot.tracker.instances[view.instanceId])
        if tons > 0 then rows[#rows + 1] = { view.name, tons .. " t", view } end
    end
    return rows
end

local function extras(context)
    local rows, ids = {}, {}
    for id in pairs(context.pilot.outfits) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local outfit = context.catalog.outfits[id]
        rows[#rows + 1] = { outfit.name, tostring(OutfitRules.shownCount(outfit, context.pilot.outfits[id]) or "") }
    end
    return rows
end

local function fitText(view, value, x, y, width)
    local canvas = view.canvas
    local size = canvas:layoutText(value)
    if size.width > width then
        canvas.font = view.smallFont
        canvas:layoutText(value)
    end
    canvas:drawText(Point(x, y))
    canvas.font = view.font
end

function PilotDialogs.drawInfo(view)
    local canvas = view.canvas
    canvas.penColor = black
    canvas:fillRect(Rect(0, 0, view.width, view.height))
    canvas.penColor = grey
    canvas:drawRect(Rect(0, 0, view.width - 1, view.height - 1))
    canvas.penColor = white
    canvas.font = view.font
    for tab, entity in pairs(view.selectedTabs) do entity.hidden = tab ~= view.tab end
    -- The Difficulty button shares its place with the pager, which the General tab never shows.
    if view.difficulty then view.difficulty.alpha = view.tab == "general" and 1 or 0 end
    local frame = view.itemFrames[PilotDialogs.infoItems.content]
    local rows = view.rows[view.tab]
    if view.tab == "general" then
        for offset, group in ipairs({ rows, view.shipRows }) do
            local x = frame.x + 5 + (offset - 1) * 198
            for row, item in ipairs(group) do
                local y = frame.y + 3 + (row - 1) * 16
                textAt(canvas, item[1] .. ":", x, y)
                fitText(view, item[2], x + 76, y, offset == 1 and 118 or 84)
            end
        end
        setPager(view, 1)
    else
        local pageSize = 9
        local first = (view.page - 1) * pageSize + 1
        setPager(view, math.max(1, math.ceil(#rows / pageSize)))
        for row = first, math.min(#rows, first + pageSize - 1) do
            local y = frame.y + 3 + (row - first) * 16
            fitText(view, rows[row][1], frame.x + 5, y, frame.width - 80)
            textAt(canvas, rows[row][2], frame.x + frame.width - 7, y, "right")
            if rows[row][3] then
                view.context.missions:report(view.context.pilot, "text", rows[row][3], "name", nil, rows[row][1])
            end
        end
        if #rows == 0 then textAt(canvas, "No installed outfits.", frame.x + 5, frame.y + 3) end
        -- WP6.24: the statistics page has no tab of its own (S shows it), so it names itself.
        if view.tab == "stats" then
            textAt(canvas, "Pilot statistics (S)", view.doneFrame.x - 8, view.doneFrame.y + 6, "right")
        end
    end
    canvas:rebuildEntityTexture()
end

-- WP6.24: Player Info's statistics page (S): the totals, then kills and disables by government.
function PilotDialogs.statRows(context)
    local rows = {}
    for _, line in ipairs(PilotStats.lines(context.pilot, context.pilot.days)) do rows[#rows + 1] = line end
    for _, row in ipairs(PilotStats.byGovernment(context.pilot, function(id)
        local government = context.legal.governments[id]
        return government and government.name
    end)) do
        rows[#rows + 1] = { row.name .. ": destroyed / disabled",
                            PilotStats.grouped(row.kills) .. " / " .. PilotStats.grouped(row.disables) }
    end
    return rows
end

function PilotDialogs.openInfo(context)
    local view = ClassicDialog.layout(1017, context.width, context.height)
    view.context = context
    view.actions, view.tab, view.page, view.selectedTabs = {}, "general", 1, {}
    view.font, view.smallFont = ClassicDialog.font(10), ClassicDialog.font(8)
    view.canvas = Canvas(Size(view.width, view.height))
    view.layer = ClassicDialog.position(SceneEntity(view.canvas), view.left, view.top)
    local items = PilotDialogs.infoItems
    for _, tab in ipairs({ { "general", 7038 }, { "cargo", 7044 }, { "extras", 7046 } }) do
        local frame = view.itemFrames[items[tab[1]]]
        local entity = ClassicDialog.pictureButton(view.layer, frame, tab[2], tab[2] + 1, request(view, tab[1]))
        view.selectedTabs[tab[1]] = ClassicDialog.attach(entity, SceneEntity(picture(tab[2] + 1)), 0, 0)
    end
    view.doneFrame = view.itemFrames[items.done]
    ClassicDialog.pictureButton(view.layer, view.doneFrame, 7012, 7013, request(view, "done"))
    addPager(view, 5, view.doneFrame.y)
    if context.openBible then
        view.bible = ClassicDialog.textButton(view.layer,
            { x = view.doneFrame.x - 140, y = view.doneFrame.y, width = 124, height = 25 },
            "Override Bible", view.font, context.openBible)
    end
    -- WP6.12: a button that steps the pilot's difficulty level; the change applies at once and saves with the pilot.
    function view.cycleDifficulty()
        Difficulty.set(context.pilot, Difficulty.nextKey(context.pilot.difficulty))
        view.rows.general, view.shipRows = general(context)
        PilotDialogs.drawInfo(view)
    end
    view.difficulty = ClassicDialog.textButton(view.layer,
        { x = view.doneFrame.x - 280, y = view.doneFrame.y, width = 124, height = 25 },
        "Difficulty", view.font, view.cycleDifficulty)
    local pilotRows, shipRows = general(context)
    view.rows, view.shipRows = { general = pilotRows, cargo = cargo(context), extras = extras(context),
                                 stats = PilotDialogs.statRows(context) }, shipRows
    PilotDialogs.drawInfo(view)
    return view
end

local function drawNews(view)
    local canvas = view.canvas
    canvas.penColor = black
    canvas:fillRect(Rect(0, 0, 276, 65))
    canvas.penColor = white
    canvas.font = view.font
    view.story = view.pages[view.page]
    canvas:layoutTextInBounds(view.story.text, Size(276, 65))
    canvas:drawText(Point(0, 0))
    canvas:rebuildEntityTexture()
    setPager(view, #view.pages)
end

function PilotDialogs.openNews(width, height, pages)
    local view = ClassicDialog.layout(1014, width, height)
    view.actions, view.pages, view.page = {}, pages, 1
    view.font = ClassicDialog.font(12)
    view.layer = ClassicDialog.position(SceneEntity(picture(9000)), view.left, view.top)
    view.canvas = Canvas(Size(276, 65))
    ClassicDialog.attach(view.layer, SceneEntity(view.canvas), 12, 128)
    view.doneFrame = { x = 209, y = 195, width = 78, height = 25 }
    ClassicDialog.pictureButton(view.layer, view.doneFrame, 7012, 7013, request(view, "done"))
    addPager(view, 12, view.doneFrame.y)
    drawNews(view)
    return view
end

function PilotDialogs.update(view, close)
    local actions = view.actions
    view.actions = {}
    if close then return true end
    for _, action in ipairs(actions) do
        if action == "done" then return true end
        if action == "back" then
            view.page = math.max(1, view.page - 1)
        elseif action == "next" then
            view.page = math.min(view.pageCount, view.page + 1)
        elseif action == "stats" and view.rows then
            -- S toggles the statistics page; its numbers are taken fresh each time it opens.
            if view.tab == "stats" then
                view.tab = "general"
            else
                view.rows.stats, view.tab = PilotDialogs.statRows(view.context), "stats"
            end
            view.page = 1
        elseif view.rows then
            view.tab, view.page = action, 1
        end
        if view.rows then PilotDialogs.drawInfo(view) else drawNews(view) end
    end
end
