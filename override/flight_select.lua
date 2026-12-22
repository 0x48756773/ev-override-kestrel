-- WP6.14: selecting a ship or a stellar by clicking it in flight. A port addition: the original's flight code
-- reads only the keyboard (reverse-engineering/findings/presentation.md). Preferences.data.mouseSelect turns
-- it off. Needs CombatPanelRules.
FlightSelect = {}

-- candidates: the clickable sprites, bottom first, each { kind = "ship" | "stellar", entity = e, value = ... }.
-- An entity has position, size, hidden and alpha. opaque(entity, x, y) tests the sprite's mask at its current
-- frame, with x and y local to the entity. Returns the topmost candidate whose mask covers (x, y), or nil.
function FlightSelect.pick(candidates, x, y, opaque)
    for index = #candidates, 1, -1 do
        local candidate = candidates[index]
        local entity = candidate.entity
        if not entity.hidden and (entity.alpha or 1) > 0 then
            local lx, ly = x - entity.position.x, y - entity.position.y
            if lx >= 0 and ly >= 0 and lx < entity.size.width and ly < entity.size.height and opaque(entity, lx, ly) then
                return candidate
            end
        end
    end
end

function FlightSelect.opaque(entity, x, y)
    return entity:opaqueAt(Point(x, y))
end

-- The candidates in draw order: the stellars (children of the world layer, in the system's order) under the
-- ships (children of the traffic layer, in the order they were added to it).
function FlightSelect.candidates(system, planets, ships)
    local list = {}
    for _, object in ipairs(system.objects) do
        local planet = planets[object.id]
        if planet then list[#list + 1] = { kind = "stellar", entity = planet.entity, value = object } end
    end
    local ordered = {}
    for _, ship in ipairs(ships) do
        if CombatPanelRules.present(ship) then ordered[#ordered + 1] = ship end
    end
    table.sort(ordered, function(a, b) return (a.drawOrder or 0) < (b.drawOrder or 0) end)
    for _, ship in ipairs(ordered) do list[#list + 1] = { kind = "ship", entity = ship.entity, value = ship } end
    return list
end

-- Applies a pick: a ship becomes the combat target (an escort or fighter as an owned target, as with Alt and
-- the target key), a stellar the navigation selection. Port choice: a click on empty space changes nothing.
-- Returns the stellar to select, or nil.
function FlightSelect.apply(hit, panel)
    if not hit then return nil end
    if hit.kind == "ship" then
        panel.target = hit.value
        panel.ownedTarget = not CombatPanelRules.targetable(hit.value) and hit.value or nil
        return nil
    end
    return hit.value
end
