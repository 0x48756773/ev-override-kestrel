-- Star map acceptance (WP2.3 and WP3.9), chosen by EVO_MAP_CHECK:
--   logic  Runs in one frame against the live scene: the explored filter, all 311 systems drawn across
--          the visibility states, the DLOG 2000 geometry, selection, routes, zoom, re-centring, pausing and
--          closing.
--   live   The launcher drives the real window: it posts M, a click on Centauri, -, - and Escape to it and
--          captures the screen. This script reports each state to files in the EVO_MAP_STATE directory and
--          checks the results.
--   route  The launcher uses real Shift, clicks, and J to plan and fly three consecutive jumps.
local function expect(condition, message, ...)
    if not condition then error(string.format(message, ...), 2) end
end

local function count(set)
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n
end

local function mapPoint(view, id)
    local system = view.galaxy.systems[id]
    return StarMap.project(view, system.fields.xPos, system.fields.yPos)
end

-- Every visible system and every warp line between two visible systems, computed from the raw Con
-- slots rather than from Galaxy's link lists.
local function expectedAll(galaxy, missionState)
    local systems, pairs_ = {}, {}
    for _, id in ipairs(galaxy.systemIds) do
        if Galaxy.isVisible(galaxy.systems[id], missionState) then systems[id] = true end
    end
    for id in pairs(systems) do
        for slot = 1, 16 do
            local other = galaxy.systems[id].fields["Con" .. slot]
            if other ~= -1 and systems[other] then
                pairs_[math.min(id, other) .. ":" .. math.max(id, other)] = true
            end
        end
    end
    return systems, pairs_
end

