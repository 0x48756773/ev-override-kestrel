-- The star map, DLOG 2000. Needs Galaxy, Spaceport and OverrideLayouts.
--
-- Sources: Override Bible (sÿst, spöb, nëbu); Override manual, "Exploring" chapter; and the map screenshot
-- in the manual (Documentation PICT 2061, 441×397), which shows DLOG 2000 drawn by the original game.
-- Colours, marker shapes and frames below were measured from that screenshot. Choices the sources do not
-- settle are marked "Port choice".
StarMap = {
    dialogId = 2000,
    -- Port choice: the zoom steps. The Bible defines a "normal" zoom, where a nëbu's XSize and YSize are
    -- its size on screen. The nëbu data only fits the systems at one pixel per map unit: at that scale the
    -- North Tip belt covers 33 systems, almost all with asteroids. Its three PICTs are drawn at half,
    -- normal and double size. The manual's screenshot is zoomed in to about 1.3 pixels per unit.
    zoomLevels = { 0.25, 0.5, 1, 2, 4 },
    normalZoom = 3,
    -- Port choice: names are drawn from normal zoom inwards, where they do not overlap.
    labelZoom = 1,
    hitRadius = 7,
}

-- DITL 2000 holds only user items, so their roles come from the screenshot. Item 7 lies outside the
-- dialog and is not drawn.
StarMap.items = { done = 1, info = 2, map = 3, zoomOut = 4, zoomIn = 5, details = 6, clearRoute = 8 }

local palette = {
    background = { 0, 0, 0 },
    dialogFrame = { 136, 136, 136 },
    mapFrame = { 136, 136, 136 },
    paneFrame = { 68, 68, 68 },
    link = { 68, 68, 68 },
    route = { 0, 255, 0 }, -- CODE 6 Map, _RGBForeColor at 0x1b7a.
    unexplored = { 68, 68, 68 },
    uninhabited = { 204, 204, 204 },
    friendly = { 0, 0, 221 },
    -- QuickDraw's red; this one matches the blue's weight. The orange and green are the original's own values.
    hostile = { 221, 0, 0 },
    restricted = { 255, 102, 0 },
    dominated = { 0, 255, 0 },
    current = { 0, 153, 255 },
    selection = { 0, 255, 0 },
    name = { 255, 255, 255 },
    label = { 204, 204, 204 },
    value = { 255, 255, 255 },
}
StarMap.palette = palette

local function color(rgb, alpha)
    return Color(rgb[1], rgb[2], rgb[3], alpha or 255)
end

-- MARK: - Model

-- Override manual, "Exploring": the computer remembers the systems the ship has visited, and each explored
-- system reveals the systems its hyperspace links lead to. Those are drawn as unexplored, without names.
-- Systems hidden by their VisBit are never drawn. With revealAll every visible system counts as explored.
function StarMap.knownSystems(galaxy, explored, missionState, revealAll)
    local known = {}
    for _, id in ipairs(galaxy.systemIds) do
        if (revealAll or explored[id]) and Galaxy.isVisible(galaxy.systems[id], missionState) then
            known[id] = "explored"
        end
    end
    for _, id in ipairs(galaxy.systemIds) do
        if known[id] == "explored" then
            for _, link in ipairs(galaxy.systems[id].links) do
                local target = link.systemId
                if not known[target] and Galaxy.isVisible(galaxy.systems[target], missionState) then
                    known[target] = "unexplored"
                end
            end
        end
    end
    return known
end

