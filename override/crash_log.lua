-- WP6.25: the crash log, the port's glue to the engine's handler (Kestrel.setCrashLog*). The rules are in
-- crash_report.lua. Logs go in a Logs folder beside the saves, like Screenshots (WP6.22).
CrashLog = { private = { names = {} }, seenFile = "last-crash-notice.txt" }

-- Sets the directory, the header and the note. Does nothing on an engine without the crash log.
function CrashLog.start(saves, mode)
    if not Kestrel.setCrashLogDirectory then return false end
    local parent = saves.path:match("^(.*)[/\\][^/\\]+$") or "."
    local directory = Kestrel.Sandbox.DirectoryReference.usingPath(parent):directory("Logs")
    if not Kestrel.setCrashLogDirectory(directory.path) then return false end
    CrashLog.directory = directory
    CrashLog.private.home = os.getenv("USERPROFILE") or os.getenv("HOME")
    Kestrel.setCrashLogHeader(CrashReport.header(mode, Kestrel.platformName))
    -- The session's message log feeds the note as messages arrive.
    local session = MessageLog.session
    session.add = function(self, ...)
        local added = MessageLog.add(self, ...)
        if added then CrashLog.refreshNote() end
        return added
    end
    CrashLog.refreshNote()
    return true
end

function CrashLog.refreshNote()
    if not CrashLog.directory then return end
    Kestrel.setCrashLogNote(CrashReport.note(MessageLog.session:entries(), CrashLog.private))
end

-- The loaded pilot's name is scrubbed from everything the log holds.
function CrashLog.setPilot(name)
    CrashLog.private.names = { name }
    CrashLog.refreshNote()
end

local function record(trace)
    if CrashLog.directory then Kestrel.setCrashLogDetail(CrashReport.scrub(trace, CrashLog.private)) end
end

-- Wraps a scene callback (onKeyEvent, onMouseEvent, update): a Lua error records its traceback for the log,
-- then ends the program as before.
function CrashLog.guard(fn)
    return CrashReport.guard(fn, record)
end

-- The newest log the player hasn't been told about: its path and stamp, or nil.
function CrashLog.unseen()
    local directory = CrashLog.directory
    if not directory or not directory.exists then return nil end
    local names, paths = {}, {}
    local contents = directory:contents(false)
    for index = 1, contents.count do
        local file = contents:at(index)
        if not file.is_directory then names[#names + 1] = file.name; paths[file.name] = file.path end
    end
    local seen
    local handle = io.open(directory:file(CrashLog.seenFile).path, "r")
    if handle then seen = handle:read("*l"); handle:close() end
    local name, stamp = CrashReport.newest(names, seen)
    if not name then return nil end
    return paths[name], stamp
end

-- Records that the player was told about the log with this stamp.
function CrashLog.markSeen(stamp)
    if not CrashLog.directory or not stamp then return end
    local handle = io.open(CrashLog.directory:file(CrashLog.seenFile).path, "w")
    if handle then handle:write(stamp, "\n"); handle:close() end
end

-- For the crash-log check (run.ps1 -CrashLogCheck): EVO_CRASH_CHECK is lua, fault, throw or abort. Called each
-- flight frame; after a few frames it adds a message naming the pilot, then crashes the requested way.
function CrashLog.checkFrame(pilotName)
    local mode = os.getenv("EVO_CRASH_CHECK")
    if not mode then return end
    CrashLog.checkFrames = (CrashLog.checkFrames or 0) + 1
    if CrashLog.checkFrames == 20 then
        print("CRASH_LOG_DIRECTORY " .. tostring(CrashLog.directory and CrashLog.directory.path))
        io.stdout:flush()
        MessageLog.session:add("Crash-log check message for " .. tostring(pilotName), "message")
    elseif CrashLog.checkFrames == 40 then
        io.stdout:flush()
        if mode == "lua" then error("Crash-log check: a Lua error in the flight update") end
        Kestrel.testCrash(mode)
    end
end
