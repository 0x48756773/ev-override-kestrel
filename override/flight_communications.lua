FlightCommunications = {}
FlightCommunications.__index = FlightCommunications

local Rules, band = CommunicationsRules, bit.band
local ink, black = Color(220, 244, 219, 255), Color(0, 0, 0, 255)
local green = Color(87, 125, 91, 255)

local function reference(kind, id)
    return Resource.Descriptor.typedIdentified(kind, id)
end

local function originalText()
    local lists = {}
    return {
        string = function(id)
            local reader = Resource.Reader(reference("STR ", id))
            if reader.isValid then return reader:readPStr() end
        end,
        list = function(id, index)
            local list = lists[id]
            if not list then
                list = {}
                local reader = Resource.Reader(reference("STR#", id))
                if reader.isValid then
                    for i = 1, reader:readShort() do list[i] = reader:readPStr() end
                end
                lists[id] = list
            end
            if index then return list[index] end
            return list
        end,
    }
end

function FlightCommunications.new(options)
    local notice = Canvas(Size(options.flightWidth - 24, 38))
    notice.font = ClassicDialog.font(12)
    local layer = ClassicDialog.position(SceneEntity(notice), 12, options.height - 44)
    layer.hidden = true
    local noticeIndex = options.scene:addEntity(layer)
    return setmetatable({
        options = options, resources = originalText(), index = options.scene:addEntity(options.closed),
        notice = notice, noticeLayer = layer, noticeIndex = noticeIndex, frame = 0, scanSeen = {},
        clearanceGiven = os.getenv("EVO_CLEARANCE") == "given",
        random = function(n) return options.traffic.random(n) - 1 end,
        cues = { open = options.loadCue(154), reply = options.loadCue(151), close = options.loadCue(152),
            refuse = options.loadCue(153), boarding = options.loadCue(390) },
    }, FlightCommunications)
end

-- WP6.8: the flight area changed size; the status line spans its bottom.
function FlightCommunications:relayout(flightWidth, height)
    local c = self.options
    c.flightWidth, c.height = flightWidth, height
    local notice = Canvas(Size(flightWidth - 24, 38))
    notice.font = ClassicDialog.font(12)
    local layer = ClassicDialog.position(SceneEntity(notice), 12, height - 44)
    layer.hidden = true
    c.scene:replaceEntity(self.noticeIndex, layer)
    self.notice, self.noticeLayer = notice, layer
    if self.noticeText and self.noticeEnd and self.noticeEnd > self.frame then
        self:showNotice(self.noticeText, self.noticeEnd - self.frame, nil, false)
    end
end

-- WP6.17: the caption of a voice clip. It is logged, and shown on the status line when captions are on: below
-- the message already there (an escort order plays its clip as it is shown), or alone.
function FlightCommunications:caption(text)
    if not text then return end
    MessageLog.session:add(text, "caption")
    if self.noticeText and self.noticeEnd and self.noticeEnd > self.frame then
        self:showNotice(self.noticeText .. "\n" .. text, self.noticeEnd - self.frame, nil, false)
    else
        self:showNotice(text, 120, nil, false)
    end
end

function FlightCommunications.hook(traffic, name)
    return function(ship, record, ...)
        local comms = traffic.comms
        if comms then comms[name](comms, ship, record, ...) end
    end
end

function FlightCommunications:government(id)
    local government = self.options.legal:government(id)
    return government and government.fields.Flags or 0
end

function FlightCommunications:landingRefusal(stellar)
    local c = self.options
    if Rules.dominated(c.pilot, stellar) or Rules.cleared(self.clearance, stellar.id, c.traffic.epoch, self.frame)
        or Rules.missionLanding(c.pilot, stellar) then return end
    return c.legal:landingRefusal(c.pilot, stellar)
end

