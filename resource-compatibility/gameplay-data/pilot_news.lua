PilotNews = {}

local function strings(id)
    local reader = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", id))
    assert(reader.isValid, "Missing news STR# " .. id)
    local values = {}
    for index = 1, reader:readShort() do values[index] = reader:readPStr() end
    return values
end

function PilotNews.load()
    return { commercials = strings(8100), generic = strings(8101), disaster = strings(8102) }
end

-- One uninterrupted bulletin per viewing. random(n) returns a one-based index.
function PilotNews.select(news, trade, pilot, random)
    local pages = {}
    for _, id in ipairs(trade.newsIds) do
        local occurrence = pilot.activePriceEvents[id]
        local text = news.disaster[id - 127]
        if occurrence and occurrence.endDay > pilot.days and text then
            pages[#pages + 1] = { kind = "mission", id = id, text = text }
        end
    end
    pages[#pages + 1] = { kind = "news", text = news.generic[random(#news.generic)] }
    pages[#pages + 1] = { kind = "commercial", text = news.commercials[random(#news.commercials)] }
    return pages
end
