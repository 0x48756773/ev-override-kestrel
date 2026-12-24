-- WP6.34: jettisoning cargo and the pods that drift away (PowerPC 0x10068304, 0x100687B0, 0x1001F9AC).
-- findings/flight-messages.md
JettisonRules = { sprite = 500, frames = 36, most = 16, perShip = 12, tonsPerPod = 5,
    failed = "Mission failed.", all = "Cargo jettisoned.", kept = "Non-mission cargo jettisoned.", frameCount = 240 }

-- How many pods a ship throws out for its tons.
function JettisonRules.pods(tons)
    if tons <= 0 then return 0 end
    return math.min(JettisonRules.perShip, math.max(1, math.floor(tons / JettisonRules.tonsPerPod)))
end

-- An escorting freighter throws its hold's share of the ordinary cargo. holds: of the whole fleet.
function JettisonRules.share(tons, hold, holds)
    return holds > 0 and hold / holds * tons or 0
end

local function push(x, y, heading, distance)
    local radians = math.rad(heading)
    return x + math.sin(radians) * distance, y - math.cos(radians) * distance
end

-- motion: the ship's x, y, vx, vy and heading (0 up, clockwise). width: its picture's. random(n) is from 0.
function JettisonRules.pod(motion, width, random)
    local pod = { life = 180 + random(90), spin = random(JettisonRules.frames), turn = ({ -2, -1, 1, 2 })[random(4) + 1] }
    pod.x, pod.y = push(motion.x, motion.y, motion.heading + 180, math.floor(width / 2))
    pod.vx, pod.vy = push(motion.vx, motion.vy, motion.heading + 180 + random(30) - random(15), (30 + random(40)) / 100)
    return pod
end

-- One step. Returns false when the pod is spent.
function JettisonRules.step(pod)
    pod.life = pod.life - 1
    pod.spin = (pod.spin + pod.turn) % JettisonRules.frames
    pod.x, pod.y = pod.x + pod.vx, pod.y + pod.vy
    return pod.life >= 0
end

-- Empties the hold. keepMissions: leave the mission cargo. missions is the MissionRules. Returns the tons of ordinary
-- cargo, of mission cargo, and the failed missions' texts.
function JettisonRules.empty(pilot, missions, keepMissions)
    local tons, missionTons, failed, texts = 0, 0, 0, { records = {} }
    for id, amount in pairs(pilot.cargo) do
        tons = tons + amount
        pilot.cargo[id] = nil
    end
    if not keepMissions then
        for _, view in ipairs(missions:active(pilot)) do
            local instance = pilot.tracker.instances[view.instanceId]
            local carried = instance and instance.status == "active" and missions:carriedTons(instance) or 0
            if carried > 0 and (instance.details.cargoTypeId or -1) >= 0 then
                local ok, lines = missions:fail(pilot, view.instanceId)
                if ok then
                    missionTons, failed = missionTons + carried, failed + 1
                    for index, line in ipairs(lines) do
                        texts[#texts + 1] = line
                        texts.records[#texts] = lines.records and lines.records[index]
                    end
                end
            end
        end
    end
    return tons, missionTons, failed, texts
end