-- WP6.39: the Land key asks first, as the original's does, from any distance. Returns nil when the ship may land, "asked"
-- when this press made the request, or "waiting" while the final clearance hasn't come.
function FlightCommunications:requestLanding(stellar)
    local c = self.options
    local epoch = c.traffic.epoch
    if Rules.cleared(self.clearance, stellar.id, epoch, self.frame) then return nil end
    -- Nobody answers on an uninhabited world, and the original clears the ship at once. The checks stage their landings
    -- and go without the request too, apart from -KeysCheck.
    if band(stellar.fields.Flags, 0x20) ~= 0 or self.clearanceGiven then
        self.clearance = Rules.stellarClearance(stellar.id, epoch, self.frame)
        return nil
    end
    if Rules.awaiting(self.clearance, stellar.id, epoch) then return "waiting" end
    self.clearance = Rules.initialClearance(stellar.id, epoch)
    self.clearance.object = stellar
    local position = c.position()
    -- Close by, the final clearance comes on the next step and is the only answer.
    if not Rules.nearStellar(position.x - stellar.fields.xPos, position.y - stellar.fields.yPos) then
        self:showNotice(Rules.landingReply(false, band(stellar.fields.Flags, 0x10) ~= 0, stellar.name, c.pilot.name, self.random),
            250, "reply")
    end
    return "asked"
end

-- Once a game step. Another selection, or the hyperspace mode, gives the clearance up.
function FlightCommunications:stepClearance()
    local c, clearance = self.options, self.clearance
    if not clearance then return end
    local selected = c.selected()
    -- Choosing a hyperspace destination leaves no stellar selected.
    if clearance.epoch ~= c.traffic.epoch or not selected and c.traffic.panel.nav == "hyperspace"
        or selected and selected.id ~= clearance.stellar or clearance.expires and self.frame >= clearance.expires then
        self.clearance = nil
        return
    end
    local stellar = clearance.object
    if clearance.expires or not stellar then return end
    local position = c.position()
    if Rules.nearStellar(position.x - stellar.fields.xPos, position.y - stellar.fields.yPos) and not self:landingRefusal(stellar) then
        self.clearance = Rules.stellarClearance(stellar.id, c.traffic.epoch, self.frame)
        self:showNotice(Rules.landingReply(true, band(stellar.fields.Flags, 0x10) ~= 0, stellar.name, c.pilot.name, self.random),
            250, "reply")
    end
end

-- WP6.17: every message goes into the log. logKind false is a redraw (a resize, a caption added to a message
-- already shown) and logs nothing.
function FlightCommunications:showNotice(text, frames, cue, logKind)
    if not text then return end
    if logKind ~= false and MessageLog then MessageLog.session:add(text, logKind or "message") end
    local canvas = self.notice
    canvas:clear()
    local width = self.options.flightWidth - 24
    canvas:layoutTextInBounds(text:gsub("\r", "\n"), Size(width - 8, 34))
    canvas.penColor = black
    canvas:fillRect(Rect(0, 0, width, 38))
    canvas.penColor = ink
    canvas:drawText(Point(4, 2))
    canvas:rebuildEntityTexture()
    self.noticeLayer.hidden = false
    self.noticeText, self.noticeEnd = text, self.frame + frames
    if cue then self.cues[cue]:play() end
end

function FlightCommunications:clearNotice()
    self.noticeText, self.noticeEnd, self.noticeLayer.hidden = nil, nil, true
end

function FlightCommunications:shipName(ship)
    local pilot = self.options.pilot
    local mission = ship.mission and pilot.tracker.instances[ship.mission]
    return mission and mission.details.specialShipName or ship.name or ship.person and ship.person.name or ship.class.name
end

function FlightCommunications:message(ship, record, kind, pick, serious)
    local pilot, ai = self.options.pilot, self.options.traffic.ai
    local shipName = kind == "scanMission" or kind == "boarded"
    local names = { ship = shipName and ship.class.name or self:shipName(ship),
        playerShip = pilot.shipName, pilot = pilot.name }
    if kind == "scan511" then serious = ai.w.scanCount >= 31 end
    self:showNotice(Rules.message(self.resources, kind, names, pick, serious))
end

function FlightCommunications:cry(ship, record)
    local traffic = self.options.traffic
    if record.person ~= -1 or self.noticeEnd and self.noticeEnd > self.frame
        or self.options.pilot.condition.dying then return end
    local w = traffic.ai.w
    if AIRules.friendly(w, record) and not AIRules.attacking(w, record, w.ships[0]) then
        self:message(ship, record, "cry", self.random(20))
    end
end

