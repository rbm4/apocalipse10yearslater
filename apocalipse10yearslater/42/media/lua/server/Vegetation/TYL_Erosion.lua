local M = {}

local TYL_C = require("Core/TYL_Cache")
local U = require("Core/TYL_Utils")

local TYL_MarkEditedAt = U.TYL_MarkEditedAt
local TYL_InstanceOf = U.TYL_InstanceOf
local TYL_StartsWith = U.TYL_StartsWith
local TYL_ToNumber = U.TYL_ToNumber

local REGION_NATURE = 0
local CATEGORY_TREE = 0
local CATEGORY_BUSH = 1
local warnedUnavailable = false

local function TYL_ER_Category(kind)
    local regions = ErosionRegions
    if not regions or not regions.getCategory then return nil end
    local id = kind == "tree" and CATEGORY_TREE or CATEGORY_BUSH
    local ok, category = pcall(regions.getCategory, REGION_NATURE, id)
    if ok then return category end
    return nil
end

local function TYL_ER_RemoveCandidate(square, obj)
    if not square or not obj then return end
    if square.RemoveTileObject then
        pcall(square.RemoveTileObject, square, obj)
    elseif square.transmitRemoveItemFromSquare then
        pcall(square.transmitRemoveItemFromSquare, square, obj)
    end
end

local function TYL_ER_ValidFinal(obj, kind)
    if not obj then return false end
    if kind == "tree" then return TYL_InstanceOf(obj, "IsoTree") end
    local name = obj.getSpriteName and obj:getSpriteName() or nil
    if not name and obj.getSprite then
        local sprite = obj:getSprite()
        name = sprite and sprite:getName() or nil
    end
    return name ~= nil and TYL_StartsWith(name, "f_bushes_1_")
end

local function TYL_ER_ObjectList(square)
    if not square or not square.getObjects then return nil end
    local ok, objects = pcall(square.getObjects, square)
    if ok then return objects end
    return nil
end

local function TYL_ER_Snapshot(square)
    local seen, objects = {}, TYL_ER_ObjectList(square)
    if objects then
        for i = 0, objects:size() - 1 do seen[objects:get(i)] = true end
    end
    return seen
end

local function TYL_ER_FinalObject(square, obj, kind, before)
    local objects = TYL_ER_ObjectList(square)
    if objects then
        for i = 0, objects:size() - 1 do
            local current = objects:get(i)
            if current == obj and TYL_ER_ValidFinal(current, kind) then return current end
        end
        for i = 0, objects:size() - 1 do
            local current = objects:get(i)
            if not before[current] and TYL_ER_ValidFinal(current, kind) then return current end
        end
    end
    return nil
end

local function TYL_ER_CategoryData(squareData, kind)
    local regions = squareData and squareData.regions or nil
    if not regions then return nil end
    local wanted = kind == "tree" and CATEGORY_TREE or CATEGORY_BUSH
    for i = regions:size() - 1, 0, -1 do
        local data = regions:get(i)
        local regionId, categoryId = nil, nil
        local ok = pcall(function()
            regionId = data.regionId or data.regionID
            categoryId = data.categoryId or data.categoryID
        end)
        if ok and tonumber(regionId) == REGION_NATURE and tonumber(categoryId) == wanted then
            return data
        end
    end
    return nil
end

local function TYL_ER_Tick()
    local tick = 0
    pcall(function()
        local main = ErosionMain and ErosionMain.getInstance and ErosionMain.getInstance() or nil
        if main and main.getEtick then tick = tonumber(main:getEtick()) or 0 end
    end)
    return tick
end

