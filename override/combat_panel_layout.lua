-- Coordinates on the native 144 x 480 PICT 128 from Override Titles.
-- All coordinates are panel-local pixels, with origin at the picture's upper-left.
CombatPanelLayout = {
    picture = 128, width = 144, height = 480, top = 0,
    -- PICT 128's top recess. CODE 1 +0x272EE/+0x27300 gives its copy rectangle.
    -- The original's radar rectangle, centre and scale (PowerPC 0x100554AC), in this canvas: about 2,100 px each way.
    radar = { x = 4, y = 3, width = 135, height = 135, centerX = 67, centerY = 68,
        left = 1, top = 1, right = 133, bottom = 134, scale = 32,
        -- WP6.34: which colour the arrow and a selected ship's blink take. The original's grey is 0xC000.
        kinds = { arrow = "ship", selected = "player" } },
    -- WP6.33: the static fills the original's radar rectangle (PowerPC 0x100554AC).
    static = { x = 5, y = 4, width = 133, height = 134 },
    -- WP6.38: the rest is where the original puts it. reverse-engineering/findings/side-panel.md has the addresses.
    shield = { x = 59, y = 154, width = 75, height = 6 },
    fuel = { x = 59, y = 170, width = 75, height = 6 },
    -- Without shields, PICT 160 covers the two bars' labels: "Armor:" and "Fuel:". ppat 200 fills the armor bar.
    label = { x = 5, y = 147, width = 53, height = 35, picture = 160, pattern = 200 },
    -- The wells' text is redrawn a well at a time. Baselines, and the lines' left edges, are the panel's own pixels.
    wells = {
        nav = { x = 5, y = 192, width = 133, height = 35, title = 204, name = 222, off = 214 },
        secondary = { x = 6, y = 237, width = 132, height = 17, name = 249 },
        target = { x = 5, y = 263, width = 134, height = 115, name = 279, none = 310, status = 372, left = 10, right = 92 },
        cargo = { x = 6, y = 387, width = 133, height = 88, left = 9, tons = 41, first = 399, row = 14, right = 73, inset = 83,
            free = 399, freeTons = 106, special = 417, specialName = 433, credits = 453, creditsValue = 469 },
    },
    -- The Graphics blueprints are 128 x 64.
    targetPicture = { x = 8, y = 288, width = 128, height = 64 },
    -- The original's own typeface, FOND 2020 at 14: sfnt 9295 in EV Override.rsrc, which panel_font.py copies out when
    -- the game is put together. Arimo draws names with letters that it lacks, and everything if it is missing.
    font = { name = "Sillycon", pixels = 14, lineHeight = 14 },
    spare = { name = "Arimo", points = 9, lineHeight = 14 },
    -- WP6.38: the original's three greens (PowerPC 0x10052A3C): values, then labels and bars, then fuel short of a jump.
    colors = { text = { 0, 255, 0 }, dim = { 0, 153, 0 }, rest = { 0, 102, 0 },
    -- The radar's, as the original sets them: its own greens and greys, and QuickDraw's red, blue, cyan and yellow.
        player = { 0, 255, 0 }, ship = { 0, 153, 0 }, escort = { 0, 255, 0 }, playerIff = { 2, 171, 234 },
        hostile = { 221, 8, 6 }, neutral = { 0, 0, 212 }, disabled = { 64, 64, 64 },
        stellar = { 252, 243, 5 }, restricted = { 255, 102, 0 }, dominated = { 0, 128, 17 }, closed = { 128, 128, 128 },
        selectedIff = { 192, 192, 192 }, margin = { 0, 0, 0 } },
    -- With HD pictures on, hd_pack.py's darker panel replaces PICT 128, and these replace the greens above. They are
    -- the HD target drawings' own colours. The radar's IFF colours stay as they are.
    hdColors = { text = { 146, 255, 172 }, dim = { 60, 158, 87 }, rest = { 38, 102, 56 }, pattern = { 88, 242, 128 },
        player = { 146, 255, 172 }, ship = { 101, 179, 120 },
        escort = { 88, 242, 128 } },
}
