-- WP6.12 difficulty levels (agreed 2026-12-21). Normal is the original's numbers exactly, and every
-- hook below returns its input unchanged on Normal. The level is saved with the pilot (pilot.difficulty; nil means
-- Normal). Strict Play is separate. Only ships hostile to the player are scaled; escorts, allies and neutral traffic
-- keep the original's numbers.
Difficulty = {}

-- damageTaken: the player's damage; durability: hostile ships' shields and armour (applied as damage taken / this);
-- aimSpread: degrees added to hostile ships' shot spread; pay: credit pay of missions offered on this level.
Difficulty.levels = {
    { key = "story", name = "Story", damageTaken = 0.35, durability = 0.60, aimSpread = 8, pay = 1.50 },
    { key = "easy", name = "Easy", damageTaken = 0.65, durability = 0.80, aimSpread = 4, pay = 1.20 },
    { key = "normal", name = "Normal", damageTaken = 1, durability = 1, aimSpread = 0, pay = 1 },
    { key = "hard", name = "Hard", damageTaken = 1.40, durability = 1.30, aimSpread = 0, pay = 1 },
}
Difficulty.byKey = {}
for index, level in ipairs(Difficulty.levels) do level.index = index; Difficulty.byKey[level.key] = level end
Difficulty.default = "normal"

function Difficulty.valid(key)
    return Difficulty.byKey[key] ~= nil
end

function Difficulty.level(pilot)
    return Difficulty.byKey[pilot and pilot.difficulty or Difficulty.default] or Difficulty.byKey.normal
end

function Difficulty.name(pilot)
    return Difficulty.level(pilot).name
end

-- Stores the level; Normal is stored as nil so a Normal pilot saves exactly as before.
function Difficulty.set(pilot, key)
    assert(Difficulty.valid(key), "Unknown difficulty " .. tostring(key))
    pilot.difficulty = key ~= Difficulty.default and key or nil
end

-- The next level, wrapping (Player Info's button).
function Difficulty.nextKey(key)
    local level = Difficulty.byKey[key or Difficulty.default] or Difficulty.byKey.normal
    return Difficulty.levels[level.index % #Difficulty.levels + 1].key
end

-- The damage multiplier for a hit on the player (player true) or on a ship (hostile: hostile to the player).
-- nil means unscaled.
function Difficulty.damageScale(pilot, player, hostile)
    local level = Difficulty.level(pilot)
    local scale = player and level.damageTaken or (hostile and 1 / level.durability or 1)
    if scale == 1 then return nil end
    return scale
end

-- Degrees of extra shot spread for a shooter hostile to the player.
function Difficulty.extraSpread(pilot, hostile)
    return hostile and Difficulty.level(pilot).aimSpread or 0
end

-- A mission's PayVal on this level. Only credit pay (positive) scales; the special codes stay as they are.
function Difficulty.pay(pilot, payment)
    local scale = Difficulty.level(pilot).pay
    if scale == 1 or type(payment) ~= "number" or payment <= 0 then return payment end
    return math.floor(payment * scale + 0.5)
end
