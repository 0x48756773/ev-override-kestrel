FlightBoarding = {}
FlightBoarding.__index = FlightBoarding

local buttons = { [1] = 7076, [2] = 7078, [3] = 7080, [4] = 7082, [6] = 7086, [7] = 7088 }
local actions = { [2] = "cargo", [3] = "credits", [4] = "ammo", [6] = "fuel" }
local numbers = { "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten" }
local white, grey = Color(244, 244, 244, 255), Color(68, 68, 68, 255)

function FlightBoarding.new(options)
    return setmetatable({ options = options, index = options.scene:addEntity(options.closed),
        random = function(n) return options.traffic.random(n) - 1 end }, FlightBoarding)
end

function FlightBoarding:show(message)
    self.options.traffic.comms:showNotice(message, 120)
end

function FlightBoarding:clearNotice()
    self.options.traffic.comms:clearNotice()
end

function FlightBoarding:press(down)
    local pressed = down and not self.held
    self.held = down
    return pressed
end

local function personMarker(ship)
    return ship.personMarker or (ship.person and ship.person.id - 128)
end

local function ammunition(ship)
    local state = ship.weaponState or ship.motionStats
    if state then return state.ammunition end
    local fields = ship.person and ship.person.fields or ship.class.fields
    local stock = {}
    for slot, id in ipairs(fields.WeapType) do
        if id >= 128 and fields.WeapCount[slot] > 0 then
            stock[id] = (stock[id] or 0) + math.max(0, fields.AmmoLoad[slot])
        end
    end
    return stock
end

function FlightBoarding:tryBoard()
    local c = self.options
    local ship = c.traffic.panel.target
    if not ship then return end
    local marker, condition = personMarker(ship), c.pilot.condition
    local allowed, message = BoardingRules.check({ motion = c.body.motion, system = c.pilot.systemId,
        dying = condition.dying or condition.destroyed }, {
        present = ship.entry == c.traffic.epoch and CombatPanelRules.present(ship),
        boarded = ship.boarded, disabled = ship.condition.disabled,
        system = ship.systemId or c.traffic.system.id, personMarker = marker,
        motion = ship.body.motion, width = ship.sprite.frameWidth, height = ship.sprite.frameHeight,
    })
    if not allowed then
        if message then self:show(message) end
        return
    end
    local cargo
    if ship.mission and c.traffic.missionFlight then
        local _, stats = c.ship()
        local loaded, problem
        loaded, problem, cargo = c.traffic.missionFlight:board(ship, stats.Holds)
        if not loaded then self:show(problem); return end
    end
    ship.boarded = true
    c.body.velocity = ship.body.velocity
    self:clearNotice()
    if cargo and c.traffic.messages then c.traffic.messages:show(FlightMessageRules.retrieved(cargo), 250, "open") end
    local plunder, penalty = BoardingRules.disposition(marker, ship.missionShip or ship.mission, ship.missionAllowsPlunder)
    if penalty then c.legal:event(c.pilot, c.pilot.systemId, ship.govt, "Board") end
    -- 0x10027830 applies the boarding penalty before either the offer or ordinary plunder, then calls the police.
    local ai = c.traffic.ai
    if penalty and c.traffic.comms:offerLinked(ship, true, function()
        if ai then ai:samaritan(ship) end
    end) then return end
    if penalty and ai and FlightBoarding.recoverable(ship) and ai:recoverFighter(ship) then
        c.traffic.comms:showNotice(FlightBoarding.bayMessage, 250, "open") -- snd 154 (Beep5)
    elseif plunder then
        self:open(ship)
    end
    if penalty and ai then ai:samaritan(ship) end
end

FlightBoarding.bayMessage = "You added this ship to your fighter bay."

function FlightBoarding.recoverable(ship)
    local fields = ship.person and ship.person.fields
    return not CommunicationsRules.linkedMission(fields, true)
end

