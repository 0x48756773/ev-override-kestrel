-- Flight status renderer and the read-only handoff from the weapons and AI packages.
CombatPanel = {}
CombatPanel.__index = CombatPanel
local rules, layout = CombatPanelRules, CombatPanelLayout

local function reference(kind, id)
    return Resource.Descriptor.typedIdentified(kind, id)
end

local function strings(id)
    local reader = Resource.Reader(reference("STR#", id))
    assert(reader.isValid, "Missing panel STR# " .. id)
    local values = {}
    for index = 1, reader:readShort() do values[index] = reader:readPStr() end
    return values
end

function CombatPanel.load(outfits)
    local catalog = { weapons = {}, weaponNames = {}, weaponOutfits = {},
        government = strings(6000), cargo = strings(4002), commodities = strings(4003), pictures = {} }
    for _, id in ipairs(outfits.ids) do
        local f = outfits.outfits[id].fields
        if f.ModType == 1 then catalog.weaponOutfits[f.ModVal] = id end
        if f.ModType2 == 1 then catalog.weaponOutfits[f.ModVal2] = id end
    end
    local matches = Resource.Descriptor.typed("wëap"):matchingResources()
    for index = 1, matches.count do
        local weapon = assert(ClassicRecord.load(matches:at(index), OverrideLayouts["wëap"]))
        catalog.weapons[weapon.id] = weapon
        local outfit = outfits.outfits[catalog.weaponOutfits[weapon.id]]
        local short = outfit and outfit.shortName
        catalog.weaponNames[weapon.id] = short and short ~= "" and short or weapon.name
    end
    return catalog
end

function CombatPanel.picture(catalog, shipId)
    local key = rules.targetPicture(shipId)
    local picture = catalog.pictures[key]
    if picture == nil then
        local descriptor = reference("PICT", key)
        picture = descriptor:valid() and Legacy.Macintosh.Picture(descriptor) or false
        catalog.pictures[key] = picture
    end
    return picture
end

local function surface(layer, frame, width, height)
    local canvas = Canvas(Size(width or frame.width, height or frame.height))
    ClassicDialog.attach(layer, SceneEntity(canvas), frame.x, frame.y)
    return canvas
end

-- The panel's picture and the strip below it. Returns the colours that go with them.
function CombatPanel.drawArt(art, margin)
    -- The dark green panel comes with the HD pictures, unless a plug-in brings its own PICT 128.
    local hdArt, problem = SpriteIndex.hdPicture(layout.picture, layout.width, layout.height)
    if problem and not hdArt then print("HD_PICTURE_SKIPPED " .. problem) end
    local colors = {}
    for kind, rgb in pairs(layout.colors) do
        rgb = hdArt and layout.hdColors[kind] or rgb
        colors[kind] = Color(rgb[1], rgb[2], rgb[3], 255)
    end
    margin.penColor = colors.margin
    margin:fillRect(Rect(0, 0, 1, 1))
    margin:rebuildEntityTexture()
    local bounds = Rect(0, 0, layout.width, layout.height)
    art.penColor = colors.margin
    art:fillRect(bounds)
    if hdArt then
        art:drawStaticImage(hdArt, bounds)
    else
        art:drawMacintoshPicture(Legacy.Macintosh.Picture(reference("PICT", layout.picture)), bounds)
    end
    art:rebuildEntityTexture()
    return colors
end

