-- Escape Velocity Override sprites. Each spïn record names a sprite PICT, a mask PICT of the same size,
-- a frame size (xSize by ySize) and a frame grid (xTiles by yTiles). SpriteIndex.load returns the
-- record with a masked Legacy.Macintosh.Picture laid out as that grid: frame 0 is the top-left tile,
-- then left to right and top to bottom. In the mask, white is opaque and black is transparent. Ships
-- and weapons have 36 frames: frame 0 points up and each later frame turns 10 degrees clockwise.
-- Needs ClassicRecord and OverrideLayouts.
SpriteIndex = {}

-- One masked picture per sprite PICT, mask PICT and frame size, shared by every spïn that names it.
local pictures = {}
local hdScales = {}

local function picture(id) return Resource.Descriptor.typedIdentified("PICT", id) end

-- The spïn record's fields, checked, without loading any pictures.
function SpriteIndex.record(id)
    local record, problem = ClassicRecord.load(Resource.Descriptor.typedIdentified("spïn", id), OverrideLayouts["spïn"])
    if not record then
        return nil, string.format("spïn #%d: %s", id, tostring(problem))
    end
    local fields = record.fields
    -- As in the original, a stellar's picture is one frame whatever its grid says. A few plug-ins leave half a grid empty.
    if id >= 300 and id <= 363 then fields.xTiles, fields.yTiles = 1, 1 end
    if fields.xTiles <= 0 then fields.xTiles = fields.yTiles end
    if fields.yTiles <= 0 then fields.yTiles = fields.xTiles end
    if fields.xSize <= 0 or fields.ySize <= 0 or fields.xTiles <= 0 or fields.yTiles <= 0 then
        return nil, string.format("spïn #%d has frame size %dx%d and grid %dx%d", id, fields.xSize, fields.ySize,
                                  fields.xTiles, fields.yTiles)
    end
    return {
        id = id,
        name = record.name,
        spritesId = fields.SpritesID,
        masksId = fields.MasksID,
        frameWidth = fields.xSize,
        frameHeight = fields.ySize,
        xTiles = fields.xTiles,
        yTiles = fields.yTiles,
        frameCount = fields.xTiles * fields.yTiles,
    }
end

-- HD pictures: a sïmg with a PICT's ID is that picture at a whole multiple of its size (override/hd_pack.py
-- builds them, a sprite with its mask already applied as alpha). Returns the StaticImage and the multiple, or
-- nil when there is none or it does not fit, and the reason it does not. SpriteIndex.setHD turns them on and off.
SpriteIndex.hd = true
-- Counts the switches: whoever keeps a picture compares it with the count it loaded the picture at.
SpriteIndex.generation = 0

-- The sïmg IDs a plug-in's own artwork stands in for. types: a plug-in's resource IDs by type. One that brings its own
-- sïmg keeps it.
local replaced = {}

function SpriteIndex.replacedBy(types)
    for _, id in ipairs(types["PICT"] or {}) do replaced[id] = true end
    for _, id in ipairs(types["cicn"] or {}) do replaced[30000 + id] = true end
    for _, id in ipairs(types["sïmg"] or {}) do replaced[id] = nil end
end

function SpriteIndex.hdPicture(id, width, height)
    if not SpriteIndex.hd or replaced[id] then return nil end
    local reference = Resource.Descriptor.typedIdentified("sïmg", id)
    if not reference:valid() then return nil end
    local ok, image = pcall(StaticImage, reference)
    if not ok then return nil, string.format("sïmg #%d: %s", id, tostring(image)) end
    local size = image.size
    local scale = size.width / width
    if scale < 1 or scale ~= math.floor(scale) or size.height ~= height * scale then
        return nil, string.format("sïmg #%d is %dx%d, not a whole multiple of PICT %d's %dx%d", id, size.width,
                                  size.height, id, width, height)
    end
    return image, scale
end

local hdImages = {}

-- The HD Remaster preference. Nothing built before the switch is shared afterwards.
function SpriteIndex.setHD(on)
    on = on ~= false
    if on == SpriteIndex.hd then return end
    SpriteIndex.hd = on
    SpriteIndex.generation = SpriteIndex.generation + 1
    pictures, hdScales, hdImages = {}, {}, {}
end

-- Whether the HD pack is there to switch on: hd_pack.py puts the status panel in every pack.
function SpriteIndex.hasHD()
    return Resource.Descriptor.typedIdentified("sïmg", 128):valid()
end

-- Sizes come from HD_ONLY_PICTURE_REFERENCES in hd_pack.py; keep the two lists the same.
local portraitSize = { width = 100, height = 100 }
local hdOnlyPictureSizes = {
    [5011] = portraitSize,
    [5027] = portraitSize,
    [5028] = portraitSize,
    [5029] = portraitSize,
    [5030] = portraitSize,
    [5033] = portraitSize,
    [5035] = portraitSize,
    [5036] = portraitSize,
    [5037] = portraitSize,
    [5038] = portraitSize,
    [5326] = portraitSize,
    [5336] = portraitSize,
}

