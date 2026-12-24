-- WP6.34: Shift and the Jettison key empty the hold; Alt and the key keep the mission cargo. (The original's Command-K
-- and Command-Option-K.) Rules: JettisonRules. FlightWeapons owns this: the pods share its counter, layer order and clean-up.
FlightJettison = {}
FlightJettison.__index = FlightJettison

-- options: layer, makeSprite, random(n) from 0.
function FlightJettison.new(options)
    return setmetatable({ options = options, layer = options.layer, list = {} }, FlightJettison)
end

function FlightJettison:sprite()
    if self.art == nil then self.art = SpriteIndex.load(JettisonRules.sprite) or false end
    return self.art
end

function FlightJettison:attach(pod)
    local sprite = self:sprite()
    if not sprite then return false end
    pod.sprite, pod.entity = sprite, self.options.makeSprite(sprite, pod.spin % sprite.frameCount)
    pod.entity.hidden = true
    self.layer:addChildEntity(pod.entity)
    return true
end

function FlightJettison:detach(pod)
    if pod.entity then
        pod.entity.hidden = true
        self.layer:removeChildEntity(pod.entity)
        pod.entity = nil
    end
end

function FlightJettison:clear()
    for _, pod in ipairs(self.list) do self:detach(pod) end
    self.list = {}
end

function FlightJettison:throw(motion, width, tons)
    for _ = 1, JettisonRules.pods(tons) do
        if #self.list >= JettisonRules.most then return end
        local pod = JettisonRules.pod(motion, width, self.options.random)
        if self:attach(pod) then self.list[#self.list + 1] = pod end
    end
end

-- c: pilot, missions, comms, ships, motion, width and hold (the player's ship), show(texts).
-- Returns the tons thrown out.
function FlightJettison:jettison(c, keepMissions)
    -- Read before the cargo goes. A mission's own escorts carry none of it.
    local holds = c.hold + (c.pilot.escortHolds or 0)
    local tons, missionTons, failed, texts = JettisonRules.empty(c.pilot, c.missions, keepMissions)
    local total = tons + missionTons
    if total <= 0 then return 0 end
    self:throw(c.motion, c.width, total)
    for _, ship in ipairs(c.ships) do
        local escort = ship.escortId and c.pilot.escorts[ship.escortId]
        if escort and escort.kind ~= "mission" and not ship.removed and not ship.condition.destroyed
            and ship.class.fields.InherentAI < 3 then
            self:throw(ship.body.motion, ship.sprite.frameWidth, JettisonRules.share(tons, math.abs(ship.class.fields.Holds), holds))
        end
    end
    -- The original says "Mission failed." alone, without the sound.
    if failed > 0 then c.comms:showNotice(JettisonRules.failed, JettisonRules.frameCount)
    else c.comms:showNotice(keepMissions and JettisonRules.kept or JettisonRules.all, JettisonRules.frameCount, "open") end
    if #texts > 0 then c.show(texts) end
    return total
end

function FlightJettison:step()
    for index = #self.list, 1, -1 do
        local pod = self.list[index]
        FlightSmooth.mark(pod)
        if not JettisonRules.step(pod) then
            self:detach(pod)
            table.remove(self.list, index)
        end
    end
end

function FlightJettison:render(camera, width, height)
    for _, pod in ipairs(self.list) do
        local x, y = FlightSmooth.position(pod)
        pod.entity.position = Point(width / 2 + x - camera.x - pod.sprite.frameWidth / 2,
            height / 2 + y - camera.y - pod.sprite.frameHeight / 2)
        pod.entity.currentFrame = pod.spin % pod.sprite.frameCount
        pod.entity.hidden = false
    end
end

function FlightJettison:refreshArt()
    self.art = nil
    for index = #self.list, 1, -1 do
        self:detach(self.list[index])
        if not self:attach(self.list[index]) then table.remove(self.list, index) end
    end
end