function CombatPanel.new(scene, width, height, outfits, loadCue)
    -- CODE 8 +0x608 clears the panel strip and draws PICT 128 into its first 480 rows.
    -- WP6.8: the strip below the picture is a separate margin entity, stretched to the screen's height.
    local margin = Canvas(Size(1, 1))
    local strip = ClassicDialog.position(SceneEntity(margin), width - layout.width, layout.top)
    strip.size = Size(layout.width, height)
    scene:addEntity(strip)
    local art = Canvas(Size(layout.width, layout.height))
    local colors = CombatPanel.drawArt(art, margin)
    local entity = ClassicDialog.position(SceneEntity(art), width - layout.width, layout.top)
    scene:addEntity(entity)

    local font = FontManager.addFont(Font.namedFont(layout.font.name, layout.font.points))
    local compact = FontManager.addFont(Font.namedFont(layout.font.name, layout.font.compactPoints))
    local view = setmetatable({ entity = entity, strip = strip, art = art, margin = margin, colors = colors, catalog = CombatPanel.load(outfits),
        readouts = {}, labels = {}, values = {}, currentBlips = {}, nextBlips = {}, blipCount = 0,
        dotRect = Rect(0, 0, 0, 0), alertState = {}, cargoCounts = {},
        armor = surface(entity, layout.armorLabel), radar = surface(entity, layout.radar),
        shield = surface(entity, layout.shield), fuel = surface(entity, layout.fuel),
        blueprint = surface(entity, layout.targetPicture), alerts = { red = loadCue(370), klaxon = loadCue(350) } },
        CombatPanel)
    view.armor.font = font
    for name, frame in pairs(layout.text) do
        local canvas = surface(entity, frame, frame.width, layout.font.rowHeight)
        canvas.font = frame.compact and compact or font
        canvas.penColor = colors[frame.color or "text"]
        view.labels[name] = canvas
        view.readouts[name] = { text = "" }
    end
    view.readouts.shields, view.readouts.fuel = { text = "" }, { text = "" }
    view.textOrigin = Point(0, 0)
    return view
end

-- WP6.29: the HD Remaster was switched. Everything is drawn again, in the other colours, on the next frame.
function CombatPanel:refreshArt()
    self.colors = CombatPanel.drawArt(self.art, self.margin)
    for name, canvas in pairs(self.labels) do
        canvas.penColor = self.colors[layout.text[name].color or "text"]
        self.readouts[name].stale = true
    end
    self.values, self.blipCount = {}, false
end

-- WP6.8: the panel keeps the top-right corner of a resized screen.
function CombatPanel:relayout(width, height)
    ClassicDialog.position(self.entity, width - layout.width, layout.top)
    ClassicDialog.position(self.strip, width - layout.width, layout.top)
    self.strip.size = Size(layout.width, height)
end

function CombatPanel:stop()
    for _, cue in pairs(self.alerts) do cue:stop() end
end

