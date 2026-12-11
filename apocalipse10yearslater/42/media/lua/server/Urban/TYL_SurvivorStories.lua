local C = require("Core/TYL_Cache")
local Bar = require("Urban/TYL_Barricades")
local Interior = require("Urban/TYL_Interior")
local NativeSync = require("Core/TYL_NativeSync")
local Loot = require("Urban/TYL_SurvivorLoot")
local Catalog = require("Urban/TYL_SurvivorStoryCatalog")
local U = require("Core/TYL_Utils")

local M = {}
local OPENING_TAG = "TYLStoryOpeningV1"
local STORY_ZOMBIE_TAG = "TYLStoryZombieV1"
local ZOMBIE_ATTEMPTS = 3
local APPLIANCE_CONTAINERS = {
    fridge = true, freezer = true, stove = true, woodstove = true, microwave = true,
    dishwasher = true, clothingwasher = true, clothingdryer = true, clothingdryerbasic = true,
}

function M.hasBlockingFurniture(square)
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        local obj = objects:get(i)
        local props = obj:getProperties()
        if props and (props:has("Countertop") or props:has("CountertopAttach")
            or props:get("CustomName") == "Counter" or props:isTable() or props:has("IsFridge")
            or U.TYL_InstanceOf(obj, "IsoStove") or APPLIANCE_CONTAINERS[props:get("container")]) then
            return true
        end
    end
    return false
end

function M.newRecord(building, story, pool)
    local record = {id = story.id, spawned = {}, spawnSquares = {}, lootAdded = {}}
    local anchors = pool.anchors[story.id]
    if anchors then record.scope = Catalog.pickScope(building, story, anchors) end
    return record
end

function M.getOrRoll(building, buildingID, pool)
    local records = ModData.getOrCreate(Catalog.RECORDS_KEY)
    local record = records[buildingID]
    if record then return record, pool.byId[record.id], false end

    local selection = ZombRand(pool.weight)
    local roll = selection
    for _, story in ipairs(pool.stories) do
        if roll < story.weight then
            record = M.newRecord(building, story, pool)
            records[buildingID] = record
            return record, story, true, selection, pool.weight
        end
        roll = roll - story.weight
    end
end

local function spawnZombie(state, entry)
    local femaleChance = entry.female
    -- The native overload accepts a nullable integer here.
    if type(femaleChance) ~= "number" then femaleChance = nil end
    local zombies = addZombiesInOutfit(state.x, state.y, state.z, 1, entry.outfit, femaleChance)
    if not zombies or zombies:isEmpty() then return false end
    if state.encounter.story.clearZombies then
        zombies:get(0):getModData()[STORY_ZOMBIE_TAG] = true
    end
    return true
end

function M.clearZombies(square, _, _, overBudget)
    local movers = square:getMovingObjects()
    for index = movers:size() - 1, 0, -1 do
        if overBudget() then return false end
        local zombie = movers:get(index)
        if U.TYL_InstanceOf(zombie, "IsoZombie") and zombie:getCurrentSquare() == square
            and not zombie:isDead() and not zombie:isReanimatedPlayer()
            and not (zombie:hasModData() and zombie:getModData()[STORY_ZOMBIE_TAG]) then
            VirtualZombieManager.instance:removeZombieFromWorld(zombie)
        end
    end
    return true
end

