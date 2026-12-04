local M = {}
local HOUR_TAG = "TYLAgingHourV1"
local CARRY_TAG = "TYLAgingWearV1"
local HOURS_PER_DAY = 24

function M.hour()
    return getGameTime():getWorldAgeHours()
end

-- Start at first observation. Store the clock on the entity so unloads and
-- repeated discoveries do not apply the same wear twice.
function M.elapsed(data, hour, multiplier)
    local last = data[HOUR_TAG]
    if not last or hour < last then
        data[HOUR_TAG] = hour
        return 0, last and "clock_rebased" or "clock_initialized"
    end
    local elapsed = hour - last
    if elapsed < HOURS_PER_DAY then return 0, "waiting_for_daily_interval" end
    data[HOUR_TAG] = hour
    return elapsed / HOURS_PER_DAY * multiplier
end

function M.wear(data, amount, tag)
    tag = tag or CARRY_TAG
    local total = (data[tag] or 0) + amount
    local points = math.floor(total + 1e-9)
    data[tag] = math.max(0, total - points)
    return points
end

return M
