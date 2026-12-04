local Clock = require("Aging/TYL_AgingClock")

local Debug = require("Aging/TYL_AgingDebug")

local M = {}

function M.apply(generator, hour, multiplier, target)
    local condition = generator:getCondition()
    if multiplier <= 0 then return Debug.log("generator aging", target, "disabled") end
    if condition <= 0 then return Debug.log("generator aging", target, "already_broken") end
    local data = generator:getModData()
    local days, reason = Clock.elapsed(data, hour, multiplier)
    if days <= 0 then return Debug.log("generator aging", target, reason) end
    local points = Clock.wear(data, days / 3)
    if points <= 0 then return Debug.log("generator aging", target, "fractional_wear_carried") end

    local remaining = math.max(0, condition - points)
    local shutDown = remaining == 0 and generator:isActivated()
    if shutDown then generator:setActivated(false) end
    generator:setCondition(remaining)
    Debug.log("generator aging", target, "condition_worn",
        target and string.format("condition=%d->%d shutDown=%s", condition, remaining, tostring(shutDown)))
end

return M
