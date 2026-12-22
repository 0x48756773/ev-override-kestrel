-- WP6.7 engine half: the Gamepad API (run.ps1 -GamepadCheck). Without a pad it checks the API's shape and the
-- disconnected readings; with pads plugged in it lists them and samples their sticks and buttons once.
GamepadCheck = {}

function GamepadCheck.run()
    assert(Gamepad, "The engine has no Gamepad API")
    assert(Gamepad.slotCount() == 16 and Gamepad.buttonCount() == 15 and Gamepad.axisCount() == 6)
    local connected = Gamepad.poll()
    local names = {}
    for slot = 0, Gamepad.slotCount() - 1 do
        if Gamepad.isConnected(slot) then
            names[#names + 1] = ("%d:%s"):format(slot, Gamepad.name(slot))
            local pressed = {}
            for index = 0, Gamepad.buttonCount() - 1 do
                if Gamepad.button(slot, index) then pressed[#pressed + 1] = index end
            end
            print(("GAMEPAD_PAD %d %s guid=%s left=%.2f,%.2f triggers=%.2f,%.2f pressed=%s"):format(slot,
                Gamepad.name(slot), Gamepad.guid(slot), Gamepad.axis(slot, 0), Gamepad.axis(slot, 1),
                Gamepad.axis(slot, 4), Gamepad.axis(slot, 5), table.concat(pressed, ",")))
        else
            assert(not Gamepad.button(slot, 0) and Gamepad.axis(slot, 0) == 0 and Gamepad.axis(slot, 4) == -1,
                "A disconnected slot must read released")
        end
    end
    assert(#names == connected, "poll() and isConnected disagree")
    assert(not Gamepad.isConnected(-1) and not Gamepad.isConnected(16) and not Gamepad.button(0, 99))
    assert(Gamepad.addMappings("03000000c0de0000fade000000000000,Port Check Pad,a:b0,b:b1,x:b2,y:b3,leftx:a0,lefty:a1,"),
        "GLFW refused a well-formed mapping")
    local events = {}
    repeat
        local event = Gamepad.takeEvent()
        if event ~= "" then events[#events + 1] = event end
    until event == ""
    print(("GAMEPAD_API_OK %d connected%s; %d queued events"):format(connected,
        #names > 0 and " (" .. table.concat(names, ", ") .. ")" or "", #events))
end
