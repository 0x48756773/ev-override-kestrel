local checkpoint = {
    shipId = 128, systemId = 134, portId = 137, credits = 8275, days = 2, fuel = 137, shields = 0, armor = 41,
}

local function approach(body, controls, object)
    body:halt()
    body.position = Point(object.fields.xPos, object.fields.yPos)
    controls.choose(object)
    controls.land(false)
    controls.land(true)
    local port = assert(controls.view(), "Pilot test could not land")
    assert(port.object.id == object.id, "Pilot test landed at the wrong port")
end

function checkPilotWrite(galaxy, body, pilot, controls, path)
    local prior = assert(MissionTracker.readSaveText(path))
    local object = galaxy.objects[checkpoint.portId]
    controls.relocate(galaxy.systems[checkpoint.systemId], Point(0, 0), Angle(0))
    pilot.credits, pilot.fuel = checkpoint.credits, checkpoint.fuel
    pilot.shields, pilot.armor = checkpoint.shields, checkpoint.armor
    DamageRules.setPool(pilot.condition, checkpoint.armor - pilot.condition.maxArmor)
    assert(pilot.tracker.state:apply({ 42 }))
    local instance = assert(pilot.tracker:accept(128, {
        destinationId = checkpoint.portId, travelId = 129, cargoTypeId = 1, cargoRequired = 3,
        cargoProgress = 2, deadlineDay = 6, payment = 450,
    }))
    assert(pilot.tracker:recordArrival(instance, 129, pilot.days))

    local files = MissionTracker.saveFiles
    local replace, staged = files.replace
    files.replace = function(temporary)
        staged = temporary
        return nil, "injected pilot replacement failure"
    end
    local ok, problem = pcall(approach, body, controls, object)
    files.replace = replace
    assert(ok, problem)
    assert(staged and not MissionTracker.readSaveText(staged), "A failed checkpoint left its staging file")
    assert(MissionTracker.readSaveText(path) == prior, "A failed checkpoint changed the previous save")
    assert(controls.view().status.text:find("Pilot save failed", 1, true), "Save failure was not shown")

    controls.action("launch")
    approach(body, controls, object)
    local saved = assert(MissionTracker.readSaveText(path))
    assert(saved ~= prior and saved == assert(PilotSave.encode(pilot)), "Landing did not replace the pilot snapshot")
    assert(not controls.view().status.text:find("Pilot save failed", 1, true), "A successful retry left the warning")
    controls.action("launch")
    assert(MissionTracker.readSaveText(path) == saved, "Launching changed the landing checkpoint")
    print("PILOT_LANDING_SAVE_OK")
end

function checkPilotStartup(mode, galaxy, body, pilot, controls, path, notice, shipClass)
    local original = assert(MissionTracker.readSaveText(path))
    if mode == "restore" then
        assert(not notice, "The saved pilot was rejected")
        for key, expected in pairs(checkpoint) do
            assert(pilot[key] == expected, "Incorrect restored pilot " .. key)
        end
        assert(shipClass.id == checkpoint.shipId and pilot.explored[128] and pilot.explored[129]
               and pilot.explored[checkpoint.systemId], "Ship or explored systems did not restore")
        local port = assert(controls.view(), "The restored pilot is not at the spaceport")
        assert(port.object.id == checkpoint.portId and port.title.text == "F-6129")
        assert(body.position.x == port.object.fields.xPos and body.position.y == port.object.fields.yPos and body.speed == 0)
        local status, missionId = pilot.tracker:status(1)
        local details = assert(pilot.tracker:details(1))
        assert(status == "active" and missionId == 128 and pilot.tracker:isSet(42)
               and details.travelVisited and details.travelId == 129 and details.cargoProgress == 2
               and details.deadlineDay == 6 and details.payment == 450, "Mission tracker did not restore")
        assert(assert(PilotSave.encode(pilot)) == original, "The complete pilot state changed on reload")
        controls.action("launch")
        assert(not controls.view() and not pilot.portId and body.speed == 0, "Could not fly the restored pilot")
        assert(MissionTracker.readSaveText(path) == original, "Restoring or launching rewrote the pilot")
        print("PILOT_COLD_RESTORE_OK")
    elseif mode == "corrupt" then
        assert(not controls.view() and notice == "Pilot save rejected", "Corrupt pilot was not rejected at startup")
        assert(pilot.shipId == 128 and pilot.systemId == 128 and pilot.days == 0 and pilot.credits == 10000
               and pilot.fuel == 400 and not pilot.tracker:isSet(42) and not pilot.explored[129],
               "A rejected pilot changed the fresh session")
        approach(body, controls, galaxy.objects[128])
        assert(controls.view().status.text:find(notice, 1, true), "The rejection warning disappeared on landing")
        assert(MissionTracker.readSaveText(path) == original, "Landing overwrote the rejected pilot")
        print("PILOT_CORRUPT_REJECTED_OK")
    else
        error("Unknown pilot check mode " .. tostring(mode))
    end
end
