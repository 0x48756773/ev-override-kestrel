-- Stock scenario acceptance using the same Galaxy instance as the Sol scene.
function checkGalaxy(galaxy)
    assert(#galaxy.systemIds == 311, "Expected 311 systems")
    assert(#galaxy.objectIds == 277, "Expected 277 stellar objects")
    assert(Galaxy.noJumpRadius == 1000, "Expected the Bible's 1000 px base no-jump radius")
    assert(not Galaxy.outsideNoJumpZone(707, 707), "Position just inside the no-jump zone")
    assert(Galaxy.outsideNoJumpZone(-600, 800), "Position on the 1000 px boundary")
    assert(Galaxy.outsideNoJumpZone(0, -1001), "Position outside the no-jump zone")

    local sol = galaxy.systems[128]
    assert(sol.name == "Sol", "Expected Sol at the Bible's starting system #128")
    -- Expected destinations and nav slots independently read from stock Data 2.
    local expectedNeighbours = { 129, 130, 131, 133 }
    local neighbours = {}
    assert(#sol.links == #expectedNeighbours, "Unexpected number of Sol neighbours")
    for index, id in ipairs(expectedNeighbours) do
        assert(sol.links[index].systemId == id, "Unexpected Sol neighbour at slot " .. index)
        neighbours[index] = galaxy.systems[id].name
    end
    assert(sol.navDefaults[1].id == 128 and sol.navDefaults[2].id == 145
           and sol.navDefaults[3].id == 144 and sol.navDefaults[4] == nil, "Unexpected Sol nav defaults")

    local rawLinks, uniqueLinks, longest = 0, 0, 0
    local placedObjects = {}
    local missionState = MissionState.new()
    for _, id in ipairs(galaxy.systemIds) do
        local system = galaxy.systems[id]
        for _, object in ipairs(system.objects) do
            assert(object.fields.System == id and galaxy.objects[object.id] == object
                   and not placedObjects[object.id], "Incorrect parent for spöb #" .. object.id)
            placedObjects[object.id] = true
        end
        for slot = 1, 4 do
            local objectId = system.fields["Nav" .. slot]
            assert(system.navDefaults[slot] == galaxy.objects[objectId],
                   string.format("Incorrect nav default for sÿst #%d slot %d", id, slot))
        end

        local visBit = system.fields.VisBit
        assert(Galaxy.isVisible(system, missionState) == (visBit == -1 or visBit >= 1000),
               "Unexpected initial visibility for sÿst #" .. id)
        if visBit ~= -1 then
            local bitIndex = visBit % 1000
            assert(missionState:apply({ bitIndex }))
            assert(Galaxy.isVisible(system, missionState) == (visBit < 1000),
                   "Unexpected visibility after setting a mission bit for sÿst #" .. id)
            assert(missionState:apply({ 1000 + bitIndex }))
        end

        local distances = {}
        local linkIndex = 0
        for slot = 1, 16 do
            local destinationId = system.fields["Con" .. slot]
            if destinationId ~= -1 then
                rawLinks = rawLinks + 1
                if not distances[destinationId] then
                    linkIndex = linkIndex + 1
                    local link = assert(system.links[linkIndex], "Missing link for system #" .. id)
                    assert(link.systemId == destinationId, "Incorrect link for system #" .. id)
                    local destination = galaxy.systems[destinationId]
                    local dx = system.fields.xPos - destination.fields.xPos
                    local dy = system.fields.yPos - destination.fields.yPos
                    assert(math.abs(link.distance ^ 2 - (dx ^ 2 + dy ^ 2)) < 1e-8,
                           string.format("Incorrect map distance from #%d to #%d", id, destinationId))
                    distances[destinationId] = link.distance
                end
                local distance = distances[destinationId]
                assert(distance <= 1000, string.format("Link from #%d to #%d exceeds 1000 map px", id, destinationId))
                longest = math.max(longest, distance)
            end
        end
        assert(#system.links == linkIndex, "Extra links for system #" .. id)
        uniqueLinks = uniqueLinks + linkIndex
    end
    for _, id in ipairs(galaxy.objectIds) do
        assert(placedObjects[id], "Unplaced spöb #" .. id)
    end
    assert(rawLinks == 1048 and uniqueLinks == 1046, "Unexpected stock galaxy link totals")
    print("Sol neighbours: " .. table.concat(neighbours, ", "))
    print(string.format("Galaxy: %d systems, %d stellar objects, %d directed links (%d populated slots), longest %.2f map px.",
                        #galaxy.systemIds, #galaxy.objectIds, uniqueLinks, rawLinks, longest))
    print("GALAXY_CHECK_OK")
end
