-- Spawn plans contain decoded resource records, with no flight or engine state.
SpawnRules = { fleetChance = 5, personChance = 5 }
SpawnRules.__index = SpawnRules

local function sortedIds(records)
    local ids = {}
    for id in pairs(records) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

function SpawnRules.new(data)
    return setmetatable({ data = data, fleetIds = sortedIds(data.fleets), personIds = sortedIds(data.persons) }, SpawnRules)
end

-- Port PRNG. All decisions below take a random(n) callback so it can be replaced.
function SpawnRules.seededRandom(seed)
    seed = math.floor(seed) % 2147483646 + 1
    return function(n)
        seed = seed * 48271 % 2147483647
        return math.floor((seed - 1) * n / 2147483646) + 1
    end
end

-- The Bible gives ±50% but no distribution. Use a discrete uniform distribution
-- over the integer counts in that range. It has mean AvgShips, even for odd values.
function SpawnRules.shipCount(average, random)
    local spread = math.floor(average / 2)
    return spread == 0 and average or average - spread + random(2 * spread + 1) - 1
end

-- A LinkSyst government selector is relative to the named government's ally/enemy.
function SpawnRules.selectorGovernment(selector)
    if selector == 9999 then return -1, 10000 end
    for base = 10000, 25000, 5000 do
        if selector >= base and selector <= base + 127 then return selector - base + 128, base end
    end
end

function SpawnRules:matches(selector, system)
    if selector == -1 then return true end
    if selector >= 128 and selector <= 1127 then return selector == system.id end
    local id, base = SpawnRules.selectorGovernment(selector)
    local owner = system.fields.Govt
    if base == 10000 then return owner == id end
    local govt = self.data.governments[id]
    if not govt then return false end
    if base == 15000 then return govt.fields.Ally >= 128 and owner == govt.fields.Ally end
    if base == 20000 then return owner ~= id end
    return govt.fields.Enemy >= 128 and owner == govt.fields.Enemy
end