function FlightCommunications:quote(ship, record)
    local fields = ship.person and ship.person.fields
    if fields and fields.HailQuote > 0 then self:message(ship, record, "quote", fields.HailQuote) end
end

function FlightCommunications:linkedAvailable(id)
    local c = self.options
    return c.missions:linkedAvailable(id, c.pilot, CommodityTrade.missionFreeHold(c.pilot, c.stats().Holds))
end

function FlightCommunications:personHail(ship, record)
    local person, c = ship.person, self.options
    if not person then return end
    local ai, pilot = c.traffic.ai, c.pilot
    local departing = (record.goal == 2 or record.goal == 3 or record.goal == 11)
        and (record.maneuver == 4 or record.maneuver == 13)
    local quote = Rules.personHail(person.fields, {
        active = not (pilot.killedPersons or {})[person.id], cloaked = ai.w.cloak,
        jumping = ai:player().jump > 0, dying = ship.condition.dying, disabled = ship.condition.disabled == true,
        departing = departing, grudge = (pilot.personGrudges or {})[person.id],
        friendly = AIRules.friendly(ai.w, record), leaving = record.goal == 2,
        hailed = ship.personHailed, playerAI = ai.options.playerShip().fields.InherentAI,
    }, function() return self:linkedAvailable(person.fields.LinkMission) end, self.random,
        not self.noticeEnd or self.noticeEnd <= self.frame)
    if quote then
        self:message(ship, record, "quote", quote)
        ship.personHailed = true
    end
end

function FlightCommunications:offerLinked(ship, boarded, after)
    local c, person = self.options, ship.person
    local id = Rules.linkedMission(person and person.fields, boarded)
    if not id or (c.pilot.killedPersons or {})[person.id] then return false end
    local mission = self:linkedAvailable(id)
    if not mission then return false end
    local offer = c.missions:rollOffer(mission, nil, c.pilot, c.missionRandom, self:shipName(ship))
    if not offer then return false end
    if boarded then self.cues.boarding:play() end
    c.offerPerson(offer, function(instanceId)
        local flags = person.fields.Flags
        if Rules.consumePerson(flags, boarded, instanceId) then
            c.pilot.killedPersons = c.pilot.killedPersons or {}
            c.pilot.killedPersons[person.id] = true
            if c.pilot.personGrudges then c.pilot.personGrudges[person.id] = nil end
        end
        if instanceId then
            if not boarded and band(flags, 0x800) ~= 0 and ship.ai then
                ship.ai.goal, ship.ai.jump, ship.ai.target, ship.ai.tick = 2, 1, -1, c.traffic.ai.ticks
            end
            if c.traffic.missionFlight then
                c.traffic.missionFlight:start(instanceId, not boarded and band(flags, 0x40) ~= 0 and ship or nil)
            end
        end
        if after then after() end
    end)
    return true
end

function FlightCommunications:scan(ship, record)
    local c = self.options
    local id, fails = c.missions:scanCargo(c.pilot, ship.govt, record.ai)
    if not id then return end
    local failed = fails and not self.scanSeen[id]
    record.goal, record.target = 4, 0
    self:message(ship, record, "scan", nil, failed)
    self.scanSeen[id] = true
    if failed then c.missions:fail(c.pilot, id) end
end

local function paragraph(canvas, text, frame)
    canvas:layoutTextInBounds(text, Size(frame.width - 8, frame.height - 4))
    canvas:drawText(Point(frame.x + 4, frame.y + 2))
end

local function portrait(view, item, picture)
    local frame, size = view.itemFrames[item], picture.size
    if size.width > frame.width or size.height > frame.height then return end
    ClassicDialog.attach(view.layer, picture, frame.x + (frame.width - size.width) / 2,
        frame.y + (frame.height - size.height) / 2)
end

local function button(view, item, pictureId, label, callback)
    local frame = view.itemFrames[item]
    local normal, pressed = reference("PICT", pictureId), reference("PICT", pictureId + 1)
    if normal:valid() and pressed:valid() then
        local a, b = Legacy.Macintosh.Picture(normal).size, Legacy.Macintosh.Picture(pressed).size
        if a.width == frame.width and b.width == frame.width and a.height == frame.height and b.height == frame.height then
            return ClassicDialog.pictureButton(view.layer, frame, pictureId, pictureId + 1, callback)
        end
    end
    return ClassicDialog.textButton(view.layer, frame, label, view.font, callback)
