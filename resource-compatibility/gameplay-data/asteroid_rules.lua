-- WP6.33: asteroids in flight. Findings: reverse-engineering/findings/asteroids.md (PowerPC 0x100699D8, 0x10069C30,
-- 0x10061D74, 0x1006A284 and 0x1006AA7C). Distances are pixels, times are 30-a-second steps.
AsteroidRules = { max = 10, margin = 128 }

-- spïn 800 is the small asteroid and spïn 801 the large one. period: steps for each picture of its spin.
AsteroidRules.kinds = {
    [0] = { sprite = 800, frames = 20, period = 4 },
    [1] = { sprite = 801, frames = 30, period = 8 },
}

-- random(n) draws 0 .. n - 1. halfWidth, halfHeight: half the flight view. The original scatters asteroids within
-- half of that plus 64 pixels of the player, moving up to 2 pixels a step on each axis.
function AsteroidRules.create(count, player, halfWidth, halfHeight, random)
    local list = {}
    for index = 1, math.max(0, math.min(AsteroidRules.max, count or 0)) do
        local kind = random(6) == 0 and 1 or 0
        local a = { active = true, kind = kind }
        a.spin = random(20)
        a.turn = random(2) == 0 and 1 or -1
        local width, height = math.floor(halfWidth) + AsteroidRules.margin, math.floor(halfHeight) + AsteroidRules.margin
        a.x = player.x + random(width) - 0.5 * width
        a.y = player.y + random(height) - 0.5 * height
        a.vx, a.vy = (random(400) - 200) * 0.01, (random(400) - 200) * 0.01
        list[index] = a
    end
    return list
end

local function wrap(at, centre, half, size)
    -- Once a whole picture past one edge of the view, it comes back at the other.
    local left = half + at - centre - size / 2
    if left > 2 * half then return centre - half - size / 2 end
    if left < -size then return centre + half + size / 2 end
    return at
end

-- One step. counter: the flight's step counter. width, height: the asteroid's picture. frames: its picture count
-- (a plug-in may bring more or fewer than the original's 20 and 30).
function AsteroidRules.step(a, counter, player, halfWidth, halfHeight, width, height, frames)
    a.x, a.y = a.x + a.vx, a.y + a.vy
    if counter % AsteroidRules.kinds[a.kind].period == 0 then a.spin = a.spin + a.turn end
    a.spin = a.spin % frames
    a.x = wrap(a.x, player.x, halfWidth, width)
    a.y = wrap(a.y, player.y, halfHeight, height)
end

-- Whether the asteroid stops this shot: the test for ships, unless the weapon passes over asteroids (Seeker 0x0001).
function AsteroidRules.stops(a, shot, shotWidth, shotHeight, width, height)
    if shot.weapon.seeker and shot.weapon.seeker % 2 == 1 then return false end
    return WeaponRules.touchesAt(shot, shotWidth, shotHeight, a.x, a.y, width, height)
end
