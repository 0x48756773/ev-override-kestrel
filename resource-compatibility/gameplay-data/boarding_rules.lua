BoardingRules = {}

local function trunc(value)
    return value < 0 and math.ceil(value) or math.floor(value)
end

BoardingRules.messages = {
    target = "You can't board this ship.",
    speed = "You're moving too fast to board this ship.",
    distance = "You're not close enough to board this ship.",
    destruct = "Oops! You tripped this ship's security self-destruct mechanism.",
}

-- Positions and velocities are in the simulation's units, headings in degrees.
function BoardingRules.check(player, target, pickupFits)
    local messages = BoardingRules.messages
    if not target then return false, nil, "selection" end
    if not target.present or target.boarded or not target.disabled or target.system ~= player.system
        or target.personMarker == 511 or player.dying then
        return false, messages.target, "target"
    end
    local p, t = player.motion, target.motion
    if math.abs(p.vx - t.vx) > 0.5 or math.abs(p.vy - t.vy) > 0.5 then
        return false, messages.speed, "speed"
    end
    if math.abs(p.x - t.x) > target.width / 2 or math.abs(p.y - t.y) > target.height / 2 then
        return false, messages.distance, "distance"
    end
    local direct = math.abs(p.heading - t.heading)
    local opposite = math.abs(p.heading - (t.heading + 180) % 360)
    if OriginalBehaviour.isFixed("boardHeadingWrap") then
        direct, opposite = math.min(direct, 360 - direct), math.min(opposite, 360 - opposite)
    end
    if direct >= 31 and opposite >= 31 then return false, nil, "heading" end
    if pickupFits == false then return false, messages.target, "pickup" end
    return true
end

function BoardingRules.disposition(personMarker, missionShip, missionAllowsPlunder)
    if personMarker == 510 then return not missionShip, false end
    local plunder = personMarker ~= 511 and (not missionShip or missionAllowsPlunder == true)
    return plunder, plunder
end

-- FUN_1005EA80 compares a weapon's AmmoType index with the ammo slot.
-- The port identifies those slots by resource ID. Fighter classes in AmmoType
-- start at 128 and lie outside the range of slots considered by plunder.
function BoardingRules.ammoTypes(installedWeapons, catalog)
    local types = {}
    for id, count in pairs(installedWeapons) do
        local weapon = catalog[id]
        local index = weapon and weapon.fields.AmmoType
        if count > 0 and index and index >= 0 and index < 64 then types[128 + index] = true end
    end
    return types
end

-- All random callbacks use the original's zero-based Random(n) convention.
function BoardingRules.loot(class, booty, personCredits, ammunition, acceptsAmmo, random)
    booty = booty or 0
    local moneyBooty = math.floor(booty / 64) % 2 == 1
    local x = moneyBooty and 0.025 * trunc(class.Cost / 1000) or 0.5 * trunc((personCredits or 0) / 1000)
    if x > 2 then x = x + random(trunc(x)) end
    local loot = { credits = math.max(moneyBooty and 1000 or 0, trunc(x * 1000)), cargo = 0, ammo = 0 }
    local halfHold = trunc(class.Holds / 2)
    if booty % 64 > 0 and halfHold > 0 then
        local cargo
        repeat cargo = random(7) until math.floor(booty / 2 ^ cargo) % 2 == 1 and cargo < 6
        loot.commodity, loot.cargo = cargo + 1, halfHold + random(halfHold)
    end
    local candidates = {}
    for id = 128, 191 do
        if (ammunition[id] or 0) > 0 and acceptsAmmo(id) then candidates[id] = ammunition[id] end
    end
    if next(candidates) then
        local id
        repeat id = 128 + random(64) until candidates[id]
        loot.weapon, loot.ammo = id, candidates[id]
    end
    local tens = trunc(class.Fuel / 10)
    loot.fuel = tens > 0 and 10 * random(tens) or 0
    return loot
end

function BoardingRules.captureOdds(playerCrew, targetCrew, escorts, installed, outfits, random)
    local crew = math.max(1, playerCrew)
    for _, escort in ipairs(escorts) do
        local class = escort.class
        if escort.present and escort.playerLeader and escort.aiType == 6 and not escort.missionShip
            and class.Crew > 9 and class.InherentAI > 2 then
            crew = crew + trunc(class.Crew / 10)
        end
    end
    for id, count in pairs(installed) do
        local fields = outfits[id].fields
        if fields.ModType == 25 then crew = crew + fields.ModVal * count end
        if fields.ModType2 == 25 then crew = crew + fields.ModVal2 * count end
    end
    local odds = trunc(100 * crew / (15 * math.max(1, targetCrew))) + 10 - random(21)
    return math.max(1, math.min(75, odds))
end

local factors = { cargo = 2, credits = 1.25, ammo = 2, fuel = 1.5 }

function BoardingRules.startChance(random)
    return 15 + random(26)
end

function BoardingRules.takeChance(chance, item, random)
    chance = trunc(chance * factors[item])
    return chance, random(100) <= chance
end

return BoardingRules
