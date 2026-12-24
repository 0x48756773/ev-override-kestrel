-- Outfit availability, purchase rules and effective ship stats (Override Bible, oütf, spöb, shïp).
-- The rules work on decoded records in standalone LuaJIT. OutfitRules.load is the engine adapter.
OutfitRules = {
    outfitterFlag = 0x04,
    maxCredits = 0x7fffffff,
    -- Port choice: nothing documents a resale loss, so an outfit sells for its full cost.
    sellPercent = 100,
    -- Override manual, "Upgrades": Option or Command moves 5 or 10, both together 50.
    -- Port choice: Shift moves 5, Ctrl 10, and both 50.
    multiples = { shift = 5, control = 10, both = 50 },
    flags = { gun = 0x0001, turret = 0x0002, keep = 0x0004, unsellable = 0x0008, remove = 0x0010 },
}
OutfitRules.__index = OutfitRules

local band = bit and bit.band or function(a, b)
    local result, place = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then result = result + place end
        a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
    end
    return result
end
local bor = bit and bit.bor or function(a, b) return a + b - band(a, b) end

-- Every ModType from the Bible. "applied" changes the ship or the pilot now. "stored" keeps the value in
-- the effective stats for the named package. "purchase" acts once when the item is bought.
-- Additive types name the stat they add to.
OutfitRules.modTypes = {
    [1] = { name = "weapon", effect = "stored", package = "WP4.1", list = "weapons" },
    [2] = { name = "more cargo space", effect = "applied", stat = "Holds", minimum = 0 },
    [3] = { name = "ammunition", effect = "stored", package = "WP4.1", list = "ammunition" },
    [4] = { name = "more shield capacity", effect = "applied", stat = "Shield", minimum = 0 },
    -- Frames per shield percentage point; negative values recharge faster. Clamped to one frame.
    [5] = { name = "faster shield recharge", effect = "applied", stat = "ShieldRe", minimum = 1 },
    [6] = { name = "armor", effect = "applied", stat = "Armor", minimum = 0 },
    [7] = { name = "acceleration booster", effect = "applied", stat = "Accel", minimum = 0 },
    [8] = { name = "speed increase", effect = "applied", stat = "Speed", minimum = 0 },
    [9] = { name = "turn rate increase", effect = "applied", stat = "Maneuver", minimum = 0 },
    [10] = { name = "ECM", effect = "stored", package = "WP4.1", bits = "ecm" },
    [11] = { name = "escape pod", effect = "stored", package = "WP4.2", flag = "escapePod" },
    [12] = { name = "fuel capacity increase", effect = "applied", stat = "Fuel", minimum = 0 },
    [13] = { name = "density scanner", effect = "applied", flag = "densityScanner" },
    [14] = { name = "IFF", effect = "stored", package = "WP4.6", flag = "iff" },
    [15] = { name = "afterburner", effect = "stored", package = "WP1.5b", flag = "outfitAfterburner" },
    [16] = { name = "map", effect = "purchase", note = "explores systems this many jumps away" },
    -- ModVal picks the colour table the screen takes while cloaked (CODE 1 +0x2E3F4); FlightCloak reads it.
    [17] = { name = "cloaking device", effect = "applied", value = "cloak" },
    [18] = { name = "fuel scoop", effect = "applied", value = "fuelScoops" },
    [19] = { name = "auto-refueller", effect = "stored", package = "fuel pricing (not planned)",
             flag = "autoRefueller" },
    [20] = { name = "auto-eject", effect = "stored", package = "WP4.2", flag = "autoEject" },
    -- Cleans the legal record with the government ModVal names, or everywhere for -1 (LegalRules:clean).
    [21] = { name = "clean legal record", effect = "purchase" },
    [22] = { name = "hyperspace speed mod", effect = "applied", stat = "jumpDays" },
    [23] = { name = "hyperspace dist mod", effect = "applied", stat = "noJumpRadius", minimum = 0 },
    [24] = { name = "interference mod", effect = "stored", package = "WP6.33", stat = "interference" },
    [25] = { name = "marines", effect = "applied", stat = "marines" },
    [26] = { name = "alter mission bit", effect = "purchase" },
    -- WP6.21, a port addition: the Override Bible has no ModType 27. The autopilot outfit (autopilot_rules.lua).
    [27] = { name = "autopilot", effect = "stored", package = "WP6.21", flag = "autopilot" },
}

