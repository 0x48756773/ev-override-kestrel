FlightHiredEscorts = {}
FlightHiredEscorts.__index = FlightHiredEscorts
local Rules = EscortHireRules

function FlightHiredEscorts.new(traffic, options)
    return setmetatable({ traffic = traffic, options = options, arrivals = {} }, FlightHiredEscorts)
end

function FlightHiredEscorts:lose(ship)
    local o = self.options
    if ship.escortId and Rules.lose(o.pilot, ship.escortId, o.capacity(), o.loadShip) then
        ship.escortId = nil
        return true
    end
end

function FlightHiredEscorts:pay()
    local o = self.options
    local count = Rules.pay(o.pilot, o.capacity(), o.loadShip)
    if count == 1 then o.show({ "Due to lack of pay, one of your escorts has defected." }) end
    if count > 1 then o.show({ "Due to lack of pay, some of your escorts have defected." }) end
end

function FlightHiredEscorts:snapshotFuel()
    local pilot = self.options.pilot
    if not OriginalBehaviour.isFixed("escortFreeJump") then return end
    for _, ship in ipairs(self.traffic.ships) do
        local escort = ship.escortId and pilot.escorts[ship.escortId]
        if escort and escort.kind == "hired" then escort.fuel = math.floor(ship.fuel) end
    end
end

function FlightHiredEscorts:land(refuel)
    self.arrivals = {}
    local o = self.options
    self:pay()
    if refuel then
        for _, id in ipairs(Rules.hiredIds(o.pilot)) do o.pilot.escorts[id].fuel = nil end
    end
end

-- 0x1006B564 and 0x100677F4 carry a following escort's condition and weapons into the next system.
function FlightHiredEscorts:jump()
    local o = self.options
    local present = {}
    self.arrivals = {}
    for _, ship in ipairs(self.traffic.ships) do
        local escort = ship.escortId and o.pilot.escorts[ship.escortId]
        if escort and escort.kind == "hired" and ship.playerEscort and not ship.condition.disabled
            and not ship.condition.dying then present[ship.escortId] = ship end
    end
    for _, id in ipairs(Rules.hiredIds(o.pilot)) do
        local ship, escort = present[id], o.pilot.escorts[id]
        local fuel = ship and Rules.jumpFuel(ship.fuel, ship.class.fields.Fuel, Hyperspace.fuelPerJump)
        if fuel then
            if OriginalBehaviour.isFixed("escortFreeJump") then escort.fuel = math.floor(fuel) end
            self.arrivals[id] = { pool = ship.condition.pool, weapons = ship.ai and ship.ai.weapons, fuel = fuel }
        else
            Rules.lose(o.pilot, id, o.capacity(), o.loadShip)
        end
    end
    self:pay()
end

function FlightHiredEscorts:enter(camera)
    local traffic, o = self.traffic, self.options
    for _, id in ipairs(Rules.hiredIds(o.pilot)) do
        if traffic.ai and not traffic.ai:hasRoom() then break end
        local escort, arrival = o.pilot.escorts[id], self.arrivals[id]
        local class = o.loadShip(escort.shipId)
        local heading = o.body.motion.heading
        local x, y = WeaponRules.along(camera.x, camera.y, traffic.random(360) - 1, 49 + traffic.random(50))
        if arrival then x, y = WeaponRules.along(x, y, heading, -FlightAI.arrivalDistance(0)) end
        local ship = { shipId = class.id, class = class, govt = -1, aiType = 6, playerEscort = true, escortId = id,
            fuel = arrival and arrival.fuel or escort.fuel or class.fields.Fuel,
            missionPlacement = { position = Point(x, y), rotation = Angle((heading - 90) % 360) } }
        traffic:spawn({ ship }, camera, arrival ~= nil)
        if arrival then
            DamageRules.setPool(ship.condition, arrival.pool)
            if ship.ai and arrival.weapons then ship.ai.weapons = arrival.weapons end
        end
    end
    self.arrivals = {}
end
