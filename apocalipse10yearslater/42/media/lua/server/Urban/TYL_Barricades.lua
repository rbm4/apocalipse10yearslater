local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local NativeSync = require("Core/TYL_NativeSync")
local SurvivorBuildings = require("Core/TYL_SurvivorBuildings")
local U = require("Core/TYL_Utils")
local Cluster = require("Vegetation/TYL_Cluster")

local TYL_AddObject = U.TYL_AddObject
local TYL_DATA = Cfg.TYL_DATA
local TYL_IsRoofSquare = Cluster.TYL_IsRoofSquare
local TYL_DirtyTile = U.TYL_DirtyTile
local TYL_DirtyTileAt = U.TYL_DirtyTileAt
local TYL_Hash2D = U.TYL_Hash2D
local TYL_InstanceOf = U.TYL_InstanceOf
local TYL_NamesAt = U.TYL_NamesAt
local TYL_ObjList = U.TYL_ObjList
local TYL_ObjListAt = U.TYL_ObjListAt
local TYL_Outside = U.TYL_Outside
local TYL_SquareAt = U.TYL_SquareAt
local TYL_SafeRemoveObject = U.TYL_SafeRemoveObject
local TYL_StartsWith = U.TYL_StartsWith
local TYL_TerrainAt = U.TYL_TerrainAt
local TYL_ToNumber = U.TYL_ToNumber
local TYL_ToString = U.TYL_ToString

local M = {}

local TYL_BarPool = nil
-- Even-numbered halves are on the screen-left. Group pairs by the wall
-- edge they follow, as shown in the Simon MD tile sheet.
local simonNorthPairs = { 0, 2, 4, 6, 8, 10, 12, 42, 44, 46, 48, 50, 52, 54 }
local simonWestPairs = { 14, 16, 18, 20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 40 }
local simonPrefix = "barricades_Simon_MD_"

local TYL_BarFilter = {
    strictWhitelist = true,

    whitelistClasses = {
        "IsoDoor",
        "IsoWindow",
    },

    blacklistClasses = {
    },

    blacklistPrefixes = {
        "appliances_",
        "f_bushes",
        "fixtures_counters",
        "fixtures_sinks",
        "fixtures_bedding",
        "fixtures_seating",
        "furniture",
        "industry",
        "location_business",
        "location_community_medical",
        "roofs_",
    },

    whitelistPrefixes = {
        "fencing_",
    },

    furniturePrefixes = {
        "appliances_",
        "furniture",
        "fixtures_bedding",
        "fixtures_seating",
        "fixtures_counters",
        "fixtures_sinks",
        "fixtures_storage",
        "fixtures_shelves",
        "fixtures_tables",
        "fixtures_appliances",
    },
}

local function TYL_BarGetSpriteName(obj)
    if not obj then
        return nil
    end

    if not obj.getSpriteName then
        return nil
    end

    return obj:getSpriteName()
end

local function TYL_BarClassInList(obj, list)
    if not obj then
        return false
    end

    for i = 1, #(list or {}) do
        if TYL_InstanceOf(obj, list[i]) then
            return true
        end
    end

    return false
end

local function TYL_BarNameInList(name, list)
    if not name then
        return false
    end

    for i = 1, #(list or {}) do
        if TYL_StartsWith(name, list[i]) then
            return true
        end
    end

    return false
end

local function TYL_BarSquareHasFurniture(objects, names)
    for i = 1, objects.n do
        if TYL_BarNameInList(names[i], TYL_BarFilter.furniturePrefixes) then
            return true
        end
    end

    return false
end

local function TYL_BarObjectAllowed(obj, name)
    if not obj then
        return false
    end

    if TYL_BarClassInList(obj, TYL_BarFilter.blacklistClasses) then
        return false
    end

    if TYL_BarNameInList(name, TYL_BarFilter.blacklistPrefixes) then
        return false
    end

    if TYL_BarClassInList(obj, TYL_BarFilter.whitelistClasses) then
        return true
    end

    if TYL_BarNameInList(name, TYL_BarFilter.whitelistPrefixes) then
        return true
    end

    if TYL_InstanceOf(obj, "IsoThumpable") then
        if name then
            if string.find(string.lower(name), "garage", 1, true) then
                return true
            end
        end
    end

    if TYL_BarFilter.strictWhitelist then
        return false
    end

    return true
