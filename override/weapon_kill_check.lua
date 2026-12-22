-- WP4.8 (M4 acceptance): destroy a düde spawn with each stock weapon. Damaging weapons fire at their real
-- rate until the spawn is destroyed; fighter bays launch fighters that are sent after it (Escort Retarget);
-- the tractor and repulsor beams do no damage, so they must take hold of it instead. The game runs at 4x.
WeaponKillCheck = {}

local function countChildren(entity)
    local count = 0
    entity:eachChild(function() count = count + 1 end)
    return count
end

-- SceneEntity:removeChildEntity, which once compared references that never matched and removed nothing.
local function checkChildRemoval()
    local function box() return SceneEntity(Canvas(Size(1, 1))) end
    local function expect(root, count, label)
        local found = countChildren(root)
        assert(found == count, ("removeChildEntity: %s left %d children, not %d"):format(label, found, count))
    end
    local root, first, text, last = box(), box(), TextEntity("text"), box()
    for _, child in ipairs({ first, text, last }) do root:addChildEntity(child) end
    expect(root, 3, "adding three")
    root:removeChildEntity(box())
    expect(root, 3, "a stranger")
    first.id, last.id = "first", "last"
    root:removeChildEntity(first)
    expect(root, 2, "the first")
    root:removeChildEntity(first)
    expect(root, 2, "the first again")
    root:removeChildEntity(text)
    expect(root, 1, "the text entity")
    root:eachChild(function(child) assert(child.id == "last", "removeChildEntity took the wrong child") end)
    root:removeChildEntity(last)
    expect(root, 0, "the last")

    -- Removing during eachChild: every child is still visited once.
    local visited = 0
    for _ = 1, 5 do root:addChildEntity(box()) end
    root:eachChild(function(child)
        visited = visited + 1
        root:removeChildEntity(child)
        collectgarbage()
    end)
    assert(visited == 5, "eachChild skipped children as they were removed: visited " .. visited)
    expect(root, 0, "removing in eachChild")

    -- Removing while the parent draws: the later sibling is still drawn in that frame. A one-frame animation
    -- finishes on its second draw.
    local before, middle, after = box(), box(), box()
    local finished = 0
    middle.nextFrameOnDraw, after.nextFrameOnDraw = true, true
    middle:onAnimationFinish(function()
        root:removeChildEntity(before)
        root:removeChildEntity(middle)
        root:addChildEntity(box())
        collectgarbage()
    end)
    after:onAnimationFinish(function() finished = finished + 1 end)
    for _, child in ipairs({ before, middle, after }) do root:addChildEntity(child) end
    root:draw()
    root:draw()
    assert(finished == 1, "A sibling missed a draw when children were removed")
    expect(root, 2, "removing in draw")
    print("SCENE_CHILDREN_OK")
end

