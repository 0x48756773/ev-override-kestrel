-- WP6.24. The mission journal: a port addition to Mission Info (DLOG 1012). For an active mission it lists the
-- next stop, where it pays, the deadline, the cargo and the special ships' progress, and the system the map
-- flags for it (WP6.11), which Mission Info's M key opens on the map. Pure rules: the caller supplies names.
MissionJournal = {}

-- mïsn ShipGoal values (Override Bible): the verb and what counts as done.
MissionJournal.goals = {
    [0] = { "Destroy", "destroyed" }, [1] = { "Disable", "disabled" }, [2] = { "Board", "boarded" },
    [3] = { "Escort", nil }, [4] = { "Observe", nil }, [5] = { "Rescue", "boarded" },
    [6] = { "Chase off", "gone" },
}

local function place(galaxy, stellarId)
    local object = stellarId and galaxy.objects[stellarId]
    if not object then return nil end
    local system = galaxy.systems[object.fields.System]
    return system and (object.name .. " in the " .. system.name .. " system") or object.name
end

-- context: galaxy; cargoName(typeId) -> name; today (pilot.days); dateText(day) -> text; carriedTons(instance);
-- flag(instance) -> the system ID the map flags, or nil. view: MissionRules:instanceView; instance: the
-- tracker's instance. Returns { lines = { text, ... }, flagSystem = id or nil }.
function MissionJournal.entry(context, view, instance)
    local galaxy, details, lines = context.galaxy, view.details or {}, {}
    local travel = details.travelId and not details.travelVisited and details.travelId or nil
    local destination = details.destinationId
    local nextStop = travel or destination
    if nextStop then
        lines[#lines + 1] = "Next stop: " .. (place(galaxy, nextStop) or ("stellar " .. nextStop))
        if travel and destination and destination ~= travel then
            lines[#lines + 1] = "Then return to: " .. (place(galaxy, destination) or ("stellar " .. destination))
        end
    end
    local deadline = view.deadlineDay
    if deadline and deadline >= 0 then
        local left = deadline - context.today
        lines[#lines + 1] = ("Deadline: %s (%s)"):format(context.dateText(deadline),
            left > 1 and (left .. " days left") or left == 1 and "1 day left" or left == 0 and "today" or "passed")
    else
        lines[#lines + 1] = "Deadline: none"
    end
    local tons = view.cargoQuantity or 0
    if tons > 0 and view.cargoType and view.cargoType >= 0 then
        local name = context.cargoName(view.cargoType) or "cargo"
        local aboard = context.carriedTons(instance) > 0
        lines[#lines + 1] = ("Cargo: %d %s of %s, %s"):format(tons, tons == 1 and "ton" or "tons", name,
            aboard and "aboard" or "not yet aboard")
    end
    local progress = instance.shipProgress
    local goal = view.mission and view.mission.fields.ShipGoal
    if progress and progress.required > 0 and MissionJournal.goals[goal] then
        local verb, counter = MissionJournal.goals[goal][1], MissionJournal.goals[goal][2]
        local done
        if counter == "gone" then
            done = progress.destroyed + progress.escaped
        elseif counter then
            done = progress[counter]
        end
        local name = view.specialShipName and view.specialShipName ~= "" and (" " .. view.specialShipName) or ""
        lines[#lines + 1] = done and ("Ships: %s%s, %d of %d"):format(verb, name, math.min(done, progress.required),
            progress.required) or ("Ships: %s%s (%d)"):format(verb, name, progress.required)
    end
    local flag = context.flag(instance)
    local system = flag and galaxy.systems[flag]
    if system then lines[#lines + 1] = "Map flag: " .. system.name .. " (M shows it on the map)" end
    return { lines = lines, flagSystem = system and flag or nil }
end
