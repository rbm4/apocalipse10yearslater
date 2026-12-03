local C = require("Core/TYL_Cache")
local Bar = require("Urban/TYL_Barricades")
local Interior = require("Urban/TYL_Interior")
local U = require("Core/TYL_Utils")

local M = {}
local DATA_KEY = "TYLSurvivorStoriesV1"
local OPENING_TAG = "TYLStoryOpeningV1"

local function zombie(count, outfit, female)
    return {kind = "zombie", count = count, outfit = outfit, female = female}
end

local function bodies(count, kind, heldItem)
    return {kind = kind or "human", count = count, heldItem = heldItem}
end

local living = {livingroom = true}
local kitchen = {kitchen = true, diningroom = true}
local domestic = {livingroom = true, kitchen = true, diningroom = true}
local garage = {garage = true, garagestorage = true, shed = true}

-- The encounter layouts and container bundles are TYL variants of the story themes.
local stories = {
    {id = "deadDrunk", weight = 10, rooms = domestic, entities = {bodies(1, "human", "Base.BeerCanEmpty")},
        loot = {"Whiskey", "WineBox", "Peanuts"}},
    {id = "bathroomZed", weight = 12, rooms = {bathroom = true}, entities = {zombie(1, "Bathrobe"), zombie(1, "Naked")},
        loot = {"BathTowel", "Soap2", "Bandage"}, boards = 15},
    {id = "bedroomZed", weight = 7, rooms = {bedroom = true}, entities = {zombie(2, "Naked")},
        loot = {"Pillow", "Sheet", "SewingKit"}, boards = 15},
    {id = "footballNight", weight = 5, rooms = living, entities = {zombie(4, "SportsFan", 10)},
        loot = {"Crisps", "Pop", "BeerCan"}},
    {id = "henDo", weight = 2, rooms = living, entities = {zombie(4, "Party", 100), zombie(1, "Naked", 0)},
        loot = {"Wine2", "Chocolate", "Crisps2"}},
    {id = "stagDo", weight = 2, rooms = living, entities = {zombie(4, "Party", 0), zombie(1, "NakedVeil", 100)},
        loot = {"Whiskey", "Cigar", "Crisps3"}},
    {id = "studentNight", weight = 4, rooms = domestic, entities = {zombie(3, "Party"), zombie(1, "Naked")},
        loot = {"Notebook", "Pencil", "Pop2"}},
    {id = "pokerNight", weight = 4, rooms = kitchen, entities = {zombie(3), zombie(1, "PokerDealer", 0)},
        loot = {"CardDeck", "Money", "CigaretteSingle"}, junk = 20},
    {id = "suicidePact", weight = 7, rooms = domestic, entities = {bodies(2)},
        loot = {"Sheet", "Notebook", "WaterBottle"}, boards = 25},
    {id = "prisonEscape", weight = 3, rooms = domestic, entities = {zombie(3, "InmateEscaped", 0)},
        loot = {"Rope", "DuctTape", "Bag_DuffelBagTINT"}, junk = 35},
    {id = "prisonEscapeWithPolice", weight = 2, rooms = domestic,
        entities = {zombie(2, "InmateEscaped", 0), zombie(2, "Police")},
        loot = {"Rope", "DuctTape", "WalkieTalkie4"}, boards = 40, junk = 25},
    {id = "skeletonPsycho", weight = 1, rooms = domestic,
        entities = {bodies(2, "skeleton"), zombie(1, "MadScientist")},
        loot = {"Gloves_Surgical", "Disinfectant", "Sheet"}, junk = 55},
    {id = "corpsePsycho", weight = 1, rooms = domestic,
        entities = {bodies(3), zombie(1, "MadScientist")},
        loot = {"Gloves_Surgical", "Garbagebag", "Disinfectant"}, junk = 55},
    {id = "policeAtHouse", weight = 4, rooms = domestic,
        entities = {zombie(2, "Police"), zombie(1), bodies(1)},
        loot = {"HolsterSimple", "WalkieTalkie4", "HandTorch"}, boards = 45},
    {id = "houseParty", weight = 4, rooms = living, entities = {zombie(5, "Party")},
        loot = {"Cupcake", "Pop3", "CakeSlice"}},
    {id = "tinFoilHatFamily", weight = 2, rooms = domestic, entities = {zombie(3, "TinFoilHat")},
        loot = {"RadioBlack", "Battery", "TinnedBeans"}, boards = 65, junk = 20},
    {id = "hockeyPsycho", weight = 1, rooms = domestic,
        entities = {zombie(1, "HockeyPsycho", 0), bodies(2)},
        loot = {"IceHockeyStick", "Hat_HockeyMask", "DuctTape"}, boards = 35, junk = 30},
    {id = "bandPractice", weight = 10, rooms = garage, entities = {zombie(3, "Rocker", 20)},
        loot = {"GuitarAcoustic", "Harmonica", "Microphone"}, junk = 20},
}

local byId, totalWeight = {}, 0
for _, story in ipairs(stories) do
    byId[story.id] = story
    totalWeight = totalWeight + story.weight
end

function M.getOrRoll(buildingID)
    local records = ModData.getOrCreate(DATA_KEY)
    local record = records[buildingID]
    if record then return record, byId[record.id], false end

    local selection = ZombRand(totalWeight)
    local roll = selection
    for _, story in ipairs(stories) do
        if roll < story.weight then
            record = {id = story.id, spawned = {}, spawnSquares = {}, lootAdded = {}}
            records[buildingID] = record
            return record, story, true, selection, totalWeight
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
    if record.spawnSquares[key] or (encounter.hasPreferredRoom and not story.rooms[state.roomName]) then return end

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

local function reinforceOpening(square, objects, cfg, state, story)
    if cfg.viewpointCompatibility or not cfg.optimization.barricades then return end
    if square:hasModData() and square:getModData()[OPENING_TAG] == story.id then return end
    for i = 0, objects:size() - 1 do
        local obj = objects:get(i)
        if U.TYL_InstanceOf(obj, "IsoWindow") or U.TYL_InstanceOf(obj, "IsoDoor") then
            local opposite = obj:getOppositeSquare()
            if not opposite then return "square_unloaded" end
            if opposite:getBuildingDef() ~= state.building then
                if opposite:getBuildingDef() or (isServer() and SafeHouse.getSafeHouse(opposite)) then return end
                if not C.decayCanEdit(opposite:getX(), opposite:getY(), opposite:getZ()) then return "near_player" end
                local roll = U.TYL_Hash2D(state.x, state.y, 6511 + state.z * 31) * 100
                if roll < (story.boards or 0) then
                    if cfg.barricadePercentage > 0 then Interior.TYL_ProcessBarricade(square, obj, cfg, true) end
                elseif roll < (story.boards or 0) + (story.junk or 0) then
                    Bar.TYL_ProcessSquareBarricades(square, cfg, state.x, state.y, state.z, true)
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
