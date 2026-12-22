-- WP4.7: a section profiler for the flight loop. Loaded only by the profile check. FrameProfile.wrap replaces a
-- method with a timed copy; times come from Renderer.timeSinceLastFrame, a steady clock read live.
FrameProfile = { sections = {}, order = {}, frames = 0 }

local function now() return Renderer.timeSinceLastFrame end
local trace = os.getenv("EVO_PROFILE_SPIKES") == "1"

function FrameProfile.wrap(object, name, label)
    local original = assert(object[name], "No method " .. name .. " to profile")
    local section = { label = label, total = 0, calls = 0 }
    FrameProfile.sections[label] = section
    FrameProfile.order[#FrameProfile.order + 1] = label
    local function finish(started, ...)
        local elapsed = now() - started
        if trace and elapsed >= 0.005 then
            print(("PERF_SLOW frame %d %s %.2f ms"):format(FrameProfile.frames, label, elapsed * 1000))
        end
        -- A frame boundary between the two reads resets the clock; drop that sample.
        if elapsed >= 0 then section.total, section.calls = section.total + elapsed, section.calls + 1 end
        return ...
    end
    object[name] = function(...) return finish(now(), original(...)) end
end

function FrameProfile.reset()
    for _, section in pairs(FrameProfile.sections) do section.total, section.calls = 0, 0 end
    FrameProfile.frames, FrameProfile.frameTime, FrameProfile.worst = 0, 0, 0
end

function FrameProfile.frame()
    local last = Renderer.lastFrameTime
    if trace and last >= 0.032 then
        print(("PERF_SPIKE frame %d %.2f ms"):format(FrameProfile.frames, last * 1000))
    end
    FrameProfile.frames = FrameProfile.frames + 1
    FrameProfile.frameTime = FrameProfile.frameTime + last
    FrameProfile.worst = math.max(FrameProfile.worst, last)
end

-- Lines "PERF_SECTION label  ms/frame  calls/frame", slowest first.
function FrameProfile.report(prefix)
    local frames = math.max(1, FrameProfile.frames)
    local list = {}
    for _, label in ipairs(FrameProfile.order) do list[#list + 1] = FrameProfile.sections[label] end
    table.sort(list, function(a, b) return a.total > b.total end)
    local lines = {}
    for _, s in ipairs(list) do
        lines[#lines + 1] = ("%s %-22s %7.3f ms/frame %6.1f calls/frame"):format(prefix, s.label,
            1000 * s.total / frames, s.calls / frames)
    end
    return lines
end
