-- WP5.3b: the debug console's cheats. Port tools: nothing to trace. Only the console turns them on (with
-- -MissionDebug); they last for the session and are never saved. While all are off, every rule is unchanged.
-- The rules read them through Cheats.on, which is false when this file isn't loaded (standalone tests).
Cheats = {
    names = { "god", "shields", "armor", "outfits", "ships", "cargo", "mass" },
    earthId = 128,          -- outfits and ships apply at Earth only
    unlimitedHold = 32767,  -- the free hold the cargo cheat reports
    flags = {},
}

function Cheats.isName(name)
    for _, known in ipairs(Cheats.names) do
        if known == name then return true end
    end
    return false
end

function Cheats.set(name, enabled)
    assert(Cheats.isName(name), "Unknown cheat " .. tostring(name))
    Cheats.flags[name] = enabled and true or nil
end

function Cheats.reset() Cheats.flags = {} end

-- Whether a cheat is on. Safe to call when this file isn't loaded.
function Cheats.on(name) return Cheats.flags[name] == true end

-- Whether the outfitter or shipyard of a stellar offers everything: kind is "outfits" or "ships".
function Cheats.offersEverything(kind, object)
    return Cheats.on(kind) and object ~= nil and object.id == Cheats.earthId
end
