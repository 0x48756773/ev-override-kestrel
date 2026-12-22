-- WP6.14 live check: real clicks in the flight window on a ship, on Earth, on a transparent corner of the ship's
-- sprite and on empty space. The launcher reads the requests from EVO_MOUSE_STATE (run.ps1 -MouseCheck).
MouseSelectCheck = {}

function MouseSelectCheck.new(c)
    local directory = assert(os.getenv("EVO_MOUSE_STATE"))
    local traffic, body = c.traffic, c.body
    local panel = traffic.panel
    local sequence, phase, started, waitUntil = 0, "start", nil, nil
    local ship, picks = nil, {}
    FlightSelect.onPick = function(hit, click) picks[#picks + 1] = { hit = hit, x = click.x, y = click.y } end

    -- x and y are in the flight view, which Bugs fixed zooms to fit the window; the click is on the logical screen.
    local function request(name, x, y)
        sequence = sequence + 1
        x, y = Display.fromView(Display.layout, x, y)
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\nclicks 1\n"):format(sequence, name,
            Kestrel.scaleFactor(), math.floor(x), math.floor(y)))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    -- The screen point of an opaque (or transparent) pixel of a sprite, nearest its centre (or a corner).
    local function spot(entity, wantOpaque)
        local w, h = entity.size.width, entity.size.height
        local best, bestScore
        for y = 1, h - 2 do
            for x = 1, w - 2 do
                if entity:opaqueAt(Point(x + 0.5, y + 0.5)) == wantOpaque then
                    local dx, dy = x - w / 2, y - h / 2
                    local score = wantOpaque and dx * dx + dy * dy or -(dx * dx + dy * dy)
                    if not bestScore or score < bestScore then best, bestScore = { x, y }, score end
                end
            end
        end
        if not best then
            local count = 0
            for y = 0, h - 1 do for x = 0, w - 1 do if entity:opaqueAt(Point(x + 0.5, y + 0.5)) then count = count + 1 end end end
            error(("No %s pixel in a %gx%g sprite at frame %d (%d opaque of %d, hidden %s, alpha %s)"):format(
                wantOpaque and "opaque" or "transparent", w, h, entity.currentFrame, count, w * h,
                tostring(entity.hidden), tostring(entity.alpha)))
        end
        return entity.position.x + best[1] + 0.5, entity.position.y + best[2] + 0.5
    end
    local function pick(x, y)
        return FlightSelect.pick(FlightSelect.candidates(c.system(), c.planets(), traffic.ships), x, y,
            FlightSelect.opaque)
    end
    -- The opaque pixel of a sprite nearest its centre that picks it: traffic may be drawn over the centre.
    local function pickableSpot(entity, value)
        local w, h = entity.size.width, entity.size.height
        local best, bestScore
        for y = 1, h - 2 do
            for x = 1, w - 2 do
                local dx, dy = x - w / 2, y - h / 2
                local score = dx * dx + dy * dy
                if (not bestScore or score < bestScore) and entity:opaqueAt(Point(x + 0.5, y + 0.5)) then
                    local sx, sy = entity.position.x + x + 0.5, entity.position.y + y + 0.5
                    local hit = pick(sx, sy)
                    if hit and hit.value == value then best, bestScore = { sx, sy }, score end
                end
            end
        end
        assert(best, "No pixel of the sprite picks it")
        return best[1], best[2]
    end
    local function expectPick(kind)
        local last = picks[#picks]
        if not last then return false end
        assert(#picks == 1, "Expected one click, got " .. #picks)
        picks = {}
        assert((last.hit and last.hit.kind) == kind, ("Expected a %s pick, got %s at %d,%d"):format(
            tostring(kind), tostring(last.hit and last.hit.kind), last.x, last.y))
        return last
    end

    return function(_, now)
        started = started or now
        assert(now - started < 60, "Mouse selection check timed out at " .. phase)
        body:halt()
        if ship then ship.body:halt() end
        -- Natural traffic could drift under a click between choosing the spot and the click arriving:
        -- keep every other ship far away.
        for _, other in ipairs(traffic.ships) do
            if other ~= ship and other.body then
                other.body.position = Point(-20000, -20000)
                other.body:halt()
            end
        end
        if waitUntil and now < waitUntil then return end
        waitUntil = nil
        if phase == "start" then
            if now - started < 1 then return end
            -- Camera so that Earth sits up and left of the player, and a fixture ship up and right.
            local earth = c.galaxy.objects[128]
            body.position = Point(earth.fields.xPos + 170, earth.fields.yPos + 110)
            ship = { shipId = 128, class = traffic.rules.data.ships[128], govt = 128, aiType = 0 }
            traffic:spawn({ ship }, body.position, false)
            ship.body.position = Point(body.position.x + 160, body.position.y - 120)
            ship.controller = function() end
            panel.target, panel.ownedTarget = nil, nil
            c.setStellar(nil)
            phase, waitUntil = "ship", now + 0.5
        elseif phase == "ship" then
            local x, y = spot(ship.entity, true)
            assert(pick(x, y) and pick(x, y).value == ship, "The ship's centre is not pickable")
            request("click-ship", x, y)
            phase = "after-ship"
        elseif phase == "after-ship" then
            local last = expectPick("ship")
            if not last then return end
            assert(last.hit.value == ship and panel.target == ship and c.stellar() == nil)
            print(("MOUSE_SELECT_SHIP_OK clicked %d,%d; target %s"):format(last.x, last.y, CombatPanelRules.targetName(ship)))
            local earth = c.planets()[128].entity
            local x, y = pickableSpot(earth, c.galaxy.objects[128])
            assert(pick(x, y).kind == "stellar", "Earth is not pickable")
            request("click-planet", x, y)
            phase = "after-planet"
        elseif phase == "after-planet" then
            local last = expectPick("stellar")
            if not last then return end
            assert(c.stellar() == c.galaxy.objects[128] and panel.target == ship, "Earth click changed the wrong selection")
            print(("MOUSE_SELECT_STELLAR_OK clicked %d,%d; navigation %s, target kept"):format(last.x, last.y, c.stellar().name))
            local x, y = spot(ship.entity, false)
            assert(pick(x, y) == nil, "The ship's transparent corner is over something else")
            request("click-transparent", x, y)
            phase = "after-transparent"
        elseif phase == "after-transparent" then
            local last = expectPick(nil)
            if not last then return end
            assert(panel.target == ship and c.stellar() == c.galaxy.objects[128])
            print(("MOUSE_SELECT_MASK_OK clicked %d,%d in the sprite's box, outside its mask"):format(last.x, last.y))
            local x, y = c.flightWidth / 2 - 200, c.height / 2 + 200
            assert(pick(x, y) == nil, "The empty-space point is not empty")
            request("click-empty", x, y)
            phase = "after-empty"
        elseif phase == "after-empty" then
            local last = expectPick(nil)
            if not last then return end
            assert(panel.target == ship and c.stellar() == c.galaxy.objects[128], "Empty space changed a selection")
            print("MOUSE_SELECT_EMPTY_OK selections kept")
            -- Let the launcher finish sending the button release before the window closes.
            phase, waitUntil = "finish", now + 1
        elseif phase == "finish" then
            print("MOUSE_SELECT_LIVE_OK")
            return "done"
        end
    end
end