end

local function TYL_BarBuildPool()
    local out = {}

    for _, e in ipairs(TYL_DATA.barricades or {}) do
        if type(e) == "table"
            and type(e[1]) == "string"
            and e[1] ~= ""
            and type(e[2]) == "string"
            and e[2] ~= ""
        then
            out[#out + 1] = e
        end
    end

    return out
end

local function TYL_BarGetPool()
    if not TYL_BarPool then
        TYL_BarPool = TYL_BarBuildPool()
    end

    return TYL_BarPool
end

local function TYL_BarBuildOverPool()
    local out = {}

    for _, name in ipairs(TYL_DATA.overgrown or {}) do
        out[#out + 1] = { name, name, name, name }
    end

    return out
end

local TYL_BarOverPool = nil

local function TYL_BarGetOverPool()
    if not TYL_BarOverPool then
        TYL_BarOverPool = TYL_BarBuildOverPool()
    end

    return TYL_BarOverPool
end

local TYL_BarUsableMemo = {}

local function TYL_BarSpriteUsable(name)
    if type(getSprite) ~= "function" then return true end
    local sprite = getSprite(name)
    if not sprite then return false end
    local props = sprite:getProperties()
    -- Standing zombies treat low hoppable sprites as climbable fences.
    return not props:has(IsoFlagType.HoppableN) and not props:has(IsoFlagType.HoppableW)
end

local function TYL_BarPoolUsable(pool, north)
    local memo = TYL_BarUsableMemo[pool]

    if memo == nil then
        memo = {}
        TYL_BarUsableMemo[pool] = memo
    end

    local slot = north and 2 or 1
    local cached = memo[slot]

    if cached ~= nil then
        return cached
    end

    cached = false

    if type(getSprite) ~= "function" then
        cached = true
    else
        local index = north and 2 or 1

        for i = 1, #pool do
            local candidate = pool[i][index] or pool[i][1]

            if TYL_BarSpriteUsable(candidate) then
                cached = true
                break
            end
        end
    end

    memo[slot] = cached
    return cached
end

local function TYL_BarFloorBlended(square)
    if not square then
        return false
    end

    local modData = nil

    pcall(function()
        modData = square:getModData()
    end)

    if modData
        and (
            modData.TYLBFULL ~= nil
            or modData.TYLBFLOOR ~= nil
        )
    then
        return true
    end

    local floor = nil

    if square.getFloor then
        pcall(function()
            floor = square:getFloor()
        end)
    end

    if not floor then
        return false
    end

    local fsprite = nil

    pcall(function()
        fsprite = floor:getSprite()
    end)

    local fname = nil

    if fsprite then
        pcall(function()
            fname = fsprite:getName()
        end)
    end

    if not fname then
        return false
    end

    local low = string.lower(TYL_ToString(fname))

    return TYL_StartsWith(low, "blends_natural")
        or TYL_StartsWith(low, "floors_exterior_natural_")
end

local TYL_BAR_CARDINAL = {
    { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 },
}

local function TYL_BarOvergrownAllowed(square, cell, building, px, py, pz)
    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()

    if TYL_Outside(TYL_TerrainAt(square, x, y, z)) then
        return true
    end

    if not building then
        return true
    end

    if cell then
        for i = 1, #TYL_BAR_CARDINAL do
            local d = TYL_BAR_CARDINAL[i]
            local n = TYL_SquareAt(x + d[1], y + d[2], z)

            if n then
                if TYL_Outside(TYL_TerrainAt(n, x + d[1], y + d[2], z)) then
                    return true
                end

                local nb = "unset"

                if n.getBuilding then
                    pcall(function()
                        nb = n:getBuilding()
                    end)
                end

                if nb == nil then
                    return true
                end
            end
        end
    end

    return TYL_BarFloorBlended(square)
end

local function TYL_BarIsPackTile(name)
    if not name then
        return false
    end

    return TYL_StartsWith(name, "DylansJunkstacks01_")
        or TYL_StartsWith(name, "DylansJunkstacks02_")
        or TYL_StartsWith(name, "DylansOvergrown01_")
        or TYL_StartsWith(name, simonPrefix)
end

local function TYL_BarAlreadyOn(square, objects, names)
    if not square then
        return false
    end

    for i = 1, objects.n do
        if names[i] and TYL_BarIsPackTile(names[i]) then
            return true
        end
    end

    if square.getSpecialObjects then
        local list = nil

        pcall(function()
            list = square:getSpecialObjects()
        end)

        if list and list.size then
            local count = 0

            pcall(function()
                count = list:size()
            end)

            for i = 0, count - 1 do
                local obj = nil

                pcall(function()
                    obj = list:get(i)
                end)

                local name = TYL_BarGetSpriteName(obj)

                if name and TYL_BarIsPackTile(name) then
                    return true
                end
            end
        end
    end

    return false
end

local function TYL_BarOpening(obj, name)
    if not obj then
        return nil
    end

    if not TYL_BarObjectAllowed(obj, name) then
        return nil
    end

    local door = TYL_InstanceOf(obj, "IsoDoor")
    local window = TYL_InstanceOf(obj, "IsoWindow")

    local garage = false

    if not door and not window and TYL_InstanceOf(obj, "IsoThumpable") then
        if name then
            garage = string.find(string.lower(name), "garage", 1, true) ~= nil
        end
    end

    if not door and not window and not garage and name then
        local low = string.lower(name)

        door = string.find(low, "door", 1, true) ~= nil
        window = not door and string.find(low, "window", 1, true) ~= nil
    end

    if not door and not window and not garage then
        return nil
    end

    local north = true

    if obj.isNorth then
        north = obj:isNorth()
    end

    return { north = north }
end

local function TYL_BarBuildingAt(square, x, y, z)
    local t = TYL_TerrainAt(square, x, y, z)
    local building = t.building

    if building ~= nil then
        return building or nil
    end

    building = nil

    if square.getBuilding then
        pcall(function()
            building = square:getBuilding()
        end)
    end

    if not building then
        local cell = TYL_C.cell or TYL_C.apiCell()

        if cell then
            for ox = -1, 1 do
                for oy = -1, 1 do
                    if ox ~= 0 or oy ~= 0 then
                        local n = TYL_SquareAt(x + ox, y + oy, z)

                        if n and n.getBuilding then
                            pcall(function()
                                building = n:getBuilding()
                            end)

                            if building ~= nil then
                                break
                            end
                        end
                    end
                end

                if building ~= nil then
                    break
                end
            end
        end
    end

    t.building = building or false
    return building
end

local function TYL_BarHasValidFloor(square, x, y, z)
    if not square then
        return false
    end

    if x == nil then
        x = square:getX()
        y = square:getY()
        z = square:getZ()
    end

    local t = TYL_TerrainAt(square, x, y, z)
    local cached = t.barFloor

    if cached ~= nil then
        return cached
    end

    local valid = false

    if t.solid == nil then
        if square.isSolidFloor then
            t.solid = square:isSolidFloor() and true or false
        else
            t.solid = false
        end
    end

    if t.solid then
        if not TYL_IsRoofSquare(square, x, y, z) then
            local fname = t.name

            if not (fname and TYL_StartsWith(string.lower(TYL_ToString(fname)), "roofs_")) then
                if z <= 0 then
                    valid = true
                else
                    valid = t.hasFloor
                end
            end
        end
    end

    t.barFloor = valid
    return valid
end

local function TYL_BarHasRoofPiece(square, x, y, z)
    if not square then
        return false
    end
    if TYL_IsRoofSquare(square, x, y, z) then
        return true
    end
    local objects = TYL_ObjListAt(square, x, y, z)
    local names = TYL_NamesAt(objects)
    for i = 1, objects.n do
        local nm = names[i]
        if nm and string.find(string.lower(TYL_ToString(nm)), "roofs_", 1, true) then
            return true
        end
    end
    return false
end

local function TYL_BarRoofClear(square, x, y, z, north)
    if TYL_BarHasRoofPiece(square, x, y, z) then
        return false
    end
    local ax, ay = x, y - 1
    if not north then
        ax, ay = x - 1, y
    end
    local across = TYL_SquareAt(ax, ay, z)
    if across and TYL_BarHasRoofPiece(across, ax, ay, z) then
        return false
    end
    if z > 0 then
        local room = nil
        pcall(function()
            room = square:getRoom()
        end)
        if room == nil then
            return false
        end
    end
    return true
end

local function TYL_BarPickSprite(pool, x, y, north)
    if not pool or #pool == 0 then
        return nil
    end

    local entry = pool[math.floor(TYL_Hash2D(x, y, 919) * #pool) + 1]

    local index = north and 2 or 1

    local sprite = entry[index] or entry[1]

    if TYL_BarSpriteUsable(sprite) then return sprite end
    for _, e in ipairs(pool) do
        local candidate = e[index] or e[1]
        if TYL_BarSpriteUsable(candidate) then return candidate end
    end
end

local function TYL_BarCreate(square, sprite, north, px, py, pz)
    if not square or not sprite then
        return false, "invalid placement"
    end

    if not TYL_BarHasValidFloor(square, px, py, pz) then
        return false, "no valid floor"
    end

    local cell = TYL_C.cell or TYL_C.apiCell()

    if not cell then
        return false, "cell unavailable"
    end

    if not IsoThumpable or not IsoThumpable.new then
        return false, "IsoThumpable unavailable"
    end

    local obj = nil
    local err = nil

    local props = {
        SpriteName = sprite,
        north = north,
        IsThumpable = true,
        CanPassThrough = false,
        BlockAllTheSquare = false,
        MaxHealth = 500,
        Health = 500,
        ThumpDmg = 5,
        BreakSound = "BreakObject",
    }

    local ok, result = pcall(function()
        return IsoThumpable.new(cell, square, sprite, north, props)
    end)

    if ok and result then
        obj = result
    else
        err = "thumpable5:" .. tostring(result)

        local ok2, result2 = pcall(function()
            return IsoThumpable.new(cell, square, sprite, north)
        end)

        if ok2 and result2 then
            obj = result2
        else
            return false, err .. " thumpable4:" .. tostring(result2)
        end
    end

    if not obj then
        return false, err or "creation failed"
    end

    obj:setIsThumpable(true)
    obj:setCanPassThrough(false)
    -- The opening can mask a full-square object in the zombie collision check.
    obj:setBlockAllTheSquare(false)

    if obj.setMaxHealth then
        pcall(function()
            obj:setMaxHealth(500)
        end)
    end

    if obj.setHealth then
        pcall(function()
            obj:setHealth(500)
        end)
    end

    if obj.setThumpDmg then
        pcall(function()
            obj:setThumpDmg(5)
        end)
    end

    if obj.setBreakSound then
        pcall(function()
            obj:setBreakSound("BreakObject")
        end)
    end

    if obj.setIsDismantable then
        pcall(function()
            obj:setIsDismantable(true)
        end)
    end

    if obj.getProperties then
        pcall(function()
            local tileProps = obj:getProperties()

            if tileProps then
                tileProps:set("CanScrap")
                tileProps:set("ScrapSize", "Large")
                tileProps:set("Material", "MetalScrap")
                tileProps:set("Material2", "SmallMetalPlates")
                tileProps:set("MaterialType", "Metal_Light")
            end
        end)
    end

    if square.RecalcProperties then
        pcall(function()
            square:RecalcProperties()
        end)
    end

    local modData = nil

    pcall(function()
        modData = obj:getModData()
    end)

    if modData then
        modData.TYLBarricade = true
        modData.TYLHealth = 500
        modData.TYLMaxHealth = 500
    end

    return obj
end

local function TYL_BarPlace(square, sprite, north, x, y, z)
    local obj = TYL_BarCreate(square, sprite, north, x, y, z)
    if not obj then return false end
    local ok, added = pcall(TYL_AddObject, square, obj, x, y, z)
    if not ok or not added then return false end
    U.TYL_Tx(obj)
    return true
end

local function simonCompanionSquare(square, outside, north, x, y, z)
    local neighbor = TYL_SquareAt(x, y, z)
    -- Keep both objects in the same chunk so removal can always find the mate.
    if not neighbor or neighbor:getChunk() ~= square:getChunk()
        or neighbor:getRoomIDString() ~= square:getRoomIDString()
        or square:isSomethingTo(neighbor)
        or U.TYL_IsClaimedAt(x, y) or not U.TYL_CanEditAt(x, y, z)
        or not TYL_BarHasValidFloor(neighbor, x, y, z)
        or not TYL_BarRoofClear(neighbor, x, y, z, north) then
        return nil
    end

    local across = TYL_SquareAt(north and x or x - 1, north and y - 1 or y, z)
    if not across or across:getRoomIDString() ~= outside:getRoomIDString() then return nil end

    local wall = neighbor:getWall(north)
    if not wall or neighbor:getWall(not north) or neighbor:isWindowTo(across) or neighbor:isDoorTo(across) then
        return nil
    end
    local floor = neighbor:getFloor()
    local objects = neighbor:getObjects()
    for i = 0, objects:size() - 1 do
        local obj = objects:get(i)
        if obj ~= floor and obj ~= wall then return nil end
    end
    return neighbor
end

local function placeSimonPair(square, opening, north, x, y, z)
    if NativeSync.isSnapshot() or TYL_C.holdOn or not U.TYL_CanEditAt(x, y, z) then return false end
    local outside = opening:getOppositeSquare()
    if not outside then return false end

    -- Screen-right along a north wall is +X. Along a west wall it is -Y.
    local dx, dy = north and 1 or 0, north and 0 or -1
    local nx, ny = x - dx, y - dy
    local neighbor = simonCompanionSquare(square, outside, north, nx, ny, z)
    local anchorIsLeft = false
    if not neighbor then
        nx, ny = x + dx, y + dy
        neighbor = simonCompanionSquare(square, outside, north, nx, ny, z)
        anchorIsLeft = true
    end
    if not neighbor then return false end

    local pairs = north and simonNorthPairs or simonWestPairs
    local start = math.floor(TYL_Hash2D(x, y, 919) * #pairs)
    local anchorSprite, companionSprite
    for i = 0, #pairs - 1 do
        local leftIndex = pairs[(start + i) % #pairs + 1]
        local left, right = simonPrefix .. leftIndex, simonPrefix .. (leftIndex + 1)
        if TYL_BarSpriteUsable(left) and TYL_BarSpriteUsable(right) then
            anchorSprite, companionSprite = left, right
            if not anchorIsLeft then anchorSprite, companionSprite = right, left end
            break
        end
    end
    if not anchorSprite then return false end

    local anchor = TYL_BarCreate(square, anchorSprite, north, x, y, z)
    local companion = TYL_BarCreate(neighbor, companionSprite, north, nx, ny, z)
    if not anchor or not companion then return false end

    local anchorOK, anchorAdded = pcall(TYL_AddObject, square, anchor, x, y, z)
    local companionOK, companionAdded
    if anchorOK and anchorAdded then
        companionOK, companionAdded = pcall(TYL_AddObject, neighbor, companion, nx, ny, z)
    end
    if not companionOK or not companionAdded then
        if companion:getObjectIndex() >= 0 then neighbor:RemoveTileObject(companion, false) end
        if anchor:getObjectIndex() >= 0 then square:RemoveTileObject(anchor, false) end
        return false
    end

    local anchorData, companionData = anchor:getModData(), companion:getModData()
    anchorData.TYLSimonMateX, anchorData.TYLSimonMateY = nx, ny
    companionData.TYLSimonMateX, companionData.TYLSimonMateY = x, y
    U.TYL_Tx(anchor)
    U.TYL_Tx(companion)
    return true
end

local removingSimonMate
local function removeSimonMate(obj)
    if removingSimonMate or not TYL_InstanceOf(obj, "IsoThumpable") or not obj:hasModData() then return end
    local data = obj:getModData()
    local nx, ny = data.TYLSimonMateX, data.TYLSimonMateY
    if not data.TYLBarricade or nx == nil or ny == nil then return end

    local x, y, z = obj:getX(), obj:getY(), obj:getZ()
    -- Use the live cell so scheduled decay's square filter cannot hide the mate.
    local neighbor = obj:getCell():getGridSquare(nx, ny, z)
    if not neighbor then return end
    local objects = neighbor:getObjects()
    for i = 0, objects:size() - 1 do
        local mate = objects:get(i)
        if TYL_InstanceOf(mate, "IsoThumpable") and mate:hasModData() then
            local mateData = mate:getModData()
            if mateData.TYLBarricade and mateData.TYLSimonMateX == x and mateData.TYLSimonMateY == y then
                NativeSync.flushSquare(neighbor)
                removingSimonMate = true
                local ok, err = pcall(neighbor.transmitRemoveItemFromSquare, neighbor, mate, false)
                removingSimonMate = nil
                if not ok then error(err) end
                U.TYL_MarkEditedAt(nx, ny, z)
                return
            end
        end
    end
end

Events.OnObjectAboutToBeRemoved.Add(removeSimonMate)

function M.placeSurvivorBarricade(square, opening, cfg)
    if cfg.viewpointCompatibility or not cfg.zombiesThumpConstruction then return false end
    local x, y, z = square:getX(), square:getY(), square:getZ()
    local north = opening:isNorth()
    local objects = TYL_ObjListAt(square, x, y, z)
    local names = TYL_NamesAt(objects)
    if TYL_BarAlreadyOn(square, objects, names) then
        for i = 1, objects.n do
            local obj = objects[i]
            if TYL_InstanceOf(obj, "IsoThumpable") and obj:isNorth() == north
                and obj:hasModData() and obj:getModData().TYLBarricade == true then
                return true
            end
        end
        return false
    end
    if not TYL_BarRoofClear(square, x, y, z, north) or TYL_BarSquareHasFurniture(objects, names) then
        return false
    end
    local style = TYL_Hash2D(x, y, 4127 + z * 31 + (north and 1 or 0))
    if style < 1 / 3 then return false end
    if style < 2 / 3 and placeSimonPair(square, opening, north, x, y, z) then return true end
    local sprite = TYL_BarPickSprite(TYL_BarGetPool(), x, y, north)
    if not sprite then return false end
    return TYL_BarPlace(square, sprite, north, x, y, z)
end

local function TYL_BarHandleDismantle(player, args)
    if not player or not args then
        return false
    end

    local x = TYL_ToNumber(args.x)
    local y = TYL_ToNumber(args.y)
    local z = TYL_ToNumber(args.z)

    if not x or not y or not z then
        return false
    end

    if player.getX then
        local px = TYL_ToNumber(player:getX())
        local py = TYL_ToNumber(player:getY())
        local pz = TYL_ToNumber(player:getZ())

        if px and py and pz then
            local dx = px - x
            local dy = py - y
            local dz = (pz - z) * 4

            if dx * dx + dy * dy + dz * dz > 36 then
                return false
            end
        end
    end

    local cell = TYL_C.cell or TYL_C.apiCell()

    if not cell then
        return false
    end

    local square = TYL_SquareAt(x, y, z)

    if not square then
        return false
    end

    local target = nil
    local objects = TYL_ObjList(square)

    for i = 1, objects.n do
        local obj = objects[i]
        local md = nil

        pcall(function()
            md = obj:getModData()
        end)

        if md and md.TYLBarricade then
            target = obj
            break
        end
    end

    if not target and square.getSpecialObjects then
        pcall(function()
            local list = square:getSpecialObjects()

            if list and list.size then
                for i = 0, list:size() - 1 do
                    local obj = nil

                    pcall(function()
                        obj = list:get(i)
                    end)

                    local md = nil

                    pcall(function()
                        md = obj:getModData()
                    end)

                    if md and md.TYLBarricade then
                        target = obj
                        break
                    end
                end
            end
        end)
    end

    if not target then
        return false
    end

    if not TYL_SafeRemoveObject(square, target, x, y, z) then
        return false
    end

    local pieces = 2

    if type(ZombRand) == "function" then
        pieces = 2 + (TYL_ToNumber(ZombRand(3)) or 0)
    end

    local dropped = 0

    if type(instanceItem) == "function" and square.AddWorldInventoryItem then
        for _ = 1, pieces do
            pcall(function()
                local item = instanceItem("Base.ScrapMetal")

                if item then
                    local okW = pcall(function()
                        square:AddWorldInventoryItem(item, ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0.0, true)
                    end)
                    if not okW then
                        square:AddWorldInventoryItem(item, 0.5, 0.5, 0.0)
                    end
                    dropped = dropped + 1
                end
            end)
        end
    end

    if dropped == 0 and player.getInventory then
        for _ = 1, pieces do
            pcall(function()
                player:getInventory():AddItem("Base.ScrapMetal")
            end)
        end
    end

    TYL_DirtyTileAt(x, y, z)

    return true
end

local function TYL_ProcessSquareBarricades(square, cfg, px, py, pz, storyOpening)
    if not square or not cfg or cfg.viewpointCompatibility then
        return
    end

    local percentage = TYL_ToNumber(cfg.barricadedHousePercentage) or 0

    local pool = TYL_BarGetPool()

    if #pool == 0 then
        return
    end

    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()

    local objects = TYL_ObjListAt(square, x, y, z)

    if objects.n == 0 then
        return
    end

    local names = TYL_NamesAt(objects)

    local opening = nil

    for i = 1, objects.n do
        if not storyOpening or objects[i] == storyOpening then
            opening = TYL_BarOpening(objects[i], names[i])
        end

        if opening then
            break
        end
    end

    if not opening then
        return
    end

    local cell = TYL_C.cell or TYL_C.apiCell()

    local building = TYL_BarBuildingAt(square, x, y, z)
    local definition = square:getBuildingDef() or (building and building:getDef())
    if not cfg.forceSurvivorBarricades or not (storyOpening or SurvivorBuildings.hasBuildingWideEffects(definition)) then
        if percentage <= 0 then return end
        if building and building.getId then
            local bid = building:getId()
            if TYL_Hash2D(bid, bid * 31, 911) * 100 >= percentage then return end
        end
    end

    local openingPct = TYL_ToNumber(cfg.barricadeOpeningPercentage)

    if openingPct == nil then
        openingPct = 100
    end

    if not (storyOpening and cfg.forceSurvivorBarricades)
        and (openingPct <= 0 or TYL_Hash2D(x, y, 913) * 100 >= openingPct) then
        return
    end

    -- The house barricade can add networked loot and modify an adjacent opening.
    if NativeSync.isSnapshot() then return "deferred" end

    if TYL_BarAlreadyOn(square, objects, names) then
        return
    end

    if not TYL_BarHasValidFloor(square, x, y, z) then
        return
    end

    if not TYL_BarRoofClear(square, x, y, z, opening.north) then
        return
    end

    if TYL_BarSquareHasFurniture(objects, names) then
        return
    end

    local overgrown = TYL_BarOvergrownAllowed(square, cell, building, x, y, z)

    local overPool = TYL_BarGetOverPool()

    local overUsable = #overPool > 0
        and TYL_BarPoolUsable(overPool, opening.north)

    local junkUsable = TYL_BarPoolUsable(pool, opening.north)

    local pickPool

    if overgrown then
        pickPool = (overUsable and overPool)
            or (junkUsable and pool)
            or overPool
    else
        pickPool = (junkUsable and pool)
            or (overUsable and overPool)
            or pool
    end

    local sprite = TYL_BarPickSprite(pickPool, x, y, opening.north)

    if not sprite then
        return
    end

    TYL_BarPlace(square, sprite, opening.north, x, y, z)
end

M.TYL_ProcessSquareBarricades = TYL_ProcessSquareBarricades

M.TYL_BarHandleDismantle = TYL_BarHandleDismantle

return M
