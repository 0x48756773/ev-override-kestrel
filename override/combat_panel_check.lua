-- Fixed-seed Sol fixture. Only positions, installed weapons and hostile relations are staged.
CombatPanelCheck = {}

local function sweep(traffic, panel)
    local classes, government, secondary, fallback = 0, 0, 0, 0
    for id in pairs(traffic.rules.data.ships) do
        local picture = CombatPanel.picture(panel.catalog, id)
        if picture then
            assert(picture.size.width == 128 and picture.size.height == 64, "Unexpected target image #" .. id)
        else
            assert(id == 167, "Unresolved target picture for class #" .. id)
            fallback = fallback + 1
        end
        classes = classes + 1
    end
    for id in pairs(traffic.rules.data.governments) do
        local code = panel.catalog.government[id - 127]
        assert(code and code ~= "", "Missing target government #" .. id)
        government = government + 1
    end
    for id, weapon in pairs(panel.catalog.weapons) do
        if CombatPanelRules.isSecondary(weapon) then
            local name = panel.catalog.weaponNames[id]
            assert(name and name ~= "", "Missing secondary name #" .. id)
            secondary = secondary + 1
        end
    end
    local counts = ("%d classes, %d fallback, %d governments, %d secondary weapons"):format(classes, fallback, government, secondary)
    assert(classes == 48 and government == 49 and secondary == 23 and fallback == 1, counts)
    print("COMBAT_PANEL_STATIC_OK " .. counts)
end

