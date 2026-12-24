-- WP6.33: radar static. Findings: reverse-engineering/findings/asteroids.md (PowerPC 0x100554AC).
-- ppat 128-137 are ten green 32 x 32 patterns of static. The game reads them here: the engine can't draw a ppat.
RadarStatic = { first = 128, count = 10, period = 15 }

-- Whether this draw of the radar is static. interference: the system's. boost: the ship's ModType 24 outfits.
-- random(n) draws 0 .. n - 1.
function RadarStatic.roll(interference, boost, random)
    return random(100) + 1 <= (interference or 0) - (boost or 0)
end

local function number(bytes, at, size)
    local value = 0
    for index = at + 1, at + size do value = value * 256 + bytes:byte(index) end
    return value
end

-- A colour pattern (Inside Macintosh, Imaging With QuickDraw, "The Pixel Pattern"). Returns { width, height, colors,
-- rows }, where rows[y][x] is an index into colors and both count from 0, or nil and why.
function RadarStatic.decode(bytes)
    if #bytes < 28 or number(bytes, 0, 2) ~= 1 then return nil, "not a colour pattern" end
    local map, data = number(bytes, 2, 4), number(bytes, 6, 4)
    if #bytes < map + 46 then return nil, "its picture is missing" end
    local rowBytes = number(bytes, map + 4, 2) % 16384
    local height = number(bytes, map + 10, 2) - number(bytes, map + 6, 2)
    local width = number(bytes, map + 12, 2) - number(bytes, map + 8, 2)
    local depth, clut = number(bytes, map + 32, 2), number(bytes, map + 42, 4)
    if depth ~= 1 and depth ~= 2 and depth ~= 4 and depth ~= 8 then return nil, "unknown depth " .. depth end
    if width < 1 or height < 1 or width > 256 or height > 256 or rowBytes * 8 < width * depth
       or #bytes < data + rowBytes * height or #bytes < clut + 8 then return nil, "its size is wrong" end
    local pattern = { width = width, height = height, colors = {}, rows = {} }
    local last = number(bytes, clut + 6, 2)
    if #bytes < clut + 8 + (last + 1) * 8 then return nil, "its colours are missing" end
    -- The table's own numbers count only when its device flag is clear.
    local device = number(bytes, clut + 4, 2) >= 32768
    for index = 0, last do
        local at = clut + 8 + index * 8
        pattern.colors[device and index or number(bytes, at, 2)] = { bytes:byte(at + 3), bytes:byte(at + 5), bytes:byte(at + 7) }
    end
    for y = 0, height - 1 do
        local row = {}
        for x = 0, width - 1 do
            local bit = x * depth
            local byte = bytes:byte(data + y * rowBytes + math.floor(bit / 8) + 1)
            row[x] = math.floor(byte / 2 ^ (8 - depth - bit % 8)) % 2 ^ depth
        end
        pattern.rows[y] = row
    end
    return pattern
end

-- The pattern repeated over width x height, as fill(x, y, run, colour) calls for each run of one colour. Black, and
-- pixels whose colour is missing, are left out.
function RadarStatic.tile(pattern, width, height, fill)
    for y = 0, height - 1 do
        local row, x = pattern.rows[y % pattern.height], 0
        while x < width do
            local index, run = row[x % pattern.width], 1
            while x + run < width and row[(x + run) % pattern.width] == index do run = run + 1 end
            local color = pattern.colors[index]
            if color and color[1] + color[2] + color[3] > 0 then fill(x, y, run, color) end
            x = x + run
        end
    end
end
