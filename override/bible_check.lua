-- Windows live driver. Entry, filtering, search, and return use the real window controls.
BibleCheck = {}

local directory = assert(os.getenv("EVO_BIBLE_STATE"))
local sequence = 0
local function request(name, input, button, parent)
    local x, y = 0, 0
    if button then
        x, y = button.position.x + button.size.width / 2, button.position.y + button.size.height / 2
        if parent then x, y = x + parent.position.x, y + parent.position.y end
    end
    sequence = sequence + 1
    local path = ("%s/state-%d.txt"):format(directory, sequence)
    local file = assert(io.open(path .. ".tmp", "w"))
    file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n"):format(
        sequence, name, Kestrel.scaleFactor(), math.floor(x), math.floor(y), input or "clicks 1"))
    file:close()
    assert(os.rename(path .. ".tmp", path))
end

local function waitFor(predicate)
    while not predicate() do coroutine.yield() end
end

local function ready()
    return MainScreen.current and MainScreen.current.state().phase == "ready"
end

local function has(view, kind, id)
    for _, entry in ipairs(view.results) do
        if entry.kind == kind and (not id or entry.id == id) then return true end
    end
    return false
end

local steps = coroutine.create(function()
    waitFor(ready)
    local button = MainScreen.current.bibleButton
    waitFor(function() return not button.hidden end)
    request("title-open", nil, button)
    waitFor(function() return BibleCheck.titleDialog and BibleCheck.titleDialog.catalog end)
    local view = BibleCheck.titleDialog
    assert(view.filter and not view.pilot and not has(view, "weapon", OutfitRules.forklift.weapon))
    request("show-spoilers", nil, view.spoilers, view.layer)
    waitFor(function() return not view.filter end)
    assert(has(view, "weapon", OutfitRules.forklift.weapon) and #view.results == #view.catalog.entries
        - (view.showPort and 0 or 1))
    if os.getenv("EVO_BIBLE_PLUGIN_FIXTURE") then
        local dreadnought = assert(view.catalog.ship[139])
        assert(dreadnought.record.padded and dreadnought.record.fields.Shield == 2,
            ("Reference chose ship 139 with shield %d (padded %s)"):format(
                dreadnought.record.fields.Shield, tostring(dreadnought.record.padded)))
        assert(BibleRules.lines(dreadnought, view.catalog)[2] == "Shield capacity: 2 points.")
        print("BIBLE_PLUGIN_OK")
    end
    request("hide-spoilers", nil, view.spoilers, view.layer)
    waitFor(function() return view.filter end)
    request("title-search", "type blaze")
    waitFor(function() return view.query == "blaze" end)
    assert(has(view, "outfit") and has(view, "weapon"))
    request("weapons-tab", nil, view.tabs[4].button, view.layer)
    waitFor(function() return view.kind == "weapon" end)
    assert(has(view, "weapon") and not has(view, "outfit"))
    request("title-close", "key Escape")
    waitFor(function() return not BibleCheck.titleDialog end)
    print("BIBLE_TITLE_OK")

    request("new-pilot", "key N")
    waitFor(function() return MainScreen.current.state().phase == "new" and BibleCheck.titleDialog end)
    request("accept-pilot", "key Enter")
    waitFor(function() return BibleCheck.titleDialog and BibleCheck.titleDialog.kind == "rename" end)
    request("name-ship", "key Enter")
    waitFor(ready)
    request("enter-ship", "key E")
    waitFor(function() return MainScreen.current.state().overlay == "intro" end)
    request("skip-intro", "key Escape")
    waitFor(function() return MainScreen.current.state().overlay == "credits" end)
    request("skip-credits", "key Escape")
    waitFor(function() return MainScreen.current.state().phase == "left" end)
    request("player-info", "key P")
    waitFor(function() return BibleCheck.playerInfo end)
    local player = BibleCheck.playerInfo
    request("player-bible", nil, player.bible, player.layer)
    waitFor(function() return BibleCheck.flightDialog end)
    local flight = BibleCheck.flightDialog
    assert(flight.filter and flight.pilot and not has(flight, "weapon", OutfitRules.forklift.weapon))
    request("player-search", "type shuttle")
    waitFor(function() return flight.query == "shuttle" end)
    assert(has(flight, "ship", 128))
    request("player-bible-close", nil, flight.done, flight.layer)
    waitFor(function() return not BibleCheck.flightDialog end)
    assert(BibleCheck.playerInfo == player)
    request("player-info-close", "key Escape")
    waitFor(function() return not BibleCheck.playerInfo end)
    print("BIBLE_PLAYER_INFO_OK")
    os.exit(0)
end)

function BibleCheck.step()
    local ok, problem = coroutine.resume(steps)
    if not ok then
        io.stderr:write(debug.traceback(steps, tostring(problem)) .. "\n")
        os.exit(1)
    end
end
