-- WP6.33 live check (run.ps1 -HazardCheck): Sol's asteroids drift, stay round the player, stop shots, draw off
-- missiles and take their HD pictures, and the radar shows static as often as the interference and sensor outfits say.
-- The launcher takes the pictures: EVO_HAZARD_STATE holds one file for each.
HazardCheck = {}

function HazardCheck.new(c)
    local weapons, traffic, body, pilot = c.weapons, c.traffic, c.body, c.pilot
    local asteroids, panel = weapons.asteroids, traffic.panel
    local directory, sequence = assert(os.getenv("EVO_HAZARD_STATE")), 0
    local function wait(predicate) while not predicate() do coroutine.yield() end end
    local function frames(n)
        local stop = weapons.counter + n
        wait(function() return weapons.counter >= stop end)
    end
    -- Pauses for the launcher's picture; its click on empty space then goes by.
    local function capture(name)
        sequence = sequence + 1
        local path = ("%s/state-%d.txt"):format(directory, sequence)
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(("seq %d\nphase %s\nscale %.4f\npoint 3 3\nclicks 1\n"):format(sequence, name, Kestrel.scaleFactor()))
        file:close()
        assert(os.rename(path .. ".tmp", path))
        traffic:setPaused(true)
        local stop = os.time() + 3
        wait(function() return os.time() >= stop end)
        traffic:setPaused(false)
    end
    local function countChildren(entity)
        local count = 0
        entity:eachChild(function() count = count + 1 end)
        return count
    end
    local function alone()
        traffic.pending = {}
        for index = #traffic.ships, 1, -1 do traffic:remove(traffic.ships[index], false) end
    end
    local function inView(a)
        local w, h, m = weapons.options.width, weapons.options.height, body.motion
        return math.abs(a.x - m.x) <= w / 2 + a.sprite.frameWidth and math.abs(a.y - m.y) <= h / 2 + a.sprite.frameHeight
    end

    local steps = coroutine.create(function()
        wait(function() return not c.port() and not c.warp() and traffic.system and weapons.epoch == traffic.epoch end)
        body:halt()
        pilot.condition.immune = true
        alone()
        local fields = traffic.system.fields
        local list = asteroids.list
        assert(fields.Asteroids > 0 and #list == fields.Asteroids, ("%d asteroids, not %d"):format(#list, fields.Asteroids))
        assert(countChildren(asteroids.layer) == #list, "Asteroid pictures")
        for _, a in ipairs(list) do
            assert(a.sprite.frameCount == AsteroidRules.kinds[a.kind].frames, "Asteroid spin pictures")
        end

        -- Drift and spin.
        local home = Point(body.motion.x, body.motion.y)
        local from = {}
        for index, a in ipairs(list) do from[index] = { x = a.x, y = a.y, spin = a.spin } end
        frames(8)
        local spun = 0
        for index, a in ipairs(list) do
            assert(a.x ~= from[index].x and inView(a), "An asteroid stood still or left")
            if a.spin ~= from[index].spin then spun = spun + 1 end
        end
        assert(spun == #list, "Asteroids didn't spin")
        body.position = Point(body.motion.x + 9000, body.motion.y - 7000)
        body:halt()
        frames(2)
        for _, a in ipairs(list) do assert(inView(a), "An asteroid was left behind") end
        print(("HAZARD_DRIFT_OK %d asteroids"):format(#list))

        -- Shots. The first asteroid is put in the line of fire and the others in a corner.
        local rock, m = list[1], body.motion
        local function park(a, x, y) a.x, a.y, a.vx, a.vy = x, y, 0, 0 end
        local function clearLine()
            for _, a in ipairs(list) do park(a, m.x - weapons.options.width / 2 + 10, m.y + weapons.options.height / 2 - 10) end
        end
        local function ahead(distance) return WeaponRules.along(m.x, m.y, m.heading, distance) end
        clearLine()
        local target
        local function spawnTarget()
            alone()
            weapons:clear()
            asteroids:enter(#list, m, weapons.options.width, weapons.options.height)
            list = asteroids.list
            rock = list[1]
            clearLine()
            target = { shipId = 128, class = traffic.rules.data.ships[128], govt = -1, aiType = 0 }
            traffic:spawn({ target }, body.position, false)
            target.controller = function(ship) ship.body:halt() end
            target.body.position = Point(ahead(190))
            target.body:halt()
            target.condition.immune = true
        end
        local function shoot(id, covered)
            spawnTarget()
            pilot.weaponState = { weapons = { [id] = 1 }, ammunition = { [id] = 99 }, builtIn = {} }
            pilot.fuel = 400
            if covered then park(rock, ahead(95)) end
            local rocks, hits = weapons.totals.asteroidHits or 0, weapons.totals.hits
            weapons.reload[id] = 0
            assert(weapons:fire(id, target, false) > 0, "No shot from " .. id)
            local stop = weapons.counter + 200
            wait(function() return #weapons.shots == 0 or weapons.counter > stop end)
            return (weapons.totals.asteroidHits or 0) - rocks, weapons.totals.hits - hits
        end
        -- A straight, unhurried gun; one whose shots pass over asteroids; and a missile they decoy.
        local plain, over, decoyed
        local ids = {}
        for id in pairs(weapons.weapons) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local w = weapons.weapons[id]
            local reaches = w.count * w.speed > 260 and w.speed >= 3 and w.speed <= 30
            if w.guidance == -1 and reaches and w.seeker % 2 == 0 and w.flags % 0x80 < 0x40 then plain = plain or id end
            if w.guidance == 1 and reaches and math.floor(w.seeker / 2) % 2 == 1 then decoyed = decoyed or id end
            if reaches and w.guidance == -1 and w.seeker % 2 == 1 then over = over or id end
        end
        assert(plain and decoyed, "No weapon to test with")
        local rocks, hits = shoot(plain, false)
        assert(rocks == 0 and hits > 0, "An open shot missed")
        rocks, hits = shoot(plain, true)
        assert(rocks > 0 and hits == 0, ("wëap %d behind an asteroid: %d on it, %d on the ship"):format(plain, rocks, hits))
        assert(#asteroids.list == #list, "An asteroid broke")
        local stock = over ~= nil
        over = over or plain
        local seeker = weapons.weapons[over].seeker
        if not stock then weapons.weapons[over].seeker = seeker + 1 end
        rocks, hits = shoot(over, true)
        weapons.weapons[over].seeker = seeker
        assert(rocks == 0 and hits > 0, "A shot that passes over asteroids didn't")
        print(("HAZARD_COVER_OK wëap %d is stopped, %s passes over"):format(plain, stock and "wëap " .. over or "a marked shot"))

        -- A missile within 200 of an asteroid and heading for it is drawn off, one chance in ten a step.
        local interference = weapons.interference
        weapons.interference = 0
        local drawn = 0
        for _ = 1, 40 do
            spawnTarget()
            pilot.weaponState = { weapons = { [decoyed] = 1 }, ammunition = { [decoyed] = 99 }, builtIn = {} }
            target.body.position = Point(ahead(230))
            park(rock, ahead(170))
            weapons.reload[decoyed] = 0
            assert(weapons:fire(decoyed, target, false) > 0)
            local shot = weapons.shots[#weapons.shots]
            local stop = weapons.counter + 60
            wait(function() return shot.removed or shot.state == 1 or weapons.counter > stop end)
            if shot.state == 1 then
                assert(shot.target == rock)
                drawn = drawn + 1
                break
            end
        end
        weapons.interference = interference
        assert(drawn > 0, "No missile went for an asteroid")
        print("HAZARD_DECOY_OK wëap " .. decoyed)
        weapons:clear()
        assert(countChildren(asteroids.layer) == 0 and not rock.active, "Asteroids left behind")

        -- A picture of both kinds beside the ship.
        spawnTarget()
        asteroids:detach(rock)
        rock.kind = 1
        assert(asteroids:attach(rock))
        park(rock, m.x + 60, m.y - 40)
        if list[2] then park(list[2], m.x - 60, m.y - 40) end
        frames(4)
        capture("asteroids")
        alone()

        -- The radar: how often it is static, over many draws.
        local original = fields.Interference
        local function share(interference, draws)
            fields.Interference = interference
            local static, seen, distinct = 0, {}, 0
            for _ = 1, draws do
                panel:step(0, traffic, pilot.condition, true, c.stats().interference)
                if panel.static then
                    static = static + 1
                    if not seen[panel.static] then seen[panel.static], distinct = true, distinct + 1 end
                end
            end
            return static / draws, distinct
        end
        local fit = pilot.outfits
        local plainShare = share(20, 4000)
        assert(plainShare > 0.16 and plainShare < 0.24, "Static at 20: " .. plainShare)
        local all, distinct = share(100, 400)
        assert(all == 1 and distinct == RadarStatic.count, "Blackout at 100")
        for index = 0, RadarStatic.count - 1 do assert(panel.staticPictures[index], "No static picture " .. index) end
        pilot.outfits = setmetatable({}, { __index = fit })
        for id, count in pairs(fit) do pilot.outfits[id] = count end
        pilot.outfits[160] = 1
        c.applyStats()
        assert(c.stats().interference == 20, "The Sensor Upgrade's value")
        local cleared = share(20, 400)
        assert(cleared == 0, "The Sensor Upgrade left static at 20")
        local partly = share(60, 4000)
        assert(partly > 0.35 and partly < 0.45, "Static at 60 with the Sensor Upgrade: " .. partly)
        pilot.outfits = fit
        c.applyStats()
        body.position = home
        body:halt()
        fields.Interference = 149
        frames(40)
        assert(panel.static and panel.blipCount == 4, "The static should hide everything but the player")
        capture("static")
        -- The ten patterns are Override Graphics' green ones: the application has a grey ppat 128 of its own.
        for id = RadarStatic.first, RadarStatic.first + RadarStatic.count - 1 do
            local reader, bytes = Resource.Reader(Resource.Descriptor.typedIdentified("ppat", id)), {}
            while reader.bytesAvailable do bytes[#bytes + 1] = string.char(reader:readByte()) end
            local pattern = assert(RadarStatic.decode(table.concat(bytes)))
            assert(pattern.width == 32 and pattern.height == 32 and pattern.colors[0][1] == 0, "ppat " .. id .. " isn't the static")
        end
        -- Switching the HD Remaster in flight draws both again.
        local rocksShown, picturesHeld = countChildren(asteroids.layer), countChildren(panel.staticHolder)
        assert(rocksShown == #asteroids.list and picturesHeld == RadarStatic.count)
        weapons:refreshArt()
        panel:refreshArt()
        assert(countChildren(asteroids.layer) == rocksShown and countChildren(panel.staticHolder) == 0)
        frames(40)
        assert(panel.static and countChildren(panel.staticHolder) > 0 and #asteroids.list == rocksShown)
        print("HAZARD_ART_OK")
        fields.Interference = 0
        frames(40)
        assert(not panel.static and panel.blipCount > 4, "The radar didn't clear")
        capture("clear")
        fields.Interference = original
        print(("HAZARD_STATIC_OK %.0f%% at 20, none with the Sensor Upgrade, %.0f%% at 60 with it"):format(plainShare * 100, partly * 100))
        print("HAZARD_LIVE_OK")
    end)

    return function()
        if coroutine.status(steps) == "dead" then return "done" end
        local ok, problem = coroutine.resume(steps)
        if not ok then error(problem, 0) end
        if coroutine.status(steps) == "dead" then return "done" end
    end
end
