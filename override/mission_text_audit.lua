MissionTextAudit = {}

local function increment(counts, key)
    counts[key] = (counts[key] or 0) + 1
end

local function scan(text, counts)
    for tag in text:gmatch("<([A-Z][A-Z0-9_]*)>") do increment(counts, tag) end
end

function MissionTextAudit.run(rules, descriptions, pilot)
    local report = { byField = {}, totals = {}, fallbacks = {}, stellarFallbacks = {}, noTravelStellarName = {},
        missing = {}, unexpanded = {},
        unreferenced = {}, taggedUnreferenced = {}, referenced = {}, longest = {}, rangeCount = 0, renders = 0 }
    local function inspect(offer, field, id)
        if id then report.referenced[id] = true end
        local raw = id and descriptions[id] or (not id and offer.mission.name)
        if not raw or raw == "" then
            report.missing[#report.missing + 1] = ("%d %s %s"):format(offer.id, field, id or "name")
            return
        end
        local counts = report.byField[field] or {}
        scan(raw, counts)
        report.byField[field] = counts
        local function missingValue(tag, choice, rule, stellar)
            if rule == "noTravelStellarName" then
                report.noTravelStellarName[#report.noTravelStellarName + 1] =
                    { mission = offer.id, field = field, desc = id, tag = tag, choice = choice, stellar = stellar }
                return
            end
            increment(report.fallbacks, tag .. " -> " .. choice)
            if (tag == "DST" or tag == "DSY" or tag == "RST" or tag == "RSY") and choice ~= "empty" then
                local fields = offer.mission.fields
                report.stellarFallbacks[#report.stellarFallbacks + 1] =
                    ("%d %s desc=%s tag=%s TravelStel=%d ReturnStel=%d")
                    :format(offer.id, field, id or "none", tag, fields.TravelStel, fields.ReturnStel)
            end
        end
        local rendered
        if id then rendered = rules:renderText(offer, id, pilot, missingValue)
        else rendered = rules:substitute(raw, offer, pilot, missingValue); scan(raw, report.totals) end
        report.renders = report.renders + 1
        for tag in rendered:gmatch("<([A-Z][A-Z0-9_]*)>") do
            report.unexpanded[#report.unexpanded + 1] = ("%d %s %s <%s>"):format(offer.id, field, id or "name", tag)
        end
        if id then
            local length = #rendered:gsub("[\128-\191]", "")
            report.longest[#report.longest + 1] = { offer = offer, field = field, id = id, text = rendered, length = length }
        end
    end
    for _, id in ipairs(rules.ids) do
        local mission = rules.missions[id]
        local origin = rules:stellarCandidates(mission.fields.AvailStel, "avail")[1]
        local offer = assert(rules:rollOffer(mission, rules.galaxy.objects[origin], pilot, function() return 1 end),
            "Could not construct audit offer for mïsn " .. id)
        inspect(offer, "name")
        inspect(offer, "description", MissionRules.descriptionBase + id - 128)
        local accepted = setmetatable({ isOffer = false }, { __index = offer })
        for _, field in ipairs(MissionRules.textFields) do
            local textId = mission.fields[field]
            if textId >= 128 then inspect(field == "RefuseText" and offer or accepted, field, textId) end
        end
    end
    for id, raw in pairs(descriptions) do
        if report.referenced[id] then scan(raw, report.totals) end
        if id >= 4000 and id <= 10269 then
            report.rangeCount = report.rangeCount + 1
            if not report.referenced[id] then
                report.unreferenced[#report.unreferenced + 1] = id
                if raw:find("<[A-Za-z][A-Za-z0-9_]*>") then
                    report.taggedUnreferenced[#report.taggedUnreferenced + 1] = id
                end
                for tag in raw:gmatch("<([A-Z][A-Z0-9_]*)>") do
                    report.unexpanded[#report.unexpanded + 1] = ("unreferenced %d <%s>"):format(id, tag)
                end
            end
        end
    end
    table.sort(report.unreferenced)
    table.sort(report.taggedUnreferenced)
    table.sort(report.longest, function(a, b)
        if a.length ~= b.length then return a.length > b.length end
        if a.id ~= b.id then return a.id < b.id end
        if a.offer.id ~= b.offer.id then return a.offer.id < b.offer.id end
        return a.field < b.field
    end)
    return report
end

local function countsText(counts)
    local keys, out = {}, {}
    for key in pairs(counts or {}) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do out[#out + 1] = key .. "=" .. counts[key] end
    return table.concat(out, " | ")
end

function MissionTextAudit.check(rules, pilot)
    local descriptions = {}
    local matches = Resource.Descriptor.typed("dësc"):matchingResources()
    for index = 1, matches.count do
        local id = matches:at(index).id
        descriptions[id] = rules.text(id)
    end
    -- Model a ship in space after leaving Earth. The audit uses the same context in both modes.
    local departure = assert(rules.galaxy.objects[128], "Missing Earth for the mission text audit")
    local report = MissionTextAudit.run(rules, descriptions, { tracker = {}, days = pilot.days, created = pilot.created,
        name = pilot.name, shipName = pilot.shipName, lastPortId = departure.id })
    local referenced = 0
    for _ in pairs(report.referenced) do referenced = referenced + 1 end
    print(("MISSION_TEXT_AUDIT records=%d range=%d referenced=%d renders=%d unreferenced=%d missing=%d unexpanded=%d")
        :format(#rules.ids, report.rangeCount, referenced, report.renders, #report.unreferenced, #report.missing, #report.unexpanded))
    print("MISSION_TEXT_UNIQUE " .. countsText(report.totals))
    for _, field in ipairs({ "name", "description", unpack(MissionRules.textFields) }) do
        print("MISSION_TEXT_FIELD " .. field .. " " .. countsText(report.byField[field]))
    end
    print("MISSION_TEXT_FALLBACKS " .. countsText(report.fallbacks))
    print("MISSION_TEXT_STELLAR_FALLBACKS " .. #report.stellarFallbacks)
    for _, occurrence in ipairs(report.stellarFallbacks) do print("MISSION_TEXT_STELLAR_FALLBACK " .. occurrence) end
    for _, occurrence in ipairs(report.noTravelStellarName) do
        local stellar = occurrence.stellar
        print(("MISSION_TEXT_STELLAR_RULE noTravelStellarName mission=%d field=%s desc=%s tag=%s action=%s%s")
            :format(occurrence.mission, occurrence.field, occurrence.desc or "none", occurrence.tag, occurrence.choice,
                stellar and (" stellar=%d name=%s"):format(stellar.id, stellar.name) or ""))
    end
    print("MISSION_TEXT_UNREFERENCED " .. table.concat(report.unreferenced, " "))
    print("MISSION_TEXT_UNREFERENCED_TAGGED " .. table.concat(report.taggedUnreferenced, " "))
    for _, issue in ipairs(report.missing) do print("MISSION_TEXT_MISSING " .. issue) end
    for _, issue in ipairs(report.unexpanded) do print("MISSION_TEXT_UNEXPANDED " .. issue) end
    assert(#report.missing == 0 and #report.unexpanded == 0, "Mission text audit found missing text or unresolved tags")
    assert(#report.stellarFallbacks == 0, "Mission text audit found a stellar fallback")
    local use = report.noTravelStellarName[1]
    local fixed = OriginalBehaviour.isFixed("noTravelStellarName")
    assert(#report.noTravelStellarName == 1 and use.mission == 172 and use.desc == 7004
        and use.field == "LoadCargText" and use.tag == "DST")
    assert(use.choice == (fixed and "stellar" or "deleted") and use.stellar == (fixed and departure or nil))
    local prefix = "As you leave " .. (fixed and departure.name or "") .. " starport"
    for _, sample in ipairs(report.longest) do
        if sample.offer.id == use.mission and sample.id == use.desc then
            assert(sample.text:sub(1, #prefix) == prefix, "Mission 172's pickup text names the wrong stellar")
            print("MISSION_TEXT_STELLAR_SAMPLE " .. prefix)
        end
    end
    print("MISSION_TEXT_AUDIT_OK")
    local top, seen = {}, {}
    for _, sample in ipairs(report.longest) do
        if not seen[sample.id] then
            seen[sample.id] = true
            top[#top + 1] = sample
            if #top == 5 then break end
        end
    end
    return top
end