function FlightBoarding:open(ship)
    local c = self.options
    -- WP6.24 statistics: a ship counts as boarded once.
    if PilotStats and not ship.boardedCounted then
        ship.boardedCounted = true
        PilotStats.add(c.pilot, "boarded")
    end
    local class, stats = c.ship()
    local panel = c.traffic.panel
    local weapons = panel:weaponState(c.pilot, stats, class).weapons
    local ammoTypes = BoardingRules.ammoTypes(weapons, panel.catalog.weapons)
    local escorts = {}
    for _, other in ipairs(c.traffic.ships) do
        if other.playerEscort then
            escorts[#escorts + 1] = { present = CombatPanelRules.present(other), playerLeader = true,
                aiType = other.aiType, missionShip = other.missionShip or other.mission, class = other.class.fields }
        end
    end
    self.chance = BoardingRules.startChance(self.random)
    self.loot = BoardingRules.loot(ship.class.fields, ship.booty, ship.person and ship.person.fields.Credits,
        ammunition(ship), function(id) return ammoTypes[id] and c.outfits.ammoOutfit[id] end, self.random)
    self.odds = BoardingRules.captureOdds(class.fields.Crew, ship.class.fields.Crew, escorts,
        c.pilot.outfits, c.outfits.outfits, self.random)
    self.target = ship

    local view = ClassicDialog.layout(1011, c.width, c.height)
    view.canvas = Canvas(Size(view.width, view.height))
    view.layer = ClassicDialog.position(SceneEntity(view.canvas), view.left, view.top)
    view.font = ClassicDialog.font(10)
    for item, id in pairs(buttons) do
        local frame = view.itemFrames[item]
        -- The native dialog stretches its fuel picture over a one-pixel margin.
        if item == 6 then frame = { x = frame.x + 1, y = frame.y + 1, width = 59, height = 23 } end
        ClassicDialog.pictureButton(view.layer, frame, id, id + 1, function() self:click(item) end)
    end
    self.view = view
    self:draw()
    c.scene:replaceEntity(self.index, view.layer)
    c.pause()
end

function FlightBoarding:draw()
    local c, view, loot = self.options, self.view, self.loot
    local canvas, frame = view.canvas, view.itemFrames[5]
    canvas.penColor = grey
    canvas:fillRect(Rect(0, 0, view.width, view.height))
    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(frame.x, frame.y, frame.width, frame.height))
    canvas.font, canvas.penColor = view.font, white
    local outfit = loot.weapon and c.outfits.outfits[c.outfits.ammoOutfit[loot.weapon]]
    local lines = {
        ("Cargo: %s"):format(loot.cargo > 0 and ("%d tons of %s"):format(loot.cargo, c.cargoNames[loot.commodity]) or "None"),
        ("Credits: %d"):format(loot.credits),
        ("Ammunition: %s"):format(loot.ammo > 0 and ("%d %s"):format(loot.ammo, outfit.name) or "None"),
        ("Fuel: %d"):format(loot.fuel),
        c.legal:hasFlag(self.target.govt, "derelict") and "Cannot be captured" or ("Capture odds: %d%%"):format(self.odds),
    }
    for line, value in ipairs(lines) do ItemGrid.textAt(canvas, value, frame.x + 4, frame.y + 2 + (line - 1) * 13) end
    canvas:rebuildEntityTexture()
end

function FlightBoarding:close(velocity)
    local c = self.options
    c.scene:replaceEntity(self.index, c.closed)
    self.view, self.target, self.loot, self.chance = nil, nil, nil, nil
    c.resume(velocity)
end

function FlightBoarding:key(event)
    if not self.view then return false end
    if self.view.key then self.view.key(event) end
    return true
end

function FlightBoarding:breakup(pool)
    local condition = self.target.condition
    DamageRules.setPool(condition, pool)
    condition.deathRemaining = 0
    self:close()
    self:show(BoardingRules.messages.destruct)
end

local function placeEscort(traffic, ship, position)
    local heading = traffic.random(360) - 1
    local radians = math.rad(heading)
    ship.body.position = Point(position.x + 75 * math.cos(radians), position.y + 75 * math.sin(radians))
end

function FlightBoarding:choose(item)
    local c, target = self.options, self.target
    local choice = CaptureRules.choice[item]
    if choice == "take" then
        self.view = CaptureDialog.rename(c.width, c.height, target.class.name, c.beep)
        c.scene:replaceEntity(self.index, self.view.layer)
    elseif choice == "escort" then
        local snapshot = CaptureRules.escortRecord(target.shipId, 0, target.class.fields.Armor, target.fuel)
        local id = assert(CaptureRules.addEscort(c.pilot, snapshot, c.loadShip))
        target.escortId, target.playerEscort, target.aiType, target.boarded = id, true, 6, true
        target.govt, target.person, target.personMarker, target.target = -1, nil, nil, nil
        target.condition = DamageRules.new(target.class, { escort = true, pool = 0 })
        target.escortPool = target.condition.pool
        FlightMotion.applyStats(target.body, target.class, target.motionStats, not c.pilot.strict, target.skill)
        placeEscort(c.traffic, target, target.body.position)
        c.traffic.panel.target = nil
        self:close()
        self:show(CaptureRules.messages.escort)
    end
