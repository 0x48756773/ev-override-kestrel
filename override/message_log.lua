-- WP6.17: the message log and the voice captions (a port addition; the original keeps no history).
-- The rules (the ring buffer, wrapping, scrolling, captions and their setting) use no engine objects and
-- are tested by resource-compatibility/gameplay-data/test_message_log.lua. MessageLog.openView draws the
-- log; main.lua opens it with the L key.
MessageLog = { capacity = 500, keyName = "L" }
MessageLog.__index = MessageLog

-- The session's log: every status-line message goes in, across flights, until the program ends.
function MessageLog.new(capacity)
    return setmetatable({ capacity = capacity or MessageLog.capacity, first = 1, count = 0, items = {}, serial = 0 }, MessageLog)
end

-- kind is "message" (the status line) or "caption" (the text of a voice clip).
function MessageLog:add(text, kind, stamp)
    if type(text) ~= "string" then return false end
    text = text:gsub("\r", "\n"):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return false end
    self.serial = self.serial + 1
    local entry = { text = text, kind = kind or "message", stamp = stamp or os.time(), serial = self.serial }
    if self.count < self.capacity then
        self.items[(self.first + self.count - 1) % self.capacity + 1] = entry
        self.count = self.count + 1
    else
        self.items[self.first] = entry
        self.first = self.first % self.capacity + 1
    end
    return true
end

-- Oldest first.
function MessageLog:entries()
    local list = {}
    for i = 1, self.count do list[i] = self.items[(self.first + i - 2) % self.capacity + 1] end
    return list
end

function MessageLog:clear()
    self.first, self.count, self.items = 1, 0, {}
end

