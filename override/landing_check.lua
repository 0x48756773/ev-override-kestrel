-- Exercises the flight scene's landing and spaceport actions after the round trip.
function checkLanding(galaxy, body, ship, controls)
    local function pose(object, offset, speed)
        controls.choose(object)
        body:halt()
        body.position = Point(object.fields.xPos + offset, object.fields.yPos)
        if speed > 0 then body:applyForce(Point(0, speed), false) end
    end

    local function press()
        controls.land(false)
        return controls.land(true)
    end

    local function launch(object)
        controls.action("launch")
        assert(not controls.view(), "Launch did not close the spaceport")
        local position = body.position
        assert(position.x == object.fields.xPos and position.y > object.fields.yPos + 60 and body.speed == 0,
               "Launch did not place a stationary ship clear of the stellar object")
    end

    local function damageForRepair()
        ship.armor, ship.shields = 41, 0
        DamageRules.setPool(ship.condition, ship.armor - ship.condition.maxArmor)
    end

    local earth, mars = galaxy.objects[128], galaxy.objects[144]
    assert(ship.fuel == 200 and ship.days == 2, "Expected the round-trip state before landing")
    pose(earth, 61, 0)
    assert(press() == "Move closer" and not controls.view(), "Landing range check failed")
    pose(earth, 60, 46)
    assert(not controls.land(true) and not controls.view(), "A held land key retriggered")
    assert(press() == "Brake to land" and not controls.view(), "Landing speed check failed")

    damageForRepair()
    pose(earth, 60, 45)
    press()
    local view = assert(controls.view(), "Earth should accept landing at both docking limits")
    assert(view.pictureId == 10000 and view.title.text == "Earth" and body.speed == 0)
    assert(view.facilities.text == "Exchange  ·  Outfitter  ·  Shipyard  ·  Bar")
    -- WP6.27: as in the original, landing repairs the ship but doesn't refuel it; Refuel Ship costs a credit
    -- a unit and a short purse buys what it can.
    assert(ship.fuel == 200 and ship.days == 2 and ship.armor > 41 and ship.shields == 180,
           "Earth should repair, and not refuel, on landing")
    assert(not view.refuel.hidden and not view.repair, "Expected Refuel Ship and no Repair button")
    local credits = ship.credits
    ship.credits = 150
    controls.action("refuel")
    assert(ship.fuel == 350 and ship.credits == 0 and not view.refuel.hidden, "A short purse did not buy 150 units")
    ship.credits = credits
    controls.action("refuel")
    assert(ship.fuel == 400 and ship.credits == credits - 50 and view.refuel.hidden, "Refuel did not fill the tank")
    assert(Spaceport.refuelPurchase(100.75, 400, 10, true) == 299 and select(2,
        Spaceport.refuelPurchase(100, 400, 10, true)) == 0, "A dominated stellar should refuel free")
    launch(earth)

    ship.fuel = 200
    damageForRepair()
    pose(mars, 0, 0)
    press()
    view = assert(controls.view(), "Mars is landable despite being uninhabited")
    assert(not view.refuel and not view.repair and view.facilities.text == "")
    controls.action("refuel")
    controls.action("repair")
    assert(ship.fuel == 200 and ship.armor == 41 and ship.shields == 0, "Mars provided unavailable services")
    launch(mars)

    -- The Auto-refueller (ModType 19) buys the missing fuel on landing at a port with Refuel Ship, and only
    -- as much as the purse allows. An uninhabited stellar still provides nothing.
    assert(controls.setOutfitByModType(19, 1), "No auto-refueller outfit in the catalog")
    ship.fuel = 200
    local before = ship.credits
    pose(mars, 0, 0)
    press()
    assert(ship.fuel == 200 and ship.credits == before, "The auto-refueller refuelled at an uninhabited stellar")
    launch(mars)
    pose(earth, 0, 0)
    press()
    assert(ship.fuel == 400 and ship.credits == before - 200, "The auto-refueller did not top off the tank")
    launch(earth)
    ship.fuel, ship.credits = 200, 50
    pose(earth, 0, 0)
    press()
    assert(ship.fuel == 250 and ship.credits == 0, "The auto-refueller overspent a short purse")
    launch(earth)
    controls.setOutfitByModType(19, 0)
    ship.credits = before

    local denied = galaxy.objects[131]
    controls.relocate(galaxy.systems[denied.fields.System], Point(0, 0), Angle(0))
    pose(denied, 0, 0)
    assert(press() == "Landing unavailable" and not controls.view(), "A non-landable object accepted landing")

    local systems, ports, defaults, customs, fallback, refused, hdPictures = 0, 0, 0, 0, 0, 0, 0
    local measure = Canvas(Size(350, 520))
    for _, id in ipairs(galaxy.systemIds) do
        local system = galaxy.systems[id]
        local count = 0
        for _, object in ipairs(system.objects) do
            if bit.band(object.fields.Flags, 1) ~= 0 then
                if count == 0 then controls.relocate(system, Point(0, 0), Angle(0)) end
                pose(object, 0, 0)
                -- WP3.4: a fresh pilot's record is below some stellars' MinCoolness. Raise it to land, then
                -- put it back.
                local legal, systemId = controls.legal, object.fields.System
                local refusal = legal:landingRefusal(ship, object)
                if refusal then
                    assert(press() == refusal and not controls.view(), "Expected a legal refusal at " .. object.name)
                    legal:setRecord(ship, systemId, object.fields.MinCoolness)
                    refused = refused + 1
                end
                press()
                legal:setRecord(ship, systemId, legal:initialRecord(systemId))
                view = assert(controls.view(), "Expected to land at " .. object.name)
                assert(view.object.id == object.id and view.title.text == object.name)

                local reader = Resource.Reader(Resource.Descriptor.typedIdentified("dësc", object.id))
                local expected = reader:readCStr():gsub("\r\n", "\n"):gsub("\r", "\n")
                assert(expected ~= "" and expected == view.description.text, "Wrong description for " .. object.name)
                measure.font = view.description.font
                local box = view.description.size
                local wrapped = measure:layoutTextInBounds(expected, Size(box.width, 520))
                assert(wrapped.height <= box.height + 5, string.format(
                    "Description does not fit for %s (%.0f px of text in %.0f px)", object.name, wrapped.height, box.height))

                local customId = object.fields.CustPicID
                if customId ~= -1 and Resource.Descriptor.typedIdentified("PICT", customId):valid() then
                    assert(view.pictureId == customId, "Expected a custom landscape for " .. object.name)
                    customs = customs + 1
                else
                    assert(view.pictureId == 10000 + object.fields.Type, "Wrong landscape for " .. object.name)
                    if customId == -1 then defaults = defaults + 1 else fallback = fallback + 1 end
                end
                local hd = SpriteIndex.hd and Resource.Descriptor.typedIdentified("sïmg", view.pictureId):valid()
                assert(view.pictureHD == hd, "Expected the HD landscape, when packed, for " .. object.name)
                if hd then hdPictures = hdPictures + 1 end
                count = count + 1
                launch(object)
            end
        end
        if count > 0 then
            systems, ports = systems + 1, ports + count
            if systems == 20 then break end
        end
    end
    assert(systems == 20 and ports == 29 and customs > 0 and defaults > 0 and fallback == 1 and refused == 1,
           "Unexpected coverage of the stock landing sample")
    print(string.format("Landed, read descriptions, and launched at %d stellar objects in %d systems "
        .. "(%d refused a fresh pilot until the record was raised).", ports, systems, refused))
    if hdPictures > 0 then print("SPACEPORT_HD_PICTURES_OK " .. hdPictures) end
    print("SPACEPORT_LANDING_OK")
end
