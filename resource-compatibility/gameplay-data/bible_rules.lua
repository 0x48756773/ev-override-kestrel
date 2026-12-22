-- Catalog, discovery, search and presentation rules for the in-game reference.
-- Records are the same decoded resources and normalized weapons that the game uses.
BibleRules = {}

local kinds = { "ship", "outfit", "weapon" }
BibleRules.kinds = kinds

local function eachModifier(fields, callback)
    callback(fields.ModType, fields.ModVal)
    callback(fields.ModType2, fields.ModVal2)
end

local function eachShipWeapon(fields, callback)
    for slot, id in ipairs(fields.WeapType or {}) do
        if fields.WeapCount[slot] > 0 then callback(id) end
    end
end

-- A class which only appears in a gated shop, mission, or gated spawn is a spoiler.
-- Ordinary traffic can expose a class even if it has no retail price.
local ungated = {
    allows = function(_, bit) return bit == -1 end,
    isSet = function() return false end,
}

local function publicTraffic(ships, traffic, galaxy, governments)
    local spawn = SpawnRules.new({ ships = ships, dudes = traffic.dudes, fleets = traffic.fleets,
        persons = traffic.persons, governments = governments or {} })
    local available = {}
    local function fleet(group)
        local f = group.fields
        available[f.LeadShipType] = true
        for slot, id in ipairs(f.EscortType) do
            if math.max(f.Min[slot], f.Max[slot]) > 0 then available[id] = true end
        end
    end
    local function source(option)
        if option.class then available[option.class.id] = true
        elseif option.fleet then fleet(option.fleet)
        end
    end
    for _, system in pairs(galaxy.systems) do
        if ungated:allows(system.fields.VisBit) then
            local profile = spawn:prepare(system, ungated)
            if profile.average > 0 then
                for _, option in ipairs(profile.traffic) do
                    if option.value.dude then
                        for _, ship in ipairs(option.value.ships) do source(ship.value) end
                    else
                        source(option.value)
                    end
                end
                for _, group in ipairs(profile.fleets) do fleet(group) end
                for _, person in ipairs(profile.persons) do available[person.fields.ShipType] = true end
            end
            for _, person in ipairs(profile.always) do available[person.fields.ShipType] = true end
        end
    end
    return available
end

