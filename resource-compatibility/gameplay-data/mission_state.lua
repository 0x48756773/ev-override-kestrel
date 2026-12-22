MissionState = {}
MissionState.__index = MissionState

local function decodeOperand(word, clearOnly)
    if type(word) == "number" and word % 1 == 0 then
        if word == -1 then
            return false
        end
        if word >= 0 and word <= 511 then
            return { index = word, set = not clearOnly }
        end
        if not clearOnly and word >= 1000 and word <= 1511 then
            return { index = word - 1000, set = false }
        end
    end
    return nil, string.format("Invalid mission bit operand %s", tostring(word))
end

function MissionState.new()
    return setmetatable({ bits = {} }, MissionState)
end

function MissionState:isSet(index)
    return self.bits[index] == true
end

function MissionState:allows(requirement, clearRequirement)
    local condition, problem = decodeOperand(requirement, false)
    if condition == nil then return nil, problem end
    local clearCondition, clearProblem = decodeOperand(clearRequirement, true)
    if clearCondition == nil then return nil, clearProblem end

    return (not condition or self:isSet(condition.index) == condition.set)
        and (not clearCondition or self:isSet(clearCondition.index) == clearCondition.set)
end

function MissionState:apply(words)
    local updates = {}
    for position, word in ipairs(words) do
        local operation, problem = decodeOperand(word, false)
        -- There are 512 bits. A plug-in that sets one past the end (Proxima: 512) must not stop the game.
        if operation == nil and type(word) == "number" and word % 1 == 0 and word >= 512 then operation = false end
        if operation == nil then
            return nil, string.format("Update %d: %s", position, problem)
        end
        if operation then
            updates[#updates + 1] = operation
        end
    end

    for _, operation in ipairs(updates) do
        local index = operation.index
        if self:isSet(index) ~= operation.set then
            self.bits[index] = operation.set or nil
            if self.onBit then self.onBit(index, operation.set) end
        end
    end
    return true
end
