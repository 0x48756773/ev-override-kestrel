-- WP6.26 live check (EVO_FONT_CHECK=1): every face the port asks for resolves to the game's own Fonts folder,
-- on any platform, and the Main Screen's pilot lines fit the original's box. Where the system has Arial (Windows),
-- it also reports which of the port's strings Arimo sets at a different width.
FontCheck = {}

FontCheck.faces = {
    { name = "Arimo", file = "arimo-regular.ttf" },
    { name = "Coppet", file = "coppet-regular.ttf" },
    { name = "Nimbus Roman", file = "nimbusroman-regular.ttf" },
    { name = "Cousine", file = "cousine-regular.ttf" },
}

-- Text the port sets in its dialog face, at the point sizes it uses (ClassicDialog.font of 10 to 16 pixels, the
-- combat panel's 9 and 10, the default 16).
FontCheck.samples = {
    "Enter your name, pilot:", "Strict Play", "Cancel", "OK", "Game Speed…", "Bugs fixed corrects known quirks in the original.",
    "Original behaviour", "Bugs fixed", "Flight Scale: Auto (175%)", "No destination", "\\  Select system",
    "No Secondary Weapon", "No Target", "Free hold  20 tons", "Credits  10000", "December 16th, 1177 NC",
    "Speed  0 px/s", "Move closer", "Preferences  F10", "Shield:", "Fuel:", "Commodity Exchange",
    "Outfitters", "Shipyard", "Mission BBS", "Spaceport Bar", "Leave", "Buy", "Sell", "AVAWATeTo Ly.",
}

local function basename(path)
    return (path:gsub("\\", "/"):match("([^/]+)$") or ""):lower()
end

local function width(font, text)
    local canvas = Canvas(Size(1, 1))
    canvas.font = font
    return canvas:layoutText(text).width
end

function FontCheck.run()
    for _, face in ipairs(FontCheck.faces) do
        local path = Font.pathFor(face.name)
        assert(basename(path) == face.file, ("%s resolved to %s, not the bundled %s"):format(face.name, path, face.file))
        assert(path:gsub("\\", "/"):lower():find("/fonts/"), face.name .. " is not from a Fonts folder: " .. path)
    end
    print("FONTS_BUNDLED_OK Arimo, Coppet, Nimbus Roman and Cousine come from the game's Fonts folder")

    -- The pilot box (presentation.md) is drawn in Geneva 9. Coppet at 9 pixels must give Geneva 9's widths, which
    -- come from systemless's OFL Kurrajong 9 data (compatibility/geneva9-advances.bin). The typesetter adds 5 px of
    -- padding to every measured width.
    local box = FontManager.addFont(Font.pixelFont("Coppet", 9))
    local geneva = {
        { "Pilot Name:", 52 }, { "Ship Name:", 50 }, { "Ship Type:", 48 }, { "Legal status in Sol system:", 122 },
        { "Combat Rating:", 68 }, { "Current Date:", 62 }, { "No Pilot File Loaded", 87 },
        { "December 16th, 2176", 99 }, { "!\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~", 507 },
    }
    for _, case in ipairs(geneva) do
        local measured = math.floor(width(box, case[1]) - 5 + 0.5)
        assert(measured == case[2], ("%q is %d px in Coppet 9, %d px in Geneva 9"):format(case[1], measured, case[2]))
    end
    print("FONTS_GENEVA_WIDTHS_OK the pilot box's labels and all 94 printable characters match Geneva 9")

    -- Arial against Arimo, where the system has Arial.
    local arial = Font.pathFor("Arial")
    if basename(arial):find("^arial") then
        local differ, total, worst, worstText = 0, 0, 0, ""
        for _, points in ipairs({ 6, 7, 8, 9, 10, 11, 12 }) do
            local a = FontManager.addFont(Font.namedFont("Arial", points))
            local b = FontManager.addFont(Font.namedFont("Arimo", points))
            for _, text in ipairs(FontCheck.samples) do
                total = total + 1
                local gap = math.floor(width(b, text) - width(a, text) + 0.5)
                if gap ~= 0 then differ = differ + 1 end
                if math.abs(gap) > math.abs(worst) then worst, worstText = gap, ("%s at %d pt"):format(text, points) end
            end
        end
        print(("FONTS_ARIAL_WIDTHS %d of %d samples differ; largest %+d px (%s)"):format(differ, total, worst, worstText))
        -- EVO_FONT_DUMP: write every sample's Arial width, to compare engine builds.
        local dump = os.getenv("EVO_FONT_DUMP")
        if dump and dump ~= "" then
            local file = assert(io.open(dump, "w"))
            for _, points in ipairs({ 6, 7, 8, 9, 10, 11, 12 }) do
                local a = FontManager.addFont(Font.namedFont("Arial", points))
                for _, text in ipairs(FontCheck.samples) do file:write(("%d\t%d\t%s\n"):format(points, width(a, text), text)) end
            end
            file:close()
        end
        assert(differ == 0, "Arimo must set the port's text at Arial's widths")
    else
        print("FONTS_ARIAL_WIDTHS skipped: no system Arial (" .. arial .. ")")
    end
    print("FONT_CHECK_OK")
end
