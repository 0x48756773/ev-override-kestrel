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

-- WP6.38: the wells' words, as the original draws them (reverse-engineering/findings/side-panel.md).

-- A system the pilot hasn't been to has no name.
function CombatPanelRules.systemName(system, explored)
    return explored[system.id] and system.name or "Unexplored System"
end

-- The navigation well (PowerPC 0x10055EBC). mode: nil (off), "stellar" or "hyperspace". name: the selected stellar's or
-- system's, if any. ready: the ship is jumping, or far enough out to. Returns the heading, whether it is bright, the
-- line below it (nil when the system is off) and whether that is bright.
function CombatPanelRules.navigation(mode, name, jumping, ready)
    if mode == "stellar" then return "Stellar Navigation", false, name or "No Destination", name ~= nil end
    if mode == "hyperspace" then
        return "Hyperspace", jumping == true, name or "No Destination", name ~= nil and (jumping or ready) == true
    end
    return "Nav System Off", false
end

-- The target's bottom left line (PowerPC 0x10056A2C): a dim label, which may be empty, and a bright value.
function CombatPanelRules.targetStatus(condition)
    if condition.pool > 0 then return "Shield: ", percentage(condition.pool, condition.maxShields) .. "%" end
    if condition.armorOnTarget then
        if condition.disabled or condition.dying then return "Disabled", "" end
        if condition.maxArmor <= 0 then return "Armor: ", "N/A" end
        return "Armor: ", percentage(condition.maxArmor + condition.pool, condition.maxArmor) .. "%"
    end
    if condition.maxShields < 1 then return "", "No Shields" end
    return "", (condition.disabled or condition.dying) and "Disabled" or "Shields Down"
end

-- The target's bottom right word: its government's abbreviation, or what it is to the player.
function CombatPanelRules.affiliation(ship, governments)
    if (ship.govt or -1) >= 128 then return governments[ship.govt - 127] or "" end
    if ship.playerFighter then return "Fighter" end
    return ship.playerEscort and "Escort" or ""
end

-- A mission's own name for its ship comes first, then the person's.
function CombatPanelRules.targetName(ship, missionName)
    if missionName and missionName ~= "" then return missionName end
    local person = ship.person
    if person and person.name and person.name ~= "" then return person.name end
    return ship.class.name
end

-- Credits (PowerPC 0x1005B4F8): 950, 12,050 or 1.05M.
function CombatPanelRules.credits(value)
    value = math.floor(value)
    if value >= 1000000 then return ("%d.%02dM"):format(value / 1000000, math.floor(value % 1000000 / 10000)) end
    if value >= 1000 then return ("%d,%03d"):format(value / 1000, value % 1000) end
    return tostring(value)
end

-- What "Special:" names (PowerPC 0x10057B74): the one mission's cargo or jünk on board, "Multiple", or nil.
function CombatPanelRules.special(names)
    if #names > 1 then return "Multiple" end
    return names[1]
end

-- The fuel bar's bright and dim parts: whole jumps, then what is left over.
function CombatPanelRules.fuelBar(fuel, capacity, perJump)
    fuel = math.max(0, fuel)
    return fraction(fuel - fuel % perJump, capacity), fraction(fuel, capacity)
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

-- The Closest Target key: the nearest hostile ship (PowerPC 0x1005961C), or with Option the nearest of any kind, the
-- player's own escorts included (0x100594C8).
function CombatPanelRules.nearestTarget(ships, origin, any)
    local best, range
    for _, ship in ipairs(ships) do
        if any and CombatPanelRules.present(ship) or not any and ship.hostileToPlayer and CombatPanelRules.targetable(ship) then
            local point = ship.body.motion
            local distance = (point.x - origin.x) ^ 2 + (point.y - origin.y) ^ 2
            if not range or distance < range then best, range = ship, distance end
        end
    end
    return best
end

function CombatPanelRules.isSecondary(weapon)
    return flag(weapon.fields.MiscFlags or weapon.fields.Flags, 0x0002)
end

-- back: to the previous weapon, as with Option in the original. Either way passes through none.
function CombatPanelRules.cycleWeapon(weapons, owned, current, back)
    local sign = back and -1 or 1
    local first, nextId
    for id, count in pairs(owned) do
        if count > 0 and weapons[id] and CombatPanelRules.isSecondary(weapons[id]) then
            if not first or sign * id < sign * first then first = id end
            if current and sign * id > sign * current and (not nextId or sign * id < sign * nextId) then nextId = id end
        end
    end
    if not current then return first end
    return nextId
end

-- Ammunition is indexed by the firing weapon, including carried ships.
-- The original counts real ammunition only (PowerPC 0x100578C8). Fuel has its own bar.
function CombatPanelRules.weaponRemaining(weapon, ammunition)
    local ammoType = weapon.fields.AmmoType
    if ammoType == -1 or ammoType == -1000 then return nil, "unlimited" end
    if ammoType < -1000 then return nil, "fuel" end
    return math.max(0, ammunition[weapon.id] or 0), "ammunition"
