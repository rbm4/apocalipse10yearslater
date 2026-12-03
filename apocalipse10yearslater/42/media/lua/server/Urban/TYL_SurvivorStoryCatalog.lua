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
local bedroom = {bedroom = true}
local office = {office = true, cardealershipoffice = true}
local medical = {medical = true, clinic = true, hospitalroom = true}
local stockroom = {
    storage = true, stockroom = true, cornerstorestorage = true,
    departmentstorage = true, generalstorestorage = true, grocerystorage = true,
}
local hall = {hall = true, hallway = true, corridor = true}

local function clinic(signals)
    local rooms = signals.roomAreas
    return rooms.medical or rooms.clinic or rooms.hospitalroom
end

local function school(signals)
    return signals.roomAreas.classroom
end

local function highRise(signals)
    return signals.maxLevel >= 3
end

local function tallResidential(signals)
    return highRise(signals) and (signals.roomAreas.kitchen or signals.roomAreas.livingroom)
        and not (signals.shop or clinic(signals) or school(signals))
end

local function tallOffice(signals)
    return highRise(signals) and not (signals.roomAreas.bedroom or signals.shop or clinic(signals) or school(signals))
end

local function retail(signals)
    return signals.shop and not signals.roomAreas.bedroom
end

local function mixedUse(signals)
    return signals.shop
end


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
    {id = "bandPractice", weight = 10, rooms = garage, minRoomArea = 9,
        allowDetachedGarage = true, entities = {zombie(3, "Rocker", 20)},
        loot = {"GuitarAcoustic", "Harmonica", "Microphone"}, junk = 20},
    {id = "floorWatch", weight = 8, rooms = bedroom, minLevel = 1, fits = tallResidential,
        adjacent = hall, entities = {zombie(2), bodies(1)},
        loot = {"HandTorch", "Battery", "WalkieTalkie4"}, boards = 35, junk = 25},
    {id = "lastShift", weight = 8, rooms = office, fits = tallOffice,
        adjacent = {breakroom = true, kitchen = true}, entities = {zombie(2), bodies(1)},
        loot = {"Coffee2", "Notebook", "Battery"}, boards = 20, junk = 25},
    {id = "stockroomRefuge", weight = 10, rooms = stockroom, fits = retail, adjacentShop = true,
        entities = {zombie(2), bodies(1)}, loot = {"WaterBottle", "TinnedBeans", "HandTorch"}, boards = 20, junk = 45},
    {id = "upstairsHoldout", weight = 8, rooms = bedroom, minLevel = 1, fits = mixedUse,
        adjacent = hall, entities = {zombie(1), bodies(2)},
        loot = {"TinnedBeans", "Bandage", "HandTorch"}, boards = 35, junk = 35},
    {id = "assemblyPoint", weight = 10, rooms = {classroom = true}, fits = school, adjacent = hall,
        entities = {zombie(2), bodies(2)}, loot = {"Notebook", "Pencil", "WaterBottle"}, boards = 20, junk = 45},
    {id = "overflowWard", weight = 10, rooms = medical, fits = clinic,
        adjacent = {waitingroom = true, hospitalhallway = true, medical = true, clinic = true, hospitalroom = true},
        entities = {zombie(2), bodies(2)}, loot = {"Bandage", "Disinfectant", "Antibiotics"}, boards = 25, junk = 40},
}

local M = {RECORDS_KEY = "TYLSurvivorStoriesV1"}
local MAX_HOUSE_ROOMS = 20
local MAX_HOUSE_AREA = 500
local MAX_HOUSE_LEVELS = 3
local MAX_GARAGE_ROOMS = 3
local MAX_GARAGE_AREA = 100
local MAX_ANCHOR_AREA = 120
local MAX_ENCOUNTER_AREA = 160
local CACHE_CAPACITY = 128
local cached, cacheOrder = {}, {}
local cacheSlot = 0

