-- Fixed-seed window fixture. All damage goes through the flight hit adapter.
DamageCheck = {}

function DamageCheck.states()
    local directory = assert(os.getenv("EVO_DAMAGE_STATE"))
    local sequence = 0
    return function(phase, command, capture)
        sequence = sequence + 1
        local path = directory .. "/state-" .. sequence .. ".txt"
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\n%s\n%s\n"):format(
            sequence, phase, Kestrel.scaleFactor(), command or "", capture or ""))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
end

function DamageCheck.rejected(view)
    local state = DamageCheck.states()
    local shown
    return function(now)
        if not shown then
            assert(view.message == "This Strict pilot is dead.", tostring(view.message))
            state("refused", "", "damage-strict-refused.png")
            print("DAMAGE_STRICT_REJECTED_OK")
            shown = now
        elseif now - shown > 1.25 then
            state("complete")
            os.exit(0)
        end
    end
end

function DamageCheck.new(mode, c)
    local traffic, player, body = c.traffic, c.pilot, c.body
    local damage, legal = traffic.damage, c.legal
    local state = DamageCheck.states()
    local phase, started, phaseTime = "landed"
    local ship, inside, outside, frameStart, poolStart, hitTime, explosion, legalBefore, killsBefore, heading, speed
    local samples, firstMeasured
    local lastPortCredits = player.credits
    local once = OriginalBehaviour.isFixed("repeatKillCredit")
    local lethalCredits = once and 1 or 2
    local label = TextEntity(" ")
    label.position = Point(12, 12)
    label.anchorPoint = AxisOrigin.TopLeft
    label.textColor = Color(255, 222, 130, 255)
    Scene.current:addEntity(label)
    local force = traffic.force

    damage.onExplosion = function(target, event, escaped)
        if target == ship or target == player then
            explosion = { target = target, event = event, escaped = escaped, frame = damage.frame }
        end
    end

    local function person(id)
        for _, candidate in ipairs(traffic.ships) do
            if candidate.person and candidate.person.id == id then return candidate end
        end
    end

    local function show(text) label.text = text end

    local function damageTo(target, pool, source)
        local condition = target.condition
        local amount = condition.pool - pool
        assert(amount >= 0)
        if condition.pool < 0 then
            assert(damage:hit(source, target, amount, 0))
        else
            assert(damage:hit(source, target, 0, amount))
        end
        assert(condition.pool == pool)
    end

    local function kill(target, source)
        damageTo(target, -target.condition.maxArmor - 1, source)
        assert(target.condition.dying and target.condition.lastHit == source)
        explosion = nil
    end

    local function spawnAt(id, x, y)
        local spawned = { shipId = id, class = traffic.rules.data.ships[id], govt = -1, aiType = 0 }
        traffic:spawn({ spawned }, body.position, false)
        spawned.body.position = Point(x, y)
        spawned.body:halt()
        return spawned
    end

    local function expectedRecharge(target, first, last, pool)
        local condition = target.condition
        for frame = first + 1, last do
            if frame % 1025 % condition.rechargeInterval == 0 then
                local value = pool + condition.shieldGain
                pool = value < 0 and math.ceil(value) or math.floor(value)
            end
        end
        return pool
    end

    return function(_, now)
        started = started or now
        assert(now - started < 65, "Damage check timed out at " .. phase)
        if phase == "landed" then
            assert(c.port() and player.systemId == 128 and player.portId == 128)
            state("launch", "key Enter")
            phase = "entry"
        elseif phase == "entry" and not c.port() then
            assert(traffic.system.id == 128)
            if mode == "combat-restore" then
                assert(player.killedPersons[638] and not person(638))
                assert(not player.killedPersons[133])
                print("DAMAGE_PERSON_COLD_RESTORE_OK")
                show("Cold reload: defeated person still absent")
                state("reload", "", "damage-person-reload.png")
                phase, phaseTime = "complete", now
            elseif mode == "combat" then
                assert(person(638) and person(638).forced)
                for _, candidate in ipairs(traffic.ships) do
                    if not candidate.person and candidate.govt == 128 and candidate.shipId == 128 then
                        ship = candidate
                        break
                    end
                end
                if not ship then ship = spawnAt(128, body.position.x + 100, body.position.y); ship.govt = 128 end
                local record = assert(ClassicRecord.load(Resource.Descriptor.typedIdentified("wëap", 128),
                    OverrideLayouts["wëap"]))
                legalBefore = legal:record(player, 128)
                assert(damage:hit(FlightDamage.playerSource, ship, record))
                assert(legal:record(player, 128) == legalBefore)
                damageTo(ship, 0, FlightDamage.playerSource)
                frameStart, hitTime = damage.frame or 0, now
                show(("Ship #%d shields depleted"):format(ship.shipId))
                state("shields", "", "damage-shields.png")
                phase = "recharge"
            else
                local condition = player.condition
                assert(player.strict == (mode == "strict") and (not not c.stats().escapePod) == (mode == "pod"))
                player.credits = player.credits + 123
                damageTo(player, -math.floor(condition.maxArmor / 2), "fixture NPC")
                assert(-condition.pool >= condition.disableDamage and not condition.disabled and not condition.dying)
                body:halt()
                heading = body.rotation.degrees
                state("flight", "key Fly", "damage-" .. mode .. "-armor.png")
                phase, phaseTime = "player-dying", now
            end
        elseif phase == "recharge" and now - hitTime >= 3 then
            local condition = ship.condition
            local expected = expectedRecharge(ship, frameStart, damage.frame, 0)
            assert(condition.pool == expected and expected > 0)
            print(("DAMAGE_RECHARGE_OK ship %d interval %d, %d frames, %d shield points"):format(
                ship.shipId, condition.rechargeInterval, damage.frame - frameStart, condition.pool))
            show(("Recharge every %d steps: %d shield points"):format(condition.rechargeInterval, condition.pool))
            state("recharge", "", "damage-recharge.png")
            phase, phaseTime = "armor-damage", now
        elseif phase == "armor-damage" and now - phaseTime >= 0.8 then
            poolStart = 2 - ship.condition.disableDamage
            damageTo(ship, poolStart, FlightDamage.playerSource)
            assert(not ship.condition.disabled)
            frameStart, phase = damage.frame, "armor-recharge"
        elseif phase == "armor-recharge" and damage.frame - frameStart >= ship.condition.rechargeInterval then
            local expected = expectedRecharge(ship, frameStart, damage.frame, poolStart)
            assert(ship.condition.pool == expected and poolStart < expected and expected < 0 and not ship.condition.disabled)
            print(("DAMAGE_ARMOR_RECHARGE_OK pool %d to %d while enabled"):format(poolStart, expected))
            show(("Armor recovering while enabled: %d / %d"):format(ship.condition.armor, ship.condition.maxArmor))
            state("armor", "", "damage-armor-recharge.png")
            phase, phaseTime = "disable", now
        elseif phase == "disable" and now - phaseTime >= 0.8 then
            local condition = ship.condition
            damageTo(ship, 1 - condition.disableDamage, FlightDamage.playerSource)
            assert(not condition.disabled)
            ship.body:halt()
            ship.body:applyForce(ship.body:forceVectorValue(2), true)
            speed = ship.body.speed
            ship.controller = function() error("Disabled controller ran") end
            damageTo(ship, -condition.disableDamage, FlightDamage.playerSource)
            local penalty = legal:penalty(ship.govt, "Disab")
            assert(penalty > 0 and condition.disabled and not condition.dying)
            assert(legal:record(player, 128) == legalBefore - penalty)
            show(("Disabled at %d damage • Sol record %d"):format(-condition.pool, legal:record(player, 128)))
            state("drift", "", "damage-npc-drift.png")
            phase, frameStart = "drift", damage.frame
        elseif phase == "drift" and damage.frame - frameStart >= 210 then
            local frames = damage.frame - frameStart
            local expected = speed * 0.995 ^ frames
            assert(math.abs(expected - ship.body.speed) < 0.001 and ship.body.speed < 1 and ship.condition.shields == 0)
            print(("DAMAGE_DISABLE_OK at %d damage; drift %.3f to %.3f px/s in %d steps; Sol record %d to %d"):format(
                -ship.condition.pool, speed, ship.body.speed, frames, legalBefore, legal:record(player, 128)))
            legalBefore, killsBefore = legal:record(player, 128), 99
            player.kills = killsBefore
            kill(ship, FlightDamage.playerSource)
            assert(player.kills == killsBefore + ship.condition.crew)
            hitTime = damage.frame
            phase = "repeat-hit"
        elseif phase == "repeat-hit" and damage.frame > hitTime then
            damageTo(ship, ship.condition.pool - 1, FlightDamage.playerSource)
            assert(player.kills == killsBefore + lethalCredits * ship.condition.crew)
            show(("Breaking up • Crew %d added %s"):format(ship.condition.crew, once and "once" or "on each hit"))
            state("dying", "", "damage-npc-dying.png")
            phase = "explosion"
        elseif phase == "explosion" and explosion then
            local steps = explosion.frame - hitTime
            assert(explosion.target == ship and ship.removed and steps == ship.condition.deathDelay - 2)
            assert(explosion.event.mass == ship.class.fields.Mass)
            local penalty = legal:penalty(ship.govt, "Kill")
            assert(penalty > 0 and legal:record(player, 128) == legalBefore - lethalCredits * penalty)
            local _, oldBand = CombatRating.fromKills(killsBefore)
            local _, band = CombatRating.fromKills(player.kills)
            assert(oldBand ~= band)
            print(("DAMAGE_KILL_OK breakup %d steps; Crew %d %s; kills %d to %d, %s to %s; Sol record %d to %d"):format(
                steps, ship.condition.crew, once and "once" or "twice", killsBefore, player.kills, oldBand, band,
                legalBefore, legal:record(player, 128)))
            show(("Removed • %d kills • %s • Sol %d"):format(player.kills, band, legal:record(player, 128)))
            state("kill", "", "damage-kill.png")
            -- Stage the blast edge in camera view, away from the player and natural traffic.
            local x, y = body.position.x - 280, body.position.y - 130
            ship = spawnAt(129, x, y)
            local halfWidth = DamageRules.blast(ship.condition.mass)
            inside = spawnAt(128, x + halfWidth, y - halfWidth)
            outside = spawnAt(128, x + halfWidth + 1, y + halfWidth)
            damageTo(inside, -40, "fixture NPC")
            damageTo(outside, -40, "fixture NPC")
            kill(ship, "fixture NPC")
            phase = "blast"
        elseif phase == "blast" and explosion then
            assert(explosion.target == ship and ship.removed)
            assert(inside.condition.pool == -48 and not inside.condition.dying and inside.body.speed > 0)
            assert(outside.condition.pool == -40 and outside.body.speed == 0)
            print("DAMAGE_BLAST_OK Mass 250, square half-width 87; inside pool -40 to -48, outside stays -40")
            show("Blast edge • armor damage capped • outside untouched")
            state("blast", "", "damage-blast.png")
            ship = assert(person(638))
            kill(ship, FlightDamage.playerSource)
            phase = "person"
        elseif phase == "person" and explosion then
            assert(explosion.target == ship and not explosion.escaped and ship.removed and player.killedPersons[638])
            traffic:enter(traffic.system, body.position, player)
            assert(not person(638))
            traffic.force = { kind = "person", id = 133, system = 128 }
            traffic:enter(traffic.system, body.position, player)
            ship = assert(person(133))
            kill(ship, FlightDamage.playerSource)
            phase = "person-escape"
        elseif phase == "person-escape" and explosion then
            assert(explosion.target == ship and explosion.escaped and ship.removed and not player.killedPersons[133])
            traffic:enter(traffic.system, body.position, player)
            assert(person(133))
            traffic.force = force
            print("DAMAGE_PERSON_OK forced 638 stays absent on reentry; 133 ejected and returned")
            local dude = traffic.rules.data.dudes[129]
            local choices = traffic.rules:dudeOptions(dude, traffic.system, player.tracker.state, true)
            traffic.pending = {}
            while #traffic.ships < 35 do
                traffic:spawn(traffic.rules:dudeGroup(dude, choices, traffic.random), body.position, false)
            end
            assert(#traffic.ships == 35)
            for _, candidate in ipairs(traffic.ships) do
                if candidate.condition.pool > 0 then damageTo(candidate, 0, "fixture NPC") end
            end
            damageTo(player, 0, "fixture NPC")
            show("35 NPCs + player • shield recharge")
            state("stress", "", "damage-36-ships.png")
            samples, firstMeasured, phase = 0, now, "performance"
        elseif phase == "performance" then
            samples = samples + 1
            assert(#traffic.ships == 35)
            if now - firstMeasured >= 4 then
                local rate = samples / (now - firstMeasured)
                assert(rate >= 55, ("Only %.1f updates/s"):format(rate))
                print(("DAMAGE_PERFORMANCE_OK 36 ships, %.1f updates/s (%d updates)"):format(rate, samples))
                c.landEarth()
                assert(c.port())
                local restored = assert(c.readSave())
                assert(restored.killedPersons[638] and not restored.killedPersons[133])
                label.text = " "
                phase, phaseTime = "complete", now
            end
        elseif phase == "player-dying" and now - phaseTime >= 1.7 then
            assert(not c.port() and not c.warp() and body.rotation.degrees ~= heading and body.speed > 0)
            print(("DAMAGE_PLAYER_FLIGHT_OK at armor %d of %d, speed %.2f"):format(
                player.condition.armor, player.condition.maxArmor, body.speed))
            kill(player, "fixture NPC")
            hitTime = damage.frame
            state("dying", "", "damage-" .. mode .. "-dying.png")
            if mode == "pod" then state("eject", "key Eject") end
            phase = "player-result"
        elseif phase == "player-result" and explosion then
            local steps = player.condition.destroyed and player.condition.outcomeRemaining
            if steps and steps > 0 then
                assert(not c.port() and not player.dead)
                return
            end
            -- Strict and ordinary deaths end on the Main Screen (damage.md, "After the player's breakup").
            if mode ~= "pod" then
                local screen = c.mainScreen()
                if not screen then return end
                local shown = screen.state()
                if shown.phase ~= "ready" or shown.animating or shown.overlay then return end
            end
            local breakup = explosion.frame - hitTime
            assert(breakup == explosion.event.deathDelay * 3 - 2)
            assert(damage.frame - explosion.frame == 240)
            print(("DAMAGE_PLAYER_TIMER_OK %d breakup steps + 240 wait"):format(breakup))
            local restored = assert(c.readSave())
            local function enterShip()
                local screen = assert(c.mainScreen(), "No Main Screen after the death")
                for index, name in ipairs(MainScreen.names) do
                    if name == "enter" then return screen, index end
                end
            end
            if mode == "strict" then
                assert(not explosion.escaped and player.dead and restored.dead and restored.strict
                    and restored.armor == 0 and restored.credits == lastPortCredits + 123)
                local after = c.afterDeath()
                assert(after.pilot == player and after.ended)
                local screen, enter = enterShip()
                screen.press(enter)
                local events = screen.state().events
                assert(events[#events] == "enter refused", "Enter Ship took a dead Strict pilot")
                print("DAMAGE_STRICT_OK dead pilot checkpointed at outcome; Main Screen refuses Enter Ship")
            elseif mode == "pod" then
                assert(explosion.escaped and not restored.dead and player.portId == 128 and player.systemId == 128
                    and player.shipId == 128 and not c.stats().escapePod and restored.credits == lastPortCredits + 123)
                assert(c.text() or c.pendingText())
                print("DAMAGE_POD_OK Ctrl+E, Earth/Sol, Shuttle, dësc 1900")
            else
                local shown = assert(c.afterDeath().pilot, "No pilot on the Main Screen after the death")
                assert(not explosion.escaped and not player.dead and not restored.dead and shown ~= player
                    and not shown.dead and shown.credits == lastPortCredits and shown.portId == 128)
                assert(enterShip())
                print("DAMAGE_STANDARD_OK Main Screen with the last landing checkpoint, ready for Enter Ship")
            end
            state("result", "", "damage-" .. mode .. "-result.png")
            phase, phaseTime = "complete", now
        elseif phase == "complete" and now - phaseTime >= 1.25 then
            state("complete")
            print("DAMAGE_LIVE_OK " .. mode)
            return "done"
        end
    end
end

