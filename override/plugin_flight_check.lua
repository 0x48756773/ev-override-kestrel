-- WP6.4e live check: a new pilot flies with the plug-ins in EVO_PLUGINS loaded. It flies in the first system, opens the
-- map, lands and launches where it can, then visits up to two neighbouring systems with their traffic.
PluginFlightCheck = {}

function PluginFlightCheck.new(c)
    local step, due, visited, visits, landings, most = 1, nil, {}, 0, 0, 0
    local first = c.system()
    local function wait(seconds, now) step, due = step + 1, now + seconds end
    local function landable()
        for _, object in ipairs(c.system().objects) do
            if c.canLand(object) then return object end
        end
    end
    local steps
    steps = {
        function(now) wait(1.5, now) end,
        function(now) c.openMap(); wait(0.3, now) end,
        function(now) c.closeMap(); wait(0.3, now) end,
        function(now)
            local object = landable()
            if object then c.land(object); landings = landings + 1 end
            wait(0.5, now)
        end,
        function(now) if c.port() then c.launch() end wait(1, now) end,
        function(now)
            assert(not c.port(), "Did not launch")
            visited[c.system().id] = true
            for _, link in ipairs(first.links) do
                if not visited[link.systemId] and visits < 2 then
                    visited[link.systemId], visits = true, visits + 1
                    c.enter(c.galaxy.systems[link.systemId])
                    step, due = 2, now + 1.5
                    return
                end
            end
            wait(0, now)
        end,
        function()
            local words = 0
            for _, name in ipairs(PluginLoader.loaded) do
                local path = PluginLoader.paths[name]
                -- What the loader wrote must be what the game now reads.
                words = words + PluginLoader.change({ path = path, setWord = function(_, code, id, offset, value)
                    local payload = assert(ClassicRecord.load(Resource.Descriptor.typedIdentified(code, id), OverrideLayouts[code])).payload
                    local high, low = payload:byte(offset + 1, offset + 2)
                    assert(high * 256 + low == value, ("%s %d+%d is %d, not %d"):format(code, id, offset, high * 256 + low, value))
                    return true
                end }, PluginCatalog.key(name, ModManager.readTypes(path)))
            end
            if words > 0 then print("PLUGIN_CHANGES_OK words=" .. words) end
            print(("PLUGIN_FLIGHT_CHECK_OK system=%d links=%d visits=%d landings=%d most ships=%d"):format(first.id, #first.links, visits, landings, most))
            os.exit(0)
        end,
    }
    return function(_, now)
        most = math.max(most, c.ships())
        if due and now < due then return end
        steps[step](now)
    end
end