end

local function radarKind(ship, iff)
    if not iff then return "ship" end
    if ship.condition.disabled then return "disabled" end
    if ship.playerEscort or ship.playerFighter then return "escort" end
    if ship.hostileToPlayer then return "hostile" end
    return "neutral"
end

-- A blip is x, y, kind and size: 1 a dot, 2 a square of two, 4 a ring of four. The scale is the original's, 1 pixel to 32
-- (PowerPC 0x100554AC); what falls outside its rectangle isn't drawn.
local function blip(output, n, radar, origin, x, y, kind, size)
    local function whole(value) return value < 0 and math.ceil(value) or math.floor(value) end
    local px = math.floor(radar.centerX + whole(x - origin.x) / radar.scale)
    local py = math.floor(radar.centerY + whole(y - origin.y) / radar.scale)
    if px < radar.left or px > radar.right or py < radar.top or py > radar.bottom then return n end
    output[n + 1], output[n + 2], output[n + 3], output[n + 4] = px, py, kind, size
    return n + 4
end

-- A stellar's blip. A planet is always a ring, larger from 64 pixels of picture; a station is a dot, and a square with the
-- density scanner. All are green without IFF. With it, PowerPC 0x1005B8B4: grey where nobody can land, blue if
-- uninhabited, green if dominated, orange or red where the player's record is too low (red below 0), else yellow.
-- standing: dominated, refused and record, for this stellar.
function CombatPanelRules.radarStellar(fields, width, iff, scanner, standing)
    local size = flag(fields.Flags, 0x10) and (scanner and 2 or 1) or width < 64 and 2 or 4
    local kind = "stellar"
    if not iff then kind = "ship"
    elseif not flag(fields.Flags, 0x01) then kind = "closed"
    elseif flag(fields.Flags, 0x20) then kind = "neutral"
    elseif standing.dominated then kind = "dominated"
    elseif fields.Govt ~= -1 and standing.refused then kind = standing.record < 0 and "hostile" or "restricted" end
    return kind, size
end

-- The caller owns and reuses the flat array and reads only the returned prefix.
-- look(object): radarStellar's answer for a stellar.
-- blinking: the selected ship, on the steps its dot shows the selection's colour.
function CombatPanelRules.radar(output, radar, origin, navDefaults, ships, iff, scanner, blinking, look)
    local n = 0
    for slot = 1, 4 do
        local object = navDefaults[slot]
        if object then
            n = blip(output, n, radar, origin, object.fields.xPos, object.fields.yPos, look(object, iff, scanner))
        end
    end
    for _, ship in ipairs(ships) do
        if CombatPanelRules.present(ship) then
            local point = ship.body.motion
            n = blip(output, n, radar, origin, point.x, point.y,
                ship == blinking and (iff and "selectedIff" or "selected") or radarKind(ship, iff),
                scanner and ship.class.fields.Mass >= 100 and 2 or 1)
        end
    end
    return blip(output, n, radar, origin, origin.x, origin.y, iff and "playerIff" or "player", 1)
end

-- WP6.34: the original's counter (PowerPC 0x100551F8) draws the radar at 15, 30 and 45 steps, then starts again. The
-- arrow and the target's own colour show on two of the three, and the target's selection colour on the other.
function CombatPanelRules.radarBlink(frame)
    return frame % 45 >= 30
end

-- The arrow back to the system's centre (PowerPC 0x100554AC): from about 2,650 px out, in a system with a stellar, and
-- not while a jump is plotted. Appends to radar()'s list; its heading (0 up, clockwise) stands in the place of x.
function CombatPanelRules.radarArrow(output, n, origin, navDefaults)
    if origin.x * origin.x + origin.y * origin.y <= 7000000 or next(navDefaults) == nil then return n end
    output[n + 1] = math.floor(math.deg(math.atan2(-origin.x, origin.y)) + 0.5) % 360
    output[n + 2], output[n + 3], output[n + 4] = 0, "arrow", false
    return n + 4
end

-- The arrow's three lines as { x1, y1, x2, y2 }, from the radar's centre: 25 to 50 px out, with 6 px barbs.
function CombatPanelRules.arrowLines(radar, heading)
    local function along(x, y, degrees, distance)
        local radians = math.rad(degrees)
        return x + math.sin(radians) * distance, y - math.cos(radians) * distance
    end
    local tailX, tailY = along(radar.centerX, radar.centerY, heading, 25)
    local tipX, tipY = along(radar.centerX, radar.centerY, heading, 50)
    local leftX, leftY = along(tipX, tipY, heading + 135, 6)
    local rightX, rightY = along(tipX, tipY, heading - 135, 6)
    return { tailX, tailY, tipX, tipY }, { tipX, tipY, leftX, leftY }, { tipX, tipY, rightX, rightY }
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
