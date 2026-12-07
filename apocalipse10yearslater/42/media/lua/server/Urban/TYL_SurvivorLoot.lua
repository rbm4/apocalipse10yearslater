local C = require("Core/TYL_Cache")

local M = {}

function M.addToContainer(square, state, object, container, item)
    -- AddItem queues food for updates, so check that the target is still live at insertion.
    local cell = C.apiCell()
    if not cell or cell:getGridSquare(state.x, state.y, state.z) ~= square then
        return nil, "square_unloaded"
    end
    if container:getParent() ~= object or object:getSquare() ~= square
        or object:getObjectIndex() < 0 or object:getContainerIndex(container) < 0 then
        return nil, "mutation_failed"
    end
    return container:AddItem(item)
end

local function addWeights(pool, distribution, scale)
    local items = distribution and distribution.items
    if not items then return end
    local total = 0
    for i = 2, #items, 2 do
        total = total + math.max(0, tonumber(items[i]) or 0)
    end
    if total == 0 then return end
    for i = 1, #items - 1, 2 do
        local weight = (tonumber(items[i + 1]) or 0) * scale / total
        if weight > 0 and type(items[i]) == "string" then
            pool[#pool + 1] = {type = items[i], weight = weight}
        end
    end
end

local function addDistribution(pool, distribution, procedural)
    if not distribution then return end
    if distribution.procedural then
        for _, entry in ipairs(distribution.procList or {}) do
            -- Conditional stock belongs to specific sprites, zones, items or buildings.
            if not (entry.forceForTiles or entry.forceForZones or entry.forceForItems or entry.forceForRooms)
                and entry.max ~= 0 then
                addWeights(pool, procedural[entry.name], tonumber(entry.weightChance) or 100)
            end
        end
    else
        addWeights(pool, distribution, 100)
    end
end

local function addItem(square, state, object, container, pool)
    local total = 0
    for _, entry in ipairs(pool) do total = total + entry.weight end
    while total > 0 and #pool > 0 do
        local roll = ZombRand(1000000) / 1000000 * total
        local selected = #pool
        for i, entry in ipairs(pool) do
            roll = roll - entry.weight
            if roll < 0 then
                selected = i
                break
            end
        end
        local entry = table.remove(pool, selected)
        total = total - entry.weight
        local item = instanceItem(entry.type)
        if item and container:hasRoomFor(nil, item) then
            local added, retry = M.addToContainer(square, state, object, container, item)
            if retry then return false, retry end
            if added == item then
                if isServer() then pcall(sendAddItemToContainer, container, item) end
                return true
            end
        end
    end
    return false
end

local function stockContainer(square, state, object, container)
    local distributions = SuburbsDistributions or {}
    local procedural = ProceduralDistributions and ProceduralDistributions.list or {}
    local room = distributions[state.roomName] or {}
    local generic = distributions.all or {}
    local kind = container:getType()
    local pool = {}
    addDistribution(pool, room[kind] or room.other or room.all, procedural)
    local added, retry = addItem(square, state, object, container, pool)
    if added or retry then return added, retry end

    pool = {}
    addDistribution(pool, generic[kind] or generic.other or generic.all, procedural)
    added, retry = addItem(square, state, object, container, pool)
    if added or retry then return added, retry end

    pool = {}
    addWeights(pool, procedural.KitchenDryFood, 100)
    return addItem(square, state, object, container, pool)
end

function M.stock(square, state)
    local record = state.house
    if record.added >= record.goal then return end
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        local obj = objects:get(i)
        for index = 0, obj:getContainerCount() - 1 do
            local container = obj:getContainerByIndex(index)
            if container then
                while record.added < record.goal do
                    local added, retry = stockContainer(square, state, obj, container)
                    if retry then return retry end
                    if not added then break end
                    record.added = record.added + 1
                end
                if record.added == record.goal then return end
            end
        end
    end
end

return M
