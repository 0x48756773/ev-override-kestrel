-- WP6.34 live check (run.ps1 -MessagesCheck), on a new pilot in Sol: the tips in their order, take-off, arrival and buoy
-- messages over two real jumps, Shift+K, Alt+K and the pods, a jettisoned mission, and the radar's arrow and blinking target.
-- The launcher takes the pictures and presses the key: EVO_MESSAGES_STATE holds one file for each.
MessagesCheck = {}

function MessagesCheck.new(c)
    local weapons, traffic, body, pilot = c.weapons, c.traffic, c.body, c.pilot
    local comms, panel, messages, pods = traffic.comms, traffic.panel, traffic.messages, weapons.pods
    local directory, sequence = assert(os.getenv("EVO_MESSAGES_STATE")), 0
    local function wait(predicate) while not predicate() do coroutine.yield() end end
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
    local function capture(name)
        ask(name, "clicks 1")
        traffic:setPaused(true)
        local stop = os.time() + 3
        wait(function() return os.time() >= stop end)
        traffic:setPaused(false)
    end
    local function alone()
        traffic.pending = {}
        for index = #traffic.ships, 1, -1 do traffic:remove(traffic.ships[index], false) end
    end
    local function place(x, y)
        body.position = Point(x, y)
        body:halt()
    end
    -- Waits up to a few seconds of flight for a message with this text.
    local function notice(text, limit)
        local stop = weapons.counter + (limit or 200)
        wait(function() return comms.noticeText and comms.noticeText:find(text, 1, true) or weapons.counter > stop end)
        assert(comms.noticeText and comms.noticeText:find(text, 1, true), ("No %q, but %q"):format(text, tostring(comms.noticeText)))
    end
    local function kinds()
        local list = {}
        for index = 3, panel.blipCount, 4 do list[panel.currentBlips[index]] = (list[panel.currentBlips[index]] or 0) + 1 end
        return list
    end

    local steps = coroutine.create(function()
        wait(function() return not c.port() and not c.warp() and traffic.system and weapons.epoch == traffic.epoch end)
        pilot.condition.immune = true
        body:halt()
        alone()
        local sol = traffic.system
        local first = sol.navDefaults[1]

        -- Tips.
        notice("Welcome to EV Override")
        assert(comms.noticeText:find(first.name, 1, true) and comms.noticeText:find("‘" .. Preferences.keyName("land") .. "’", 1, true))
        capture("tip")
        c.jumpKey()
        notice("You have to select a destination")
        c.open(first)
        wait(function() return c.port() end)
        c.launch()
        wait(function() return not c.port() end)
        notice("Now you should probably hyperspace")
        place(1500, 0)
        notice("beyond safe hyperspace range")
        place(2300, 0)
        notice("nothing to find out here")
        print("MESSAGES_TIPS_OK")

        -- The arrow: beyond 2,650 px, two draws in three, and not with a jump plotted.
        local interference = sol.fields.Interference
        sol.fields.Interference = 0 -- static would hide the target
        frames(16)
        assert(not kinds().arrow)
        place(3000, 0)
        alone()
        local shown, hidden = 0, 0
        for _ = 1, 90 do
            frames(1)
            if kinds().arrow then shown = shown + 1 else hidden = hidden + 1 end
        end
        assert(shown > 45 and shown < 75 and hidden > 20, ("The arrow showed %d of 90 steps"):format(shown))
        wait(function() return kinds().arrow end)
        capture("arrow")
        -- A target blinks between its own colour and the selection's.
        local ship = { shipId = 128, class = traffic.rules.data.ships[128], govt = -1, aiType = 0 }
        traffic:spawn({ ship }, body.position, false)
        ship.controller = function(s) s.body:halt() end
        ship.body.position = Point(3300, 200)
        ship.body:halt()
        ship.condition.immune = true
        panel.target = ship
        local plain, lit = 0, 0
        for _ = 1, 90 do
            frames(1)
            local list = kinds()
            if list.selected or list.selectedIff then lit = lit + 1 else plain = plain + 1 end
        end
        assert(plain > 45 and lit > 20, ("The target blinked %d of 90 steps"):format(lit))
        wait(function() return kinds().selected or kinds().selectedIff end)
        capture("target")
        panel.target = nil

        -- Around Earth: all green, then sizes with the density scanner, then colours with the IFF decoder.
        alone()
        place(first.fields.xPos, first.fields.yPos + 150)
        local heavy
        for id, class in pairs(traffic.rules.data.ships) do
            if class.fields.Mass >= 100 and class.fields.Mass < 32000 and (not heavy or id < heavy) then heavy = id end
        end
        for index, id in ipairs({ 128, heavy, 128, heavy }) do
            local s = { shipId = id, class = traffic.rules.data.ships[id], govt = -1, aiType = 0 }
            traffic:spawn({ s }, body.position, false)
            s.controller = function(other) other.body:halt() end
            s.body.position = Point(body.motion.x + index * 320 - 160, body.motion.y - 700)
            s.body:halt()
            s.condition.immune = true
            s.hostileToPlayer = index > 2
        end
        local function look(density, iff, name)
            local fit = pilot.outfits
            pilot.outfits = setmetatable({}, { __index = fit })
            for id, count in pairs(fit) do pilot.outfits[id] = count end
            pilot.outfits[155], pilot.outfits[156] = density and 1 or nil, iff and 1 or nil
            c.applyStats()
            frames(2)
            for index, s in ipairs(traffic.ships) do s.hostileToPlayer = index > 2 end
            frames(1)
            local found, sizes, blips = {}, {}, panel.currentBlips
            for index = 1, panel.blipCount, 4 do found[blips[index + 2]], sizes[blips[index + 3]] = true, true end
            capture(name)
            pilot.outfits = fit
            c.applyStats()
            return found, sizes
        end
        local colours, sizes = look(false, false, "radar-plain")
        for kind in pairs(colours) do assert(kind == "ship" or kind == "player", "Not all green: " .. kind) end
        assert(sizes[1] and sizes[4], "Dots for ships and rings for planets")
        colours, sizes = look(true, false, "radar-density")
        for kind in pairs(colours) do assert(kind == "ship" or kind == "player", "Not all green: " .. kind) end
        assert(sizes[1] and sizes[2] and sizes[4], "The scanner's sizes")
        colours = look(true, true, "radar-iff")
        assert(colours.stellar and colours.hostile and colours.neutral and colours.playerIff and not colours.ship and not colours.player)
        sol.fields.Interference = interference
        alone()
        print("MESSAGES_RADAR_OK")

        -- Two jumps: to a system with no buoy (all of Sol's neighbours have one), and back to Sol, which has one.
        local quiet
        for id, system in pairs(c.systems) do
            if system.fields.Message == -1 and system.navDefaults[1] and (not quiet or id < quiet.id) then quiet = system end
        end
        assert(quiet, "No system without a buoy")
        local function jump(destination)
            pilot.fuel = 400
            c.setRoute({ destination.id })
            frames(2)
            assert(not kinds().arrow, "The arrow showed with a jump plotted")
            place(3000, 0)
            c.jumpKey()
            wait(function() return c.warp() end)
            wait(function() return not c.warp() and traffic.system == destination and weapons.epoch == traffic.epoch end)
            alone()
        end
        jump(quiet)
        notice(quiet.name .. " system")
        local arrival = comms.noticeText
        jump(sol)
        notice("Message Buoy: You are in United Earth space.")
        capture("buoy")
        c.open(first)
        wait(function() return c.port() end)
        c.launch()
        wait(function() return not c.port() end)
        notice(" " .. first.name)
        print("MESSAGES_ARRIVAL_OK " .. arrival)

        -- Jettison, by the real key.
        place(-400, 400)
        alone()
        frames(5)
        for id in pairs(pilot.cargo) do pilot.cargo[id] = nil end
        pilot.cargo[0] = 10
        local mission
        for id, record in pairs(c.missions.missions) do
            if record.fields.DropoffMode ~= 0 and (record.fields.FailText or -1) < 128 and record.fields.CompGovt < 0 then
                mission = math.min(mission or id, id)
            end
        end
        assert(mission, "No mission to test with")
        local instance = assert(pilot.tracker:accept(mission, { destinationId = 128, cargoTypeId = 1, cargoRequired = 6, cargoProgress = 6,
            deadlineDay = pilot.days + 900, payment = 1 }))
        c.missions:refreshCargo(pilot)
        assert(pilot.missionTons == 6)
        ask("keep-key", "keys Option+K")
        notice(JettisonRules.kept, 900)
        assert(next(pilot.cargo) == nil and pilot.missionTons == 6)
        assert(comms.noticeText == JettisonRules.kept and #pods.list == 2, "Pods: " .. #pods.list)
        assert(messages.jettison(true) == 0 and #pods.list == 2, "An empty hold threw pods")
        assert(pilot.tracker:status(instance) == "active")
        pilot.cargo[0] = 70
        ask("jettison-key", "keys Shift+K")
        notice(JettisonRules.failed, 900)
        assert(next(pilot.cargo) == nil and pilot.missionTons == 0 and pilot.tracker:status(instance) ~= "active")
        assert(#pods.list >= 12 and #pods.list <= JettisonRules.most, "Pods: " .. #pods.list)
        frames(20)
        capture("pods")
        weapons:refreshArt()
        frames(2)
        for _, pod in ipairs(pods.list) do assert(pod.entity and not pod.entity.hidden) end
        pilot.cargo[0] = 3
        assert(messages.jettison(false) == 3 and comms.noticeText == JettisonRules.all)
        frames(280)
        local left = 0
        pods.layer:eachChild(function() left = left + 1 end)
        assert(#pods.list == 0 and left == 0, "Pods left behind")
        print("MESSAGES_JETTISON_OK")
        print("MESSAGES_LIVE_OK")
    end)

    return function()
        if coroutine.status(steps) == "dead" then return "done" end
        local ok, problem = coroutine.resume(steps)
        if not ok then error(problem, 0) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