local function spawn(square, state, entry)
    if entry.kind == "zombie" then return spawnZombie(state, entry) end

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
    if not square:isFree(true) or square:getDeadBody() then return end

    -- A player or another decay stage can place furniture after the first pass.
    local zombieTileBlocked = state.zombieTileBlocked or M.hasBlockingFurniture(square)

    local density = story.zombiesPerRoom
    if density and not zombieTileBlocked then
        record.roomZombies = record.roomZombies or {}
        local room = record.roomZombies[state.roomID]
        if not room then
            room = {goal = ZombRand(density.min, density.max + 1), spawned = 0}
            record.roomZombies[state.roomID] = room
        end
        if room.spawned < room.goal then
            local entry = density.outfits[ZombRand(#density.outfits) + 1]
            if spawnZombie(state, entry) then
                room.spawned = room.spawned + 1
                record.spawnSquares[key] = true
            end
            return
        end
    end

    for i, entry in ipairs(story.entities) do
        local slot = tostring(i)
        local spawned = record.spawned[slot] or 0
        if entry.kind == "zombie" then
            local trials = record.zombieTrials and record.zombieTrials[slot]
            if not zombieTileBlocked and spawned + (trials and trials.skipped or 0) < entry.count then
                if not trials then
                    record.zombieTrials = record.zombieTrials or {}
                    trials = {failed = 0, skipped = 0, squares = {}}
                    record.zombieTrials[slot] = trials
                end
                -- A resumed story can encounter the same tile again after a partial pass.
                if trials.squares[key] then return end
                if spawn(square, state, entry) then
                    record.spawned[slot] = spawned + 1
                    record.spawnSquares[key] = true
                    trials.failed, trials.squares = 0, {}
                else
                    trials.failed = trials.failed + 1
                    if trials.failed >= ZOMBIE_ATTEMPTS then
                        trials.skipped = trials.skipped + 1
                        trials.failed, trials.squares = 0, {}
                    else
                        trials.squares[key] = true
                    end
                end
                return
            end
        elseif spawned < entry.count and not encounter.spawnFailed[slot] then
            if spawn(square, state, entry) then
                record.spawned[slot] = spawned + 1
                record.spawnSquares[key] = true
                return
            end
            encounter.spawnFailed[slot] = true
        end
    end
end

local function addLoot(square, state, objects, record, loot)
    if record.lootComplete then return end
    for i = 0, objects:size() - 1 do
        local obj = objects:get(i)
        for index = 0, obj:getContainerCount() - 1 do
            local container = obj:getContainerByIndex(index)
            if container and not container:isHasBeenLooted() then
                for itemIndex, itemType in ipairs(loot) do
                    local slot = tostring(itemIndex)
                    if not record.lootAdded[slot] then
                        local item, retry = Loot.addToContainer(square, state, obj, container, "Base." .. itemType)
                        if retry then return retry end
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

local function isScopeBoundary(opposite, state)
    local oppositeBuilding, _, mapRoom = state.definitionAt(opposite)
    if oppositeBuilding ~= state.building then return not oppositeBuilding end
    local scope = state.encounter.record.scope
    if not scope then return false end
    local room = mapRoom or opposite:getRoomDef()
    return not room or not scope[room:getIDString()]
end

local function closeAndLock(obj, owner)
    if obj:isDestroyed() then return end
    local open = obj:IsOpen()
    if not open and obj:isLocked() then return end
    NativeSync.flushSquare(owner)
    if open then
        if U.TYL_InstanceOf(obj, "IsoWindow") then
            obj:ToggleWindow(nil)
        elseif IsoDoor.getDoubleDoorIndex(obj) < 0 and IsoDoor.getGarageDoorIndex(obj) < 0 then
            obj:ToggleDoorSilent()
        end
    end
    if not obj:IsOpen() then
        obj:setIsLocked(true)
        if open then owner:RecalcAllWithNeighbours(true) end
        obj:sync()
        U.TYL_MarkEditedAt(owner:getX(), owner:getY(), owner:getZ())
    end
end

local function isHouseBarricadeOpening(obj, cfg)
    return U.TYL_InstanceOf(obj, "IsoWindow")
        or (cfg.forceSurvivorBarricades and U.TYL_InstanceOf(obj, "IsoDoor")
            and IsoDoor.getDoubleDoorIndex(obj) < 0 and IsoDoor.getGarageDoorIndex(obj) < 0)
end

local function reinforceOpening(obj, owner, opposite, cfg, state, story)
    if not opposite then return "square_unloaded" end
    if not isScopeBoundary(opposite, state) or obj:isDestroyed() then return end
    local x, y, z = opposite:getX(), opposite:getY(), opposite:getZ()
    if U.TYL_IsClaimedAt(x, y) then return end
    if obj:hasModData() and obj:getModData()[OPENING_TAG] == story.id then return end
    if not U.TYL_CanEditAt(x, y, z) then return "near_player" end
    if cfg.forceSurvivorBarricades and not state.definitionAt(opposite) and isHouseBarricadeOpening(obj, cfg) then
        return
    end
    local roll = U.TYL_Hash2D(state.x, state.y, 6511 + state.z * 31) * 100
    if roll < (story.boards or 0) then
        if cfg.barricadePercentage > 0 then
            closeAndLock(obj, owner)
            Interior.TYL_ProcessBarricade(owner, obj, cfg, true)
        end
    elseif roll < (story.boards or 0) + (story.junk or 0) then
        closeAndLock(obj, owner)
        if cfg.zombiesThumpConstruction then
            Bar.TYL_ProcessSquareBarricades(owner, cfg, owner:getX(), owner:getY(), owner:getZ(), obj)
        else
            Interior.TYL_ProcessBarricade(owner, obj, cfg, cfg.forceSurvivorBarricades)
        end
    end
    obj:getModData()[OPENING_TAG] = story.id
end

local openingOffsets = {{0, -1}, {1, 0}, {0, 1}, {-1, 0}}

local function closeDoor(door, state)
    if not door:IsOpen() or door:isDestroyed() or door:isBarricaded() then return end
    local owner = door:getSquare()
    local opposite = door:getOppositeSquare()
    if not opposite then return "square_unloaded" end
    local edits = {[owner] = true, [opposite] = true}
    local doubleIndex = IsoDoor.getDoubleDoorIndex(door)
    local garage = IsoDoor.getGarageDoorIndex(door) >= 0
    if doubleIndex >= 0 then
        local north = door:isNorth()
        local outer = doubleIndex >= 3 and 3 or 0
        local inner = (doubleIndex == 2 or doubleIndex == 3) and 1 or 0
        local x = owner:getX() - (north and outer or inner)
        local y = owner:getY() - (north and inner or -outer)
        local z = owner:getZ()
        for i = 1, 4 do
            local side = i >= 3 and 3 or 0
            local swing = (i == 2 or i == 3) and 1 or 0
            if not C.cell:getGridSquare(x + (north and side or swing), y + (north and swing or -side), z) then
                return "square_unloaded"
            end
            local part = IsoDoor.getDoubleDoorObject(door, i)
            if part then
                if not part:IsOpen() or part:isBarricaded() then return end
                local from = part:getSquare()
                edits[from] = true
                if i == 2 or i == 3 then
                    -- The inner panels move diagonally when the door closes.
                    local side = i == 2 and 1 or -1
                    local dx = north and side or -1
                    local dy = north and -1 or -side
                    local to = C.cell:getGridSquare(from:getX() + dx, from:getY() + dy, from:getZ())
                    if not to then return "square_unloaded" end
                    edits[to] = true
                end
            end
        end
    elseif garage then
        if not U.TYL_InstanceOf(door, "IsoDoor") then return end
        for i = 0, door:getRenderEffectObjectCount() - 1 do
            local part = door:getRenderEffectObjectByIndex(i)
            if not part or not part:IsOpen() or part:isBarricaded() then return end
            edits[part:getSquare()] = true
        end
    end

    for target in pairs(edits) do
        local x, y, z = target:getX(), target:getY(), target:getZ()
        local building = state.definitionAt(target)
        if (building and building ~= state.building) or U.TYL_IsClaimedAt(x, y) then return end
    end
    state.doorEditSquares = edits
    local canEdit = true
    for target in pairs(edits) do
        if not U.TYL_CanEditAt(target:getX(), target:getY(), target:getZ()) then
            canEdit = false
            break
        end
    end
    state.doorEditSquares = nil
    if not canEdit then return "near_player" end
    for target in pairs(edits) do NativeSync.flushSquare(target) end
    if doubleIndex >= 0 then
        if IsoDoor.isDoubleDoorObstructed(door) then return end
        IsoDoor.toggleDoubleDoor(door, true)
    elseif garage then
        IsoDoor.toggleGarageDoor(door, true)
    else
        door:ToggleDoorSilent()
        if door:IsOpen() then return end
        owner:RecalcProperties()
        owner:RecalcAllWithNeighbours(true)
        door:sync()
    end
    for target in pairs(edits) do
        local chunk = target:getChunk()
        if chunk then chunk:flagForHotSave() end
        U.TYL_MarkEditedAt(target:getX(), target:getY(), target:getZ())
    end
end

local function closeHouseDoors(square, state)
    local objects = square:getObjects()
    for i = objects:size() - 1, 0, -1 do
        local door = objects:get(i)
        if U.TYL_InstanceOf(door, "IsoDoor") or U.TYL_InstanceOf(door, "IsoThumpable") and door:isDoor() then
            local retry = closeDoor(door, state)
            if retry then return retry end
        end
    end
    -- A door's tile can be outside the room that owns the doorway.
    for _, offset in ipairs(openingOffsets) do
        local nextSquare = C.cell:getGridSquare(state.x + offset[1], state.y + offset[2], state.z)
        if nextSquare then
            local door = square:getDoorTo(nextSquare)
            if door and door:getSquare() == nextSquare then
                local retry = closeDoor(door, state)
                if retry then return retry end
            end
        end
    end
end

local function barricadeExteriorOpening(opening, owner, outside, cfg, state)
    if not outside then return "square_unloaded" end
    if state.definitionAt(outside) or opening:isDestroyed()
        or not opening:isBarricadeAllowed() or opening:isBarricaded() then return end
    if not cfg.forceSurvivorBarricades
        and U.TYL_Hash2D(owner:getX(), owner:getY(), 4919 + state.z * 31) * 100 >= cfg.barricadePercentage then return end
    local x, y, z = outside:getX(), outside:getY(), outside:getZ()
    if U.TYL_IsClaimedAt(x, y) then return end
    if not U.TYL_CanEditAt(x, y, z)
        or not U.TYL_CanEditAt(owner:getX(), owner:getY(), owner:getZ()) then return "near_player" end

    closeAndLock(opening, owner)
    if opening:IsOpen() then return end
    if cfg.forceSurvivorBarricades and Bar.placeSurvivorBarricade(owner, opening, cfg) then return end
    NativeSync.flushSquare(owner)
    if outside ~= owner then NativeSync.flushSquare(outside) end
    local barricade = IsoBarricade.AddBarricadeToObject(opening, outside ~= owner)
    if not barricade then return "mutation_failed" end

    if U.TYL_Hash2D(owner:getX(), owner:getY(), 4817 + state.z * 31) < 0.25 then
        barricade:addMetal(nil, nil)
    else
        for _ = 1, 3 do barricade:addPlank(nil, nil) end
    end
    U.TYL_MarkEditedAt(outside:getX(), outside:getY(), outside:getZ())
    if isServer() then barricade:transmitCompleteItemToClients() end
end

function M.houseStep(square, cfg, state, overBudget)
    if overBudget() then return false end
    if not state.house.doorsDone and not cfg.viewpointCompatibility then
        local retry = closeHouseDoors(square, state)
        if retry then return retry end
    end
    local objects = square:getObjects()
    if state.house.added < state.house.goal then
        local retry = Loot.stock(square, state)
        if retry then return retry end
    end
    if (state.houseBarricades and cfg.forceSurvivorBarricades) or (not state.houseLootOnly and cfg.optimization.barricades
        and not cfg.viewpointCompatibility) then
        for i = objects:size() - 1, 0, -1 do
            local opening = objects:get(i)
            if isHouseBarricadeOpening(opening, cfg) then
                local retry = barricadeExteriorOpening(opening, square, opening:getOppositeSquare(), cfg, state)
                if retry then return retry end
            end
        end
        for _, offset in ipairs(openingOffsets) do
            local x, y = state.x + offset[1], state.y + offset[2]
            local outside = C.cell:getGridSquare(x, y, state.z)
            if not outside and not C.cell:getChunkForGridSquare(x, y, 0) then return "square_unloaded" end
            if outside and not state.definitionAt(outside) then
                local window = square:getWindowTo(outside)
                if window and window:getSquare() == outside then
                    local retry = barricadeExteriorOpening(window, outside, outside, cfg, state)
                    if retry then return retry end
                end
                if cfg.forceSurvivorBarricades then
                    local door = square:getDoorTo(outside)
                    if door and door:getSquare() == outside and isHouseBarricadeOpening(door, cfg) then
                        local retry = barricadeExteriorOpening(door, outside, outside, cfg, state)
                        if retry then return retry end
                    end
                end
            end
        end
    end
    return true
end

local function reinforceOpenings(square, objects, cfg, state, story)
    if cfg.viewpointCompatibility or not cfg.optimization.barricades then return end
    if square:hasModData() and square:getModData()[OPENING_TAG] == story.id then return end
    for i = 0, objects:size() - 1 do
        local obj = objects:get(i)
        if U.TYL_InstanceOf(obj, "IsoWindow") or U.TYL_InstanceOf(obj, "IsoDoor") then
            local retry = reinforceOpening(obj, square, obj:getOppositeSquare(), cfg, state, story)
            if retry then return retry end
        end
    end
    -- A boundary opening can be carried by the tile on the other side of the wall.
    for _, offset in ipairs(openingOffsets) do
        local nextSquare = C.cell:getGridSquare(state.x + offset[1], state.y + offset[2], state.z)
        if nextSquare and isScopeBoundary(nextSquare, state) then
            local door = square:getDoorTo(nextSquare)
            local window = square:getWindowTo(nextSquare)
            if door and door:getSquare() == nextSquare and U.TYL_InstanceOf(door, "IsoDoor") then
                local retry = reinforceOpening(door, nextSquare, nextSquare, cfg, state, story)
                if retry then return retry end
            end
            if window and window:getSquare() == nextSquare then
                local retry = reinforceOpening(window, nextSquare, nextSquare, cfg, state, story)
                if retry then return retry end
            end
        end
    end
    U.TYL_MarkEditedAt(state.x, state.y, state.z)
    square:getModData()[OPENING_TAG] = story.id
end

local function squareKey(state)
    return state.x .. ":" .. state.y .. ":" .. state.z
end

function M.squareComplete(record, key)
    return record.completedSquares and record.completedSquares[key]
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
        local retry = addLoot(square, state, objects, record, story.loot)
        if retry then return retry end
        state.storyStage = "opening"
    end
    if overBudget() then return false end
    if story.boards or story.junk then
        local retry = reinforceOpenings(square, objects, cfg, state, story)
        if retry or state.unloaded then return retry or "square_unloaded" end
    end
    record.completedSquares = record.completedSquares or {}
    record.completedSquares[squareKey(state)] = true
    return true
end

return M
