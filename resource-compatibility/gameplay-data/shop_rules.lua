-- WP6.20 Shops: comparison and buying the most. Port additions on top of the original's shop rules; the
-- prices, refusals and limits are unchanged and always come from OutfitRules, ShipyardRules and
-- CommodityTrade. Standalone LuaJIT; see test_shop_rules.lua.
ShopRules = {}

local band = bit and bit.band or function(a, b)
    local result, place = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then result = result + place end
        a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
    end
    return result
end

-- ModTypes that act once at the purchase (explore, clean the legal record, alter a mission bit).
local oneShot = { [16] = true, [21] = true, [26] = true }

-- An outfit that is gone after it is bought, or acts at the purchase, cannot be stacked: buying the most
-- of it would only spend credits, so Buy Max buys one.
function ShopRules.isOneShot(outfit)
    local fields = outfit.fields
    if band(fields.Flags, OutfitRules.flags.remove) ~= 0 then return true end
    return oneShot[fields.ModType] == true or oneShot[fields.ModType2] == true
end

-- An upper bound on how many of an outfit Buy Max asks for: the outfit's Max, credits and free mass.
-- OutfitRules:transact checks every item against the real rules (gun and turret slots, cargo, mission
-- bits) and stops at the first refusal, so the bound only has to be cheap and never too low.
function ShopRules.buyBound(rules, outfit, pilot, ship)
    local fields = outfit.fields
    if ShopRules.isOneShot(outfit) then return 1 end
    local bound = fields.Max - (pilot.outfits[outfit.id] or 0)
    if fields.Cost > 0 then bound = math.min(bound, math.floor(pilot.credits / fields.Cost)) end
    local mass = OutfitRules.mass(fields)
    if mass > 0 then
        local stats = OutfitRules.shipStats(rules, ship, pilot.outfits)
        bound = math.min(bound, math.floor(stats.freeMass / mass))
    end
    return math.max(0, bound)
end

-- Buys or sells as many as the rules allow. Returns how many moved and what stopped it (nil when the bound
-- was reached with no refusal, as when the outfit's Max is met).
function ShopRules.outfitMax(rules, action, outfitId, pilot, ship, context)
    local outfit = rules.outfits[outfitId]
    if not outfit then return 0, "Unknown outfit" end
    local quantity
    if action == "buy" then
        quantity = ShopRules.buyBound(rules, outfit, pilot, ship)
        if quantity == 0 then return 0, rules:refusal("buy", outfit, pilot, ship, context) end
    else
        quantity = pilot.outfits[outfitId] or 0
        if quantity == 0 then return 0, rules:refusal("sell", outfit, pilot, ship, context) end
    end
    return rules:transact(action, outfitId, pilot, ship, quantity, context)
end

-- Commodities: the most CommodityTrade allows, which is the same rule as a click's lot of ten without the lot.
function ShopRules.commodityQuantity(action, quote, pilot, capacity)
    return CommodityTrade.quantity(action, quote, pilot, capacity, math.huge)
end

-- A row is { label, now, new, change, better } where better is 1, -1 or 0. Numbers are raw so the
-- dialog can format them; text rows have text instead.
local function row(label, now, new, higherIsBetter, unit)
    local change = new - now
    return { label = label, now = now, new = new, change = change, unit = unit,
             better = change == 0 and 0 or ((change > 0) == (higherIsBetter ~= false) and 1 or -1) }
end

local function statRows(now, new)
    return {
        row("Top speed:", now.Speed, new.Speed),
        row("Acceleration:", now.Accel, new.Accel),
        row("Turn rate:", now.Maneuver * 30, new.Maneuver * 30, true, "°/sec"),
        row("Shields:", now.Shield, new.Shield),
        row("Armor:", now.Armor, new.Armor),
        row("Cargo space:", now.Holds, new.Holds, true, "tons"),
        row("Free mass:", now.freeMass, new.freeMass, true, "tons"),
        row("Guns:", now.MaxGun, new.MaxGun),
        row("Turrets:", now.MaxTur, new.MaxTur),
        row("Fuel:", now.Fuel, new.Fuel),
    }
end

-- The shipyard's comparison: the pilot's ship as equipped now against the ship as the pilot would leave
-- with it (its stock loadout plus the outfits that stay on trade). price is what the pilot pays after the
-- trade-in, negative when the trade-in pays more than the new ship costs.
function ShopRules.compareShip(shipyard, newShip, pilot, currentShip)
    local catalog = shipyard.catalog
    local now = OutfitRules.shipStats(catalog, currentShip, pilot.outfits)
    local new = OutfitRules.shipStats(catalog, newShip, shipyard:loadout(newShip, pilot))
    return {
        rows = statRows(now, new),
        cost = newShip.fields.Cost,
        tradeIn = shipyard:tradeIn(pilot, currentShip),
        price = shipyard:price(newShip, pilot, currentShip),
        now = now, new = new,
    }
end

-- The outfitter's comparison: what buying one more of the outfit changes on the ship. Only the stats that
-- change are listed. Whether the purchase would be allowed is the refusal's business, not this one's.
function ShopRules.outfitEffect(rules, outfit, pilot, ship)
    local installed = {}
    for id, count in pairs(pilot.outfits) do installed[id] = count end
    installed[outfit.id] = (installed[outfit.id] or 0) + 1
    local now = OutfitRules.shipStats(rules, ship, pilot.outfits)
    local new = OutfitRules.shipStats(rules, ship, installed)
    local changes = {}
    for _, entry in ipairs(statRows(now, new)) do
        -- Slots and the base ship don't change with an outfit; used slots do.
        if entry.change ~= 0 and entry.label ~= "Guns:" and entry.label ~= "Turrets:" then
            changes[#changes + 1] = entry
        end
    end
    if new.guns ~= now.guns then changes[#changes + 1] = row("Guns used:", now.guns, new.guns, false) end
    if new.turrets ~= now.turrets then changes[#changes + 1] = row("Turrets used:", now.turrets, new.turrets, false) end
    return changes
end

-- "+30", "-5" and "0".
function ShopRules.signed(value)
    value = value >= 0 and math.floor(value + 0.5) or -math.floor(-value + 0.5)
    return (value > 0 and "+" or "") .. tostring(value)
end