end

function FlightCommunications:draw()
    local session, view = self.session, self.view
    local canvas = view.canvas
    canvas.penColor = black
    canvas:fillRect(Rect(0, 0, view.width, view.height))
    canvas.penColor = green
    canvas:drawRect(Rect(0, 0, view.width - 1, view.height - 1))
    local box = view.itemFrames[session.payment and 3 or session.stellar and 4 or 10]
    canvas:drawRect(Rect(box.x, box.y, box.width, box.height))
    canvas.penColor = ink
    if session.payment then
        local amount = tostring(session.payment.price):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
        paragraph(canvas, (session.stellar and "Pay us " or "Pay me ") .. amount .. " credits.", box)
    else
        paragraph(canvas, session.text or " ", box)
        if session.stellar then
            local stellar = session.stellar
            local classification = self.resources.string(7000 + stellar.id - 128)
                or self.resources.list(1100, stellar.id - 127)
            local status = Rules.dominated(self.options.pilot, stellar) and "\nStatus: Dominated" or ""
            paragraph(canvas, stellar.name .. "\n" .. (classification or "") .. status, view.itemFrames[6])
        else
            local ship = session.ship
            local government = self.options.legal:government(ship.govt)
            paragraph(canvas, (government and government.shortName or "Independent") .. "\n" .. self:shipName(ship),
                view.itemFrames[12])
        end
    end
    canvas:rebuildEntityTexture()
end

function FlightCommunications:viewDialog(id)
    local c, session = self.options, self.session
    local view = ClassicDialog.layout(id, c.width, c.height)
    view.canvas = Canvas(Size(view.width, view.height))
    view.layer = ClassicDialog.position(SceneEntity(view.canvas), view.left, view.top)
    view.font = ClassicDialog.font(10)
    view.canvas.font = view.font
    local function item(index, picture, label)
        button(view, index, picture, label, function() self:choose(index) end)
    end
    if id == 1008 then
        item(1, 7060, "Pay")
        item(2, 7062, "Haggle")
    elseif id == 1009 then
        item(1, 7034, "Close")
        item(2, session.refused and 7042 or 7036, "Request Permission to Land")
        local dominated = Rules.dominated(c.pilot, session.stellar)
        item(3, dominated and 7068 or 7084, dominated and "Release Tribute" or "Demand Tribute")
        local icon = c.stellarIcon(session.stellar.id)
        if icon then portrait(view, 5, icon) end
    else
        item(1, 7034, "Close")
        item(2, session.state.dismiss and 7068 or session.state.hostile and 7048 or 7040, "Make Request")
        item(3, 7036, "Send Greeting")
        local picture, size = SpriteIndex.displayPicture(5300 + session.ship.shipId - 128)
        if picture then
            local entity = SceneEntity(picture)
            entity.size = Size(size.width, size.height)
            portrait(view, 11, entity)
        end
    end
    self.view = view
    self:draw()
    c.scene:replaceEntity(self.index, view.layer)
end

function FlightCommunications:reply(list, group, suffix)
    local id, item = Rules.reply(list, group, self.session.pick)
    self.session.text = (self.resources.list(id, item) or "") .. (suffix or "")
end

function FlightCommunications:openStellar(stellar)
    local c = self.options
    local government, pick = stellar.fields.Govt, self.random(5)
    local flags = self:government(government)
    local price = Rules.stellarPrice(c.pilot.credits, flags, self.random)
    if self.stellarRoll == nil then self.stellarRoll = self.random(100) end
    self.session = { stellar = stellar, pick = pick, price = price,
        refused = c.legal:landingRefusal(c.pilot, stellar) ~= nil and not Rules.missionLanding(c.pilot, stellar),
        bribable = Rules.stellarCanBribe(government, flags, self.stellarRoll) }
    if self.session.refused and not Rules.dominated(c.pilot, stellar) then self:reply(3000, 2)
    else self:reply(3002, 0, stellar.name .. ".") end
    self:viewDialog(1009)
end

