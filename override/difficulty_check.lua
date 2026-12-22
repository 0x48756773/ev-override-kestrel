-- WP6.12 live check (run.ps1 -DifficultyCheck): Player Info's Difficulty row and button, the New Pilot dialog's
-- level box, and the damage scaling on the player, a hostile ship and a neutral one, in flight.
DifficultyCheck = {}

-- c: pilot, traffic, body, width, height, openPlayer(), dialog() -> view.
function DifficultyCheck.new(c)
    local directory = assert(os.getenv("EVO_DIFFICULTY_STATE"))
    local sequence, started = 0, nil
    local function request(phase, input)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint 0 0\n%s\n"):format(sequence, phase, Kestrel.scaleFactor(),
            input or ""))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function waitFor(predicate)
        while not predicate() do coroutine.yield() end
    end
    local function frames(n)
        for _ = 1, n do coroutine.yield() end
    end
    local function row(view, name)
        for _, group in ipairs({ view.rows.general, view.shipRows }) do
            for _, entry in ipairs(group) do if entry[1] == name then return entry[2] end end
        end
    end
    local damage = c.traffic.damage
    local function playerLoss(energy)
        local condition = damage.pilot.condition
        local pool = condition.pool
        assert(damage:hit("difficulty-check", damage.pilot, 0, energy), "The hit on the player was refused")
        local loss = pool - condition.pool
        DamageRules.setPool(condition, pool)
        damage:syncPlayer()
        return loss
    end
    local function shipLoss(hostile, energy)
        local ship = { shipId = 128, class = c.traffic.rules.data.ships[128], govt = 128, aiType = 0 }
        c.traffic:spawn({ ship }, c.body.position, false)
        ship.controller = function() ship.body:halt(); ship.hostileToPlayer = hostile end
        ship.hostileToPlayer = hostile
        local pool = ship.condition.pool
        assert(pool >= 60, "The test ship's shields are too weak: " .. pool)
        assert(damage:hit("difficulty-check", ship, 0, energy), "The hit on the ship was refused")
        local loss = pool - ship.condition.pool
        c.traffic:remove(ship)
        return loss
    end
    local steps = coroutine.create(function()
        local pilot = c.pilot
        frames(2)
        assert(pilot.difficulty == nil, "The fixture pilot is not on Normal")
        assert(playerLoss(100) == 100 and shipLoss(true, 30) == 30, "Normal must keep the original's damage")

        -- Player Info: the row shows the level and the button steps it (Normal, Hard, Story).
        c.openPlayer()
        local view = c.dialog()
        assert(view and view.rows and view.difficulty, "Player Info has no Difficulty button")
        assert(row(view, "Difficulty") == "Normal")
        view.cycleDifficulty()
        assert(pilot.difficulty == "hard" and row(view, "Difficulty") == "Hard")
        view.cycleDifficulty()
        assert(pilot.difficulty == "story" and row(view, "Difficulty") == "Story")
        request("player-difficulty", nil)
        frames(10)
        request("close-player", "key Escape")
        waitFor(function() return not c.dialog() end)
        frames(30)

        -- Story in flight: the player takes 35%, a hostile ship 1/0.6 (shields and armour at 60%), a neutral 100%.
        local player, hostile, neutral = playerLoss(100), shipLoss(true, 30), shipLoss(false, 30)
        assert(player == 35 and hostile == 50 and neutral == 30,
            ("Story damage: player %d, hostile %d, neutral %d"):format(player, hostile, neutral))
        local saved = assert(PilotSave.encode(pilot))
        assert(saved:match("^EVO%-PILOT 20 ") and saved:find("\ndifficulty story\n", 1, true), "Story did not save")
        Difficulty.set(pilot, "hard")
        assert(playerLoss(100) == 140, "Hard damage")
        Difficulty.set(pilot, "normal")
        assert(playerLoss(100) == 100 and not PilotSave.encode(pilot):find("\ndifficulty ", 1, true))

        -- New Pilot: the level box starts on Normal and steps through the levels.
        local dialog = NewPilotDialog.open(c.width, c.height, "Difficulty Check")
        assert(dialog.difficulty == "normal")
        dialog.cycleDifficulty()
        dialog.cycleDifficulty()
        assert(dialog.difficulty == "story")
        print(("DIFFICULTY_LIVE_OK player %d, hostile %d, neutral %d on Story"):format(player, hostile, neutral))
    end)
    return function(_, now)
        started = started or now
        assert(now - started < 60, "Difficulty check timed out at request " .. sequence)
        local ok, problem = coroutine.resume(steps)
        if not ok then error(debug.traceback(steps, tostring(problem))) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
