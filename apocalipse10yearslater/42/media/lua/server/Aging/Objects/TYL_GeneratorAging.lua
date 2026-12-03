local Clock = require("Aging/TYL_AgingClock")

local M = {}

function M.apply(generator, hour, multiplier)
    local condition = generator:getCondition()
    if condition <= 0 then return end
    local data = generator:getModData()
    local days = Clock.elapsed(data, hour, multiplier)
    local points = Clock.wear(data, days / 3)
    if points <= 0 then return end

    local remaining = math.max(0, condition - points)
    if remaining == 0 and generator:isActivated() then generator:setActivated(false) end
    generator:setCondition(remaining)
end

return M
