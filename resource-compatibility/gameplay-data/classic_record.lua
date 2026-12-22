ClassicRecord = {}

local function unsignedWord(data, offset)
    local high, low = data:byte(offset, offset + 1)
    return high * 256 + low
end

local function signedWord(data, offset)
    local value = unsignedWord(data, offset)
    return value < 0x8000 and value or value - 0x10000
end

local function unsignedLong(data, offset)
    return unsignedWord(data, offset) * 0x10000 + unsignedWord(data, offset + 2)
end

local function signedLong(data, offset)
    local value = unsignedLong(data, offset)
    return value < 0x80000000 and value or value - 0x100000000
end

local formats = {
    DWRD = { bytes = 2, read = signedWord },
    HWRD = { bytes = 2, read = unsignedWord },
    DLNG = { bytes = 4, read = signedLong },
    HLNG = { bytes = 4, read = unsignedLong },
    RECT = {
        bytes = 8,
        read = function(data, offset)
            return {
                signedWord(data, offset),
                signedWord(data, offset + 2),
                signedWord(data, offset + 4),
                signedWord(data, offset + 6),
            }
        end,
    },
}

-- layout.minimumBytes, when set, lets a record stop early: a record of at least that many bytes
-- that ends exactly at a field boundary leaves the remaining fields absent (nil). Generated
-- Override layouts set it to the shortest stored record, because several original types store
-- fewer bytes than their templates describe.
--
-- WP6.4b: plug-ins made for earlier Override versions store shorter records (a 76-byte ship
-- against the game's 112). When ClassicRecord.padShortRecords is set, which the plug-in loader
-- does once a plug-in has loaded, a record shorter than minimumBytes is zero-filled up to it and
-- marked padded. The base game's records all meet their minimums, so they decode as before.
--
-- WP6.4f: a mission bit field that the record lacks is -1, "no bit", not 0, which would ask for bit 0. Records from before
-- those fields existed (24-byte dudes, 30-byte fleets) would otherwise never appear.
ClassicRecord.padShortRecords = false
function ClassicRecord.isBitField(label)
    return label ~= nil and (label:match("^[%a]+Bit$") or label:match("^[%a]+BitSet%d?$") or label:match("^[%a]+BitClr$")) ~= nil
end
local function withoutBits(value, format, label, offset, length)
    if offset <= length or not ClassicRecord.isBitField(label) then return value end
    return format == "RECT" and { -1, -1, -1, -1 } or -1
end
function ClassicRecord.decode(data, layout)
    local fields = {}
    local offset = 1
    local minimum = layout.minimumBytes
    local padded, stored = false, #data
    if ClassicRecord.padShortRecords and minimum and #data < minimum then
        data = data .. string.rep("\0", minimum - #data)
        padded = true
    end
    for index, field in ipairs(layout) do
        local label = field.label
        local format = formats[field.format]
        if not format then
            return nil, string.format("Unsupported classic field format at field %d", index)
        end
        if label and fields[label] ~= nil then
            return nil, string.format("Duplicate classic field label %s", label)
        end
        if offset + format.bytes - 1 > #data then
            if minimum and #data >= minimum and offset - 1 == #data then
                break
            end
            if ClassicRecord.padShortRecords and offset <= #data + 1 then
                -- A plug-in's record cut off inside a field: fill that field, and leave the rest absent.
                data = data .. string.rep("\0", offset + format.bytes - 1 - #data)
                padded, minimum = true, 0
                if label then fields[label] = withoutBits(format.read(data, offset), field.format, label, offset, stored) end
                break
            end
            return nil, string.format("Truncated classic record at field %s", label or tostring(index))
        end
        if label then
            fields[label] = withoutBits(format.read(data, offset), field.format, label, offset, stored)
        end
        offset = offset + format.bytes
    end
    return { fields = fields, payload = data, trailer = data:sub(offset), padded = padded or nil }
end

-- A typed scan includes every matching file. Resolve duplicate IDs through the
-- direct lookup so the catalogues use the same WP6.4 precedence as the rest of the game.
function ClassicRecord.references(kind)
    local matches = Resource.Descriptor.typed(kind):matchingResources()
    local references, slots = {}, {}
    for index = 1, matches.count do
        local reference = matches:at(index)
        local id = Resource.Reader(reference).id
        local slot = slots[id]
        if slot then
            references[slot] = Resource.Descriptor.typedIdentified(kind, id)
        else
            slots[id] = #references + 1
            references[#references + 1] = reference
        end
    end
    return references
end

function ClassicRecord.load(reference, layout)
    local reader = Resource.Reader(reference)
    if not reader.isValid then
        return nil, "Classic resource was not found"
    end

    local bytes = {}
    while reader.bytesAvailable do
        bytes[#bytes + 1] = string.char(reader:readByte())
    end
    local result, problem = ClassicRecord.decode(table.concat(bytes), layout)
    if not result then
        return nil, string.format("%s #%d: %s", reader.type, reader.id, problem)
    end
    result.id = reader.id
    result.name = reader.name
    result.type = reader.type
    return result
end
