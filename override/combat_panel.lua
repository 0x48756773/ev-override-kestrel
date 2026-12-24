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
        catalog.weaponNames[weapon.id] = weapon.name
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
    colors.hd = hdArt and true or false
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

    local spare = { face = FontManager.addFont(Font.namedFont(layout.spare.name, layout.spare.points)), lineHeight = layout.spare.lineHeight }
    local found = Font.pathFor(layout.font.name):lower():find(layout.font.name:lower(), 1, true)
    local font = found and { face = FontManager.addFont(Font.pixelFont(layout.font.name, layout.font.pixels)),
        lineHeight = layout.font.lineHeight } or spare
    if not found then print("PANEL_FONT_MISSING " .. layout.font.name) end
    local view = setmetatable({ entity = entity, strip = strip, art = art, margin = margin, colors = colors, catalog = CombatPanel.load(outfits),
        -- readouts: what the panel shows, for the checks. nav: the navigation system's mode (CombatPanelRules.navigation).
        readouts = {}, wells = {}, values = {}, font = font, spare = spare, nav = nil,
        currentBlips = {}, nextBlips = {}, blipCount = 0,
        dotRect = Rect(0, 0, 0, 0), alertState = {},
        -- WP6.33: the static's pictures go in this holder, under the radar's own canvas.
        staticHolder = ClassicDialog.attach(entity, SceneEntity(Canvas(Size(1, 1))), layout.static.x, layout.static.y),
        staticPictures = {}, sensors = os.getenv("EVO_HAZARDS") ~= "off",
        label = surface(entity, layout.label), radar = surface(entity, layout.radar),
        shield = surface(entity, layout.shield), fuel = surface(entity, layout.fuel),
        blueprint = surface(entity, layout.targetPicture), alerts = { red = loadCue(370), klaxon = loadCue(350) } },
        CombatPanel)
    for name, frame in pairs(layout.wells) do view.wells[name] = { canvas = surface(entity, frame), key = "" } end
    for _, name in ipairs({ "mode", "destination", "secondary", "target", "targetStatus", "affiliation", "free", "special",
        "credits" }) do
        view.readouts[name] = { text = "" }
    end
    return view
end

-- WP6.29: the HD Remaster was switched. Everything is drawn again, in the other colours, on the next frame.
function CombatPanel:refreshArt()
    self.colors = CombatPanel.drawArt(self.art, self.margin)
    for _, well in pairs(self.wells) do well.key = false end
    self.values, self.blipCount, self.static = {}, false, nil
    for index, entity in pairs(self.staticPictures) do
        if entity then
            entity.hidden = true
            self.staticHolder:removeChildEntity(entity)
        end
        self.staticPictures[index] = nil
    end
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

