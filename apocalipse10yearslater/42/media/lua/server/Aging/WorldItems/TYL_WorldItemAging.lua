local Items = require("Aging/Items/TYL_ItemAging")
local Containers = require("Aging/Containers/TYL_ContainerAging")

local Debug = require("Aging/TYL_AgingDebug")

local M = {}

local function publish(object)
    object:sendObjectChange(IsoObjectChange.SWAP_ITEM)
end

function M.step(object, state, hour, multiplier, canChance, groundTarget, containerTarget)
    local item = object:getItem()
    if not item then
        Debug.log("ground item aging", groundTarget, "item_missing")
        return true
    end
    if not state.item then
        local updated = Items.apply(item, hour, multiplier, canChance, "ground item aging", groundTarget)
        if updated and updated ~= item then
            -- swapItem preserves the ground position and ID, and syncs the result.
            object:swapItem(updated)
            Debug.item("ground item aging", groundTarget, updated, "ground_item_replaced")
            return true
        end
        if updated and isServer() then publish(object) end
        if not instanceof(item, "InventoryContainer") then return true end

        Debug.item("ground item aging", groundTarget, item, "scan_bag")
        state.item = item
        state.contents = Containers.new(item:getInventory(), function() publish(object) end)
        return false
    end
    if item ~= state.item then
        Debug.item("ground item aging", groundTarget, item, "ground_item_changed")
        Debug.item("container aging", containerTarget, state.item, "ground_bag_changed")
        return true
    end
    return Containers.step(state.contents, hour, multiplier, canChance, containerTarget)
end

return M
