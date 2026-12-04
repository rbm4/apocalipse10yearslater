local Items = require("Aging/Items/TYL_ItemAging")

local Debug = require("Aging/TYL_AgingDebug")

local M = {}

local function frame(container, owner)
    return {container = container, owner = owner, next = container:getItems():size() - 1}
end

function M.new(container, publish)
    return {stack = {frame(container)}, publish = publish}
end

local function replace(container, item, updated)
    if updated == item then return true end
    if container:AddItem(updated) ~= updated then return false end
    container:Remove(item)
    return true
end

-- Advance one item or one container boundary. Walk backwards so replacing a can
-- cannot shift later work, and check that bags have not moved between checkpoints.
function M.step(work, hour, multiplier, canChance, target)
    local stack = work.stack
    local depth = #stack
    local current = stack[depth]
    if not current then return true end
    for i = 2, depth do
        if stack[i].owner:getContainer() ~= stack[i - 1].container then
            Debug.item("container aging", target, stack[i].owner, "nested_container_moved")
            for j = depth, i, -1 do stack[j] = nil end
            return false
        end
    end

    local container = current.container
    local items = container:getItems()
    current.next = math.min(current.next, items:size() - 1)
    if current.next < 0 then
        Debug.log("container aging", target, items:isEmpty() and "empty" or "scan_complete",
            target and string.format("container=%s depth=%d", container:getType(), depth))
        stack[depth] = nil
        return depth == 1
    end

    local item = items:get(current.next)
    current.next = current.next - 1
    local location = target and string.format("%s container=%s depth=%d", target, container:getType(), depth)
    local updated = Items.apply(item, hour, multiplier, canChance, "container aging", location)
    local applied = updated and replace(container, item, updated)
    if updated and not applied then Debug.item("container aging", location, item, "replacement_rejected") end
    if applied and isServer() then
        -- Send the outermost affected bag through its supported native packet.
        -- ItemStats syncs condition but does not serialize Food age.
        if work.publish then
            work.publish()
        elseif depth > 1 then
            local bag = stack[2].owner
            sendReplaceItemInContainer(stack[1].container, bag, bag)
        else
            sendReplaceItemInContainer(container, item, updated)
        end
    end

    if instanceof(item, "InventoryContainer") and item:getContainer() == container then
        Debug.item("container aging", location, item, "scan_nested_container")
        stack[depth + 1] = frame(item:getInventory(), item)
    end
    return false
end

return M
