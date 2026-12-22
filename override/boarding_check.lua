BoardingCheck = {}

function BoardingCheck.new(traffic, pilot, body, legal, keyName, stageLanding, readSave)
    local restore = os.getenv("EVO_BOARDING_CHECK") == "restore"
    local directory = assert(os.getenv("EVO_BOARDING_STATE"))
    local board, scene = traffic.boarding, Scene.current
    local seq = 0
    local function request(phase, input, x, y)
        seq = seq + 1
        local path = ("%s/state-%d.txt"):format(directory, seq)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n"):format(seq, phase, Kestrel.scaleFactor(),
            math.floor(x or 0), math.floor(y or 0), input or "clicks 1"))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end

    local function wait(predicate)
        while not predicate() do coroutine.yield() end
    end

    local function press(phase)
        request(phase, "key B")
        wait(function() return board.held end)
        wait(function() return not board.held end)
    end

    local function click(phase, item, done)
        local view = assert(board.view)
        local frame = view.itemFrames[item]
        request(phase, nil, view.left + frame.x + frame.width / 2, view.top + frame.y + frame.height / 2)
        wait(done)
    end

    local steps = coroutine.create(function()
        assert(keyName == "B" and OriginalBehaviour.mode() == "original")
        if restore then
            assert(pilot.shipId == 129 and pilot.shipName == "Wayfarer" and pilot.portId == 128)
            assert(pilot.escorts[1].shipId == 130 and pilot.escorts[2].shipId ~= pilot.shipId)
            assert(pilot.escortHolds > 0)
            request("restore-launch", "key Enter")
            wait(function() return not pilot.portId end)
            local present = {}
            for _, escort in ipairs(traffic.ships) do
                if CaptureRules.isEscort(escort) then present[assert(escort.escortId)] = escort end
            end
            for id, escort in pairs(pilot.escorts) do
                local live = assert(present[id])
                assert(escort.kind == "captured" and live.shipId == escort.shipId and live.fuel == escort.fuel
                    and live.condition.shields == escort.shields and live.condition.armor == escort.armor)
            end
            print("BOARDING_CAPTURE_COLD_RESTORE_OK")
            return
        end
        local function disable(id, booty)
            local target = { shipId = id, class = traffic.rules.data.ships[id], govt = 128, aiType = 0, booty = booty }
            traffic:spawn({ target }, body.position, false)
            local condition = target.condition
            assert(traffic.damage:hit("fixture", target, 0, condition.maxShields + condition.disableDamage))
            assert(condition.disabled and not condition.dying)
            traffic.panel.target = target
            target.body.rotation = Angle(270)
            return target
        end
        local ship = disable(129, 0x41)
        board.random = function(bound) return bound == 100 and 99 or 0 end
        local beep, beeps = board.options.beep, 0
        board.options.beep = { play = function() beep:play(); beeps = beeps + 1 end }

        local function stage(dx, vx, heading)
            ship.body.position = Point(body.motion.x + dx, body.motion.y)
            ship.body.velocity = Point(0, 0)
            body.velocity = Point(vx, 0)
            body.rotation = Angle((heading + 270) % 360)
        end
        stage(500, 30, 90)
        press("speed")
        assert(traffic.comms.noticeText == BoardingRules.messages.speed and not board.view and not ship.boarded)
        stage(ship.sprite.frameWidth, 0, 90)
        press("distance")
        assert(traffic.comms.noticeText == BoardingRules.messages.distance and not board.view and not ship.boarded)
        stage(0, 0, 90)
        local oldMessage = traffic.comms.noticeText
        press("heading")
        assert(traffic.comms.noticeText == oldMessage and not board.view and not ship.boarded, "Heading refusal should be silent")
        print("BOARDING_REFUSALS_OK speed, distance, and silent heading")

        stage(0, 0, 0)
        -- Both velocities pass the speed test, but the target's is the one kept.
        ship.body.velocity = Point(3, 0)
        local initialLegal = legal:record(pilot, pilot.systemId)
        local penalty = legal:penalty(ship.govt, "Board")
        assert(penalty > 0)
        press("board")
        assert(board.view and ship.boarded and traffic.paused)
        assert(legal:record(pilot, pilot.systemId) == initialLegal - penalty)
        click("empty-ammo", 4, function() return beeps == 1 end)
        assert(board.view and board.chance == 15)

        local credits, lootCredits = pilot.credits, board.loot.credits
        local _, stats = board.options.ship()
        local hold = CommodityTrade.freeHold(pilot, stats.Holds)
        local tons = math.min(hold, board.loot.cargo)
        assert(lootCredits > 0 and tons > 0 and not pilot.cargo[1])
        click("credits", 3, function() return board.loot.credits == 0 end)
        assert(pilot.credits == credits + lootCredits and board.chance == 18)
        click("cargo", 2, function() return board.loot.cargo == 0 end)
        assert(pilot.cargo[1] == tons and CommodityTrade.freeHold(pilot, stats.Holds) == hold - tons)
        assert(board.chance == 36)
        click("leave", 1, function() return not board.view end)
        assert(not traffic.paused and math.abs(body.velocity.x - ship.body.velocity.x) < 0.001)
        stage(0, 0, 0)
        press("again")
        assert(traffic.comms.noticeText == BoardingRules.messages.target and not board.view)
        assert(legal:record(pilot, pilot.systemId) == initialLegal - penalty)
        print(("BOARDING_LIVE_OK credits=%d cargo=%d freeHold=%d BoardPenalty=%d repeat=refused")
            :format(lootCredits, tons, hold - tons, penalty))

        -- The check pilot's starting ship can't carry the launcher: move to the class with the most free mass.
        local roomiest, most = nil, -1
        for id, class in pairs(traffic.rules.data.ships) do
            local free = (class.fields or class).FreeMass or 0
            if free > most then roomiest, most = id, free end
        end
        board.options.setShip(roomiest)
        pilot.outfits[130] = 1 -- Launcher for the original AmmoType 2, resource ID 130.
        board.options.statsChanged()
        _, stats = board.options.ship()
        assert(stats.freeMass >= 4, "no room for two rockets: free mass " .. tostring(stats.freeMass))
        pilot.fuel = stats.Fuel - 5
        ship = disable(130) -- The stock UE Fighter carries two rockets.
        stage(0, 0, 0)
        local draws, draw = { 0, 2, 1, 0, 99, 45 }, 0
        board.random = function(bound)
            draw = draw + 1
            local value = assert(draws[draw], "Unexpected boarding RNG draw")
            assert(value < bound)
            return value
        end
        press("board-ammo")
        assert(board.view and board.loot.ammo == 2 and board.loot.fuel == 10)
        click("ammo", 4, function() return board.loot.ammo == 0 end)
        assert(pilot.outfits[131] == 2 and board.chance == 30)
        local _, armed = board.options.ship()
        assert(armed.freeMass == stats.freeMass - 4)
        click("fuel", 6, function() return not board.view end)
        assert(pilot.fuel == stats.Fuel and traffic.comms.noticeText == BoardingRules.messages.destruct)
        wait(function() return ship.removed end)
        assert(ship.condition.pool == -(ship.condition.maxArmor + 1) and draw == #draws)
        print("BOARDING_BREAKUP_OK rockets=2 fuel=5 self-destruct at threshold")

        local function boardCapture(id, phase)
            ship = disable(id)
            stage(0, 0, 0)
            local ammo = -1
            board.random = function(bound)
                if bound ~= 64 then return 0 end
                ammo = (ammo + 1) % bound
                return ammo
            end
            press(phase)
            assert(board.view and board.view.canvas)
        end
        local function capture(phase, roll, destruct, done)
            local index = 0
            board.random = function(bound)
                index = index + 1
                if index == 1 and bound == 100 then return roll end
                if index == 2 and bound == 10 then return destruct end
                error("Unexpected capture RNG draw: " .. bound)
            end
            click(phase, 7, done)
            assert(index == (roll == 99 and 1 or 2))
        end
        local function choose()
            return board.view and board.view.kind == "assignment"
        end

        boardCapture(130, "board-failed")
        capture("capture-failed", 99, nil, function() return not board.view end)
        assert(traffic.comms.noticeText == CaptureRules.messages.failed and not ship.playerEscort and not ship.removed)
        boardCapture(130, "board-destruct")
        capture("capture-destruct", 0, 0, function() return not board.view end)
        wait(function() return ship.removed end)
        assert(traffic.comms.noticeText == BoardingRules.messages.destruct and ship.condition.pool == -32000)
        print("BOARDING_CAPTURE_FAILURE_OK failed roll and capture self-destruct")

        boardCapture(130, "board-limit")
        local candidates = {}
        for i = 1, CaptureRules.escortLimit do
            local escort = { shipId = 130, class = ship.class, govt = -1, aiType = 6, playerEscort = true }
            traffic:spawn({ escort }, body.position, false)
            candidates[#candidates + 1] = escort
        end
        capture("capture-limit", 0, 1, function() return traffic.comms.noticeText == CaptureRules.messages.limit end)
        assert(board.view.canvas and traffic.paused and not ship.playerEscort)
        -- A present mission escort doesn't count toward the limit.
        candidates[1].missionShip = true
        capture("capture-escort", 0, 1, choose)
        for _, escort in ipairs(candidates) do traffic:remove(escort, false) end
        click("assign-escort", 2, function() return not board.view end)
        local roster = pilot.escorts[1]
        assert(traffic.comms.noticeText == CaptureRules.messages.escort and ship.boarded and ship.playerEscort
            and ship.aiType == 6 and ship.govt == -1 and not ship.person and not ship.target)
        assert(roster.shipId == ship.shipId and roster.shields == 0 and roster.armor == ship.class.fields.Armor
            and roster.fuel == ship.fuel and pilot.escortHolds == math.abs(ship.class.fields.Holds))
        stageLanding()
        request("land-escort", "key L")
        wait(function() return pilot.portId == 128 end)
        local saved = assert(readSave())
        assert(saved.escorts[1].shipId == roster.shipId and saved.escorts[1].shields == roster.shields
            and saved.escorts[1].armor == roster.armor and saved.escorts[1].fuel == roster.fuel)
        request("launch-escort", "key Enter")
        wait(function() return not pilot.portId end)
        local escortPresent = false
        for _, escort in ipairs(traffic.ships) do
            if escort.escortId == 1 and CaptureRules.isEscort(escort) then escortPresent = true end
        end
        assert(escortPresent)
        print("BOARDING_CAPTURE_ESCORT_OK limit, mission exclusion, saved roster and launch")

        boardCapture(134, "board-cancel") -- Voinian Heavy Fighter is longer than the input limit.
        capture("capture-cancel", 0, 1, choose)
        request("rename-cancel", "key M")
        wait(function() return board.view and board.view.kind == "rename" end)
        assert(board.view.name == ship.class.name and #board.view.name > PilotSave.shipNameLimit)
        click("overlong-name", 1, function() return beeps == 2 end)
        assert(board.view and pilot.shipId == roomiest)
        request("cancel-rename", "key Escape")
        wait(function() return not board.view end)
        assert(traffic.comms.noticeText == CaptureRules.messages.cancel and pilot.shipId == roomiest and not ship.removed)

        boardCapture(129, "board-take")
        capture("capture-take", 0, 1, choose)
        click("rename-take", 1, function() return board.view and board.view.kind == "rename" end)
        assert(board.view.name == ship.class.name)
        board.random = function(bound)
            assert(bound == ship.class.fields.Fuel)
            return 7
        end
        request("name-ship", "command Wayfarer")
        wait(function() return not board.view end)
        assert(traffic.comms.noticeText == CaptureRules.messages.take and ship.removed and pilot.shipId == 129
            and pilot.shipName == "Wayfarer" and pilot.fuel == 7 and pilot.armor == ship.class.fields.Armor)
        assert(pilot.cargo[1] == tons and pilot.escorts[1].shipId == 130 and pilot.escorts[2].shipId == roomiest)
        stageLanding()
        request("land-take", "key L")
        wait(function() return pilot.portId == 128 end)
        saved = assert(readSave())
        assert(saved.shipId == pilot.shipId and saved.customShipName == "Wayfarer" and saved.portId == 128
            and saved.escorts[1].shipId == 130 and saved.escorts[2].shipId == roomiest)
        print("BOARDING_CAPTURE_TAKE_OK rename, cancel, old hull, cargo and landing save")
    end)
    return function()
        local ok, problem = coroutine.resume(steps)
        if not ok then error(debug.traceback(steps, problem), 0) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
