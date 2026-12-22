ExtrasCheck = {}

local function requestWriter()
    local directory = assert(os.getenv("EVO_EXTRAS_STATE"))
    local sequence = 0
    return function(phase, x, y, input)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n"):format(sequence, phase,
            Kestrel.scaleFactor(), math.floor(x or 0), math.floor(y or 0), input or "clicks 1"))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
end

-- install(step): the Main Screen's per-frame hook (WP6.1).
function ExtrasCheck.title(scene, showing, install)
    local request = requestWriter()
    local phase = 0
    install(function()
        -- X works once the splash has gone and the Main Screen has opened.
        if phase == 0 and MainScreen.current and MainScreen.current.state().phase == "ready" then
            request("open-haikus", nil, nil, "key X")
            phase = 1
        elseif phase == 1 and showing() then
            request("haikus", 416, 312)
            phase = 2
        elseif phase == 2 and not showing() then
            print("HAIKUS_LIVE_OK")
            os.exit(0)
        end
    end)
end

function ExtrasCheck.flight(c)
    local request = requestWriter()
    local function item(name, view, id)
        local f = view.itemFrames[id]
        request(name, view.left + f.x + f.width / 2, view.top + f.y + f.height / 2)
    end
    local function button(name, button)
        request(name, button.position.x + button.size.width / 2, button.position.y + button.size.height / 2)
    end
    local function waitFor(predicate)
        while not predicate() do coroutine.yield() end
    end
    local pilot = c.pilot
    local steps = coroutine.create(function()
        pilot.credits = 50000
        c.land(128)
        button("earth-exchange", c.port().exchange)
        waitFor(c.exchange)
        local view = c.exchange()
        item("select-tourists-buy", view, 11)
        waitFor(function() return view.rows[view.selected].commodity == 130 end)
        item("buy-tourists", view, CommodityExchange.items.buy)
        waitFor(function() return pilot.cargo[130] end)
        local tons = pilot.cargo[130]
        assert(c.readSave().cargo[130] == tons and pilot.credits == 50000 - tons * 600)
        item("tourists-earth", view, CommodityExchange.items.leave)
        waitFor(function() return not c.exchange() end)
        c.launch()
        c.land(158)
        button("new-rome-exchange", c.port().exchange)
        waitFor(c.exchange)
        view = c.exchange()
        item("select-tourists-sell", view, 10)
        waitFor(function() return view.rows[view.selected].commodity == 130 end)
        item("sell-tourists", view, CommodityExchange.items.sell)
        waitFor(function() return not pilot.cargo[130] end)
        assert(not c.readSave().cargo[130] and pilot.credits == 50000 - tons * 600 + tons * 937)
        item("tourists-new-rome", view, CommodityExchange.items.leave)
        waitFor(function() return not c.exchange() end)
        print("TOURISTS_LIVE_OK", tons)

        -- No mission offer in front of the bar: the check plays the slot machine.
        c.port().barOffer = nil
        button("spaceport-bar", c.port().bar)
        waitFor(function() return select(2, c.dialog()) == "bar" end)
        view = c.dialog()
        item("open-slots", view, MissionDialogs.barItems.gamble)
        local frames = 0
        waitFor(function()
            frames = frames + 1
            assert(frames < 600, "No slot machine; dialog " .. tostring(select(2, c.dialog())) .. ", credits "
                .. pilot.credits .. ", bar actions " .. #(view.actions or {}))
            return select(2, c.dialog()) == "slots"
        end)
        view = c.dialog()
        local before = pilot.credits
        item("bet", view, 4)
        waitFor(function() return view.result end)
        assert(pilot.credits == before - 1000 + view.payout and c.readSave().credits == pilot.credits)
        request("slots", nil, nil, "key Enter")
        waitFor(function() return select(2, c.dialog()) == "bar" end)
        item("leave-bar", c.dialog(), MissionDialogs.barItems.leave)
        waitFor(function() return not c.dialog() end)
        print("SLOTS_LIVE_OK", view.payout, table.concat(view.symbols, " "))

        local cloak
        for id, outfit in pairs(c.outfits.outfits) do
            if outfit.fields.ModType == 17 or outfit.fields.ModType2 == 17 then cloak = id; break end
        end
        assert(cloak)
        pilot.outfits[cloak] = 1
        c.applyStats()
        c.launch()
        -- Ships fight around New Rome, and a stray hit ends the cloak (as in the original; the unit test covers
        -- it). The check clears the ships and shots near the player first.
        for index = #c.traffic.ships, 1, -1 do c.traffic:remove(c.traffic.ships[index]) end
        c.weapons:clear()
        local fuel = pilot.fuel
        request("engage-cloak", nil, nil, "key U")
        waitFor(function() return pilot.playerCloaked end)
        assert(c.cloak.on.playingCount > 0 and pilot.shields == 0)
        local frames = 0
        waitFor(function()
            frames = frames + 1
            assert(pilot.playerCloaked, "Something ended the cloak")
            assert(frames < 300, ("Cloak stalled: opacity %.2f fuel %s/%s"):format(c.cloak.opacity, pilot.fuel, fuel))
            return c.cloak.opacity < 0.01 and pilot.fuel < fuel
        end)
        -- A cloaked player can't fire.
        local made = c.weapons.totals.launched + c.weapons.totals.beams
        for _ = 1, 30 do c.weapons:step(true, true, nil, nil, false, false); coroutine.yield() end
        assert(c.weapons.totals.launched + c.weapons.totals.beams == made and pilot.playerCloaked)
        request("cloak", nil, nil, "key U")
        waitFor(function() return not pilot.playerCloaked end)
        assert(c.cloak.off.playingCount > 0)
        waitFor(function() return c.cloak.opacity == 1 end)
        print("CLOAK_LIVE_OK", pilot.fuel, tostring(pilot.playerCloaked))
    end)
    return function()
        local ok, issue = coroutine.resume(steps)
        if not ok then error(debug.traceback(steps, issue), 0) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
