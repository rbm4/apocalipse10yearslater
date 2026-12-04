local M = {}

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

local function addItem(container, pool)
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
        if item and container:hasRoomFor(nil, item) and container:AddItem(item) == item then
            if isServer() then pcall(sendAddItemToContainer, container, item) end
            return true
        end
    end
    return false
end

local function stockContainer(container, roomName)
    local distributions = SuburbsDistributions or {}
    local procedural = ProceduralDistributions and ProceduralDistributions.list or {}
    local room = distributions[roomName] or {}
    local generic = distributions.all or {}
    local kind = container:getType()
    local pool = {}
    addDistribution(pool, room[kind] or room.other or room.all, procedural)
    if addItem(container, pool) then return true end

    pool = {}
    addDistribution(pool, generic[kind] or generic.other or generic.all, procedural)
    if addItem(container, pool) then return true end

    pool = {}
    addWeights(pool, procedural.KitchenDryFood, 100)
    return addItem(container, pool)
end

function M.stock(objects, roomName, record)
    if record.added >= record.goal then return end
    for i = 0, objects:size() - 1 do
        local obj = objects:get(i)
        for index = 0, obj:getContainerCount() - 1 do
            local container = obj:getContainerByIndex(index)
            if container then
                while record.added < record.goal and stockContainer(container, roomName) do
                    record.added = record.added + 1
                end
                if record.added == record.goal then return end
            end
        end
    end
end

return M
