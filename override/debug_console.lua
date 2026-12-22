DebugConsole = {}
DebugConsole.__index = DebugConsole

local locationNames = { [0] = "computer", [1] = "bar", [2] = "ship" }
local visibleLines, lineHeight = 21, 14
local traceHeader = "day\tevent\tmission\tinstance\tfield\tdesc\tbit\tvalue\ttext\n"

local function escaped(value)
    return (tostring(value or ""):gsub("\\", "\\\\"):gsub("\t", "\\t"):gsub("\r", "\\r"):gsub("\n", "\\n"))
end

function DebugConsole:trace(event, view, field, desc, bitIndex, value, text)
    if not self.log then return end
    local line = table.concat({ self.pilot.days, event, view and view.id or "", view and view.instanceId or "",
        field or "", desc or "", bitIndex or "", value or "", escaped(text) }, "\t") .. "\n"
    local ok, problem = self.log:write(line)
    if ok then ok, problem = self.log:flush() end
    if not ok then
        self:setLog(false)
        self:print("Could not write mission log: " .. tostring(problem))
    end
end

function DebugConsole:bindPilot()
    self.pilot.tracker.onMission = function(event, view, field, id, text)
        self:trace(event, view, field, id, nil, nil, text)
    end
    self.pilot.tracker.state.onBit = function(index, enabled)
        self:trace("bit", nil, nil, nil, index, enabled and 1 or 0)
    end
end

function DebugConsole:setLog(enabled)
    if enabled and not self.log then
        local file, problem = io.open(self.path, "a+b")
        if not file then return nil, problem end
        if file:seek("end") == 0 then
            local ok, issue = file:write(traceHeader)
            if ok then ok, issue = file:flush() end
            if not ok then file:close(); return nil, issue end
        end
        self.log = file
    elseif not enabled and self.log then
        local file = self.log
        self.log = nil
        return file:close()
    end
    return true
end

function DebugConsole.new(options)
    local self = setmetatable(options, DebugConsole)
    self.lines, self.line, self.cursor, self.scroll = {}, "", 0, 0
    self.width, self.height = math.min(self.width - 24, 760), (visibleLines + 2) * lineHeight + 10
    self.font = ClassicDialog.font(12)
    self.canvas = Canvas(Size(self.width, self.height))
    self.layer = ClassicDialog.position(SceneEntity(self.canvas), 12, 12)
    self.closedLayer = SceneEntity(Canvas(Size(1, 1)))
    self.closedLayer.hidden = true
    self.index = self.scene:addEntity(self.closedLayer)
    self:bindPilot()
    self:print("Mission console. Type help for commands.")
    return self
end