-- Breaks text into lines no wider than maxWidth. measure(string) gives a width. Newlines force a break, a
-- word wider than the line is split by characters.
function MessageLog.wrap(text, maxWidth, measure)
    local lines = {}
    for paragraph in (text .. "\n"):gmatch("([^\n]*)\n") do
        local line = ""
        for word in paragraph:gmatch("%S+") do
            local try = line == "" and word or line .. " " .. word
            if measure(try) <= maxWidth then
                line = try
            else
                if line ~= "" then lines[#lines + 1] = line; line = "" end
                while measure(word) > maxWidth and #word > 1 do
                    local cut = #word - 1
                    while cut > 1 and measure(word:sub(1, cut)) > maxWidth do cut = cut - 1 end
                    lines[#lines + 1] = word:sub(1, cut)
                    word = word:sub(cut + 1)
                end
                line = word
            end
        end
        lines[#lines + 1] = line
    end
    return lines
end

function MessageLog.prefix(entry)
    return os.date("%H:%M:%S", entry.stamp) .. (entry.kind == "caption" and "  [voice] " or "  ")
end

-- The log as display rows, oldest first. Continuation lines of an entry are indented by the prefix's width.
function MessageLog.rows(entries, maxWidth, measure)
    local rows = {}
    for _, entry in ipairs(entries) do
        local prefix = MessageLog.prefix(entry)
        local indent = measure(prefix)
        local lines = MessageLog.wrap(entry.text, math.max(20, maxWidth - indent), measure)
        for i, line in ipairs(lines) do
            rows[#rows + 1] = { text = line, prefix = i == 1 and prefix or nil, indent = indent, kind = entry.kind }
        end
    end
    return rows
end

-- offset counts rows scrolled back from the newest. Returns the clamped offset and the first and last row
-- shown (last < first for an empty list).
function MessageLog.window(total, visible, offset)
    offset = math.max(0, math.min(offset, math.max(0, total - visible)))
    local last = total - offset
    return offset, math.max(1, last - visible + 1), last
end

-- ---- Captions
-- The clips are snd 700 + 10 × cue + n (cue 0 acknowledged, 1 new target, 2 victory, 3 holding). Their text
-- was written by listening to each clip (2026-12-16); a clip with no text here shows no
-- caption. captionText maps a snd id to its text.
MessageLog.captionText = {
    [700] = "Roger.", [701] = "Roger that.", [702] = "Acknowledged.", [703] = "That's affirmative.",
    [710] = "He's mine.", [711] = "Enemy sighted.", [712] = "I'm on him.", [713] = "I got him.",
    [714] = "Weapons hot.", [715] = "Engaging weapons.",
    [720] = "Bandit destroyed.", [721] = "Terminated.", [722] = "Target destroyed.", [723] = "Scratch one.",
    [730] = "Standing by.",
}
MessageLog.captionsOn = false

function MessageLog.caption(id)
    return MessageLog.captionsOn and MessageLog.captionText[id] or nil
end

-- The captions setting is its own small file beside the preferences, so the preferences format is unchanged.
function MessageLog.encodeSetting(on)
    return "EVO-CAPTIONS 1 " .. (on and "1" or "0") .. "\n"
end

function MessageLog.decodeSetting(text)
    local value = type(text) == "string" and text:match("^EVO%-CAPTIONS 1 ([01])\n$")
    if not value then return nil, "Invalid captions file" end
    return value == "1"
end

function MessageLog.loadSetting(path)
    local text = MissionTracker.readSaveText(path)
    MessageLog.captionsOn = text and MessageLog.decodeSetting(text) or false
    return MessageLog.captionsOn
end

function MessageLog.saveSetting(directory, path, on)
    MessageLog.captionsOn = on == true
    directory:createDirectory(true)
    local ok, problem = MissionTracker.writeSaveText(path, MessageLog.encodeSetting(MessageLog.captionsOn))
    if not ok then io.stderr:write("Captions setting not saved. " .. tostring(problem) .. "\n") end
    return ok
end

-- ---- The view

local lineHeight = 15

-- Returns { layer, update(input), width, height }. options: width and height of the flight area, log,
-- onToggleCaptions(). input: close, up, down, pageUp, pageDown, home, end, toggle (all edge-triggered).
function MessageLog.openView(options)
    local view = { log = options.log, offset = 0, dirty = true }
    local margin = 12
    view.width = math.min(options.width - 2 * margin, 700)
    view.height = math.min(options.height - 2 * margin, 440)
    view.visible = math.floor((view.height - 56) / lineHeight)
    local font = ClassicDialog.font(12)
    local canvas = Canvas(Size(view.width, view.height))
    canvas.font = font
    view.canvas = canvas
    view.layer = ClassicDialog.position(SceneEntity(canvas), math.floor((options.width - view.width) / 2),
        math.floor((options.height - view.height) / 2))
    local function measure(text) return canvas:layoutText(text).width end

    function view.draw()
        canvas.penColor = Color(11, 21, 30, 255)
        canvas:fillRect(Rect(0, 0, view.width, view.height))
        canvas.penColor = Color(103, 174, 162, 255)
        canvas:drawRect(Rect(0, 0, view.width - 1, view.height - 1))
        canvas.font = font
        ItemGrid.textAt(canvas, "Message log", 8, 5)
        local hint = "Up/Down PgUp/PgDn scroll   C captions: " .. (MessageLog.captionsOn and "on" or "off")
            .. "   " .. MessageLog.keyName .. " or Esc close"
        ItemGrid.textAt(canvas, hint, view.width - measure(hint) - 8, 5)
        local rows = MessageLog.rows(view.log:entries(), view.width - 16, measure)
        local offset, first, last = MessageLog.window(#rows, view.visible, view.offset)
        view.offset = offset
        if #rows == 0 then
            canvas.penColor = Color(150, 170, 172, 255)
            ItemGrid.textAt(canvas, "No messages yet.", 8, 30)
        end
        for index = first, last do
            local row = rows[index]
            local y = 30 + (index - first) * lineHeight
            canvas.penColor = row.kind == "caption" and Color(153, 234, 145, 255) or Color(235, 242, 243, 255)
            if row.prefix then ItemGrid.textAt(canvas, row.prefix, 8, y) end
            ItemGrid.textAt(canvas, row.text, 8 + row.indent, y)
        end
        if offset > 0 then
            canvas.penColor = Color(150, 170, 172, 255)
            ItemGrid.textAt(canvas, ("%d older rows below; End for the newest"):format(offset), 8, view.height - 20)
        end
        canvas:rebuildEntityTexture()
        view.dirty = false
    end

    -- Returns true when the log should close.
    function view.update(input)
        if input.close then return true end
        local old = view.offset
        if input.up then view.offset = view.offset + 1 end
        if input.down then view.offset = view.offset - 1 end
        if input.pageUp then view.offset = view.offset + view.visible - 1 end
        if input.pageDown then view.offset = view.offset - view.visible + 1 end
        if input.home then view.offset = math.huge end
        if input["end"] then view.offset = 0 end
        if input.toggle then
            options.onToggleCaptions()
            view.dirty = true
        end
        if view.offset ~= old then view.dirty = true end
        if view.dirty then view.draw() end
        return false
    end
    view.draw()
    return view
end

-- The session's log, created when the script loads.
MessageLog.session = MessageLog.new()
