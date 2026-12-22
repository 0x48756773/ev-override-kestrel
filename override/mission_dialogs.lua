-- The mission dialogs. Item roles follow the DITL positions and the manual's screenshots: Mission Select (DLOG and
-- DITL 1006, Documentation PICT 2064), Mission Info (1012, PICT 2065) and the text dialog (3003, PICT 2071). The
-- bar (1013) and the single mission offer (1016) have no screenshot; their roles are read from the DITLs.
MissionDialogs = {
    selectItems = { accept = 1, list = 2, scroll = 3, description = 4, name = 5, leave = 7, title = 8 },
    infoItems = { done = 1, list = 2, title = 3, brief = 4, abort = 5 },
    -- PowerPC 0x10009EAC dispatches Gamble on item 2 and News on item 3.
    barItems = { leave = 1, gamble = 2, news = 3, escort = 5, text = 7 },
    offerItems = { yes = 1, no = 2, text = 3, okay = 6 },
    textItems = { okay = 1, text = 3 },
    rowHeight = 14,
}

local white, grey, green, navy = Color(244, 244, 244, 255), Color(136, 136, 136, 255), Color(0, 210, 0, 255),
    Color(28, 36, 112, 255)
local textAt = ItemGrid.textAt

local function open(id, width, height, fitText, item, heading)
    local view = ClassicDialog.layout(id, width, height)
    view.actions = {}
    view.font = ClassicDialog.font(10)
    view.largeFont = ClassicDialog.font(15)
    view.chrome = Canvas(Size(view.width, view.height))
    if fitText then
        local frame = view.itemFrames[item]
        local headingHeight = 0
        if heading then
            view.chrome.font = view.largeFont
            headingHeight = math.ceil(view.chrome:layoutTextInBounds(heading, Size(frame.width, 9999)).height) + 2
        end
        view.chrome.font = view.font
        local measured = view.chrome:layoutTextInBounds(fitText, Size(frame.width, 9999))
        local growth = math.max(0, math.min(height - view.height - headingHeight - 24,
            math.ceil(measured.height - frame.height)))
        if growth > 0 or heading then
            local previousBottom = frame.y + frame.height
            frame.height = frame.height + growth
            if heading then view.heading = { x = frame.x, y = frame.y, width = frame.width, height = headingHeight } end
            frame.y = frame.y + headingHeight
            for index, child in pairs(view.itemFrames) do
                if index ~= item and child.y >= previousBottom then child.y = child.y + growth + headingHeight end
            end
            view.height = view.height + growth + headingHeight
            view.top = math.floor((height - view.height) / 2)
            view.chrome = Canvas(Size(view.width, view.height))
        end
    end
    view.layer = ClassicDialog.position(SceneEntity(view.chrome), view.left, view.top)
    view.request = function(action, value) view.actions[#view.actions + 1] = { action = action, value = value } end
    return view
end

local function button(view, item, normal, pressed, action)
    return ClassicDialog.pictureButton(view.layer, view.itemFrames[item], normal, pressed, function() view.request(action) end)
end

local function inside(point, frame)
    return point.x >= frame.x and point.y >= frame.y and point.x < frame.x + frame.width and point.y < frame.y + frame.height
end

local function clear(view)
    local canvas = view.chrome
    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(0, 0, view.width, view.height))
    canvas.penColor = grey
    canvas:drawRect(Rect(0, 0, view.width - 1, view.height - 1))
    canvas.font = view.font
    canvas.penColor = white
end

local function paragraph(canvas, text, frame)
    canvas:layoutTextInBounds(text, Size(frame.width, frame.height))
    canvas:drawText(Point(frame.x, frame.y))
end

