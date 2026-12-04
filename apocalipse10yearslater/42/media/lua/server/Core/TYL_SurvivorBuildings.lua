local StoryCatalog = require("Urban/TYL_SurvivorStoryCatalog")

local M = {}
local DATA_KEY = "TYLSurvivorBuildingsV1"

function M.isClaimed(building)
    return isServer() and SafeHouse.getSafehouseOverlapping(
        building:getX(), building:getY(), building:getX2(), building:getY2()) ~= nil
end

function M.hasBuildingWideEffects(building)
    if not building then return false end
    local id = building:getIDString()
    local rolls = ModData.get(DATA_KEY)
    if not rolls or rolls[id] ~= true or M.isClaimed(building) then return false end

    local pool = StoryCatalog.forBuilding(building)
    if not pool.wholeBuilding then return false end

    local records = ModData.get(StoryCatalog.RECORDS_KEY)
    local record = records and records[id]
    if record then
        return not record.scope and pool.byId[record.id] ~= nil and not pool.anchors[record.id]
    end
    return next(pool.anchors) == nil
end

function M.classify(building, chance, interval, trace)
    local id = building:getIDString()
    local rolls = ModData.get(DATA_KEY)
    local saved = rolls and rolls[id]
    if saved == false then return false, false, nil, "saved_miss" end
    if saved == nil and chance <= 0 and interval <= 0 then return false, false, nil, "roll_disabled" end

    local pool = StoryCatalog.forBuilding(building)
    if pool.weight == 0 then return false, false, nil, "no_eligible_story" end
    if saved then return true, false, pool, "saved_survivor" end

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
    return survivor, true, survivor and pool or nil, survivor and "roll_won" or "roll_missed"
end

return M