end

function FlightBoarding:finishRename()
    local c, target, view = self.options, self.target, self.view
    if not view.action then return end
    local name, message = CaptureRules.rename(view.action, view.name)
    if not name then
        if message then self:close(); self:show(message) end
        return
    end
    local id, problem = CaptureRules.swap(c.pilot, c.ship(), target, name, c.shipyard, c.loadShip, self.random)
    if not id then
        self:close()
        self:show(problem)
        return
    end
    local velocity = target.pausedVelocity
    local old = c.traffic:spawnCaptured(id, c.pilot.escorts[id], c.body.position)
    old.body.rotation = c.body.rotation
    placeEscort(c.traffic, old, c.body.position)
    c.body.position, c.body.rotation = target.body.position, target.body.rotation
    c.traffic:remove(target, false)
    c.traffic.panel.target = nil
    c.setPlayerShip(target.class)
    self:close(velocity)
    self:show(CaptureRules.messages.take)
end

function FlightBoarding:capture()
    local c = self.options
    local result = CaptureRules.attempt(self.odds, c.legal:hasFlag(self.target.govt, "derelict"), self.random, function()
        local count = 0
        for _, ship in ipairs(c.traffic.ships) do
            if CaptureRules.isEscort(ship) then count = count + 1 end
        end
        return count
    end)
    if result == "choice" then
        if PilotStats then PilotStats.add(c.pilot, "captured") end
        self:clearNotice()
        self.view = CaptureDialog.choose(c.width, c.height, function(item) self:choose(item) end)
        c.scene:replaceEntity(self.index, self.view.layer)
    elseif result == "destruct" then
        self:breakup(-32000)
    else
        if result == "failed" then self:close() end
        self:show(CaptureRules.messages[result])
    end
end

function FlightBoarding:take(action, available)
    local c, loot = self.options, self.loot
    local pilot = c.pilot
    local _, stats = c.ship()
    if action == "credits" then
        pilot.credits = math.min(CommodityTrade.maxCredits, pilot.credits + available)
        return "You stole all the credits from this ship."
    elseif action == "cargo" then
        local amount = math.min(available, CommodityTrade.freeHold(pilot, stats.Holds))
        if amount <= 0 then return "You couldn't store any of the cargo you salvaged from this ship." end
        local commodity = loot.commodity
        pilot.cargo[commodity] = (pilot.cargo[commodity] or 0) + amount
        return ("You salvaged %d tons of %s from this ship."):format(amount, c.cargoNames[commodity])
    elseif action == "ammo" then
        local id = c.outfits.ammoOutfit[loot.weapon]
        local outfit = c.outfits.outfits[id]
        local count, mass = pilot.outfits[id] or 0, outfit.fields.Mass
        local amount = math.min(available, outfit.fields.Max - count)
        if mass > 0 then amount = math.min(amount, math.floor(stats.freeMass / mass)) end
        if amount <= 0 then return "You couldn't store any of the ammo you salvaged from this ship." end
        pilot.outfits[id] = count + amount
        c.statsChanged()
        local name = amount == 1 and outfit.lowerName or outfit.pluralName
        return ("You salvaged %s %s from this ship."):format(numbers[amount] or tostring(amount), name)
    end
    local amount = math.min(available, math.floor(stats.Fuel - pilot.fuel))
    if amount <= 0 then return "You couldn't store any of the fuel you transferred from this ship." end
    pilot.fuel = pilot.fuel + amount
    if pilot.fuel == stats.Fuel then return "You filled your tanks with fuel from this ship." end
    return "You transferred all of this ship's fuel to your tanks."
end

function FlightBoarding:click(item)
    if item == 1 then
        self:close()
        return
    end
    if item == 7 then
        self:capture()
        return
    end
    local action = actions[item]
    if not action or self.loot[action] <= 0 then
        self.options.beep:play()
        return
    end
    local message = self:take(action, self.loot[action])
    self.loot[action] = 0
    local destroyed
    self.chance, destroyed = BoardingRules.takeChance(self.chance, action, self.random)
    if destroyed then
        self:breakup(-(self.target.condition.maxArmor + 1))
        return
    end
    self:draw()
    self:show(message)
end
