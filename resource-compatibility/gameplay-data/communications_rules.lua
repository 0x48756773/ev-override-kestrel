CommunicationsRules = { clearanceFrames = 1297, approachRange = 250 }
local Rules = CommunicationsRules
local band = bit.band

function Rules.reply(list, group, pick)
    local id = group >= 38 and list == 3000 and 3001 or list
    local entry = list == 3000 and group >= 38 and group * 5 - 189 or group * 5 + 1
    return id, entry + pick
end

function Rules.stellarRequest(refused, dominated, canBribe)
    if not refused then return 3000, 9 end
    if dominated then return 3002, 4 end
    if canBribe then return 3002, 8, true end
    return 3002, 9
end

-- PowerPC 0x10025074, 68k CODE 1 +0x1C5B4. Random belongs after the sender gates and before the radio check.
function Rules.personHail(fields, state, missionAvailable, random, radioClear)
    if not fields or not fields.HailQuote or fields.HailQuote < 0 or not state.active
        or state.cloaked or state.jumping or state.dying or state.departing then return end
    local flags = fields.Flags or 0
    if state.disabled ~= (band(flags, 0x20) ~= 0) or band(flags, 0x10) ~= 0
        or band(flags, 0x04) ~= 0 and not state.grudge or band(flags, 0x08) ~= 0 and not state.friendly
        or band(flags, 0x800) ~= 0 and state.leaving or band(flags, 0x80) ~= 0 and state.hailed then return end
    local ai = state.playerAI
    if ai == 1 and band(flags, 0x1000) ~= 0 or ai == 2 and band(flags, 0x2000) ~= 0
        or ai > 2 and band(flags, 0x4000) ~= 0 then return end
    if fields.LinkMission > 0 and band(flags, 0x400) ~= 0 and not missionAvailable() then return end
    if random(140) == 0 and radioClear then return fields.HailQuote end
end

function Rules.linkedMission(fields, boarded)
    if fields and (fields.LinkMission or -1) > 0 and (band(fields.Flags or 0, 0x200) ~= 0) == boarded then
        return fields.LinkMission
    end
end

function Rules.consumePerson(flags, boarded, accepted)
    return band(flags, 0x100) ~= 0 and (boarded or accepted)
end

-- PowerPC 0x10015E70, 0x10010F70, 0x10066904. The last digit of an encoded count is the live wave size.
function Rules.defenseStock(raw)
    if raw > 10000 then return math.floor(raw / 10) - 1000 end
    if raw > 1000 then return math.floor(raw / 10) - 100 end
    return math.max(0, raw)
end

function Rules.defenseWave(raw, remaining, live)
    if live > 0 or raw > 1000 then return math.min(remaining, math.max(0, raw % 10 - live)) end
    return remaining
end

function Rules.deployDefense(remaining, slots, launch, fixed)
    for _ = 1, slots do
        local spawned = launch()
        if not fixed or spawned then remaining = remaining - 1 end
    end
    return remaining
end

function Rules.tributeState(pilot, stellar)
    return pilot.tribute and pilot.tribute[stellar.id]
end

function Rules.dominated(pilot, stellar)
    local saved = Rules.tributeState(pilot, stellar)
    return saved ~= nil and saved.days ~= nil
end

function Rules.demandTribute(pilot, stellar, demanded, live)
    local saved = Rules.tributeState(pilot, stellar)
    local remaining = saved and saved.remaining or Rules.defenseStock(stellar.fields.DefCount)
    if saved and saved.days ~= nil then return "release", 0, 0 end
    if (pilot.kills or 0) < 12800 then return "refuse", 1, 0 end
    if not demanded and remaining < 1 and live == 0 then return "surrender", 6, 0 end
    return "defend", 6, live == 0 and Rules.defenseWave(stellar.fields.DefCount, remaining, 0) or 0
end

-- PowerPC 0x10010F70: a demand first cuts the record below the stellar's MinCoolness, then raises legal event 3.
function Rules.tributePenalty(legal, pilot, stellar, events)
    local systemId = stellar.fields.System
    local cap = stellar.fields.MinCoolness - 1
    if legal:record(pilot, systemId) > cap then legal:setRecord(pilot, systemId, cap) end
    for _ = 1, events do legal:event(pilot, systemId, stellar.fields.Govt, "Kill") end
end

-- PowerPC 0x10027830 (the land key): an active mission's travel or return stellar clears the player to land, whatever
-- the legal record.
function Rules.missionLanding(pilot, stellar)
    for _, instance in pairs(pilot.tracker and pilot.tracker.instances or {}) do
        local details = instance.status == "active" and instance.details
        if details and (details.travelId == stellar.id or details.destinationId == stellar.id) then return true end
    end
    return false