function FlightCommunications:reserve(stellar)
    local pilot = self.options.pilot
    pilot.tribute = pilot.tribute or {}
    local state = pilot.tribute[stellar.id]
    if not state then
        state = { remaining = Rules.defenseStock(stellar.fields.DefCount) }
        pilot.tribute[stellar.id] = state
    end
    return state
end

function FlightCommunications:deployDefense(stellar, slots)
    if slots < 1 then return end
    local state, traffic = self:reserve(stellar), self.options.traffic
    state.remaining = Rules.deployDefense(state.remaining, slots, function()
        return traffic:launchDefender(stellar)
    end, OriginalBehaviour.isFixed("tributeFailedLaunch"))
end

function FlightCommunications:tributeAction()
    local c, session = self.options, self.session
    local stellar = session.stellar
    local action, events, slots = Rules.demandTribute(c.pilot, stellar, session.demanded,
        c.traffic:defenderCount(stellar.id))
    Rules.tributePenalty(c.legal, c.pilot, stellar, events)
    session.refused = true
    if action == "refuse" then self:reply(3002, 1)
    elseif action == "defend" then
        self:reply(3002, 2)
        self:deployDefense(stellar, slots)
    else
        self.clearance = nil
        if action == "surrender" then self:reserve(stellar).days = 0
        else c.pilot.tribute[stellar.id] = nil end
        local entry = action == "surrender" and 26 or 36
        if band(stellar.fields.Flags, 0x10) ~= 0 then entry = entry + 1 end
        session.text = self.resources.list(3002, entry)
        self:viewDialog(1009)
        c.save()
    end
    session.demanded = true
end

function FlightCommunications:returnDefenders(ships)
    for _, ship in ipairs(ships) do
        local stellar = ship.defenseStellar
        if stellar and not ship.removed and not ship.condition.dying and not ship.condition.destroyed then
            local state = self:reserve(stellar)
            state.remaining = state.remaining + 1
        end
    end
end

function FlightCommunications:saveState()
    local c = self.options
    local states
    for _, ship in ipairs(c.traffic.ships) do
        local stellar = ship.defenseStellar
        if stellar and not ship.removed and not ship.condition.dying and not ship.condition.destroyed then
            states = states or setmetatable({}, { __index = c.pilot })
            if not rawget(states, "tribute") then
                states.tribute = {}
                for id, value in pairs(c.pilot.tribute) do
                    states.tribute[id] = { remaining = value.remaining, days = value.days }
                end
            end
            local state = states.tribute[stellar.id]
            state.remaining = state.remaining + 1
        end
    end
    return states or c.pilot
end

function FlightCommunications:stepDefense()
    local c = self.options
    if not c.pilot.tribute or not next(c.pilot.tribute) then return end
    for slot = 1, 4 do
        local stellar = c.traffic.system.navDefaults[slot]
        local state = stellar and c.pilot.tribute[stellar.id]
        if state and state.remaining > 0 then
            local count = c.traffic:defenderCount(stellar.id)
            if count > 0 and Rules.defenseWave(stellar.fields.DefCount, state.remaining, count) > 0 then
                self:deployDefense(stellar, 1)
                return
            end
        end
    end
end

function FlightCommunications:tryBountyHunter(camera)
    local c, traffic = self.options, self.options.traffic
    if not traffic.ai or not Rules.bountyHunter(c.pilot, self.random) or not traffic.ai:hasRoom() then return end
    local person = traffic.rules.data.persons[638]
    if not person then return end
    local fields = person.fields
    local class = traffic.rules.data.ships[fields.ShipType]
    if not class then return end
    -- The forced original spawn reactivates the person even if the pilot previously killed it.
    if c.pilot.killedPersons then c.pilot.killedPersons[person.id] = nil end
    local hunter = { person = person, shipId = class.id, class = class, govt = fields.Govt, aiType = fields.AIType }
    traffic:spawn({ hunter }, camera, false)
    hunter.ai.goal, hunter.ai.target = 4, 0
    self:quote(hunter, hunter.ai)
end

local qualifiers = { "really", "pretty", "very" }

