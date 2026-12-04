local Clock = require("Aging/TYL_AgingClock")

local Debug = require("Aging/TYL_AgingDebug")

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
function M.apply(item, hour, multiplier, canChance, category, target)
    if multiplier <= 0 then
        Debug.item(category, target, item, "disabled")
        return
    end

    local canDent = canChance > 0 and cans[item:getFullType()]
    local food = item:isFood() and item:getAge() < item:getOffAgeMax() and item:getOffAgeMax() < NEVER_ROTS
    local durable = item:getCondition() > 0 and hasDurability(item)
    if not (canDent or food or durable) then
        Debug.item(category, target, item, "no_eligible_effect")
        return
    end

    local data = item:getModData()
    local days, reason = Clock.elapsed(data, hour, multiplier)
    if days <= 0 then
        Debug.item(category, target, item, reason)
        return
    end

    -- Compose the chance over elapsed time so batching and unloads give the same odds.
    if canDent then
        local roll = ZombRand(1000000)
        local threshold = (1 - (1 - canChance / 100) ^ (days / MONTH)) * 1000000
        local details = target and string.format("roll=%d threshold=%.2f", roll, threshold)
        if roll < threshold then
            local dented = instanceItem("Base.DentedCan")
            if dented then
                dented:setFavorite(item:isFavorite())
                Clock.elapsed(dented:getModData(), hour, multiplier)
                Debug.item(category, target, item, "can_dented", details)
                return dented
            end
            Debug.item(category, target, item, "dented_can_unavailable", details)
        else
            Debug.item(category, target, item, "can_roll_missed", details)
        end
    end

    if food then
        -- Update vanilla's age first, including fridge/freezer and shutoff history.
        item:updateAge(false)
        local age = item:getAge()
        if age < item:getOffAgeMax() then
            local updated = math.min(item:getOffAgeMax(), age + days * (item:isFrozen() and 0.01 or 0.1))
            item:setAge(updated)
            Debug.item(category, target, item, "food_aged", target and string.format("age=%.3f->%.3f", age, updated))
        else
            Debug.item(category, target, item, "food_already_rotten")
        end
    end

    if durable then
        local points = Clock.wear(data, days * math.max(1, item:getConditionMax() * 0.05) / MONTH)
        if points > 0 then
            local condition = item:getCondition()
            local updated = math.max(0, condition - points)
            item:setConditionNoSound(updated)
            Debug.item(category, target, item, "condition_worn",
                target and string.format("condition=%d->%d", condition, updated))
            return item
        end
        Debug.item(category, target, item, "fractional_wear_carried")
    end
    if food then return item end
end

return M
