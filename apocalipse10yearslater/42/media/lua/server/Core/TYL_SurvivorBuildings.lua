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

function M.classify(building, chance)
    local id = building:getIDString()
    local rolls = ModData.get(DATA_KEY)
    if rolls and rolls[id] ~= nil then return rolls[id], false end
    if chance <= 0 then return false, false end

    local survivor = ZombRand(100) < chance
    rolls = rolls or ModData.getOrCreate(DATA_KEY)
    rolls[id] = survivor
    return survivor, true
end

return M
