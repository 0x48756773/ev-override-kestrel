-- Provisional coordinates for the native 144 x 480 PICT 128 from Override Titles.
-- All coordinates are panel-local pixels, with origin at the picture's upper-left.
CombatPanelLayout = {
    picture = 128, width = 144, height = 480, top = 0,
    -- PICT 128's top recess. CODE 1 +0x272EE/+0x27300 gives its copy rectangle.
    -- The 1,200 px half-range and the blip sizes are port choices.
    radar = { x = 4, y = 3, width = 135, height = 135, centerX = 67, centerY = 67,
        radiusX = 64, radiusY = 64, range = 1200, dot = 2, largeDot = 3 },
    -- Interior of the baked bar outlines, also at CODE 1 +0x281F4 and +0x285B0.
    shield = { x = 59, y = 154, width = 75, height = 6 },
    fuel = { x = 59, y = 170, width = 75, height = 6 },
    armorLabel = { x = 8, y = 148, width = 47, height = 16, textX = 1, textY = 0 },
    -- Box ordering from the art and CODE 1 +0x27E34, +0x294C6, +0x2890E and +0x29716.
    -- Text baselines and insets are provisional, including the port's navigation prompts.
    text = {
        destination = { x = 8, y = 187, width = 128 }, warp = { x = 8, y = 198, width = 128 },
        stellar = { x = 8, y = 209, width = 128 }, secondary = { x = 8, y = 231, width = 128, compact = true },
        target = { x = 8, y = 260, width = 128 }, targetStatus = { x = 8, y = 344, width = 128 },
        government = { x = 8, y = 356, width = 128 },
        hold = { x = 8, y = 381, width = 128 }, cargo = { x = 8, y = 392, width = 128, compact = true },
        cargoSecond = { x = 8, y = 403, width = 128, compact = true },
        cargoMore = { x = 8, y = 414, width = 128, compact = true },
        credits = { x = 8, y = 425, width = 128 }, date = { x = 8, y = 436, width = 128 },
        speed = { x = 8, y = 447, width = 128 }, landing = { x = 8, y = 458, width = 128 },
        fallback = { x = 16, y = 307, width = 112, color = "dim" },
    },
    -- The Graphics blueprints are 128 x 64. Strange Asteroid uses a text fallback.
    targetPicture = { x = 8, y = 282, width = 128, height = 64 },
    -- Arial 10 is a port choice for fitting stock and plug-in names. The original
    -- uses font 2020 at 14 pt. The green palette is sampled from or matched to the art.
    font = { name = "Arimo", points = 10, compactPoints = 9, rowHeight = 18 },
    colors = { text = { 110, 236, 93 }, dim = { 90, 168, 82 }, background = { 3, 35, 3 },
        shield = { 34, 229, 24 }, armor = { 231, 157, 39 }, fuel = { 36, 226, 29 },
        player = { 104, 255, 87 }, stellar = { 224, 201, 102 }, ship = { 123, 196, 116 },
        hostile = { 255, 78, 67 }, neutral = { 91, 181, 251 }, escort = { 82, 243, 97 },
        disabled = { 159, 161, 161 }, margin = { 0, 0, 0 } },
    -- With HD pictures on, hd_pack.py's darker panel replaces PICT 128, and these replace the greens above. They are
    -- the HD target drawings' own colours. The warning, neutral and stellar colours stay as they are.
    hdColors = { text = { 146, 255, 172 }, dim = { 60, 158, 87 }, background = { 4, 16, 11 },
        shield = { 88, 242, 128 }, fuel = { 88, 242, 128 }, player = { 146, 255, 172 }, ship = { 101, 179, 120 },
        escort = { 88, 242, 128 } },
}