local function readBuilding(building)
    local rooms = building:getRooms()
    local signals = {roomAreas = {}, roomCount = rooms:size(), totalArea = 0, garageRooms = 0, shop = false}
    for i = 0, signals.roomCount - 1 do
        local room = rooms:get(i)
        local name = string.lower(room:getName() or "")
        local area = room:getArea()
        signals.roomAreas[name] = math.max(signals.roomAreas[name] or 0, area)
        signals.totalArea = signals.totalArea + area
        if garage[name] then signals.garageRooms = signals.garageRooms + 1 end
        if not signals.shop and room:isShop() then signals.shop = true end
    end
    signals.minLevel = building:getMinLevel()
    signals.maxLevel = building:getMaxLevel()
    return signals
end

local function fitsHouse(signals)
    local rooms = signals.roomAreas
    return rooms.bedroom and rooms.bathroom and (rooms.kitchen or rooms.livingroom)
        and not (signals.shop or clinic(signals) or school(signals))
        and signals.roomCount <= MAX_HOUSE_ROOMS and signals.totalArea <= MAX_HOUSE_AREA
        and signals.maxLevel - signals.minLevel + 1 <= MAX_HOUSE_LEVELS
end

local function fitsDetachedGarage(signals)
    return not signals.shop and signals.roomCount == signals.garageRooms
        and signals.roomCount <= MAX_GARAGE_ROOMS and signals.totalArea <= MAX_GARAGE_AREA
        and signals.minLevel == 0 and signals.maxLevel == 0
end

local function matchesRoom(story, name, area)
    return story.rooms[name] and area and area >= (story.minRoomArea or 1)
end

function M.matchesRoom(story, room)
    return matchesRoom(story, string.lower(room:getName() or ""), room:getArea())
end

local function findAnchors(building, story)
    local matches = {}
    local rooms = building:getRooms()
    for i = 0, rooms:size() - 1 do
        local room = rooms:get(i)
        if room:getArea() <= MAX_ANCHOR_AREA and room:getZ() >= (story.minLevel or 0)
            and M.matchesRoom(story, room) then
            matches[#matches + 1] = room
        end
    end
    return matches
end

function M.pickScope(building, story, anchors)
    local anchor = anchors[ZombRand(#anchors) + 1]
    local anchorID = anchor:getIDString()
    local scope = {[anchorID] = true}
    local rooms = building:getRooms()
    for i = 0, rooms:size() - 1 do
        local room = rooms:get(i)
        if room ~= anchor and room:getZ() == anchor:getZ() and room:getArea() > 0
            and room:getArea() + anchor:getArea() <= MAX_ENCOUNTER_AREA
            and ((story.adjacent and story.adjacent[string.lower(room:getName() or "")])
                or (story.adjacentShop and room:isShop()))
            and anchor:isAdjacent(room) then
            scope[room:getIDString()] = true
            break
        end
    end
    return scope
end

function M.forBuilding(building)
    local pool = cached[building]
    if pool then return pool end

    local signals = readBuilding(building)
    local house = fitsHouse(signals)
    local detachedGarage = fitsDetachedGarage(signals)
    pool = {stories = {}, byId = {}, anchors = {}, weight = 0}
    for _, story in ipairs(stories) do
        local eligible
        if story.fits then
            if story.fits(signals) then
                local anchors = findAnchors(building, story)
                if #anchors > 0 then
                    pool.anchors[story.id] = anchors
                    eligible = true
                end
            end
        elseif house or (detachedGarage and story.allowDetachedGarage) then
            for name in pairs(story.rooms) do
                if matchesRoom(story, name, signals.roomAreas[name]) then
                    pool.wholeBuilding = true
                    eligible = true
                    break
                end
            end
        end
        if eligible then
            pool.stories[#pool.stories + 1] = story
            pool.byId[story.id] = story
            pool.weight = pool.weight + story.weight
        end
    end

    cacheSlot = cacheSlot % CACHE_CAPACITY + 1
    local evicted = cacheOrder[cacheSlot]
    if evicted then cached[evicted] = nil end
    cacheOrder[cacheSlot], cached[building] = building, pool
    return pool
end

return M