function M.TYL_ER_ClaimExisting(square, obj, kind, px, py, pz, options)
    if not square or not obj or (kind ~= "tree" and kind ~= "bush") then return nil end
    if not U.TYL_CanEditAt(px or square:getX(), py or square:getY(), pz or square:getZ()) then return nil end

    local category = TYL_ER_Category(kind)
    if not category or not category.replaceExistingObject or not category.update
        or not square.getErosionData or not square.getChunk then
        if not warnedUnavailable then
            warnedUnavailable = true
            print("TYL: vanilla erosion API unavailable; TYL trees and bushes will not be spawned")
        end
        return nil
    end

    local squareData, chunk, chunkData = nil, nil, nil
    local okData = pcall(function()
        squareData = square:getErosionData()
        chunk = square:getChunk()
        chunkData = chunk and chunk:getErosionData() or nil
    end)
    if not okData or not squareData or not chunkData then return nil end

    local before = TYL_ER_Snapshot(square)
    local outside = false
    if square.isOutside then
        local okOutside, value = pcall(square.isOutside, square)
        outside = okOutside and value == true
    end
    local okClaim, claimed = pcall(category.replaceExistingObject, category,
        square, squareData, chunkData, outside, false)
    if not okClaim or claimed ~= true then
        TYL_C.stats.erosionRejected = (TYL_C.stats.erosionRejected or 0) + 1
        return nil
    end

    local categoryData = TYL_ER_CategoryData(squareData, kind)
    if categoryData and kind == "tree" and options and options.stage then
        local stage = TYL_ToNumber(options.stage)
        if stage and stage >= 0 and stage <= 5 then
            pcall(function()
                categoryData.maxStage = stage
                categoryData.stage = stage
                categoryData.spawnTime = 0
                categoryData.dispSeason = -1
            end)
        end
    end
    local okUpdate = categoryData and pcall(category.update, category,
        square, squareData, categoryData, chunkData, TYL_ER_Tick())
    if not okUpdate then
        TYL_C.stats.erosionRejected = (TYL_C.stats.erosionRejected or 0) + 1
        return nil
    end

    local managed = TYL_ER_FinalObject(square, obj, kind, before)
    if not TYL_ER_ValidFinal(managed, kind) then
        TYL_C.stats.erosionRejected = (TYL_C.stats.erosionRejected or 0) + 1
        return nil
    end

    local md = managed:getModData()
    md.TYLER = true
    if kind == "tree" then
        md.TYLTree = true
        if options and options.family then md.TYLTreeFamily = options.family end
    else
        md.TYLBush = true
    end
    local x, y, z = px or square:getX(), py or square:getY(), pz or square:getZ()
    TYL_MarkEditedAt(x, y, z)
    TYL_C.stats.erosionClaimed = (TYL_C.stats.erosionClaimed or 0) + 1
    return managed
end

function M.TYL_ER_Place(square, obj, kind, px, py, pz, options)
    if not square or not obj then return nil end
    if not U.TYL_CanEditAt(px or square:getX(), py or square:getY(), pz or square:getZ()) then return nil end
    if isServer() then
        -- Erosion adoption can replace existing objects without emitting removal packets.
        local md = obj:getModData()
        if kind == "tree" then
            md.TYLTree = true
            if options and options.family then md.TYLTreeFamily = options.family end
        else
            md.TYLBush = true
        end
        if U.TYL_AddObject(square, obj, px, py, pz) then return obj end
        return nil
    end

    local okAdd = square.AddTileObject and pcall(square.AddTileObject, square, obj)
    if not okAdd then return nil end

    local managed = M.TYL_ER_ClaimExisting(square, obj, kind, px, py, pz, options)
    if not managed then
        TYL_ER_RemoveCandidate(square, obj)
        return nil
    end

    TYL_C.spawnedObjects = TYL_C.spawnedObjects + 1
    local onPlaced = TYL_C.onPlaced
    if onPlaced then pcall(onPlaced, square, managed) end
    local odTouch = TYL_C.odTouch
    if odTouch then pcall(odTouch, square, managed) end
    return managed
end

M._Category = TYL_ER_Category
M.REGION_NATURE = REGION_NATURE
M.CATEGORY_TREE = CATEGORY_TREE
M.CATEGORY_BUSH = CATEGORY_BUSH

return M
