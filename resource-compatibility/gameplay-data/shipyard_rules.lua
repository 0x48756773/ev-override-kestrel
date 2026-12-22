-- Ship availability, trade-in and purchase (Override Bible, shïp, spöb, oütf Flags 0x0004).
-- The rules work on decoded records in standalone LuaJIT. ShipyardRules.load is the engine adapter.
-- Needs OutfitRules for stock loadouts and effective stats.
ShipyardRules = {
    shipyardFlag = 0x08,
    -- Override Bible, shïp Cost: "the cost of the new ship minus 25% of the original cost of your current
    -- ship and upgrades".
    tradeInPercent = 25,
    iconSheet = 5100,
    -- Override Bible, shïp TechLevel: ships never offered by a shipyard.
    unavailableTech = 32767,
}
ShipyardRules.__index = ShipyardRules

local band = bit and bit.band or function(a, b)
    local result, place = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then result = result + place end
        a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
    end
    return result
end

-- ships: { [id] = { id, name, fields, shortName, longName, code } }; catalog: the OutfitRules catalog.
function ShipyardRules.new(ships, catalog)
    local rules = setmetatable({ ships = ships, catalog = catalog, ids = {} }, ShipyardRules)
    for id in pairs(ships) do rules.ids[#rules.ids + 1] = id end
    table.sort(rules.ids)
    return rules
end

-- The engine adapter. STR# 5001, 5002 and 5006 hold the shipyard short names, long names and transponder
-- codes by ID - 128 (47 entries, for ships 128-174). Other ships fall back to the resource name.
function ShipyardRules.load(catalog)
    local function strings(id)
        local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", id))
        assert(reader.isValid, "Missing shipyard STR# " .. id)
        local values = {}
        for index = 1, reader:readShort() do values[index] = reader:readPStr() end
        return values
    end
    local short, long, codes = strings(5001), strings(5002), strings(5006)
    local ships = {}
    for _, reference in ipairs(ClassicRecord.references("shïp")) do
        local ship = assert(ClassicRecord.load(reference, OverrideLayouts["shïp"]))
        local slot = ship.id - 127
        ship.shortName = short[slot] or ship.name
        ship.longName = long[slot] or ship.name
        ship.code = codes[slot] or ship.name
        ships[ship.id] = ship
    end
    return ShipyardRules.new(ships, catalog)
end

-- Override Bible: shipyard pictures are PICT 5000+ and ship class descriptions dësc 2000+, by ID - 128.
function ShipyardRules.pictureId(shipId) return 5000 + shipId - 128 end
function ShipyardRules.descriptionId(shipId) return 2000 + shipId - 128 end

function ShipyardRules.hasShipyard(object)
    return band(object.fields.Flags, ShipyardRules.shipyardFlag) ~= 0
end

-- Override Bible, shïp TechLevel and spöb TechLevel and SpecialTech.
function ShipyardRules.techOffered(object, ship)
    local tech, port = ship.fields.TechLevel, object.fields
    return tech <= port.TechLevel or tech == port.SpecialTech1 or tech == port.SpecialTech2
        or tech == port.SpecialTech3
end

function ShipyardRules:isOffered(object, ship, missionState, everything)
    if everything then return true end
    if not ShipyardRules.hasShipyard(object) or not ShipyardRules.techOffered(object, ship) then return false end
    return missionState:allows(ship.fields.MissionBit, -1) == true
end

-- The manual's shipyard screenshot (Documentation PICT 2070) lists Earth's ships in ID order.
function ShipyardRules:offered(object, missionState, everything)
    local list = {}
    for _, id in ipairs(self.ids) do
        local ship = self.ships[id]
        if self:isOffered(object, ship, missionState, everything) then list[#list + 1] = ship end
    end
    return list
end

local function kept(outfit)
    return band(outfit.fields.Flags, OutfitRules.flags.keep) ~= 0
end

-- Outfits flagged 0x0004 stay with the pilot when trading ships.
function ShipyardRules:keptOutfits(pilot)
    local result = {}
    for id, count in pairs(pilot.outfits) do
        if kept(self.catalog.outfits[id]) then result[id] = count end
    end
    return result
end

-- Port choice: the upgrades are the cost of every outfit installed beyond the current ship's stock
-- loadout, less the cost of stock items since sold. Kept outfits move to the new ship, so they don't count.
function ShipyardRules:upgrades(pilot, currentShip)
    local stock = OutfitRules.stockLoadout(self.catalog, currentShip)
    local value = 0
    local ids = {}
    for id in pairs(pilot.outfits) do ids[id] = true end
    for id in pairs(stock) do ids[id] = true end
    for id in pairs(ids) do
        local outfit = self.catalog.outfits[id]
        if not kept(outfit) then value = value + outfit.fields.Cost * ((pilot.outfits[id] or 0) - (stock[id] or 0)) end
    end
    return value
end

function ShipyardRules:tradeIn(pilot, currentShip)
    local value = math.max(0, currentShip.fields.Cost + self:upgrades(pilot, currentShip))
    return math.floor(value * ShipyardRules.tradeInPercent / 100)
end

-- Negative when the trade-in is worth more than the new ship; the pilot is then paid the difference.
function ShipyardRules:price(newShip, pilot, currentShip)
    return newShip.fields.Cost - self:tradeIn(pilot, currentShip)
end

-- The new ship's outfits: its stock loadout plus the outfits kept on trade.
function ShipyardRules:loadout(newShip, pilot)
    local outfits = OutfitRules.stockLoadout(self.catalog, newShip)
    for id, count in pairs(self:keptOutfits(pilot)) do outfits[id] = (outfits[id] or 0) + count end
    return outfits
end

-- Why the ship cannot be bought, or nil. The original's strings are hard-coded and unquoted; these are
-- the port's. context: { object = port, everything = debug offer of every ship }
function ShipyardRules:refusal(newShip, pilot, currentShip, context)
    context = context or {}
    if not context.everything and context.object
       and not self:isOffered(context.object, newShip, pilot.tracker.state, false) then
        return "Not available here."
    end
    local outfits = self:loadout(newShip, pilot)
    local stats = OutfitRules.shipStats(self.catalog, newShip, outfits)
    local stock = OutfitRules.stockLoadout(self.catalog, newShip)
    local keptIds = {}
    for id in pairs(self:keptOutfits(pilot)) do keptIds[#keptIds + 1] = id end
    table.sort(keptIds)
    -- Name the first kept outfit that doesn't fit: over its Max, adding mass to a ship without room, or
    -- needing a gun or turret slot the new ship doesn't have.
    for _, id in ipairs(keptIds) do
        local outfit = self.catalog.outfits[id]
        local fields = outfit.fields
        local turret = band(fields.Flags, OutfitRules.flags.turret) ~= 0
        local gun = not turret and band(fields.Flags, OutfitRules.flags.gun) ~= 0
        if outfits[id] > math.max(fields.Max, stock[id] or 0) or fields.Mass > 0 and stats.freeMass < 0
           or turret and stats.turrets > stats.MaxTur or gun and stats.guns > stats.MaxGun then
            return "No room for your " .. outfit.shortName .. "."
        end
    end
    if CommodityTrade.missionFreeHold(pilot, stats.raw.Holds) < 0 then return "Unload some cargo first." end
    if self:price(newShip, pilot, currentShip) > pilot.credits then return "You can't afford this ship!" end
end

-- Replaces the pilot's ship. Cargo, explored systems, mission bits, price events and the tracker stay.
-- Returns the new ship, or nil and the refusal.
function ShipyardRules:purchase(shipId, pilot, currentShip, context)
    local newShip = self.ships[shipId]
    if not newShip then return nil, "Unknown ship" end
    local refusal = self:refusal(newShip, pilot, currentShip, context)
    if refusal then return nil, refusal end
    local price = self:price(newShip, pilot, currentShip)
    pilot.outfits = self:loadout(newShip, pilot)
    pilot.shipId = newShip.id
    pilot.customShipName = nil
    -- Port choice: a trade-in worth more than the new ship pays the difference, up to the credit limit.
    pilot.credits = math.min(OutfitRules.maxCredits, pilot.credits - price)
    local stats = OutfitRules.shipStats(self.catalog, newShip, pilot.outfits)
    pilot.fuel, pilot.shields, pilot.armor = stats.Fuel, stats.Shield, stats.Armor
    return newShip
end
