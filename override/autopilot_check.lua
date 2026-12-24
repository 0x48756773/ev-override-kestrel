-- WP6.21 live check: the autopilot outfit in the real flight loop. Without the outfit, or in Original behaviour,
-- it won't start. With it, a manual key hands the ship back; otherwise it flies to the selected planet and lands,
-- and after the launch flies the plotted route out of the no-jump zone and jumps to the next system.
-- run.ps1 -AutopilotCheck.
AutopilotCheck = {}

function AutopilotCheck.new(c)
    local traffic, body = c.traffic, c.body
    local phase, started, mark, firstSystem = "start", nil, nil, nil
    local function keepAway()
        for _, other in ipairs(traffic.ships) do
            if other.body then
                other.body.position = Point(-20000, -20000)
                other.body:halt()
            end
        end
    end
    local asked, cleared = false, false
    local notices, notice = {}, c.env.notice
    c.env.notice = function(text) notices[#notices + 1] = tostring(text); notice(text) end
    local function arrange()
        local earth = c.galaxy.objects[128]
        body:halt()
        body.rotation = Angle(0)
        body.position = Point(earth.fields.xPos + 900, earth.fields.yPos + 700)
        c.setStellar(earth)
    end
    local function idle() return { left = false, right = false, thrust = false, reverse = false, jump = false, land = false } end

    return function(_, now)
        started = started or now
        assert(now - started < 150, "Autopilot check timed out at " .. phase)
        if not c.port() then keepAway() end
        if phase == "start" then
            if now - started < 1 then return end
            OriginalBehaviour.setMode("fixed")
            arrange()
            assert(not FlightAutopilot.engage(c.env, "land") and not FlightAutopilot.active(), "Started without the outfit")
            print("AUTOPILOT_NEEDS_OUTFIT_OK")
            c.grant()
            OriginalBehaviour.setMode("original")
            assert(not FlightAutopilot.engage(c.env, "land") and not FlightAutopilot.active(), "Started in Original behaviour")
            assert(not OutfitRules.portOutfitsOn())
            print("AUTOPILOT_ORIGINAL_OFF_OK")
            OriginalBehaviour.setMode("fixed")
            local started = FlightAutopilot.engage(c.env, "land")
            assert(started and FlightAutopilot.active(), "Did not start with the outfit: "
                .. tostring(c.env.landBlocker(c.env.target())) .. "; stats " .. tostring(c.env.stats().autopilot)
                .. "; on " .. tostring(OutfitRules.portOutfitsOn()) .. "; landed " .. tostring(c.env.landed()) .. "; dying " .. tostring(c.env.dying()) .. "; state " .. tostring(FlightAutopilot.state)
                .. "; notices " .. table.concat(notices, " | "))
            -- A flight key takes control back at once.
            local raw = idle()
            raw.thrust = true
            local result = FlightAutopilot.update(c.env, raw)
            assert(result.thrust and not FlightAutopilot.active(), "A key did not hand the ship back")
            print("AUTOPILOT_MANUAL_OK")
            assert(FlightAutopilot.engage(c.env, "land"))
            phase, mark = "landing", now
        elseif phase == "landing" then
            -- WP6.39: it asks for landing clearance itself.
            local said = traffic.comms.noticeText or ""
            asked = asked or said:find("Begin initial approach", 1, true) ~= nil
            cleared = cleared or said:find("leared to land", 1, true) ~= nil
            if c.port() then
                assert(asked and cleared, "Landed without asking for clearance")
                print(("AUTOPILOT_LAND_OK landed after %.1f s"):format(now - mark))
                phase = "landed"
            end
        elseif phase == "landed" then
            -- The flight loop drops the autopilot on its next frame.
            assert(not FlightAutopilot.active(), "Still active when landed")
            c.launch()
            phase = "launching"
        elseif phase == "launching" then
            if c.port() then return end
            firstSystem = c.system().id
            local link = assert(c.system().links[1], "The system has no links")
            c.setRoute({ link.systemId })
            assert(FlightAutopilot.engage(c.env, "route"), "The route did not start")
            phase, mark = "route", now
        elseif phase == "route" then
            if c.system().id ~= firstSystem then
                print(("AUTOPILOT_ROUTE_OK jumped to %s after %.1f s"):format(c.system().name, now - mark))
                assert(not FlightAutopilot.active() or c.route() == nil, "Autopilot kept flying with no route")
                print("AUTOPILOT_LIVE_OK")
                return "done"
            end
        end
    end
end
