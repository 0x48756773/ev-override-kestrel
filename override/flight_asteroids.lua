-- WP6.33: draws a system's asteroids and stops shots on them. Rules: AsteroidRules.
-- FlightWeapons owns this: missiles are decoyed by self.list, and shots burst on it. The layer is above the planets
-- and below the ships, as in the original (its sprite layers are planets 2, asteroids 4, ships 10 and 11).
FlightAsteroids = {}
FlightAsteroids.__index = FlightAsteroids

function FlightAsteroids.newLayer()
    local layer = SceneEntity(Canvas(Size(1, 1)))
    layer.anchorPoint = AxisOrigin.TopLeft
    return layer
end

-- options: layer, makeSprite, random(n) from 0. The live checks that stage their own shots run without asteroids.
function FlightAsteroids.new(options)
    return setmetatable({ options = options, layer = options.layer, list = {}, sprites = {},
        enabled = os.getenv("EVO_HAZARDS") ~= "off" }, FlightAsteroids)
end

function FlightAsteroids:attach(a)
    local id = AsteroidRules.kinds[a.kind].sprite
    if self.sprites[id] == nil then self.sprites[id] = SpriteIndex.load(id) or false end
    a.sprite = self.sprites[id]
    if not a.sprite then return false end
    a.entity = self.options.makeSprite(a.sprite, a.spin % a.sprite.frameCount)
    a.entity.hidden = true
    self.layer:addChildEntity(a.entity)
    return true
end

function FlightAsteroids:detach(a)
    if a.entity then
        a.entity.hidden = true
        self.layer:removeChildEntity(a.entity)
        a.entity = nil
    end
end

function FlightAsteroids:clear()
    for _, a in ipairs(self.list) do
        a.active = false
        self:detach(a)
    end
    self.list = {}
end

-- A system was entered, or the player took off. width, height: the flight view.
function FlightAsteroids:enter(count, player, width, height)
    self:clear()
    if not self.enabled then return end
    for _, a in ipairs(AsteroidRules.create(count, player, width / 2, height / 2, self.options.random)) do
        if self:attach(a) then self.list[#self.list + 1] = a end
    end
end

function FlightAsteroids:step(counter, player, width, height)
    for _, a in ipairs(self.list) do
        FlightSmooth.mark(a)
        AsteroidRules.step(a, counter, player, width / 2, height / 2, a.sprite.frameWidth, a.sprite.frameHeight, a.sprite.frameCount)
    end
end

-- The asteroid that stops a shot, or nil.
function FlightAsteroids:hit(shot, shotWidth, shotHeight)
    for _, a in ipairs(self.list) do
        if AsteroidRules.stops(a, shot, shotWidth, shotHeight, a.sprite.frameWidth, a.sprite.frameHeight) then return a end
    end
end

function FlightAsteroids:render(camera, width, height)
    for _, a in ipairs(self.list) do
        local x, y = FlightSmooth.position(a)
        a.entity.position = Point(width / 2 + x - camera.x - a.sprite.frameWidth / 2,
            height / 2 + y - camera.y - a.sprite.frameHeight / 2)
        a.entity.currentFrame = a.spin % a.sprite.frameCount
        a.entity.hidden = false
    end
end

-- WP6.29: the HD Remaster was switched.
function FlightAsteroids:refreshArt()
    self.sprites = {}
    for index = #self.list, 1, -1 do
        local a = self.list[index]
        self:detach(a)
        if not self:attach(a) then
            a.active = false
            table.remove(self.list, index)
        end
    end
end