-- Keep the original computer and info frames and page any paragraph taller than its item.
local function missionParagraph(view, text, frame)
    local canvas = view.chrome
    local function measure(value) return canvas:layoutTextInBounds(value, Size(frame.width, 9999)).height end
    if view.pageText ~= text then
        view.pageText, view.pages, view.page = text, { text }, 1
        if measure(text) > frame.height then
            local pages, remaining = {}, text
            while remaining ~= "" do
                local ends = {}
                for ending in remaining:gmatch("%s()") do ends[#ends + 1] = ending - 1 end
                ends[#ends + 1] = #remaining
                local low, high, last = 1, #ends, 1
                while low <= high do
                    local mid = math.floor((low + high) / 2)
                    if measure(remaining:sub(1, ends[mid])) <= frame.height - 15 then
                        last, low = mid, mid + 1
                    else high = mid - 1 end
                end
                pages[#pages + 1] = remaining:sub(1, ends[last])
                remaining = remaining:sub(ends[last] + 1)
            end
            view.pages = pages
        end
    end
    view.pageFrame = #view.pages > 1 and frame or nil
    local body = view.pages[view.page]
    view.paragraphHeight = measure(body)
    paragraph(canvas, body, frame)
    if view.pageFrame then
        textAt(canvas, ("Next page (%d/%d)"):format(view.page, #view.pages), frame.x, frame.y + frame.height - 13)
    end
end

local function nextPage(view)
    view.page = view.page % #view.pages + 1
end

local function report(view, event, mission, field, id, text)
    if view.rules and view.pilot then view.rules:report(view.pilot, event, mission, field, id, text) end
end

-- MARK: - Lists

-- A list of names in a list item, with an optional scroll bar item. Clicks select a row; the top and bottom halves
-- of the scroll bar move a page.
local function makeList(view, listItem, scrollItem)
    local list = { frame = view.itemFrames[listItem], scrollFrame = scrollItem and view.itemFrames[scrollItem],
                   scroll = 0, names = {} }
    list.visible = math.floor(list.frame.height / MissionDialogs.rowHeight)
    view.layer:onMouseRelease(function(event)
        local point = event.location
        if view.pageFrame and inside(point, view.pageFrame) then
            view.request("page")
        elseif inside(point, list.frame) then
            local row = list.scroll + math.floor((point.y - list.frame.y) / MissionDialogs.rowHeight) + 1
            if list.names[row] then view.request("select", row) end
        elseif list.scrollFrame and inside(point, list.scrollFrame) then
            view.request("scroll", point.y < list.scrollFrame.y + list.scrollFrame.height / 2 and -1 or 1)
        end
    end)
    if Controller then
        Controller.hint(view.layer, function()
            local frames, frame, bar = { view.pageFrame }, list.frame, list.scrollFrame
            for row = 1, math.min(list.visible, #list.names - list.scroll) do
                frames[#frames + 1] = { x = frame.x, y = frame.y + (row - 1) * MissionDialogs.rowHeight,
                    width = frame.width, height = MissionDialogs.rowHeight }
            end
            if bar and #list.names > list.visible then
                local half = bar.height / 2
                frames[#frames + 1] = { x = bar.x, y = bar.y, width = bar.width, height = half }
                frames[#frames + 1] = { x = bar.x, y = bar.y + half, width = bar.width, height = half }
            end
            return frames
        end)
    end
    return list
end

function MissionDialogs.scrollList(list, pages)
    local most = math.max(0, #list.names - list.visible)
    list.scroll = math.max(0, math.min(most, list.scroll + pages * list.visible))
end

-- Keeps the selected row in view.
local function reveal(list, selected)
    if not selected then return end
    if selected <= list.scroll then list.scroll = selected - 1 end
    if selected > list.scroll + list.visible then list.scroll = selected - list.visible end
end

function MissionDialogs.rowFrame(list, row)
    local index = row - list.scroll - 1
    if index < 0 or index >= list.visible then return nil end
    local frame = list.frame
    return { x = frame.x, y = frame.y + index * MissionDialogs.rowHeight, width = frame.width, height = MissionDialogs.rowHeight }
end

local function drawList(canvas, list, selected)
    local frame = list.frame
    canvas.penColor = grey
    canvas:drawRect(Rect(frame.x - 1, frame.y - 1, frame.width + 2, frame.height + 2))
    for row = list.scroll + 1, math.min(#list.names, list.scroll + list.visible) do
        local cell = MissionDialogs.rowFrame(list, row)
        if row == selected then
            canvas.penColor = navy
            canvas:fillRect(Rect(cell.x, cell.y, cell.width, cell.height))
        end
        canvas.penColor = row == selected and green or white
        local name = list.names[row]
        -- Long names are cut to the column.
        while #name > 1 and canvas:layoutText(name).width > cell.width - 6 do name = name:sub(1, -2) end
        canvas:drawText(Point(cell.x + 3, cell.y))
    end
    local bar = list.scrollFrame
    if bar then
        canvas.penColor = grey
        canvas:drawRect(Rect(bar.x, bar.y - 1, bar.width, bar.height + 2))
        local most = math.max(0, #list.names - list.visible)
        if most > 0 then
            local thumb = math.max(16, math.floor(bar.height * list.visible / #list.names))
            local y = bar.y + math.floor((bar.height - thumb) * list.scroll / most)
            canvas:fillRect(Rect(bar.x + 2, y, bar.width - 4, thumb))
        end
    end
    canvas.penColor = white
end

-- MARK: - Mission Select (DLOG 1006)

-- options: offers (MissionRules offers), date (the text in the corner), width, height
function MissionDialogs.openSelect(options)
    local view = open(1006, options.width, options.height)
    local items = MissionDialogs.selectItems
    view.offers, view.date = options.offers, options.date
    view.rules, view.pilot, view.presented = options.rules, options.pilot, {}
    view.accept = button(view, items.accept, 7050, 7051, "accept")
    view.leave = button(view, items.leave, 7008, 7009, "leave")
    view.list = makeList(view, items.list, items.scroll)
    view.selected = #view.offers > 0 and 1 or nil
    MissionDialogs.refreshSelect(view)
    return view
end

function MissionDialogs.refreshSelect(view)
    local items, frames, canvas = MissionDialogs.selectItems, view.itemFrames, view.chrome
    view.list.names = {}
    for index, offer in ipairs(view.offers) do view.list.names[index] = offer.name end
    if view.selected and not view.offers[view.selected] then view.selected = #view.offers > 0 and #view.offers or nil end
    reveal(view.list, view.selected)
    view.accept.alpha = view.selected and 1 or 0.4
    clear(view)
    local title = frames[items.title]
    textAt(canvas, #view.offers > 0 and "The following missions are available here:" or "No missions are available here.",
        title.x, title.y)
    drawList(canvas, view.list, view.selected)
    for row = view.list.scroll + 1, math.min(#view.offers, view.list.scroll + view.list.visible) do
        local listed = view.offers[row]
        if not view.presented[listed] then
            report(view, "offer", listed, "computer")
            view.presented[listed] = true
        end
        report(view, "text", listed, "name", nil, listed.name)
    end
    local offer = view.selected and view.offers[view.selected]
    if offer then
        canvas.font = view.largeFont
        paragraph(canvas, offer.name, frames[items.name])
        canvas.font = view.font
        missionParagraph(view, offer.description, frames[items.description])
        report(view, "text", offer, "description", offer.descriptionId, offer.description)
    else
        view.pageFrame = nil
    end
    if view.message then
        local description = frames[items.description]
        paragraph(canvas, view.message, { x = description.x, y = description.y + description.height + 1,
            width = frames[items.accept].x - description.x + 120, height = 14 })
    end
    -- The screenshot shows the date at the bottom left.
    if view.date then textAt(canvas, view.date, frames[items.list].x, view.height - 22) end
    canvas:rebuildEntityTexture()
end

-- accept(offer) returns true, or nil and a refusal. Returns true when the dialog closes.
function MissionDialogs.updateSelect(view, accept)
    local actions = view.actions
    view.actions = {}
    local changed = false
    for _, request in ipairs(actions) do
        local action = request.action
        if action == "leave" then return true end
        if action == "select" then
            view.selected, view.message = request.value, nil
        elseif action == "scroll" then
            MissionDialogs.scrollList(view.list, request.value)
        elseif action == "page" then
            nextPage(view)
        elseif action == "accept" and view.selected then
            local accepted, refusal = accept(view.offers[view.selected])
            if accepted then
                table.remove(view.offers, view.selected)
                view.message = nil
            else
                view.message = refusal
            end
        end
        changed = true
    end
    if changed then MissionDialogs.refreshSelect(view) end
end

-- MARK: - Mission Info (DLOG 1012)

-- options: rules (MissionRules), pilot, date, width, height
function MissionDialogs.openInfo(options)
    local view = open(1012, options.width, options.height)
    local items = MissionDialogs.infoItems
    view.rules, view.pilot, view.date = options.rules, options.pilot, options.date
    -- WP6.24: J shows the selected mission's journal in place of its brief; M opens the map at its flag.
    view.journalContext, view.journal = options.journal, false
    view.done = button(view, items.done, 7010, 7011, "done")
    view.abort = button(view, items.abort, 7092, 7093, "abort")
    view.list = makeList(view, items.list)
    view.selected = 1
    MissionDialogs.refreshInfo(view)
    return view
end

function MissionDialogs.refreshInfo(view)
    local items, frames, canvas = MissionDialogs.infoItems, view.itemFrames, view.chrome
    view.missions = view.rules:active(view.pilot)
    view.list.names = {}
    for index, mission in ipairs(view.missions) do view.list.names[index] = mission.name end
    if not view.missions[view.selected or 1] then view.selected = #view.missions > 0 and #view.missions or nil end
    if not view.selected and #view.missions > 0 then view.selected = 1 end
    reveal(view.list, view.selected)
    view.abort.alpha = view.selected and 1 or 0.4
    clear(view)
    local title = frames[items.title]
    textAt(canvas, #view.missions > 0 and "Currently active missions:" or "You have no active missions.", title.x, title.y)
    drawList(canvas, view.list, view.selected)
    for row = view.list.scroll + 1, math.min(#view.missions, view.list.scroll + view.list.visible) do
        local listed = view.missions[row]
        report(view, "text", listed, "name", nil, listed.name)
    end
    local mission = view.selected and view.missions[view.selected]
    view.journalEntry = nil
    if mission and view.journal and view.journalContext then
        local instance = view.pilot.tracker.instances[mission.instanceId]
        view.journalEntry = MissionJournal.entry(view.journalContext, mission, instance)
        view.briefText = table.concat(view.journalEntry.lines, "\n")
        missionParagraph(view, view.briefText, frames[items.brief])
    elseif mission then
        local brief, id = view.rules:missionText(mission, "QuickBrief", view.pilot)
        view.briefText = brief or mission.name
        missionParagraph(view, view.briefText, frames[items.brief])
        report(view, "text", mission, id and "QuickBrief" or "name", id, view.briefText)
    else
        view.briefText = nil
        view.pageFrame = nil
    end
    -- The screenshot shows the date at the top right.
    if view.date then textAt(canvas, view.date, view.width - 8, title.y, "right") end
    canvas:rebuildEntityTexture()
end

-- abort(instanceId) aborts the mission. Returns true when the dialog closes.
function MissionDialogs.updateInfo(view, abort)
    local actions = view.actions
    view.actions = {}
    local changed = false
    for _, request in ipairs(actions) do
        local action = request.action
        if action == "done" then return true end
        if action == "select" then
            view.selected = request.value
        elseif action == "scroll" then
            MissionDialogs.scrollList(view.list, request.value)
        elseif action == "page" then
            nextPage(view)
        elseif action == "abort" and view.selected and view.missions[view.selected] then
            abort(view.missions[view.selected].instanceId)
        elseif action == "journal" then
            view.journal = not view.journal
        elseif action == "map" and view.selected and view.missions[view.selected] and view.journalContext then
            local mission = view.missions[view.selected]
            local entry = MissionJournal.entry(view.journalContext, mission, view.pilot.tracker.instances[mission.instanceId])
            if entry.flagSystem then return "map", entry.flagSystem end
        end
        changed = true
    end
    if changed then MissionDialogs.refreshInfo(view) end
end

-- MARK: - Bar (DLOG 1013)

-- options: object (the stellar), width, height
function MissionDialogs.openBar(options)
    local view = open(1013, options.width, options.height)
    local items = MissionDialogs.barItems
    view.leave = button(view, items.leave, 7008, 7009, "leave")
    view.news = button(view, items.news, 7096, 7097, "news")
    view.gamble = button(view, items.gamble, 7094, 7095, "gamble")
    view.escort = button(view, items.escort, 7100, 7101, "escort")
    view.escort.alpha = options.hireAvailable and 1 or 0.4
    -- Port choice: no resource holds bar text, so the text names the bar.
    view.text = "You are in the spaceport bar on " .. options.object.name .. "."
    clear(view)
    paragraph(view.chrome, view.text, view.itemFrames[items.text])
    view.chrome:rebuildEntityTexture()
    return view
end

function MissionDialogs.updateBar(view)
    local actions = view.actions
    view.actions = {}
    for _, request in ipairs(actions) do
        if request.action == "leave" or request.action == "news" or request.action == "gamble"
            or request.action == "escort" then return request.action end
    end
end

-- MARK: - Texts and offers (DLOG 3003 and 1016)

-- A text with Okay (DLOG 3003), or a bar offer (DLOG 1016) with Yes and No, or Okay when it can't be refused.
-- options: text, offer (true for DLOG 1016), refusable, width, height
function MissionDialogs.openText(options)
    local id = options.offer and 1016 or 3003
    local items = options.offer and MissionDialogs.offerItems or MissionDialogs.textItems
    local view = open(id, options.width, options.height, options.text, items.text, options.name)
    view.text, view.isOffer, view.name = options.text, options.offer, options.name
    if options.offer then
        if options.refusable then
            view.yes = button(view, items.yes, 7108, 7109, "yes")
            view.no = button(view, items.no, 7110, 7111, "no")
        else
            view.okay = button(view, items.okay, 7054, 7055, "okay")
        end
    else
        view.okay = button(view, MissionDialogs.textItems.okay, 7054, 7055, "okay")
    end
    view.redraw = function()
        clear(view)
        if view.heading then
            view.chrome.font = view.largeFont
            paragraph(view.chrome, view.name, view.heading)
            view.chrome.font = view.font
        end
        missionParagraph(view, view.text, view.itemFrames[items.text])
        view.chrome:rebuildEntityTexture()
    end
    view.layer:onMouseRelease(function(event)
        if view.pageFrame and inside(event.location, view.pageFrame) then view.request("page") end
    end)
    if Controller then Controller.hint(view.layer, function() return { view.pageFrame } end) end
    view.redraw()
    return view
end

-- Returns the button pressed ("okay", "yes" or "no"), or nil.
function MissionDialogs.updateText(view, keys)
    local actions = view.actions
    view.actions = {}
    for _, request in ipairs(actions) do
        if request.action == "page" then nextPage(view); view.redraw()
        else return request.action end
    end
    -- Return presses the default button.
    if keys and keys.enter then return view.okay and "okay" or "yes" end
end
