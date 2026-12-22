PilotCalendar = {
    names = { "January", "February", "March", "April", "May", "June", "July", "August",
              "September", "October", "November", "December", "st", "nd", "rd", "th" },
}

function PilotCalendar.load()
    local resource = Resource.Reader(Resource.Descriptor.typedIdentified("STR#", 137))
    assert(resource.isValid and resource:readShort() == 16, "Invalid date STR# 137")
    for index = 1, 16 do PilotCalendar.names[index] = resource:readPStr() end
end

function PilotCalendar.daysInMonth(year, month)
    local days = ({ 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 })[month]
    if month == 2 and year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0) then return 29 end
    return days
end

function PilotCalendar.parse(date)
    if type(date) ~= "string" then return end
    local year, month, day = date:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    year, month, day = tonumber(year), tonumber(month), tonumber(day)
    if year and year >= 1 and month >= 1 and month <= 12 and day >= 1
       and day <= PilotCalendar.daysInMonth(year, month) then
        return year, month, day
    end
end

local function daysBeforeYear(year)
    local complete = year - 1
    return complete * 365 + math.floor(complete / 4) - math.floor(complete / 100) + math.floor(complete / 400)
end

-- Absolute elapsed days are used by both the current date and saved mission deadlines.
function PilotCalendar.add(created, elapsed)
    local year, month, day = PilotCalendar.parse(created)
    if not year then return end
    local ordinal = daysBeforeYear(year) + day - 1 + elapsed
    for index = 1, month - 1 do ordinal = ordinal + PilotCalendar.daysInMonth(year, index) end

    -- A Gregorian cycle has 400 years. Within it, a 365-day estimate misses by at most one year.
    local firstYear = math.floor(ordinal / 146097) * 400 + 1
    year = firstYear + math.min(399, math.floor((ordinal % 146097) / 365))
    if daysBeforeYear(year) > ordinal then year = year - 1 end
    local remaining = ordinal - daysBeforeYear(year)
    month = 1
    while remaining >= PilotCalendar.daysInMonth(year, month) do
        remaining = remaining - PilotCalendar.daysInMonth(year, month)
        month = month + 1
    end
    return year, month, remaining + 1
end

function PilotCalendar.suffix(day)
    local last = day % 10
    if day >= 11 and day <= 13 or last < 1 or last > 3 then return PilotCalendar.names[16] end
    return PilotCalendar.names[12 + last]
end

function PilotCalendar.format(created, elapsed)
    local year, month, day = PilotCalendar.add(created, elapsed)
    if year then return string.format("%s %d%s, %d", PilotCalendar.names[month], day, PilotCalendar.suffix(day), year) end
end

function PilotCalendar.current(pilot)
    return PilotCalendar.format(pilot.created, pilot.days) or "Date unknown"
end

function PilotCalendar.deadline(pilot, day)
    return PilotCalendar.format(pilot and pilot.created, day) or ("voyage day " .. day)
end
