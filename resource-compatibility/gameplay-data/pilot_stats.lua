-- WP6.24. Pilot statistics: a port addition, kept with the pilot (pilot file version 18). The original keeps
-- only the kill count that sets the combat rating (pilot.kills); these are separate counters for the Player
-- Info statistics page and change nothing in play.
PilotStats = {}

-- Counters in save order. seconds: time played, while a pilot is open.
PilotStats.counters = { "boarded", "captured", "earned", "spent", "jumps", "completed", "failed", "aborted",
                        "seconds" }
PilotStats.maximum = 2 ^ 53

function PilotStats.ensure(pilot)
    local stats = pilot.stats
    if not stats then
        stats = { kills = {}, disables = {} }
        for _, name in ipairs(PilotStats.counters) do stats[name] = 0 end
        pilot.stats = stats
    end
    return stats
end

local function bump(value, amount)
    return math.min(PilotStats.maximum, value + amount)
end

function PilotStats.add(pilot, name, amount)
    local stats = PilotStats.ensure(pilot)
    assert(stats[name], "No pilot statistic " .. tostring(name))
    stats[name] = bump(stats[name], amount or 1)
end

-- govt: the ship's government ID, or -1 for independent ships.
function PilotStats.kill(pilot, govt)
    local kills = PilotStats.ensure(pilot).kills
    kills[govt] = bump(kills[govt] or 0, 1)
end

function PilotStats.disable(pilot, govt)
    local disables = PilotStats.ensure(pilot).disables
    disables[govt] = bump(disables[govt] or 0, 1)
end

-- Credits earned and spent come from the balance's movements, so every source counts (trade, missions,
-- bounties, gambling, purchases, fines) without a hook in each. The first look only takes the balance.
function PilotStats.observeCredits(pilot)
    local stats = PilotStats.ensure(pilot)
    local credits = pilot.credits or 0
    local last = stats.lastCredits
    stats.lastCredits = credits
    if not last or credits == last then return end
    if credits > last then
        stats.earned = bump(stats.earned, credits - last)
    else
        stats.spent = bump(stats.spent, last - credits)
    end
end

-- dt: real seconds since the last frame. Whole seconds are kept; the rest carries.
function PilotStats.tick(pilot, dt)
    local stats = PilotStats.ensure(pilot)
    local total = (stats.partSecond or 0) + math.max(0, math.min(dt, 1))
    local whole = math.floor(total)
    stats.partSecond = total - whole
    if whole > 0 then stats.seconds = bump(stats.seconds, whole) end
end

function PilotStats.explored(pilot)
    local count = 0
    for _ in pairs(pilot.explored or {}) do count = count + 1 end
    return count
end

local function sortedKeys(rows)
    local keys = {}
    for key in pairs(rows) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

-- Kills and disables by government, most kills first, then by name. governmentName(id) names a government;
-- -1 is independent.
function PilotStats.byGovernment(pilot, governmentName)
    local stats = PilotStats.ensure(pilot)
    local ids, rows = {}, {}
    for id in pairs(stats.kills) do ids[id] = true end
    for id in pairs(stats.disables) do ids[id] = true end
    for id in pairs(ids) do
        rows[#rows + 1] = { govt = id, name = id == -1 and "Independent" or governmentName(id) or ("Government " .. id),
                            kills = stats.kills[id] or 0, disables = stats.disables[id] or 0 }
    end
    table.sort(rows, function(a, b)
        if a.kills ~= b.kills then return a.kills > b.kills end
        if a.name ~= b.name then return a.name < b.name end
        return a.govt < b.govt
    end)
    return rows
end

function PilotStats.duration(seconds)
    local hours, minutes = math.floor(seconds / 3600), math.floor(seconds / 60) % 60
    return hours > 0 and ("%d h %02d min"):format(hours, minutes) or ("%d min"):format(minutes)
end

local function grouped(n)
    local text = tostring(math.floor(n))
    while true do
        local done
        text, done = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if done == 0 then return text end
    end
end
PilotStats.grouped = grouped

-- The statistics page's lines: { label, value } pairs. days: days since the pilot started.
function PilotStats.lines(pilot, days)
    local stats = PilotStats.ensure(pilot)
    local kills, disables = 0, 0
    for _, n in pairs(stats.kills) do kills = kills + n end
    for _, n in pairs(stats.disables) do disables = disables + n end
    return {
        { "Ships destroyed", grouped(kills) }, { "Ships disabled", grouped(disables) },
        { "Ships boarded", grouped(stats.boarded) }, { "Ships captured", grouped(stats.captured) },
        { "Credits earned", grouped(stats.earned) .. " cr" }, { "Credits spent", grouped(stats.spent) .. " cr" },
        { "Hyperspace jumps", grouped(stats.jumps) }, { "Systems explored", grouped(PilotStats.explored(pilot)) },
        { "Missions completed", grouped(stats.completed) }, { "Missions failed", grouped(stats.failed) },
        { "Missions aborted", grouped(stats.aborted) },
        { "Days in space", grouped(math.max(0, days or 0)) }, { "Time played", PilotStats.duration(stats.seconds) },
    }
end

local function whole(n, min, max)
    return type(n) == "number" and n % 1 == 0 and n >= min and n <= max
end

-- Save lines, before the tracker. Nothing when the pilot has no statistics (an older pilot not yet flown).
function PilotStats.encode(pilot)
    local stats = pilot.stats
    if not stats then return {} end
    local values = {}
    for _, name in ipairs(PilotStats.counters) do
        if not whole(stats[name], 0, PilotStats.maximum) then return nil, "Invalid pilot statistic " .. name end
        values[#values + 1] = ("%d"):format(stats[name])
    end
    local lines = { "stats " .. table.concat(values, " ") }
    local ids = {}
    for id in pairs(stats.kills) do ids[id] = true end
    for id in pairs(stats.disables) do ids[id] = true end
    for _, id in ipairs(sortedKeys(ids)) do
        local k, d = stats.kills[id] or 0, stats.disables[id] or 0
        if not whole(id, -1, 32767) or not whole(k, 0, PilotStats.maximum) or not whole(d, 0, PilotStats.maximum) then
            return nil, "Invalid pilot statistic by government"
        end
        lines[#lines + 1] = ("stats-govt %d %d %d"):format(id, k, d)
    end
    return lines
end

-- Reads one save line into pilot.stats. Returns false for a malformed or repeated line.
function PilotStats.decode(pilot, line)
    if line:match("^stats ") then
        if pilot.stats then return false end
        local values = {}
        for value in line:sub(7):gmatch("%S+") do
            local number = tonumber(value:match("^%d+$"))
            if not number then return false end
            values[#values + 1] = number
        end
        if #values ~= #PilotStats.counters then return false end
        local stats = PilotStats.ensure(pilot)
        for index, name in ipairs(PilotStats.counters) do
            if not whole(values[index], 0, PilotStats.maximum) then pilot.stats = nil return false end
            stats[name] = values[index]
        end
        return true
    end
    local id, k, d = line:match("^stats%-govt (%-?%d+) (%d+) (%d+)$")
    id, k, d = tonumber(id), tonumber(k), tonumber(d)
    local stats = pilot.stats
    if not stats or not whole(id, -1, 32767) or not whole(k, 0, PilotStats.maximum)
        or not whole(d, 0, PilotStats.maximum) or stats.kills[id] or stats.disables[id] or (k == 0 and d == 0) then
        return false
    end
    if k > 0 then stats.kills[id] = k end
    if d > 0 then stats.disables[id] = d end
    return true
end
