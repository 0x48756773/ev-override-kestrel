-- The status display reads snapshots of flight state. It never fires or moves a ship.
CombatPanelRules = {}

local function fraction(value, capacity)
    if capacity <= 0 then return 0 end
    return math.max(0, math.min(1, value / capacity))
end

local function flag(value, mask)
    return math.floor((value or 0) / mask) % 2 == 1
end

local function percentage(value, capacity)
    if capacity <= 0 then return 0 end
    return math.floor(100 * math.max(0, math.min(capacity, value)) / capacity)
end

function CombatPanelRules.bars(condition, fuel, fuelCapacity)
    local pool = condition.pool
    return fraction(math.max(pool, 0), condition.maxShields),
        fraction(condition.maxArmor + math.min(pool, 0), condition.maxArmor),
        fraction(fuel, fuelCapacity)
end

function CombatPanelRules.targetStatus(condition)
    if condition.dying then return "Breaking up" end
    if condition.disabled then return "Disabled" end
    if condition.pool >= 0 then
        return ("Shield: %d%%"):format(percentage(condition.pool, condition.maxShields))
    end
    if condition.armorOnTarget then
        local armor = condition.maxArmor + condition.pool
        return ("Armor: %d%%"):format(percentage(armor, condition.maxArmor))
    end
    return "Shields Down"
end

function CombatPanelRules.targetName(ship)
    local person = ship.person
    if person and person.name and person.name ~= "" then return person.name end
    return ship.class.name
end

function CombatPanelRules.targetPicture(shipId)
    return 3000 + shipId - 128
end

function CombatPanelRules.present(ship)
    return not ship.removed and not ship.condition.destroyed
end

function CombatPanelRules.targetable(ship)
    return CombatPanelRules.present(ship) and not ship.playerEscort and not ship.playerFighter
end

-- Port choice: sort nearest first at the time of a key press, retaining roster order for ties.
-- The slot outside either end of the ordered list is the no-target selection.
function CombatPanelRules.cycleTarget(ships, origin, current, direction, includeOwned, hostileOnly)
    local ordered = {}
    local targetable = includeOwned and CombatPanelRules.present or CombatPanelRules.targetable
    for index, ship in ipairs(ships) do
        if targetable(ship) and (not hostileOnly or ship.hostileToPlayer) then
            local point = ship.body.motion
            local dx, dy = point.x - origin.x, point.y - origin.y
            ordered[#ordered + 1] = { ship = ship, range = dx * dx + dy * dy, index = index }
        end
    end
    table.sort(ordered, function(a, b)
        if a.range == b.range then return a.index < b.index end
        return a.range < b.range
    end)
    local slot = 0
    for index, candidate in ipairs(ordered) do
        if candidate.ship == current then slot = index; break end
    end
    if hostileOnly and #ordered == 0 then return nil end
    local selected = hostileOnly and ordered[slot % #ordered + 1]
        or ordered[(slot + direction) % (#ordered + 1)]
    return selected and selected.ship
end

function CombatPanelRules.isSecondary(weapon)
    return flag(weapon.fields.MiscFlags or weapon.fields.Flags, 0x0002)
end

function CombatPanelRules.cycleWeapon(weapons, owned, current)
    local first, nextId
    for id, count in pairs(owned) do
        if count > 0 and weapons[id] and CombatPanelRules.isSecondary(weapons[id]) then
            if not first or id < first then first = id end
            if current and id > current and (not nextId or id < nextId) then nextId = id end
        end
    end
    if not current then return first end
    return nextId
end

-- Ammunition is indexed by the firing weapon, including carried ships.
function CombatPanelRules.weaponRemaining(weapon, ammunition, fuel)
    local ammoType = weapon.fields.AmmoType
    if ammoType == -1 or ammoType == -1000 then return nil, "unlimited" end
    if ammoType < -1000 then return math.max(0, math.floor(fuel / (-ammoType - 1000))), "fuel" end
    return math.max(0, ammunition[weapon.id] or 0), "ammunition"
end

local function radarKind(ship, iff)
    if not iff then return "ship" end
    if ship.condition.disabled then return "disabled" end
    if ship.playerEscort or ship.playerFighter then return "escort" end
    if ship.hostileToPlayer then return "hostile" end
    return "neutral"
end

local function blip(output, n, radar, origin, x, y, kind, framed)
    local dx, dy = x - origin.x, y - origin.y
    if math.abs(dx) > radar.range or math.abs(dy) > radar.range then return n end
    output[n + 1] = radar.centerX + math.floor(dx * radar.radiusX / radar.range + 0.5)
    output[n + 2] = radar.centerY + math.floor(dy * radar.radiusY / radar.range + 0.5)
    output[n + 3] = kind
    output[n + 4] = framed or false
    return n + 4
end

-- The caller owns and reuses the flat array and reads only the returned prefix.
function CombatPanelRules.radar(output, radar, origin, navDefaults, ships, iff, scanner)
    local n = 0
    for slot = 1, 4 do
        local object = navDefaults[slot]
        if object then
            n = blip(output, n, radar, origin, object.fields.xPos, object.fields.yPos, "stellar",
                scanner and flag(object.fields.Flags, 0x10))
        end
    end
    for _, ship in ipairs(ships) do
        if CombatPanelRules.present(ship) then
            local point = ship.body.motion
            n = blip(output, n, radar, origin, point.x, point.y, radarKind(ship, iff),
                scanner and ship.class.fields.Mass >= 100)
        end
    end
    return blip(output, n, radar, origin, origin.x, origin.y, "player")
end

-- Port choice: sample existing hostility at the original 60-counter cadence.
-- Port choice: the klaxon starts the step the player's armour reaches 0 and the breakup begins, and sounds again
-- each time it ends until the ship is gone. (WP4.6 played it once, at the final explosion.)
function CombatPanelRules.alerts(state, counter, hostile, inhibited, condition, playing)
    local redAlert
    if counter % 60 == 0 then
        redAlert = hostile and not state.hostile and not inhibited
        state.hostile = hostile
    end
    local breakingUp = condition.dying and not condition.destroyed or false
    local klaxon = breakingUp and not playing
    state.breakingUp = breakingUp
    return redAlert, klaxon
end
