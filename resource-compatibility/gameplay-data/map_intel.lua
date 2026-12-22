-- WP6.19. The map uses only the pilot's snapshots for facilities, stock and prices.
MapIntel = {}
MapIntel.services = {
    { "exchange", "Exchange" }, { "outfitter", "Outfitter" }, { "shipyard", "Shipyard" },
    { "bar", "Bar" }, { "missions", "Mission Computer" }, { "refuel", "Refuel" }, { "repair", "Repair" },
}
MapIntel.kinds = { "outfit", "ship", "price" }

function MapIntel.visit(pilot, id, services)
    pilot.mapIntel = pilot.mapIntel or {}
    local row = pilot.mapIntel[id] or { outfit = {}, ship = {}, price = {} }
    local mask = 0
    for index, service in ipairs(MapIntel.services) do
        if services[service[1]] then mask = mask + 2 ^ (index - 1) end
    end
    row.services = mask
    pilot.mapIntel[id] = row
end

function MapIntel.serviceNames(row)
    local result = {}
    for i, service in ipairs(MapIntel.services) do
        if math.floor(row.services / 2 ^ (i - 1)) % 2 == 1 then result[#result + 1] = service[2] end
    end
    return result
end

function MapIntel.observeStock(pilot, id, kind, list)
    local row = pilot.mapIntel and pilot.mapIntel[id]
    if not row then return end
    local stock = {}
    for _, item in ipairs(list) do stock[item.id] = true end
    local old, changed = row[kind], false
    for key in pairs(stock) do if not old[key] then changed = true end end
    for key in pairs(old) do if not stock[key] then changed = true end end
    row[kind] = stock
    return changed
end

function MapIntel.observePrices(pilot, id, quotes, commodities)
    local row = pilot.mapIntel and pilot.mapIntel[id]
    if not row then return false end
    local prices, changed = {}, false
    for _, quote in ipairs(quotes) do
        if quote.action ~= "buy" then
            local base = commodities[quote.commodity]
            local high = base and quote.price >= math.floor(base.basePrice * 1.25)
                or not base and quote.status == "High"
            local latest = { price = quote.price, day = pilot.days, high = high }
            local previous = row.price[quote.commodity]
            if not previous or previous.price ~= latest.price or previous.day ~= latest.day or previous.high ~= latest.high then
                changed = true
            end
            prices[quote.commodity] = latest
        end
    end
    for commodity in pairs(row.price) do if not prices[commodity] then changed = true end end
    row.price = prices
    return changed
end

local function distance(from, to)
    local x, y = to.fields.xPos - from.fields.xPos, to.fields.yPos - from.fields.yPos
    return x * x + y * y
end

-- Jumps from the current system over hyperspace links between systems the map shows the player.
local function jumps(galaxy, known, currentId)
    local result, queue, first = { [currentId] = 0 }, { currentId }, 1
    while queue[first] do
        local id = queue[first]
        first = first + 1
        for _, link in ipairs(galaxy.systems[id].links or {}) do
            local next = link.systemId
            if known[next] and result[next] == nil and galaxy.systems[next] then
                result[next] = result[id] + 1
                queue[#queue + 1] = next
            end
        end
    end
    return result
end

-- Nearest by jumps; ties, and places the known lanes don't reach, by straight-line distance.
function MapIntel.nearest(galaxy, known, intel, currentId, kind, itemId)
    local current, best = galaxy.systems[currentId], nil
    local hops = jumps(galaxy, known, currentId)
    for id, row in pairs(intel or {}) do
        local object = galaxy.objects[id]
        local sys = object and galaxy.systems[object.fields.System]
        local listed = row[kind][itemId]
        if sys and known[sys.id] == "explored" and listed and (kind ~= "price" or listed.high) then
            local hop, range = hops[sys.id] or math.huge, distance(current, sys)
            if not best or hop < best.jumps or (hop == best.jumps and (range < best.range
                or (range == best.range and id < best.portId))) then
                best = { portId = id, systemId = sys.id, range = range, jumps = hop,
                         quote = kind == "price" and listed or nil }
            end
        end
    end
    return best
end

function MapIntel.matches(name, query)
    return name:lower():find(query:lower(), 1, true) ~= nil
end

function MapIntel.search(galaxy, known, intel, query)
    local results = {}
    if query == "" then return results end
    for id, state in pairs(known) do
        local name = galaxy.systems[id].name
        if state == "explored" and MapIntel.matches(name, query) then
            results[#results + 1] = { systemId = id, label = name, id = id }
        end
    end
    for id, object in pairs(galaxy.objects) do
        local charted = object.fields.Flags % 2 == 1
        if (charted or (intel and intel[id])) and known[object.fields.System] == "explored"
            and MapIntel.matches(object.name, query) then
            results[#results + 1] = { systemId = object.fields.System, portId = id,
                label = object.name .. " (" .. galaxy.systems[object.fields.System].name .. ")", id = id }
        end
    end
    table.sort(results, function(a, b)
        if a.label ~= b.label then return a.label < b.label end
        return a.id < b.id
    end)
    return results
end

function MapIntel.pan(x, y, dx, dy, zoom)
    return x + dx / zoom, y + dy / zoom
end

function MapIntel.wheel(remainder, delta)
    local sum = remainder + delta
    local steps = sum < 0 and math.ceil(sum) or math.floor(sum)
    return math.max(-4, math.min(4, steps)), sum - steps
end

local function ids(rows, maximum)
    if type(rows) ~= "table" then return end
    local ordered = {}
    for id in pairs(rows) do
        if type(id) ~= "number" or id % 1 ~= 0 or id < 0 or id > maximum then return end
        ordered[#ordered + 1] = id
    end
    table.sort(ordered)
    return ordered
end

local function valid(row)
    return type(row) == "table" and type(row.services) == "number" and row.services % 1 == 0
        and row.services >= 0 and row.services < 2 ^ #MapIntel.services
end

local function whole(n, min, max)
    return type(n) == "number" and n % 1 == 0 and n >= min and n <= max
end

-- Save records go before the tracker. Sort both levels so checksums and backups stay deterministic.
function MapIntel.encode(intel, day)
    local lines, ports = {}, ids(intel, 32767)
    if not ports then return nil, "Invalid map ports" end
    for _, port in ipairs(ports) do
        local row = intel[port]
        if not valid(row) then return nil, "Invalid map services" end
        lines[#lines + 1] = ("map-port %d %d"):format(port, row.services)
        for _, kind in ipairs(MapIntel.kinds) do
            local sorted = ids(row[kind], 32767)
            if not sorted then return nil, "Invalid map list" end
            for _, id in ipairs(sorted) do
                local entry = row[kind][id]
                if kind == "price" then
                    if not whole(id, 1, 255) or type(entry) ~= "table" or not whole(entry.price, 1, 0x7fffffff)
                        or not whole(entry.day, 0, day) or type(entry.high) ~= "boolean" then
                        return nil, "Invalid observed price"
                    end
                    lines[#lines + 1] = ("map-price %d %d %d %d %d"):format(port, id, entry.price, entry.day,
                        entry.high and 1 or 0)
                else
                    if entry ~= true then return nil, "Invalid map stock" end
                    lines[#lines + 1] = ("map-%s %d %d"):format(kind, port, id)
                end
            end
        end
    end
    return lines
end

function MapIntel.decode(intel, line, galaxy, days)
    local kind, port, id, data = line:match("^map%-(%a+) (%d+) (%d+)(.*)$")
    port, id = tonumber(port), tonumber(id)
    if not port or not id or not whole(port, 0, 32767) or not whole(id, 0, 32767) then return false end
    if kind == "port" then
        if data ~= "" or not galaxy.objects[port] or intel[port] or id >= 2 ^ #MapIntel.services then return false end
        intel[port] = { services = id, outfit = {}, ship = {}, price = {} }
        return true
    end
    local row = intel[port]
    if not row or (kind ~= "outfit" and kind ~= "ship" and kind ~= "price") or row[kind][id] then return false end
    if kind == "price" then
        local price, day, high = data:match("^ (%d+) (%d+) ([01])$")
        price, day = tonumber(price), tonumber(day)
        if not whole(price, 1, 0x7fffffff) or not whole(day, 0, days) or not whole(id, 1, 255) then return false end
        row.price[id] = { price = price, day = day, high = high == "1" }
    else
        if data ~= "" then return false end
        row[kind][id] = true
    end
    return true
end

MapRoute = {}

-- A hyperspace hop: the target must be a visible link of the origin.
function MapRoute.linked(galaxy, fromId, toId, missionState)
    local from = galaxy.systems[fromId]
    if not from then return false end
    for _, link in ipairs(from.links) do
        if link.systemId == toId then return Galaxy.isVisible(galaxy.systems[toId], missionState) end
    end
    return false
end

-- Override manual, "Exploring": clicking a bordering system makes it the destination, and shift-clicking
-- systems in order plans a route. Returns the new route, or nil when the click does not change it.
function MapRoute.afterClick(galaxy, currentId, route, targetId, extend, missionState)
    if extend then
        local last = route[#route] or currentId
        if targetId ~= last and MapRoute.linked(galaxy, last, targetId, missionState) then
            local extended = {}
            for index, id in ipairs(route) do extended[index] = id end
            extended[#extended + 1] = targetId
            return extended
        end
        return nil
    end
    if MapRoute.linked(galaxy, currentId, targetId, missionState) then return { targetId } end
    return nil
end

function MapRoute.nextDestination(galaxy, currentId, destination, missionState)
    local choices = {}
    local index = 0
    for _, link in ipairs(galaxy.systems[currentId].links) do
        if Galaxy.isVisible(galaxy.systems[link.systemId], missionState) then
            choices[#choices + 1] = link.systemId
            if link.systemId == destination then index = #choices end
        end
    end
    if #choices > 0 then return choices[index % #choices + 1] end
end
