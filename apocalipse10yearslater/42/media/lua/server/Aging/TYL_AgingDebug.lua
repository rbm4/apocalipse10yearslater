local M = {}

function M.location(square)
    if not square then return "unloaded" end
    return string.format("%d,%d,%d", square:getX(), square:getY(), square:getZ())
end

function M.log(category, target, decision, details)
    if not target then return end
    print("[TYL " .. category .. "] target=" .. target .. " decision=" .. decision
        .. (details and " " .. details or ""))
end

function M.item(category, target, item, decision, details)
    if not target then return end
    M.log(category, target, decision, "item=" .. item:getFullType() .. " id=" .. tostring(item:getID())
        .. (details and " " .. details or ""))
end

return M
