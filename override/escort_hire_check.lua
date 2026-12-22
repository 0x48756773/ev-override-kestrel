EscortHireCheck = {}

function EscortHireCheck.new(c)
    local directory = assert(os.getenv("EVO_HIRE_ESCORT_STATE"))
    local traffic, pilot, body = c.traffic, c.pilot, c.body
    local sequence = 0
    local function request(phase, x, y, key)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n"):format(sequence, phase, Kestrel.scaleFactor(),
            math.floor(x or 0), math.floor(y or 0), key and "key " .. key or "clicks 1"))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function item(phase, view, index)
        local frame = view.itemFrames[index]
        request(phase, view.left + frame.x + frame.width / 2, view.top + frame.y + frame.height / 2)
    end
    local function waitFor(predicate, label)
        for _ = 1, 2400 do
            local result = predicate()
            if result then return result end
            coroutine.yield()
        end
        error("Timed out waiting for " .. label)
    end
    local function dialog(kind)
        return waitFor(function()
            local view, active = c.dialog()
            if kind == active then return view end
        end, kind)
    end
    local function approach(stellar)
        body:halt()
        body.position = Point(stellar.fields.xPos, stellar.fields.yPos)
        traffic.panel.target = nil
        c.select(stellar)
    end
    local function escort(id)
        for _, ship in ipairs(traffic.ships) do
            if ship.escortId == id and ship.playerEscort then return ship end
        end
    end
    local steps = coroutine.create(function()
        local earth, centauri = c.galaxy.objects[128], c.galaxy.objects[129]
        pilot.credits = 2000000
        pilot.condition.immune = true
        approach(earth)
        request("land-earth", nil, nil, "L")
        local port = waitFor(c.port, "Earth spaceport")
        assert(port.object == earth)
        port.barOffer = nil
        local button = port.bar
        request("open-bar", button.position.x + button.size.width / 2, button.position.y + button.size.height / 2)
        item("open-hire", dialog("bar"), MissionDialogs.barItems.escort)
        local hire = dialog("hire")
        local chosen = assert(hire.offers[1])
        assert(chosen.id == 128, "Expected Earth's first hire to be a Shuttle")
        local price, fee = EscortHireRules.terms(chosen, earth)
        assert(price > 0 and fee > 0 and chosen.fields.Fuel >= Hyperspace.fuelPerJump)
        -- WP6.28: the original's shipyard dialog in hire mode, opening with nothing selected and no Select.
        assert(hire.dialog.interfaceList == 1004 and hire.hiring and not hire.selected and hire.buy.hidden,
            "Hire An Escort should open the shipyard dialog with nothing selected")
        local cell = assert(Shipyard.cellFrame(hire, chosen.id))
        request("select-shuttle", hire.left + cell.x + cell.width / 2, hire.top + cell.y + cell.height / 2)
        waitFor(function() return hire.selected == chosen.id end, "Shuttle selected")
        local _, tour = Shipyard.description(chosen, true)
        assert(tour and hire.figures.price == price and not hire.buy.hidden, "Expected the tour and Hiring Price")
        print("HIRE_ESCORT_SHIPYARD_OK", hire.dialog.interfaceList, price)
        item("hire-shuttle", hire, Shipyard.items.buy)
        local bar = dialog("bar")
        local id = assert(EscortHireRules.hiredIds(pilot)[1])
        local saved = assert(c.savedPilot())
        assert(saved.escorts[id].shipId == chosen.id and saved.escorts[id].dailyFee == fee)
        assert(saved.credits == 2000000 - price and pilot.credits == saved.credits)
        print("HIRE_ESCORT_ROSTER_OK", price, fee)
        item("leave-bar", bar, MissionDialogs.barItems.leave)
        waitFor(function() return not c.dialog() end, "bar closed")
        request("launch-earth", nil, nil, "Enter")
        local launched = waitFor(function() return escort(id) end, "escort at launch")
        assert(launched.ai.leader == 0 and launched.ai.ai == 6)
        local function jump(target, phase)
            body:halt()
            body.position = Point(0, 1280)
            c.route({ target })
            request(phase, nil, nil, "J")
            waitFor(function() return pilot.systemId == target and not c.warp() end, "jump to " .. target)
            local followed = assert(escort(id), "Escort did not follow")
            assert(followed.ai.leader == 0 and followed.ai.ai == 6)
            local expectedFuel = chosen.fields.Fuel - (OriginalBehaviour.isFixed("escortFreeJump") and 100 or 0)
            assert(followed.fuel == expectedFuel, ("Escort fuel %s, expected %s"):format(followed.fuel, expectedFuel))
            return followed
        end
        jump(129, "jump-centauri")
        assert(pilot.credits == saved.credits - fee)
        approach(centauri)
        request("land-centauri", nil, nil, "L")
        waitFor(c.port, "First Centauri")
        assert(pilot.credits == saved.credits - fee * 2 and assert(c.savedPilot()).credits == pilot.credits)
        request("launch-centauri", nil, nil, "Enter")
        waitFor(function() return escort(id) end, "escort after refueling")
        local followed = jump(128, "jump-sol")
        assert(pilot.days >= 2 and pilot.credits == saved.credits - fee * 3)
        print("HIRE_ESCORT_JUMPS_AND_FEES_OK", pilot.days, fee * 3)
        followed.body:halt()
        followed.body.position = Point(body.position.x + 100, body.position.y)
        followed.controller = function() end
        for _, ship in ipairs(traffic.ships) do
            if ship ~= followed then ship.body.position = Point(body.position.x + 2000, body.position.y) end
        end
        traffic.panel.target = nil
        request("target-escort", nil, nil, "Option+Tab")
        waitFor(function() return traffic.panel.target == followed end, "escort target")
        request("hail-escort", nil, nil, Preferences.keyName("hail"))
        local view = waitFor(function()
            if traffic.comms.session and traffic.comms.session.ship == followed then return traffic.comms.view end
        end, "escort comms")
        assert(traffic.comms.session.state.dismiss)
        item("dismiss-escort", view, 2)
        waitFor(function() return not pilot.escorts[id] end, "dismissal")
        assert(not followed.playerEscort and followed.ai.leader == -1 and not assert(c.savedPilot()).escorts[id])
        item("close-comms", view, 1)
        waitFor(function() return not traffic.comms.view end, "comms closed")
        print("HIRE_ESCORT_DISMISS_OK")
    end)
    return function()
        local ok, problem = coroutine.resume(steps)
        assert(ok, problem)
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
