-- PowerPC 0x1005FB30, 0x100413AC, 0x1003A500, 0x1006BCE4 and 0x100677F4.
EscortHireRules = {}
local Rules = EscortHireRules

local function rosterCount(pilot)
    local count = 0
    for _, escort in pairs(pilot.escorts) do
        if escort.kind ~= "mission" then count = count + 1 end
    end
    return count
end

function Rules.hasRoom(pilot)
    return rosterCount(pilot) < 6
end

function Rules.offers(shipyard, stellar)
    local offers = {}
    for _, id in ipairs(shipyard.ids) do
        local ship = shipyard.ships[id]
        -- Hire mode in 0x1005FB30 excludes mission-gated classes even when their bit is satisfied.
        if id >= 128 and id <= 191 and ship.fields.MissionBit == -1 and ShipyardRules.techOffered(stellar, ship) then
            offers[#offers + 1] = ship
        end
    end
    return offers
end

function Rules.terms(ship, stellar)
    local price = ship.fields.Cost
    local tech, localTech = ship.fields.TechLevel, stellar.fields.TechLevel
    if price > 99 and tech < localTech and localTech < 6 then
        price = math.floor(price * 0.01 * (100 - 3 * (localTech - tech)))
    end
    local increment = price > 100000 and 1000 or price > 10000 and 100 or price > 100 and 10 or 1
    price = price - price % increment
    return math.floor(price * 0.1), math.floor(ship.fields.Cost * 0.01)
end

function Rules.hire(pilot, ship, stellar, loadShip, slotAvailable)
    if not Rules.hasRoom(pilot) then return nil, "Your escort roster is full." end
    local price, fee = Rules.terms(ship, stellar)
    if pilot.credits < price then return nil, "You cannot afford this escort." end
    if not slotAvailable then
        if not OriginalBehaviour.isFixed("escortHireSlotCharge") then pilot.credits = pilot.credits - price end
        return nil, "There is no room in the system for this escort."
    end
    local id, problem = CaptureRules.addEscort(pilot, { kind = "hired", shipId = ship.id, dailyFee = fee }, loadShip)
    if not id then return nil, problem end
    pilot.credits = pilot.credits - price
    return id
end

function Rules.hiredIds(pilot)
    local ids = {}
    for id, escort in pairs(pilot.escorts) do
        if escort.kind == "hired" then ids[#ids + 1] = id end
    end
    table.sort(ids)
    return ids
end

-- 0x1005F4A4 charges the departing trader's share of each commodity, then the port
-- reconciles the hold so a roster change can always be checkpointed.
function Rules.lose(pilot, id, capacity, loadShip)
    local escort = pilot.escorts[id]
    if not escort or escort.kind ~= "hired" then return false end
    local fields = loadShip(escort.shipId).fields
    if fields.InherentAI < 3 then
        local shared = capacity
        for _, other in pairs(pilot.escorts) do
            local class = loadShip(other.shipId).fields
            if other.kind ~= "mission" and class.InherentAI < 3 then shared = shared + math.abs(class.Holds) end
        end
        if shared > 0 then
            local share = math.abs(fields.Holds) / shared
            for commodity, tons in pairs(pilot.cargo) do
                pilot.cargo[commodity] = math.floor(tons - tons * share)
            end
        end
    end
    pilot.escorts[id] = nil
    assert(PilotSave.refreshEscortHold(pilot, loadShip))
    local overflow = -CommodityTrade.freeHold(pilot, capacity)
    if overflow > 0 then
        local commodities = {}
        for commodity in pairs(pilot.cargo) do commodities[#commodities + 1] = commodity end
        table.sort(commodities, function(a, b) return a > b end)
        for _, commodity in ipairs(commodities) do
            local tons = pilot.cargo[commodity]
            local removed = math.min(tons, overflow)
            pilot.cargo[commodity], overflow = tons - removed, overflow - removed
            if overflow == 0 then break end
        end
    end
    return true
end

function Rules.pay(pilot, capacity, loadShip)
    local lost = 0
    for _, id in ipairs(Rules.hiredIds(pilot)) do
        local fee = pilot.escorts[id].dailyFee
        if pilot.credits < fee then
            Rules.lose(pilot, id, capacity, loadShip)
            lost = lost + 1
        else
            pilot.credits = pilot.credits - fee
        end
    end
    return lost
end

function Rules.jumpFuel(fuel, fuelCapacity, cost)
    if not OriginalBehaviour.isFixed("escortFreeJump") then return fuel end
    if fuelCapacity >= cost and fuel >= cost then return fuel - cost end
end

return Rules
