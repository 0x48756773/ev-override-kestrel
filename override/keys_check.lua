-- WP6.37 live check (run.ps1 -KeysCheck), in Sol: the flight keys by real key presses, the Jump key's messages, a mission
-- whose deadline passes in a jump, the cloak's colours, and self-destruct, first cancelled and then to the end.
-- The launcher presses the keys and takes the pictures: EVO_KEYS_STATE holds one file for each.
KeysCheck = {}

function KeysCheck.new(c)
    local weapons, traffic, body, pilot = c.weapons, c.traffic, c.body, c.pilot
    local comms, panel, messages, keys = traffic.comms, traffic.panel, traffic.messages, FlightKeys.current
    local directory, sequence = assert(os.getenv("EVO_KEYS_STATE")), 0
    local function wait(predicate) while not predicate() do coroutine.yield() end end
    -- Waits for something the last request brings about, for a few seconds of real time.
    local function expect(what, predicate, seconds)
        local stop = os.time() + (seconds or 20)
        wait(function() return predicate() or os.time() > stop end)
        assert(predicate(), "Waited for " .. what .. "; the status line has " .. tostring(comms.noticeText))
    end
    local function notice(text, seconds)
        expect(("%q"):format(text), function() return comms.noticeText and comms.noticeText:find(text, 1, true) end, seconds)
    end
    local function frames(n)
        local stop = weapons.counter + n
        wait(function() return weapons.counter >= stop end)
    end
    local function ask(name, line)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint 3 3\n%s\n"):format(sequence, name, Kestrel.scaleFactor(), line))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function capture(name, pause)
        ask(name, "clicks 1")
        if pause then traffic:setPaused(true) end
        local stop = os.time() + 3
        wait(function() return os.time() >= stop end)
        if pause then traffic:setPaused(false) end
    end
    local function alone()
        traffic.pending = {}
        for index = #traffic.ships, 1, -1 do traffic:remove(traffic.ships[index], false) end
    end
    local function place(x, y)
        body.position = Point(x, y)
        body:halt()
    end
    local function other(dx, dy, hostile)
        local ship = { shipId = 128, class = traffic.rules.data.ships[128], govt = -1, aiType = 0 }
        traffic:spawn({ ship }, body.position, false)
        ship.body.position = Point(body.motion.x + dx, body.motion.y + dy)
        ship.body:halt()
        ship.condition.immune = true
        ship.controller = function(s) s.body:halt(); s.hostileToPlayer = hostile end
        ship.hostileToPlayer = hostile
        return ship
    end

    local steps = coroutine.create(function()
        wait(function() return not c.port() and not c.warp() and traffic.system and weapons.epoch == traffic.epoch end)
        pilot.condition.immune = true
        messages.tips = FlightMessageRules.done
        alone()
        place(0, 1500)
        body.rotation = Angle(270) -- up
        local sol = traffic.system
        local fixed = OriginalBehaviour.mode() == "fixed"

        -- Autopilot (A) turns the ship to its target, and Closest Target (R) takes the nearest hostile or, with Alt, any ship.
        local friend, near, far = other(60, 0, false), other(140, 0, true), other(260, 0, true)
        panel.target = far
        local before = body.motion.heading
        assert(before == 0, "Heading " .. before)
        ask("face-key", "keys A")
        expect("the ship to turn", function() return body.motion.heading > 0 and body.motion.heading <= 90 end)
        frames(10)
        ask("closest-key", "keys R")
        expect("the nearest hostile", function() return panel.target == near end)
        ask("any-key", "keys Option+R")
        expect("the nearest ship", function() return panel.target == friend end)
        panel.target = nil
        panel.secondary = 128
        ask("safety-key", "keys S")
        expect("no secondary weapon", function() return panel.secondary == nil end)
        print("KEYS_TARGET_OK turned " .. body.motion.heading)

        -- Nav Off (N) clears the route and the planet; Hyper Mode (H) brings the route back.
        alone()
        local first = sol.navDefaults[1]
        local quiet
        for _, link in ipairs(sol.links) do
            if StarMap.linked(c.galaxy, sol.id, link.systemId, pilot.tracker.state) then quiet = math.min(quiet or link.systemId, link.systemId) end
        end
        quiet = c.galaxy.systems[assert(quiet)]
        -- WP6.38: the panel's navigation well follows the keys.
        local function shows(mode, destination)
            expect("the panel to show " .. mode .. " / " .. destination, function()
                return panel.readouts.mode.text == mode and panel.readouts.destination.text == destination
            end)
        end
        shows("Nav System Off", "")
        c.setRoute({ quiet.id })
        local hidden = CombatPanelRules.systemName(quiet, pilot.explored)
        shows("Hyperspace", hidden)
        ask("stellar-key", "keys F1")
        shows("Stellar Navigation", first.name)
        assert(c.stellar() == first and c.route[1] == quiet.id, "A planet's key lost the route")
        -- WP6.39: the first press of L asks, from any distance. Final clearance comes near the planet, and then L lands.
        ask("ask-key", "keys L")
        notice("Begin initial approach.")
        ask("far-key", "keys L")
        notice("You’re too far away to land on this planet.")
        place(first.fields.xPos + 200, first.fields.yPos)
        notice("leared to land")
        assert(CommunicationsRules.cleared(comms.clearance, first.id, traffic.epoch, comms.frame))
        place(first.fields.xPos, first.fields.yPos)
        ask("land-key", "keys L")
        expect("the spaceport", function() return c.port() and c.port().object == first end)
        ask("leave-key", "keys Enter")
        expect("the take-off", function() return not c.port() end)
        wait(function() return weapons.epoch == traffic.epoch end)
        pilot.condition.immune = true
        alone()
        shows("Hyperspace", hidden)
        expect("the clearance to end with the landing", function() return not comms.clearance end)
        -- Beside the planet, one press asks and the answer is final.
        place(first.fields.xPos, first.fields.yPos)
        ask("near-key", "keys L")
        notice("leared to land")
        assert(not c.port(), "The first press landed")
        print("KEYS_CLEARANCE_OK")
        place(0, 1500)
        -- A full panel: cargo, a mission's papers, a launcher and a target.
        local money, hold = pilot.credits, pilot.cargo
        pilot.credits, pilot.cargo = 1234567, { [1] = 4, [3] = 2, [6] = 1 }
        pilot.weaponState = { weapons = { [130] = 1 }, ammunition = { [130] = 7 } }
        panel.secondary = 130
        panel.target = other(90, -60, false)
        panel.target.govt = 128
        expect("the cargo", function() return panel.readouts.credits.text == "1.23M" and panel.readouts.targetStatus.text == "Shield: 100%"
            and panel.readouts.affiliation.text == "U. Earth" end)
        pilot.fuel = 250
        capture("panel-full", true)
        local pool = pilot.condition.pool
        pilot.condition.pool = -math.floor(pilot.condition.maxArmor / 3)
        panel.target.condition.pool = -1
        expect("no shields", function() return panel.readouts.targetStatus.text == "Shields Down" end)
        capture("panel-armor", true)
        pilot.condition.pool, pilot.credits, pilot.cargo, pilot.weaponState, pilot.fuel = pool, money, hold, nil, 400
        panel.secondary, panel.target = nil, nil
        alone()
        ask("nav-off-key", "keys N")
        expect("no route", function() return not c.route[1] and not c.stellar() end)
        shows("Nav System Off", "")
        c.setStellar(first)
        shows("Stellar Navigation", first.name)
        ask("hyper-mode-key", "keys H")
        expect("the route", function() return c.route[1] == quiet.id and not c.stellar() end)
        shows("Hyperspace", hidden)
        print("KEYS_PANEL_OK")
        ask("preferences-key", "keys F10")
        expect("Preferences", function() return Preferences.ui.view end)
        capture("preferences")
        ask("cancel-key", "keys Escape")
        expect("flight", function() return not Preferences.ui.view end)
        print("KEYS_NAV_OK")

        -- The Jump key: too close, too little fuel, and a jump that ends a mission's time.
        place(200, 200)
        pilot.fuel = 400
        ask("close-key", "keys J")
        notice(FlightMessageRules.tooClose)
        place(3000, 0)
        pilot.fuel = 10
        ask("fuel-key", "keys J")
        notice(FlightMessageRules.noFuel)
        assert(not c.warp())
        local mission
        for id, record in pairs(c.missions.missions) do
            if (record.fields.FailText or -1) < 128 and record.fields.CompGovt < 0 then mission = math.min(mission or id, id) end
        end
        local instance = assert(pilot.tracker:accept(assert(mission), { destinationId = 128, deadlineDay = pilot.days, cargoRequired = 0, payment = 1 }))
        pilot.fuel = 400
        ask("jump-key", "keys J")
        expect("the jump", function() return c.warp() end)
        expect("the arrival", function() return not c.warp() and traffic.system == quiet end, 60)
        notice(FlightMessageRules.timeLimit, 3)
        assert(pilot.tracker:status(instance) ~= "active")
        print("KEYS_JUMP_OK")

        -- The cloak colours the screen (the picture shows it) and leaves the ship alone.
        wait(function() return weapons.epoch == traffic.epoch end)
        alone()
        place(first.fields.xPos, first.fields.yPos + 200)
        for id, outfit in pairs(c.outfits.outfits) do
            if outfit.fields.ModType == 17 or outfit.fields.ModType2 == 17 then pilot.outfits[id] = 1; break end
        end
        c.applyStats()
        assert(Renderer.setScreenTint, "This engine can't tint the screen")
        ask("cloak-key", "keys U")
        expect("the cloak", function() return pilot.playerCloaked and traffic.cloak.tinted end)
        capture("cloak", true)
        ask("uncloak-key", "keys U")
        expect("no cloak", function() return not pilot.playerCloaked and not traffic.cloak.tinted end)
        print("KEYS_CLOAK_OK")

        -- Self-destruct: a short press of Shift+D is called off, at once with Bugs fixed and at the end without.
        alone()
        local armor = pilot.condition.armor
        ask("destruct-key", "keys Shift+D")
        if fixed then
            expect("the sequence", function() return keys.sequence end)
            notice(FlightKeyRules.destructCancelled, 5)
        else
            notice(FlightKeyRules.destructStarted)
            notice("Self-destruct in 10 seconds.")
            notice(FlightKeyRules.destructCancelled)
        end
        assert(not keys.sequence and pilot.condition.armor == armor and not pilot.condition.dying)
        frames(45)
        keys.destructHeld = function() return true end
        notice("Self-destruct in 5 seconds.")
        capture("destruct", true)
        notice(FlightKeyRules.destructEnd)
        assert(pilot.condition.dying and pilot.armor == 0)
        print("KEYS_DESTRUCT_OK")
        print("KEYS_LIVE_OK")
    end)

    return function()
        if coroutine.status(steps) == "dead" then return "done" end
        local ok, problem = coroutine.resume(steps)
        if not ok then error(problem, 0) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
