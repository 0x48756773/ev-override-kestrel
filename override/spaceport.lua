Spaceport = {}

local function flag(object, mask)
    return bit.band(object.fields.Flags, mask) ~= 0
end

-- Override Bible, spöb Flags. The uninhabited bit gates fuel and repairs.
function Spaceport.canLand(object)
    return flag(object, 0x01)
end

function Spaceport.services(object)
    local inhabited = not flag(object, 0x20)
    return {
        exchange = flag(object, CommodityTrade.exchangeFlag),
        outfitter = flag(object, OutfitRules.outfitterFlag),
        shipyard = flag(object, ShipyardRules.shipyardFlag),
        bar = flag(object, 0x40),
        -- No spöb flag gates the mission computer; every inhabited stellar has one.
        missions = inhabited,
        refuel = inhabited,
        repair = inhabited,
    }
end

-- refusal: the legal refusal for the stellar (LegalRules:landingRefusal), or nil.
function Spaceport.approach(object, position, speed, refusal)
    if not object then return "No stellar target" end
    if not Spaceport.canLand(object) then return "Landing unavailable" end
    if refusal then return refusal end
    return Docking.approachNotice({
        x = object.fields.xPos, y = object.fields.yPos, radius = Docking.radius, maxSpeed = Docking.maxSpeed,
    }, position.x, position.y, speed, "Brake to land")
end

local function resource(kind, id)
    return Resource.Descriptor.typedIdentified(kind, id)
end

-- Override Bible, spöb CustPicID and dësc stellar descriptions.
function Spaceport.content(object)
    local pictureId = object.fields.CustPicID
    if pictureId == -1 or not resource("PICT", pictureId):valid() then
        pictureId = 10000 + object.fields.Type
    end
    local reader = Resource.Reader(resource("dësc", object.id))
    local description = reader.isValid and reader:readCStr() or ""
    return pictureId, (description:gsub("\r\n", "\n"):gsub("\r", "\n"))
end

-- WP6.27: DITL 1000's items, from the original's spaceport (CODE 5 FUN_00501a8a, hit-test FUN_0050a11e).
Spaceport.items = {
    refuel = 4, picture = 5, description = 6, exchange = 7, outfit = 8, shipyard = 9, missions = 10, bar = 11,
    leave = 12, missionsAlone = 13,
}

-- The original's keys (0x005022C0-0x00502366): Return or Enter leaves, R or F refuels, C, E or T opens the
-- exchange, O the outfitter, S the shipyard, N the mission computer and B the bar.
Spaceport.keys = { r = "refuel", f = "refuel", c = "exchange", e = "exchange", t = "exchange", o = "outfit",
    s = "shipyard", n = "missions", b = "bar" }

-- Refuel Ship (0x00501D70-0x00501E98): the shortfall truncated to whole units costs one credit each. A pilot
-- short of credits buys what they can afford. The stellar's runtime byte +0x20 makes it free; WP5.5 reads
-- that byte as domination, and so does the port.
function Spaceport.refuelPurchase(fuel, capacity, credits, free)
    local amount = math.max(0, math.floor(capacity - fuel))
    if not free and amount > credits then amount = math.max(0, credits) end
    return amount, free and 0 or amount
end

-- The landing picture, in HD when there is one. SpriteIndex.drawPicture would keep every HD picture it draws; at
-- about 6 MB each, the 36 of them would hold over 200 MB, so this one is loaded for each landing.
local function drawPicture(surface, id, rect)
    local classic = Legacy.Macintosh.Picture(resource("PICT", id))
    local hd, problem = SpriteIndex.hdPicture(id, classic.size.width, classic.size.height)
    if hd then
        surface:drawStaticImage(hd, rect)
        return true
    end
    if problem then print("HD_PICTURE_SKIPPED " .. problem) end
    surface:drawMacintoshPicture(classic, rect)
    return false
end

local function fitDescription(text, frame)
    local measure = Canvas(Size(1, 1))
    local font
    for _, pixels in ipairs({ 10, 9, 8 }) do
        font = ClassicDialog.font(pixels)
        measure.font = font
        if measure:layoutTextInBounds(text, Size(frame.width, 1000)).height <= frame.height then break end
    end
    return font
end

