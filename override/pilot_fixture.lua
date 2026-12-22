-- Shared by the standalone and Windows checks. Ship and mission IDs also exist in Override.
PilotFixture = {}

function PilotFixture.full(loadShip, catalog, rules, dead)
    local ship = assert(loadShip(131))
    local pilot = PilotSave.new(ship, 134, rules:trackerRules(), catalog, "Everyfield", true, "2176-04-05")
    pilot.portId, pilot.credits, pilot.days, pilot.dead = 137, 8125, 9, dead
    pilot.fuel, pilot.shields, pilot.kills = 137, 0, 6400
    pilot.explored[128], pilot.explored[129] = true, true
    local removed = math.huge
    for id in pairs(pilot.outfits) do removed = math.min(id, removed) end
    assert(removed ~= math.huge and not pilot.outfits[153])
    pilot.outfits[removed], pilot.outfits[153] = nil, 1
    local stats = OutfitRules.shipStats(catalog, ship, pilot.outfits)
    -- Keep both the stock and synthetic fixture ships damaged and able to land.
    pilot.armor = math.floor(stats.Armor / 2)
    pilot.cargo = { stats.Holds, 1, 2, 3, 4, 5 }
    pilot.activePriceEvents[168] = { stellarId = 128, endDay = 10 }
    pilot.legal[128], pilot.legal[129] = -0x80000000, 0x7fffffff

    local tracker = pilot.tracker
    local active = assert(tracker:accept(128, {
        destinationId = 128, cargoTypeId = 4, cargoRequired = 5, cargoProgress = 3, deadlineDay = 20, payment = 450,
    }))
    local done = assert(tracker:accept(128, {
        destinationId = 129, travelId = 128, cargoTypeId = 2, cargoRequired = 3, cargoProgress = 3,
        deadlineDay = 15, payment = 900,
    }))
    local failed = assert(tracker:accept(128, {
        destinationId = 128, cargoTypeId = 1, cargoRequired = 4, cargoProgress = 1, deadlineDay = 8, payment = 520,
    }))
    assert(tracker:recordArrival(done, 128, 7))
    assert(tracker:complete(done, 129, 8))
    assert(tracker:fail(failed))
    assert(tracker.state:apply({ 0, 42, 511 }))
    pilot.escorts[2] = { kind = "hired", shipId = 128, dailyFee = 45 }
    pilot.escorts[4] = { kind = "mission", shipId = 129, instanceId = active }
    pilot.escorts[7] = { kind = "captured", shipId = 130, shields = 12, armor = 34, fuel = 56 }
    assert(PilotSave.refreshEscortHold(pilot, loadShip))
    rules:refreshCargo(pilot)
    return pilot, removed
end

-- Convert a payload into an independently checksummed envelope for corruption and legacy fixtures.
function PilotFixture.envelope(version, payload)
    local crc = -1
    for index = 1, #payload do
        crc = bit.bxor(crc, payload:byte(index))
        for _ = 1, 8 do
            local polynomial = bit.band(crc, 1) ~= 0 and 0xedb88320 or 0
            crc = bit.bxor(bit.rshift(crc, 1), polynomial)
        end
    end
    return string.format("EVO-PILOT %d %s\n%s", version, bit.tohex(bit.bnot(crc)), payload)
end
