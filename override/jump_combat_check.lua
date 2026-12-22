-- Live check for a port bug fixed 2026-12-14: the system froze while the player jumped out, so hostile ships
-- stopped firing. A provoked warship attacks the player through a real jump (J key): its hits must keep landing
-- during the jump-out, and it must keep moving. Then a second jump: a player destroyed during Warp Up can't
-- finish the jump and stays in the system. (The original never disables the player, so only destruction
-- stops a jump: damage.md.)
JumpCombatCheck = {}

function JumpCombatCheck.new(c)
    local directory = assert(os.getenv("EVO_JUMP_COMBAT_STATE"))
    local body, traffic, pilot = c.body, c.traffic, c.pilot
    local sequence, phase, started = 0, "start", nil
    local hits, warpHits, attacker, from, to, warpAt, travelled, lastX, lastY = 0, 0, nil, nil, nil, nil, 0, nil, nil

    -- Every hit on the player, counted before the damage rules (the player is immune in the first part).
    local hit = traffic.damage.hit
    traffic.damage.hit = function(self, source, target, ...)
        if target == pilot then
            hits = hits + 1
            if c.warp() then warpHits = warpHits + 1 end
        end
        return hit(self, source, target, ...)
    end

    local function request(name, input)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint %d %d\n%s\n"):format(sequence, name,
            Kestrel.scaleFactor(), math.floor(c.flightWidth + 100), math.floor(c.height - 60), input))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    -- A warship (InherentAI 3) with a gun, the lowest ID.
    local function warshipClass()
        local best
        for id, class in pairs(traffic.rules.data.ships) do
            local f = class.fields
            local armed = false
            for slot, weapon in ipairs(f.WeapType or {}) do
                if weapon >= 128 and (f.WeapCount[slot] or 0) > 0 then armed = true end
            end
            if f.InherentAI == 3 and f.Maneuver > 0 and armed and id ~= 191 and (not best or id < best) then best = id end
        end
        return assert(best, "No armed warship class")
    end
    local function neighbour()
        for _, link in ipairs(c.system().links) do
            local system = c.galaxy.systems[link.systemId]
            if Galaxy.isVisible(system, pilot.tracker.state) then return system end
        end
        error("No visible neighbour of " .. c.system().name)
    end
    local function attack()
        local id = warshipClass()
        attacker = { shipId = id, class = traffic.rules.data.ships[id], govt = -1 }
        traffic:spawn({ attacker }, body.position, false)
        local m = body.motion
        attacker.body.position = Point(m.x + 180, m.y + 120)
        attacker.body:halt()
        traffic.damage:hit("player", attacker, 1, 1, { provoke = true, intended = true })
        -- No other ship in the way.
        for index = #traffic.ships, 1, -1 do
            if traffic.ships[index] ~= attacker then traffic:remove(traffic.ships[index], false) end
        end
        traffic.pending = {}
    end

    return function(_, now)
        started = started or now
        assert(now - started < 90, ("Jump combat check timed out at %s; %d hits, %d during the jump-out"):format(
            phase, hits, warpHits))
        if phase == "start" then
            if now - started < 1 or c.port() or c.warp() or not traffic.system then return end
            pilot.condition.immune = true
            from, to = c.system(), neighbour()
            c.route({ to.id })
            pilot.fuel = math.max(pilot.fuel, 300)
            body.position = Point(0, -1200)
            body:halt()
            attack()
            phase = "attacked"
        elseif phase == "attacked" then
            -- The warship's fire reaches the player before the jump.
            if hits < 1 then return end
            print(("JUMP_COMBAT_ATTACK_OK a %s (shïp %d) hit the player before the jump"):format(attacker.class.name,
                attacker.shipId))
            request("jump", "key J")
            phase = "jumping"
        elseif phase == "jumping" then
            local warp = c.warp()
            if warp then
                warpAt = warpAt or now
                assert(not traffic.paused, "Traffic paused during the jump-out")
                if not attacker.removed then
                    -- Flight moves ships through body.motion, which the weapons read too.
                    local p = attacker.body.motion
                    if lastX then travelled = travelled + math.sqrt((p.x - lastX) ^ 2 + (p.y - lastY) ^ 2) end
                    lastX, lastY = p.x, p.y
                end
            elseif warpAt and c.system() == to then
                assert(warpHits > 0, "No hit landed during the jump-out")
                assert(travelled > 50, ("The attacker moved %.0f px during the jump-out"):format(travelled))
                print(("JUMP_COMBAT_FIRE_OK %d hits during %.1f s of jump-out; the attacker flew %.0f px; arrived in %s"):format(
                    warpHits, now - warpAt, travelled, to.name))
                phase = "second"
            end
        elseif phase == "second" then
            -- Back in flight: a second jump, and the player is destroyed during Warp Up.
            if c.warp() or c.port() then return end
            pilot.condition.immune = false
            from, to = c.system(), neighbour()
            c.route({ to.id })
            pilot.fuel = math.max(pilot.fuel, 300)
            body.position = Point(0, -1200)
            body:halt()
            warpAt = nil
            request("jump-again", "key J")
            phase = "destroy"
        elseif phase == "destroy" then
            if not c.warp() then return end
            if c.sounds.warpUp.playingCount < 1 then return end
            warpAt = now
            local condition = pilot.condition
            traffic.damage:hit("jump combat check", pilot, 1000000, 0)
            assert(condition.dying, "The player could not be destroyed")
            phase = "cancelled"
        elseif phase == "cancelled" then
            -- Before the breakup ends (43 steps).
            if now - warpAt < 0.3 then return end
            assert(not c.warp(), "The jump went on with the player destroyed")
            assert(c.system() == from, "A destroyed player left the system")
            assert(c.sounds.warpUp.playingCount == 0, "Warp Up kept playing")
            print(("JUMP_COMBAT_DESTROYED_OK destroyed during Warp Up: the jump stopped, still in %s"):format(from.name))
            print("JUMP_COMBAT_LIVE_OK")
            return "done"
        end
    end
end