function WeaponKillCheck.new(c)
    local weapons, traffic, body, pilot = c.weapons, c.traffic, c.body, c.pilot
    local function wait(predicate)
        while not predicate() do coroutine.yield() end
    end
    local function frames(n)
        local stop = weapons.counter + n
        wait(function() return weapons.counter >= stop end)
    end
    local function place(target, bearing, distance)
        local m = body.motion
        local x, y = WeaponRules.along(m.x, m.y, (m.heading + bearing) % 360, distance)
        target.body.position = Point(x, y)
        target.body:halt()
    end

    -- The spawn: düde 129's group in Sol, keeping its lightest ship so 37 kills stay short.
    local dude = traffic.rules.data.dudes[129]
    local function spawnTarget()
        local choices = traffic.rules:dudeOptions(dude, traffic.system, pilot.tracker.state, true)
        local group = traffic.rules:dudeGroup(dude, choices, traffic.random)
        traffic:spawn(group, body.position, false)
        local target
        for _, ship in ipairs(group) do
            local f = ship.class.fields
            if not target or f.Shield + f.Armor < target.class.fields.Shield + target.class.fields.Armor then target = ship end
        end
        for _, ship in ipairs(group) do
            if ship ~= target and not ship.removed then traffic:remove(ship, false) end
        end
        target.controller = function(ship) ship.body:halt() end
        return target
    end
    local function gone(target) return target.removed or target.condition.destroyed or target.condition.dying end

    -- Finished shots, explosions and ships leave their layers.
    local baseChildren = countChildren(weapons.layer)
    local function checkLayers(when)
        local expected = baseChildren
        for _, shot in ipairs(weapons.shots) do if shot.entity then expected = expected + 1 end end
        expected = expected + #weapons.effects
        for _, pool in pairs(weapons.effectPool or {}) do expected = expected + #pool end
        local found = countChildren(weapons.layer)
        assert(found == expected, ("%s: %d children in the weapons layer, not %d"):format(when, found, expected))
        found = countChildren(traffic.layer)
        assert(found == #traffic.ships, ("%s: %d children in the ships' layer for %d ships"):format(when, found, #traffic.ships))
    end

    local results, kills, holds, bays = {}, 0, 0, 0
    local steps = coroutine.create(function()
        wait(function() return not c.port() and not c.warp() and traffic.system and weapons.epoch == traffic.epoch end)
        checkChildRemoval()
        body:halt()
        pilot.condition.immune = true
        Preferences.data.speed = 400
        traffic.pending = {}
        for index = #traffic.ships, 1, -1 do traffic:remove(traffic.ships[index], false) end
        local ids = {}
        for id in pairs(weapons.weapons) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local weapon = weapons.weapons[id]
            local g = weapon.guidance
            pilot.weaponState = { weapons = { [id] = 2 }, ammunition = { [id] = 999 }, builtIn = {} }
            pilot.fuel = 400
            local target = spawnTarget()
            local name, started = target.class.name, weapons.counter
            local damages = weapon.massDamage + weapon.energyDamage > 0
            if g == 99 then
                place(target, 0, 200)
                traffic.panel.target = target
                local deadline = weapons.counter + 30 * 120
                while not gone(target) do
                    assert(weapons.counter < deadline, ("wëap %d %s: fighters didn't destroy the %s"):format(id, weapon.name, name))
                    if (weapons.reload[id] or 0) <= 0 then weapons:fire(id, nil, false) end
                    traffic.ai:escortCommand(2)
                    place(target, 0, 200)
                    frames(15)
                    checkLayers(weapon.name)
                end
                bays = bays + 1
                results[#results + 1] = ("WEAPON_KILL %d %s: fighters destroyed a %s in %.1f s game time"):format(
                    id, weapon.name, name, (weapons.counter - started) / 30)
            else
                local distance = math.max(weapon.speed < 1 and 5 or 10, math.min(140, math.floor(weapon.count * weapon.speed * 0.6)))
                if g == 0 or g == 3 then distance = math.max(30, math.min(distance, math.floor(weapon.speed * 2 * 0.8))) end
                local bearings = g == 8 and { 180, 150 } or { 0, 90, 270, 180 }
                local bearingIndex, touched = 1, false
                local pool = target.condition.pool
                local deadline = weapons.counter + 30 * 240
                while not gone(target) do
                    assert(weapons.counter < deadline, ("wëap %d %s: the %s survived (pool %d of -%d, %d hits)"):format(
                        id, weapon.name, name, target.condition.pool, target.condition.maxArmor, weapons.totals.hits))
                    -- Fuel weapons (AmmoType -1000 and below) spend fuel per shot: keep the tank full.
                    pilot.fuel = 400
                    local bearing = bearings[bearingIndex]
                    -- Hold the target in place every frame: a disabled ship drifts, and rapid fire always has
                    -- shots in flight.
                    place(target, bearing, distance)
                    if (weapons.reload[id] or 0) <= 0 then
                        weapons.struck = nil
                        weapons:fire(id, target, false)
                    end
                    frames(1)
                    checkLayers(weapon.name)
                    touched = touched or weapons.struck == target or target.condition.pool ~= pool
                    if not damages and touched then break end
                    -- No touch after a few volleys at this bearing: try the next (turret blind spots).
                    if not touched and weapons.counter - started > 30 * 8 * bearingIndex and bearingIndex < #bearings then
                        bearingIndex = bearingIndex + 1
                    end
                end
                if damages then
                    kills = kills + 1
                    results[#results + 1] = ("WEAPON_KILL %d %s: destroyed a %s in %.1f s game time"):format(
                        id, weapon.name, name, (weapons.counter - started) / 30)
                else
                    holds = holds + 1
                    results[#results + 1] = ("WEAPON_KILL %d %s: no damage by design; took hold of a %s"):format(
                        id, weapon.name, name)
                end
            end
            for index = #traffic.ships, 1, -1 do traffic:remove(traffic.ships[index], false) end
            weapons:clear()
            checkLayers("After " .. weapon.name)
        end
        for _, line in ipairs(results) do print(line) end
        print(("WEAPON_KILL_SUMMARY %d weapons: %d destroyed the spawn, %d fighter bays' fighters destroyed it, "
            .. "%d non-damaging beams took hold of it"):format(#ids, kills, bays, holds))
        assert(kills + bays + holds == #ids)
        Preferences.data.speed = 100
        print("LAYER_CHILDREN_OK")
        print("WEAPON_KILL_LIVE_OK")
    end)

    return function()
        if coroutine.status(steps) == "dead" then return "done" end
        local ok, problem = coroutine.resume(steps)
        if not ok then error(problem, 0) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