function CombatPanelCheck.new(controls)
    local traffic, player, body = controls.traffic, controls.pilot, controls.body
    local panel, damage = traffic.panel, traffic.damage
    local directory = assert(os.getenv("EVO_COMBAT_PANEL_STATE"))
    local normal, alternate, escort, fighter
    local started, advanceAt, sequence, phase = nil, nil, 0, 1
    local measuredAt, samples = nil, 0
    local played = { [370] = 0, [350] = 0 }
    panel.onAlert = function(id) played[id] = played[id] + 1 end
    local label = TextEntity(" ")
    ClassicDialog.position(label, 12, 12)
    Scene.current:addEntity(label)

    local function place(id, dx, dy, class)
        local ship = { shipId = id, class = class or traffic.rules.data.ships[id], govt = 128, aiType = 0 }
        traffic:spawn({ ship }, body.position, false)
        ship.body.position = Point(body.motion.x + dx, body.motion.y + dy)
        ship.body:halt()
        ship.controller = function() end
        return ship
    end

    local function hit(target, pool)
        local condition = target.condition
        local amount = condition.pool - pool
        assert(amount >= 0)
        if condition.pool < 0 then assert(damage:hit("fixture", target, amount, 0))
        else assert(damage:hit("fixture", target, 0, amount)) end
        assert(condition.pool == pool, "Fixture hit landed at a different pool")
    end

    local function publish(step)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\n%s\n%s\n"):format(
            sequence, step.name, Kestrel.scaleFactor(), step.key or "", step.capture and ("panel-" .. step.name .. ".png") or ""))
        file:close()
        assert(os.rename(path .. ".tmp", path))
    end

    local function selected(which, text)
        local ship = which == "normal" and normal or which == "alternate" and alternate or nil
        return panel.target == ship and panel.readouts.targetStatus.text == text
    end

    local stages = {
        { name = "radar", capture = true, apply = function()
            assert(traffic.system.id == 128 and not player.portId)
            sweep(traffic, panel)
            while #traffic.ships > 0 do traffic:remove(traffic.ships[#traffic.ships]) end
            traffic.pending = {}
            player.outfits[155], player.outfits[156] = 1, 1
            controls.statsChanged()
            assert(controls.stats().densityScanner and controls.stats().iff)
            player.weaponState = { weapons = { [130] = 1, [146] = 1, [191] = 1 }, ammunition = { [130] = 7 } }
            player.cargo[1], player.cargo[2] = 3, 4
            normal = place(128, 64, -20)
            local stock = traffic.rules.data.ships[135]
            local class = { id = stock.id, name = stock.name, fields = {} }
            for key, value in pairs(stock.fields) do class.fields[key] = value end
            class.fields.Flags = class.fields.Flags + 0x0100 -- No stock class sets this Bible flag.
            class.fields.Mass = 100 -- Scanner threshold.
            alternate = place(135, 125, -40, class)
            escort, fighter = place(130, 40, -68), place(130, -20, -70)
            escort.playerEscort, fighter.playerFighter = true, true
            for i = 1, 31 do
                local ship = place(i % 2 == 0 and 128 or 130, (i % 7 - 3) * 240, (math.floor(i / 7) - 2) * 215)
                ship.body:applyForce(ship.body:forceVectorValue(10), true)
                ship.controller = function(s) FlightMotion.move(s.body, 0, 0, false) end
            end
            label.text = "Sol   36 ships   IFF + density scanner"
        end, ready = function(now)
            -- The stellars come first, then the ships and the player.
            local stellars = CombatPanelRules.radar({}, CombatPanelLayout.radar, body.motion,
                traffic.system.navDefaults, {}, true, true, nil, panel.stellarLook) - 4
            local blips, framed = 0, 0
            for index = stellars + 3, panel.blipCount - 4, 4 do
                blips = blips + 1
                if panel.currentBlips[index + 1] == 2 then framed = framed + 1 end
            end
            assert(blips == 35, "Radar did not draw all 35 NPCs")
            assert(framed > 0 and framed < blips, "Scanner should distinguish heavy and light ships")
            if not measuredAt then measuredAt = now end
            samples = samples + 1
            if now - measuredAt < 4 then return false end
            local rate = (samples - 1) / (now - measuredAt)
            assert(rate >= 55, ("Only %.1f updates/s with the radar"):format(rate))
            print(("COMBAT_PANEL_PERFORMANCE_OK 36 ships, %.1f updates/s (%d samples)"):format(rate, samples))
            return true
        end },
        { name = "select-normal", key = "key Tab", apply = function()
            while #traffic.ships > 4 do traffic:remove(traffic.ships[#traffic.ships]) end
            label.text = "Tab selects the nearest eligible target"
        end },
        { name = "shields-full", capture = true, ready = function() return selected("normal", "Shield: 100%") end },
        { name = "shields-falling", capture = true, apply = function() hit(normal, 60) end,
            ready = function() return selected("normal", "Shield: 33%") end },
        { name = "shields-down", capture = true, apply = function() hit(normal, -10) end,
            ready = function() return selected("normal", "Shields Down") end },
        { name = "disabled", capture = true, apply = function() hit(normal, -normal.condition.disableDamage) end,
            ready = function() return selected("normal", "Disabled") end },
        { name = "select-alternate", key = "key Tab" },
        { name = "armor", capture = true, apply = function() hit(alternate, -250) end,
            ready = function() return selected("alternate", "Armor: 90%") end },
        { name = "forward", key = "key Tab" },
        { name = "forward-none", capture = true, ready = function() return selected(nil, "") end },
        { name = "backward", key = "key ShiftTab" },
        { name = "backward-target", capture = true, ready = function() return selected("alternate", "Armor: 90%") end },
        { name = "backward-normal", key = "key ShiftTab" },
        { name = "at-normal", ready = function() return selected("normal", "Disabled") end },
        { name = "backward-to-none", key = "key ShiftTab" },
        { name = "backward-none", capture = true, ready = function() return selected(nil, "") end },
        { name = "breakup-target", key = "key Tab" },
        { name = "breakup", capture = true, apply = function()
            hit(normal, -normal.condition.maxArmor - 1)
            print("COMBAT_PANEL_TARGET_OK Tab and Shift+Tab through no target, owned ships skipped")
        end, ready = function() return selected("normal", "Disabled") end },
        { name = "cycle-ammo", key = "key W" },
        { name = "ammunition", capture = true,
            ready = function() return panel.secondary == 130 and panel.readouts.secondary.text:sub(-4) == " - 7" end },
        { name = "cycle-fuel", key = "key W" },
        { name = "fuel", capture = true,
            ready = function() return panel.secondary == 146 and panel.readouts.secondary.text == panel.catalog.weaponNames[146] end },
        { name = "cycle-unlimited", key = "key W" },
        { name = "unlimited", capture = true,
            ready = function() return panel.secondary == 191 and panel.readouts.secondary.text == panel.catalog.weaponNames[191] end },
        { name = "cycle-none", key = "key W" },
        { name = "secondary-none", capture = true,
            ready = function() return not panel.secondary and panel.readouts.secondary.text == "No Secondary Weapon" end },
        { name = "red-alert", capture = true, apply = function()
            alternate.hostileToPlayer = true
            label.text = "Hostile contact   red alert 370"
            print("COMBAT_PANEL_SECONDARY_OK ammunition, fuel, unlimited and no selection")
        end, ready = function()
            return played[370] == 1 and panel.alerts.red.playingCount > 0
        end },
        { name = "klaxon", capture = true, apply = function()
            hit(player, -player.condition.maxArmor - 1)
            label.text = "Player breakup   klaxon 350"
        end, ready = function()
            return played[350] == 1 and panel.alerts.klaxon.playingCount > 0
        end },
        { name = "complete", apply = function()
            -- The klaxon repeats through the breakup, so it may have started again.
            assert(played[370] == 1 and played[350] >= 1)
            print("COMBAT_PANEL_ALERTS_OK 370 once, 350 from the start of the breakup")
            print("COMBAT_PANEL_LIVE_OK")
        end },
    }

    return function(_, now)
        started = started or now
        local step = stages[phase]
        assert(now - started < 55, "Combat panel check timed out at " .. (step and step.name or "exit"))
        if not step then return "done" end
        if advanceAt then
            if now >= advanceAt then phase, advanceAt = phase + 1, nil end
            return
        end
        if step.apply then
            step.apply()
            step.apply = nil
            if step.ready then return end -- Read the live rendered values on the next update.
        end
        if step.ready and not step.ready(now) then return end
        publish(step)
        advanceAt = now + (step.capture and 0.53 or 0.38)
    end
end