end

-- PowerPC 0x1006F150 checks only when traffic enters after a launch or jump.
function Rules.bountyHunter(pilot, random)
    local dominated = 0
    for _, state in pairs(pilot.tribute or {}) do
        if state.days ~= nil then dominated = dominated + 1 end
    end
    return dominated > 0 and random(dominated == 1 and 10 or 5) == 0
end

-- PowerPC 0x1005C438 and 0x1006C044. objectIds gives regeneration its original resource order.
function Rules.tributeDay(pilot, objects, objectIds, random)
    if not pilot.tribute or not next(pilot.tribute) then return end
    for _, id in ipairs(objectIds) do
        local tribute = pilot.tribute[id]
        if tribute and tribute.days ~= nil then
            local fields = objects[id].fields
            tribute.days = tribute.days + 1
            pilot.credits = math.min(0x7fffffff, pilot.credits + math.max(1, fields.TechLevel) * 1000)
            local raw = fields.DefCount
            local cap = raw > 1000 and raw % 1000 or raw
            if tribute.remaining < cap and random(450) == 0 then tribute.remaining = tribute.remaining + 1 end
        end
    end
end

function Rules.stellarCanBribe(government, flags, roll)
    return band(flags, 0x8000) ~= 0
        or roll > 30 and (government < 128 or band(flags, 0x4000) ~= 0)
end

local function limitPrice(price, credits, ceiling)
    local capped = math.min(price, credits * 0.333)
    return math.max(1000, math.min(ceiling, math.floor(capped / 1000) * 1000))
end

function Rules.stellarPrice(credits, flags, random)
    local price = 3000 + 1000 * random(math.max(1, math.floor(credits / 1000000)))
    if band(flags, 0x8000) ~= 0 then price = price * 1.5 end
    return limitPrice(price, credits, 900000)
end

function Rules.shipPrice(credits, flags, random, single)
    local mood = single((80 + random(41)) * 0.01)
    if random(5) == 0 then mood = single(mood - 0.5)
    elseif random(5) == 0 then mood = single(mood + 0.5) end
    local price = 3000 + 1000 * random(math.max(1, math.floor(credits / 2000000)))
    if band(flags, 0x8000) ~= 0 then
        local span = (math.floor(credits / 10000) + 32768) % 65536 - 32768
        price = 10000 + 1000 * random(math.max(1, span))
    end
    return limitPrice(math.floor(single(price * mood)), credits, 20000), mood
end

function Rules.shipCanBribe(government, flags, ai, defender, person, missionBehaviour)
    if defender or person == 510 or missionBehaviour and missionBehaviour % 10 == 0 then return false end
    return government < 128 or band(flags, ai < 3 and 0x2000 or 0x0200) ~= 0
end

function Rules.payment(credits, price, agreed)
    if credits < price then return "short", credits end
    if agreed then return "paid", credits - price end
    return "refused", credits
end

function Rules.stellarClearance(stellar, epoch, frame)
    return { stellar = stellar, epoch = epoch, expires = frame + Rules.clearanceFrames }
end

function Rules.cleared(clearance, stellar, epoch, frame)
    return clearance and clearance.stellar == stellar and clearance.epoch == epoch
        and clearance.expires ~= nil and frame < clearance.expires
end

-- WP6.39: a request that was granted, but whose final clearance waits until the ship is near. It never expires.
function Rules.initialClearance(stellar, epoch)
    return { stellar = stellar, epoch = epoch }
end

function Rules.awaiting(clearance, stellar, epoch)
    return clearance and clearance.stellar == stellar and clearance.epoch == epoch and clearance.expires == nil
end

-- Final clearance is given this close to the stellar, each way. PowerPC 0x10027830.
function Rules.nearStellar(dx, dy)
    return math.abs(dx) < Rules.approachRange and math.abs(dy) < Rules.approachRange
end

-- The answer to a landing request (final = false), and the final clearance. random(n) is from 0. PowerPC 0x10027830.
function Rules.landingReply(final, station, stellar, pilot, random)
    local verb = station and "dock" or "land"
    if not final then
        local text = random(3) == 0 and stellar .. (station and " dockmaster" or " traffic control") .. " reads you"
            or (station and "Docking" or "Landing") .. " request received"
        return text .. (random(2) == 0 and ", " .. pilot or "") .. ". Begin initial approach."
    end
    local choice = random(3)
    local text = choice == 0 and "Cleared to " .. verb .. ", " .. pilot .. ". "
        or choice == 1 and pilot .. ", you’re cleared to " .. verb .. ". " or "You are cleared to " .. verb .. ". "
    return text .. (random(2) == 0 and "Commence final approach." or "Welcome to " .. stellar .. ".")
