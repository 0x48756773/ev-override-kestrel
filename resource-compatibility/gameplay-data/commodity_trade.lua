CommodityTrade = { count = 6, lot = 10, exchangeFlag = 0x02, maxCredits = 0x7fffffff, newsTarget = 0 }
CommodityTrade.__index = CommodityTrade

local rates = { [1] = 80, [2] = 100, [4] = 125 }
local labels = { [1] = "Low", [2] = "Med", [4] = "High" }

function CommodityTrade.level(flags, commodity)
    if math.floor(flags / CommodityTrade.exchangeFlag) % 2 == 0 then return end
    local level = math.floor(flags / 16 ^ (8 - commodity)) % 16
    if rates[level] then return level end
end

-- Park–Miller with an injectable seed. The product fits exactly in a Lua number.
function CommodityTrade.randomSource(seed)
    seed = math.floor(seed) % 2147483647
    if seed == 0 then seed = 1 end
    return function()
        seed = seed * 48271 % 2147483647
        return seed / 2147483647
    end
end

function CommodityTrade.new(commodities, events, objects, random)
    local trade = setmetatable({
        commodities = commodities, events = events, eventIds = {}, newsIds = {}, objects = objects,
        random = random or CommodityTrade.randomSource(os.time()),
    }, CommodityTrade)
    for id, event in pairs(events) do
        local ids = event.fields.Stellar == -2 and trade.newsIds or trade.eventIds
        ids[#ids + 1] = id
    end
    table.sort(trade.eventIds)
    table.sort(trade.newsIds)
    return trade
end

-- The engine adapter. The rules below work with decoded records in standalone Lua.
function CommodityTrade.load(objects, legal)
    local function strings(id)
        local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", id))
        assert(reader.isValid and reader:readShort() >= CommodityTrade.count, "Missing commodity STR# " .. id)
        local values = {}
        for index = 1, CommodityTrade.count do values[index] = reader:readPStr() end
        return values
    end
    local names, lowerNames, basePrices = strings(4000), strings(4001), strings(4004)
    local commodities = {}
    for index, name in ipairs(names) do
        local basePrice = assert(tonumber(basePrices[index]), "Invalid commodity base price")
        assert(basePrice > 0 and basePrice % 1 == 0, "Invalid commodity base price")
        commodities[index] = { name = name, lowerName = lowerNames[index], basePrice = basePrice }
    end
    local events = {}
    local matches = Resource.Descriptor.typed("öops"):matchingResources()
    for index = 1, matches.count do
        local event = assert(ClassicRecord.load(matches:at(index), OverrideLayouts["öops"]))
        events[event.id] = event
    end
    local trade = CommodityTrade.new(commodities, events, objects)
    trade.special, trade.legal = SpecialGoods.load(), legal
    return trade
end

function CommodityTrade:specialQuotes(object, pilot)
    local rows, market = {}, self.special
    local offers = market and market.byStellar[object.id]
    if not offers or math.floor(object.fields.Flags / CommodityTrade.exchangeFlag) % 2 == 0 then return rows end
    local system = object.fields.System
    local spread = self.legal and system and self.legal:systemGovernment(system)
        and self.legal:record(pilot, system) < 0 and 1.1 or 1.25
    for _, offer in ipairs(offers) do rows[#rows + 1] = SpecialGoods.quote(market, offer, spread) end
    return rows
end

-- The öops bit ranges differ from the ordinary set/clear operand encoding.
local function eventCondition(state, word)
    if word == -1 then return true, false end
    if word >= 0 and word <= 511 then return state:allows(word, -1), true end
    if word >= 1000 and word <= 1511 then return state:allows(word - 1000, -1), false end
    if word >= 2000 and word <= 2511 then return state:allows(word - 1000, -1), false end
    if word >= 3000 and word <= 3511 then return state:allows(word - 2000, -1), true end
    return false, false
end

function CommodityTrade:validTarget(event, stellarId)
    local fields = event.fields
    local object = self.objects[stellarId]
    return (fields.Stellar == stellarId or fields.Stellar == -1)
       and object and self.commodities[fields.Commodity + 1]
       and CommodityTrade.level(object.fields.Flags, fields.Commodity + 1) ~= nil
end

function CommodityTrade:validOccurrence(event, stellarId, endDay, day, allowNews)
    local fields = event.fields
    if fields.Duration <= 0 or endDay > day + fields.Duration then return false end
    if fields.Stellar == -2 then
        return allowNews and stellarId == CommodityTrade.newsTarget and endDay >= fields.Duration
    end
    return endDay > day and self:validTarget(event, stellarId)
end

-- The expired entry remembers a held trigger. A cleared bit rearms the story after the bulletin ends.
function CommodityTrade:refreshNews(pilot)
    local active = pilot.activePriceEvents
    for _, id in ipairs(self.newsIds) do
        local fields = self.events[id].fields
        local occurrence = active[id]
        local allowed = eventCondition(pilot.tracker.state, fields.MissionBit)
        if not occurrence and allowed and fields.Duration > 0 then
            active[id] = { stellarId = CommodityTrade.newsTarget, endDay = pilot.days + fields.Duration }
        elseif occurrence and occurrence.endDay <= pilot.days and not allowed then
            active[id] = nil
        end
    end
end

function CommodityTrade:eventTarget(event)
    local stellar = event.fields.Stellar
    if stellar ~= -1 then
        if self:validTarget(event, stellar) then return stellar end
        return
    end
    local eligible = {}
    for id in pairs(self.objects) do
        if self:validTarget(event, id) then eligible[#eligible + 1] = id end
    end
    table.sort(eligible)
    if #eligible > 0 then return eligible[math.floor(self.random() * #eligible) + 1] end
end

function CommodityTrade:advanceDays(pilot, elapsed)
    local active = pilot.activePriceEvents
    local state = pilot.tracker.state
    self:refreshNews(pilot)
    for _ = 1, elapsed do
        pilot.days = pilot.days + 1
        if self.onDay then self.onDay(pilot) end
        for id, occurrence in pairs(active) do
            local event = self.events[id]
            if occurrence.endDay <= pilot.days and (not event or event.fields.Stellar ~= -2) then active[id] = nil end
        end
        for _, id in ipairs(self.eventIds) do
            local event = self.events[id]
            local fields = event.fields
            if not active[id] and fields.Duration > 0 then
                local allowed, forced = eventCondition(state, fields.MissionBit)
                if allowed and (forced or (fields.Freq > 0 and self.random() * 100 < fields.Freq)) then
                    local stellarId = self:eventTarget(event)
                    if stellarId then active[id] = { stellarId = stellarId, endDay = pilot.days + fields.Duration } end
                end
            end
        end
        self:refreshNews(pilot)
    end
end

function CommodityTrade:quote(object, commodity, pilot)
    local level = CommodityTrade.level(object.fields.Flags, commodity)
    if not level then return end
    local goods = self.commodities[commodity]
    local price = math.floor(goods.basePrice * rates[level] / 100)
    local delta, message = 0, nil
    for _, id in ipairs(self.eventIds) do
        local occurrence = pilot.activePriceEvents[id]
        local event = self.events[id]
        if occurrence and occurrence.endDay > pilot.days and occurrence.stellarId == object.id
           and event.fields.Commodity == commodity - 1 then
            local change = event.fields.PriceDelta
            delta = delta + change
            if not message and change ~= 0 then
                message = event.name .. (change > 0 and " has raised the price of " or " has lowered the price of ")
                    .. goods.lowerName .. "."
            end
        end
    end
    local status = delta > 0 and "Higher" or delta < 0 and "Lower" or labels[level]
    return { commodity = commodity, level = level, price = math.max(1, price + delta), status = status, message = message }
end

function CommodityTrade:quotes(object, pilot)
    local rows = {}
    for commodity = 1, CommodityTrade.count do
        local quote = self:quote(object, commodity, pilot)
        if quote then rows[#rows + 1] = quote end
    end
    for _, quote in ipairs(self:specialQuotes(object, pilot)) do rows[#rows + 1] = quote end
    return rows
end

-- Mission cargo (pilot.missionTons, kept by MissionRules) shares the hold.
function CommodityTrade.freeHold(pilot, capacity)
    -- WP5.3b: the cargo cheat (cheats.lua) makes room for commodities, special goods and mission cargo.
    local cheats = rawget(_G, "Cheats")
    if cheats and cheats.on("cargo") then return cheats.unlimitedHold end
    capacity = capacity + (pilot.escortHolds or 0)
    for _, tons in pairs(pilot.cargo or {}) do capacity = capacity - tons end
    return capacity - (pilot.missionTons or 0)
end

function CommodityTrade.missionFreeHold(pilot, capacity)
    local cheats = rawget(_G, "Cheats")
    if cheats and cheats.on("cargo") then return cheats.unlimitedHold end
    return math.min(capacity - (pilot.missionTons or 0), CommodityTrade.freeHold(pilot, capacity))
end

-- lot defaults to the original's ten; WP6.20's Buy Max and Sell Max pass math.huge.
function CommodityTrade.quantity(action, quote, pilot, capacity, lot)
    lot = lot or CommodityTrade.lot
    if not quote or (quote.action and quote.action ~= action) then return 0 end
    if action == "buy" then
        return math.min(lot, CommodityTrade.freeHold(pilot, capacity),
                        math.floor(pilot.credits / quote.price))
    elseif action == "sell" then
        return math.min(lot, pilot.cargo[quote.commodity] or 0,
                        math.floor((CommodityTrade.maxCredits - pilot.credits) / quote.price))
    end
    return 0
end

function CommodityTrade:transact(action, object, commodity, pilot, capacity, lot)
    local quote
    if commodity <= CommodityTrade.count then
        quote = self:quote(object, commodity, pilot)
    else
        for _, candidate in ipairs(self:specialQuotes(object, pilot)) do
            if candidate.commodity == commodity and candidate.action == action then quote = candidate; break end
        end
    end
    local quantity = CommodityTrade.quantity(action, quote, pilot, capacity, lot)
    if quantity <= 0 then return 0 end
    local change = action == "buy" and quantity or -quantity
    local held = (pilot.cargo[commodity] or 0) + change
    pilot.cargo[commodity] = held > 0 and held or nil
    pilot.credits = pilot.credits - change * quote.price
    return quantity
end

-- Port addition (player request 2026-12-15): a balance of a million credits or more shows in millions, to one
-- decimal place, cut rather than rounded so it never shows more than the pilot has. 2,500,000 is 2.5M and
-- 25,000,000 is 25M. Below a million it is format(value), or the plain number.
function CommodityTrade.creditsText(value, format)
    value = math.floor(value)
    if value >= 1000000 then
        local tenths = math.floor(value / 100000)
        local whole, fraction = math.floor(tenths / 10), tenths % 10
        return fraction == 0 and ("%dM"):format(whole) or ("%d.%dM"):format(whole, fraction)
    end
    return format and format(value) or tostring(value)
end
