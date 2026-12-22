-- Port addition: a square box around the selected planet (blue), the targeted ship (yellow), the targeted
-- hostile ship (red) or a disabled ship (grey). The original marks selections only in the panel and on the radar.
FlightTargetBox = {}

FlightTargetBox.colors = {
    planet = { 64, 160, 255 },
    ship = { 255, 221, 0 },
    hostile = { 255, 40, 40 },
    disabled = { 150, 150, 150 },
}
FlightTargetBox.margin, FlightTargetBox.thickness = 4, 2

-- The colour name for a target: planets are blue; a disabled ship is grey; any other ship is red if hostile
-- to the player, else yellow.
function FlightTargetBox.kind(isShip, ship)
    if not isShip then return "planet" end
    if ship.condition and ship.condition.disabled then return "disabled" end
    return ship.hostileToPlayer and "hostile" or "ship"
end

-- The square around a sprite of the given size: its side, and its top left relative to the sprite's own.
function FlightTargetBox.square(width, height)
    local side = math.max(width, height) + 2 * FlightTargetBox.margin
    return side, (width - side) / 2, (height - side) / 2
end

-- One box. It holds one place in scene, taken when the box is made, so every dialog added to the scene
-- later draws over it. An entity per colour and size is made when first needed and put in that place when
-- shown; zoom(entity) applies the flight zoom.
function FlightTargetBox.new(scene, zoom, viewWidth, viewHeight)
    local placeholder = SceneEntity(Canvas(Size(1, 1)))
    placeholder.hidden = true
    local self = { cache = {}, index = scene:addEntity(placeholder) }

    local function entityFor(kind, side)
        local key = kind .. ":" .. side
        if not self.cache[key] then
            local c = FlightTargetBox.colors[kind]
            local canvas = Canvas(Size(side, side))
            canvas.penColor = Color(c[1], c[2], c[3], 255)
            local t = FlightTargetBox.thickness
            -- Corners only: an arm of a quarter of the side (at least 6) along each edge from each corner.
            local arm = math.max(6, math.floor(side / 4))
            for _, x in ipairs({ 0, side - arm }) do
                canvas:fillRect(Rect(x, 0, arm, t))
                canvas:fillRect(Rect(x, side - t, arm, t))
            end
            for _, y in ipairs({ 0, side - arm }) do
                canvas:fillRect(Rect(0, y, t, arm))
                canvas:fillRect(Rect(side - t, y, t, arm))
            end
            canvas:rebuildEntityTexture()
            local entity = SceneEntity(canvas)
            entity.anchorPoint = AxisOrigin.TopLeft
            zoom(entity)
            entity.hidden = true
            self.cache[key] = entity
        end
        return self.cache[key]
    end

    -- Boxes a sprite whose entity is target (its position in view units), or hides the box when target is nil.
    function self:show(kind, target, sprite)
        local previous = self.active
        if not target or target.hidden or (target.alpha or 1) <= 0 then
            if previous then previous.hidden = true; self.active = nil end
            return
        end
        -- A target whose centre is outside the flight view gets no box, which would be drawn over the panel.
        local cx, cy = target.position.x + sprite.frameWidth / 2, target.position.y + sprite.frameHeight / 2
        if viewWidth and (cx < 0 or cy < 0 or cx > viewWidth or cy > viewHeight) then
            if previous then previous.hidden = true; self.active = nil end
            return
        end
        local side, dx, dy = FlightTargetBox.square(sprite.frameWidth, sprite.frameHeight)
        local entity = entityFor(kind, side)
        if previous and previous ~= entity then previous.hidden = true end
        if self.placed ~= entity then
            scene:replaceEntity(self.index, entity)
            self.placed = entity
        end
        entity.position = Point(target.position.x + dx, target.position.y + dy)
        entity.hidden = false
        self.active = entity
    end
    -- The window changed: apply the new zoom to every box made so far, and the new view size.
    function self:relayout(width, height)
        viewWidth, viewHeight = width, height
        for _, entity in pairs(self.cache) do zoom(entity) end
    end
    return self
end