local function addWeighted(list, value, weight)
    if weight > 0 and value then
        list.total = list.total + weight
        list[#list + 1] = { value = value, weight = weight }
    end
end

local function choose(list, random)
    if list.total == 0 then return end
    local roll = random(list.total)
    for _, option in ipairs(list) do
        roll = roll - option.weight
        if roll <= 0 then return option.value end
    end
    error("Spawn random(n) returned a result outside 1..n")
end

local function ship(class, source, govt, ai)
    local fields = class.fields
    return { class = class, shipId = class.id, source = source, govt = govt, aiType = ai == 0 and fields.InherentAI or ai,
             shields = fields.Shield, maxShields = fields.Shield, armor = fields.Armor, maxArmor = fields.Armor }
end

local function personShip(person, class)
    local f = person.fields
    local result = ship(class, "person", f.Govt, f.AIType)
    result.person = person -- Includes weapons, aggression, cowardice, credits, quotes, flags and LinkMission.
    result.shields = math.floor(result.shields * f.ShieldMod / 100)
    result.maxShields = result.shields
    return result
end

function SpawnRules:dudeOptions(dude, system, state, force)
    local list, fields = { total = 0 }, dude.fields
    for i, id in ipairs(fields.ShipTypes) do
        if force or state:allows(fields.MissionBit[i], -1) then
            local option
            if id > 0 and self.data.ships[id] then
                option = { class = self.data.ships[id] }
            elseif id < -1 then
                local fleet = self.data.fleets[-id]
                -- Explicit fleet references bypass the fleet's MissionBit.
                if fleet and (force or self:matches(fleet.fields.LinkSyst, system)) then option = { fleet = fleet } end
            end
            addWeighted(list, option, fields["% Prob"][i])
        end
    end
    return list
end

-- Build candidate pools once at entry. Filtering first leaves valid weights relative
-- to one another, including in the two stock systems whose weights sum to 90.
function SpawnRules:prepare(system, state, killed)
    killed = killed or {}
    local f = system.fields
    local profile = { system = system, state = state, killed = killed, traffic = { total = 0 },
                      fleets = {}, persons = {}, always = {}, average = f.AvgShips }
    for i, id in ipairs(f.DudeTypes) do
        local option
        local dude = self.data.dudes[id]
        if dude then
            local ships = self:dudeOptions(dude, system, state)
            if ships.total > 0 then option = { dude = dude, ships = ships } end
        elseif id < -1 then
            local fleet = self.data.fleets[-id]
            if fleet and self:matches(fleet.fields.LinkSyst, system) then option = { fleet = fleet } end
        end
        addWeighted(profile.traffic, option, f["% Prob"][i])
    end
    for _, id in ipairs(self.fleetIds) do
        local fleet = self.data.fleets[id]
        if self:matches(fleet.fields.LinkSyst, system) and state:allows(fleet.fields.MissionBit, -1) then
            profile.fleets[#profile.fleets + 1] = fleet
        end
    end
    local always = {}
    for _, id in ipairs(f.AlwaysPers or {}) do always[id] = true end
    for _, id in ipairs(self.personIds) do
        local person = self.data.persons[id]
        local gate = person.fields.MissionBit
        if not killed[id] and (gate == -1 or gate >= 0 and gate <= 511 and state:isSet(gate)) then
            if always[id] then
                profile.always[#profile.always + 1] = person
            elseif self:matches(person.fields.LinkSyst, system) then
                profile.persons[#profile.persons + 1] = person
            end
        end
    end
    return profile
end

function SpawnRules:fleetGroup(fleet, random, dude)
    local f = fleet.fields
    local fleetFields = dude and dude.fields
    local group = {}
    local function member(id, flagship)
        local class = assert(self.data.ships[id], "Missing fleet ship class " .. id)
        local result = ship(class, "fleet", f.Govt, fleetFields and fleetFields.AIType or class.fields.InherentAI)
        result.fleet, result.flagship, result.dude = fleet, flagship, dude
        result.booty, result.infoTypes = fleetFields and fleetFields.Booty, fleetFields and fleetFields.InfoTypes
        group[#group + 1] = result
    end
    member(f.LeadShipType, true)
    for i, id in ipairs(f.EscortType) do
        local low, high = f.Min[i], f.Max[i]
        local count = low == high and low or low + random(high - low + 1) - 1
        for _ = 1, count do member(id, false) end
    end
    return group
end

function SpawnRules:dudeGroup(dude, options, random)
    local option = choose(options, random)
    if not option then return end
    if option.fleet then return self:fleetGroup(option.fleet, random, dude) end
    local f = dude.fields
    local result = ship(option.class, "dude", f.Govt, f.AIType)
    result.dude, result.booty, result.infoTypes = dude, f.Booty, f.InfoTypes
    return { result }
end

local function roll(pool, chance, random)
    if #pool > 0 and random(100) <= chance then return pool[random(#pool)] end
end

-- Groups are the appearance unit so that a flagship and its escorts arrive together.
-- A forced group is additive. It bypasses placement and bit gates and replaces
-- any naturally chosen duplicate personality. It still respects the killed record.
function SpawnRules:plan(profile, random, force)
    local groups = {}
    local function addPerson(person, debugSpawn)
        if not person or profile.killed[person.id] then return end
        if not debugSpawn and force and force.kind == "person" and force.id == person.id then return end
        groups[#groups + 1] = { personShip(person, assert(self.data.ships[person.fields.ShipType])) }
    end
    for _ = 1, SpawnRules.shipCount(profile.average, random) do
        local option = choose(profile.traffic, random)
        if option then
            groups[#groups + 1] = option.dude and self:dudeGroup(option.dude, option.ships, random)
                or self:fleetGroup(option.fleet, random)
        end
    end
    if profile.average > 0 then
        local fleet = roll(profile.fleets, SpawnRules.fleetChance, random)
        if fleet then groups[#groups + 1] = self:fleetGroup(fleet, random) end
        addPerson(roll(profile.persons, SpawnRules.personChance, random))
    end
    for _, person in ipairs(profile.always) do addPerson(person) end
    if force then
        local id = force.id
        if force.kind == "dude" then
            local dude = assert(self.data.dudes[id], "Unknown debug dude #" .. id)
            local group = assert(self:dudeGroup(dude, self:dudeOptions(dude, profile.system, profile.state, true), random),
                "Debug dude has no valid ships")
            group.forced = true
            groups[#groups + 1] = group
        elseif force.kind == "fleet" then
            local group = self:fleetGroup(assert(self.data.fleets[id], "Unknown debug fleet #" .. id), random)
            group.forced = true
            groups[#groups + 1] = group
        else
            local person = assert(self.data.persons[id], "Unknown debug person #" .. id)
            addPerson(person, true)
            if not profile.killed[id] then groups[#groups].forced = true end
        end
    end
    return groups
end
