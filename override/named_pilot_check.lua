NamedPilotCheck = {}

function NamedPilotCheck.open(mode, states, saves, loadShip, catalog, rules, decode)
    local check = {}
    local sequence = 0
    local function phase(name, dialog, item, extra)
        sequence = sequence + 1
        local x, y = 0, 0
        if item then
            local frame = dialog.itemFrames[item]
            x = math.floor(dialog.left + frame.x + frame.width / 2)
            y = math.floor(dialog.top + frame.y + frame.height / 2)
        end
        local state = string.format("EVO-NAMED-PILOT\nphase %s\nscale %g\nclick %d %d\n%s\n",
            name, Kestrel.scaleFactor(), x, y, extra or "")
        assert(MissionTracker.writeSaveText(string.format("%s/state-%d.txt", states, sequence), state))
    end

    local function full(dead) return PilotFixture.full(loadShip, catalog, rules, dead) end
    local function landedFixture(dead)
        local pilot = full(dead)
        local escort = pilot.escorts[2]
        pilot.credits = pilot.credits - escort.dailyFee
        local port = rules.galaxy.objects[pilot.portId]
        if OriginalBehaviour.isFixed("escortFreeJump") and not Spaceport.services(port).refuel then
            escort.fuel = loadShip(escort.shipId).fields.Fuel
        end
        return pilot
    end
    local function bytes(filename)
        return assert(MissionTracker.readSaveText(saves:file(filename).path))
    end
    function check.seed()
        if mode == "all-live" or mode == "dead-live" then
            local pilot = full(false)
            pilot.portId = false
            if mode == "dead-live" then pilot.name = "Retired" end
            assert(PilotSave.create(saves, pilot, decode))
        elseif mode == "legacy" then
            local pilot = PilotSave.new(loadShip(128), 128, rules:trackerRules(), catalog)
            pilot.portId, pilot.credits = 128, 1978
            local payload = assert(PilotSave.encode(pilot)):match("\n(ship .*)$")
            saves:createDirectory(true)
            assert(MissionTracker.writeSaveText(saves:file(PilotSave.filename).path, PilotFixture.envelope(4, payload)))
        end
    end

    function check.dialog(view, confirm)
        if mode == "first" then
            if sequence == 0 then
                assert(view.name == "Rick Hardslab" and not view.strict and not view.message)
                assert(view.width == 268 and view.height == 145 and #view.itemFrames == 7)
                local ratings = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", 138))
                assert(ratings.isValid and ratings:readShort() == #CombatRating.names)
                for _, name in ipairs(CombatRating.names) do assert(ratings:readPStr() == name) end
                phase("blank", view, nil, "key Backspace")
            elseif sequence == 1 and view.name == "" then
                phase("empty", view, 1)
            elseif sequence == 2 and view.message == "Enter a pilot name." then
                print("NAMED_PILOT_EMPTY_OK")
                phase("type", view, nil, "type alpha")
            elseif sequence == 3 and view.name == "alpha" then
                print("NAMED_PILOT_TYPED_OK")
                phase("strict", view, 2)
            elseif sequence == 4 and view.strict then
                phase("capture", view, 1)
            end
        elseif mode == "second" then
            if sequence == 0 then
                phase("type", view, nil, "type alpha")
            elseif sequence == 1 and view.name == "alpha" then
                phase("duplicate", view, 1)
            elseif sequence == 2 and confirm then
                -- A taken name asks whether to replace that pilot, as the original does; Escape is Cancel.
                print("NAMED_PILOT_DUPLICATE_OK")
                phase("keep", view, nil, "key Escape")
            elseif sequence == 3 and not confirm and view.name == "alpha" then
                phase("erase", view, nil, "keys Backspace Backspace Backspace Backspace Backspace")
            elseif sequence == 4 and view.name == "" then
                phase("replace", view, nil, "type bravo")
            elseif sequence == 5 and view.name == "bravo" then
                phase("create", view, 1)
            end
        elseif mode == "dead" then
            if sequence == 0 then
                local expected = landedFixture(true)
                expected.name = "Retired"
                -- WP6.19 and WP6.24: the saved landing has a map record and statistics the fixture can't predict;
                -- compare everything else (the header holds the checksum over them).
                local function others(text)
                    local kept = {}
                    for line in text:gmatch("[^\n]+") do
                        if not line:match("^EVO%-PILOT ") and not line:match("^stats") and not line:match("^map%-") then
                            kept[#kept + 1] = line
                        end
                    end
                    return table.concat(kept, "\n")
                end
                assert(others(bytes("pilot-retired.pilot")) == others(PilotSave.encode(expected)))
                assert(view.message == "This Strict pilot is dead.")
                print("NAMED_PILOT_DEAD_REFUSED_OK")
                phase("cancel", view, 6)
            end
        else
            error("Unexpected New Pilot dialog in check " .. mode .. ". " .. tostring(view.message))
        end
    end

    function check.flight(pilot, filename, body, galaxy, controls)
        if mode == "first" or mode == "second" or mode == "all-live" or mode == "dead-live" then
            local everyday = mode == "first" or mode == "second"
            local dead = mode == "dead-live"
            local port = galaxy.objects[everyday and 128 or 137]
            if sequence == (mode == "second" and 6 or everyday and 5 or 0) then
                if everyday then
                    local first = mode == "first"
                    assert(pilot.name == (first and "alpha" or "bravo") and pilot.strict == first and not pilot.dead)
                    assert(pilot.created == PilotSave.creationDate(150) and not pilot.portId)
                    assert(bytes(filename) == PilotSave.encode(pilot))
                    pilot.credits = first and 171 or 293
                else
                    assert(filename == (dead and "pilot-retired.pilot" or "pilot-everyfield.pilot") and not pilot.portId)
                    pilot.dead = dead
                end
                body:halt()
                body.position = Point(port.fields.xPos, port.fields.yPos)
                controls.choose(port)
                phase("land", nil, nil, "key L")
            elseif controls.view() then
                assert(pilot.portId == port.id)
                local expected = everyday and pilot or landedFixture(dead)
                if dead then expected.name = "Retired" end
                -- WP6.24: statistics (time played, credits seen moving) come from the live flight; the fixture
                -- can't predict them, so they are read from the saved file and every other field is compared.
                local saved = {}
                for line in bytes(filename):gmatch("[^\n]+") do
                    if line:match("^stats") then assert(PilotStats.decode(saved, line), line) end
                end
                expected.stats = saved.stats
                -- WP6.19: landing records the port's services for the map (MapIntel.visit); the fixture has none.
                expected.mapIntel = pilot.mapIntel
                assert(bytes(filename) == PilotSave.encode(expected), "Landing snapshot differs from the expected pilot")
                print(everyday and "NAMED_PILOT_LANDING_OK"
                    or dead and "NAMED_PILOT_DEAD_CHECKPOINT_OK" or "NAMED_PILOT_ALL_FIELDS_LANDING_OK")
                os.exit(0)
            end
        elseif mode == "all-restore" then
            assert(controls.view() and filename == "pilot-everyfield.pilot")
            local expected = landedFixture(false)
            -- WP6.19 and WP6.24: the landing's map record and the flight's statistics, as in the landing step.
            expected.stats, expected.mapIntel = pilot.stats, pilot.mapIntel
            assert(PilotSave.encode(pilot) == PilotSave.encode(expected) and bytes(filename) == PilotSave.encode(pilot))
            print("NAMED_PILOT_ALL_FIELDS_RESTORE_OK")
            os.exit(0)
        elseif mode == "legacy" then
            assert(controls.view() and filename == PilotSave.filename and pilot.name == "Rick Hardslab"
                   and pilot.credits == 1978 and pilot.created == PilotSave.unknownDate)
            assert(bytes(filename):match("^EVO%-PILOT 4 "))
            print("NAMED_PILOT_LEGACY_OK")
            os.exit(0)
        elseif mode == "open-first" or mode == "last-first" or mode == "open-second" or mode == "last-second" then
            local first = mode:match("first$") ~= nil
            local expected = first and "alpha" or "bravo"
            assert(controls.view() and pilot.portId == 128 and pilot.name == expected
                   and pilot.credits == (first and 171 or 293) and pilot.strict == first)
            assert(filename == (first and "Transferred Alpha.pilot" or "pilot-bravo.pilot"))
            assert(bytes(filename) == PilotSave.encode(pilot) and PilotSave.lastName(saves) == expected)
            print("NAMED_PILOT_SWITCH_OK")
            os.exit(0)
        else
            error("Unexpected pilot flight in check " .. mode)
        end
    end
    return check
end