-- Warp lines are known from the explored end. Each pair is listed once, lower ID first.
function StarMap.knownLinks(galaxy, known)
    local links, seen = {}, {}
    for _, id in ipairs(galaxy.systemIds) do
        if known[id] == "explored" then
            for _, link in ipairs(galaxy.systems[id].links) do
                local other = link.systemId
                if known[other] then
                    local a, b = math.min(id, other), math.max(id, other)
                    local key = a .. ":" .. b
                    if not seen[key] then
                        seen[key] = true
                        links[#links + 1] = { a, b }
                    end
                end
            end
        end
    end
    return links
end

-- Override Bible, spöb flag 0x20: the stellar is uninhabited. The manual draws uninhabited systems in light
-- grey. In the screenshot independent Dogovor is blue and independent Eltor is grey, so the colour follows
-- the stellars, not the government.
function StarMap.inhabited(system)
    for _, object in ipairs(system.objects) do
        if bit.band(object.fields.Flags, 0x20) == 0 then return true end
    end
    return false
end

-- standing(system) is LegalRules:mapStanding: "hostile", "restricted", "dominated" or nil for friendly. Without it
-- inhabited systems are friendly.
function StarMap.category(system, state, standing)
    if state ~= "explored" then return "unexplored" end
    if not StarMap.inhabited(system) then return "uninhabited" end
    return standing and standing(system) or "friendly"
end

-- The route is shared with the flight controller and the legacy map check.
function StarMap.linked(...)
    return MapRoute.linked(...)
end

-- Port choice: hazard wording. The screenshot shows "Light sensor interference" for interference 20.
-- The Bible gives Interference 0–100 (100 is a complete blackout) and Asteroids 0–10.
-- MARK: - Mission marks (WP6.11)

-- The original's map flags each active mission's system with cicn 15000 ("arrows" in the mïsn flags).
-- reverse-engineering/findings/presentation.md has the trace: CODE 6 +0x18A–0x3BE builds the list when
-- the map opens (PowerPC 0x10030014), and +0x2272–0x26CC draws it (PowerPC 0x100314D0).
StarMap.markIconId = 15000
StarMap.missionFlags = { noArrows = 0x0002, shipArrow = 0x0200 }

-- Returns a set of the system IDs to mark. instances: the tracker's instances; missions: mïsn records by ID
-- (fields.Flags); missionState: for system visibility.
function StarMap.missionMarks(galaxy, instances, missions, missionState)
    local marks = {}
    local function visibleSystem(id)
        local system = id and galaxy.systems[id]
        if system and Galaxy.isVisible(system, missionState) then return id end
    end
    -- A stellar marks its parent system when that system is visible (spöb +0x1F, set from sÿst +0x72).
    local function stellarSystem(id)
        local object = id and galaxy.objects[id]
        return object and visibleSystem(object.fields.System)
    end
    for _, instance in pairs(instances or {}) do
        local details = instance.details
        local record = missions and missions[instance.mission]
        local flags = record and record.fields.Flags or 0
        if instance.status == "active" and details and bit.band(flags, StarMap.missionFlags.noArrows) == 0 then
            -- The tracker keeps an implied return as destinationId with no travelId, which is the original's
            -- travel stellar with no return; a mission with no travel stellar starts as travel visited.
            local target
            if details.travelId then
                target = stellarSystem(details.travelId)
                if details.travelVisited and details.destinationId ~= details.travelId then
                    target = stellarSystem(details.destinationId) or target
                end
            else
                target = stellarSystem(details.destinationId)
            end
            if target then marks[target] = true end
            -- Flag 0x0200 also marks ShipSyst while ships remain. A roaming encounter (−6) has no system.
            local ships = instance.shipProgress
            if bit.band(flags, StarMap.missionFlags.shipArrow) ~= 0 and ships and ships.remaining > 0
                and ships.system >= 128 then
                local shipSystem
                if OriginalBehaviour.isFixed("shipArrowStellar") then
                    shipSystem = visibleSystem(ships.system)
                elseif stellarSystem(ships.system) then
                    -- bugs.md shipArrowStellar: the original tests the stellar whose index is the system's.
                    shipSystem = ships.system
                end
                if shipSystem then marks[shipSystem] = true end
            end
        end
    end
    return marks
end

function StarMap.hazards(system)
    local fields, parts = system.fields, {}
    local asteroids, interference = fields.Asteroids, fields.Interference
    if asteroids > 0 then
        parts[#parts + 1] = (asteroids <= 3 and "Light" or asteroids <= 7 and "Moderate" or "Dense") .. " asteroid field"
    end
    if interference >= 100 then
        parts[#parts + 1] = "Complete sensor blackout"
    elseif interference > 0 then
        parts[#parts + 1] = (interference <= 33 and "Light" or interference <= 66 and "Moderate" or "Heavy")
                            .. " sensor interference"
    end
    return #parts > 0 and table.concat(parts, ", ") or "None"
end

-- Ports are the stellars a ship can land on (spöb flag 0x01).
function StarMap.ports(system)
    local names = {}
    for _, object in ipairs(system.objects) do
        if Spaceport.canLand(object) then names[#names + 1] = object.name end
    end
    return #names > 0 and table.concat(names, ", ") or "None"
end

local governmentNames = {}
function StarMap.governmentName(id)
    if id == -1 then return "Independent" end
    if governmentNames[id] == nil then
        local record = ClassicRecord.load(Resource.Descriptor.typedIdentified("gövt", id), OverrideLayouts["gövt"])
        governmentNames[id] = record and record.name ~= "" and record.name or false
    end
    return governmentNames[id] or "Unknown government"
end

-- Text for the details pane (item 6) and the information pane (item 2).
function StarMap.describe(galaxy, view, id)
    local system = galaxy.systems[id]
    local state = view.known[id]
    local heading
    if id == view.currentId then
        heading = "Current System:"
    elseif view.route[1] == id then
        heading = "Destination System:"
    else
        heading = "Selected System:"
    end
    if state ~= "explored" then
        return { heading = heading, name = "Unexplored System", status = "", ports = "", hazards = "" }
    end
    local status = StarMap.inhabited(system) and StarMap.governmentName(system.fields.Govt) or "Uninhabited System"
    return {
        heading = heading, name = system.name, status = status,
        ports = "Ports:  " .. StarMap.ports(system),
        hazards = "Navigation Hazards:  " .. StarMap.hazards(system),
    }
end

-- MARK: - Geometry

local function mapSize(view)
    return view.mapRect.width, view.mapRect.height
end

-- Map-item coordinates of a map position. The view centre shows view.centerX, view.centerY.
function StarMap.project(view, x, y)
    local width, height = mapSize(view)
    local scale = StarMap.zoomLevels[view.zoom]
    return math.floor(width / 2 + (x - view.centerX) * scale), math.floor(height / 2 + (y - view.centerY) * scale)
end

function StarMap.systemAt(view, x, y)
    local best, bestDistance
    local radius = StarMap.hitRadius
    for id in pairs(view.known) do
        local system = view.galaxy.systems[id]
        local sx, sy = StarMap.project(view, system.fields.xPos, system.fields.yPos)
        local dx, dy = x - sx, y - sy
        local distance = dx * dx + dy * dy
        if distance <= radius * radius and (not bestDistance or distance < bestDistance
                                            or (distance == bestDistance and id < best)) then
            best, bestDistance = id, distance
        end
    end
    return best
end

-- MARK: - Drawing

-- The 8×8 ring QuickDraw frames for a system, as runs of { dx, dy, width }, and the black interior.
local ringRuns = {
    { 2, 0, 4 }, { 1, 1, 1 }, { 6, 1, 1 }, { 0, 2, 1 }, { 7, 2, 1 }, { 0, 3, 1 }, { 7, 3, 1 },
    { 0, 4, 1 }, { 7, 4, 1 }, { 0, 5, 1 }, { 7, 5, 1 }, { 1, 6, 1 }, { 6, 6, 1 }, { 2, 7, 4 },
}
local interiorRuns = { { 2, 1, 4 }, { 1, 2, 6 }, { 1, 3, 6 }, { 1, 4, 6 }, { 1, 5, 6 }, { 2, 6, 4 } }
local currentRuns = { { 3, 2, 2 }, { 2, 3, 4 }, { 2, 4, 4 }, { 3, 5, 2 } }
-- Selection brackets, from the screenshot: horizontal arms of four pixels and vertical arms of three
-- (top) and four (bottom), around a 13×13 box whose corner pixels are empty.
local bracketRects = {
    { -1, -2, 4, 1 }, { 6, -2, 4, 1 }, { -1, 10, 4, 1 }, { 6, 10, 4, 1 },
    { -2, -1, 1, 3 }, { 10, -1, 1, 3 }, { -2, 6, 1, 4 }, { 10, 6, 1, 4 },
}

local function runs(canvas, x, y, list, width)
    for _, run in ipairs(list) do
        canvas:fillRect(Rect(x + run[1], y + run[2], run[3], width or 1))
    end
end

local nebulaPictures = {}
-- Override Bible, nëbu: PICTs 9500–9511, three per nëbu, at half, normal and double size.
function StarMap.nebulaPictureId(id, zoom)
    local scale = StarMap.zoomLevels[zoom]
    local step = scale < 0.75 and 0 or scale < 1.5 and 1 or 2
    return 9500 + (id - 128) * 3 + step
end

local function nebulaPicture(id, zoom)
    local pictureId = StarMap.nebulaPictureId(id, zoom)
    if nebulaPictures[pictureId] == nil then
        local reference = Resource.Descriptor.typedIdentified("PICT", pictureId)
        nebulaPictures[pictureId] = reference:valid() and Legacy.Macintosh.Picture(reference) or false
    end
    return nebulaPictures[pictureId] or nil, pictureId
end

local function drawRouteLine(canvas, ax, ay, bx, by, scale)
    -- CODE 6 Map sets a 2 × 2 QuickDraw pen at 0x1b72. Stamp its square footprint
    -- on the physical pixel grid to keep the edge opaque at fractional scales.
    ax, ay = math.floor(ax * scale + 0.5), math.floor(ay * scale + 0.5)
    bx, by = math.floor(bx * scale + 0.5), math.floor(by * scale + 0.5)
    local pen = math.floor(2 * scale + 0.5) / scale
    local dx, dy = bx - ax, by - ay
    local steps = math.max(math.abs(dx), math.abs(dy), 1)
    for step = 0, steps do
        local x = ax + math.floor(dx * step / steps + 0.5)
        local y = ay + math.floor(dy * step / steps + 0.5)
        canvas:fillRect(Rect(x / scale, y / scale, pen, pen))
    end
end

function StarMap.redraw(view)
    local canvas = view.mapCanvas
    local width, height = mapSize(view)
    local scale = StarMap.zoomLevels[view.zoom]
    local galaxy = view.galaxy
    local stats = { systems = 0, links = 0, names = 0, nebulae = 0, routeLinks = 0 }

    canvas.penColor = color(palette.background)
    canvas:fillRect(Rect(0, 0, width, height))

    for _, nebula in ipairs(view.nebulae) do
        local picture, pictureId = nebulaPicture(nebula.id, view.zoom)
        if picture then
            local x, y = StarMap.project(view, nebula.fields.XPos, nebula.fields.YPos)
            local w, h = math.floor(nebula.fields.XSize * scale + 0.5), math.floor(nebula.fields.YSize * scale + 0.5)
            if x < width and y < height and x + w > 0 and y + h > 0 then
                SpriteIndex.drawPicture(canvas, pictureId, Rect(x, y, w, h), picture)
                stats.nebulae = stats.nebulae + 1
            end
        end
    end

    -- Ring origins are the top-left of the 8×8 ring, so a system's centre is between pixels 3 and 4.
    local function ringOrigin(system)
        local x, y = StarMap.project(view, system.fields.xPos, system.fields.yPos)
        return x - 4, y - 4
    end
    local function visible(x, y, margin)
        return x > -margin and y > -margin and x < width + margin and y < height + margin
    end

    local routeEdges = {}
    local previous = view.currentId
    for _, id in ipairs(view.route) do
        routeEdges[math.min(previous, id) .. ":" .. math.max(previous, id)] = true
        previous = id
    end
    local pixelScale = Kestrel.scaleFactor()
    local function drawLinks(onRoute)
        canvas.penColor = color(onRoute and palette.route or palette.link)
        for _, pair in ipairs(view.links) do
            if (routeEdges[pair[1] .. ":" .. pair[2]] == true) == onRoute then
                local a, b = galaxy.systems[pair[1]], galaxy.systems[pair[2]]
                local ax, ay = StarMap.project(view, a.fields.xPos, a.fields.yPos)
                local bx, by = StarMap.project(view, b.fields.xPos, b.fields.yPos)
                if not ((ax < 0 and bx < 0) or (ay < 0 and by < 0) or (ax >= width and bx >= width)
                        or (ay >= height and by >= height)) then
                    if onRoute then
                        drawRouteLine(canvas, ax, ay, bx, by, pixelScale)
                        stats.routeLinks = stats.routeLinks + 1
                    else
                        canvas:drawLine(Point(ax, ay), Point(bx, by), 1)
                    end
                    stats.links = stats.links + 1
                end
            end
        end
    end
    drawLinks(false)
    drawLinks(true)

    local labels = {}
    for _, id in ipairs(view.order) do
        local system = galaxy.systems[id]
        local x, y = ringOrigin(system)
        if visible(x, y, 12) then
            canvas.penColor = color(palette.background)
            runs(canvas, x, y, interiorRuns)
            local category = StarMap.category(system, view.known[id] or "unexplored", view.standing)
            canvas.penColor = color(palette[category])
            runs(canvas, x, y, ringRuns)
            stats.systems = stats.systems + 1
            if id == view.currentId then
                canvas.penColor = color(palette.current)
                runs(canvas, x, y, currentRuns)
            end
            if view.known[id] == "explored" and scale >= StarMap.labelZoom then
                labels[#labels + 1] = { text = system.name, x = x + 11, y = y }
            end
        end
    end

    -- The marks sit above and left of the system's centre: 16 × 16 when zoomed in past normal, otherwise
    -- PlotCIcon's 8 × 8 (CODE 6 +0x2594–0x2602; the original's zoom starts at normal).
    local markIcon = view.marks and next(view.marks) and StarMap.markIcon()
    stats.marks = 0
    if markIcon then
        local size = scale > 1 and 16 or 8
        for _, id in ipairs(view.order) do
            if view.marks[id] then
                local x, y = ringOrigin(galaxy.systems[id])
                local left, top = x + 4 - size, y + 4 - size
                if visible(left, top, 0) then
                    canvas:drawColorIcon(markIcon, Point(left, top), Size(size, size))
                    stats.marks = stats.marks + 1
                end
            end
        end
    end

    if view.tools and view.tools.open then
        MapTools.drawVisits(view, canvas, ringOrigin, visible)
    end

    if view.selectedId and view.known[view.selectedId] then
        local x, y = ringOrigin(galaxy.systems[view.selectedId])
        canvas.penColor = color(palette.selection)
        for _, r in ipairs(bracketRects) do canvas:fillRect(Rect(x + r[1], y + r[2], r[3], r[4])) end
    end

    canvas.font = view.nameFont
    canvas.penColor = color(palette.name)
    view.labelBoxes = {}
    for _, label in ipairs(labels) do
        local size = canvas:layoutText(label.text)
        if label.x < width and label.x + size.width > 0 then
            -- Centre the text block on the ring.
            local top = math.floor(label.y + 4 - size.height / 2)
            canvas:drawText(Point(label.x, top))
            stats.names = stats.names + 1
            view.labelBoxes[#view.labelBoxes + 1] = { label.x, top, math.ceil(size.width), math.ceil(size.height) }
        end
    end
    canvas:rebuildEntityTexture()
    view.stats = stats
    view.dirty = false
    return stats
end

-- MARK: - Dialog

local attach, inside = ClassicDialog.attach, ClassicDialog.inside

local function label(parent, x, y, rgb, font, bounds)
    local entity = TextEntity(" ")
    entity.font = font
    if bounds then entity.size = bounds end
    entity.textColor = color(rgb)
    return attach(parent, entity, x, y)
end

local function setText(entity, text)
    text = text ~= "" and text or " "
    if entity.text ~= text then entity.text = text end
end

local function pictureButton(view, item, normalId, pressedId, action)
    return ClassicDialog.pictureButton(view.layer, view.itemFrames[item], normalId, pressedId, function()
        view.request(action)
    end)
end

-- Port choice: no PICT holds a Clear Route button, so it is drawn to match the 7000-series buttons.
local markIcon
function StarMap.markIcon()
    if markIcon == nil then
        local ok, loaded = pcall(function()
            return Legacy.Macintosh.ColorIcon(Resource.Descriptor.typedIdentified("cicn", StarMap.markIconId))
        end)
        markIcon = ok and loaded or false
    end
    return markIcon or nil
end

local function drawnButton(view, item, caption, action)
    local frame = view.itemFrames[item]
    local function face(fill, text)
        local canvas = Canvas(Size(frame.width, frame.height))
        canvas.penColor = Color(68, 68, 68, 255)
        canvas:fillRect(Rect(2, 2, frame.width - 4, frame.height - 4))
        canvas.penColor = fill
        canvas:fillRect(Rect(5, 5, frame.width - 10, frame.height - 10))
        canvas.font = view.buttonFont
        canvas.penColor = text
        local size = canvas:layoutText(caption)
        canvas:drawText(Point(math.floor((frame.width - size.width) / 2), math.floor((frame.height - size.height) / 2)))
        canvas:rebuildEntityTexture()
        return SceneEntity(canvas)
    end
    local button = attach(view.layer, face(Color(136, 136, 136, 255), Color(255, 255, 255, 255)), frame.x, frame.y)
    local down = attach(button, face(Color(0, 102, 0, 255), Color(0, 255, 0, 255)), 0, 0)
    down.hidden = true
    button:onMouseDown(function() down.hidden = false end)
    button:onMouseRelease(function(event)
        down.hidden = true
        if inside(event, button) then view.request(action) end
    end)
    return button
end

-- context: galaxy, pilot (systemId, explored, tracker), missions (mïsn records by ID, for the marks), route (a list of system IDs, changed in
-- place), width and height of the window, revealAll, standing, onRoute(route).
function StarMap.open(context)
    local view = ClassicDialog.layout(StarMap.dialogId, context.width, context.height)
    view.galaxy, view.pilot, view.route, view.onRoute = context.galaxy, context.pilot, context.route, context.onRoute
    view.standing, view.revealAll, view.missions = context.standing, context.revealAll, context.missions
    view.zoom, view.currentId = StarMap.normalZoom, context.pilot.systemId
    view.intel, view.items = context.pilot.mapIntel, context.items
    view.wheelSeen, view.wheelRemainder = Renderer.scrollPosition or 0, 0
    view.actions, view.held = {}, {}
    local items = StarMap.items
    local mapFrame = view.itemFrames[items.map]
    -- The map is framed on its item's edge pixels; the drawing area is inside the frame.
    view.mapRect = { x = mapFrame.x + 1, y = mapFrame.y + 1, width = mapFrame.width - 2, height = mapFrame.height - 2 }
    view.request = function(action) view.actions[#view.actions + 1] = action end

    local chrome = Canvas(Size(view.width, view.height))
    chrome.penColor = color(palette.background)
    chrome:fillRect(Rect(0, 0, view.width, view.height))
    chrome.penColor = color(palette.dialogFrame)
    chrome:drawRect(Rect(0, 0, view.width - 1, view.height - 1))
    chrome.penColor = color(palette.mapFrame)
    chrome:drawRect(Rect(mapFrame.x, mapFrame.y, mapFrame.width - 1, mapFrame.height - 1))
    chrome.penColor = color(palette.paneFrame)
    for _, item in ipairs({ items.info, items.details }) do
        local frame = view.itemFrames[item]
        chrome:drawRect(Rect(frame.x, frame.y, frame.width - 1, frame.height - 1))
    end
    chrome:rebuildEntityTexture()
    view.layer = ClassicDialog.position(SceneEntity(chrome), view.left, view.top)

    -- Kestrel typesets at 100 dpi, so size s has an em of s × 100/72 pixels. These sizes give the text widths
    -- of the manual's map screenshot (PICT 2061): "DSN-4044" 46 px, "Destination System:" 108 px and
    -- "Clear Route" 75 px.
    view.nameFont = ClassicDialog.font(10)
    view.paneFont = ClassicDialog.font(11)
    view.buttonFont = ClassicDialog.font(14)
    view.mapCanvas = Canvas(Size(view.mapRect.width, view.mapRect.height))
    view.mapEntity = attach(view.layer, SceneEntity(view.mapCanvas), view.mapRect.x, view.mapRect.y)

    if Controller then
        Controller.hint(view.mapEntity, function()
            local frames, r = {}, StarMap.hitRadius
            for id in pairs(view.known) do
                local fields = view.galaxy.systems[id].fields
                local x, y = StarMap.project(view, fields.xPos, fields.yPos)
                if x >= 0 and y >= 0 and x < view.mapRect.width and y < view.mapRect.height
                    and not MapTools.covers(view, x, y) then
                    frames[#frames + 1] = { x = x - r, y = y - r, width = 2 * r, height = 2 * r }
                end
            end
            return frames
        end)
    end

    -- Clicks select; drags scroll. A press that moves more than three pixels is a drag.
    view.mapEntity:onMouseDown(function(event)
        if MapTools.covers(view, event.location.x, event.location.y) then return end
        view.press = { x = event.location.x, y = event.location.y, centerX = view.centerX, centerY = view.centerY,
                       shift = event:hasType(Event.Type.HasShiftModifier) }
    end)
    view.mapEntity:onMouseDrag(function(event)
        local press = view.press
        if not press then return end
        local dx, dy = event.location.x - press.x, event.location.y - press.y
        if press.dragging or dx * dx + dy * dy > 9 then
            press.dragging = true
            local scale = StarMap.zoomLevels[view.zoom]
            view.centerX, view.centerY = MapIntel.pan(press.centerX, press.centerY, -dx, -dy, scale)
            view.dirty = true
        end
    end)
    view.mapEntity:onMouseRelease(function(event)
        local press = view.press
        view.press = nil
        if press and not press.dragging and inside(event, view.mapEntity)
            and not MapTools.covers(view, event.location.x, event.location.y) then
            view.actions[#view.actions + 1] = { click = true, x = event.location.x, y = event.location.y,
                                                shift = press.shift }
        end
    end)

    local details, info = view.itemFrames[items.details], view.itemFrames[items.info]
    view.text = {
        heading = label(view.layer, details.x + 6, details.y + 4, palette.label, view.paneFont),
        name = label(view.layer, details.x + 6, details.y + 20, palette.value, view.paneFont,
                     Size(details.width - 12, 34)),
        status = label(view.layer, details.x + 6, details.y + 62, palette.value, view.paneFont,
                       Size(details.width - 12, 48)),
        ports = label(view.layer, info.x + 8, info.y + 3, palette.label, view.paneFont, Size(info.width - 16, 20)),
        hazards = label(view.layer, info.x + 8, info.y + 21, palette.label, view.paneFont, Size(info.width - 146, 20)),
        date = label(view.layer, info.x + info.width - 130, info.y + 21, palette.label, view.paneFont, Size(124, 20)),
    }
    view.buttons = {
        done = pictureButton(view, items.done, 7012, 7013, "close"),
        zoomOut = pictureButton(view, items.zoomOut, 7024, 7025, "zoomOut"),
        zoomIn = pictureButton(view, items.zoomIn, 7026, 7027, "zoomIn"),
        clearRoute = drawnButton(view, items.clearRoute, "Clear Route", "clearRoute"),
    }

    view.nebulae = {}
    local nebulae = Resource.Descriptor.typed("nëbu"):matchingResources()
    for index = 1, nebulae.count do
        view.nebulae[#view.nebulae + 1] = assert(ClassicRecord.load(nebulae:at(index), OverrideLayouts["nëbu"]))
    end
    table.sort(view.nebulae, function(a, b) return a.id < b.id end)

    StarMap.refresh(view)
    StarMap.recenter(view)
    view.selectedId = view.route[1] or view.currentId
    StarMap.redraw(view)
    StarMap.updatePanes(view)
    return view
end

-- Recomputes the known systems, for example after the pilot or the mission bits changed.
function StarMap.refresh(view)
    local pilot = view.pilot
    view.currentId = pilot.systemId
    view.known = StarMap.knownSystems(view.galaxy, pilot.explored, pilot.tracker.state, view.revealAll)
    view.links = StarMap.knownLinks(view.galaxy, view.known)
    view.marks = StarMap.missionMarks(view.galaxy, pilot.tracker.instances, view.missions, pilot.tracker.state)
    view.order = {}
    -- CODE 6 +0x235A: a marked system is drawn even when it is not otherwise on the map.
    for _, id in ipairs(view.galaxy.systemIds) do
        if view.known[id] or view.marks[id] then view.order[#view.order + 1] = id end
    end
    if view.selectedId and not view.known[view.selectedId] then view.selectedId = view.currentId end
    view.dirty = true
end

-- Override manual: C re-centres the map on the current system.
function StarMap.recenter(view)
    local system = view.galaxy.systems[view.currentId]
    view.centerX, view.centerY = system.fields.xPos, system.fields.yPos
    view.dirty = true
end

function StarMap.zoomBy(view, steps)
    local zoom = math.max(1, math.min(#StarMap.zoomLevels, view.zoom + steps))
    if zoom ~= view.zoom then
        view.zoom = zoom
        view.dirty = true
    end
end

local function setRoute(view, route)
    for index = #view.route, 1, -1 do view.route[index] = nil end
    for index, id in ipairs(route) do view.route[index] = id end
    if view.onRoute then view.onRoute(view.route) end
    view.dirty = true
end

-- Selects the system at a map-item point. Returns its ID, or nil when the click missed every system.
function StarMap.click(view, x, y, shift)
    local id = StarMap.systemAt(view, x, y)
    if not id then return nil end
    view.selectedId = id
    local route = MapRoute.afterClick(view.galaxy, view.currentId, view.route, id, shift, view.pilot.tracker.state)
    if route then setRoute(view, route) end
    view.dirty = true
    return id
end

-- Override manual: Tab cycles through the systems linked to the current one.
function StarMap.cycle(view)
    local id = MapRoute.nextDestination(view.galaxy, view.currentId, view.route[1], view.pilot.tracker.state)
    if not id then return end
    setRoute(view, { id })
    view.selectedId = id
end

function StarMap.clearRoute(view)
    setRoute(view, {})
    view.selectedId = view.currentId
end

function StarMap.updatePanes(view)
    local text = StarMap.describe(view.galaxy, view, view.selectedId or view.currentId)
    text.date = PilotCalendar.current(view.pilot)
    for key, entity in pairs(view.text) do setText(entity, text[key]) end
    local minimum, maximum = view.zoom == 1, view.zoom == #StarMap.zoomLevels
    view.buttons.zoomOut.alpha = minimum and 0.4 or 1
    view.buttons.zoomIn.alpha = maximum and 0.4 or 1
    view.buttons.clearRoute.alpha = #view.route > 0 and 1 or 0.4
end

-- input: edge-free key states { close, cycle, recenter, zoomIn, zoomOut } for this frame. Returns true when
-- the map should close.
function StarMap.update(view, input)
    MapTools.navigation(view, input)
    local close = false
    local function pressed(name)
        local now = input[name] and true or false
        local edge = now and not view.held[name]
        view.held[name] = now
        return edge
    end
    -- The opening key may still be held: wait for every key to be released before acting on it.
    if not view.armed then
        local any = false
        for _, value in pairs(input) do any = any or value end
        for name, value in pairs(input) do view.held[name] = value and true or false end
        view.armed = not any
    else
        if pressed("close") then close = true end
        if pressed("cycle") then StarMap.cycle(view) end
        if pressed("recenter") then StarMap.recenter(view) end
        if pressed("zoomIn") then StarMap.zoomBy(view, 1) end
        if pressed("zoomOut") then StarMap.zoomBy(view, -1) end
    end
    local actions = view.actions
    view.actions = {}
    for _, action in ipairs(actions) do
        if action == "close" then close = true
        elseif action == "zoomIn" then StarMap.zoomBy(view, 1)
        elseif action == "zoomOut" then StarMap.zoomBy(view, -1)
        elseif action == "clearRoute" then StarMap.clearRoute(view)
        elseif type(action) == "table" and action.click then StarMap.click(view, action.x, action.y, action.shift)
        end
    end
    if view.dirty then
        StarMap.redraw(view)
        StarMap.updatePanes(view)
    end
    MapTools.update(view)
    return close
end
