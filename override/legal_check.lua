-- WP3.4 legal checks: all 49 gövt records against their raw bytes, STR# 134, every system's status and every
-- stellar's landing threshold for a fresh pilot, then the land key refused and accepted at Earth in the real
-- window, refusals elsewhere, the spaceport's status, Fake Papers, the map's hostile systems and the landing
-- save. "restore" checks a fresh player against the slot.
local earthId, tumniId, gualonStationId, voinaId = 128, 315, 218, 231
local function saved(c) return assert(MissionTracker.readSaveText(c.path)) end

local function strings(id)
    local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", id))
    assert(reader.isValid, "Missing STR# " .. id)
    local values = {}
    for index = 1, reader:readShort() do values[index] = reader:readPStr() end
    return values
end

local function records(kind)
    local list = Resource.Descriptor.typed(kind):matchingResources()
    local out = {}
    for index = 1, list.count do out[#out + 1] = list:at(index) end
    return out
end

-- Raw gövt fields, read straight from the resource bytes, independent of the record layouts.
local govtFields = { "InherentJam", "Flags", "Ally", "Enemy", "CrimeTol", "SmugPenalty", "DisabPenalty", "BoardPenalty",
                     "KillPenalty", "ShootPenalty", "InitialRec" }

local function checkStatic(c)
    local legal = c.legal
    local raw, count = {}, 0
    for _, descriptor in ipairs(records("gövt")) do
        local reader = Resource.Reader(descriptor)
        local values = { InherentJam = reader:readShort(), Flags = reader:readShort() }
        for index = 3, #govtFields do values[govtFields[index]] = reader:readSignedShort() end
        for _ = 1, 8 do assert(reader:readSignedShort() == -1, "gövt #" .. descriptor.id .. " has a trailing value") end
        raw[descriptor.id], count = values, count + 1
    end
    assert(count == 49 and #legal.governmentIds == 49, "Expected 49 governments")
    local short, codes = strings(6001), strings(6000)
    assert(#short == 49 and #codes == 49)
    local flagged, negative, initial, allies, enemies = 0, 0, 0, 0, 0
    for index, id in ipairs(legal.governmentIds) do
        assert(id == 127 + index, "Government IDs are not 128–176")
        local govt, values = legal:government(id), raw[id]
        for _, name in ipairs(govtFields) do
            assert(govt.fields[name] == values[name], string.format("gövt #%d %s is %s, raw %s", id, name,
                tostring(govt.fields[name]), tostring(values[name])))
        end
        for _, other in ipairs({ values.Ally, values.Enemy }) do
            assert(other == -1 or raw[other], string.format("gövt #%d refers to missing government %d", id, other))
        end
        assert(govt.name ~= "" and govt.shortName ~= "" and govt.code ~= "", "gövt #" .. id .. " has no name")
        if values.Flags ~= 0 then flagged = flagged + 1 end
        if values.CrimeTol <= 0 then negative = negative + 1 end
        if values.InitialRec ~= 0 then initial = initial + 1 end
        if values.Ally ~= -1 then allies = allies + 1 end
        if values.Enemy ~= -1 then enemies = enemies + 1 end
    end
    local ue, voinian = legal:government(128).fields, legal:government(129).fields
    assert(ue.CrimeTol == 25 and ue.KillPenalty == 25 and ue.Enemy == 129 and voinian.InitialRec == -16)
    print(string.format("LEGAL_GOVERNMENTS_OK (49 gövt records match their bytes; %d with flags, %d allies, %d enemies, "
        .. "%d with no tolerance, %d with an initial record)", flagged, allies, enemies, negative, initial))

    local names = strings(134)
    assert(#names == 18, "STR# 134 should have 18 entries")
    for index, name in ipairs(names) do
        assert(LegalRules.statusNames[index] == name and legal.statusNames[index] == name, "STR# 134 " .. index)
    end
    -- sÿst Govt at offset 40 and spöb Govt at 20, from the bytes.
    local fresh = { legal = {} }
    local systemGovt, systems, independent, statuses, hostile = {}, 0, 0, {}, 0
    for _, descriptor in ipairs(records("sÿst")) do
        local reader = Resource.Reader(descriptor)
        for _ = 1, 20 do reader:readSignedShort() end
        local govt = reader:readSignedShort()
        assert(govt == -1 or raw[govt], "sÿst #" .. descriptor.id .. " has an unknown government")
        assert(c.galaxy.systems[descriptor.id].fields.Govt == govt)
        systemGovt[descriptor.id], systems = govt, systems + 1
        if govt == -1 then independent = independent + 1 end
        local expected = govt == -1 and 0 or raw[govt].InitialRec
        assert(legal:record(fresh, descriptor.id) == expected, "Wrong initial record in sÿst #" .. descriptor.id)
        local _, text = legal:status(fresh, descriptor.id)
        statuses[text] = (statuses[text] or 0) + 1
        if legal:isHostile(fresh, descriptor.id) then hostile = hostile + 1 end
    end
    assert(systems == 311 and independent == 152)
    local summary = {}
    for _, name in ipairs(LegalRules.statusNames) do
        if statuses[name] then summary[#summary + 1] = string.format("%d %s", statuses[name], name) end
    end
    print(string.format("LEGAL_STATUS_OK (STR# 134 has the 18 statuses; 311 systems, 152 independent; a fresh pilot "
        .. "is %s; %d systems hostile)", table.concat(summary, ", "), hostile))

    -- Every landable stellar's MinCoolness against the initial record of its system, from the bytes.
    local landable, refused, stations, mismatched = 0, 0, 0, 0
    for _, descriptor in ipairs(records("spöb")) do
        local reader = Resource.Reader(descriptor)
        for _ = 1, 3 do reader:readSignedShort() end
        local flags = reader:readLong()
        local systemId = reader:readSignedShort()
        for _ = 1, 4 do reader:readSignedShort() end
        local govt, minimum = reader:readSignedShort(), reader:readSignedShort()
        assert(govt == -1 or raw[govt], "spöb #" .. descriptor.id .. " has an unknown government")
        if govt ~= systemGovt[systemId] then mismatched = mismatched + 1 end
        local object = c.galaxy.objects[descriptor.id]
        assert(object.fields.MinCoolness == minimum and object.fields.System == systemId)
        local systemInitial = systemGovt[systemId] == -1 and 0 or raw[systemGovt[systemId]].InitialRec
        local station = bit.band(flags, 0x10) ~= 0
        local expected = systemInitial < minimum and (station and LegalRules.dockingDenied or LegalRules.landingDenied)
        if bit.band(flags, 1) ~= 0 then
            landable = landable + 1
            assert(legal:landingRefusal(fresh, object) == (expected or nil), "Wrong refusal at " .. object.name)
            if expected then
                refused = refused + 1
                if station then stations = stations + 1 end
            end
        end
    end
    assert(landable == 221 and refused == 60, string.format("%d landable, %d refused", landable, refused))
    print(string.format("LEGAL_LANDING_STATIC_OK (221 landable stellars; %d refuse a fresh pilot, %d of them stations; "
        .. "%d stellars name a government other than their system's)", refused, stations, mismatched))
end

-- Lands through the flight scene's land action and returns the HUD's blocker, or nil after landing.
local function approach(c, id)
    if c.port.view() then c.port.action("launch") end
    local object = c.galaxy.objects[id]
    c.port.relocate(c.galaxy.systems[object.fields.System], Point(0, 0), Angle(0))
    c.body:halt()
    c.body.position = Point(object.fields.xPos, object.fields.yPos)
    c.port.choose(object)
    c.port.land(false)
    local blocker = c.port.land(true)
    c.panel()
    return blocker
end

local function header(c)
    return c.port.view().header.text
end

local live = { step = 0 }

local function nextState(c, phase, keyName)
    live.step = live.step + 1
    local path = string.format("%s/state-%d.txt", c.statePath, live.step)
    local temporary = path .. ".tmp"
    local file = assert(io.open(temporary, "w"))
    file:write(string.format("seq %d\nphase %s\nscale %.4f\npoint 0 0\nkey %s\n", live.step, phase,
        Kestrel.scaleFactor(), keyName))
    file:close()
    assert(os.rename(temporary, path))
    live.down, live.up = false, false
end

-- True once the land key written in the last state has gone down and come back up.
local function pressed(c)
    local down = c.keyDown()
    if down then live.down = true elseif live.down then live.up = true end
    return live.up
end

local function checkLiveLogic(c)
    local pilot, legal = c.pilot, c.legal
    -- Elsewhere: a Zidagar world needs 16 against an initial 4, and a Voinian station docks only Honored Leaders.
    assert(approach(c, tumniId) == LegalRules.landingDenied and not c.port.view(), "Tumni should refuse landing")
    local tumni = c.galaxy.objects[tumniId]
    legal:setRecord(pilot, tumni.fields.System, 16)
    assert(approach(c, tumniId) == nil and c.port.view().object.id == tumniId, "Tumni should accept a record of 16")
    assert(header(c):match("  /  Clean$"), header(c))
    legal:setRecord(pilot, tumni.fields.System, legal:initialRecord(tumni.fields.System))
    assert(approach(c, gualonStationId) == LegalRules.dockingDenied and not c.port.view())
    assert(c.readouts.landing.text == LegalRules.dockingDenied, c.readouts.landing.text)
    print("LEGAL_REFUSALS_OK (Tumni refuses at 4 and lands at 16; Gualon Station: \"Docking request denied.\")")

    -- Fake Papers (ModType 21, government 128) under the debug offer clean every United Earth record.
    assert(approach(c, earthId) == nil)
    legal:adjustGovernment(pilot, 128, -500)
    local voinia = c.galaxy.objects[voinaId].fields.System
    legal:setRecord(pilot, voinia, -40)
    local felon = select(2, legal:status(pilot, 128))
    pilot.credits = 1500000
    local view = c.openOutfitter(nil, true)
    view.request("select", 152)
    view.request("buy")
    c.updateOutfitter()
    assert(pilot.outfits[152] == 1 and pilot.credits == 500000, "Fake Papers were not bought")
    for _, systemId in ipairs(legal.systemsByGovernment[128]) do
        assert(legal:record(pilot, systemId) == 0, "Fake Papers left a record in system " .. systemId)
    end
    assert(legal:record(pilot, voinia) == -40)
    view.request("leave")
    c.updateOutfitter()
    assert(not c.outfitter() and header(c) == "Sol  /  Spaceport  /  Clean", header(c))
    print(string.format("LEGAL_FAKE_PAPERS_OK (%s to Clean in %d United Earth systems; Voinia kept at -40)", felon,
        #legal.systemsByGovernment[128]))

    -- The map's colours (LegalRules:mapStanding): red where a port refuses a negative record, orange where one refuses any
    -- other, green for a dominated stellar. Luna's MinCoolness is 0, so Sol turns red at -1.
    local map = assert(c.openMap({ revealAll = true }), "The map did not open")
    local function shown(systemId, expected)
        local category = StarMap.category(c.galaxy.systems[systemId], "explored", map.standing)
        assert(category == expected, ("System %d is drawn %s, not %s"):format(systemId, category, expected))
    end
    shown(128, "friendly")
    shown(voinia, "hostile")
    shown(tumni.fields.System, "restricted")
    legal:setRecord(pilot, 128, -1)
    shown(128, "hostile")
    pilot.tribute = pilot.tribute or {}
    pilot.tribute[earthId] = { remaining = 0, days = 0 }
    shown(128, "dominated")
    pilot.tribute[earthId] = nil
    c.closeMap()
    print("LEGAL_MAP_OK (Voinia red, Zidagar orange, Sol blue, red at -1 and green when dominated)")

    -- An active mission to Earth clears the player whatever the record; a finished one doesn't.
    legal:setRecord(pilot, 128, -100)
    assert(approach(c, earthId) == LegalRules.landingDenied and not c.port.view())
    local instances = pilot.tracker.instances
    instances.check = { status = "active", details = { destinationId = earthId } }
    local blocker = c.landingRefusal(c.galaxy.objects[earthId])
    instances.check.status = "completed"
    local finished = c.landingRefusal(c.galaxy.objects[earthId])
    instances.check = nil
    assert(blocker == nil and finished == LegalRules.landingDenied, "The mission's landing clearance is wrong")
    legal:setRecord(pilot, 128, 0)
    assert(approach(c, earthId) == nil)
    print("LEGAL_MISSION_LANDING_OK (an active mission's port accepts a record of -100)")
    legal:setRecord(pilot, 128, 100)
end

function checkLegal(mode, now, c)
    local pilot, legal = c.pilot, c.legal
    if mode == "restore" then
        assert(c.port.view().object.id == earthId and pilot.legal[128] == 100 and pilot.outfits[152] == 1)
        assert(legal:record(pilot, c.galaxy.objects[voinaId].fields.System) == -40)
        assert(saved(c) == assert(PilotSave.encode(pilot)))
        assert(header(c) == "Sol  /  Spaceport  /  Decent Individual", header(c))
        print("LEGAL_COLD_RESTORE_OK")
        return "done"
    end
    assert(mode == "live", "Unknown EVO_LEGAL_CHECK mode")
    live.start = live.start or now
    assert(now - live.start < 120, "Legal check timed out at step " .. live.step)
    if live.step == 0 then
        checkStatic(c)
        assert(approach(c, earthId) == nil, "A fresh pilot should land at Earth")
        assert(header(c) == "Sol  /  Spaceport  /  Clean", header(c))
        legal:setRecord(pilot, 128, -2)
        local blocker = approach(c, earthId)
        assert(blocker == LegalRules.landingDenied and not c.port.view(), "Earth at -2: " .. tostring(blocker))
        assert(c.readouts.landing.text == LegalRules.landingDenied, c.readouts.landing.text)
        assert(c.notice() == LegalRules.landingDenied, "Status line: " .. tostring(c.notice()))
        nextState(c, "deny", "L")
    elseif live.step == 1 and pressed(c) then
        assert(not c.port.view(), "The land key landed at Earth with a record of -2")
        assert(c.notice() == LegalRules.landingDenied, "Status line after the land key: " .. tostring(c.notice()))
        nextState(c, "capture", "L")
    elseif live.step == 2 and pressed(c) then
        assert(not c.port.view() and c.readouts.landing.text == LegalRules.landingDenied)
        legal:setRecord(pilot, 128, -1)
        c.panel()
        assert(c.readouts.landing.text == c.keyName .. "  Land", c.readouts.landing.text)
        nextState(c, "land", "L")
    elseif live.step == 3 and c.port.view() then
        assert(c.port.view().object.id == earthId and header(c) == "Sol  /  Spaceport  /  Clean", header(c))
        print("LEGAL_LAND_KEY_OK (Earth's MinCoolness is -1: the L key is refused at -2 and lands at -1)")
        checkLiveLogic(c)
        local prior = saved(c)
        assert(approach(c, earthId) == nil)
        assert(saved(c) ~= prior and saved(c) == assert(PilotSave.encode(pilot)))
        assert(header(c) == "Sol  /  Spaceport  /  Decent Individual", header(c))
        local decoded = assert(c.decode(saved(c)))
        assert(decoded.legal[128] == 100 and decoded.legal[c.galaxy.objects[voinaId].fields.System] == -40)
        print("LEGAL_LANDING_SAVE_OK")
        return "done"
    end
end
