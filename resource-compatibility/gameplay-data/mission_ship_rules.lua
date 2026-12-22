-- WP5.1, PowerPC 0x1004ADF8, 0x10049C5C, 0x1005174C, 0x10064B58, 0x10066904 and 0x1004EAD4.
MissionShipRules = { roaming = -6 }
local Rules = MissionShipRules
local band = bit.band

local function governmentMatches(legal, selector, government, auxiliary)
    local id, kind = MissionRules.governmentSelector(selector)
    if not kind then return false end
    if kind == "government" then return government == id end
    if kind == "notGovernment" then return government ~= id end
    if government < 128 or not legal:government(id) then return false end
    local same = government == id
    local allies = legal:isAlly(id, government) or legal:isAlly(government, id)
    local enemies = legal:isEnemy(id, government) or legal:isEnemy(government, id)
    if kind == "ally" then
        if not auxiliary then return not same and allies end
        if same then return true end
        local src, dst = legal:government(id), legal:government(government)
        return src and dst and src.fields.Ally >= 128 and dst.fields.Ally >= 128 and allies
    end
    if kind == "enemy" then
        return not same and (enemies or auxiliary and legal:hasFlag(id, "xenophobic") and not allies)
    end
    return false
end

-- ShipSyst resolves once, at acceptance. Route IDs are the resolved stellars before tracker compaction.
function Rules.resolveMain(galaxy, legal, selector, acceptedSystem, travelId, returnId, state, random)
    if selector == -1 then return acceptedSystem end
    if selector == Rules.roaming then return selector end
    if selector == -3 or selector == -4 then
        local stellarId = returnId
        if selector == -3 then stellarId = travelId end
        local stellar = galaxy.objects[stellarId]
        return stellar and stellar.fields.System
    end
    if selector >= 128 and selector <= 1127 then return galaxy.systems[selector] and selector end

    local candidates = {}
    if selector == -5 then
        local origin = galaxy.systems[acceptedSystem]
        for _, link in ipairs(origin and origin.links or {}) do
            if Galaxy.isVisible(galaxy.systems[link.systemId], state) then candidates[#candidates + 1] = link.systemId end
        end
    else
        -- The caller in 0x1004ADF8 skips the -2 branch of 0x10049C5C. A random-system mission must still spawn.
        for _, id in ipairs(galaxy.systemIds) do
            local system = galaxy.systems[id]
            if Galaxy.isVisible(system, state) and (selector == -2 or governmentMatches(legal, selector, system.fields.Govt, false)) then
                candidates[#candidates + 1] = id
            end
        end
    end
    if #candidates > 0 then return candidates[random(#candidates)] end
end

-- Auxiliary selectors remain live instead of picking one system at acceptance (0x1005174C).
function Rules.auxEligible(galaxy, legal, selector, system, travelId, returnId)
    if selector == -1 or selector == Rules.roaming then return true end
    if selector == -2 or selector == -3 then
        local stellarId = returnId
        if selector == -2 then stellarId = travelId end
        local stellar = galaxy.objects[stellarId]
        return stellar ~= nil and stellar.fields.System == system.id
    end
    if selector >= 128 and selector <= 1127 then return selector == system.id end
    if selector >= 5000 and selector < 10000 then
        local origin = galaxy.systems[128 + selector - 5000]
        if not origin then return false end
        if origin.id == system.id then return true end
        for _, link in ipairs(origin.links) do if link.systemId == system.id then return true end end
        return false
    end
    return governmentMatches(legal, selector, system.fields.Govt, true)
end

function Rules.newProgress(fields, resolvedSystem)
    local count = math.max(0, fields.ShipCount or 0)
    return { system = resolvedSystem, required = count, remaining = count, spawned = 0,
        destroyed = 0, disabled = 0, boarded = 0, escaped = 0, lostUnboarded = false, observed = false,
        targets = {}, auxLost = 0 }
end

function Rules.mainDelay(fields, random)
    return fields.ShipBehav > 8 and 99 + random(100) or nil
end

function Rules.auxDelay(random)
    return 69 + random(70)
end

function Rules.inMainSystem(progress, systemId)
    return progress.system == Rules.roaming or progress.system == systemId
end

-- Entry ships are 0x10064B58. Delayed waves are 0x10066904. live counts only this instance's main ships.
-- A full ship table delays the missing launches without deleting them from the mission.
function Rules.mainWave(fields, progress, systemId, delayed, live)
    if not Rules.inMainSystem(progress, systemId) and (not delayed or live == 0) then return 0 end
    if delayed or progress.system == Rules.roaming and fields.ShipBehav % 10 == 1 then
        return math.max(0, progress.remaining - live)
    end
    return progress.remaining
end

function Rules.auxWave(fields, reserve, present)
    if fields.AuxShipDude < 128 then return 0 end
    local infinite = band(fields.Flags, MissionRules.flags.infiniteAux) ~= 0
    if infinite or not OriginalBehaviour.isFixed("missionAuxReserve") then return math.max(0, reserve - present) end
    return math.max(0, reserve)
end

-- The adapter emits these events once per physical main ship and owns their persistence.
function Rules.note(progress, event, boarded)
    if event == "spawned" or event == "disabled" or event == "boarded" then
        progress[event] = progress[event] + 1
    elseif event == "destroyed" or event == "escaped" then
        progress[event], progress.remaining = progress[event] + 1, math.max(0, progress.remaining - 1)
        if event == "destroyed" and not boarded then progress.lostUnboarded = true end
    end
end

Rules.targetFlags = { disabled = 1, boarded = 2, destroyed = 4, escaped = 8 }

function Rules.noteTarget(progress, target, event)
    local value, flag = progress.targets[target] or 0, Rules.targetFlags[event]
    if band(value, flag) ~= 0 or value >= 4 then return false end
    progress.targets[target] = value + flag
    Rules.note(progress, event, band(value, 2) ~= 0)
    return true
end

-- Ship-goal readiness feeds the existing cargo, arrival and return-stellar gates. It is not the payout.
function Rules.goalState(goal, progress, systemId, present)
    local count = progress.required
    if goal == -1 or count == 0 then return "ready" end
    if goal == 3 and (progress.destroyed > 0 or progress.disabled > 0) then return "failed" end
    if goal == 1 and progress.destroyed > 0 then return "failed" end
    if (goal == 2 or goal == 5) and progress.lostUnboarded then return "failed" end
    -- Credit resolved ships across arrivals even when the original resets the delayed wave's spawn counter.
    if math.max(progress.spawned, progress.destroyed + progress.escaped + present) < count
       and not progress.observed then return "pending" end
    if goal == 0 and progress.destroyed >= count
        or goal == 1 and progress.disabled >= count
        or (goal == 2 or goal == 5) and progress.boarded >= count
        or goal == 3 and present > 0
        or goal == 6 and progress.destroyed + progress.escaped >= count then return "ready" end
    if goal == 4 then
        -- 0x1004EAD4 compares the count with the numeric system index. The encounter, not the ID, proves observation.
        if present > 0 and Rules.inMainSystem(progress, systemId) then progress.observed = true end
        if progress.observed then return "ready" end
    end
    return "pending"
end

-- The AI consumes 0-based mission records; traffic, pilot saves and communications retain instance IDs.
-- Sorting by instance ID gives repeatable slots. An offer can be accepted again with a different instance ID.
function Rules.aiSlots(instances, catalog)
    local ids, slots, records = {}, {}, {}
    for id, instance in pairs(instances) do
        if instance.status == "active" and instance.details and catalog[instance.mission] then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for i, id in ipairs(ids) do
        local instance = instances[id]
        local fields = catalog[instance.mission].fields
        local slot = i - 1
        local scanGovernment = fields.ScanGovt or -1
        local progress = instance.shipProgress
        slots[id] = slot
        records[slot] = { active = true, shipGoal = fields.ShipGoal or -1, behaviour = fields.ShipBehav or -1,
            scanGovt = scanGovernment >= 128 and scanGovernment - 128 or -1,
            scanFlag = (instance.details.cargoTypeId or -1) >= 0,
            word0E = progress and progress.system == Rules.roaming and -6 or -1,
            word06 = progress and progress.remaining or math.max(0, fields.ShipCount or -1),
            word36 = progress and progress.escaped or 0 }
    end
    return slots, records
end

return Rules