function CombatPanel:setText(name, text, suffix, display)
    local readout = self.readouts[name]
    if readout.text == text and not readout.stale then return end
    readout.text, readout.stale = text, nil
    -- Keep the canvas dimensions fixed as the text changes. Setting text on a
    -- live TextEntity here can fault when the approach prompt becomes "L  Land".
    local canvas, frame = self.labels[name], layout.text[name]
    canvas:clear()
    text = display or text
    if text ~= "" then
        if canvas:layoutText(text).width > frame.width then
            suffix = suffix or ""
            text = text:sub(1, #text - #suffix)
            local length, width = #text
            repeat
                repeat length = length - 1 until length == 0 or text:byte(length + 1) >= 192 or text:byte(length + 1) < 128
                width = canvas:layoutText(text:sub(1, length) .. "…" .. suffix).width
            until length == 0 or width <= frame.width
        end
        canvas:drawText(self.textOrigin)
    end
    canvas:rebuildEntityTexture()
end

function CombatPanel:drawBar(name, amount, color)
    local frame, canvas = layout[name], self[name]
    local width = math.floor(frame.width * amount + 0.5)
    if width == self.values[name] and color == self.values[name .. "Color"] then return end
    self.values[name], self.values[name .. "Color"] = width, color
    canvas:clear()
    if width > 0 then
        canvas.penColor = color
        canvas:fillRect(Rect(0, 0, width, frame.height))
    end
    canvas:rebuildEntityTexture()
end

function CombatPanel:drawBars(pilot, stats)
    local condition = pilot.condition
    local shields, armor, fuel = rules.bars(condition, pilot.fuel, stats.Fuel)
    local damaged = condition.pool < 0
    self.readouts.shields.text = ("Shields  %d / %d"):format(condition.shields, condition.maxShields)
    self.readouts.fuel.text = ("Fuel  %g jumps"):format(pilot.fuel / Hyperspace.fuelPerJump)
    self:drawBar("shield", damaged and armor or shields, damaged and self.colors.armor or self.colors.shield)
    self:drawBar("fuel", fuel, self.colors.fuel)
    if self.values.armor == damaged then return end
    self.values.armor = damaged
    self.armor:clear()
    if damaged then
        self.armor.penColor = self.colors.background
        self.armor:fillRect(Rect(0, 0, layout.armorLabel.width, layout.armorLabel.height))
        self.armor.penColor = self.colors.armor
        self.armor:layoutText("Armor:")
        self.armor:drawText(Point(layout.armorLabel.textX, layout.armorLabel.textY))
    end
    self.armor:rebuildEntityTexture()
end

function CombatPanel:drawRadar(system, ships, origin, iff, scanner)
    local output, previous = self.nextBlips, self.currentBlips
    local count = rules.radar(output, layout.radar, origin, system.navDefaults, ships, iff, scanner)
    local dirty = count ~= self.blipCount
    if not dirty then
        for index = 1, count do
            if output[index] ~= previous[index] then dirty = true; break end
        end
    end
    if not dirty then return end
    self.nextBlips, self.currentBlips, self.blipCount = previous, output, count
    local canvas, rect, radar = self.radar, self.dotRect, layout.radar
    canvas:clear()
    for index = 1, count, 4 do
        local kind = output[index + 2]
        local size = (kind == "stellar" or kind == "player") and radar.largeDot or radar.dot
        rect.x, rect.y, rect.width, rect.height = output[index], output[index + 1], size, size
        canvas.penColor = self.colors[kind]
        if output[index + 3] then
            -- Four one-pixel edges keep a centred 3x3 outline at every canvas scale.
            local x, y = rect.x, rect.y
            rect.x, rect.y, rect.width, rect.height = x - 1, y - 1, 3, 1
            canvas:fillRect(rect)
            rect.y = y + 1
            canvas:fillRect(rect)
            rect.y, rect.width = y, 1
            canvas:fillRect(rect)
            rect.x = x + 1
            canvas:fillRect(rect)
        else
            canvas:fillRect(rect)
        end
    end
    canvas:rebuildEntityTexture()
end

function CombatPanel:drawTarget()
    local ship = self.target
    if ship and (not rules.present(ship) or (self.ownedTarget ~= ship and not rules.targetable(ship))) then
        ship, self.target, self.ownedTarget = nil, nil, nil
    end
    self:setText("target", ship and rules.targetName(ship) or "No Target")
    self:setText("targetStatus", ship and rules.targetStatus(ship.condition) or "")
    self:setText("government", ship and self.catalog.government[ship.govt - 127] or "")
    local id = ship and ship.shipId or false
    if id == self.values.blueprint then return end
    self.values.blueprint = id
    local picture = id and CombatPanel.picture(self.catalog, id)
    local canvas, frame = self.blueprint, layout.targetPicture
    canvas:clear()
    if picture then
        SpriteIndex.drawPicture(canvas, rules.targetPicture(id), Rect(0, 0, frame.width, frame.height), picture)
    end
    self:setText("fallback", id and not picture and "No blueprint" or "")
    canvas:rebuildEntityTexture()
end

function CombatPanel:weaponState(pilot, stats, class)
    -- WP4.1 can supply live equipment and ammunition indexed by firing weapon ID.
    if pilot.weaponState then return pilot.weaponState end
    if self.values.weaponStats ~= stats then
        local stock = { weapons = {}, ammunition = {} }
        for id, count in pairs(stats.weapons) do stock.weapons[id] = count end
        for id, count in pairs(stats.ammunition) do stock.ammunition[id] = count end
        local fields = class.fields
        for slot, id in ipairs(fields.WeapType) do
            local count = fields.WeapCount[slot]
            if self.catalog.weapons[id] and not self.catalog.weaponOutfits[id] and count > 0 then
                stock.weapons[id] = (stock.weapons[id] or 0) + count
                stock.ammunition[id] = (stock.ammunition[id] or 0) + math.max(0, fields.AmmoLoad[slot])
            end
        end
        OutfitRules.applyForklift(pilot, stock, false)
        self.values.weaponStats, self.stock = stats, stock
    end
    return self.stock
end

function CombatPanel:drawWeapon(pilot, stats, class)
    local state = self:weaponState(pilot, stats, class)
    local id = self.secondary
    local weapon = id and self.catalog.weapons[id]
    if not weapon or (state.weapons[id] or 0) <= 0 then
        self.secondary = nil
        self:setText("secondary", "No Secondary Weapon")
        return
    end
    local remaining = rules.weaponRemaining(weapon, state.ammunition, pilot.fuel)
    local name = self.catalog.weaponNames[id]
    local suffix = remaining and (" - " .. remaining) or ""
    self:setText("secondary", name .. suffix, suffix)
end

function CombatPanel:drawCargo(pilot, missions, market)
    local counts = self.cargoCounts
    for id in pairs(counts) do counts[id] = nil end
    for _, instance in pairs(pilot.tracker.instances) do
        local tons = missions:carriedTons(instance)
        if tons > 0 then
            local id = instance.details.cargoTypeId or -1
            counts[id] = (counts[id] or 0) + tons
        end
    end
    local first, second, special = "", "", ""
    for id = 1, CommodityTrade.count do
        local tons = (pilot.cargo[id] or 0) + (counts[id - 1] or 0)
        counts[id - 1] = nil
        if tons > 0 then
            local entry = self.catalog.commodities[id] .. tons
            if id <= 3 then first = first .. (first ~= "" and "  " or "") .. entry
            else second = second .. (second ~= "" and "  " or "") .. entry end
        end
    end
    for id = 6, #self.catalog.cargo - 1 do
        if counts[id] then
            special = special .. (special ~= "" and "  " or "") .. self.catalog.cargo[id + 1] .. " " .. counts[id]
            counts[id] = nil
        end
    end
    local other = 0
    for _, tons in pairs(counts) do other = other + tons end
    if other > 0 then special = special .. (special ~= "" and "  " or "") .. "Special: " .. other end
    for _, id in ipairs(market and market.ids or {}) do
        local tons = pilot.cargo[id] or 0
        if tons > 0 then special = special .. (special ~= "" and "  " or "") .. market.goods[id].shortName .. " " .. tons end
    end
    self:setText("cargo", first)
    self:setText("cargoSecond", second)
    self:setText("cargoMore", special)
end

function CombatPanel:input(scene, bindings, traffic, origin, pilot, stats, class)
    local target, weapon = Preferences.down(scene, bindings.target), Preferences.down(scene, bindings.secondary)
    if target and not self.targetHeld then
        local direction = scene:keyDown(Key.LeftShift) and -1 or 1
        local includeOwned = scene:keyDown(Key.LeftAlt)
        self.target = rules.cycleTarget(traffic.ships, origin, self.target, direction, includeOwned)
        self.lastHostileTarget = nil
        self.ownedTarget = includeOwned and self.target or nil
    end
    local hostile = Preferences.flightExtrasEnabled() and Preferences.down(scene, bindings.hostileTarget)
    if hostile and not self.hostileHeld then
        local current = self.target == self.lastHostileTarget and self.target or nil
        self.target = rules.cycleTarget(traffic.ships, origin, current, 1, false, true)
        self.lastHostileTarget = self.target
        self.ownedTarget = nil
    end
    self.hostileHeld = hostile
    if weapon and not self.weaponHeld then
        self.secondary = rules.cycleWeapon(self.catalog.weapons, self:weaponState(pilot, stats, class).weapons, self.secondary)
    end
    self.targetHeld, self.weaponHeld = target, weapon
end

function CombatPanel:step(frame, traffic, condition, inhibited)
    if self.alertState.epoch ~= traffic.epoch then
        self.alertState = { epoch = traffic.epoch }
    end
    local hostile
    local counter = frame % DamageRules.counterPeriod
    if counter % 60 == 0 then
        for _, ship in ipairs(traffic.ships) do
            if ship.hostileToPlayer and rules.targetable(ship) and not ship.condition.disabled then
                hostile = true
                break
            end
        end
    end
    local red, klaxon = rules.alerts(self.alertState, counter, hostile, inhibited, condition, self.alerts.klaxon.playingCount > 0)
    if red then
        self.alerts.red:play()
        if self.onAlert then self.onAlert(370) end
    end
    if klaxon then
        self.alerts.klaxon:play()
        if self.onAlert then self.onAlert(350) end
    end
end
