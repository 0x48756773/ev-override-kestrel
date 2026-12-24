-- WP6.25: the crash log, port half. The engine (diagnostics/crash_log in the Kestrel patch) writes the log when
-- the program crashes; these rules make what goes in it, and find a log left by the last run so the game can say
-- where it is. They use no engine objects and are tested by test_crash_report.lua.
--
-- No personal data: the log names no pilot and no user folder. The pilot's name and the user's home folder are
-- replaced wherever they appear in the messages, the error or the traceback.
CrashReport = {
    -- The port's version, shown in every log and compared by Check for Updates (update_check.lua), so it must look like
    -- "1.0.0-beta.4" or "1.0.0". It is the version being worked on: raise it as soon as a release is out.
    portVersion = "1.0.0-beta.4",
    -- How many recent messages go in the log, newest last.
    messageLimit = 40,
    prefix = "crash-",
}

-- The header line: the port, its version, and the behaviour setting.
function CrashReport.header(mode, platform)
    return ("EV Override port %s | %s | %s"):format(CrashReport.portVersion,
        mode == "fixed" and "Bugs fixed" or "Original behaviour", platform or "unknown platform")
end

local function escapePattern(text)
    return (text:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- private: { home = "C:\\Users\\name", names = { "Pilot Name", ... } }. Longer names first, so a name that
-- contains another is replaced whole.
function CrashReport.scrub(text, private)
    if type(text) ~= "string" then return "" end
    private = private or {}
    local home = private.home
    if type(home) == "string" and #home > 3 then
        for _, form in ipairs({ home, (home:gsub("\\", "/")), (home:gsub("/", "\\")) }) do
            text = text:gsub(escapePattern(form), "~")
        end
    end
    local names = {}
    for _, name in ipairs(private.names or {}) do
        if type(name) == "string" and #name >= 2 then names[#names + 1] = name end
    end
    table.sort(names, function(a, b) return #a > #b end)
    for _, name in ipairs(names) do text = text:gsub(escapePattern(name), "<pilot>") end
    return text
end

-- The note: the newest messages from a MessageLog's entries (oldest first), one per line, with their time.
function CrashReport.note(entries, private, limit)
    limit = limit or CrashReport.messageLimit
    local lines = {}
    for index = math.max(1, #entries - limit + 1), #entries do
        local entry = entries[index]
        local stamp = entry.stamp and os.date("!%H:%M:%S", entry.stamp) or "--:--:--"
        local kind = entry.kind == "caption" and " (voice)" or ""
        lines[#lines + 1] = ("%s%s %s"):format(stamp, kind, (entry.text or ""):gsub("\n", " / "))
    end
    if #lines == 0 then return "(none)\n" end
    return CrashReport.scrub(table.concat(lines, "\n"), private) .. "\n"
end

-- A log file's name to its sortable stamp: "crash-20261221-134000-1234.txt" -> "20261221-134000".
function CrashReport.stamp(name)
    return type(name) == "string" and name:match("^" .. escapePattern(CrashReport.prefix) .. "(%d%d%d%d%d%d%d%d%-%d%d%d%d%d%d)%-%d+%.txt$")
end

-- The newest log among names newer than seen (the stamp of the last one the player was told about), or nil.
function CrashReport.newest(names, seen)
    local best, bestStamp
    for _, name in ipairs(names) do
        local stamp = CrashReport.stamp(name)
        if stamp and (not seen or stamp > seen) and (not bestStamp or stamp > bestStamp
            or stamp == bestStamp and name > best) then
            best, bestStamp = name, stamp
        end
    end
    return best, bestStamp
end

-- The message the game shows on the next start.
function CrashReport.notice(path)
    return ("The game closed because of an error last time. A crash log was saved to %s. "
        .. "It names no pilot and no user folder, so you can send it with a bug report."):format(path)
end

-- Wraps a callback so a Lua error records its traceback before the error goes on as before. record(traceback)
-- is called once per error. The error is raised again unchanged, so play stops exactly as it did without this.
function CrashReport.guard(fn, record)
    if type(fn) ~= "function" then return fn end
    local function handler(problem)
        local trace = debug.traceback(tostring(problem), 2)
        local ok = pcall(record, trace)
        return { problem = problem, recorded = ok }
    end
    return function(...)
        local result = { xpcall(fn, handler, ...) }
        if result[1] then return unpack(result, 2, table.maxn(result)) end
        error(result[2].problem, 0)
    end
end