-- legalStatus: a function returning the pilot's legal status in the system (kept as view.header for checks).
-- areaWidth: the width left of the status bar; the dialog is centred there, as in the original.
function Spaceport.open(system, object, width, height, request, legalStatus, areaWidth)
    areaWidth = areaWidth or width
    local view = ClassicDialog.layout(1000, areaWidth, height)
    local items, frames = Spaceport.items, view.itemFrames
    local pictureId, description = Spaceport.content(object)
    local services = Spaceport.services(object)
    local text = description ~= "" and description or "No description available."

    local surface = Canvas(Size(areaWidth, height))
    surface.penColor = Color(0, 0, 0, 255)
    surface:fillRect(Rect(0, 0, areaWidth, height))
    surface.penColor = Color(136, 136, 136, 255)
    surface:drawRect(Rect(view.left, view.top, view.width - 1, view.height - 1))
    local picture = frames[items.picture]
    local function drawLanding()
        view.pictureHD = drawPicture(surface, pictureId,
            Rect(view.left + picture.x, view.top + picture.y, picture.width, picture.height))
    end
    drawLanding()
    -- WP6.29: the HD Remaster was switched while landed.
    function view.refreshArt()
        drawLanding()
        surface:rebuildEntityTexture()
    end
    local box = frames[items.description]
    local font = fitDescription(text, box)
    surface.font = font
    surface.penColor = Color(255, 255, 255, 255)
    surface:layoutTextInBounds(text, Size(box.width, box.height))
    surface:drawText(Point(view.left + box.x, view.top + box.y))
    surface:rebuildEntityTexture()
    local layer = ClassicDialog.position(SceneEntity(surface), 0, 0)

    local function button(item, normal, action)
        local frame = frames[item]
        return ClassicDialog.pictureButton(layer, { x = view.left + frame.x, y = view.top + frame.y,
            width = frame.width, height = frame.height }, normal, normal + 1, function() request(action) end)
    end
    -- PICT 7014-7023 (Leave, Refuel Ship, Commodity Exchange, Outfit Ship, Visit Shipyard), 7032 Mission
    -- Computer and 7090 Spaceport Bar, as the original loads them. The mission computer takes item 10 beside
    -- the bar, or the centred item 13 when there is no bar.
    local leave = button(items.leave, 7014, "launch")
    local refuel = services.refuel and button(items.refuel, 7016, "refuel") or nil
    local exchange = services.exchange and button(items.exchange, 7018, "exchange") or nil
    local outfit = services.outfitter and button(items.outfit, 7020, "outfit") or nil
    local shipyard = services.shipyard and button(items.shipyard, 7022, "shipyard") or nil
    local missions = services.missions
        and button(services.bar and items.missions or items.missionsAlone, 7032, "missions") or nil
    local bar = services.bar and button(items.bar, 7090, "bar") or nil
    local notice = TextEntity(" ")
    notice.font = ClassicDialog.font(10)
    notice.textColor = Color(255, 160, 160, 255)
    ClassicDialog.attach(layer, notice, view.left, view.top + view.height + 6)

    local siteType = flag(object, 0x20) and "Uninhabited" or flag(object, 0x10) and "Station" or "Spaceport"
    local facilities = {}
    if services.exchange then facilities[#facilities + 1] = "Exchange" end
    if services.outfitter then facilities[#facilities + 1] = "Outfitter" end
    if services.shipyard then facilities[#facilities + 1] = "Shipyard" end
    if services.bar then facilities[#facilities + 1] = "Bar" end
    -- title, header, facilities and status are not drawn (the original shows none of them); the checks read them.
    view.layer, view.object, view.services, view.pictureId = layer, object, services, pictureId
    view.title = { text = object.name }
    view.description = { text = text, font = font, size = Size(box.width, box.height) }
    view.facilities = { text = table.concat(facilities, "  ·  ") }
    view.status = { text = "" }
    view.headerPrefix = system.name .. "  /  " .. siteType
    view.header = { text = view.headerPrefix }
    view.legalStatus = legalStatus
    view.notice = notice
    view.leave, view.refuel, view.exchange, view.outfit = leave, refuel, exchange, outfit
    view.shipyard, view.missions, view.bar = shipyard, missions, bar
    return view
end

function Spaceport.update(view, ship, capacity, saveNotice)
    view.status.text = string.format("Fuel  %d / %d     Shields  %d / %d     Armor  %d / %d",
        ship.fuel, capacity.Fuel, ship.shields, capacity.Shield, ship.armor, capacity.Armor)
    if saveNotice then view.status.text = view.status.text .. "     " .. saveNotice end
    if view.legalStatus then view.header.text = view.headerPrefix .. "  /  " .. view.legalStatus() end
    -- Refuel Ship shows only while the tank is short (the original's Earth screenshot, fuel full, has none).
    if view.refuel then view.refuel.hidden = ship.fuel >= capacity.Fuel end
    local notice = saveNotice or " "
    if view.notice.text ~= notice then view.notice.text = notice end
end
