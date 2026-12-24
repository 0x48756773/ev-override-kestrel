-- WP4.1c live check: fire every stock weapon from the player's ship at a target, and check that each one
-- makes its shots or beams, loads its picture and sound, and damages the target (or, for a tractor or
-- repulsor beam, touches it). Fighter bays (Guidance 99) are WP4.1d and must make nothing.
WeaponCheck = {}

function WeaponCheck.new(c)
    local weapons, traffic, body, pilot = c.weapons, c.traffic, c.body, c.pilot
    local function wait(predicate)
        while not predicate() do coroutine.yield() end
    end
    local function frames(n)
        local stop = weapons.counter + n
        wait(function() return weapons.counter >= stop end)
    end

    -- The sturdiest class, so a target survives several volleys.
    local sturdiest, most = nil, -1
    for id, class in pairs(traffic.rules.data.ships) do
        local f = class.fields
        if f.Armor + f.Shield > most and id ~= 191 then sturdiest, most = id, f.Armor + f.Shield end
    end

    local function place(target, bearing, distance)
        local m = body.motion
        local x, y = WeaponRules.along(m.x, m.y, (m.heading + bearing) % 360, distance)
        target.body.position = Point(x, y)
        target.body:halt()
    end

    local function spawnTarget(bearing, distance)
        local target = { shipId = sturdiest, class = traffic.rules.data.ships[sturdiest], govt = -1, aiType = 0 }
        traffic:spawn({ target }, body.position, false)
        target.controller = function(ship) ship.body:halt() end
        place(target, bearing, distance)
        return target
    end

    -- With EVO_WEAPON_CAPTURES, the check pauses the flight at a few moments and asks the runner for a
    -- picture of the window: <name>.ready, answered by <name>.done.
    local captures, wanted = os.getenv("EVO_WEAPON_CAPTURES"), { [131] = "missile", [146] = "beam", [156] = "impact" }
    local function capture(name)
        traffic:setPaused(true)
        local file = assert(io.open(("%s/%s.ready"):format(captures, name), "w"))
        file:close()
        wait(function()
            local done = io.open(("%s/%s.done"):format(captures, name))
            if done then done:close() end
            return done ~= nil
        end)
        traffic:setPaused(false)
    end

    local steps = coroutine.create(function()
        wait(function() return not c.port() and not c.warp() and traffic.system and weapons.epoch == traffic.epoch end)
        body:halt()
        -- Some blasts reach the player, as in the original; the check's ship must survive all 37 weapons.
        pilot.condition.immune = true
        -- No passing traffic: a ship crossing the line of fire would take the hits.
        traffic.pending = {}
        for index = #traffic.ships, 1, -1 do traffic:remove(traffic.ships[index], false) end
        local ids = {}
        for id in pairs(weapons.weapons) do ids[#ids + 1] = id end
        table.sort(ids)
        local fired, damaging, silent, skipped = 0, 0, 0, 0
        for _, id in ipairs(ids) do
            local weapon = weapons.weapons[id]
            local g = weapon.guidance
            pilot.weaponState = { weapons = { [id] = 2 }, ammunition = { [id] = 20 }, builtIn = {} }
            pilot.fuel = 400
            local damages = weapon.massDamage + weapon.energyDamage > 0
            local graphic = weapon.graphic
            assert(g == 0 or g == 3 or g == 99 or weapons:sprite(200 + graphic),
                ("wëap %d: no spïn %d"):format(id, 200 + graphic))
            if g == 99 then
                -- A fighter bay (WP4.1d) launches one of the player's fighters and spends one round.
                weapons.reload[id] = 0
                local made = weapons:fire(id, nil, false)
                local fighter
                for _, s in ipairs(traffic.ships) do if s.playerFighter and not s.removed then fighter = s end end
                assert(made == 1 and fighter and pilot.weaponState.ammunition[id] == 19,
                    ("wëap %d: the fighter bay launched no fighter"):format(id))
                traffic:remove(fighter, false)
                skipped = skipped + 1
                print(("WEAPON %d %s: fighter bay, launched ship %d"):format(id, weapon.name, fighter.shipId))
            else
                -- Rear-quadrant turrets need the target behind; other turrets try each side of any blind spot.
                local bearings = g == 8 and { 180, 150 } or { 0, 90, 270, 180 }
                local done, totals
                for _, bearing in ipairs(bearings) do
                    -- Mines (Speed 0) wait where they are laid, so the target sits on top of them.
                    local distance = math.max(weapon.speed < 1 and 5 or 10, math.min(140, math.floor(weapon.count * weapon.speed * 0.6)))
                    if g == 0 or g == 3 then distance = math.max(30, math.min(distance, math.floor(weapon.speed * 2 * 0.8))) end
                    local target = spawnTarget(bearing, distance)
                    local pool = target.condition.pool
                    weapons.struck = nil
                    local launched, beams, sounds = weapons.totals.launched, weapons.totals.beams, weapons.totals.sounds
                    local function touched()
                        -- A small hit can recharge before this runs, so the hit itself counts too.
                        return target.removed or target.condition.pool ~= pool or weapons.struck == target
                    end
                    for _ = 1, 4 do
                        place(target, bearing, distance)
                        weapons.reload[id] = 0
                        weapons:fire(id, target, false)
                        -- Until the target is touched, or the volley is spent (flak blasts at the end of its life).
                        for frame = 1, math.min(300, weapon.count + 5) do
                            frames(1)
                            local name = captures and wanted[id]
                            if name and ((name == "missile" and frame == 4) or (name == "beam" and #weapons.beams > 0)
                               or (name == "impact" and #weapons.effects > 0)) then
                                wanted[id] = nil
                                capture(name)
                            end
                            if touched() or (#weapons.shots == 0 and #weapons.beams == 0) then break end
                        end
                        if touched() then
                            done = true
                            break
                        end
                    end
                    totals = { made = weapons.totals.launched - launched + weapons.totals.beams - beams,
                        sounds = weapons.totals.sounds - sounds }
                    if not target.removed then traffic:remove(target, false) end
                    weapons:clear()
                    if done then break end
                end
                assert(totals.made > 0, ("wëap %d %s made no shots"):format(id, weapon.name))
                assert(done, ("wëap %d %s never touched its target"):format(id, weapon.name))
                assert(weapon.sound < 0 or totals.sounds > 0 or not weapons:cue(200 + weapon.sound),
                    ("wëap %d %s played no sound"):format(id, weapon.name))
                fired = fired + 1
                if damages then damaging = damaging + 1 else silent = silent + 1 end
                print(("WEAPON %d %s: guidance %d, %d made, %s"):format(id, weapon.name, g, totals.made,
                    damages and "damaged the target" or "touched the target"))
            end
        end
        local t = weapons.totals

        -- WP6.35. A ship on a raid (goal 13) only disables its victim, and the same rocket destroys it otherwise.
        local rocket, m = 130, body.motion
        local function shoot(goal, victim, at)
            local shooter = spawnTarget(90, 600)
            shooter.ai.goal = goal
            weapons:npcShot(shooter, victim, rocket, 1)
            local shot = weapons.shots[#weapons.shots]
            assert(shot and shot.owner == shooter, "The raider fired no rocket")
            shot.x, shot.y, shot.vx, shot.vy = at.x, at.y, 0, 0
            weapons.struck = nil
            local stop = weapons.counter + 30
            wait(function() return weapons.struck ~= nil or weapons.counter > stop end)
            traffic:remove(shooter, false)
            weapons:clear()
        end
        for _, goal in ipairs({ 13, 4 }) do
            local victim = spawnTarget(180, 300)
            -- Any hit now takes it past destruction: the sturdiest ship would outlast one rocket from further off.
            DamageRules.setPool(victim.condition, 5 - victim.condition.maxArmor)
            assert(victim.condition.disabled and not victim.condition.dying)
            shoot(goal, victim, victim.body.motion)
            assert(weapons.struck == victim, "The rocket missed")
            assert(victim.condition.disabled and (not victim.condition.dying) == (goal == 13), "Raid, goal " .. goal)
            if not victim.removed then traffic:remove(victim, false) end
        end
        -- A rocket's blast beside the cloaked player leaves the cloak on; a rocket that strikes ends it.
        local bystander = spawnTarget(0, 0)
        local reach = weapons.weapons[rocket].blastRadius
        pilot.condition.immune, pilot.playerCloaked = false, true
        weapons:blast(weapons.weapons[rocket], m.x + math.floor(reach / 2), m.y, nil, bystander)
        assert(pilot.condition.pool < pilot.condition.maxShields and pilot.playerCloaked, "A blast ended the cloak")
        pilot.condition.immune = true
        traffic:remove(bystander, false)
        shoot(4, weapons:playerTarget(), m)
        assert(weapons.struck == weapons:playerTarget() and not pilot.playerCloaked, "A rocket left the cloak on")
        print("WEAPONS_HITS_OK")
        print(("WEAPONS_SUMMARY %d weapons: %d fired (%d damaging, %d without damage), %d fighter bays; "
            .. "%d shots, %d beams, %d hits, %d beam hits, %d blasts (%d reaching the player), %d explosions, %d sounds")
            :format(#ids, fired, damaging, silent, skipped, t.launched, t.beams, t.hits, t.beamHits, t.blasts,
                t.ownBlasts or 0, t.explosions, t.sounds))
        print("WEAPONS_LIVE_OK")
        return "done"
    end)

    return function()
        local ok, result = coroutine.resume(steps)
        assert(ok, result)
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
