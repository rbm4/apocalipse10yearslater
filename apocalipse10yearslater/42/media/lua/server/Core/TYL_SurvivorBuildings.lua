local M = {}
local DATA_KEY = "TYLSurvivorBuildingsV1"

function M.isClaimed(building)
    return isServer() and SafeHouse.getSafehouseOverlapping(
        building:getX(), building:getY(), building:getX2(), building:getY2()) ~= nil
end

function M.isSurvivor(building)
    if not building then return false end
    local rolls = ModData.get(DATA_KEY)
    return rolls ~= nil and rolls[building:getIDString()] == true and not M.isClaimed(building)
end

function M.classify(building, chance, interval, trace)
    local id = building:getIDString()
    local rolls = ModData.get(DATA_KEY)
    if rolls and rolls[id] ~= nil then return rolls[id], false end
    if chance <= 0 and interval <= 0 then return false, false end

    rolls = rolls or ModData.getOrCreate(DATA_KEY)
    local gap = (rolls.sinceSurvivor or 0) + 1
    local forced = interval > 0 and gap >= interval
    local roll = not forced and chance > 0 and ZombRand(100) or nil
    local survivor = forced or (roll ~= nil and roll < chance)
    rolls.sinceSurvivor = survivor and 0 or gap
    rolls[id] = survivor
    if trace then
        local result = forced and "forced" or tostring(roll or "disabled")
        print(string.format("TYL: building %s at %d,%d survivor=%s roll=%s chance=%g%% gap=%d interval=%d",
            id, building:getX(), building:getY(), tostring(survivor), result, chance, gap, interval))
    end
    return survivor, true
end

return M
