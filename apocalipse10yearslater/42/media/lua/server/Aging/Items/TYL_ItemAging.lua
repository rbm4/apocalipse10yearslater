local Clock = require("Aging/TYL_AgingClock")

local M = {}
local MONTH = 30
local NEVER_ROTS = 1000000000

-- Retail tins with a vanilla sealed variant. Excludes jars, open cans, beverages,
-- and modded recipes whose inputs may carry special data.
local cans = {
    ["Base.CannedBolognese"] = true, ["Base.CannedCarrots2"] = true,
    ["Base.CannedChili"] = true, ["Base.CannedCorn"] = true,
    ["Base.CannedCornedBeef"] = true, ["Base.CannedFruitCocktail"] = true,
    ["Base.CannedMushroomSoup"] = true,
    ["Base.CannedPeaches"] = true, ["Base.CannedPeas"] = true,
    ["Base.CannedPineapple"] = true, ["Base.CannedPotato2"] = true,
    ["Base.CannedSardines"] = true, ["Base.CannedTomato2"] = true,
    ["Base.TinnedBeans"] = true, ["Base.TinnedSoup"] = true,
}

local function hasDurability(item)
    return instanceof(item, "HandWeapon") or instanceof(item, "Clothing")
        or item:getMechanicType() > 0 or item:isConditionAffectsCapacity()
        or item:hasTag(ItemTag.SHOW_CONDITION) or item:hasSharpness()
end

-- Returns the updated item to publish, or nil if only the private clock changed.
function M.apply(item, hour, multiplier, canChance)
    if multiplier <= 0 then return end

    local canDent = canChance > 0 and cans[item:getFullType()]
    local food = item:isFood() and item:getAge() < item:getOffAgeMax() and item:getOffAgeMax() < NEVER_ROTS
    local durable = item:getCondition() > 0 and hasDurability(item)
    if not (canDent or food or durable) then return end

    local data = item:getModData()
    local days = Clock.elapsed(data, hour, multiplier)
    if days <= 0 then return end

    -- Compose the chance over elapsed time so batching and unloads give the same odds.
    if canDent and ZombRand(1000000) < (1 - (1 - canChance / 100) ^ (days / MONTH)) * 1000000 then
        local dented = instanceItem("Base.DentedCan")
        if dented then
            dented:setFavorite(item:isFavorite())
            Clock.elapsed(dented:getModData(), hour, multiplier)
            return dented
        end
    end

    if food then
        -- Update vanilla's age first, including fridge/freezer and shutoff history.
        item:updateAge(false)
        local age = item:getAge()
        if age < item:getOffAgeMax() then
            item:setAge(math.min(item:getOffAgeMax(), age + days * (item:isFrozen() and 0.01 or 0.1)))
        end
    end

    if durable then
        local points = Clock.wear(data, days * math.max(1, item:getConditionMax() * 0.05) / MONTH)
        if points > 0 then
            item:setConditionNoSound(math.max(0, item:getCondition() - points))
            return item
        end
    end
    if food then return item end
end

return M