function FlightCommunications:advice(ship, fields)
    local c, pick = self.options
    local info = ship.infoTypes or 0
    if info >= 1000 and info < 7128 then
        local flags = math.floor(info / 1000)
        repeat pick = self.random(3) until band(flags, bit.lshift(1, pick)) ~= 0
    end
    if fields and fields.CommQuote == -1 and band(fields.Flags, 0x8000) ~= 0 then pick = 1 end
    if pick == 2 then
        local lines = self.resources.list(7500 + info % 1000)
        if #lines > 0 then return lines[1 + self.random(#lines)] end
    elseif pick == 1 then
        local candidates = {}
        for _, id in ipairs(c.trade.eventIds) do
            local occurrence = c.pilot.activePriceEvents[id]
            if occurrence and occurrence.endDay - c.pilot.days > 1 then candidates[#candidates + 1] = id end
        end
        if #candidates == 0 then return end
        local id = candidates[#candidates == 1 and 1 or 1 + self.random(#candidates)]
        local stellar, event = c.trade.objects[c.pilot.activePriceEvents[id].stellarId], c.trade.events[id].fields
        local commodity = c.trade.commodities[event.Commodity + 1]
        if stellar and commodity then
            return ("The last time I was on %s, the price of %s was %s %s."):format(stellar.name,
                commodity.lowerName, qualifiers[1 + self.random(3)], event.PriceDelta < 0 and "low" or "high")
        end
    end
end

local function activeMission(c, ship)
    local mission = ship.mission and c.pilot.tracker.instances[ship.mission]
    return mission and c.missions.missions[mission.mission].fields
end

function FlightCommunications:openShip(ship)
    local c = self.options
    local ai, record = c.traffic.ai, ship.ai
    local flags, pick = self:government(ship.govt), self.random(5)
    local price, mood = Rules.shipPrice(c.pilot.credits, flags, self.random, WeaponRules.single)
    local hostile, friendly = false, true
    if ai and record then hostile, friendly = AIRules.threat(ai.w, record), AIRules.friendly(ai.w, record) end
    local kind = record and record.ai or ship.aiType or ship.class.fields.InherentAI
    local mission = activeMission(c, ship)
    local behaviour = mission and mission.ShipBehav
    local state = { ai = kind, hostile = hostile, friendly = friendly, mood = mood, slot = ship.slot or 0,
        independent = ship.govt < 128, xenophobic = band(flags, 1) ~= 0, dying = ship.condition.dying,
        escort = ship.playerEscort, dismiss = ship.playerEscort and kind == 6 and behaviour ~= 1 and behaviour ~= 11,
        missionBehaviour = behaviour, missionGoal = mission and mission.ShipGoal,
        fullFuel = c.pilot.fuel >= math.min(100, c.stats().Fuel),
        busy = record and Rules.busyForRequest(record, ai.w.ships, OriginalBehaviour.isFixed("commBusyAttackerSlot")),
        bribable = Rules.shipCanBribe(ship.govt, flags, kind, record and record.defender ~= -1,
            record and record.person, behaviour),
    }
    local person = ship.person and ship.person.fields
    local greeting = Rules.greeting(self.resources, ship.govt, kind, pick, person and person.CommQuote,
        function() return self:advice(ship, person) end, OriginalBehaviour.isFixed("commGreetingLength42"))
    self.session = { ship = ship, state = state, pick = pick, price = price, greeting = greeting }
    local group = Rules.shipReply(state)
    self:reply(3000, group, group == 8 and c.pilot.name .. "." or nil)
    self:viewDialog(1007)
end

function FlightCommunications:payment(action)
    self.session.payment = { action = action, roll = self.random(100), price = self.session.price }
    self:viewDialog(1008)
end

function FlightCommunications:close()
    local c = self.options
    self.session, self.view = nil, nil
    c.scene:replaceEntity(self.index, c.closed)
    self.cues.close:play()
    c.resume()
end

local function threats(traffic, except)
    local all, enemies = {}, {}
    local ai = traffic.ai
    if ai then
        for slot = 1, FlightAI.slots do
            local rec = ai.w.ships[slot]
            if rec and rec.present and slot ~= except.slot and AIRules.threat(ai.w, rec) then
                all[#all + 1] = slot
                if AIRules.enemy(ai.w, except, rec) then enemies[#enemies + 1] = slot end
            end
        end
    end
    return all, enemies
end

function FlightCommunications:help(ship, candidates)
    local record = ship.ai
    if record then record.target, record.goal = candidates[1 + self.random(#candidates)], 4 end
end

function FlightCommunications:releaseEscort(ship)
    local c = self.options
    local escort = ship.escortId and c.pilot.escorts[ship.escortId]
    if escort and escort.kind == "hired" and c.traffic.hired then
        c.traffic.damage:releaseEscort(ship)
        if ship.ai then
            c.traffic.ai:acceptBribe(ship)
            ship.ai.ai, ship.ai.leader = ship.class.fields.InherentAI, -1
        end
        c.save()
        return true
    end
    if escort then
        -- A captured escort contributes hold capacity. Keep the roster valid for the next checkpoint.
        local available = CommodityTrade.freeHold(c.pilot, c.stats().Holds)
        if available < math.abs(ship.class.fields.Holds) then return false end
        c.pilot.escorts[ship.escortId] = nil
        assert(PilotSave.refreshEscortHold(c.pilot, c.loadShip))
        ship.escortId = nil
    end
    c.traffic.damage:releaseEscort(ship)
    if c.traffic.ai and ship.ai then
        c.traffic.ai:acceptBribe(ship)
        ship.ai.ai, ship.ai.leader = ship.class.fields.InherentAI, -1
    end
    return true
end

function FlightCommunications:shipRequest()
    local c, session = self.options, self.session
    local ship, state = session.ship, session.state
    local all, enemies = threats(c.traffic, ship.ai or {})
    state.enemies, state.canAttack = #all > 0, #enemies > 0
    local group, action = Rules.shipRequest(state)
    self:reply(3000, group)
    if action == "dismiss" then
        if self:releaseEscort(ship) then
            state.dismiss = false
        else
            self:reply(3000, 25)
        end
    elseif action == "assist" then
        self:help(ship, all)
    elseif action then
        session.enemies = enemies
        self:payment(action)
    end
end

function FlightCommunications:finishPayment(agreed)
    local c, session = self.options, self.session
    local payment = session.payment
    local result, balance = Rules.payment(c.pilot.credits, payment.price, agreed)
    c.pilot.credits, session.payment = balance, nil
    if session.stellar then
        local stellar = session.stellar
        if result == "paid" then
            c.select(stellar)
            self.clearance = Rules.stellarClearance(stellar.id, c.traffic.epoch, self.frame)
            local verb = band(stellar.fields.Flags, 0x10) ~= 0 and "dock" or "land"
            self:showNotice(c.pilot.name .. ", you are cleared to " .. verb .. ". Commence final approach.", 250, "reply")
            self:close()
            return
        end
        if result == "refused" then
            session.price, session.bribable, self.stellarRoll = session.price + 1000, false, 0
        end
        self:reply(3002, result == "short" and 4 or 6)
    else
        local ship, record = session.ship, session.ship.ai
        if result == "paid" then
            if payment.action == "leave" then
                c.traffic.ai:acceptBribe(ship)
                session.state.hostile, session.state.friendly = false, true
                self:reply(3000, 20)
            else
                if payment.action == "fuel" and record then
                    record.provoked, record.jump, record.target, record.goal = 0, 0, 0, 9
                    record.maneuver, record.timer = 0, -1
                    c.traffic.ai:player().fuel = c.pilot.fuel
                    self.fuelDelivery = { ship = ship, epoch = c.traffic.epoch, fuel = c.pilot.fuel }
                elseif payment.action == "help" then self:help(ship, session.enemies) end
                self:reply(3000, 29)
            end
        elseif result == "short" then
            self:reply(3000, 12)
        else
            session.price = session.price + 1000
            if payment.action == "leave" then
                if record then record.goal, record.target, record.dest = 4, 0, -1 end
                self:reply(3000, 30)
            else self:reply(3000, 31) end
        end
    end
    self:viewDialog(session.stellar and 1009 or 1007)
end

function FlightCommunications:choose(item)
    local session = self.session
    if not session then return end
    local payment = session.payment
    if payment then
        if item == 1 then self:finishPayment(true)
        else
            local offer = Rules.haggle(payment.price, payment.roll)
            if offer then
                payment.price, payment.roll = offer, 100
                self:draw()
            else self:finishPayment(false) end
        end
        return
    end
    if item == 1 then self:close(); return end
    self.cues.reply:play()
    if session.stellar then
        if item == 2 then
            local list, group, canPay = Rules.stellarRequest(session.refused, Rules.dominated(self.options.pilot, session.stellar), session.bribable)
            self:reply(list, group)
            if canPay then self:payment("land"); return end
        else self:tributeAction() end
    elseif item == 2 then
        self:shipRequest()
        if session.payment then return end
    elseif session.state.dying then self:reply(3000, 1)
    elseif session.state.hostile or not session.state.friendly then self:reply(3000, 13)
    else session.text = session.greeting end
    self:draw()
end

function FlightCommunications:key(event)
    local c = self.options
    if not self.view then return false end
    if event:hasType(Event.Type.KeyDown) then
        local key, session = event.key, self.session
        if key == Key.Escape then
            if session.payment then
                session.payment = nil
                self:viewDialog(session.stellar and 1009 or 1007)
            else self:close() end
        elseif key == Key.Enter then self:choose(1)
        elseif not session.payment then
            if key == Key.E then self:choose(1)
            elseif session.stellar then
                if session.refused and (key == Key.O or key == Key.B) or not session.refused and key == Key.G then
                    self:choose(2)
                else
                    local dominated = Rules.dominated(c.pilot, session.stellar)
                    if dominated and key == Key.R or not dominated and (key == Key.D or key == Key.T) then self:choose(3) end
                end
            elseif key == Key.R then self:choose(2)
            elseif key == Key.G then self:choose(3) end
        end
    end
    return true
end

function FlightCommunications:syncFuel()
    local c, transfer = self.options, self.fuelDelivery
    if not transfer then return end
    if transfer.epoch ~= c.traffic.epoch then self.fuelDelivery = nil; return end
    local player = c.traffic.ai:player()
    local units = math.max(0, player.fuel - transfer.fuel)
    local capacity = c.stats().Fuel
    c.pilot.fuel = math.min(capacity, c.pilot.fuel + units)
    -- The AI ends a transfer at 100. A plug-in hull may have less room.
    player.fuel = c.pilot.fuel == capacity and math.max(100, capacity) or c.pilot.fuel
    transfer.fuel = player.fuel
    if transfer.ship.removed or transfer.ship.ai.goal ~= 9 then self.fuelDelivery = nil end
end

function FlightCommunications:step(frame)
    local c = self.options
    -- There is no frame until the flight's first step, but the land key can already have put up a notice.
    if frame and frame ~= self.frame then
        self.frame = frame
        if self.noticeEnd and self.noticeEnd <= frame then
            self:clearNotice()
        end
        self:stepClearance()
    end
    self:syncFuel()
    local down = Preferences.down(c.scene, Preferences.bindings.hail)
    local pressed = down and not self.held
    self.held = down
    if self.view then return true end
    if c.blocked() then return false end
    local pilot = c.pilot
    if not pressed then return false end
    if pilot.playerCloaked or pilot.condition.dying or pilot.condition.destroyed then
        self.cues.refuse:play()
        return false
    end
    local ship, stellar = c.traffic.panel.target, c.stellarTarget()
    if ship and not Preferences.down(c.scene, Key.LeftAlt) then
        if not CombatPanelRules.present(ship) or ship.condition.disabled or ship.condition.dying
            or ship.person and ship.person.id == 639 or ship.shipId == 191
            or band(self:government(ship.govt), 0x0400) ~= 0 then
            self:showNotice("No response.", 240, "refuse")
        elseif ship.ai and ship.ai.jump > 0 then
            self:showNotice("Unable to send hail - target ship is entering hyperspace.", 240, "refuse")
        elseif self:offerLinked(ship, false) then
            self.cues.open:play()
            return true
        else self:openShip(ship) end
    elseif stellar and band(stellar.fields.Flags, 0x21) == 1 then
        self:openStellar(stellar)
    else
        if stellar then self:showNotice("No response.", 240, "refuse") else self.cues.refuse:play() end
    end
    if self.view then
        self.cues.open:play()
        c.pause()
        return true
    end
    return false
end
