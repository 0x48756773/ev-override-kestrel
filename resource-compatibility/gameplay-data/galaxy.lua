-- Needs ClassicRecord and OverrideLayouts. Load after Kestrel.loadScenarioData().
Galaxy = { noJumpRadius = 1000 }

local function loadRecords(kind)
    local matches = Resource.Descriptor.typed(kind):matchingResources()
    local records, ids = {}, {}
    for index = 1, matches.count do
        local record = assert(ClassicRecord.load(matches:at(index), OverrideLayouts[kind]))
        records[record.id] = record
        ids[#ids + 1] = record.id
    end
    table.sort(ids)
    return records, ids
end

-- Override Bible, sÿst: xPos and yPos are map coordinates.
function Galaxy.mapDistance(from, to)
    local dx = to.fields.xPos - from.fields.xPos
    local dy = to.fields.yPos - from.fields.yPos
    return math.sqrt(dx * dx + dy * dy)
end

-- Override Bible, oütf ModType 23: the base no-jump zone is measured from
-- the system center in flight coordinates. Outfits can modify this radius.
function Galaxy.outsideNoJumpZone(x, y, radius)
    radius = radius or Galaxy.noJumpRadius
    return x * x + y * y >= radius * radius
end

-- The original (PowerPC 0x10027830, the player's jump key) runs the centre-distance test once for each of
-- Nav1-Nav4 that names a stellar, so a system with no stellars has no no-jump zone at all.
function Galaxy.hasNoJumpZone(system)
    local fields = system and system.fields
    if not fields then return true end
    for slot = 1, 4 do
        local id = fields["Nav" .. slot]
        if id and id >= 128 then return true end
    end
    return false
end

-- Override Bible, sÿst VisBit uses the same set and clear encoding as MissionState.
function Galaxy.isVisible(system, missionState)
    return missionState:allows(system.fields.VisBit, -1)
end

-- The original's data has no broken links, but many plug-ins do: links to systems or stellars that they never defined,
-- and records from older versions with zeros where -1 belongs. The original ignores those, so this does too.
function Galaxy.load()
    local systems, systemIds = loadRecords("sÿst")
    local objects, objectIds = loadRecords("spöb")
    for _, id in ipairs(systemIds) do
        local system = systems[id]
        system.objects = {}
        system.navDefaults = {}
        system.links = {}
    end

    -- Override Bible, spöb: System identifies the parent of each stellar object.
    -- One in no system can't be reached, so it is left out.
    local placed = {}
    for _, id in ipairs(objectIds) do
        local object = objects[id]
        local system = systems[object.fields.System]
        if system then
            system.objects[#system.objects + 1] = object
            placed[#placed + 1] = id
        else
            objects[id] = nil
        end
    end
    objectIds = placed

    for _, id in ipairs(systemIds) do
        local system = systems[id]
        local fields = system.fields
        -- Override Bible, sÿst: Nav1–4 correspond to F1–F4. Empty slots stay nil, and so do those naming a stellar
        -- of another system.
        for slot = 1, 4 do
            local objectId = fields["Nav" .. slot]
            if objectId ~= -1 then
                local object = objects[objectId]
                if object and object.fields.System == id then system.navDefaults[slot] = object end
            end
        end

        -- Override Bible, sÿst: Con1–16 are outbound links. Keep the first
        -- occurrence of each destination in slot order. The raw slots remain in fields.
        local seen = {}
        for slot = 1, 16 do
            local destinationId = fields["Con" .. slot]
            local destination = systems[destinationId]
            if destination and not seen[destinationId] then
                system.links[#system.links + 1] = {
                    systemId = destinationId,
                    distance = Galaxy.mapDistance(system, destination),
                }
                seen[destinationId] = true
            end
        end
    end

    return { systems = systems, systemIds = systemIds, objects = objects, objectIds = objectIds }
end
