-- WP6.34: shows the arrival, buoy, take-off and tip messages in the status line. Rules: FlightMessageRules.
-- The live checks that read the status line run without them (EVO_HAZARDS=off).
FlightMessages = {}
FlightMessages.__index = FlightMessages

local function single(id)
    local descriptor = Resource.Descriptor.typedIdentified("STR ", id)
    local reader = descriptor:valid() and Resource.Reader(descriptor)
    return reader and reader.isValid and reader:readPStr() or nil
end

local function listed(id, index)
    local descriptor = Resource.Descriptor.typedIdentified("STR#", id)
    local reader = descriptor:valid() and Resource.Reader(descriptor)
    if not reader or not reader.isValid or index > reader:readShort() then return end
    for _ = 2, index do reader:readPStr() end
    return reader:readPStr()
end

-- options: comms, pilot, random(n) from 0.
function FlightMessages.new(options)
    local enabled = os.getenv("EVO_HAZARDS") ~= "off"
    return setmetatable({ options = options, enabled = enabled,
        tips = enabled and FlightMessageRules.isNew(options.pilot) and FlightMessageRules.start or FlightMessageRules.done }, FlightMessages)
end

function FlightMessages:show(text, frames, cue)
    if self.enabled then self.options.comms:showNotice(text, frames, cue) end
end

function FlightMessages:date()
    return PilotCalendar.format(self.options.pilot.created, self.options.pilot.days)
end

function FlightMessages:arrived(system)
    self.tips = FlightMessageRules.done
    local buoy = FlightMessageRules.buoy(system.fields.Message, single, listed)
    if buoy then return self:show(buoy, FlightMessageRules.buoyFrames) end
    self:show(FlightMessageRules.arrival(system.name, self:date(), next(system.navDefaults) ~= nil,
        self.options.random), FlightMessageRules.messageFrames)
end

function FlightMessages:launched(object)
    if self.tips < 3 then self.tips = FlightMessageRules.launched; return end
    self:show(FlightMessageRules.departure(object.name, self:date(), self.options.random),
        FlightMessageRules.messageFrames)
end

-- The jump key was pressed: started, or the reason why not (FlightMessageRules.jumpRefusal).
function FlightMessages:jump(started, reason)
    if started then self.tips = FlightMessageRules.done; return end
    local text, frames = FlightMessageRules.jumpRefusal(self.tips, reason)
    if text then self:show(text, frames, "refuse") end
end

function FlightMessages:step(frame, system, motion)
    if self.tips >= 2 or frame % FlightMessageRules.period ~= 0 then return end
    local first, text = system.navDefaults[1]
    self.tips, text = FlightMessageRules.tip(self.tips,
        first and { name = first.name, station = math.floor((first.fields.Flags or 0) / 0x10) % 2 == 1 },
        motion.x * motion.x + motion.y * motion.y,
        { land = Preferences.keyName("land"), map = Preferences.keyName("map"), jump = Preferences.keyName("jump") })
    if text then self:show(text, FlightMessageRules.tipFrames, "open") end
end
