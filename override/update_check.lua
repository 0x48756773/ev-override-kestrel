-- Check for Updates, a port addition: a button on the Main Screen (or U) that asks GitHub for the newest version of the
-- game. Nothing is sent unless the player asks, and nothing is downloaded: the player gets the web page.
-- The engine's part is Kestrel.startUpdateCheck, updateCheckState, updateCheckReply and openDownloadPage.
UpdateCheck = { address = "github.com/0x48756773/ev-override-kestrel/releases" }

-- "v1.0.0-beta.3" as numbers that compare in order, or nil. A final version comes after its betas.
function UpdateCheck.parse(text)
    local major, minor, patch, rest = tostring(text):match("^v?(%d+)%.(%d+)%.(%d+)(.*)$")
    if not major then return nil end
    local beta = rest == "" and math.huge or tonumber(rest:match("^%-beta%.(%d+)$"))
    if not beta then return nil end
    return { tonumber(major), tonumber(minor), tonumber(patch), beta }
end

-- Whether version a comes after version b.
function UpdateCheck.after(a, b)
    for i = 1, 4 do
        if a[i] ~= b[i] then return a[i] > b[i] end
    end
    return false
end

-- The newest version in GitHub's list of releases, as "1.0.0-beta.3", or nil. Quotes in a release's own text are
-- escaped in JSON, so they can't look like a tag.
function UpdateCheck.newest(reply)
    local best, name
    for tag in reply:gmatch('"tag_name"%s*:%s*"([^"\\]*)"') do
        local version = UpdateCheck.parse(tag)
        if version and (not best or UpdateCheck.after(version, best)) then best, name = version, tag:gsub("^v", "") end
    end
    return name
end

-- What to tell the player: { text lines }, and whether there is something to download. state: as updateCheckState.
function UpdateCheck.result(current, state, reply)
    if state == 0 or state == 1 then return { "Checking for updates..." }, false end
    local newest = state == 2 and UpdateCheck.newest(reply) or nil
    if not newest then
        return { "The game could not check for updates.", "Check your internet connection, or look at",
                 UpdateCheck.address }, true
    end
    if UpdateCheck.after(UpdateCheck.parse(newest), assert(UpdateCheck.parse(current), "Bad game version")) then
        return { "Version " .. newest .. " is available.", "You have version " .. current .. "." }, true
    end
    return { "You have the latest version, " .. current .. "." }, false
end

-- engine: the four functions, from Kestrel or a check.
function UpdateCheck.available(engine) return engine.startUpdateCheck ~= nil end

-- The dialog for these lines. view.action becomes "close" or "download".
function UpdateCheck.dialog(width, height, lines, download)
    local w, h = 400, 130
    local panel, font = Canvas(Size(w, h)), ClassicDialog.font(13)
    panel.penColor = Color(0, 0, 0, 255)
    panel:fillRect(Rect(0, 0, w, h))
    panel.penColor = Color(136, 136, 136, 255)
    panel:fillRect(Rect(1, 1, w - 2, h - 2))
    panel.font = font
    panel.penColor = Color(0, 0, 0, 255)
    for i, line in ipairs(lines) do
        panel:layoutText(line)
        panel:drawText(Point(16, 14 + (i - 1) * 20))
    end
    panel:rebuildEntityTexture()
    local view = { kind = "updates", lines = lines, download = download }
    view.x, view.y = math.floor((width - w) / 2), math.floor((height - h) / 2)
    view.layer = ClassicDialog.position(SceneEntity(panel), view.x, view.y)
    view.buttons = { close = ClassicDialog.textButton(view.layer, { x = w - 96, y = h - 38, width = 80, height = 24 }, "Close", font,
        function() view.action = "close" end) }
    if download then
        view.buttons.download = ClassicDialog.textButton(view.layer, { x = 16, y = h - 38, width = 190, height = 24 },
            "Open Download Page", font, function() view.action = "download" end)
    end
    function view.key(event)
        if event:hasType(Event.Type.KeyDown) and (event.key == Key.Escape or event.key == Key.Enter) then view.action = "close" end
    end
    return view
end
