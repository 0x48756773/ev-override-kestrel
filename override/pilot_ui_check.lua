local step, started, jumpWait, jumpReported = 0, nil, nil, false
local before, after, deadline = "January 31st, 2176", "February 1st, 2176", "March 1st, 2176"

local function reader(kind, id)
    local resource = Resource.Reader(Resource.Descriptor.typedIdentified(kind, id))
    assert(resource.isValid, "Missing " .. kind .. " " .. id)
    return resource
end

local function static(c)
    local strings = reader("STR#", 137)
    assert(strings:readShort() == 16)
    for _, label in ipairs(PilotCalendar.names) do assert(strings:readPStr() == label) end
    assert(reader("yëä®", 128):readSignedShort() == 150)
    local keys = reader("STR#", 129)
    assert(keys:readShort() == 128)
    for _ = 1, 43 do keys:readPStr() end
    assert(keys:readPStr() == "P")

    local function dialog(id, width, height)
        local dlog = reader("DLOG", id)
        local t, l, b, r = dlog:readSignedShort(), dlog:readSignedShort(), dlog:readSignedShort(), dlog:readSignedShort()
        assert(r - l == width and b - t == height and dlog:readShort() == 2)
        return reader("DITL", id)
    end
    assert(dialog(1014, 300, 230):readSignedShort() == -1)
    local items = dialog(1017, 376, 210)
    assert(items:readSignedShort() == 5)
    for index, rect in ipairs({ {293,181,78,25}, {4,4,121,25}, {128,4,121,25}, {251,4,121,25}, {150,249,89,25},
                               {4,33,368,146} }) do
        items:readLong()
        local t, l = items:readSignedShort(), items:readSignedShort()
        local b, r = items:readSignedShort(), items:readSignedShort()
        assert(l == rect[1] and t == rect[2] and r-l == rect[3] and b-t == rect[4], "Player Info item " .. index)
        assert(items:readByte() == (index == 6 and 0x80 or 0) and items:readByte() == 0)
    end

    assert(#c.news.commercials == 11 and #c.news.generic == 12 and #c.news.disaster == 12 and #c.trade.newsIds == 12)
    local bits = { 5, 6, 12, 13, 14, 8, 143, 159, 169, 147, 195, 213 }
    local days = { 30, 30, 30, 30, 30, 30, 30, 30, 20, 20, 25, 50 }
    local references = { "Paaren station", "the U.E.S. Earth", "world of Huron", "Emalgha people", "slave revolt",
        "trade agreement with the Miranu", "The Rock", "travel through nebulae", "New Calcutta", "ski-resort",
        "Outpost Zachit", "Council" }
    local stories = reader("STR#", 8102)
    assert(stories:readShort() == 12)
    for index, id in ipairs(c.trade.newsIds) do
        assert(id == 127 + index)
        local raw = reader("öops", id)
        assert(raw:readSignedShort() == -2 and raw:readSignedShort() == -1 and raw:readSignedShort() == 0)
        assert(raw:readSignedShort() == days[index] and raw:readSignedShort() == 0
               and raw:readSignedShort() == bits[index])
        local story = stories:readPStr()
        assert(story == c.news.disaster[index] and story:find(references[index], 1, true))
        local record = c.trade.events[id].fields
        assert(record.Stellar == -2 and record.Freq == 0 and record.Duration == days[index] and record.MissionBit == bits[index])
    end
    print("PILOT_UI_STATIC_OK (2 raw dialogs, 6 player items, 16 date strings, key 44, year offset 150, 12 matched stories)")
end

local function send(c, phase, x, y, extra)
    step = step + 1
    assert(MissionTracker.writeSaveText(string.format("%s/state-%d.txt", c.statePath, step),
        string.format("EVO-PILOT-UI\nphase %s\nscale %g\nclick %d %d\n%s\n",
            phase, Kestrel.scaleFactor(), math.floor(x), math.floor(y), extra or "")))
end

local function key(c, phase, name) send(c, phase, 0, 0, "key " .. name) end

local function click(c, phase, view, frame)
    send(c, phase, view.left + frame.x + frame.width / 2, view.top + frame.y + frame.height / 2)
end

local function portButton(c, phase, button)
    send(c, phase, button.position.x + button.size.width / 2, button.position.y + button.size.height / 2)
end

local function approach(c, id)
    local port = c.galaxy.objects[id]
    c.body:halt()
    c.body.position = Point(port.fields.xPos, port.fields.yPos)
    c.port.choose(port)
end

local function fixture(c)
    local pilot = c.pilot
    pilot.name, pilot.created, pilot.strict = "Echo Seven", "2176-01-31", true
    pilot.credits, pilot.kills, pilot.shields, pilot.armor, pilot.fuel = 41230, 6400, 90, 40, 350
    c.legal:setRecord(pilot, 128, 15)
    for index = 1, 6 do pilot.cargo[index] = index == 1 and 2 or 1 end
    pilot.outfits[153] = 1
    pilot.escorts[1] = { kind = "hired", shipId = 128, dailyFee = 42 }
    pilot.escorts[2] = { kind = "hired", shipId = 130, dailyFee = 7 }
    c.refreshStats()
    assert(pilot.tracker:accept(150, { destinationId = 144, cargoTypeId = 0, cargoRequired = 3,
        cargoProgress = 3, deadlineDay = 30, payment = 500 }))
    c.rules:refreshCargo(pilot)
    c.setNewsRandom(function() return 0 end)
    c.body:applyForce(Point(12, 0), false)
end

local function assertGeneral(c, view, date, inFlight)
    local shields = string.format("%d%%", math.floor(100 * c.pilot.shields / c.pilot.condition.maxShields))
    local target = {
        c.pilot.name, date, c.galaxy.systems[c.pilot.systemId].name,
        select(2, c.legal:status(c.pilot, c.pilot.systemId)), "Dangerous", shields,
        inFlight and "70% (3 jumps)" or nil, "Yes", "49 credits/day",
    }
    for index, row in ipairs(view.rows.general) do
        if target[index] then assert(row[2] == target[index], row[1] .. " is " .. row[2]) end
    end
    local armor = string.format("%d%%", math.floor(100 * c.pilot.armor / c.pilot.condition.maxArmor))
    local ship = { "Shuttle", "Shuttle", "120°/sec", "78.3 px/s²", "60 px/s", c.pilot.days == 1 and "41,132" or inFlight and "41,230" or "41,181", armor,
        tostring(c.legal:record(c.pilot, c.pilot.systemId)), Difficulty.name(c.pilot) }
    for index, row in ipairs(view.shipRows) do assert(row[2] == ship[index], row[1] .. " is " .. row[2]) end
end

-- The hired escorts must live until Escort Pay is read after the jump: one was lost to stray fire now and then in
-- Sol. A jump builds new ships for them, so this runs every frame, not once at the launch.
local hiredCount
local function protectEscorts(c)
    for _, ship in ipairs(c.traffic.ships) do
        if ship.playerEscort and ship.condition then ship.condition.immune = true end
    end
    local count = 0
    for _, escort in pairs(c.pilot.escorts) do if escort.kind == "hired" then count = count + 1 end end
    if hiredCount and count < hiredCount then
        print(("PILOT_UI_ESCORT_LOST at step %d, system %d, warp %s, %d left, %d ships"):format(step, c.pilot.systemId,
            tostring(c.warp() ~= nil), count, #c.traffic.ships))
    end
    hiredCount = count
end

function checkPilotUI(mode, now, c)
    local pilot, port = c.pilot, c.port.view()
    if mode == "restore" then
        assert(port and port.object.id == 129 and pilot.days == 1 and PilotCalendar.current(pilot) == after)
        assert(pilot.activePriceEvents[128].endDay == 30 and pilot.tracker:isSet(5))
        local pages = PilotNews.select(c.news, c.trade, pilot, function() return 1 end)
        assert(pages[1].id == 128 and pages[1].text == c.news.disaster[1])
        assert(MissionTracker.readSaveText(c.path) == PilotSave.encode(pilot))
        print("PILOT_UI_COLD_RESTORE_OK")
        return "done"
    end
    assert(mode == "live")
    assert(c.traffic, "The check needs the traffic to protect its escorts")
    started = started or now
    assert(now - started < 145, "Pilot UI check timed out at step " .. step)
    local view, kind = c.view()
    local map = c.map()
    local frame = PilotDialogs.infoItems
    if step >= 1 and step <= 22 then protectEscorts(c) end
    if step == 0 then
        static(c)
        fixture(c)
        key(c, "flight", "P")
    elseif step == 1 and kind == "player" then
        assert(not port and c.body.speed == 0)
        assertGeneral(c, view, before, true)
        assert(c.hud() == before)
        click(c, "general", view, view.itemFrames[frame.cargo])
    elseif step == 2 and view and view.tab == "cargo" then
        for id = 1, 6 do assert(view.rows.cargo[id][2] == pilot.cargo[id] .. " t") end
        assert(view.rows.cargo[7][2] == "3 t" and view.rows.cargo[8][2] == "31 t" and view.rows.cargo[9][2] == "3 t")
        click(c, "cargo", view, view.itemFrames[frame.extras])
    elseif step == 3 and view and view.tab == "extras" then
        assert(#view.rows.extras == 2 and view.rows.extras[1][1] == "Blaze Cannon"
               and view.rows.extras[2][1] == "External Fuel Tank" and view.rows.extras[2][2] == "1")
        click(c, "extras", view, view.doneFrame)
    elseif step == 4 and not view then
        assert(c.body.velocity.x == 12 and c.body.velocity.y == 0 and c.body.speed == 12,
            "Flight velocity and speed were not restored")
        approach(c, 128)
        key(c, "land-earth", "L")
    elseif step == 5 and port then
        assert(port.object.id == 128)
        key(c, "port", "P")
    elseif step == 6 and kind == "player" then
        assertGeneral(c, view, before)
        print("PILOT_UI_INFO_OK (P in flight and in port, three tabs, pilot figures and resumed flight)")
        click(c, "port-done", view, view.doneFrame)
    elseif step == 7 and not view then
        port.barOffer = nil
        portButton(c, "bar", port.bar)
    elseif step == 8 and kind == "bar" then
        click(c, "news", view, view.itemFrames[MissionDialogs.barItems.news])
    elseif step == 9 and kind == "news" then
        assert(#view.pages == 2 and view.story.text == c.news.generic[1])
        click(c, "bulletin", view, view.doneFrame)
    elseif step == 10 and kind == "bar" then
        assert(pilot.tracker.state:apply({ 5 }))
        click(c, "story", view, view.itemFrames[MissionDialogs.barItems.news])
    elseif step == 11 and kind == "news" then
        assert(#view.pages == 3 and view.story.id == 128 and view.story.text == c.news.disaster[1])
        assert(pilot.activePriceEvents[128].endDay == 30)
        click(c, "disaster", view, view.nextFrame)
    elseif step == 12 and kind == "news" and view.page == 2 then
        assert(view.story.text == c.news.generic[1])
        click(c, "generic", view, view.nextFrame)
    elseif step == 13 and kind == "news" and view.page == 3 then
        assert(view.story.text == c.news.commercials[1])
        click(c, "commercial", view, view.doneFrame)
    elseif step == 14 and kind == "bar" then
        print("PILOT_UI_NEWS_OK (Earth Holo-Vid, triggered Paaren story, generic news and commercial)")
        click(c, "bar-done", view, view.itemFrames[MissionDialogs.barItems.leave])
    elseif step == 15 and not view then
        key(c, "launch", "Enter")
    elseif step == 16 and not port then
        -- A screen check: Sol's traffic keeps fighting through the jump now, and a stray UE shot aimed at a
        -- Voinian once destroyed the Shuttle before it arrived. The player is immune until the jump ends.
        pilot.condition.immune = true
        c.body.position = Point(0, 1280)
        c.route({ 129 })
        key(c, "jump", "J")
    elseif step == 17 and (pilot.systemId ~= 129 or c.warp()) then
        -- Still jumping: report why if the jump hasn't arrived after 20 s (it once timed out without a trace).
        jumpWait = jumpWait or now
        if now - jumpWait > 20 and not jumpReported then
            jumpReported = true
            local condition = pilot.condition
            print(("PILOT_UI_JUMP_WAIT system %d, warp %s, fuel %s, pool %s, dying %s, ships %d"):format(pilot.systemId,
                tostring(c.warp() ~= nil), tostring(pilot.fuel), tostring(condition and condition.pool),
                tostring(condition and condition.dying), #c.traffic.ships))
        end
    elseif step == 17 then
        pilot.condition.immune = nil
        assert(pilot.days == 1 and c.hud() == after)
        key(c, "map", "M")
    elseif step == 18 and map then
        assert(map.text.date.text == after)
        key(c, "map-date", "Escape")
    elseif step == 19 and not map then
        key(c, "missions", "I")
    elseif step == 20 and kind == "info" then
        local mission = assert(view.missions[1])
        assert(mission.id == 150 and mission.deadlineDay == 30)
        assert(view.date == after and view.briefText:find(deadline, 1, true)
               and PilotCalendar.current({ created = pilot.created, days = mission.deadlineDay }) == deadline)
        click(c, "deadline", view, view.itemFrames[MissionDialogs.infoItems.done])
    elseif step == 21 and not view then
        key(c, "after-jump", "P")
    elseif step == 22 and kind == "player" then
        assertGeneral(c, view, after)
        click(c, "player-date", view, view.doneFrame)
    elseif step == 23 and not view then
        approach(c, 129)
        key(c, "land-centauri", "L")
    elseif step == 24 and port then
        assert(port.object.id == 129)
        portButton(c, "computer", port.missions)
    elseif step == 25 and kind == "select" then
        assert(view.date == after and c.hud() == after)
        click(c, "select-date", view, view.itemFrames[MissionDialogs.selectItems.leave])
    elseif step == 26 and not view then
        local saved = assert(c.decode(assert(MissionTracker.readSaveText(c.path))))
        assert(saved.portId == 129 and saved.activePriceEvents[128].endDay == 30)
        print("PILOT_UI_DATE_OK (Jan 31 to Feb 1 via J, HUD, map, General and both mission dialogs, March 1 deadline)")
        print("PILOT_UI_LANDING_SAVE_OK")
        return "done"
    end
end
