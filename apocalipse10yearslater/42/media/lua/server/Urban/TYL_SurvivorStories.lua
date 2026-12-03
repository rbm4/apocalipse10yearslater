local C = require("Core/TYL_Cache")
local Bar = require("Urban/TYL_Barricades")
local Interior = require("Urban/TYL_Interior")
local Catalog = require("Urban/TYL_SurvivorStoryCatalog")
local U = require("Core/TYL_Utils")

local M = {}
local OPENING_TAG = "TYLStoryOpeningV1"

function M.getOrRoll(building, buildingID, pool)
    local records = ModData.getOrCreate(Catalog.RECORDS_KEY)
    local record = records[buildingID]
    if record then return record, pool.byId[record.id], false end

    local selection = ZombRand(pool.weight)
    local roll = selection
    for _, story in ipairs(pool.stories) do
        if roll < story.weight then
            record = {id = story.id, spawned = {}, spawnSquares = {}, lootAdded = {}}
            local anchors = pool.anchors[story.id]
            if anchors then record.scope = Catalog.pickScope(building, story, anchors) end
            records[buildingID] = record
            return record, story, true, selection, pool.weight
        end
        roll = roll - story.weight
    end
end

local function spawn(square, state, entry)
    if entry.kind == "zombie" then
        local zombies = addZombiesInOutfit(state.x, state.y, state.z, 1, entry.outfit, entry.female)
        return zombies and zombies:size() > 0
    end

    local body
    if entry.kind == "skeleton" then
        body = square:createCorpse(true)
    else
        body = createRandomDeadBody(square, 0)
    end
    if not body then return false end
    if entry.heldItem then
        local item = instanceItem(entry.heldItem)
        if item then body:setPrimaryHandItem(item) end
    end
    if isServer() then pcall(sendCorpse, body) end
    return true
end

local function placeOccupant(square, state, key)
    local encounter = state.encounter
    local story, record = encounter.story, encounter.record
    if record.spawnSquares[key] or not state.storyRoom then return end

    for i, entry in ipairs(story.entities) do
        local slot = tostring(i)
        local spawned = record.spawned[slot] or 0
        if spawned < entry.count and not encounter.spawnFailed[slot] then
            if not square:isFree(true) or square:getDeadBody() then return end
            if spawn(square, state, entry) then
                record.spawned[slot] = spawned + 1
                record.spawnSquares[key] = true
                return
            end
            -- A disabled population or a failed spawn should not be retried on every square.
            encounter.spawnFailed[slot] = true
        end
    end
end

local function addLoot(objects, record, loot)
    if record.lootComplete then return end
    for i = 0, objects:size() - 1 do
        local obj = objects:get(i)
        for index = 0, obj:getContainerCount() - 1 do
            local container = obj:getContainerByIndex(index)
            if container and not container:isHasBeenLooted() then
                for itemIndex, itemType in ipairs(loot) do
                    local slot = tostring(itemIndex)
                    if not record.lootAdded[slot] then
                        local item = container:AddItem("Base." .. itemType)
                        if item then
                            record.lootAdded[slot] = true
                            if isServer() then pcall(sendAddItemToContainer, container, item) end
                        end
                    end
                end
                for itemIndex in ipairs(loot) do
                    if not record.lootAdded[tostring(itemIndex)] then return end
                end
                record.lootComplete = true
                return
            end
        end
    end
end

local function isScopeBoundary(opposite, building, scope)
    local oppositeBuilding = opposite:getBuildingDef()
    if oppositeBuilding ~= building then return not oppositeBuilding end
    if not scope then return false end
    local room = opposite:getRoomDef()
    return not room or not scope[room:getIDString()]
end

local function reinforceOpening(square, objects, cfg, state, story)
    if cfg.viewpointCompatibility or not cfg.optimization.barricades then return end
    if square:hasModData() and square:getModData()[OPENING_TAG] == story.id then return end
    for i = 0, objects:size() - 1 do
        local obj = objects:get(i)
        if U.TYL_InstanceOf(obj, "IsoWindow") or U.TYL_InstanceOf(obj, "IsoDoor") then
            local opposite = obj:getOppositeSquare()
            if not opposite then return "square_unloaded" end
            if isScopeBoundary(opposite, state.building, state.encounter.record.scope) then
                if isServer() and SafeHouse.getSafeHouse(opposite) then return end
                if not C.decayCanEdit(opposite:getX(), opposite:getY(), opposite:getZ()) then return "near_player" end
                local roll = U.TYL_Hash2D(state.x, state.y, 6511 + state.z * 31) * 100
                if roll < (story.boards or 0) then
                    if cfg.barricadePercentage > 0 then Interior.TYL_ProcessBarricade(square, obj, cfg, true) end
                elseif roll < (story.boards or 0) + (story.junk or 0) then
                    Bar.TYL_ProcessSquareBarricades(square, cfg, state.x, state.y, state.z, obj)
                end
                square:getModData()[OPENING_TAG] = story.id
                return
            end
        end
    end
end

local function squareKey(state)
    return state.x .. ":" .. state.y .. ":" .. state.z
end

function M.squareComplete(record, state)
    return record.completedSquares and record.completedSquares[squareKey(state)]
end

function M.step(square, cfg, state, overBudget)
    if overBudget() then return false end
    local story = state.encounter.story
    local record = state.encounter.record
    if not state.storyStage then
        placeOccupant(square, state, squareKey(state))
        state.storyStage = "loot"
    end
    if overBudget() then return false end
    local objects = square:getObjects()
    if state.storyStage == "loot" then
        addLoot(objects, record, story.loot)
        state.storyStage = "opening"
    end
    if overBudget() then return false end
    if story.boards or story.junk then
        local retry = reinforceOpening(square, objects, cfg, state, story)
        if retry or state.unloaded then return retry or "square_unloaded" end
    end
    record.completedSquares = record.completedSquares or {}
    record.completedSquares[squareKey(state)] = true
    return true
end

return M
