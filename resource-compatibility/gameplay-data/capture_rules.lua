CaptureRules = {
    escortLimit = 6,
    choice = { [1] = "take", [2] = "escort" },
    messages = {
        failed = "Your attempt to capture this ship was unsuccessful.",
        limit = "You already have your maximum number of escorts.",
        escort = "You assigned this ship to your fleet of escorts.",
        cancel = "You decided not to capture this ship after all.",
        take = "You retained your old ship as an escort.",
        noSlot = "You were unable to retain your old ship as an escort.",
        noRoom = "Your cargo or retained outfits won't fit after the swap.",
    },
}

function CaptureRules.isEscort(ship)
    return ship.playerEscort and ship.aiType == 6 and not (ship.missionShip or ship.mission)
        and CombatPanelRules.present(ship)
end

function CaptureRules.attempt(odds, derelict, random, countEscorts)
    if derelict then odds = -1 end
    if random(100) > odds or odds < 1 then return "failed" end
    if random(10) == 0 then return "destruct" end
    if countEscorts() >= CaptureRules.escortLimit then return "limit" end
    return "choice"
end

-- Item 6 cancels the rename. An empty name is accepted by the original text dialog.
function CaptureRules.rename(action, name)
    if action == "cancel" then return nil, CaptureRules.messages.cancel end
    if action == "ok" and PilotSave.validShipName(name) then return name end
end

function CaptureRules.escortRecord(shipId, shields, armor, fuel)
    return { kind = "captured", shipId = shipId, shields = shields, armor = armor, fuel = math.floor(fuel) }
end

function CaptureRules.addEscort(pilot, escort, loadShip)
    local id = 1
    while pilot.escorts[id] do id = id + 1 end
    pilot.escorts[id] = escort
    local hold, problem = PilotSave.refreshEscortHold(pilot, loadShip)
    if not hold then
        pilot.escorts[id] = nil
        return nil, problem
    end
    return id
end

-- PowerPC 0x1006CC60, capture branch. The old hull and its cargo remain in
-- the fleet, whose commodity hold is shared in the port.
function CaptureRules.swap(pilot, oldShip, target, name, shipyard, loadShip, random)
    local newShip = target.class
    local outfits = shipyard:loadout(newShip, pilot)
    local stats = OutfitRules.shipStats(shipyard.catalog, newShip, outfits)
    local former = oldShip.fields
    local cargo = {}
    for id, tons in pairs(pilot.cargo) do cargo[id] = tons end
    for id, tons in pairs(target.cargo or {}) do cargo[id] = (cargo[id] or 0) + tons end
    local capacity = { cargo = cargo, missionTons = pilot.missionTons,
        escortHolds = pilot.escortHolds + math.abs(former.Holds) }
    if stats.freeMass < 0 or CommodityTrade.missionFreeHold(capacity, stats.Holds) < 0 then
        return nil, CaptureRules.messages.noRoom
    end
    for id, count in pairs(outfits) do
        local outfit = shipyard.catalog.outfits[id].fields
        if count > outfit.Max then
            local stock = OutfitRules.stockLoadout(shipyard.catalog, newShip)
            if count > (stock[id] or 0) then return nil, CaptureRules.messages.noRoom end
        end
    end
    -- The original rolls with the new class and the old outfit counts, then
    -- clamps in the next player step. Publish the clamped value for saving.
    -- bugs.md captureFuelRoll: the fix rolls with the rebuilt loadout.
    local fuelLimit = OriginalBehaviour.isFixed("captureFuelRoll") and stats.Fuel
        or OutfitRules.shipStats(shipyard.catalog, newShip, pilot.outfits).Fuel
    local rosterId = CaptureRules.addEscort(pilot,
        CaptureRules.escortRecord(oldShip.id, 0, former.Armor, former.Fuel), loadShip)
    if not rosterId then return nil, CaptureRules.messages.noSlot end
    pilot.shipId, pilot.customShipName = newShip.id, name
    pilot.outfits, pilot.cargo = outfits, cargo
    pilot.fuel = fuelLimit > 0 and math.min(stats.Fuel, random(fuelLimit)) or 0
    pilot.shields, pilot.armor = 0, stats.Armor
    return rosterId
end

return CaptureRules
