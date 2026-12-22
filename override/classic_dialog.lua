ClassicDialog = {}

function ClassicDialog.layout(id, width, height)
    local dialog = Legacy.Macintosh.Dialog(Resource.Descriptor.typedIdentified("DLOG", id))
    local itemList = Legacy.Macintosh.Toolbox.DialogItemList(
        Resource.Descriptor.typedIdentified("DITL", dialog.interfaceList))
    local bounds = dialog.bounds
    local view = {
        dialog = dialog, itemList = itemList, itemFrames = {}, width = bounds.width, height = bounds.height,
        -- The map and exchange specify autoPosition 0x280A (centre on the main screen).
        left = math.floor((width - bounds.width) / 2), top = math.floor((height - bounds.height) / 2),
    }
    for index = 1, itemList.itemCount do
        local frame = itemList:itemAt(index).frame
        view.itemFrames[index] = { x = frame.x, y = frame.y, width = frame.width, height = frame.height }
    end
    return view
end

-- Text and canvas textures are sampled in physical pixels. Start at a whole pixel
-- so fractional scales do not drop or repeat columns of the texture.
function ClassicDialog.position(entity, x, y)
    local scale = Kestrel.scaleFactor()
    entity.anchorPoint = AxisOrigin.TopLeft
    entity.position = Point(math.floor(x * scale + 0.5) / scale, math.floor(y * scale + 0.5) / scale)
    return entity
end

function ClassicDialog.attach(parent, entity, x, y)
    ClassicDialog.position(entity, x, y)
    parent:addChildEntity(entity)
    return entity
end

-- WP6.26: the port's text face. Arimo (bundled in the game's Fonts folder) has Arial's widths, so layouts made
-- with Arial on Windows stay put, and every platform draws the same text.
ClassicDialog.face = "Arimo"

-- Kestrel typesets at 100 dpi. Express the desired em in logical pixels.
function ClassicDialog.font(pixels)
    return FontManager.addFont(Font.namedFont(ClassicDialog.face, math.floor(pixels * 72 / 100 + 0.5)))
end

function ClassicDialog.inside(event, entity)
    local point, size = event.location, entity.size
    return point.x >= 0 and point.y >= 0 and point.x < size.width and point.y < size.height
end

-- A button with no PICT, drawn in the grey and green of the picture buttons.
function ClassicDialog.textButton(parent, frame, caption, font, onRelease)
    local function face(fill, edge, ink)
        local canvas = Canvas(Size(frame.width, frame.height))
        canvas.penColor = edge
        canvas:fillRect(Rect(0, 0, frame.width, frame.height))
        canvas.penColor = fill
        canvas:fillRect(Rect(2, 2, frame.width - 4, frame.height - 4))
        canvas.font = font
        canvas.penColor = ink
        local size = canvas:layoutText(caption)
        canvas:drawText(Point(math.floor((frame.width - size.width) / 2), math.floor((frame.height - size.height) / 2)))
        canvas:rebuildEntityTexture()
        return SceneEntity(canvas)
    end
    local button = ClassicDialog.attach(parent, face(Color(136, 136, 136, 255), Color(68, 68, 68, 255),
        Color(244, 244, 244, 255)), frame.x, frame.y)
    local down = ClassicDialog.attach(button, face(Color(0, 96, 0, 255), Color(68, 68, 68, 255),
        Color(0, 255, 0, 255)), 0, 0)
    down.hidden = true
    button:onMouseDown(function() if button.alpha == 1 then down.hidden = false end end)
    button:onMouseRelease(function(event)
        down.hidden = true
        if button.alpha == 1 and ClassicDialog.inside(event, button) then onRelease() end
    end)
    return button
end

function ClassicDialog.pictureButton(parent, frame, normalId, pressedId, onRelease)
    -- A plug-in's pictures can be another size than the button; they are stretched to it.
    local function face(id)
        local picture = Legacy.Macintosh.Picture(Resource.Descriptor.typedIdentified("PICT", id))
        if picture.size.width == frame.width and picture.size.height == frame.height then return SceneEntity(picture) end
        local canvas = Canvas(Size(frame.width, frame.height))
        canvas:drawMacintoshPicture(picture, Rect(0, 0, frame.width, frame.height))
        canvas:rebuildEntityTexture()
        return SceneEntity(canvas)
    end
    local button = ClassicDialog.attach(parent, face(normalId), frame.x, frame.y)
    local down = ClassicDialog.attach(button, face(pressedId), 0, 0)
    down.hidden = true
    button:onMouseDown(function() if button.alpha == 1 then down.hidden = false end end)
    button:onMouseRelease(function(event)
        down.hidden = true
        if button.alpha == 1 and ClassicDialog.inside(event, button) then onRelease() end
    end)
    return button
end
