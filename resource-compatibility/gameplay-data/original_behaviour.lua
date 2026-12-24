-- Keys from reverse-engineering/findings/bugs.md. Preferences can set the same
-- mode as the launcher when WP6.2 adds the dialog.
OriginalBehaviour = {}
local keys = {
    angleOff180 = true,
    beamWrap = true,
    npcArcWrap = true,
    steerWrap = true,
    turretBlindArg = true,
    turretAmmo = true,
    homingCancelsTurret = true,
    decoyShipSlot = true,
    attackingFollowers = true,
    enemyOfMarks = true,
    aggressionXor = true,
    boardHeadingWrap = true,
    samaritanStops = true,
    edgePush = true,
    repeatKillCredit = true,
    snBeforeAccept = true,
    noTravelStellarName = true,
    smallShieldStall = true,
    captureFuelRoll = true,
    commGreetingLength42 = true,
    commBusyAttackerSlot = true,
    tributeFailedLaunch = true,
    missionAuxReserve = true,
    escortHireSlotCharge = true,
    escortFreeJump = true,
    shipArrowStellar = true,
    forkliftRefit = true,
    confirmLeaveFlight = true,
    selfDestructRelease = true,
    overrideBible = true,
}
local mode, overrides = "original", {}

local function checkKey(key)
    if not keys[key] then error("Unknown original behaviour key: " .. tostring(key), 3) end
end

function OriginalBehaviour.mode()
    return mode
end

function OriginalBehaviour.setMode(value)
    assert(value == "original" or value == "fixed", "Unknown original behaviour mode: " .. tostring(value))
    mode = value
end

function OriginalBehaviour.isFixed(key)
    checkKey(key)
    if overrides[key] ~= nil then return overrides[key] end
    return mode == "fixed"
end

-- Called at an optional screen's explicit entry point. Availability follows the player's action in either mode.
function OriginalBehaviour.portOptIn(key)
    checkKey(key)
    return overrides[key] ~= false
end

-- Tests may force a key on or off. Pass nil to follow the mode again.
function OriginalBehaviour.setOverride(key, fixed)
    checkKey(key)
    assert(fixed == nil or type(fixed) == "boolean", "Expected a boolean or nil")
    overrides[key] = fixed
end

return OriginalBehaviour
