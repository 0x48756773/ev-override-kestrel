SpecialGoods = { first = 128, last = 255, growthFrames = { [0] = true, [250] = true, [500] = true, [750] = true } }

function SpecialGoods.isId(id)
    return type(id) == "number" and id % 1 == 0 and id >= SpecialGoods.first and id <= SpecialGoods.last
end

function SpecialGoods.new(records, names, shortNames)
    local market = { goods = {}, byStellar = {}, ids = {} }
    for id in pairs(records) do market.ids[#market.ids + 1] = id end
    table.sort(market.ids)
    for _, id in ipairs(market.ids) do
        local record = records[id]
        local fields, index = record.fields, id - SpecialGoods.first + 1
        market.goods[id] = { id = id, name = record.name, lowerName = names[index] or record.name,
            shortName = shortNames[index] or record.name, fields = fields }
        local function add(stellar, action, row)
            if stellar < 0 then return end
            local quotes = market.byStellar[stellar] or {}
            quotes[#quotes + 1] = { id = id, action = action, row = row }
            market.byStellar[stellar] = quotes
        end
        add(fields.SoldAt, "buy", 8)
        add(fields.BoughtAt, "sell", 7)
    end
    return market
end

function SpecialGoods.load()
    local function strings(id)
        local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", id))
        local values = {}
        if reader.isValid then
            for index = 1, reader:readShort() do values[index] = reader:readPStr() end
        end
        return values
    end
    local records, list = {}, Resource.Descriptor.typed("jünk"):matchingResources()
    for index = 1, list.count do
        local record = assert(ClassicRecord.load(list:at(index), OverrideLayouts["jünk"]))
        assert(SpecialGoods.isId(record.id), "Special good is outside the original resource range")
        records[record.id] = record
    end
    return SpecialGoods.new(records, strings(4006), strings(4005))
end

-- PowerPC 0x10034C20. Apply the spread to each port independently.
function SpecialGoods.quote(market, offer, spread)
    local good = market.goods[offer.id]
    local buying = offer.action == "buy"
    local price = buying and good.fields.BasePrice / spread or good.fields.BasePrice * spread
    return { commodity = offer.id, action = offer.action, exchangeRow = offer.row,
        price = math.max(1, math.floor(price)), status = buying and "Low" or "High" }
end

-- PowerPC 0x10027830 adds one ton for each occupied multiplying good if room remains.
function SpecialGoods.grow(market, pilot, hold, frame)
    if not SpecialGoods.growthFrames[frame % DamageRules.counterPeriod] then return end
    local room = CommodityTrade.freeHold(pilot, hold)
    for _, id in ipairs(market.ids) do
        if room < 1 then return end
        local tons = pilot.cargo[id]
        if tons and tons > 0 and bit.band(market.goods[id].fields.Flags, 1) ~= 0 then
            pilot.cargo[id], room = tons + 1, room - 1
        end
    end
end
