-- The parser is independent of Kestrel and the pilot.
ConsoleCommands = {}

local usage = {
    bits = "bits", bit = "bit N", set = "set N [N ...]", clear = "clear N [N ...]",
    mission = "mission ID", offer = "offer ID", active = "active", complete = "complete ID",
    fail = "fail ID", abort = "abort ID", go = 'go SYSTEM [STELLAR] (quote names with spaces)',
    credits = "credits N", log = "log on|off", forklift = "forklift", help = "help",
    -- WP5.3b cheats: session only, never saved.
    god = "god on|off", shields = "shields on|off", armor = "armor on|off", outfits = "outfits on|off",
    ships = "ships on|off", cargo = "cargo on|off", mass = "mass on|off",
}
ConsoleCommands.help = usage

local function integer(word, maximum)
    if not word or not word:match("^%d+$") then return nil end
    local value = tonumber(word)
    if value <= maximum then return value end
end

function ConsoleCommands.parse(line)
    local tokens = {}
    while true do
        line = line:match("^%s*(.*)$")
        if line == "" then break end
        local word, rest
        if line:sub(1, 1) == '"' then
            word, rest = line:match('^"([^"]+)"(.*)$')
            if not word or rest ~= "" and not rest:match("^%s") then return nil, "Invalid quoted argument" end
        else
            word, rest = line:match('^([^%s"]+)(.*)$')
            if not word or rest:sub(1, 1) == '"' then return nil, "Invalid quoted argument" end
        end
        tokens[#tokens + 1], line = word, rest
    end
    local command = (table.remove(tokens, 1) or ""):lower()
    local args = { action = command }
    local function invalid() return nil, "Usage: " .. usage[command] end
    if not usage[command] then return nil, command == "" and "Enter a command" or "Unknown command: " .. command end
    if command == "go" then
        if #tokens < 1 or #tokens > 2 then return invalid() end
        args.system, args.stellar = tokens[1], tokens[2]
    elseif command == "log" or command == "god" or command == "shields" or command == "armor"
        or command == "outfits" or command == "ships" or command == "cargo" or command == "mass" then
        if #tokens ~= 1 or tokens[1] ~= "on" and tokens[1] ~= "off" then return invalid() end
        args.enabled = tokens[1] == "on"
    elseif command == "bits" or command == "active" or command == "help" or command == "forklift" then
        if #tokens ~= 0 then return invalid() end
    elseif command == "set" or command == "clear" or command == "bit" then
        if #tokens == 0 or command == "bit" and #tokens ~= 1 then return invalid() end
        args.bits = {}
        for index, token in ipairs(tokens) do
            local value = integer(token, 511)
            if not value then return nil, "Bit must be an integer from 0 to 511: " .. token end
            args.bits[index] = value
        end
    else
        local maximum = command == "credits" and 2147483647 or 32767
        if #tokens ~= 1 then return invalid() end
        args.value = integer(tokens[1], maximum)
        if not args.value then return invalid() end
    end
    return args
end