end

function Rules.paidDeparture(record, tick)
    record.ai, record.goal, record.jump, record.target, record.tick = 1, 2, 1, -1, tick
end

function Rules.haggle(price, roll)
    if roll <= 50 then return math.floor(math.floor(price * 0.75) * 0.01) * 100 end
end

function Rules.moodReply(mood, normal)
    if mood < 0.8 then return 23 end
    if mood > 1.2 then return 24 end
    return normal
end

function Rules.shipReply(state)
    if state.dying then return 1 end
    if state.missionGoal == 0 or state.missionBehaviour == 0 then return 2 end
    if state.missionBehaviour == 1 then return 4 end
    if state.missionGoal == 3 then return 8 end
    if state.hostile or not state.friendly then return 2 end
    if state.escort and state.ai == 5 then return 5 end
    if state.escort and state.ai == 6 then return 4 end
    return 0
end

local unrelatedGoals = { [5] = true, [7] = true, [9] = true, [10] = true, [11] = true, [12] = true }

function Rules.busyForRequest(ship, ships, fixed)
    local goal = ship.goal
    if goal ~= 0 and goal ~= 1 and goal ~= 2 and goal ~= 7 then return true end
    -- 0x10007D64 reads the recipient's target again inside a loop over other ships.
    for slot, other in pairs(ships) do
        if slot > 0 and slot ~= ship.slot and other.present and not unrelatedGoals[other.goal] then
            local target = fixed and other.target or ship.target
            if target == ship.slot then return true end
        end
    end
    return false
end

-- Item 2 of DLOG 1007. The second result, when present, is the service bought.
function Rules.shipRequest(state)
    if state.dying then return 1 end
    if state.dismiss then return 38, "dismiss" end
    if state.hostile then
        if state.bribable then return Rules.moodReply(state.mood, 18), "leave" end
        return 19
    end
    if not state.friendly or state.xenophobic then return 19 end
    if state.busy then return state.ai < 5 and 16 or 22 end
    if not state.enemies then
        if state.fullFuel then return 14 end
        if state.ai >= 5 then return 25 end
        return Rules.moodReply(state.mood, 28), "fuel"
    end
    if not state.canAttack then return 19 end
    if state.ai >= 5 then return 29, "assist" end
    if state.ai == 3 or state.ai == 4 or state.ai == 2 and state.independent and state.slot % 3 == 0 then
        return Rules.moodReply(state.mood, 18), "help"
    end
    return 17
end

function Rules.greeting(resources, government, ai, pick, personQuote, advice, fixedLength)
    local index = government >= 128 and government - 128 or -1
    local offset = pick + (ai < 3 and 0 or 5)
    local line = resources.string(10010 + index * 10 + offset) or resources.list(7000 + index, offset + 1)
    -- Kestrel returns UTF-8. The game's Pascal prefix counted MacRoman characters and strlen included the prefix.
    local length = line and #line - select(2, line:gsub("[\128-\191]", "")) or 0
    if not line or line:sub(1, 1) == "*" or length < 2 or not fixedLength and length == 42 then
        line = resources.list(3000, 46 + pick)
    end
    if advice then line = advice() or line end
    if personQuote and personQuote > 0 then
        return resources.string(12000 + personQuote) or resources.list(7100, personQuote) or line
    end
    return line
end

local scanWarnings = { ", prepare to be scanned.", ", prepare for a cargo inspection.",
    ", hold position for a cargo inspection." }

function Rules.message(resources, kind, names, pick, serious)
    if kind == "cry" then return names.ship .. ": " .. resources.list(5003, pick + 1), 240, "open" end
    if kind == "quote" then
        local quote = resources.string(4999 + pick) or resources.list(7101, pick)
        if quote then
            local line = quote:gsub("<(%u+)>", { OSN = names.ship, PSN = names.playerShip, PN = names.pilot })
            return line, 420, "open"
        end
    elseif kind == "scanMission" then
        return names.ship .. ": " .. names.playerShip .. scanWarnings[pick + 1], 400, "open"
    elseif kind == "scan511" then
        return resources.list(30000, pick + (serious and 4 or 1)), 360, "open"
    elseif kind == "boarded" then
        return names.ship .. ": Fuel transfer complete, " .. names.pilot .. ".", 240, "reply"
    elseif kind == "scan" then
        if serious then return "Your ship has been scanned - mission failed.", 400, "reply" end
        return names.playerShip .. ", your attempt to smuggle illegal cargo through this system has been detected.",
            400, "open"
    end
end

return Rules