-- Draws a well's lines, if they have changed. A line is { text, color, x, baseline, suffix }: x = nil centres it, and
-- "next" carries on from the line before. A centred line that is too wide loses its end, but not its suffix.
function CombatPanel:drawWell(name, lines)
    local well, frame = self.wells[name], layout.wells[name]
    local parts = {}
    for index, line in ipairs(lines) do parts[index] = line[1] .. "\1" .. line[2] end
    local key = table.concat(parts, "\2")
    if key == well.key then return end
    well.key = key
    local canvas, x = well.canvas, 0
    canvas:clear()
    for _, line in ipairs(lines) do
        local text, suffix = line[1], line[5] or ""
        if text ~= "" then
            local font = text:find("[^ -~]") and self.spare or self.font
            canvas.font, canvas.penColor = font.face, self.colors[line[2]]
            -- The typesetter adds 5 px to every width.
            local width = canvas:layoutText(text).width - 5
            if not line[3] and width > frame.width then
                text = text:sub(1, #text - #suffix)
                local length = #text
                repeat
                    repeat length = length - 1 until length == 0 or text:byte(length + 1) >= 192 or text:byte(length + 1) < 128
                    width = canvas:layoutText(text:sub(1, length) .. "..." .. suffix).width - 5
                until length == 0 or width <= frame.width
            end
            if not line[3] then x = math.floor((frame.width - width) / 2)
            elseif line[3] ~= "next" then x = line[3] - frame.x end
            -- The typesetter puts the baseline a line height below the point.
            canvas:drawText(Point(x, line[4] - frame.y - font.lineHeight))
            x = x + width
        end
    end
    canvas:rebuildEntityTexture()
end

local function pattern(id)
    local descriptor = reference("ppat", id)
    local reader = descriptor:valid() and Resource.Reader(descriptor)
    if not reader or not reader.isValid then return nil, "is missing" end
    local bytes = {}
    while reader.bytesAvailable do bytes[#bytes + 1] = string.char(reader:readByte()) end
    return RadarStatic.decode(table.concat(bytes))
end

-- Fills the canvas's first width pixels with a ppat. Port choice: with the HD panel, it takes the panel's darker green.
function CombatPanel:fillPattern(canvas, tiles, width, height)
    local tint, rect, pens = self.colors.hd and layout.hdColors.pattern, Rect(0, 0, 1, 1), {}
    RadarStatic.tile(tiles, width, height, function(x, y, run, rgb)
        local pen = pens[rgb]
        if not pen then
            local green = rgb[2] / 255
            pen = tint and Color(math.floor(tint[1] * green), math.floor(tint[2] * green), math.floor(tint[3] * green), 255)
                or Color(rgb[1], rgb[2], rgb[3], 255)
            pens[rgb] = pen
        end
        canvas.penColor = pen
        rect.x, rect.y, rect.width = x, y, run
        canvas:fillRect(rect)
    end)
end

-- amount in color, then up to rest in the darkest green. color "armor" is the armor's pattern.
function CombatPanel:drawBar(name, amount, color, rest)
    local frame, canvas = layout[name], self[name]
    local width, whole = math.floor(frame.width * amount), math.floor(frame.width * (rest or 0))
    local key = width .. color .. whole
    if key == self.values[name] then return end
    self.values[name] = key
    canvas:clear()
    if whole > width then
        canvas.penColor = self.colors.rest
        canvas:fillRect(Rect(0, 0, whole, frame.height))
    end
    if width > 0 then
        if color == "armor" and self.armorPattern == nil then
            local tiles, problem = pattern(layout.label.pattern)
            if not tiles then print("ARMOR_PATTERN_SKIPPED " .. layout.label.pattern .. " " .. problem) end
            self.armorPattern = tiles or false
        end
        if color == "armor" and self.armorPattern then
            self:fillPattern(canvas, self.armorPattern, width, frame.height)
        else
            canvas.penColor = self.colors[color] or self.colors.dim
            canvas:fillRect(Rect(0, 0, width, frame.height))
        end
    end
    canvas:rebuildEntityTexture()
end

function CombatPanel:drawBars(pilot, stats)
    local condition = pilot.condition
    local shields, armor = rules.bars(condition, pilot.fuel, stats.Fuel)
    local jumps, fuel = rules.fuelBar(pilot.fuel, stats.Fuel, Hyperspace.fuelPerJump)
    local damaged = condition.pool <= 0
    if condition.dying then shields, armor, jumps, fuel = 0, 0, 0, 0 end
    -- The original draws no armor for the forklift.
    if pilot.shipId == 191 then armor = 0 end
    self:drawBar("shield", damaged and armor or shields, damaged and "armor" or "dim")
    self:drawBar("fuel", jumps, "dim", fuel)
    if self.values.damaged == damaged then return end
    self.values.damaged = damaged
    local canvas, frame = self.label, layout.label
    canvas:clear()
    local picture = damaged and reference("PICT", frame.picture)
    if picture and picture:valid() then
        local bounds = Rect(0, 0, frame.width, frame.height)
        local hd = self.colors.hd and SpriteIndex.hdPicture(frame.picture, frame.width, frame.height)
        if hd then canvas:drawStaticImage(hd, bounds)
        else canvas:drawMacintoshPicture(Legacy.Macintosh.Picture(picture), bounds) end
    end
    canvas:rebuildEntityTexture()
end

-- name: the stellar or system selected, if any. jumping, ready: CombatPanelRules.navigation.
function CombatPanel:drawNavigation(name, jumping, ready)
    local frame = layout.wells.nav
    local mode, modeBright, destination, bright = rules.navigation(self.nav, name, jumping, ready)
    self.readouts.mode.text, self.readouts.destination.text = mode, destination or ""
    self:drawWell("nav", { { mode, modeBright and "text" or "dim", nil, destination and frame.title or frame.off },
        { destination or "", bright and "text" or "dim", nil, frame.name } })
end

-- WP6.33: one of the ten pictures of static, drawn the first time it is wanted. false if its ppat is missing or bad.
function CombatPanel:staticPicture(index)
    local entity = self.staticPictures[index]
    if entity ~= nil then return entity end
    self.staticPictures[index] = false
    local tiles, problem = pattern(RadarStatic.first + index)
    if not tiles then
        print("RADAR_STATIC_SKIPPED " .. RadarStatic.first + index .. " " .. problem)
        return false
    end
    local frame = layout.static
    local canvas = Canvas(Size(frame.width, frame.height))
    canvas.penColor = Color(0, 0, 0, 255)
    canvas:fillRect(Rect(0, 0, frame.width, frame.height))
    self:fillPattern(canvas, tiles, frame.width, frame.height)
    canvas:rebuildEntityTexture()
    entity = ClassicDialog.attach(self.staticHolder, SceneEntity(canvas), 0, 0)
    entity.hidden = true
    self.staticPictures[index] = entity
    return entity
end

-- Shows one picture of static, or none (nil).
function CombatPanel:showStatic(index)
    if index == self.static then return end
    local shown = self.static and self.staticPictures[self.static]
    if shown then shown.hidden = true end
    self.static = index
    local entity = index and self:staticPicture(index)
    if entity then entity.hidden = false end
end

-- plotting: the navigation system is set to hyperspace, so the player means to fly outwards.
function CombatPanel:drawRadar(system, ships, origin, iff, scanner, plotting)
    local output, previous = self.nextBlips, self.currentBlips
    local count
    if self.static then count = rules.radar(output, layout.radar, origin, {}, {}, iff) -- only the player's dot
    else count = rules.radar(output, layout.radar, origin, system.navDefaults, ships, iff, scanner, self.blink and self.target or nil,
        self.stellarLook) end
    if not self.blink and not plotting then count = rules.radarArrow(output, count, origin, system.navDefaults) end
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
    local function fill(x, y, width, height)
        rect.x, rect.y, rect.width, rect.height = x, y, width, height
        canvas:fillRect(rect)
    end
    for index = 1, count, 4 do
        local x, y, kind, size = output[index], output[index + 1], output[index + 2], output[index + 3]
        canvas.penColor = self.colors[kind] or self.colors[radar.kinds[kind]]
        if kind == "arrow" then
            for _, line in ipairs({ rules.arrowLines(radar, x) }) do
                canvas:drawLine(Point(line[1], line[2]), Point(line[3], line[4]), 1)
            end
        elseif size == 4 then
            -- The original frames an oval of four pixels: its corners and middle are empty.
            fill(x - 1, y - 2, 2, 1)
            fill(x - 1, y + 1, 2, 1)
            fill(x - 2, y - 1, 1, 2)
            fill(x + 1, y - 1, 1, 2)
        elseif size == 2 then fill(x - 1, y - 1, 2, 2)
        else fill(x, y, 1, 1) end
    end
    canvas:rebuildEntityTexture()
end

function CombatPanel:drawTarget(pilot)
    local ship = self.target
    if ship and (not rules.present(ship) or (self.ownedTarget ~= ship and not rules.targetable(ship))) then
        ship, self.target, self.ownedTarget = nil, nil, nil
    end
    local frame, readouts = layout.wells.target, self.readouts
    if ship then
        local mission = ship.mission and pilot.tracker.instances[ship.mission]
        local name = rules.targetName(ship, mission and mission.details.specialShipName)
        local label, value = rules.targetStatus(ship.condition)
        local affiliation = rules.affiliation(ship, self.catalog.government)
        readouts.target.text, readouts.targetStatus.text, readouts.affiliation.text = name, label .. value, affiliation
        -- The original's one ship with a line of its own.
        if ship.person and ship.person.id == 639 then
            self:drawWell("target", { { name, "text", nil, frame.name }, { "Ambrosia", "text", nil, frame.status } })
        else
            self:drawWell("target", { { name, "text", nil, frame.name }, { label, "dim", frame.left, frame.status },
                { value, "text", label ~= "" and "next" or frame.left, frame.status },
                { affiliation, "dim", frame.right, frame.status } })
        end
    else
        readouts.target.text, readouts.targetStatus.text, readouts.affiliation.text = "No Target", "", ""
        self:drawWell("target", { { "No Target", "dim", nil, frame.none } })
    end
    local id = ship and ship.shipId or false
    if id == self.values.blueprint then return end
    self.values.blueprint = id
    local picture = id and CombatPanel.picture(self.catalog, id)
    local canvas, frame = self.blueprint, layout.targetPicture
    canvas:clear()
    if picture then
        SpriteIndex.drawPicture(canvas, rules.targetPicture(id), Rect(0, 0, frame.width, frame.height), picture)
    end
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
    local text, suffix = "No Secondary Weapon", ""
    if weapon and (state.weapons[id] or 0) > 0 then
        local remaining = rules.weaponRemaining(weapon, state.ammunition)
        suffix = remaining and (" - " .. remaining) or ""
        text = self.catalog.weaponNames[id] .. suffix
    else
        weapon, self.secondary = nil, nil
    end
    self.readouts.secondary.text = text
    self:drawWell("secondary", { { text, weapon and "text" or "dim", nil, layout.wells.secondary.name, suffix } })
end

-- free: the hold's free tons.
function CombatPanel:drawCargo(pilot, missions, market, free)
    local frame, names, lines = layout.wells.cargo, {}, {}
    for id = 1, CommodityTrade.count do
        local tons = pilot.cargo[id] or 0
        if tons > 0 then
            local baseline = frame.first + (id - 1) * frame.row
            lines[#lines + 1] = { self.catalog.commodities[id], "dim", frame.left, baseline }
            lines[#lines + 1] = { tostring(tons), "text", frame.tons, baseline }
        end
    end
    for _, instance in pairs(pilot.tracker.instances) do
        local kind = missions:cargoAboard(instance)
        if kind then names[#names + 1] = self.catalog.cargo[kind + 1] or "" end
    end
    for _, id in ipairs(market and market.ids or {}) do
        if (pilot.cargo[id] or 0) > 0 then names[#names + 1] = market.goods[id].shortName end
    end
    local special, credits = rules.special(names), rules.credits(pilot.credits)
    free = tostring(math.max(0, free))
    self.readouts.free.text, self.readouts.special.text, self.readouts.credits.text = free, special or "", credits
    lines[#lines + 1] = { "Free:", "dim", frame.right, frame.free }
    lines[#lines + 1] = { free, "text", frame.freeTons, frame.free }
    if special then
        lines[#lines + 1] = { "Special:", "dim", frame.right, frame.special }
        lines[#lines + 1] = { special, "text", frame.inset, frame.specialName }
    end
    lines[#lines + 1] = { "Credits:", "dim", frame.right, frame.credits }
    lines[#lines + 1] = { credits, "text", frame.inset, frame.creditsValue }
    self:drawWell("cargo", lines)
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
    -- WP6.37: the original's key takes the nearest hostile. The flight extras (WP6.22) step through them all instead.
    local hostile = Preferences.down(scene, bindings.hostileTarget)
    if hostile and not self.hostileHeld then
        local any = scene:keyDown(Key.LeftAlt)
        if any or not Preferences.flightExtrasEnabled() then
            self.target = rules.nearestTarget(traffic.ships, origin, any)
        else
            local current = self.target == self.lastHostileTarget and self.target or nil
            self.target = rules.cycleTarget(traffic.ships, origin, current, 1, false, true)
        end
        self.lastHostileTarget = not any and self.target or nil
        self.ownedTarget = any and self.target or nil
        if not self.target then traffic.comms.cues.refuse:play() end
    end
    self.hostileHeld = hostile
    if weapon and not self.weaponHeld then
        self.secondary = rules.cycleWeapon(self.catalog.weapons, self:weaponState(pilot, stats, class).weapons, self.secondary,
            scene:keyDown(Key.LeftAlt))
    end
    self.targetHeld, self.weaponHeld = target, weapon
end

-- boost: the ship's sensor outfits (ModType 24).
function CombatPanel:step(frame, traffic, condition, inhibited, boost)
    if self.alertState.epoch ~= traffic.epoch then
        self.alertState = { epoch = traffic.epoch }
    end
    self.blink = rules.radarBlink(frame)
    -- WP6.33: the original draws the radar every 15 steps, and each draw may be static instead.
    if self.sensors and frame % RadarStatic.period == 0 and traffic.system then
        local fields = traffic.system.fields or traffic.system
        local function random(n) return traffic.random(n) - 1 end
        self:showStatic(RadarStatic.roll(fields.Interference, boost, random) and random(RadarStatic.count) or nil)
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