-- Returns the display image and its logical dimensions, including HD-only portraits.
function SpriteIndex.displayPicture(id, classic)
    local cached = hdImages[id]
    if cached then return cached.image, cached.size, true end
    if not classic then
        local reference = picture(id)
        if reference:valid() then classic = Legacy.Macintosh.Picture(reference) end
    end
    local size = classic and classic.size or hdOnlyPictureSizes[id]
    if size and cached == nil then
        local hd, scaleOrProblem = SpriteIndex.hdPicture(id, size.width, size.height)
        if not hd and scaleOrProblem then print("HD_PICTURE_SKIPPED " .. scaleOrProblem) end
        hdImages[id] = hd and { image = hd, size = size } or false
        if hd then return hd, size, true end
    end
    return classic, size, false
end

function SpriteIndex.drawPicture(canvas, id, rect, classic)
    local image, _, hd = SpriteIndex.displayPicture(id, classic)
    if hd then
        canvas:drawStaticImage(image, rect)
    elseif image then
        canvas:drawMacintoshPicture(image, rect)
    end
end

-- The HD sheet for a record, laid out in frames of its size times the multiple, or nil.
local function buildHD(sprite)
    if replaced[sprite.masksId] then return nil end
    local image, problem = SpriteIndex.hdPicture(sprite.spritesId, sprite.frameWidth * sprite.xTiles,
                                                 sprite.frameHeight * sprite.yTiles)
    if not image then
        if problem then print("HD_PICTURE_SKIPPED " .. problem) end
        return nil
    end
    local scale = image.size.width / (sprite.frameWidth * sprite.xTiles)
    image:layoutSprites(Size(sprite.frameWidth * scale, sprite.frameHeight * scale))
    if image.spriteCount ~= sprite.frameCount then
        print(string.format("HD_PICTURE_SKIPPED sïmg #%d: %d frames laid out, expected %d", sprite.spritesId,
                            image.spriteCount, sprite.frameCount))
        return nil
    end
    sprite.hdScale = scale
    return image
end

-- Builds a new masked picture for a record and lays out its frames. Not shared or cached. With an HD sheet
-- (see SpriteIndex.hdPicture) the result is a StaticImage whose frames are hdScale times the record's size;
-- entities showing it are sized to the record's frame, so they draw at the classic size.
function SpriteIndex.build(sprite)
    local hd = buildHD(sprite)
    if hd then return hd end
    local width, height = sprite.frameWidth * sprite.xTiles, sprite.frameHeight * sprite.yTiles
    -- The original (PowerPC 0x1001E4FC) draws the PICT and its mask into a rectangle of the grid's size, which stretches
    -- them when they differ. Its own always match; many plug-ins' don't.
    local ok, result = pcall(Legacy.Macintosh.Picture.loadMaskedSized, picture(sprite.spritesId), picture(sprite.masksId),
                             Size(width, height))
    if not ok then
        return nil, string.format("spïn #%d: PICT %d with mask %d: %s", sprite.id, sprite.spritesId, sprite.masksId,
                                  tostring(result))
    end
    if result.size.width ~= width or result.size.height ~= height then
        return nil, string.format("spïn #%d: PICT %d is %dx%d, expected %dx%d", sprite.id, sprite.spritesId,
                                  result.size.width, result.size.height, width, height)
    end
    result:layoutSprites(Size(sprite.frameWidth, sprite.frameHeight))
    if result.spriteCount ~= sprite.frameCount then
        return nil, string.format("spïn #%d: %d frames laid out, expected %d", sprite.id, result.spriteCount,
                                  sprite.frameCount)
    end
    return result
end

local loadExact

-- The record with .picture set to its masked picture. The original stops when it can't read one; some plug-ins name
-- pictures that don't exist, so here the nearest sprite of the same kind (ships 128 up, weapons 200 up and so on) stands
-- in. exact: don't.
function SpriteIndex.load(id, exact)
    local sprite, problem = loadExact(id)
    if sprite or exact then return sprite, problem end
    local first = math.max(128, math.floor(id / 100) * 100)
    local last = math.floor(id / 100) * 100 + 99
    for step = 1, 99 do
        for _, other in ipairs({ id - step, id + step }) do
            if other >= first and other <= last and Resource.Descriptor.typedIdentified("spïn", other):valid() then
                sprite = loadExact(other)
                if sprite then
                    print(string.format("SPRITE_REPLACED %s; using spïn #%d", tostring(problem), other))
                    sprite.id = id
                    return sprite
                end
            end
        end
    end
    return nil, problem
end

-- Shared with other records that name the same pictures.
function loadExact(id)
    local sprite, problem = SpriteIndex.record(id)
    if not sprite then
        return nil, problem
    end
    local key = string.format("%d/%d/%dx%d", sprite.spritesId, sprite.masksId, sprite.frameWidth, sprite.frameHeight)
    local shared = pictures[key]
    if not shared then
        shared, problem = SpriteIndex.build(sprite)
        if not shared then
            return nil, problem
        end
        pictures[key] = shared
        hdScales[key] = sprite.hdScale
    end
    sprite.picture = shared
    sprite.hdScale = hdScales[key]
    return sprite
end

-- The frame showing a heading in degrees, 0 up and increasing clockwise, for a sprite whose frames
-- turn a full circle.
function SpriteIndex.frameForHeading(sprite, degrees)
    local count = sprite.frameCount
    return math.floor((degrees % 360) * count / 360)
end
