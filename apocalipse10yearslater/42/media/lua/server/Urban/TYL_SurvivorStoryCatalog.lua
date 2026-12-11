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
-- Pass optional arguments explicitly. Build 42 Kahlua can reuse a previous stack value for an omitted argument.
local stories = {
    {id = "deadDrunk", weight = 10, rooms = domestic, entities = {bodies(1, "human", "Base.BeerCanEmpty")},
        loot = {"Whiskey", "WineBox", "Peanuts"}},
    {id = "bathroomZed", weight = 12, rooms = {bathroom = true}, entities = {zombie(1, "Bathrobe", nil), zombie(1, "Naked", nil)},
        loot = {"BathTowel", "Soap2", "Bandage"}, boards = 15},
    {id = "bedroomZed", weight = 7, rooms = {bedroom = true}, entities = {zombie(2, "Naked", nil)},
        loot = {"Pillow", "Sheet", "SewingKit"}, boards = 15},
    {id = "footballNight", weight = 5, rooms = living, entities = {zombie(4, "SportsFan", 10)},
        loot = {"Crisps", "Pop", "BeerCan"}},
    {id = "henDo", weight = 2, rooms = living, entities = {zombie(4, "Party", 100), zombie(1, "Naked", 0)},
        loot = {"Wine2", "Chocolate", "Crisps2"}},
    {id = "stagDo", weight = 2, rooms = living, entities = {zombie(4, "Party", 0), zombie(1, "NakedVeil", 100)},
        loot = {"Whiskey", "Cigar", "Crisps3"}},
    {id = "studentNight", weight = 4, rooms = domestic, entities = {zombie(3, "Party", nil), zombie(1, "Naked", nil)},
        loot = {"Notebook", "Pencil", "Pop2"}},
    {id = "pokerNight", weight = 4, rooms = kitchen, entities = {zombie(3, nil, nil), zombie(1, "PokerDealer", 0)},
        loot = {"CardDeck", "Money", "CigaretteSingle"}, junk = 20},
    {id = "suicidePact", weight = 7, rooms = domestic, entities = {bodies(2, nil, nil)},
        loot = {"Sheet", "Notebook", "WaterBottle"}, boards = 25},
    {id = "prisonEscape", weight = 3, rooms = domestic, entities = {zombie(3, "InmateEscaped", 0)},
        loot = {"Rope", "DuctTape", "Bag_DuffelBagTINT", "Bullets38", "Bullets38", "Bullets38"}, junk = 35},
    {id = "prisonEscapeWithPolice", weight = 2, rooms = domestic,
        entities = {zombie(2, "InmateEscaped", 0), zombie(2, "Police", nil)},
        loot = {"Rope", "DuctTape", "WalkieTalkie4", "Revolver_Short",
            "Bullets38", "Bullets38", "Bullets38", "Bullets38", "Bullets38"}, boards = 40, junk = 25},
    {id = "skeletonPsycho", weight = 1, rooms = domestic,
        entities = {bodies(2, "skeleton", nil), zombie(1, "MadScientist", nil)},
        loot = {"Gloves_Surgical", "Disinfectant", "Sheet"}, junk = 55},
    {id = "corpsePsycho", weight = 1, rooms = domestic,
        entities = {bodies(3, nil, nil), zombie(1, "MadScientist", nil)},
        loot = {"Gloves_Surgical", "Garbagebag", "Disinfectant"}, junk = 55},
    {id = "policeAtHouse", weight = 4, rooms = domestic,
        entities = {zombie(2, "Police", nil), zombie(1, nil, nil), bodies(1, nil, nil)},
        loot = {"HolsterSimple", "WalkieTalkie4", "HandTorch", "Pistol", "9mmClip", "Bullets9mmBox"}, boards = 45},
    {id = "houseParty", weight = 4, rooms = living, entities = {zombie(5, "Party", nil)},
        loot = {"Cupcake", "Pop3", "CakeSlice"}},
    {id = "tinFoilHatFamily", weight = 2, rooms = domestic, entities = {zombie(3, "TinFoilHat", nil)},
        loot = {"RadioBlack", "Battery", "TinnedBeans"}, boards = 65, junk = 20},
    {id = "hockeyPsycho", weight = 1, rooms = domestic,
        entities = {zombie(1, "HockeyPsycho", 0), bodies(2, nil, nil)},
        loot = {"IceHockeyStick", "Hat_HockeyMask", "DuctTape"}, boards = 35, junk = 30},
    {id = "bandPractice", weight = 10, rooms = garage, minRoomArea = 9,
        allowDetachedGarage = true, entities = {zombie(3, "Rocker", 20)},
        loot = {"GuitarAcoustic", "Harmonica", "Microphone"}, junk = 20},
    {id = "floorWatch", weight = 8, rooms = bedroom, minLevel = 1, fits = tallResidential,
        adjacent = hall, entities = {zombie(2, nil, nil), bodies(1, nil, nil)},
        loot = {"HandTorch", "Battery", "WalkieTalkie4"}, boards = 35, junk = 25},
    {id = "lastShift", weight = 8, rooms = office, fits = tallOffice,
        adjacent = {breakroom = true, kitchen = true}, entities = {zombie(2, nil, nil), bodies(1, nil, nil)},
        loot = {"Coffee2", "Notebook", "Battery"}, boards = 20, junk = 25},
    {id = "stockroomRefuge", weight = 10, rooms = stockroom, fits = retail, adjacentShop = true,
        entities = {zombie(2, nil, nil), bodies(1, nil, nil)}, loot = {"WaterBottle", "TinnedBeans", "HandTorch"}, boards = 20, junk = 45},
    {id = "upstairsHoldout", weight = 8, rooms = bedroom, minLevel = 1, fits = mixedUse,
        adjacent = hall, entities = {zombie(1, nil, nil), bodies(2, nil, nil)},
        loot = {"TinnedBeans", "Bandage", "HandTorch"}, boards = 35, junk = 35},
    {id = "assemblyPoint", weight = 10, rooms = {classroom = true}, fits = school, adjacent = hall,
        entities = {zombie(2, nil, nil), bodies(2, nil, nil)}, loot = {"Notebook", "Pencil", "WaterBottle"}, boards = 20, junk = 45},
    {id = "overflowWard", weight = 10, rooms = medical, fits = clinic,
        adjacent = {waitingroom = true, hospitalhallway = true, medical = true, clinic = true, hospitalroom = true},
        entities = {zombie(2, nil, nil), bodies(2, nil, nil)}, loot = {"Bandage", "Disinfectant", "Antibiotics"}, boards = 25, junk = 40},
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

local MAX_POOL_WEIGHT = 2147483647
local registeredIDs = {}
local totalWeight = 0
for _, story in ipairs(stories) do
    registeredIDs[story.id] = true
    totalWeight = totalWeight + story.weight
end

local function isInteger(value, minimum, maximum)
    return type(value) == "number" and value >= minimum and value <= maximum and value == math.floor(value)
end

local function isString(value)
    return type(value) == "string" and value ~= ""
end

local function validateRooms(rooms, field)
    assert(type(rooms) == "table", "story." .. field .. " must be a room-name set")
    local hasRooms = false
    for name, included in pairs(rooms) do
        assert(isString(name) and name == string.lower(name) and included == true,
            "story." .. field .. " must map lowercase room names to true")
        hasRooms = true
    end
    assert(hasRooms, "story." .. field .. " must contain at least one room name")
end

local function validateList(list, field, validateEntry)
    assert(type(list) == "table", "story." .. field .. " must be an array")
    local length = #list
    local count = 0
    for index, entry in pairs(list) do
        assert(isInteger(index, 1, length), "story." .. field .. " must be a dense array")
        validateEntry(entry)
        count = count + 1
    end
    assert(count == length, "story." .. field .. " must be a dense array")
end

local function validateEntity(entry)
    assert(type(entry) == "table" and isInteger(entry.count, 1, MAX_POOL_WEIGHT),
        "story entities must have a positive integer count")
    assert(entry.kind == "zombie" or entry.kind == "human" or entry.kind == "skeleton",
        "story entity kind must be zombie, human, or skeleton")
    assert(entry.outfit == nil or isString(entry.outfit), "story entity outfit must be a string")
    assert(entry.female == nil or isInteger(entry.female, 0, 100), "story entity female must be a percentage")
    assert(entry.heldItem == nil or isString(entry.heldItem), "story entity heldItem must be an item ID")
end

--- Register once from media/lua/server at load time. Returns true or raises a validation error.
--- Required: a stable, unique id, a positive integer weight, and rooms unless buildingWide is true.
--- buildingWide applies the encounter to every room of a building accepted by fits.
--- zombiesPerRoom = {min, max, outfits} rolls a room quota. Each outfit entry has outfit and optional female.
--- clearZombies opts in to removing existing live zombies before the survivor pass.
--- Entities and loot are optional arrays. Zombie entries accept outfit and female (0-100).
--- Body entries accept heldItem (qualified item ID). Loot uses Base item names without the module prefix.
--- Optional room limits: minRoomArea, minLevel, adjacent (same format as rooms), adjacentShop (boolean).
--- Optional boards and junk are percentage chances for reinforcement at the encounter boundary.
--- Optional fits(signals) is a building filter. Signals include roomAreas (largest area per room name),
--- roomCount, totalArea, garageRooms, shop, minLevel, and maxLevel.
--- Treat registered definitions as immutable.
function M.register(definition)
    assert(type(definition) == "table" and isString(definition.id), "story requires a nonempty id")
    assert(not registeredIDs[definition.id], "survivor story already registered: " .. definition.id)
    assert(isInteger(definition.weight, 1, MAX_POOL_WEIGHT - totalWeight), "story weight is outside the supported range")
    assert(definition.buildingWide == nil or type(definition.buildingWide) == "boolean",
        "story.buildingWide must be a boolean")
    assert(definition.clearZombies == nil or type(definition.clearZombies) == "boolean",
        "story.clearZombies must be a boolean")
    if definition.buildingWide then
        assert(type(definition.fits) == "function", "building-wide stories require a story.fits filter")
    else
        validateRooms(definition.rooms, "rooms")
    end
    local density = definition.zombiesPerRoom
    if density ~= nil then
        assert(definition.buildingWide and type(density) == "table"
            and isInteger(density.min, 1, MAX_POOL_WEIGHT - 1)
            and isInteger(density.max, density.min, MAX_POOL_WEIGHT - 1),
            "story.zombiesPerRoom requires buildingWide and a positive integer range")
        validateList(density.outfits, "zombiesPerRoom.outfits", function(entry)
            assert(type(entry) == "table" and isString(entry.outfit), "room zombie outfit must be a string")
            assert(entry.female == nil or isInteger(entry.female, 0, 100), "room zombie female must be a percentage")
        end)
        assert(#density.outfits > 0, "story.zombiesPerRoom requires at least one outfit")
    end
    if definition.adjacent ~= nil then validateRooms(definition.adjacent, "adjacent") end
    assert(definition.adjacentShop == nil or type(definition.adjacentShop) == "boolean",
        "story.adjacentShop must be a boolean")
    assert(definition.fits == nil or type(definition.fits) == "function", "story.fits must be a function")
    assert(definition.minRoomArea == nil or isInteger(definition.minRoomArea, 1, MAX_ANCHOR_AREA),
        "story.minRoomArea must be between 1 and " .. MAX_ANCHOR_AREA)
    assert(definition.minLevel == nil or isInteger(definition.minLevel, -MAX_POOL_WEIGHT, MAX_POOL_WEIGHT),
        "story.minLevel must be an integer")
    local boards, junk = definition.boards, definition.junk
    assert((boards == nil or isInteger(boards, 0, 100)) and (junk == nil or isInteger(junk, 0, 100))
        and (boards or 0) + (junk or 0) <= 100, "story boards and junk must be percentages totaling at most 100")

    local entities, loot = definition.entities, definition.loot
    if entities ~= nil then validateList(entities, "entities", validateEntity) end
    if loot ~= nil then
        validateList(loot, "loot", function(item)
            assert(isString(item), "story loot entries must be Base item names")
        end)
    end

    local story = {
        id = definition.id, weight = definition.weight, rooms = definition.rooms,
        entities = entities or {}, loot = loot or {}, scoped = not definition.buildingWide,
        buildingWide = definition.buildingWide, zombiesPerRoom = density, clearZombies = definition.clearZombies,
        fits = definition.fits, minRoomArea = definition.minRoomArea, minLevel = definition.minLevel,
        adjacent = definition.adjacent, adjacentShop = definition.adjacentShop, boards = boards, junk = junk,
    }
    stories[#stories + 1] = story
    registeredIDs[story.id] = true
    totalWeight = totalWeight + story.weight
    cached, cacheOrder, cacheSlot = {}, {}, 0
    return true
end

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

function M.fitsHouseOrLargeBuilding(signals)
    return fitsHouse(signals) or signals.totalArea >= MAX_HOUSE_AREA
        or signals.roomCount > MAX_HOUSE_ROOMS or signals.maxLevel - signals.minLevel + 1 > MAX_HOUSE_LEVELS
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
    return story.buildingWide or matchesRoom(story, string.lower(room:getName() or ""), room:getArea())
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
        if story.buildingWide then
            eligible = signals.roomCount > 0 and story.fits(signals)
            if eligible then pool.wholeBuilding = true end
        elseif story.scoped or story.fits then
            if not story.fits or story.fits(signals) then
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
