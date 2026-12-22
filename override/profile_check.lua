-- WP4.7 profile: 35 ships fighting the player (god mode keeps the player alive), with shots, masks and
-- smoke, timed by section for 10 s. Prints PERF lines, slowest section first.
ProfileCheck = {}

function ProfileCheck.new(c)
    local traffic, body, pilot, weapons = c.traffic, c.body, c.pilot, c.weapons
    local P = FrameProfile
    P.wrap(SpriteIndex, "build", "SpriteIndex.build")
    P.wrap(weapons.options, "makeSprite", "weapons:makeSprite")
    P.wrap(traffic, "spawn", "traffic:spawn")
    P.wrap(traffic, "update", "traffic:update")
    P.wrap(traffic.damage, "updateNpc", "damage:updateNpc")
    P.wrap(traffic.damage, "updatePlayer", "damage:updatePlayer")
    P.wrap(traffic.ai, "step", "ai:step")
    P.wrap(traffic.ai, "pull", "ai:pull")
    P.wrap(traffic.ai, "push", "ai:push")
    P.wrap(AIRules, "think", "AIRules.think")
    P.wrap(AIRules, "steer", "AIRules.steer")
    P.wrap(AIRules, "shipStep", "AIRules.shipStep")
    P.wrap(weapons, "step", "weapons:step")
    P.wrap(weapons, "stepShots", "weapons:stepShots")
    P.wrap(weapons, "stepBeams", "weapons:stepBeams")
    P.wrap(weapons, "stepEffects", "weapons:stepEffects")
    P.wrap(weapons, "stepPuffs", "weapons:stepPuffs")
    P.wrap(weapons, "shotHit", "weapons:shotHit")
    P.wrap(weapons, "smoke", "weapons:smoke")
    P.wrap(weapons, "impact", "weapons:impact")
    P.wrap(weapons, "hit", "weapons:hit")
    P.wrap(weapons, "addShot", "weapons:addShot")
    P.wrap(weapons, "removeShot", "weapons:removeShot")
    P.wrap(weapons, "explode", "weapons:explode")
    P.wrap(weapons, "play", "weapons:play")
    P.wrap(weapons, "render", "weapons:render")
    P.wrap(traffic, "render", "traffic:render")
    P.wrap(WeaponRules, "guide", "WeaponRules.guide")
    P.wrap(WeaponRules, "step", "WeaponRules.step")
    P.wrap(traffic.panel, "step", "panel:step")
    if traffic.missionFlight then P.wrap(traffic.missionFlight, "step", "missionFlight:step") end
    if traffic.comms then P.wrap(traffic.comms, "stepDefense", "comms:stepDefense") end

    -- EVO_PROFILE_IDLE=1: 36 ships going about their business, nothing provoked (M4: "a 30-second idle in a
    -- busy system"). EVO_PROFILE_SECONDS: the sample length (10 by default). EVO_PROFILE_MIN: fail below
    -- this many frames a second.
    local idle = os.getenv("EVO_PROFILE_IDLE") == "1"
    local seconds = tonumber(os.getenv("EVO_PROFILE_SECONDS") or "") or 10
    local minimum = tonumber(os.getenv("EVO_PROFILE_MIN") or "")
    local phase, started, measureStart = "start", nil, nil
    local shots, puffs, effects, samples = 0, 0, 0, 0
    return function(_, now)
        started = started or now
        assert(now - started < seconds + 30, "Profile check timed out at " .. phase)
        if phase == "start" then
            if now - started < 1 then return end
            Cheats.set("god", not idle)
            -- EVO_PROFILE_FULLSCREEN=1: full screen. EVO_PROFILE_MOVING=1: the player keeps moving, so missiles chase longer.
            if os.getenv("EVO_PROFILE_FULLSCREEN") == "1" then Kestrel.setDisplayMode(Display.modeIndex("fullscreen")) end
            local dude = traffic.rules.data.dudes[129]
            local choices = traffic.rules:dudeOptions(dude, traffic.system, pilot.tracker.state, true)
            traffic.pending = {}
            while #traffic.ships < 35 do
                traffic:spawn(traffic.rules:dudeGroup(dude, choices, traffic.random), body.position, false)
            end
            if not idle then
                for _, ship in ipairs(traffic.ships) do
                    traffic.damage:hit("player", ship, 1, 1, { provoke = true, intended = true })
                end
            end
            phase, measureStart = "warm", now
        end
        if os.getenv("EVO_PROFILE_MOVING") == "1" and phase ~= "start" then body.velocity = Point(300, 120) end
        if phase == "warm" and not P.printedSize then
            P.printedSize = true
            print(("PERF_VIEW scale %.2f, weapons canvas %dx%d logical"):format(Kestrel.scaleFactor(),
                weapons.options.width, weapons.options.height))
        end
        if phase == "warm" then
            if now - measureStart < 2 then return end
            P.reset()
            phase, measureStart = "measure", now
        end
        if phase == "measure" then
            P.frame()
            samples = samples + 1
            shots, puffs, effects = shots + #weapons.shots, puffs + #weapons.puffs, effects + #weapons.effects
            if now - measureStart >= seconds then
                local frames = P.frames
                print(("PERF_SCENE %d ships, %.1f shots, %.1f smoke puffs, %.1f effects on average"):format(
                    #traffic.ships + 1, shots / samples, puffs / samples, effects / samples))
                print(("PERF_FRAMES %d frames in %.1f s, %.1f frames/s, mean frame %.2f ms, worst %.2f ms"):format(
                    frames, now - measureStart, frames / (now - measureStart), 1000 * P.frameTime / frames,
                    1000 * P.worst))
                for _, line in ipairs(P.report("PERF_SECTION")) do print(line) end
                local rate = frames / (now - measureStart)
                if minimum then
                    assert(rate >= minimum, ("%.1f frames/s, below %d"):format(rate, minimum))
                    print(("PERF_IDLE_OK %s, %d ships for %.0f s at %.1f frames/s (at least %d)"):format(
                        idle and "idle" or "combat", #traffic.ships + 1, now - measureStart, rate, minimum))
                end
                Cheats.set("god", false)
                print("PROFILE_OK")
                return "done"
            end
        end
    end
end