local function checkAllSystemsDrawn(galaxy)
    -- State A has every mission bit clear. State B sets every bit a VisBit asks for, which shows the
    -- systems that need a set bit and hides those that need it clear. Every system is visible in one.
    local stateA, stateB = MissionState.new(), MissionState.new()
    local bits = {}
    for _, id in ipairs(galaxy.systemIds) do
        local visBit = galaxy.systems[id].fields.VisBit
        if visBit >= 0 and visBit < 1000 then bits[#bits + 1] = visBit end
    end
    expect(stateB:apply(bits), "Could not set the VisBit bits")

    local pilot = { systemId = 128, explored = {}, tracker = { state = stateA } }
    local view = StarMap.open({ galaxy = galaxy, pilot = pilot, route = {}, width = 832, height = 624, revealAll = true })
    -- At a quarter of normal zoom, centred on Sol, the whole galaxy (x −285..489, y −467..261) fits.
    StarMap.zoomBy(view, -#StarMap.zoomLevels)
    expect(StarMap.zoomLevels[view.zoom] == 0.25, "Expected the widest zoom to be 0.25")
    local drawn, states = {}, {}
    for name, state in pairs({ cleared = stateA, set = stateB }) do
        pilot.tracker.state = state
        StarMap.refresh(view)
        StarMap.recenter(view)
        local stats = StarMap.redraw(view)
        local systems, links = expectedAll(galaxy, state)
        expect(count(view.known) == count(systems), "%s: known %d systems, expected %d", name, count(view.known), count(systems))
        for id in pairs(systems) do
            expect(view.known[id] == "explored", "%s: system #%d is visible but not drawn as explored", name, id)
            local x, y = mapPoint(view, id)
            expect(x >= 4 and y >= 4 and x < view.mapRect.width - 4 and y < view.mapRect.height - 4,
                   "%s: system #%d projects outside the map at %d,%d", name, id, x, y)
            drawn[id] = true
        end
        expect(stats.systems == count(systems), "%s: drew %d rings for %d systems", name, stats.systems, count(systems))
        expect(#view.links == count(links), "%s: %d warp lines, expected %d", name, #view.links, count(links))
        for _, pair in ipairs(view.links) do
            expect(links[pair[1] .. ":" .. pair[2]], "%s: unexpected warp line %d-%d", name, pair[1], pair[2])
        end
        expect(stats.links == #view.links, "%s: drew %d of %d warp lines", name, stats.links, #view.links)
        expect(stats.names == 0, "%s: names should be hidden below normal zoom", name)
        states[#states + 1] = string.format("%s bits %d systems %d lines", name, count(systems), #view.links)
    end
    table.sort(states)
    expect(count(drawn) == #galaxy.systemIds and #galaxy.systemIds == 311,
           "Only %d of %d systems were drawn", count(drawn), #galaxy.systemIds)
    print("Map visibility: " .. table.concat(states, "; ") .. ".")

    -- Names appear at normal zoom.
    StarMap.zoomBy(view, 2)
    StarMap.recenter(view)
    local stats = StarMap.redraw(view)
    local namesAroundSol = stats.names
    expect(namesAroundSol > 0 and namesAroundSol <= stats.systems, "Expected names at normal zoom, drew %d", namesAroundSol)

    -- Override Bible, nëbu: three PICTs per nebula; normal zoom uses the middle one at XSize × YSize.
    for zoom, step in pairs({ [1] = 0, [2] = 0, [3] = 1, [4] = 2, [5] = 2 }) do
        for id = 128, 130 do
            expect(StarMap.nebulaPictureId(id, zoom) == 9500 + (id - 128) * 3 + step, "Wrong nebula PICT")
        end
    end
    local ji = assert(view.nebulae[1])
    expect(ji.id == 128 and #view.nebulae == 3, "Expected three nebulae, Ji first")
    view.centerX = ji.fields.XPos + ji.fields.XSize / 2
    view.centerY = ji.fields.YPos + ji.fields.YSize / 2
    stats = StarMap.redraw(view)
    expect(stats.nebulae == 1, "Expected only the Ji Nebula around its centre, drew %d", stats.nebulae)
    print(string.format("Map at normal zoom: %d names around Sol; Ji Nebula drawn from PICT %d.",
        namesAroundSol, StarMap.nebulaPictureId(128, view.zoom)))
    print("MAP_ALL_SYSTEMS_OK")
end

local function checkDialog(c)
    local galaxy, pilot, route, body = c.galaxy, c.pilot, c.route, c.body
    expect(Key[(function()
        local keys = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", 129))
        keys:readShort()
        local name
        for _ = 1, 39 do name = keys:readPStr() end
        return name
    end)()] == Key.M, "STR# 129 entry 39 should name the M key")

    -- DLOG 2000: the stored rectangle is (top −150, left 3, bottom 245, right 442).
    local dialog = Legacy.Macintosh.Dialog(Resource.Descriptor.typedIdentified("DLOG", 2000))
    local bounds = dialog.bounds
    expect(bounds.x == 3 and bounds.y == -150 and bounds.width == 439 and bounds.height == 395,
           "DLOG 2000 bounds read as %g,%g %gx%g", bounds.x, bounds.y, bounds.width, bounds.height)
    expect(dialog.interfaceList == 2000 and dialog.procId == 2 and dialog.autoPosition == 0x280A,
           "Unexpected DLOG 2000 fields")

    -- Fresh pilot in Sol: the explored filter shows Sol and its four links, nothing else.
    for id in pairs(pilot.explored) do pilot.explored[id] = nil end
    pilot.explored[128] = true
    body.position = Point(0, -400)
    body.velocity = Point(30, -40)
    local view = assert(c.open(), "The map did not open")
    expect(c.view() == view, "The scene does not hold the open map")
    -- Entities sit on whole physical pixels, within half a pixel of their logical positions.
    local function at(entity, x, y)
        local scale = c.scale
        local function whole(v) return math.abs(v * scale - math.floor(v * scale + 0.5)) < 1e-6 end
        return math.abs(entity.position.x - x) <= 0.5 / scale and math.abs(entity.position.y - y) <= 0.5 / scale and
               whole(entity.position.x) and whole(entity.position.y)
    end
    expect(view.left == 196 and view.top == 114 and at(view.layer, 196, 114), "The map is not centred in the window")
    local frame = view.itemFrames[StarMap.items.map]
    expect(view.itemList.itemCount == 8 and frame.x == 8 and frame.y == 7 and frame.width == 300 and frame.height == 300,
           "DITL 2000 map item is not (8, 7) 300x300")
    expect(at(view.mapEntity, 9, 8) and view.mapRect.width == 298, "The map canvas is not inside its frame")
    expect(body.speed == 0, "Flight did not pause under the map")
    -- The key that opened the map is still down in the first frames: it must not close the map.
    expect(StarMap.update(view, { close = true }) == false, "The key that opened the map closed it")
    local known = view.known
    expect(count(known) == 5 and known[128] == "explored", "Expected Sol and its four links, got %d", count(known))
    for _, id in ipairs({ 129, 130, 131, 133 }) do expect(known[id] == "unexplored", "Sol link #%d not shown", id) end
    expect(#view.links == 4, "Expected Sol's four warp lines, got %d", #view.links)
    expect(view.selectedId == 128 and view.zoom == StarMap.normalZoom, "The map should open on Sol at normal zoom")
    local x, y = mapPoint(view, 128)
    expect(x == 149 and y == 149, "Sol should be at the map centre, got %d,%d", x, y)
    expect(view.stats.systems == 5 and view.stats.links == 4 and view.stats.names == 1,
           "Fresh map drew %d systems, %d lines, %d names", view.stats.systems, view.stats.links, view.stats.names)
    expect(StarMap.category(galaxy.systems[128], "explored") == "friendly", "Sol should be drawn blue")
    expect(view.text.heading.text == "Current System:" and view.text.name.text == "Sol",
           "Details pane shows %q %q", view.text.heading.text, view.text.name.text)
    local government = StarMap.governmentName(galaxy.systems[128].fields.Govt)
    expect(government ~= "Unknown government" and view.text.status.text == government, "Sol's government not shown")
    local earthName = galaxy.objects[128].name
    expect(view.text.ports.text:find(earthName, 1, true), "Sol's ports should list %s: %q", earthName, view.text.ports.text)

    -- Click Centauri: it borders Sol, so it becomes the destination. It is unexplored.
    x, y = mapPoint(view, 129)
    expect(StarMap.click(view, x + 2, y - 1, false) == 129, "Clicking near Centauri did not select it")
    expect(#route == 1 and route[1] == 129 and view.selectedId == 129, "Centauri is not the destination")
    StarMap.update(view, {})
    expect(view.text.heading.text == "Destination System:" and view.text.name.text == "Unexplored System",
           "Details pane shows %q %q", view.text.heading.text, view.text.name.text)
    expect(view.stats.routeLinks == 1, "The Sol-Centauri warp line is not highlighted")
    expect(StarMap.click(view, 2, 2, false) == nil and route[1] == 129, "A click on empty space changed the route")

    -- With Centauri explored its links appear. Shift-click extends the route from Centauri.
    pilot.explored[129] = true
    StarMap.refresh(view)
    local beyond
    for _, link in ipairs(galaxy.systems[129].links) do
        if link.systemId ~= 128 and view.known[link.systemId] and not StarMap.linked(galaxy, 128, link.systemId, pilot.tracker.state) then
            beyond = beyond or link.systemId
        end
    end
    expect(beyond, "Centauri has no link beyond Sol's neighbours")
    x, y = mapPoint(view, beyond)
    StarMap.click(view, x, y, false)
    expect(view.selectedId == beyond and #route == 1 and route[1] == 129,
           "A plain click on a non-bordering system should only select it")
    StarMap.click(view, x, y, true)
    expect(#route == 2 and route[1] == 129 and route[2] == beyond, "Shift-click did not extend the route")
    StarMap.click(view, x, y, true)
    expect(#route == 2, "Shift-click on the route's end added it twice")
    StarMap.redraw(view)
    expect(view.stats.routeLinks == 2, "Expected two highlighted warp lines, got %d", view.stats.routeLinks)

    -- Buttons go through the same queue as clicks.
    view.request("clearRoute")
    StarMap.update(view, {})
    expect(#route == 0 and view.selectedId == 128, "Clear Route left %d systems", #route)
    StarMap.cycle(view)
    expect(route[1] == galaxy.systems[128].links[1].systemId, "Tab should pick Sol's first link")
    StarMap.cycle(view)
    expect(route[1] == galaxy.systems[128].links[2].systemId and view.selectedId == route[1], "Tab should advance")
    view.request("zoomOut"); view.request("zoomOut"); view.request("zoomOut")
    StarMap.update(view, {})
    expect(view.zoom == 1, "Zoom out should stop at the widest level")
    view.request("zoomIn")
    StarMap.update(view, {})
    expect(view.zoom == 2, "Zoom in did not step")
    view.centerX, view.centerY = 300, 200
    StarMap.update(view, { recenter = true })
    expect(view.centerX == 0 and view.centerY == 0, "C did not re-centre on Sol")
    StarMap.update(view, {})

    -- Keyboard close, then flight resumes with its velocity.
    expect(StarMap.update(view, { close = true }) == true, "Escape did not close the map")
    c.close()
    expect(c.view() == nil, "The map is still in the scene")
    local velocity = body.velocity
    expect(velocity.x == 30 and velocity.y == -40, "Velocity after the map: %g,%g", velocity.x, velocity.y)

    -- A planned route continues after a jump: arriving in Centauri makes the next hop the destination.
    for index = #route, 1, -1 do route[index] = nil end
    route[1], route[2] = 129, beyond
    c.relocate(galaxy.systems[129], Point(0, 1200), Angle(270))
    expect(#route == 1 and route[1] == beyond, "The route did not advance on arrival")
    c.relocate(galaxy.systems[128], Point(0, 1200), Angle(270))
    expect(#route == 0, "A route that no longer starts from this system should be dropped")

    -- Over the spaceport the map pauses it: port buttons under the map do nothing.
    local earth = galaxy.objects[128]
    body.position = Point(earth.fields.xPos, earth.fields.yPos)
    body:halt()
    c.land(earth)
    expect(c.landed(), "Could not land on Earth for the spaceport check")
    c.open()
    c.launch()
    expect(c.landed(), "A spaceport button under the map launched the ship")
    c.close()
    c.launch()
    expect(not c.landed(), "Launch failed after the map closed")
    print("MAP_DIALOG_OK")
end

-- MARK: - Live

local live = { step = "start", seq = 0 }

-- Each state goes to a new file, <EVO_MAP_STATE>\state-<seq>.txt, renamed into place once written: the launcher
-- never sees half a file, and no file it may hold open is ever replaced.
local function writeState(c, phase, lines)
    local directory = assert(c.statePath, "EVO_MAP_STATE is not set")
    live.seq = live.seq + 1
    local path = string.format("%s/state-%d.txt", directory, live.seq)
    local temporary = path .. ".tmp"
    local file = assert(io.open(temporary, "w"))
    file:write(string.format("seq %d\nphase %s\nscale %.4f\n", live.seq, phase, c.scale))
    for _, line in ipairs(lines or {}) do file:write(line, "\n") end
    file:close()
    assert(os.rename(temporary, path))
end

-- Window coordinates of a system's ring centre (between pixels 3 and 4 of the 8×8 ring).
local function windowPoint(view, id)
    local x, y = mapPoint(view, id)
    return view.left + view.mapRect.x + x, view.top + view.mapRect.y + y
end

local function layoutLines(view)
    local scale = Kestrel.scaleFactor()
    local lines = {
        string.format("map %d %d %d %d", view.left + view.mapRect.x, view.top + view.mapRect.y,
                      view.mapRect.width, view.mapRect.height),
        string.format("canvas %d %d",
            math.floor(view.left * scale + 0.5) + math.floor(view.mapRect.x * scale + 0.5),
            math.floor(view.top * scale + 0.5) + math.floor(view.mapRect.y * scale + 0.5)),
        string.format("zoom %g", StarMap.zoomLevels[view.zoom]),
    }
    for _, id in ipairs(view.order) do
        local x, y = windowPoint(view, id)
        lines[#lines + 1] = string.format("system %d %d %d %s", id, x, y,
            StarMap.category(view.galaxy.systems[id], view.known[id], view.standing))
    end
    for _, pair in ipairs(view.links) do
        local ax, ay = windowPoint(view, pair[1])
        local bx, by = windowPoint(view, pair[2])
        lines[#lines + 1] = string.format("link %d %d %d %d", ax, ay, bx, by)
    end
    -- WP6.11 mission marks: the icon's box in window coordinates.
    local markSize = StarMap.zoomLevels[view.zoom] > 1 and 16 or 8
    for _, id in ipairs(view.order) do
        if view.marks[id] then
            local x, y = windowPoint(view, id)
            lines[#lines + 1] = string.format("mark %d %d %d %d", id, x - markSize, y - markSize, markSize)
        end
    end
    lines[#lines + 1] = "current " .. view.currentId
    lines[#lines + 1] = "selected " .. view.selectedId
    lines[#lines + 1] = "route " .. table.concat(view.route, " ")
    for _, box in ipairs(view.labelBoxes) do
        lines[#lines + 1] = string.format("label %d %d %d %d", view.left + view.mapRect.x + box[1],
            view.top + view.mapRect.y + box[2], box[3], box[4])
    end
    for _, nebula in ipairs(view.nebulae) do
        local scale = StarMap.zoomLevels[view.zoom]
        local x, y = StarMap.project(view, nebula.fields.XPos, nebula.fields.YPos)
        lines[#lines + 1] = string.format("nebula %d %d %d %d %d", StarMap.nebulaPictureId(nebula.id, view.zoom),
            view.left + view.mapRect.x + x, view.top + view.mapRect.y + y,
            math.floor(nebula.fields.XSize * scale + 0.5), math.floor(nebula.fields.YSize * scale + 0.5))
    end
    return lines
end

local function checkLive(c, now)
    live.started = live.started or now
    expect(now - live.started < 90, "Live map check timed out at step %s", live.step)
    local view = c.view()
    if live.step == "start" then
        -- A pilot who has explored everything: the map shows every visible system.
        for _, id in ipairs(c.galaxy.systemIds) do c.pilot.explored[id] = true end
        c.body.velocity = Point(0, 0)
        -- WP6.11: accept a stock mission from a Sol mission computer. The map marks its travel stellar's
        -- system, or the return's when it has no travel stellar.
        math.randomseed(6011)
        for _, object in ipairs(c.galaxy.systems[128].objects) do
            for _, offer in ipairs(c.missions:offers(object, c.pilot, MissionRules.locations.computer, math.random, 1000)) do
                local stellar = c.galaxy.objects[offer.travelId or offer.returnId or -1]
                local flags = offer.mission.fields.Flags
                if not live.markSystem and stellar and stellar.fields.System ~= 128
                    and bit.band(flags, StarMap.missionFlags.noArrows) == 0
                    and c.missions:accept(offer, c.pilot, 1000, true, math.random) then
                    live.markSystem, live.markMission = stellar.fields.System, offer.mission.id
                end
            end
        end
        expect(live.markSystem, "No stock mission offer in Sol marks another system")
        writeState(c, "ready")
        live.step = "open"
    elseif live.step == "open" then
        if view then
            expect(view.zoom == StarMap.normalZoom and view.selectedId == 128, "The M key opened an unexpected map")
            local x, y = windowPoint(view, 129)
            writeState(c, "open", { string.format("target 129 %d %d", x, y) })
            live.step = "select"
        end
    elseif live.step == "select" then
        expect(view, "The map closed before Centauri was clicked")
        if view.selectedId == 129 and c.route[1] == 129 and not view.dirty then
            expect(#c.route == 1, "The click planned %d systems", #c.route)
            expect(view.text.name.text == "Centauri", "The details pane shows %q", view.text.name.text)
            local marked = {}
            for id in pairs(view.marks) do marked[#marked + 1] = id end
            expect(#marked == 1 and view.marks[live.markSystem] and view.stats.marks <= 1,
                "Mission %d should mark system %d only; marked %s", live.markMission, live.markSystem,
                table.concat(marked, " "))
            print(("MAP_MISSION_MARK_OK mission %d marks system %d"):format(live.markMission, live.markSystem))
            writeState(c, "selected", layoutLines(view))
            live.step = "zoom"
        end
    elseif live.step == "zoom" then
        expect(view, "The map closed before zooming out")
        if view.zoom == 1 and not view.dirty then
            writeState(c, "zoomed", layoutLines(view))
            live.step = "close"
        end
    elseif live.step == "close" then
        if not view then
            expect(c.route[1] == 129, "Closing the map lost the destination")
            live.step = "panel"
        end
    elseif live.step == "panel" then
        -- The flight panel refreshes in the frame after the map closes.
        expect(c.readouts.mode.text == "Hyperspace" and c.readouts.destination.text
            == CombatPanelRules.systemName(c.galaxy.systems[129], c.pilot.explored), "The panel shows %q", c.readouts.destination.text)
        writeState(c, "closed")
        print("MAP_LIVE_OK")
        return "done"
    end
end

local function checkRoute(c, now)
    live.started = live.started or now
    expect(now - live.started < 90, "Live route check timed out at %s", live.step)
    local view = c.view()
    local pilot, systems = c.pilot, c.galaxy.systems
    local hops = { 128, 133, 136, 148 } -- Sol, Tulir, Chorca, Mestor.
    local unlinked = 129              -- Centauri is linked to Sol, so an unmodified click would replace the route.

    local function link(from, to)
        for slot = 1, 16 do
            if systems[from].fields["Con" .. slot] == to then return true end
        end
        return false
    end

    local function routeIs(first, last)
        expect(#c.route == last - first + 1, "Route length at %s is %d", live.step, #c.route)
        for i, id in ipairs(c.route) do
            expect(id == hops[first + i - 1], "Unexpected route hop %d at %s: %d", i, live.step, id)
        end
    end

    local function state(phase, lines)
        lines = lines or {}
        lines[#lines + 1] = "flight " .. systems[pilot.systemId].name
        lines[#lines + 1] = "remaining " .. table.concat(c.route, " ")
        lines[#lines + 1] = "hud " .. c.readouts.destination.text
        lines[#lines + 1] = "nav " .. c.readouts.warp.text
        writeState(c, phase, lines)
        print(string.format("MAP_ROUTE %s | %s | route [%s] | %s | %s", phase, systems[pilot.systemId].name,
            table.concat(c.route, " "), c.readouts.destination.text, c.readouts.warp.text))
    end

    local function target(lines, id)
        local x, y = windowPoint(view, id)
        lines[#lines + 1] = string.format("target %d %d %d", id, x, y)
        return lines
    end

    if live.step == "start" then
        expect(pilot.systemId == hops[1] and #c.route == 0, "Route fixture did not start in Sol")
        for _, id in ipairs(c.galaxy.systemIds) do pilot.explored[id] = true end
        for i = 1, #hops - 1 do
            expect(link(hops[i], hops[i + 1]), "Missing sÿst connection %d to %d", hops[i], hops[i + 1])
        end
        expect(link(hops[1], unlinked) and not link(hops[#hops], unlinked), "Centauri is not a valid refusal fixture")
        c.body.position = Point(2000, 0)
        c.body:halt()
        pilot.fuel = 3 * Hyperspace.fuelPerJump
        -- Traffic keeps fighting through jumps (2026-12-14), and stray fire once destroyed the ship mid-route.
        -- This is a map check: the player is immune until the route ends.
        pilot.condition.immune = true
        state("ready")
        live.step, live.hop = "route-open", 2
    elseif live.step == "route-open" and view then
        routeIs(2, 1)
        state("route-open", target(layoutLines(view), hops[2]))
        live.step = "append"
    elseif live.step == "append" and view and view.selectedId == hops[live.hop] and not view.dirty then
        routeIs(2, live.hop)
        expect(view.stats.routeLinks == #c.route, "Map did not draw every planned leg")
        local last = live.hop == #hops
        state("append-" .. (live.hop - 1), target({}, last and unlinked or hops[live.hop + 1]))
        live.hop = live.hop + 1
        if last then live.step = "refuse" end
    elseif live.step == "refuse" and view and view.selectedId == unlinked and not view.dirty then
        routeIs(2, #hops)
        state("unlinked", layoutLines(view))
        live.step, live.hop = "route-close", 2
    elseif live.step == "route-close" and not view then
        routeIs(2, #hops)
        expect(c.readouts.destination.text == CombatPanelRules.systemName(systems[hops[2]], pilot.explored), "HUD lost the first destination")
        state("route-close")
        live.step = "jump"
    elseif live.step == "jump" then
        expect(not view, "Map opened during consecutive jumps")
        local arrived = hops[live.hop]
        if pilot.systemId == arrived then
            routeIs(live.hop + 1, #hops)
            expect(pilot.fuel == (#hops - live.hop) * Hyperspace.fuelPerJump, "Unexpected fuel after jumping")
            -- WP6.10: the ship arrives 1350 px out at top speed heading inward. Stop it there, outside the
            -- no-jump zone, so the next leg's prompt is the jump one.
            c.body:halt()
            state("arrived-" .. (live.hop - 1))
            live.arrived, live.step = now, "warp-out"
        else
            expect(pilot.systemId == hops[live.hop - 1], "Jump landed in the wrong system: %d", pilot.systemId)
        end
    elseif live.step == "warp-out" and now - live.arrived >= 4 and c.readouts.warp.text ~= "Arriving" then
        local nextId = hops[live.hop + 1]
        local destination = nextId and CombatPanelRules.systemName(systems[nextId], pilot.explored) or ""
        expect(c.readouts.destination.text == destination, "HUD after arrival shows %q, expected %q",
            c.readouts.destination.text, destination)
        local prompt = nextId and "  Jump" or "Select a destination"
        expect(c.readouts.warp.text:sub(-#prompt) == prompt, "Unexpected HUD prompt %q", c.readouts.warp.text)
        state("settled-" .. (live.hop - 1))
        live.hop = live.hop + 1
        live.step = nextId and "jump" or "reopen"
        if not nextId then pilot.condition.immune = nil end
    elseif live.step == "reopen" and view then
        expect(view.currentId == hops[4] and #c.route == 0, "Reopened map has a stale route")
        state("reopen", target({}, hops[3]))
        live.step = "replan-first"
    elseif live.step == "replan-first" and view and view.selectedId == hops[3] and not view.dirty then
        expect(#c.route == 1 and c.route[1] == hops[3], "Could not replan from Mestor")
        state("replan-first", target({}, hops[2]))
        live.step = "replan-second"
    elseif live.step == "replan-second" and view and view.selectedId == hops[2] and not view.dirty then
        expect(#c.route == 2 and c.route[1] == hops[3] and c.route[2] == hops[2], "Could not extend the new route")
        local frame = view.itemFrames[StarMap.items.clearRoute]
        local x = view.left + frame.x + math.floor(frame.width / 2)
        local y = view.top + frame.y + math.floor(frame.height / 2)
        state("replan-second", { string.format("target 0 %d %d", x, y) })
        live.step = "clear"
    elseif live.step == "clear" and view and view.selectedId == view.currentId and not view.dirty then
        expect(#c.route == 0 and view.stats.routeLinks == 0, "Clear Route left a planned leg")
        state("cleared")
        live.step = "clear-close"
    elseif live.step == "clear-close" and not view then
        expect(c.readouts.destination.text == "No Destination", "Clear Route left a destination on the HUD")
        state("clear-close")
        print("MAP_ROUTE_LIVE_OK")
        return "done"
    end
end

function checkStarMap(mode, now, c)
    if mode == "logic" then
        checkAllSystemsDrawn(c.galaxy)
        checkDialog(c)
        return "done"
    elseif mode == "live" then
        return checkLive(c, now)
    elseif mode == "route" then
        return checkRoute(c, now)
    end
    error("Unknown EVO_MAP_CHECK mode " .. tostring(mode))
end
