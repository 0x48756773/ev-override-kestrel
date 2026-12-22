-- WP6.15 live check: unlock the forklift (the console's path), fire it at a ship off to the side, and follow
-- the real shot: it turns toward the target, hits it, and the forklift's ammunition stays at 50.
ForkliftCheck = {}

function ForkliftCheck.new(c)
    local traffic, body, weapons, pilot = c.traffic, c.body, c.weapons, c.pilot
    local panel = traffic.panel
    local phase, started, target, shot, firstHeading, turned, pool = "start", nil, nil, nil, nil, 0, nil
    local epoch, setups = nil, 0
    -- Diagnostics for an intermittent stall: how often stepShots runs, and what it sees.
    local stepCalls, lastSeen, lifeSeen = 0, -1, {}
    local stepShots = weapons.stepShots
    weapons.stepShots = function(self, ...)
        stepCalls, lastSeen = stepCalls + 1, #self.shots
        return stepShots(self, ...)
    end
    -- Far outside the system's traffic, so no other ship takes the shot.
    local function setUp()
        body.rotation = Angle(270)    -- facing up (Override heading 0)
        body.position = Point(20000, 20000)
        -- Independent (govt -1), so no InherentJam: the forklift is Guidance 2, which the original makes a
        -- homing weapon jammed by all four types (weapons.md). A UE target's jamming sometimes left the shot
        -- circling beside it until the check timed out.
        target = { shipId = 128, class = traffic.rules.data.ships[128], govt = -1, aiType = 0 }
        traffic:spawn({ target }, body.position, false)
        target.body.position = Point(body.position.x + 220, body.position.y - 60)
        target.controller = function() end
        epoch, setups, shot, turned = traffic.epoch, setups + 1, nil, 0
        phase = "select"
    end

    return function(_, now)
        started = started or now
        if now - started >= 30 then
            error(("Forklift check timed out at %s; shot %s, life %s, target pool %s of %s, %d other ships; "
                .. "landed %s, jumping %s, traffic paused %s, weapon steps %d"):format(
                phase, shot and (shot.removed and "removed" or "flying") or "none", shot and tostring(shot.life) or "-",
                target and tostring(target.condition.pool) or "-", tostring(pool), #traffic.ships - 1,
                tostring(c.port() ~= nil and c.port() ~= false), tostring(c.warp() ~= nil), tostring(traffic.paused == true),
                weapons.counter) .. (function()
                    local listed, parts = false, {}
                    for _, s in ipairs(weapons.shots) do
                        if s == shot then listed = true end
                        parts[#parts + 1] = ("%d life %s at %.0f,%.0f"):format(s.weapon.id, tostring(s.life), s.x or 0, s.y or 0)
                    end
                    return ("; held shot listed %s; %d shots [%s]; body %.0f,%.0f; system %s; stepShots ran %d times, "
                        .. "last saw %d shots; held shot life over the flight %s"):format(tostring(listed),
                        #weapons.shots, table.concat(parts, "; "), body.position.x, body.position.y,
                        tostring(traffic.system and traffic.system.id), stepCalls, lastSeen, table.concat(lifeSeen, ","))
                end)())
        end
        body:halt()
        if target and not target.removed then target.body:halt() end
        if phase == "start" then
            -- In normal flight first, with the weapons synced to this system: weapons only step while flying, and
            -- entering a system clears every shot.
            if now - started < 1 or c.port() or c.warp() or not traffic.system or weapons.epoch ~= traffic.epoch then return end
            assert(c.unlock(), "The unlock didn't install the forklift")
            assert(c.sounds.forklift and c.sounds.forklift.playingCount == 1, "snd 3000 didn't play at the unlock")
            assert(not c.unlock(), "A second unlock installed it again")
            print("FORKLIFT_UNLOCK_OK snd 3000 playing, granted once")
            setUp()
        elseif phase == "select" then
            local state = weapons:state()
            assert(state.weapons[191] == 1 and state.ammunition[191] == 50, "Forklift not in the loadout")
            panel.target, panel.secondary = target, 191
            pool = target.condition.pool
            -- Sol's Interference is 21: as in the original, that share of missiles launch confused (state 999) and only
            -- spiral. Launch this one without it.
            local interference = weapons.interference
            weapons.interference = 0
            weapons:step(false, true, target, 191, false, false)
            weapons.interference = interference
            for _, s in ipairs(weapons.shots) do
                if s.weapon.id == 191 then shot = s end
            end
            assert(shot, "No forklift shot was launched")
            assert(shot.state == 0, "The forklift launched in state " .. tostring(shot.state))
            firstHeading = shot.heading
            phase = "flight"
        elseif phase == "flight" then
            if #lifeSeen < 12 and shot then lifeSeen[#lifeSeen + 1] = tostring(shot.life) end
            -- A system entry after the shot cleared it, and the target with it: set up again and refire.
            if traffic.epoch ~= epoch then
                assert(setups < 3, "The system was entered again three times during the test")
                print("FORKLIFT_RESET the system was entered again; refiring")
                setUp()
                return
            end
            if shot.heading ~= firstHeading then turned = turned + 1 end
            if target.condition.pool < pool or target.removed or target.condition.destroyed then
                local state = weapons:state()
                assert(turned > 0, "The forklift never turned toward its target")
                assert(state.ammunition[191] == 50, "Ammunition ran down to " .. tostring(state.ammunition[191]))
                print(("FORKLIFT_HIT_OK turned from %d deg, hit after %.2f s; pool %d -> %d; ammunition %d"):format(
                    firstHeading, now - started, pool, target.condition.pool, state.ammunition[191]))
                print("FORKLIFT_LIVE_OK")
                return "done"
            end
        end
    end
end
