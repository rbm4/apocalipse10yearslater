local Items = require("Aging/Items/TYL_ItemAging")
local Containers = require("Aging/Containers/TYL_ContainerAging")

local M = {}

local function publish(object)
    object:sendObjectChange(IsoObjectChange.SWAP_ITEM)
end

function M.step(object, state, hour, multiplier, canChance)
    local item = object:getItem()
    if not item then return true end
    if not state.item then
        local updated = Items.apply(item, hour, multiplier, canChance)
        if updated and updated ~= item then
            -- swapItem preserves the ground position and ID, and syncs the result.
            object:swapItem(updated)
            return true
        end
        if updated and isServer() then publish(object) end
        if not instanceof(item, "InventoryContainer") then return true end

        state.item = item
        state.contents = Containers.new(item:getInventory(), function() publish(object) end)
        return false
    end
    if item ~= state.item then return true end
    return Containers.step(state.contents, hour, multiplier, canChance)
end

return M
