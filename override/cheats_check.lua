-- WP5.3b live check: each cheat typed into the real debug console (the console's own Enter path, `pending`),
-- then its effect in the running game. Only this check turns cheats on.
CheatsCheck = {}

function CheatsCheck.new(c)
    local console, traffic, body, pilot = c.console, c.traffic, c.body, c.pilot
    local steps, index, started, waitUntil = {}, 1, nil, nil
    local function step(name, run) steps[#steps + 1] = { name = name, run = run } end

    -- Runs console lines: open, one line a frame, close. Each line must print its confirmation.
    local function commands(lines)
        local queue, state = {}, "open"
        for i, line in ipairs(lines) do queue[i] = line end
        return function()
            if state == "open" then
                if not console.open then console.toggle = true; return false end
                state = "type"
            end
            if state == "type" then
                local line = table.remove(queue, 1)
                if line then
                    console.pending = line
                    state = "verify:" .. line
                    return false
                end
                console.toggle, state = true, "closing"
                return false
            end
            if state:match("^verify:") then
                local line = state:sub(8)
                local name, value = line:match("^(%S+)%s*(%S*)")
                local last = console.lines[#console.lines]
                if Cheats.isName(name) then
                    assert(last == name .. " " .. value and Cheats.on(name) == (value == "on"),
                        "Console didn't run " .. line .. ": " .. tostring(last))
                end
                state = "type"
                return false
            end
            return not console.open
        end
    end

    -- Sustained fire: frames of heavy hits through the game's damage path, from a fixed point.
    local function sustainedFire(frames)
        local condition = pilot.condition
        for _ = 1, frames do
            traffic.damage:hit("cheats-check", pilot, { MassDmg = 300, EnergyDmg = 300, Impact = 40 }, {
                sourceX = body.position.x + 100, sourceY = body.position.y })
        end
        return condition
    end
    local function full(condition) return condition.shields == condition.maxShields and condition.armor == condition.maxArmor end

    step("credits", commands({ "credits 2000000000" }))
    step("god on", commands({ "god on" }))
    step("god", function()
        body:halt()
        local before, x = pilot.condition.pool, body.position.x
        local condition = sustainedFire(120)
        assert(condition.pool == before and not condition.dying and not condition.disabled, "God mode took damage")
        assert(body.position.x == x, "God mode was pushed")
        print(("CHEAT_GOD_OK 120 hits of 300/300, pool %d unchanged, not pushed"):format(before))
        return true
    end)
    step("shields on", commands({ "god off", "shields on" }))
    step("shields", function()
        local condition = sustainedFire(120)
        assert(full(condition) and not condition.dying, "Shields cheat: readouts fell")
        print(("CHEAT_SHIELDS_OK shields %d/%d armour %d/%d after 120 hits"):format(condition.shields,
            condition.maxShields, condition.armor, condition.maxArmor))
        return true
    end)
    step("armor on", commands({ "shields off", "armor on" }))
    step("armor", function()
        local condition = sustainedFire(120)
        assert(condition.shields == 0 and condition.armor == condition.maxArmor and not condition.dying,
            "Armour cheat: armour fell")
        print(("CHEAT_ARMOR_OK shields %d, armour %d/%d after 120 hits"):format(condition.shields, condition.armor,
            condition.maxArmor))
        return true
    end)
    step("armor off", commands({ "armor off" }))
    step("repair", function()
        DamageRules.setPool(pilot.condition, pilot.condition.maxShields)
        body:halt()
        return true
    end)

    -- Earth's outfitter and shipyard list everything; a storyline ship can be bought with no mission bits.
    step("land", function()
        c.openSpaceport(c.galaxy.objects[Cheats.earthId], false)
        return true
    end)
    step("outfits on", commands({ "outfits on", "ships on" }))
    local storyline
    step("earth", function()
        local outfitter = c.openOutfitter()
        -- WP6.21: the port's own outfits are listed too, with the original's bugs fixed.
        local expected = #c.outfits.ids + (OutfitRules.portOutfitsOn() and #c.outfits.portOutfits or 0)
        assert(#outfitter.list == expected, ("Earth's outfitter lists %d of %d"):format(#outfitter.list, expected))
        c.closeViews()
        local shipyard = c.openShipyard()
        assert(#shipyard.list == #c.ships.ids, ("Earth's shipyard lists %d of %d"):format(#shipyard.list, #c.ships.ids))
        local earth = c.port().object
        for _, id in ipairs(c.ships.ids) do
            local ship = c.ships.ships[id]
            if not storyline and ship.fields.MissionBit >= 0 and id ~= c.shipClass().id
               and not c.ships:isOffered(earth, ship, pilot.tracker.state, false) then storyline = ship end
        end
        assert(storyline, "No storyline ship to test")
        assert(not pilot.tracker:isSet(storyline.fields.MissionBit), "The pilot has the storyline bit")
        local context = { object = earth, everything = shipyard.everything }
        assert(c.ships:refusal(storyline, pilot, c.shipClass(), context) == nil, "The storyline ship was refused")
        local bought = assert(c.ships:purchase(storyline.id, pilot, c.shipClass(), context))
        c.setShip(bought)
        c.closeViews()
        print(("CHEAT_STOCK_OK Earth lists all %d outfits and %d ships; bought %s (mission bit %d clear)"):format(
            #c.outfits.ids, #c.ships.ids, storyline.name, storyline.fields.MissionBit))
        return true
    end)
    step("nearby", function()
        local other
        for _, id in ipairs(c.system().stellars or {}) do
            local object = c.galaxy.objects[id]
            if id ~= Cheats.earthId and object and OutfitRules.hasOutfitter(object) then other = object; break end
        end
        if not other then
            for id, object in pairs(c.galaxy.objects) do
                if id ~= Cheats.earthId and OutfitRules.hasOutfitter(object) and ShipyardRules.hasShipyard(object)
                   and (not other or id < other.id) then other = object end
            end
        end
        assert(other, "No other port with an outfitter")
        c.openSpaceport(other, false)
        local outfitter = c.openOutfitter()
        assert(#outfitter.list < #c.outfits.ids, other.name .. " lists every outfit")
        c.closeViews()
        local ships = ShipyardRules.hasShipyard(other) and #c.openShipyard().list or 0
        assert(ships < #c.ships.ids, other.name .. " lists every ship")
        c.closeViews()
        print(("CHEAT_NEARBY_OK %s lists %d outfits and %d ships"):format(other.name, #outfitter.list, ships))
        c.openSpaceport(c.galaxy.objects[Cheats.earthId], false)
        return true
    end)
    step("stock off", commands({ "outfits off", "ships off" }))

    -- A full hold takes more cargo.
    step("cargo", function()
        local earth, holds = c.port().object, c.stats().Holds
        local commodity
        for _, quote in ipairs(c.trade:quotes(earth, pilot)) do
            if quote.commodity <= CommodityTrade.count and (not quote.action or quote.action == "buy") then commodity = quote.commodity; break end
        end
        assert(commodity, "Earth sells no commodity")
        while c.trade:transact("buy", earth, commodity, pilot, holds) > 0 do end
        assert(CommodityTrade.freeHold(pilot, holds) == 0, "The hold isn't full")
        local held = pilot.cargo[commodity]
        c.cargoState = { commodity = commodity, held = held, holds = holds }
        return true
    end)
    step("cargo on", commands({ "cargo on" }))
    step("cargo more", function()
        local s, earth = c.cargoState, c.port().object
        local moved = c.trade:transact("buy", earth, s.commodity, pilot, s.holds)
        assert(moved > 0 and pilot.cargo[s.commodity] > s.held, "The full hold took no more cargo")
        assert(pilot.cargoCheat, "The pilot isn't marked for the cargo cheat")
        print(("CHEAT_CARGO_OK full hold of %d tons took %d more"):format(s.holds, moved))
        return true
    end)
    step("cargo off", commands({ "cargo off" }))

    -- A heavy weapon fits a light ship. The over-capacity cargo (saved when cargo went off) is sold first.
    step("mass", function()
        local s, earth = c.cargoState, c.port().object
        assert(c.save(), "The over-capacity hold didn't save and reload")
        while c.trade:transact("sell", earth, s.commodity, pilot, s.holds) > 0 do end
        local stats, heavy = c.stats(), nil
        for _, id in ipairs(c.outfits.ids) do
            local outfit = c.outfits.outfits[id]
            if outfit.fields.ModType == 1 and outfit.fields.Mass > stats.freeMass
               and (not heavy or outfit.fields.Mass > heavy.fields.Mass) then heavy = outfit end
        end
        assert(heavy, "No weapon heavier than the free mass")
        local context = { object = c.port().object, everything = true }
        assert(c.outfits:refusal("buy", heavy, pilot, c.shipClass(), context) == "Can't hold any of this item!")
        c.heavy = heavy
        return true
    end)
    step("mass on", commands({ "mass on" }))
    step("mass fits", function()
        local heavy, ship = c.heavy, c.shipClass()
        local context = { object = c.port().object, everything = true }
        local before = c.stats().freeMass
        local moved, refusal = c.outfits:transact("buy", heavy.id, pilot, ship, 1, context)
        assert(moved == 1, "The heavy weapon didn't fit: " .. tostring(refusal))
        c.statsChanged()
        print(("CHEAT_MASS_OK %s (%d t) fitted the %s, free mass %d -> %d"):format(heavy.name, heavy.fields.Mass,
            ship.name, before, c.stats().freeMass))
        return true
    end)
    step("all off", commands({ "mass off" }))
    step("finish", function()
        for _, name in ipairs(Cheats.names) do assert(not Cheats.on(name), name .. " still on") end
        print("CHEATS_LIVE_OK")
        return true
    end)

    return function(_, now)
        started = started or now
        assert(now - started < 60, "Cheats check timed out at " .. (steps[index] and steps[index].name or "end"))
        if now - started < 1 then return end
        if waitUntil then
            if now >= waitUntil then return "done" end
            return
        end
        local current = steps[index]
        if current.run() then
            index = index + 1
            if index > #steps then waitUntil = now + 1 end
        end
    end
end
