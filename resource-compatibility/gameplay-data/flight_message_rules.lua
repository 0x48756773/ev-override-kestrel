-- WP6.34: the messages of a flight: a system's message buoy, arrival, take-off and a new pilot's tips. Texts are the
-- original application's. findings/flight-messages.md
FlightMessageRules = {
    -- The tips' state (PowerPC 0x10080F50 points to it). Below 3 the pilot is still being shown round.
    start = -3, waiting = -2, launched = -1, done = 0x7fff,
    period = 60, -- steps between two looks at the tips
    tipFrames = 512, messageFrames = 240, buoyFrames = 480, warningFrames = 360,
    -- Squared distances from the system's centre.
    farOut = 2000000, veryFar = 5000000,
}

local arrivals = { "Entering the ", "Jumping into the ", "Arriving in the " }
local departures = { "Launching from ", "Blasting off from ", "Taking off from ", "Leaving ", "Departing " }

-- random(n) is from 0. PowerPC 0x10027830. date is nil for a pilot whose file has none (a port case).
function FlightMessageRules.arrival(name, date, hasStellar, random)
    return arrivals[random(3) + 1] .. name .. " system" .. (date and " on " .. date or "") .. "." .. (hasStellar and "" or " No stellar objects present.")
end

function FlightMessageRules.departure(name, date, random)
    return departures[random(5) + 1] .. name .. (date and " on " .. date or "") .. "."
end

-- PowerPC 0x1005D0D0: STR resource Message + 999 (a plug-in's), else string Message of STR# 1000. nil when neither has any.
function FlightMessageRules.buoy(message, single, listed)
    if not message or message < 1 then return end
    local text = single(message + 999) or listed(1000, message)
    return text and text ~= "" and text or nil
end

-- A pilot who has just been made: the original sets the tips going there (0x10045B9C) and off on every other start.
function FlightMessageRules.isNew(pilot)
    if pilot.days ~= 0 or pilot.portId then return false end
    for id in pairs(pilot.explored) do if id ~= pilot.systemId then return false end end
    return true
end

-- One look at the tips. stellar: the system's first stellar as { name, station }, or nil. distance: squared, from the
-- centre. keys: the names of the land, map and jump keys. Returns the new state and the tip to show, if any.
function FlightMessageRules.tip(state, stellar, distance, keys)
    local text
    if state >= 2 then return state end
    if state == FlightMessageRules.start then
        if stellar then
            text = "Welcome to EV Override - it would be a good idea to start by " .. (stellar.station and "docking at " or "landing on ")
                .. stellar.name .. " and checking out the prices. Hit ‘" .. keys.land
                .. "’ to request landing clearance, then hit it again to land."
        end
        state = FlightMessageRules.waiting
    elseif state == FlightMessageRules.launched then
        if stellar then
            text = "Now you should probably hyperspace to another system. Hit ‘" .. keys.map
                .. "’ to access the map, select a nearby system, then move outward and hit ‘" .. keys.jump .. "’ to begin your jump."
        end
        state = 0
    end
    if distance > FlightMessageRules.farOut and state <= 0 then
        text, state = "You’re well beyond safe hyperspace range - you can initiate hyperjump at any time.", 1
    elseif distance > FlightMessageRules.veryFar and state == 1 then
        text, state = "There’s nothing to find out here - if you want to get to another system, you’ll have to access the map, "
            .. "set a hyperdrive destination, and start your jump.", 2
    end
    return state, text
end

FlightMessageRules.noDestination = "You have to select a destination before you can start a hyperspace jump."
FlightMessageRules.noFuel = "Insufficient fuel for hyperspace jump." -- the original has "Insufficent"
FlightMessageRules.tooClose = "Can’t initiate hyperspace jump - not yet far enough away from system center."
FlightMessageRules.timeLimit = "Time limit exceeded - mission failed."

-- What the Jump key says when it can't start a jump, and for how long. reason: "destination", "fuel" or "close".
-- PowerPC 0x10027830: a pilot who is still being shown round hears about the destination and not about the fuel, and
-- every other pilot the other way round. Nothing at all is said in the other cases.
function FlightMessageRules.jumpRefusal(state, reason)
    if reason == "close" then return FlightMessageRules.tooClose, FlightMessageRules.warningFrames end
    if reason == "destination" and state < 3 then return FlightMessageRules.noDestination, FlightMessageRules.warningFrames end
    if reason == "fuel" and state >= 3 then return FlightMessageRules.noFuel, FlightMessageRules.messageFrames end
end

-- WP6.38: what the Land key says when the ship can't land yet. blocker: Spaceport.approach's. PowerPC 0x10027830.
function FlightMessageRules.landing(blocker, stellar)
    local station = stellar and math.floor(stellar.fields.Flags / 16) % 2 == 1
    local where = station and "dock at this station." or "land on this planet."
    if blocker == "Move closer" then return "You’re too far away to " .. where, FlightMessageRules.warningFrames end
    if blocker == "Brake to land" then return "You’re moving too quickly to " .. where, FlightMessageRules.warningFrames end
    if blocker == "Landing unavailable" then
        return "Your ship is unable to " .. (station and "dock at " or "land on ") .. stellar.name .. ". The "
            .. (station and "station’s hull integrity is too unstable." or "planet’s environment is too hostile."), 250
    end
end

-- Cargo picked up from a mission's ship. The original has "retreived".
function FlightMessageRules.retrieved(cargo)
    return "You retrieved the " .. cargo .. " from this ship."
end
