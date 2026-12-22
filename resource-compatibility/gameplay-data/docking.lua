-- Shared approach limits in world pixels and pixels per second.
Docking = { radius = 60, maxSpeed = 45 }

function Docking.approachNotice(target, x, y, speed, brakeNotice)
    local dx, dy = x - target.x, y - target.y
    if dx * dx + dy * dy > target.radius * target.radius then return "Move closer" end
    if speed > target.maxSpeed then return brakeNotice end
end
