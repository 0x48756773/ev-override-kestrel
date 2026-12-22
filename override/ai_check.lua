-- WP4.3c live check: scripted scenarios for the AI in flight (PORT-PLAN WP4.3's acceptance), run in the
-- player's system. Each scenario clears the traffic, spawns its ships near the player and runs the game
-- until the ships do what ai.md says, or fails after a frame limit. run.ps1 runs it in both settings.
-- WP4.1d adds fighter bays (a carrier's and the player's), jamming and smoke. WP4.3d adds the escort keys
-- and their voice cues, the piracy police (DoGoodSamaritan) and boarding a fighter into the bay.
AICheck = {}

function AICheck.new(c)
    local traffic, body, pilot, weapons, legal = c.traffic, c.body, c.pilot, c.weapons, c.legal
    local ai, comms = traffic.ai, traffic.comms
    local requests = assert(os.getenv("EVO_AI_KEYS"))
    local sequence = 0
    local function key(name)
        sequence = sequence + 1
        local path = ("%s/key-%d.txt"):format(requests, sequence)
        local file = assert(io.open(path .. ".tmp", "wb"))
        assert(file:write(name .. "\n"))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end
    local function wait(predicate)
        while not predicate() do coroutine.yield() end
    end
    -- Run up to n game steps, or until done() holds; return the steps taken, or nil on time-out.
    local function run(n, done)
        local start = weapons.counter
        wait(function() return weapons.counter - start >= n or done() end)
        if done() then return weapons.counter - start end
    end
    local function order(keyName, command, accepted)
        key(keyName)
        local steps = run(180, function()
            return comms.noticeText == AIRules.escortMessages[command] and accepted()
        end)
        assert(steps, ("No escort order for %s: %s"):format(keyName, tostring(comms.noticeText)))
        assert(comms.noticeEnd == comms.frame + 120, "The order notice should display for 120 frames")
        print(("AI_CHECK %s issued order %d through the real window"):format(keyName, command))
    end
    local function released()
        assert(run(120, function() return not ai.escortLatch end), "The escort key is still held")
    end
    local function clear()
        traffic.pending = {}
        for index = #traffic.ships, 1, -1 do traffic:remove(traffic.ships[index], false) end
    end
    local function classWith(test)
        local best
        for id, class in pairs(traffic.rules.data.ships) do
            if id ~= 191 and test(class.fields) and (not best or id < best) then best = id end
        end
        return assert(best, "no ship class for a scenario")
    end
    local trader = classWith(function(f) return f.InherentAI == 1 and f.Maneuver > 0 end)
    local brave = classWith(function(f) return f.InherentAI == 2 and f.Maneuver > 0 end)
    local warship = classWith(function(f)
        return f.InherentAI == 3 and f.Speed >= 200 and f.WeapType[1] >= 128 and f.WeapCount[1] > 0
    end)
    -- No stock class has inherent AI 4: interceptors come from dudes and fleets.
    local interceptor = warship

    local current
    local function spawn(id, x, y, options)
        options = options or {}
        local ship = { shipId = id, class = traffic.rules.data.ships[id], govt = options.govt or -1,
            aiType = options.ai, playerEscort = options.escort }
        traffic:spawn({ ship }, body.position, false)
        local m = body.motion
        ship.body.position = Point(m.x + x, m.y + y)
        ship.body:halt()
        assert(ship.ai, "the AI took no slot for the ship")
        current = ship
        return ship
    end
    local function distance(ship)
        local a, b = ship.body.motion, body.motion
        return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
    end
    local function state()
        local r = current and current.ai
        if not r then return "no ship" end
        return ("ai %d goal %d target %d dest %d planetPick %d landed %d timer %d at %d,%d speed %.1f,%.1f present %s"):format(
            r.ai, r.goal, r.target, r.dest or -9, r.planetPick or -9, r.landed or -9, r.timer or 0, r.x, r.y, r.vx, r.vy,
            tostring(r.present))
    end
    -- The colour an IFF-equipped radar gives the ship.
    local function iffKind(ship)
        local out = {}
        CombatPanelRules.radar(out, CombatPanelLayout.radar, ship.body.motion, {}, { ship }, true)
        return out[3]
    end
    local function report(name, steps, detail)
        assert(steps, ("AI_CHECK %s: timed out (%s; %s)"):format(name, detail or "", state()))
        print(("AI_CHECK %s: ok after %d steps%s"):format(name, steps, detail and (", " .. detail) or ""))
    end

    local steps = coroutine.create(function()
        wait(function() return not c.port() and not c.warp() and traffic.system and weapons.epoch == traffic.epoch end)
        body:halt()
        pilot.condition.immune = true
        local system = traffic.system
        local hits, struck = {}, {}
        local hit = traffic.damage.hit
        traffic.damage.hit = function(damage, source, target, ...)
            if target == pilot and type(source) == "table" then hits[source] = (hits[source] or 0) + 1 end
            if type(source) == "table" and type(target) == "table" then struck[target] = source end
            return hit(damage, source, target, ...)
        end

        -- Type 3: a warship of the system's government attacks a player with a bad record there.
        clear()
        local govtId = system.fields.Govt
        local govt = assert(legal:government(govtId), "the check's system needs a government")
        local record = legal:record(pilot, system.id)
        legal:setRecord(pilot, system.id, -govt.fields.CrimeTol - 100)
        local ship = spawn(warship, 350, 0, { govt = govtId })
        ship.ai.aggression = 3
        report("warship attacks", run(300, function() return ship.ai.target == 0 and ship.ai.goal == 4 end))
        report("warship hits the player", run(900, function() return (hits[ship] or 0) > 0 end),
            ("%d hits"):format(hits[ship] or 0))
        report("attacker shows as hostile", run(5, function() return iffKind(ship) == "hostile" end))
        legal:setRecord(pilot, system.id, record)

        -- Other ships' fire: a warship attacks a brave trader of another government; its shots hit, and
        -- the trader turns on it (the hit reaction). A trader can't shoot first and make the warship flee.
        clear()
        local otherGovt
        for id in pairs(legal.governments) do
            if id ~= govtId and (not otherGovt or id < otherGovt) then otherGovt = id end
        end
        local victim = spawn(brave, -250, 0, { govt = otherGovt })
        ship = spawn(warship, 250, 0, { govt = govtId })
        ship.ai.goal, ship.ai.target = 4, victim.slot
        report("ship hits ship", run(900, function() return struck[victim] == ship end))
        report("ship fights back", run(5, function() return victim.ai.target == ship.slot end),
            ("provoked %d"):format(victim.ai.provoked))

        -- Type 1: a trader picks an inhabited planet, lands, then leaves the system.
        clear()
        local planet
        for _, object in ipairs(system.objects) do
            local f = object.fields
            if f.Flags % 2 == 1 and math.floor(f.Flags / 0x20) % 2 == 0 then planet = object break end
        end
        planet = assert(planet, "the check's system needs an inhabited planet")
        local px, py = planet.fields.xPos, planet.fields.yPos
        local m = body.motion
        ship = spawn(trader, px - m.x + 300, py - m.y)
        -- The trader picks one of the system's planets at random (ai.md, "Picking a planet").
        report("trader lands", run(1500, function() return ship.ai.landed >= 0 end),
            ("on spob %d"):format(ship.ai.landed + 128))
        ship.ai.timer = 1
        report("trader leaves", run(60, function() return ship.ai.goal == 2 end))

        -- A ship leaving the system jumps out and is gone.
        clear()
        ship = spawn(trader, 3000 - m.x, 3000 - m.y)
        ship.ai.goal, ship.ai.landed = 2, planet.id - 128
        report("ship jumps out", run(900, function() return ship.removed end))

        -- Type 1 under fire: a hit from the player makes a wimpy trader flee.
        clear()
        ship = spawn(trader, 200, 0)
        traffic.damage:hit("player", ship, 1, 1, { provoke = true, intended = true })
        report("wimpy trader flees", run(5, function() return ship.ai.goal == 3 end))

        -- Type 2 under fire: a brave trader fights back.
        clear()
        ship = spawn(brave, 200, 0)
        traffic.damage:hit("player", ship, 1, 1, { provoke = true, intended = true })
        report("brave trader fights back", run(5, function() return ship.ai.goal == 4 and ship.ai.target == 0 end))

        -- Type 4: an interceptor with nothing to attack flies up to another ship to scan it.
        clear()
        local other = spawn(trader, -400, 0)
        ship = spawn(interceptor, 400, 0, { ai = 4 })
        report("interceptor scans", run(120, function()
            return ship.ai.goal == 7 and ship.ai.target ~= -1
        end), ("target slot %d"):format(ship.ai.target))
        assert(iffKind(other) == "neutral", "An untouched trader should not show as hostile")

        -- Type 6: the player's escort follows the player.
        clear()
        ship = spawn(trader, 900, 0, { escort = true, ai = 6 })
        local start = distance(ship)
        report("escort follows", run(900, function() return distance(ship) < 250 end),
            ("from %d to %d pixels"):format(start, distance(ship)))
        assert(iffKind(ship) == "escort", "The player's escort should not show as hostile")

        -- WP4.1d. A carrier attacking the player launches a fighter (AI type 5 under it); with no target the
        -- fighter flies back and lands in its bay.
        clear()
        local carrierClass, bayId
        for id, class in pairs(traffic.rules.data.ships) do
            local f = class.fields
            for slot, w in ipairs(f.WeapType) do
                local W = weapons.weapons[w]
                if W and W.guidance == 99 and f.WeapCount[slot] > 0 and f.AmmoLoad[slot] > 0
                   and (not carrierClass or id < carrierClass) then carrierClass, bayId = id, w end
            end
        end
        assert(carrierClass, "no carrier class")
        local carrier = spawn(carrierClass, 500, 0, { govt = govtId })
        legal:setRecord(pilot, system.id, -govt.fields.CrimeTol - 100)
        carrier.ai.goal, carrier.ai.target, carrier.ai.aggression = 4, 0, 3
        local bay = carrier.ai.weapons[bayId - 128]
        local aboard = bay.ammo
        local fighter
        report("carrier launches a fighter", run(900, function()
            for _, s in ipairs(traffic.ships) do
                if s.launched and s.ai and s.ai.leader == carrier.slot then fighter = s return true end
            end
        end), ("bay %d, class %d"):format(bayId, carrierClass))
        legal:setRecord(pilot, system.id, record)
        assert(fighter.ai.ai == 5 and bay.ammo == aboard - 1, "the launch spends one fighter")
        current = fighter
        -- A fighter keeps attacking a target it holds (ai.md, fighter step 1). With neither it nor its carrier
        -- holding one, it goes back to the carrier (step 2) and lands.
        carrier.ai.goal, carrier.ai.target, carrier.ai.dest = 0, -1, -1
        fighter.ai.goal, fighter.ai.target = 0, -1
        carrier.controller = function(s) s.body:halt() end
        report("fighter lands on its carrier", run(2400, function() return fighter.removed end),
            ("bay %d of %d"):format(bay.ammo, aboard))
        assert(bay.ammo >= aboard - 1 + 1, "the fighter is back in its bay")

        -- The player's bay: a fighter of the player's (leader 0) leaves, and lands back in the bay.
        clear()
        local savedState, savedOutfits = pilot.weaponState, {}
        for id, n in pairs(pilot.outfits) do savedOutfits[id] = n end
        local fixture = { weapons = { [bayId] = 1 }, ammunition = { [bayId] = 2 }, builtIn = { [bayId] = true } }
        pilot.weaponState = fixture
        weapons.reload[bayId] = 0
        local launched = weapons:fire(bayId, nil, false)
        local mine
        for _, s in ipairs(traffic.ships) do if s.playerFighter then mine = s end end
        assert(launched == 1 and mine and mine.ai.leader == 0 and fixture.ammunition[bayId] == 1,
            "the player's bay launched a fighter")
        current = mine
        -- Idle, the player's fighter follows the player (goal 10).
        report("player's fighter follows", run(300, function() return mine.ai.goal == 10 end))
        -- WP4.3d: Escort Retarget sends it at the player's target. The prey is kept one hit from disabled;
        -- the hit that disables it brings the victory cue (snd 720-723) after the new-target cue (710-715).
        local prey = spawn(trader, 250, 150)
        prey.controller = function(s)
            s.body:halt()
            if not s.condition.disabled then DamageRules.setPool(s.condition, 1 - s.condition.disableDamage) end
        end
        current = mine
        traffic.panel.target = prey
        order("F", 2, function() return mine.ai.goal == 4 and mine.ai.target == prey.slot end)
        released()
        report("player's fighter attacks the target", run(1800, function() return prey.condition.disabled end))
        local heard = ai.voicesHeard or {}
        report("new target and victory cues", run(900, function()
            heard = ai.voicesHeard or {}
            return heard[71] and heard[72]
        end), ("snd %s and %s"):format(tostring(heard[71]), tostring(heard[72])))
        traffic.panel.target = nil
        -- Recall with Option: fighters back to the mothership (PowerPC 0x10009470).
        order("Option+C", 0, function() return mine.ai.goal == 5 and mine.ai.dest == 0 end)
        released()
        report("player's fighter lands", run(2400, function() return mine.removed end),
            ("ammunition %d"):format(fixture.ammunition[bayId]))
        assert(fixture.ammunition[bayId] == 2, "the player's fighter is back in its bay")

        -- WP4.3d: boarding a disabled ship of the bay's class adds it to the bay (PowerPC 0x10027830 and
        -- 0x1005F0B8): it is repaired, flies home and lands.
        clear()
        local bayOutfit = weapons.options.outfits.outfits[weapons.options.outfits.ammoOutfit[bayId]]
        local bayMax = bayOutfit.fields.Max
        fixture.ammunition[bayId] = bayMax - 1
        local stray = spawn(weapons.weapons[bayId].ammoType, 0, 0)
        stray.controller = function(s) s.body:halt() end
        DamageRules.setPool(stray.condition, -stray.condition.disableDamage)
        local h = body.motion.heading
        stray.body.motion.heading, stray.body.physics.rotation = h, Angle(h - 90)
        body:halt()
        run(2, function() return false end)
        traffic.panel.target = stray
        local boardRecord = legal:record(pilot, system.id)
        traffic.boarding:tryBoard()
        assert(stray.playerFighter and stray.ai.goal == 5 and stray.ai.leader == 0 and not stray.condition.disabled
            and comms.noticeText == FlightBoarding.bayMessage and comms.noticeEnd == comms.frame + 250,
            "the boarded ship did not join the bay or show its notice for 250 frames")
        traffic.panel.target = nil
        stray.controller = nil
        current = stray
        report("boarded fighter lands in the bay", run(2400, function() return stray.removed end),
            ("ship %d, bay %d of %d"):format(stray.shipId, fixture.ammunition[bayId], bayMax))
        assert(fixture.ammunition[bayId] == bayMax, "the boarded fighter is in the bay")
        -- A full bay: the next one opens the boarding dialog instead.
        clear()
        stray = spawn(weapons.weapons[bayId].ammoType, 0, 0)
        stray.controller = function(s) s.body:halt() end
        DamageRules.setPool(stray.condition, -stray.condition.disableDamage)
        stray.body.motion.heading, stray.body.physics.rotation = h, Angle(h - 90)
        run(2, function() return false end)
        traffic.panel.target = stray
        traffic.boarding:tryBoard()
        assert(not stray.playerFighter and traffic.boarding.view, "a full bay took the boarded ship")
        traffic.boarding:close()
        traffic.panel.target = nil
        print(("AI_CHECK full bay opens the boarding dialog: ok, bay %d of %d"):format(fixture.ammunition[bayId], bayMax))
        legal:setRecord(pilot, system.id, boardRecord)
        pilot.weaponState, pilot.outfits = savedState, savedOutfits

        -- WP4.3d: the escort keys for an escort. Hold Position, once per press, with its message and cue
        -- (snd 730); then Recall forms it up again (goal 12, snd 700-703).
        clear()
        local escortShip = spawn(trader, 300, 0, { escort = true, ai = 6 })
        report("escort follows before the order", run(60, function() return escortShip.ai.goal == 10 end))
        order("V", 3, function() return escortShip.ai.goal == 6 end)
        local holdKey = Preferences.bindings.escortHold
        assert(Preferences.down(ai.options.scene, holdKey), "V must still be down for the latch check")
        -- If the order repeated while held it would change this goal back to Hold.
        escortShip.ai.goal = 10
        run(2, function() return false end)
        assert(Preferences.down(ai.options.scene, holdKey) and escortShip.ai.goal == 10,
            "a held key gave a second order")
        escortShip.ai.goal = 6
        released()
        report("hold cue", run(600, function() return ai.lastVoice == 730 end))
        local held = escortShip.body.motion
        local hx, hy = held.x, held.y
        run(90, function() return false end)
        local moved = math.max(math.abs(escortShip.body.motion.x - hx), math.abs(escortShip.body.motion.y - hy))
        print(("AI_CHECK escort holds position: ok, moved %d pixels in 90 steps, goal %d"):format(moved, escortShip.ai.goal))
        -- The command's goal 12 becomes goal 10 in the escort's AI on the same flight step.
        order("C", 1, function()
            return escortShip.ai.goal == 10 and escortShip.ai.dest == 0 and escortShip.ai.timer >= 99
        end)
        released()
        report("acknowledged cue", run(600, function() return ai.lastVoice and ai.lastVoice >= 700 and ai.lastVoice < 710 end),
            ("snd %d"):format(ai.lastVoice or -1))

        -- WP4.3d: DoGoodSamaritan. The player's shot at a trader brings a warship of the trader's government
        -- straight away (PowerPC 0x10062960, step 4), whatever the player's record.
        clear()
        local police
        for id, g in pairs(legal.governments) do
            local f = g.fields.Flags % 65536
            if bit.band(f, 0x821) == 0 and (not police or id < police) then police = id end
        end
        legal:setRecord(pilot, system.id, 0)
        local victim = spawn(trader, 0, -120, { govt = police })
        victim.controller = function(s) s.body:halt() end
        local guard = spawn(warship, -600, 0, { govt = police })
        report("police idle before the shot", run(30, function() return guard.ai.goal ~= 4 end))
        pilot.weaponState = { weapons = { [129] = 1 }, ammunition = {}, builtIn = { [129] = true } }
        weapons.struck = nil
        local shotAt
        current = guard
        report("police respond to the player's shot", run(600, function()
            if weapons.struck == victim and not shotAt then shotAt = weapons.counter end
            if not shotAt then weapons.reload[129] = 0; weapons:fire(129, victim, false) end
            return guard.ai.goal == 4 and guard.ai.target == 0
        end), ("government %d, %d steps after the hit"):format(police, weapons.counter - (shotAt or weapons.counter)))
        legal:setRecord(pilot, system.id, record)
        pilot.weaponState = savedState

        -- Jamming. Stock homing weapons are Guidance 2, loaded as Seeker 0x30FE: 50% jammed by every type.
        -- Against a player carrying type 0 jamming at level 2 the missile turns away on about half its
        -- turns; unjammed it only ever turns toward the player.
        local missile, jammer, jammers = nil, nil, {}
        for id, W in pairs(weapons.weapons) do
            if W.guidance == 1 and W.seeker % 0x20 >= 0x10 and (not missile or id < missile) then missile = id end
        end
        for id, outfit in pairs(weapons.options.outfits.outfits) do
            local f = outfit.fields
            if f.ModType == 10 or f.ModType2 == 10 then jammers[#jammers + 1] = id end
            if f.ModType == 10 and f.ModVal % 0x20 >= 0x10 and (not jammer or id < jammer) then jammer = id end
        end
        assert(missile and jammer, "no jammable missile or type 0 jammer in the data")
        local function shoot(jammed)
            clear()
            -- Only the chosen jammer, or none: the check's pilot may own others.
            for _, id in ipairs(jammers) do pilot.outfits[id] = nil end
            if jammed then pilot.outfits[jammer] = 1 end
            local shooter = spawn(warship, 0, 400, { govt = govtId })
            shooter.controller = function(s) s.body:halt() end
            -- Facing east, across the line to the player: the missile has to turn to follow.
            shooter.body.motion.heading, shooter.body.physics.rotation = 90, Angle(0)
            -- No interference, which confuses missiles at random and would turn them either way.
            weapons.interference = 0
            local before = #weapons.shots
            weapons:npcShot(shooter, weapons:playerTarget(), missile, 1)
            local shot = weapons.shots[before + 1]
            assert(shot and shot.weapon.id == missile, "the missile was not fired")
            local toward, away, prev = 0, 0, shot.heading
            run(60, function()
                if shot.removed then return true end
                if shot.heading ~= prev then
                    local m = body.motion
                    local bearing = WeaponRules.headingTo(m.x - shot.x, m.y - shot.y)
                    local step = (shot.heading - prev + 540) % 360 - 180
                    if ((bearing - prev) % 360 < 180) == (step > 0) then toward = toward + 1 else away = away + 1 end
                    prev = shot.heading
                end
                return false
            end)
            return toward, away
        end
        local interference = weapons.interference
        local clearToward, clearAway = shoot(false)
        local jammedToward, jammedAway = shoot(true)
        for _, id in ipairs(jammers) do pilot.outfits[id] = savedOutfits[id] end
        weapons.interference = interference
        assert(clearAway <= 1 and jammedAway >= 3 and jammedAway > clearAway,
            ("jamming made no difference: unjammed %d toward %d away, jammed %d toward %d away"):format(
                clearToward, clearAway, jammedToward, jammedAway))
        print(("AI_CHECK jammed missile turns away: ok, unjammed %d turns toward and %d away, jammed %d toward and %d away, weapon %d, jammer %d"):format(
            clearToward, clearAway, jammedToward, jammedAway, missile, jammer))

        -- Smoke: a smoking weapon leaves puffs every third frame, and they fade away.
        clear()
        local smoker
        for id, W in pairs(weapons.weapons) do
            if WeaponRules.smokeKind(W.flags) and W.guidance ~= 99 and (not smoker or id < smoker) then smoker = id end
        end
        local shooter = spawn(warship, 0, 300, { govt = govtId })
        shooter.controller = function(s) s.body:halt() end
        local made = weapons.totals.puffs or 0
        weapons:npcShot(shooter, nil, smoker, 1)
        report("smoke puffs", run(60, function() return (weapons.totals.puffs or 0) - made >= 5 end),
            ("weapon %d, %d puffs"):format(smoker, (weapons.totals.puffs or 0) - made))
        report("smoke fades", run(1200, function() return #weapons.puffs == 0 end))

        clear()
        traffic.damage.hit = hit
        print("AI_CHECK_MODE " .. OriginalBehaviour.mode())
        print("AI_CHECK_OK")
    end)

    return function()
        local ok, result = coroutine.resume(steps)
        assert(ok, result)
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