local statNames = { "Holds", "Shield", "Accel", "Speed", "Maneuver", "Fuel", "Armor", "ShieldRe", "Mass", "MaxGun",
                    "MaxTur" }

local function isWord(value)
    return type(value) == "number" and value % 1 == 0 and value >= -32768 and value <= 32767
end

local function modifiers(outfit)
    local fields = outfit.fields
    return { { kind = fields.ModType, value = fields.ModVal }, { kind = fields.ModType2, value = fields.ModVal2 } }
end

-- outfits: { [id] = { id, name, fields, shortName, lowerName, pluralName } }
function OutfitRules.new(outfits)
    local catalog = setmetatable({ outfits = outfits, ids = {}, weaponOutfit = {}, ammoOutfit = {} }, OutfitRules)
    for id, outfit in pairs(outfits) do
        catalog.ids[#catalog.ids + 1] = id
        local fields = outfit.fields
        if fields.ModType == 1 then catalog.weaponOutfit[fields.ModVal] = id end
        if fields.ModType == 3 then catalog.ammoOutfit[fields.ModVal] = id end
    end
    table.sort(catalog.ids)
    return catalog
end

-- WP6.21: the port's own outfits, which no file of the original holds. They live in the catalogue's
-- outfits table but not in its ids, so every sweep over the original's outfits is unchanged, and are offered
-- (and bought) only with the original's bugs fixed: Original behaviour play never sees them.
OutfitRules.autopilotId = 600
local autopilotText = "A flight computer that flies the ship for you. Hold Shift and press the Land key to fly to "
    .. "the selected planet and land, or Shift and the Jump key to fly the plotted route, jumping at each step. "
    .. "It flies under the ship's own limits. Any flight key takes control back, and it hands the ship back by "
    .. "itself when hostile ships come close or the ship is hit."
OutfitRules.portDescriptions = { [OutfitRules.autopilotId] = autopilotText }

-- Port choices: a tech level 5 outfit, priced between the map-class gear and the
-- afterburner-class gear of the stock outfits, light enough for any ship, one per ship.
function OutfitRules.autopilotOutfit()
    return {
        id = OutfitRules.autopilotId, name = "Autopilot", shortName = "Autopilot", lowerName = "autopilot",
        pluralName = "autopilots", port = true,
        fields = { MissionBit = -1, TechLevel = 5, Cost = 40000, Mass = 2, Max = 1, Flags = 0,
            ModType = 27, ModVal = 1, ModType2 = -1, ModVal2 = 0 },
    }
end

-- Are the port's own outfits on sale: only with the original's bugs fixed.
function OutfitRules.portOutfitsOn()
    return OriginalBehaviour.mode() == "fixed"
end

-- The engine adapter. STR# 5000, 5004 and 5005 hold the short, lowercase and plural names by ID - 128.
function OutfitRules.load()
    local function strings(id)
        local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", id))
        assert(reader.isValid, "Missing outfit STR# " .. id)
        local values = {}
        for index = 1, reader:readShort() do values[index] = reader:readPStr() end
        return values
    end
    local short, lower, plural = strings(5000), strings(5004), strings(5005)
    local outfits = {}
    for _, reference in ipairs(ClassicRecord.references("oütf")) do
        local outfit = assert(ClassicRecord.load(reference, OverrideLayouts["oütf"]))
        local slot = outfit.id - 127
        outfit.shortName = short[slot] or outfit.name
        outfit.lowerName = lower[slot] or outfit.name:lower()
        outfit.pluralName = plural[slot] or outfit.lowerName
        outfits[outfit.id] = outfit
    end
    local catalog = OutfitRules.new(outfits)
    local port = OutfitRules.autopilotOutfit()
    outfits[port.id] = port
    catalog.portOutfits = { port }
    return catalog
end

-- Override Bible, shïp: stock weapons (wëap IDs, with their launcher's ammunition) and DefaultItems
-- WP6.15, the forklift (reverse-engineering/findings/presentation.md). The intro's egg (0x10042628) calls
-- 0x10046348, which installs wëap 191 directly in weapon slot 63 (count 1, ammunition 50; its AmmoType is −1,
-- so it never runs down) if the player has none, and plays snd 3000 "KillWithForklift". No oütf is granted.
OutfitRules.forklift = { weapon = 191, count = 1, ammunition = 50, sound = 3000 }

-- Unlocks the forklift for a pilot. Returns true if it was granted now (and the sound should play).
function OutfitRules.unlockForklift(pilot)
    if pilot.forklift then return false end
    pilot.forklift, pilot.weaponState = true, nil
    return true
end

-- Adds the forklift to a weapon state being built. rebuilding: the build follows a change of outfits or ship.
-- Original behaviour (forkliftRefit): 0x10059A44 rebuilds every weapon count from owned outfits, and nothing
-- owns wëap 191, so the forklift is lost at the next refit. Bugs fixed: it stays with the pilot.
function OutfitRules.applyForklift(pilot, state, rebuilding)
    if not pilot.forklift then return end
    if rebuilding and not OriginalBehaviour.isFixed("forkliftRefit") then
        pilot.forklift = nil
        return
    end
    local f = OutfitRules.forklift
    state.weapons[f.weapon] = math.max(state.weapons[f.weapon] or 0, f.count)
    state.ammunition[f.weapon] = math.max(state.ammunition[f.weapon] or 0, f.ammunition)
    if state.builtIn then state.builtIn[f.weapon] = true end
end

-- (oütf IDs). Stock weapons without an oütf record cannot be bought or sold, so they are skipped.
function OutfitRules.stockLoadout(catalog, ship)
    local installed, skipped = {}, {}
    if not catalog then return installed, skipped end
    local fields = ship.fields
    local function add(id, count)
        if id and count > 0 then installed[id] = (installed[id] or 0) + count end
    end
    for slot = 1, 4 do
        local weapon, count = fields.WeapType[slot], fields.WeapCount[slot]
        if weapon > 0 and count > 0 then
            local outfitId = catalog.weaponOutfit[weapon]
            if outfitId then add(outfitId, count) else skipped[#skipped + 1] = weapon end
            if fields.AmmoLoad[slot] > 0 then add(catalog.ammoOutfit[weapon], fields.AmmoLoad[slot]) end
        end
    end
    if fields.DefaultItems then
        for slot = 1, 4 do
            local id, count = fields.DefaultItems[slot], fields.ItemCount[slot]
            if id > 0 and count > 0 and catalog.outfits[id] then add(id, count) end
        end
    end
    return installed, skipped
end

-- An outfit's mass. WP5.3b: with the mass cheat (cheats.lua) items weigh nothing; mass expansions
-- (negative mass) still add room.
function OutfitRules.mass(fields)
    local cheats = rawget(_G, "Cheats")
    if cheats and cheats.on("mass") then return math.min(fields.Mass, 0) end
    return fields.Mass
end

local function totalMass(catalog, installed, raw)
    local mass = 0
    for id, count in pairs(installed) do
        local fields = catalog.outfits[id].fields
        mass = mass + (raw and fields.Mass or OutfitRules.mass(fields)) * count
    end
    return mass
end

-- PowerPC 0x10027830. Lua's one-based draw of 1 matches Random(n) == 0.
function OutfitRules.stepFuel(stats, fuel, jumping, roll)
    roll = roll or math.random
    if stats.fuelScoops then
        for _, scoop in ipairs(stats.fuelScoops) do
            local value = scoop.value
            if roll(math.abs(value)) == 1 and not jumping then
                fuel = fuel + (value < 0 and -1 or 1)
            end
        end
    end
    if stats.fuelRegen and roll(stats.fuelRegen) == 1 then fuel = fuel + 1 end
    return math.max(0, math.min(stats.Fuel, fuel))
end

-- The ship's effective stats: the shïp record plus every installed outfit. The keys match the shïp field
-- names, so code that read ship.fields can read these instead. catalog may be nil (no outfits).
-- Port choice: the mass capacity is FreeMass plus the mass of the whole stock loadout, so a stock ship
-- always has exactly FreeMass free (the Bible says "stock weapons"; stock ammunition and DefaultItems
-- are treated the same way).
function OutfitRules.shipStats(catalog, ship, installed)
    local fields = ship.fields
    local stats = {
        shipId = ship.id, jumpDays = 0, noJumpRadius = 1000, interference = 0, marines = 0, ecm = 0,
        weapons = {}, ammunition = {}, guns = 0, turrets = 0,
        massExpansions = fields.Holds >= 0,
    }
    for _, name in ipairs(statNames) do stats[name] = fields[name] end
    -- Override Bible, shïp Holds: a negative value forbids mass expansions.
    stats.Holds = math.abs(fields.Holds)
    local shipFlags = fields.Flags or 0
    local function shipFlag(mask) return band(shipFlags, mask) ~= 0 end
    if shipFlag(0x0008) and (fields.FuelRegen or 0) > 0 then stats.fuelRegen = fields.FuelRegen end
    -- The other shïp Flags, stored for the packages that use them. Jump speed: the port's warp is timed by
    -- its sounds (WP2.2), so nothing reads it yet. Disabling: WP4.2. Afterburners, the shot offset and
    -- turret blind spots: WP4.1. Armor on the target display: WP4.6.
    stats.jumpSpeed = shipFlag(0x0004) and 1.5 or shipFlag(0x0002) and 1.25 or shipFlag(0x0001) and 0.75 or 1
    stats.disableAt = shipFlag(0x0010) and 0.1 or 1 / 3
    stats.ratedAfterburner = shipFlag(0x0020)
    if shipFlag(0x0040) then stats.afterburner = true end
    stats.shotOffset = shipFlag(0x0080) and (fields.ShotXOffset or 0) or 0
    stats.armorOnTarget = shipFlag(0x0100)
    stats.blindSpots = { front = shipFlag(0x1000), sides = shipFlag(0x2000), rear = shipFlag(0x4000) }
    installed = installed or {}
    local stock = OutfitRules.stockLoadout(catalog, ship)
    stats.massCapacity = (fields.FreeMass or 0) + (catalog and totalMass(catalog, stock, true) or 0)
    stats.massUsed = catalog and totalMass(catalog, installed) or 0
    stats.freeMass = stats.massCapacity - stats.massUsed
    if catalog then
        for id, count in pairs(installed) do
            local outfit = catalog.outfits[id]
            local flags = outfit.fields.Flags
            if band(flags, OutfitRules.flags.turret) ~= 0 then
                stats.turrets = stats.turrets + count
            elseif band(flags, OutfitRules.flags.gun) ~= 0 then
                stats.guns = stats.guns + count
            end
            for slot, modifier in ipairs(modifiers(outfit)) do
                local kind, value = modifier.kind, modifier.value
                local rule = OutfitRules.modTypes[kind]
                if rule then
                    if rule.stat then
                        stats[rule.stat] = stats[rule.stat] + value * count
                    elseif rule.list then
                        stats[rule.list][value] = (stats[rule.list][value] or 0) + count
                    elseif rule.bits then
                        stats[rule.bits] = bor(stats[rule.bits], value)
                    elseif rule.flag then
                        if count > 0 then stats[rule.flag] = true end
                    elseif rule.value == "fuelScoops" then
                        -- One roll per occupied slot, regardless of the number owned.
                        if count > 0 and value ~= 0 then
                            stats.fuelScoops = stats.fuelScoops or {}
                            table.insert(stats.fuelScoops, { id = id, slot = slot, value = value })
                        end
                    elseif rule.value then
                        stats[rule.value] = value
                    end
                end
            end
        end
    end
    if stats.fuelScoops then
        table.sort(stats.fuelScoops, function(a, b)
            return a.id < b.id or (a.id == b.id and a.slot < b.slot)
        end)
    end
    -- stats.raw keeps the unclamped sums, so a sale can tell what the hold returns to.
    stats.raw = {}
    for _, rule in pairs(OutfitRules.modTypes) do
        if rule.stat and stats[rule.stat] then
            stats.raw[rule.stat] = stats[rule.stat]
            if rule.minimum and stats[rule.stat] < rule.minimum then stats[rule.stat] = rule.minimum end
        end
    end
    stats.afterburner = stats.afterburner or stats.outfitAfterburner
    return stats
end

-- Override Bible, spöb TechLevel and SpecialTech, oütf TechLevel and MissionBit.
function OutfitRules.techOffered(object, outfit)
    local tech, port = outfit.fields.TechLevel, object.fields
    return tech <= port.TechLevel or tech == port.SpecialTech1 or tech == port.SpecialTech2
        or tech == port.SpecialTech3
end

function OutfitRules.hasOutfitter(object)
    return band(object.fields.Flags, OutfitRules.outfitterFlag) ~= 0
end

function OutfitRules:isOffered(object, outfit, missionState, everything)
    if outfit.port and not OutfitRules.portOutfitsOn() then return false end
    if everything then return true end
    if not OutfitRules.hasOutfitter(object) or not OutfitRules.techOffered(object, outfit) then return false end
    return missionState:allows(outfit.fields.MissionBit, -1) == true
end

-- Override manual "Upgrades" screenshot: items appear in ID order.
function OutfitRules:offered(object, missionState, everything)
    local list = {}
    for _, id in ipairs(self.ids) do
        local outfit = self.outfits[id]
        if self:isOffered(object, outfit, missionState, everything) then list[#list + 1] = outfit end
    end
    for _, outfit in ipairs(self.portOutfits or {}) do
        if self:isOffered(object, outfit, missionState, everything) then list[#list + 1] = outfit end
    end
    return list
end

local function holdChange(outfit)
    local change = 0
    for _, modifier in ipairs(modifiers(outfit)) do
        if modifier.kind == 2 then change = change + modifier.value end
    end
    return change
end

-- How many of an outfit the player owns, as the outfitter and Player Info show it; nil shows no number. Maps (ModType 16)
-- show none: each covers the systems round where it was bought, and the original never counts them (PowerPC 0x10037EE4).
function OutfitRules.shownCount(outfit, count)
    if outfit.fields.ModType == 16 or outfit.fields.ModType2 == 16 then return nil end
    return count
end

-- The sale price of one item.
function OutfitRules.salePrice(outfit)
    return math.floor(outfit.fields.Cost * OutfitRules.sellPercent / 100)
end

-- Why one more item cannot be bought or sold, or nil. The original's strings are hard-coded; the two the
-- manual quotes are used as written.
function OutfitRules:refusal(action, outfit, pilot, ship, context)
    context = context or {}
    local fields = outfit.fields
    local stats = OutfitRules.shipStats(self, ship, pilot.outfits)
    local count = pilot.outfits[outfit.id] or 0
    if action == "buy" then
        if not context.everything and context.object
           and not self:isOffered(context.object, outfit, pilot.tracker.state, false) then
            return "Not available here."
        end
        if count >= fields.Max then return "Can't have any more!" end
        -- One map each time the outfitter is open: a second shows nothing new. (PowerPC 0x1003A0AC checks ModType alone.)
        if fields.ModType == 16 and context.visit and context.visit.map then return "You've already bought a map here." end
        if band(fields.Flags, OutfitRules.flags.turret) ~= 0 then
            if stats.turrets >= stats.MaxTur then return "No room for another turret!" end
        elseif band(fields.Flags, OutfitRules.flags.gun) ~= 0 then
            if stats.guns >= stats.MaxGun then return "No room for another gun!" end
        end
        if fields.Mass < 0 and not stats.massExpansions then return "This ship can't take mass expansions." end
        if OutfitRules.mass(fields) > stats.freeMass then return "Can't hold any of this item!" end
        local holds = stats.raw.Holds + holdChange(outfit)
        if CommodityTrade.missionFreeHold(pilot, holds) < 0 then return "Unload some cargo first." end
        if fields.Cost > pilot.credits then return "You can't afford this item!" end
        for _, modifier in ipairs(modifiers(outfit)) do
            if modifier.kind == 26 and not (modifier.value >= 0 and modifier.value <= 511
                                          or modifier.value >= 1000 and modifier.value <= 1511) then
                return "Invalid mission bit " .. tostring(modifier.value)
            end
            if modifier.kind == 21 and not context.legal then return "Legal records unavailable." end
        end
    elseif action == "sell" then
        if count <= 0 then return "You don't have any of this item." end
        if band(fields.Flags, OutfitRules.flags.unsellable) ~= 0 then return "This item can't be sold!" end
        if stats.freeMass + OutfitRules.mass(fields) < 0 then return "Sell some other items first." end
        if CommodityTrade.missionFreeHold(pilot, stats.raw.Holds - holdChange(outfit)) < 0 then
            return "Unload some cargo first."
        end
        if OutfitRules.salePrice(outfit) > OutfitRules.maxCredits - pilot.credits then return "Too many credits." end
    else
        return "Unknown action"
    end
end

-- Systems within this many hyperspace links of the current one become explored (ModType 16).
local function exploreAround(galaxy, pilot, jumps)
    if not galaxy then return end
    local frontier, seen = { pilot.systemId }, { [pilot.systemId] = true }
    for _ = 1, jumps do
        local nextFrontier = {}
        for _, id in ipairs(frontier) do
            for _, link in ipairs(galaxy.systems[id].links) do
                if not seen[link.systemId] then
                    seen[link.systemId] = true
                    nextFrontier[#nextFrontier + 1] = link.systemId
                end
            end
        end
        frontier = nextFrontier
    end
    for id in pairs(seen) do pilot.explored[id] = true end
end

local function clampToCapacity(pilot, stats)
    pilot.fuel = math.min(pilot.fuel, stats.Fuel)
    pilot.shields = math.min(pilot.shields, stats.Shield)
    pilot.armor = math.min(pilot.armor, stats.Armor)
end

-- Buys or sells up to quantity items, one at a time, stopping at the first refusal.
-- Returns how many moved and the refusal that stopped it (nil when all moved).
-- context: { object = port, galaxy = galaxy for ModType 16, legal = LegalRules for ModType 21,
--            everything = debug offer of every outfit, visit = a table kept while the outfitter is open }
function OutfitRules:transact(action, outfitId, pilot, ship, quantity, context)
    local outfit = self.outfits[outfitId]
    if not outfit then return 0, "Unknown outfit" end
    local moved = 0
    for _ = 1, quantity or 1 do
        local refusal = self:refusal(action, outfit, pilot, ship, context)
        if refusal then return moved, refusal end
        local count = pilot.outfits[outfitId] or 0
        if action == "buy" then
            local bits = {}
            for _, modifier in ipairs(modifiers(outfit)) do
                if modifier.kind == 26 then bits[#bits + 1] = modifier.value end
            end
            assert(pilot.tracker.state:apply(bits))
            for _, modifier in ipairs(modifiers(outfit)) do
                if modifier.kind == 16 then
                    exploreAround(context and context.galaxy, pilot, modifier.value)
                    if context and context.visit then context.visit.map = true end
                end
                if modifier.kind == 21 then context.legal:clean(pilot, modifier.value) end
            end
            pilot.credits = pilot.credits - outfit.fields.Cost
            -- Override Bible, oütf Flags 0x0010: intangible purchases are removed afterwards.
            if band(outfit.fields.Flags, OutfitRules.flags.remove) == 0 then pilot.outfits[outfitId] = count + 1 end
        else
            pilot.outfits[outfitId] = count > 1 and count - 1 or nil
            pilot.credits = pilot.credits + OutfitRules.salePrice(outfit)
            clampToCapacity(pilot, OutfitRules.shipStats(self, ship, pilot.outfits))
        end
        moved = moved + 1
    end
    return moved
end

-- The quantity a click moves, from the modifier keys held.
function OutfitRules.clickQuantity(shift, control)
    if shift and control then return OutfitRules.multiples.both end
    if control then return OutfitRules.multiples.control end
    if shift then return OutfitRules.multiples.shift end
    return 1
end

-- Every record's modifier slots, checked against the ModType table.
function OutfitRules:audit()
    local counts = { records = 0, effects = 0, applied = 0, stored = 0, purchase = 0, used = {} }
    for _, id in ipairs(self.ids) do
        counts.records = counts.records + 1
        for slot, modifier in ipairs(modifiers(self.outfits[id])) do
            local kind = modifier.kind
            if kind ~= -1 then
                local rule = OutfitRules.modTypes[kind]
                if not rule then return nil, string.format("oütf #%d slot %d has unknown ModType %s", id, slot, tostring(kind)) end
                if not isWord(modifier.value) then return nil, string.format("oütf #%d slot %d has an invalid value", id, slot) end
                counts.effects = counts.effects + 1
                counts[rule.effect] = counts[rule.effect] + 1
                counts.used[kind] = true
            end
        end
    end
    counts.unused = {}
    for kind = 1, 26 do
        if not counts.used[kind] then counts.unused[#counts.unused + 1] = kind end
    end
    return counts
end