local function publicShops(galaxy, shipShop)
    local ports = {}
    local hasService = shipShop and ShipyardRules.hasShipyard or OutfitRules.hasOutfitter
    for _, port in pairs(galaxy.objects) do
        local system = galaxy.systems[port.fields.System]
        if system and ungated:allows(system.fields.VisBit) and hasService(port) then ports[#ports + 1] = port end
    end
    return ports
end

local function sold(ports, item, techOffered)
    if not ungated:allows(item.fields.MissionBit) then return false end
    for _, port in ipairs(ports) do
        if techOffered(port, item) then return true end
    end
    return false
end

function BibleRules.catalog(ships, outfits, weapons, traffic, galaxy, governments)
    local catalog = { entries = {}, ship = {}, outfit = {}, weapon = {} }
    local hulls = publicTraffic(ships, traffic, galaxy, governments)
    local shipPorts, outfitPorts = publicShops(galaxy, true), publicShops(galaxy, false)
    local stockedWeapons = {}
    local function add(kind, id, record, public)
        local name = record.longName or record.shortName or record.name
        if not name or name:match("^%s*$") then name = ("%s #%d"):format(kind, id) end
        local short = record.shortName
        if not short or short:match("^%s*$") then short = name end
        local entry = { id = id, kind = kind, name = name, shortName = short, record = record, public = public }
        entry.search = table.concat({ name, record.name or "", record.shortName or "" }, " "):lower()
        catalog.entries[#catalog.entries + 1], catalog[kind][id] = entry, entry
        return entry
    end
    for id, ship in pairs(ships) do
        local f = ship.fields
        local public = hulls[id] or (f.TechLevel < ShipyardRules.unavailableTech and sold(shipPorts, ship, ShipyardRules.techOffered))
        add("ship", id, ship, public)
        if public then eachShipWeapon(f, function(w) stockedWeapons[w] = true end) end
    end
    for id, outfit in pairs(outfits) do
        local f = outfit.fields
        local public = outfit.port or sold(outfitPorts, outfit, OutfitRules.techOffered)
        add("outfit", id, outfit, public)
        if public and not outfit.port then
            eachModifier(f, function(kind, w) if kind == 1 or kind == 3 then stockedWeapons[w] = true end end)
        end
    end
    for id, weapon in pairs(weapons) do add("weapon", id, weapon, stockedWeapons[id]) end
    table.sort(catalog.entries, function(a, b)
        local an, bn = a.name:lower(), b.name:lower()
        if an ~= bn then return an < bn end
        if a.kind ~= b.kind then return a.kind < b.kind end
        return a.id < b.id
    end)
    return catalog
end

function BibleRules.knows(pilot, entry)
    return pilot and pilot.bibleSeen and pilot.bibleSeen[entry.kind] and pilot.bibleSeen[entry.kind][entry.id]
end

function BibleRules.observe(catalog, pilot, kind, id)
    local entry = catalog[kind][id]
    if not entry then return end
    if not entry.public and not BibleRules.knows(pilot, entry) then
        pilot.bibleSeen = pilot.bibleSeen or {}
        pilot.bibleSeen[kind] = pilot.bibleSeen[kind] or {}
        pilot.bibleSeen[kind][id] = true
    end
    if kind == "outfit" then
        eachModifier(entry.record.fields, function(mod, weapon)
            if mod == 1 or mod == 3 then BibleRules.observe(catalog, pilot, "weapon", weapon) end
        end)
    end
end

function BibleRules.observeOwned(catalog, pilot)
    BibleRules.observe(catalog, pilot, "ship", pilot.shipId)
    local hull = catalog.ship[pilot.shipId]
    if hull then
        eachShipWeapon(hull.record.fields, function(id) BibleRules.observe(catalog, pilot, "weapon", id) end)
    end
    for id, count in pairs(pilot.outfits or {}) do
        if count > 0 then BibleRules.observe(catalog, pilot, "outfit", id) end
    end
    if pilot.forklift then BibleRules.observe(catalog, pilot, "weapon", OutfitRules.forklift.weapon) end
end

function BibleRules.visible(pilot, entry, hideSpoilers)
    return not hideSpoilers or entry.public or BibleRules.knows(pilot, entry)
end

function BibleRules.search(catalog, pilot, query, kind, hideSpoilers, showPort)
    local matches = {}
    query = query:lower():match("^%s*(.-)%s*$")
    for _, entry in ipairs(catalog.entries) do
        if (showPort or not entry.record.port) and (not kind or entry.kind == kind) and BibleRules.visible(pilot, entry, hideSpoilers)
            and entry.search:find(query, 1, true) then
            matches[#matches + 1] = entry
        end
    end
    return matches
end

local modifierText = {
    [1] = "Installs %s.",
    [2] = "Cargo space: %+d tons.",
    [3] = "Adds ammunition for %s.",
    [4] = "Shield capacity: %+d points.",
    [5] = "Shield recharge interval: %+d flight steps per recharge tick.",
    [6] = "Armour capacity: %+d points.",
    [7] = "Acceleration: %+.4f px per flight step squared.",
    [8] = "Top speed: %+.2f px per flight step.",
    [9] = "Turning speed: %+d degrees per flight step.",
    [10] = "Jams missiles that use compatible seekers.",
    [11] = "Provides an escape pod.",
    [12] = "Fuel capacity: %+d units.",
    [13] = "Adds a density scanner for the radar.",
    [14] = "Identifies friend and foe on the radar.",
    [15] = "Enables a short burst of speed at the cost of fuel.",
    [16] = "Charts systems up to %d jumps away on purchase.",
    [17] = "Can cloak the ship from other vessels.",
    [18] = "Recovers fuel during flight.",
    [19] = "Refuels automatically at ports that offer fuel. The usual price applies.",
    [20] = "Launches an available escape pod automatically.",
    [21] = "Clears the applicable legal record on purchase.",
    [22] = "Travel time: %+d days per hyperspace jump.",
    [23] = "Distance needed to jump: %+d px.",
    [24] = "Sensor interference: %+d.",
    [25] = "Boarding strength: %+d marines.",
    [26] = "Changes a storyline condition on purchase.",
    [27] = "Can fly to the selected landing site or follow a plotted jump route.",
}

local guidanceText = {
    [-1] = "Fixed projectile",
    [0] = "Fixed beam", [1] = "Homing projectile", [3] = "Tracking beam",
    [4] = "Turret projectile", [5] = "Drifting bomb", [6] = "Accelerating rocket",
    [7] = "Forward-arc turret", [8] = "Rear-arc turret", [99] = "Fighter bay",
}

function BibleRules.lines(entry, catalog, pilot, hideSpoilers)
    local f = entry.record.fields
    if entry.kind == "ship" then
        return {
            ("Top speed: %.2f px per flight step."):format(f.Speed / 100),
            ("Shield capacity: %d points."):format(f.Shield),
            ("Armour capacity: %d points."):format(f.Armor),
            ("Cargo capacity: %d tons."):format(math.abs(f.Holds)),
            ("Fuel capacity: %d units."):format(f.Fuel),
            ("Free outfit space with stock equipment: %d tons."):format(f.FreeMass),
            ("Weapon mounts: %d guns, %d turrets."):format(f.MaxGun, f.MaxTur),
        }
    end
    if entry.kind == "outfit" then
        local lines = {
            ("Base price: %d credits."):format(f.Cost),
            f.Mass < 0 and ("Frees %d tons of outfit space."):format(-f.Mass)
                or ("Uses %d tons of outfit space."):format(f.Mass),
        }
        eachModifier(f, function(kind, value)
            if not kind or kind <= 0 then return end
            local format = modifierText[kind]
            if kind == 1 or kind == 3 then
                local weapon = catalog.weapon[value]
                value = weapon and BibleRules.visible(pilot, weapon, hideSpoilers) and weapon.name or "a linked weapon"
            elseif kind == 7 then
                value = 2 * value / 10000
            elseif kind == 8 then
                value = value / 100
            elseif kind == 18 and value < 0 then
                format = "Negative fuel-scoop rating: fuel drain where supported."
            end
            lines[#lines + 1] = format and format:format(value) or ("Custom effect %d (value %d)."):format(kind, value)
        end)
        if #lines == 2 then lines[3] = "No equipment modifier is defined." end
        return lines
    end
    local w = entry.record
    local beam = w.guidance == 0 or w.guidance == 3
    local lines = { guidanceText[w.guidance] or ("Guidance setting %d."):format(w.guidance) }
    if w.guidance == 99 then
        lines[2] = "Launches a carried fighter, which uses its own weapons."
        return lines
    end
    local hit = beam and "per beam step" or "per hit"
    lines[2] = ("Shield damage: %d %s."):format(DamageRules.amount(false, w.massDamage, w.energyDamage), hit)
    lines[3] = ("Armour damage: %d %s."):format(DamageRules.amount(true, w.massDamage, w.energyDamage), hit)
    if beam then
        lines[4] = ("Base beam reach: %.0f px, with extra reach for larger targets."):format(2 * w.speed)
        lines[5] = ("Beam duration: %d flight steps."):format(w.count)
    elseif w.guidance == 5 then
        lines[4] = ("Range depends on launch velocity. Life rating: %d."):format(w.count)
    elseif w.guidance == 6 then
        lines[4] = ("Nominal range: up to about %.0f px before launch motion. Rockets accelerate."):format(w.speed * w.count)
    else
        lines[4] = ("Nominal range: about %.0f px before launch motion and guidance."):format(w.speed * w.count)
    end
    if w.decay > 0 then lines[#lines + 1] = "Damage falls as the shot ages." end
    if w.blastRadius > 0 then lines[#lines + 1] = ("Splash reach: %d px."):format(w.blastRadius) end
    return lines
end
