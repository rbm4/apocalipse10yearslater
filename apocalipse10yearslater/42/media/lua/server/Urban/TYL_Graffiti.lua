local C = require("Core/TYL_Cache")
local U = require("Core/TYL_Utils")
local NativeSync = require("Core/TYL_NativeSync")
local SurvivorBuildings = require("Core/TYL_SurvivorBuildings")

local M = {}
local TAG = "TYLGraffitiV1"
local PREFIX = "overlay_graffiti_wall_01_"
local flag = IsoFlagType

-- Designs list their sprite pieces in screen order, from left to right.
local north = {north = true, dx = 1, dy = 0, wall = flag.WallN, door = flag.DoorWallN,
    window = flag.WindowN, fence = flag.HoppableN, attachment = flag.attachedN,
    designs = {{103}, {21, 22, 23}, {24, 25, 26}, {32, 33, 34}}}
local west = {north = false, dx = 0, dy = -1, wall = flag.WallW, door = flag.DoorWallW,
    window = flag.WindowW, fence = flag.HoppableW, attachment = flag.attachedW,
    designs = {{10}, {0, 1, 2}, {6, 7}, {11, 12, 13}}}

local function wallAt(square, face)
    local props = square:getProperties()
    if not props:has(face.wall) or props:has(flag.WallNW) or props:has(face.door)
        or props:has(face.window) or props:has(face.fence) then return end
    local wall = square:getWall(face.north)
    if wall and wall:getProperties():has(face.wall) then return wall end
end

local function claimed(square)
    return isServer() and SafeHouse.getSafeHouse(square) ~= nil
end

local function alreadyDecoratedOrKidsRoom(square)
    local room = square:getRoomDef()
    return (room and room:isKidsRoom()) or square:haveGraffiti()
end

function M.needsWork(square, cfg)
    if cfg.graffitiPercentage <= 0 then return false end
    if square:hasModData() and square:getModData()[TAG] then return false end
    return (wallAt(square, north) ~= nil or wallAt(square, west) ~= nil) and not claimed(square)
end

local function footprint(face, design, building, outside, x, y, z)
    local parts = {}
    for i, id in ipairs(design) do
        local partX, partY = x + (i - 1) * face.dx, y + (i - 1) * face.dy
        local square = U.TYL_SquareAt(partX, partY, z)
        if not square then
            return nil, NativeSync.isSnapshot() or not C.cell:getChunkForGridSquare(partX, partY, z)
        end
        if not square:getFloor() or square:getBuildingDef() ~= building or square:isOutside() ~= outside
            or claimed(square) or alreadyDecoratedOrKidsRoom(square) then return end
        local wall = wallAt(square, face)
        local sprite = U.TYL_Sprite(PREFIX .. id)
        if not wall or not sprite then return end
        local props = sprite:getProperties()
        if not props:has(flag.WallOverlay) or not props:has(face.attachment) then return end
        if not U.TYL_CanEditAt(partX, partY, z) then return nil, true end
        parts[i] = {square = square, wall = wall, sprite = sprite, x = partX, y = partY,
            index = wall:getAttachedAnimSpriteCount()}
    end
    return parts
end

local function attach(parts, z)
    local ok, err = pcall(function()
        for _, part in ipairs(parts) do
            part.wall:addAttachedAnimSprite(part.sprite)
            assert(part.wall:isAttachedAnimSprite(part.sprite), "graffiti sprite was not attached")
        end
    end)
    if not ok then
        for _, part in ipairs(parts) do
            if part.wall:getAttachedAnimSpriteCount() > part.index then
                part.wall:RemoveAttachedAnim(part.index)
            end
        end
        error(err, 0)
    end

    for _, part in ipairs(parts) do
        part.square:getModData()[TAG] = true
        U.TYL_RecordEdit(part.x, part.y, z)
        NativeSync.sprite(part.wall)
    end
end

function M.apply(square, cfg, x, y, z)
    if not M.needsWork(square, cfg) or not U.TYL_CanEditAt(x, y, z) then return end
    if alreadyDecoratedOrKidsRoom(square) then
        square:getModData()[TAG] = true
        return
    end
    local building = square:getBuildingDef()
    local chance = cfg.graffitiPercentage
    if SurvivorBuildings.hasBuildingWideEffects(building) then chance = math.min(100, chance * 2) end

    local face = wallAt(square, north) and north or west
    local seed = 1709 + 37 * z + (face.north and 0 or 13)
    if U.TYL_Hash2D(x, y, seed) * 100 < chance then
        local pick = math.floor(U.TYL_Hash2D(y, x, seed + 1) * #face.designs) + 1
        local outside = square:isOutside()
        local parts, deferred = footprint(face, face.designs[pick], building, outside, x, y, z)
        if deferred then return end
        if not parts and pick ~= 1 then
            parts = footprint(face, face.designs[1], building, outside, x, y, z)
        end
        if parts then attach(parts, z) end
    end

    square:getModData()[TAG] = true
end

return M
