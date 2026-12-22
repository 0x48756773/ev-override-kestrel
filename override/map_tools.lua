-- The optional panel is only attached when the player presses F6 in the map.
MapTools = {}
local modes = {
    { key = "search", label = "Search" }, { key = "outfit", label = "Outfits" },
    { key = "ship", label = "Ships" }, { key = "price", label = "Sell goods" },
}
local hints = {
    search = "Enter a charted system or port",
    outfit = "Search observed outfits", ship = "Search observed ships", price = "Search observed commodities",
}
local width, height, rowHeight, visibleRows = 284, 203, 18, 4
local bg, border = { 16, 27, 34 }, { 84, 123, 137 }
local bright, subdued, selected = { 237, 245, 248 }, { 160, 192, 203 }, { 38, 70, 83 }

local function ink(rgb) return Color(rgb[1], rgb[2], rgb[3], 255) end

local function matches(view, tools)
    if tools.mode == "search" then
        if tools.query ~= "" then return MapIntel.search(view.galaxy, view.known, view.intel, tools.query) end
        local result = {}
        local system = view.galaxy.systems[view.selectedId]
        if system and view.known[system.id] == "explored" then
            for _, port in ipairs(system.objects) do
                if view.intel and view.intel[port.id] then
                    result[#result + 1] = { label = port.name, portId = port.id, systemId = system.id }
                end
            end
        end
        return result
    end
    local records = view.items[tools.mode] or view.items.commodity
    local result, seen = {}, {}
    for port, intel in pairs(view.intel or {}) do
        local object = view.galaxy.objects[port]
        if object and view.known[object.fields.System] == "explored" then
            for id in pairs(intel[tools.mode]) do
                local item = records[id] or (tools.mode == "price" and view.items.special and view.items.special[id])
                local name = item and (item.longName or item.name)
                if name and not seen[id] and MapIntel.matches(name, tools.query) then
                    result[#result + 1] = { label = name, id = id }
                    seen[id] = true
                end
            end
        end
    end
    table.sort(result, function(a, b)
        if a.label ~= b.label then return a.label < b.label end
        return a.id < b.id
    end)
    return result
end

local function refresh(view)
    local panel = view.tools
    panel.results = matches(view, panel)
    panel.selected, panel.first = 1, 1
    panel.result, panel.message = nil, nil
    panel.dirty = true
end

local function selectRow(panel, index)
    panel.selected = math.max(1, math.min(#panel.results, index))
    if panel.selected < panel.first then panel.first = panel.selected end
    if panel.selected >= panel.first + visibleRows then panel.first = panel.selected - visibleRows + 1 end
    panel.dirty = true
end

local function choose(view, index)
    local panel = view.tools
    local choice = panel.results[index]
    if not choice then return end
    selectRow(panel, index)
    local result = choice.systemId and choice
        or MapIntel.nearest(view.galaxy, view.known, view.intel, view.currentId, panel.mode, choice.id)
    panel.result = result
    panel.message = nil
    if result then
        local system = view.galaxy.systems[result.systemId]
        view.selectedId = system.id
        -- Show the place in the middle of the map's open part, below the panel, rather than under it.
        local below = (panel.y + height + view.mapRect.height) / 2 - view.mapRect.height / 2
        view.centerX = system.fields.xPos
        view.centerY = system.fields.yPos - below / StarMap.zoomLevels[view.zoom]
        view.dirty = true
    else
        panel.message = panel.mode == "price" and "No high buying price observed" or "No known seller"
    end
end

local function switch(view, index)
    local panel = view.tools
    panel.tab, panel.mode, panel.query = index, modes[index].key, ""
    refresh(view)
end

local function attach(view)
    local panel = { canvas = Canvas(Size(width, height)), tab = 1, mode = "search", query = "", open = true }
    panel.x, panel.y = view.mapRect.width - width - 5, 5
    panel.entity = ClassicDialog.attach(view.layer, SceneEntity(panel.canvas),
        view.mapRect.x + panel.x, view.mapRect.y + panel.y)
    view.tools = panel
    panel.entity:onMouseRelease(function(event)
        if not panel.open or not ClassicDialog.inside(event, panel.entity) then return end
        local p = event.location
        if p.y < 26 then
            switch(view, math.min(#modes, math.floor(p.x * #modes / width) + 1))
        elseif p.y >= 61 and p.y < 61 + visibleRows * rowHeight then
            choose(view, panel.first + math.floor((p.y - 61) / rowHeight))
        end
    end)
    if Controller then
        Controller.hint(panel.entity, function()
            local frames, tab = {}, width / #modes
            for i = 1, #modes do frames[i] = { x = (i - 1) * tab, y = 0, width = tab, height = 26 } end
            for row = 0, math.min(visibleRows, #panel.results - panel.first + 1) - 1 do
                frames[#frames + 1] = { x = 0, y = 61 + row * rowHeight, width = width, height = rowHeight }
            end
            return frames
        end)
    end
    refresh(view)
end

function MapTools.covers(view, x, y)
    local panel = view.tools
    return panel and panel.open and x >= panel.x and x < panel.x + width and y >= panel.y and y < panel.y + height
end

local function toggle(view)
    if not view.tools then
        attach(view)
    else
        local panel = view.tools
        panel.open = not panel.open
        panel.entity.hidden = not panel.open
        panel.dirty = true
    end
    view.dirty = true
end

local function typed(code)
    if code >= 32 and code <= 126 then return string.char(code) end
    if code >= 160 and code <= 2047 then return string.char(192 + math.floor(code / 64), 128 + code % 64) end
    if code >= 2048 and code < 65536 and (code < 55296 or code > 57343) then
        return string.char(224 + math.floor(code / 4096), 128 + math.floor(code / 64) % 64, 128 + code % 64)
    end
end

function MapTools.key(view, event)
    if event:hasType(Event.Type.KeyDown) and event.key == Key.F6 then
        toggle(view)
        return true
    end
    local panel = view.tools
    if not panel or not panel.open then return false end
    if event:hasType(Event.Type.KeyTyped) then
        local character = typed(event.character)
        if character and #panel.query + #character <= 48 then
            panel.query = panel.query .. character
            refresh(view)
        end
    elseif event:hasType(Event.Type.KeyDown) then
        local key = event.key
        if key == Key.Escape then
            toggle(view)
            panel.blockClose = true
        elseif key == Key.Backspace then
            panel.query = panel.query:gsub("[\0-\127\194-\244][\128-\191]*$", "")
            refresh(view)
        elseif key == Key.Tab then
            switch(view, panel.tab % #modes + 1)
        elseif key == Key.Enter then
            choose(view, panel.selected)
        elseif key == Key.Up and not event:hasType(Event.Type.HasShiftModifier) then
            selectRow(panel, panel.selected - 1)
        elseif key == Key.Down and not event:hasType(Event.Type.HasShiftModifier) then
            selectRow(panel, panel.selected + 1)
        end
    end
    return true
end

function MapTools.navigation(view, input)
    local panel, scene = view.tools, Scene.current
    if panel and panel.blockClose then
        panel.blockClose = input.close and true or nil
        input.close = nil
    end
    local editing = panel and panel.open
    if editing then
        input.close, input.cycle, input.recenter, input.zoomIn, input.zoomOut = nil, nil, nil, nil, nil
    end
    if scene and (not editing or scene:keyDown(Key.LeftShift)) then
        local function direction(key) return scene:keyDown(key) and 1 or 0 end
        local dx, dy = direction(Key.Right) - direction(Key.Left), direction(Key.Down) - direction(Key.Up)
        if dx ~= 0 or dy ~= 0 then
            view.centerX, view.centerY = MapIntel.pan(view.centerX, view.centerY, dx * 6, dy * 6,
                StarMap.zoomLevels[view.zoom])
            view.dirty = true
        end
    end
    local position = Renderer.scrollPosition or 0
    if position ~= view.wheelSeen then
        local steps
        steps, view.wheelRemainder = MapIntel.wheel(view.wheelRemainder, position - view.wheelSeen)
        view.wheelSeen = position
        if steps ~= 0 then StarMap.zoomBy(view, steps) end
    end
end

function MapTools.drawVisits(view, canvas, origin, visible)
    local marked = {}
    canvas.penColor = Color(65, 218, 185, 255)
    for id in pairs(view.intel or {}) do
        local port = view.galaxy.objects[id]
        local system = port and view.galaxy.systems[port.fields.System]
        if system and view.known[system.id] == "explored" and not marked[system.id] then
            local x, y = origin(system)
            if visible(x - 4, y + 10, 0) then canvas:fillRect(Rect(x - 4, y + 10, 4, 4)) end
            marked[system.id] = true
        end
    end
end

local function serviceSummary(view, panel)
    local result = panel.result
    if result and result.portId then
        local port = view.galaxy.objects[result.portId]
        local row = view.intel and view.intel[result.portId]
        local services = row and MapIntel.serviceNames(row) or {}
        local details = #services > 0 and table.concat(services, ", ") or (row and "No services recorded" or "Not visited")
        if result.quote then
            details = ("%d cr/t observed on day %d"):format(result.quote.price, result.quote.day)
        end
        if result.jumps and result.jumps < math.huge then
            details = (result.jumps == 1 and "1 jump" or result.jumps .. " jumps") .. ". " .. details
        end
        return port.name .. " / " .. view.galaxy.systems[result.systemId].name, details
    elseif panel.message then
        return panel.message, ""
    end
    local names = {}
    for id in pairs(view.intel or {}) do
        local port = view.galaxy.objects[id]
        if port and port.fields.System == view.selectedId then names[#names + 1] = port.name end
    end
    table.sort(names)
    return #names > 0 and ("Visited: " .. table.concat(names, ", ")) or "No visited ports in selected system",
        "Teal square: visited port"
end

function MapTools.update(view)
    local panel = view.tools
    if not panel or not panel.open then return end
    local selection = view.selectedId
    if not panel.dirty and panel.mapSelection == selection then return end
    if panel.mapSelection ~= selection then
        if panel.result and panel.result.systemId ~= selection then panel.result = nil end
        if panel.mode == "search" and panel.query == "" and not panel.result then refresh(view) end
    end
    panel.mapSelection, panel.dirty = selection, false
    local c = panel.canvas
    local function fill(rgb, x, y, w, h)
        c.penColor = ink(rgb)
        c:fillRect(Rect(x, y, w, h))
    end
    local function text(value, x, y, rgb)
        c.penColor = ink(rgb)
        c:layoutTextInBounds(value, Size(width - x - 5, 17))
        c:drawText(Point(x, y))
    end
    c.font = view.nameFont
    fill(border, 0, 0, width, height)
    fill(bg, 1, 1, width - 2, height - 2)
    for i, mode in ipairs(modes) do
        local x = math.floor((i - 1) * width / #modes)
        if i == panel.tab then fill(selected, x + 1, 2, 69, 22) end
        text(mode.label, x + 5, 6, i == panel.tab and bright or subdued)
    end
    fill(selected, 6, 29, width - 12, 24)
    text(panel.query ~= "" and panel.query .. "|" or hints[panel.mode], 10, 35, bright)
    for i = 0, visibleRows - 1 do
        local row = panel.results[panel.first + i]
        if row then
            local y = 61 + rowHeight * i
            if panel.first + i == panel.selected then fill(selected, 6, y, width - 12, rowHeight) end
            text(row.label, 10, y + 2, bright)
        end
    end
    local name, details = serviceSummary(view, panel)
    text(name, 8, 138, bright)
    c.penColor = ink(subdued)
    c:layoutTextInBounds(details, Size(width - 16, 32))
    c:drawText(Point(8, 156))
    text("Tab: category   Enter: locate   Esc: close", 8, 184, subdued)
    c:rebuildEntityTexture()
end

function MapTools.check(c)
    local directory = assert(os.getenv("EVO_BETTER_MAP_STATE"))
    local sequence, started = 0, nil
    local function request(phase, input, px, py)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n"):format(sequence, phase, Kestrel.scaleFactor(),
            math.floor(px or 0), math.floor(py or 0), input))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function waitFor(predicate)
        while not predicate() do coroutine.yield() end
    end
    local steps = coroutine.create(function()
        local port, commodities = c.observe()
        local data = c.pilot.mapIntel[port.id]
        assert(data and data.services > 0 and next(data.outfit) and next(data.ship) and next(data.price))
        local highName
        for id, price in pairs(data.price) do
            if price.high and commodities[id] then
                local name = commodities[id].name:lower():match("^([a-z]+)")
                if name and (not highName or name < highName) then highName = name end
            end
        end
        assert(highName, "No observed high-priced commodity at the fixture port")
        local view = assert(c.open())
        assert(not view.tools and view.zoom == StarMap.normalZoom and #view.route == 0)
        -- A drag moves the map with the pointer and selects nothing. The sender then moves the pointer with no button
        -- held, which must leave the map alone.
        local startX, startY, scale, press = view.centerX, view.centerY, StarMap.zoomLevels[view.zoom], nil
        request("drag", "drag 40 24", view.left + view.mapRect.x + view.mapRect.width / 2,
            view.top + view.mapRect.y + view.mapRect.height / 2)
        waitFor(function() press = view.press or press; return press and not view.press end)
        assert(press.dragging, "The map did not follow the drag")
        for _ = 1, 60 do coroutine.yield() end
        local movedX, movedY = (view.centerX - startX) * scale, (view.centerY - startY) * scale
        assert(math.abs(movedX + 40) <= 1 and math.abs(movedY + 24) <= 1 and #view.route == 0,
            ("A drag of 40, 24 moved the map's centre by %.2f, %.2f"):format(movedX, movedY))
        print("BETTER_MAP_DRAG_OK")
        local x = view.centerX
        request("pan", "key Right")
        waitFor(function() return view.centerX > x end)
        request("wheel", "wheel 1")
        waitFor(function() return view.zoom == StarMap.normalZoom + 1 end)
        request("tools", "key F6")
        waitFor(function() return view.tools and view.tools.open end)
        local panel = view.tools
        request("search", "type earth")
        waitFor(function() return panel.query == "earth" and #panel.results > 0 end)
        request("locate", "key Enter")
        waitFor(function() return panel.result and panel.result.portId == port.id end)
        request("outfits", "key Tab")
        waitFor(function() return panel.mode == "outfit" and #panel.results > 0 end)
        request("locate-outfit", "key Enter")
        waitFor(function() return panel.result and panel.result.portId == port.id end)
        request("ships", "key Tab")
        waitFor(function() return panel.mode == "ship" and #panel.results > 0 end)
        request("locate-ship", "key Enter")
        waitFor(function() return panel.result and panel.result.portId == port.id end)
        request("goods", "key Tab")
        waitFor(function() return panel.mode == "price" end)
        request("commodity", "type " .. highName)
        waitFor(function() return panel.query == highName and #panel.results > 0 end)
        request("locate-buyer", "key Enter")
        waitFor(function() return panel.result and panel.result.portId == port.id and panel.result.quote.high end)
        assert(#view.route == 0, "Finding a port edited the flight route")
        request("hide-tools", "key Escape")
        waitFor(function() return not panel.open end)
        assert(c.map() == view, "Closing Map Tools closed the whole map")
        request("close-map", "key Escape")
        waitFor(function() return not c.map() end)
        print("BETTER_MAP_LIVE_OK pan, wheel, search, observed stock and prices, close")
    end)
    return function(_, now)
        started = started or now
        assert(now - started < 50, "Better map timed out at request " .. sequence)
        local ok, problem = coroutine.resume(steps)
        if not ok then error(debug.traceback(steps, tostring(problem))) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