function DebugConsole:print(value)
    for line in (tostring(value) .. "\n"):gmatch("([^\n]*)\n") do
        self.lines[#self.lines + 1] = line
    end
    while #self.lines > 160 do table.remove(self.lines, 1) end
    self.scroll, self.dirty = 0, true
end

function DebugConsole:draw()
    local canvas = self.canvas
    canvas.penColor = Color(11, 21, 30, 255)
    canvas:fillRect(Rect(0, 0, self.width, self.height))
    canvas.penColor = Color(103, 174, 162, 255)
    canvas:drawRect(Rect(0, 0, self.width - 1, self.height - 1))
    canvas.font = self.font
    ItemGrid.textAt(canvas, "Mission console   F5 close   PgUp / PgDn scroll", 8, 5)
    canvas.penColor = Color(235, 242, 243, 255)
    local last = #self.lines - self.scroll
    local first = math.max(1, last - visibleLines + 1)
    for index = first, last do
        ItemGrid.textAt(canvas, self.lines[index], 8, 5 + (index - first + 1) * lineHeight)
    end
    canvas.penColor = Color(153, 234, 145, 255)
    local left, right = self.line:sub(1, self.cursor), self.line:sub(self.cursor + 1)
    local input = "> " .. left .. "|" .. right
    while canvas:layoutText(input).width > self.width - 16 do
        if #right > #left then right = right:sub(1, -2) else left = left:sub(2) end
        input = "> " .. left .. "|" .. right
    end
    ItemGrid.textAt(canvas, input, 8, 5 + (visibleLines + 1) * lineHeight)
    canvas:rebuildEntityTexture()
    self.dirty = false
end

function DebugConsole:close()
    self.open = false
    self.scene:replaceEntity(self.index, self.closedLayer)
    self.resume()
end

function DebugConsole:key(event)
    local pressed = event:hasType(Event.Type.KeyDown)
    -- Kestrel sends printable ASCII through KeyTyped, the same path as New Pilot.
    if event:hasType(Event.Type.KeyTyped) then
        local character = event.character
        -- ` toggles the console (moved from F5 on 2026-12-15). The engine sends no key-down for it, as with
        -- Backslash, so the typed character is the toggle. Preferences hold the key back from the game controls.
        if character == 96 then
            self.toggle = true
            return true
        end
        if not self.open then return false end
        if character >= 32 and character <= 126 then self:edit(0, 0, string.char(character)) end
        return true
    end
    if not self.open then return false end
    if pressed or event:hasType(Event.Type.KeyRepeat) then
        local key = event.key
        if key == Key.Enter and pressed then
            self.pending = self.line
            self.line, self.cursor, self.selected = "", 0, false
        elseif key == Key.Escape then self.toggle = true
        elseif key == Key.A and event:hasType(Event.Type.HasControlModifier) then self.selected = true
        elseif key == Key.Backspace then self:edit(1, 0, "")
        elseif key == Key.Delete then self:edit(0, 1, "")
        elseif key == Key.Home then self.cursor, self.selected = 0, false
        elseif key == Key.End then self.cursor, self.selected = #self.line, false
        elseif key == Key.Left then self.cursor, self.selected = self.selected and 0 or math.max(0, self.cursor - 1), false
        elseif key == Key.Right then self.cursor, self.selected = self.selected and #self.line or math.min(#self.line, self.cursor + 1), false
        elseif key == Key.PageUp then self.scroll = math.min(math.max(0, #self.lines - visibleLines), self.scroll + visibleLines)
        elseif key == Key.PageDown then self.scroll = math.max(0, self.scroll - visibleLines)
        end
        self.dirty = true
    end
    return true
end

function DebugConsole:edit(left, right, value)
    local before = self.selected and "" or self.line:sub(1, math.max(0, self.cursor - left))
    local after = self.selected and "" or self.line:sub(self.cursor + right + 1)
    if #before + #value + #after > 240 then return end
    self.line, self.cursor, self.selected = before .. value .. after, #before + #value, false
    self.dirty = true
end

local function lookup(records, token, systemId)
    local id = token:match("^%d+$") and tonumber(token)
    local match
    for _, record in pairs(records) do
        if (not systemId or record.fields.System == systemId)
           and (record.id == id or record.name:lower() == token:lower()) then
            if match then return nil, "Ambiguous name: " .. token end
            match = record
        end
    end
    return match, not match and "Unknown ID or name: " .. token
end

function DebugConsole:diagnose(mission)
    local port, loc = self.port(), mission.fields.AvailLoc
    local function test(name, passed, value)
        self:print(("%-18s %s  %s"):format(name, passed and "pass" or "fail", value))
    end
    local offer
    if port and loc == 0 then
        for _, candidate in ipairs(port.computerOffers) do if candidate.id == mission.id then offer = candidate end end
    elseif port and loc == 1 then
        if port.barOffer and port.barOffer.id == mission.id then offer = port.barOffer end
    end
    local probe = offer or self.rules:rollOffer(mission, port and port.object, self.pilot, function() return 1 end)
    local name = probe and probe.name or self.rules:substitute(mission.name, {}, self.pilot)
    self:print(("%d  %s  (%s)"):format(mission.id, name, locationNames[loc] or "unknown"))
    self.rules:report(self.pilot, "text", probe or mission, "name", nil, name)
    local reason = self.rules:unavailable(mission, port and port.object, self.pilot, loc, test)
    local service = port and (loc == 0 and port.services.missions or loc == 1 and port.services.bar)
    test("Local service", service, locationNames[loc] or "unknown")
    test("Offer selectors", probe, probe and "destinations resolved" or "no candidate")
    if loc == 0 then
        local load = probe and mission.fields.PickupMode == 0 and probe.cargoQuantity or 0
        local hold = self.freeHold()
        test("Cargo hold", load <= hold, ("%d required, %d free%s"):format(load, hold, offer and "" or " (sample roll)"))
    elseif loc == 1 then
        test("Bar selection", offer, port and port.barOffer and ("picked " .. port.barOffer.id) or "no offer")
    end
    self:print(offer and not reason and service and ("Offered here via " .. locationNames[loc]) or "No offer here")
end

function DebugConsole:run(command)
    local action, value = command.action, command.value
    local pilot, rules = self.pilot, self.rules
    if action == "help" then
        self:print("bits | bit N | set N [N ...] | clear N [N ...]")
        self:print("mission ID | offer ID | active")
        self:print("complete ID | fail ID | abort ID (use mission IDs)")
        self:print(ConsoleCommands.help.go)
        self:print("credits N | forklift | log on | log off | help")
        self:print("god | shields | armor | outfits | ships | cargo | mass, each on|off (outfits, ships: Earth)")
    elseif action == "bits" then
        local bits = {}
        for index = 0, 511 do if pilot.tracker:isSet(index) then bits[#bits + 1] = index end end
        self:print(#bits > 0 and "Set bits:" or "No bits set")
        for first = 1, #bits, 24 do self:print(table.concat(bits, " ", first, math.min(#bits, first + 23))) end
    elseif action == "bit" then
        local index = command.bits[1]
        self:print(("Bit %d: %s"):format(index, pilot.tracker:isSet(index) and "set" or "clear"))
    elseif action == "set" or action == "clear" then
        local words = {}
        for index, number in ipairs(command.bits) do words[index] = number + (action == "clear" and 1000 or 0) end
        assert(pilot.tracker:applyBits(words))
        self:print(action .. " " .. table.concat(command.bits, " "))
        self.changed(true)
    elseif action == "credits" then
        pilot.credits = value
        self:print("Credits: " .. value)
        self.changed(false)
    elseif Cheats.isName(action) then
        Cheats.set(action, command.enabled)
        -- Cargo bought over capacity is real and saved; the mark lets the pilot file load with it.
        if action == "cargo" and command.enabled then pilot.cargoCheat = true end
        if self.cheatChanged then self.cheatChanged(action) end
        self:print(("%s %s"):format(action, command.enabled and "on" or "off"))
        self.changed(false)
    elseif action == "forklift" then
        -- WP6.15: stands in for the title-screen egg until WP6.1 builds the title screen.
        local granted = self.forklift and self.forklift()
        self:print(granted and "Forklift installed." or "The forklift is already installed.")
        self.changed(false)
    elseif action == "log" then
        local ok, problem = self:setLog(command.enabled)
        self:print(ok and (command.enabled and ("Logging to " .. self.path) or "Log off") or problem)
    elseif action == "active" then
        local active = rules:active(pilot)
        for _, view in ipairs(active) do
            self:print(("%d  %s (instance %d)"):format(view.id, view.name, view.instanceId))
            rules:report(pilot, "text", view, "name", nil, view.name)
        end
        if #active == 0 then self:print("No active missions") end
    elseif action == "go" then
        local system, problem = lookup(self.galaxy.systems, command.system)
        if not system then return self:print(problem) end
        local stellar
        if command.stellar then
            stellar, problem = lookup(self.galaxy.objects, command.stellar, system.id)
            if not stellar then return self:print(problem) end
            if bit.band(stellar.fields.Flags, 1) == 0 then return self:print(stellar.name .. " cannot be landed on") end
        end
        self:close()
        self.move(system, stellar)
        self:print("Arrived at " .. (stellar and stellar.name or system.name))
    else
        local mission = rules.missions[value]
        if not mission then return self:print("Unknown mission " .. value) end
        if action == "mission" then return self:diagnose(mission) end
        local instance
        for _, view in ipairs(rules:active(pilot)) do
            if view.id == value then instance = view.instanceId; break end
        end
        if action == "offer" then
            if instance then return self:print("Mission is already active") end
            local port = self.port()
            local offer = rules:rollOffer(mission, port and port.object, pilot, self.random)
            if not offer then return self:print("No destination or return candidate here. Land first if the mission returns to its origin.") end
            self:close()
            self.offer(offer)
        elseif instance then
            local ok, result
            if action == "complete" then ok, result = rules:complete(pilot, instance, nil, true)
            else ok, result = rules:fail(pilot, instance, action == "abort") end
            if not ok then return self:print(result) end
            self:print(action .. " " .. value)
            self.changed(true)
            if #result > 0 then
                self:close()
                self.show(result)
            end
        else
            self:print("No active instance of " .. value)
        end
    end
end

-- Process input between frames. Return true if that frame belongs to the overlay.
function DebugConsole:update()
    local wasOpen = self.open
    if self.toggle then
        self.toggle = false
        if self.open then self:close()
        elseif self.available() then
            self.open, self.dirty = true, true
            self.pause()
            self.scene:replaceEntity(self.index, self.layer)
        end
    end
    if self.open and self.pending then
        local line = self.pending
        self.pending = nil
        if line:match("%S") then
            self:print("> " .. line)
            local command, problem = ConsoleCommands.parse(line)
            if command then self:run(command) else self:print(problem) end
        end
    end
    if self.open and self.dirty then self:draw() end
    return wasOpen or self.open
end
