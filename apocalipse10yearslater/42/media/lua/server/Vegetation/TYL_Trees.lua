local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local Cluster = require("Vegetation/TYL_Cluster")
local Erosion = require("Vegetation/TYL_Erosion")

local TYL_ER_Place = Erosion.TYL_ER_Place
local TYL_AddObject = U.TYL_AddObject
local TYL_Clamped = U.TYL_Clamped
local TYL_ClusterChanceGate = Cluster.TYL_ClusterChanceGate
local TYL_DATA = Cfg.TYL_DATA
local TYL_FindNearbyTree = Cluster.TYL_FindNearbyTree
local TYL_InstanceOf = U.TYL_InstanceOf
local TYL_IsObjectBlockingTree = Cluster.TYL_IsObjectBlockingTree
local TYL_Max = U.TYL_Max
local TYL_Random = U.TYL_Random
local TYL_RandomElement = U.TYL_RandomElement
local TYL_Solid = U.TYL_Solid
local TYL_SpreadMinDistance = Cluster.TYL_SpreadMinDistance
local TYL_Sprite = U.TYL_Sprite
local TYL_SquareHasTree = Cluster.TYL_SquareHasTree
local TYL_SquareAt = U.TYL_SquareAt
local TYL_StartsWith = U.TYL_StartsWith
local TYL_TerrainAt = U.TYL_TerrainAt
local TYL_TerrainOf = U.TYL_TerrainOf
local TYL_ToNumber = U.TYL_ToNumber
local TYL_ToString = U.TYL_ToString
local random_instance = U.random_instance

local M = {}

local function TYL_IsLargeTree(tree)
    if not tree or not TYL_InstanceOf(tree, "IsoTree") then
        return false
    end

    if tree.getSize then
        local size = tree:getSize()

        if size and size >= 3 then
            return true
        end
    end

    local sprite = tree:getSprite()

    if sprite then
        local spriteName = sprite:getName()

        if
            spriteName
            and (TYL_StartsWith(spriteName, "e_virginiapine") or TYL_ToString(spriteName):lower():find("jumbo", 1, true))
        then
            return true
        end
    end

    return false
end

local function TYL_IsLargeTreeAreaBlocked(square, radius, px, py, pz)
    if not square then
        return true
    end

    radius = TYL_ToNumber(radius) or 2

    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()

    for offsetX = -radius, radius do
        for offsetY = -radius, radius do
            local tx = x + offsetX
            local ty = y + offsetY
            local targetSquare = TYL_SquareAt(tx, ty, z)

            if targetSquare and TYL_IsObjectBlockingTree(targetSquare, tx, ty, z) then
                return true
            end
        end
    end

    return false
end

local function TYL_IsTreeSpawnSquareValid(square, largeTree, px, py, pz, clearanceRadius)
    if not square then
        return false
    end

    local solid

    if px then
        solid = TYL_Solid(TYL_TerrainAt(square, px, py, pz))
    else
        solid = TYL_Solid(TYL_TerrainOf(square))
    end

    if not solid then
        return false
    end

    if TYL_IsObjectBlockingTree(square, px, py, pz) then
        return false
    end

    if largeTree then
        if TYL_IsLargeTreeAreaBlocked(square, clearanceRadius or 2, px, py, pz) then
            return false
        end
    end

    return true
end

local function TYL_GetTreeClusterRadius(tree, cc)
    local base = TYL_Clamped(cc and cc.size, 1, 8, 3)

    if TYL_IsLargeTree(tree) then
        return TYL_Random(random_instance, base + 2, base + 5)
    end

    return TYL_Random(random_instance, TYL_Max(1, base - 1), base + 1)
end

local function TYL_FindTreeClusterSource(square, px, py, pz)
    local nearbyTree, treeX, treeY, treeZ = TYL_FindNearbyTree(square, 6, px, py, pz)

    if not nearbyTree then
        return nil
    end

    return nearbyTree, treeX, treeY, treeZ
end

local function TYL_SpawnTree(square, sourceTree, px, py, pz)
    if not square then
        return false
    end

    local cell = (TYL_C.cell or TYL_C.apiCell())

    if not cell or TYL_SquareHasTree(square, px, py, pz) then
        return false
    end

    local familyRoll = TYL_Random(random_instance, 1, 5)
    local family = "base"
    local pool = TYL_DATA.trees
    if familyRoll == 2 then
        family = "JUMBO"
    elseif familyRoll == 3 then
        family = "JUMBOXL"
        pool = TYL_DATA.treesJumboXL
    elseif familyRoll == 4 then
        family = "JUMBOXXL"
        pool = TYL_DATA.treesJumboXXL
    end

    local randomTree = TYL_RandomElement(pool)
    if not randomTree then return false end

    local treeSprite = TYL_Sprite(randomTree)
    if not treeSprite then return false end

    local largeTree = family ~= "base" or (sourceTree and TYL_IsLargeTree(sourceTree)) or false
    local clearanceRadius = family == "JUMBOXXL" and 3 or 2

    if not TYL_IsTreeSpawnSquareValid(square, largeTree, px, py, pz, clearanceRadius) then
        return false
    end

    local tx, ty, tz = px or square:getX(), py or square:getY(), pz or square:getZ()
    if TYL_C.isSand and TYL_C.isSand(square, tx, ty, tz) then
        return false
    end
    local tr = TYL_TerrainAt(square, tx, ty, tz)
    if not (tr and tr.natural) then
        local onBlend = TYL_C.blendOnBlend
        if not (onBlend and onBlend(square, tx, ty, tz, 1.0)) then
            return false
        end
    end

    local candidate = IsoTree.new(square, treeSprite)
    if not candidate then return false end

    if family == "JUMBOXL" or family == "JUMBOXXL" then
        if candidate.initTree then pcall(candidate.initTree, candidate) end
        local md = candidate:getModData()
        md.TYLTree = true
        md.TYLStaticTree = true
        md.TYLTreeFamily = family
        local holdOn, added = TYL_C.holdOn, false
        TYL_C.holdOn = false
        local okAdd = pcall(function() added = TYL_AddObject(square, candidate, px, py, pz) end)
        TYL_C.holdOn = holdOn
        if not okAdd or not added then return false end
        U.TYL_Tx(candidate)
        U.TYL_TxMd(candidate)
        return true
    end

    local options = nil
    if family == "JUMBO" then
        options = { stage = TYL_Random(random_instance, 4, 6), family = "JUMBO" }
    end
    local managedTree = TYL_ER_Place(square, candidate, "tree", px, py, pz, options)
    if not managedTree then return false end

    U.TYL_Tx(managedTree)
    U.TYL_TxMd(managedTree)

    return true
end

local function TYL_SpawnTreeCluster(square, cfg, px, py, pz)
    if not square then
        return false
    end

    if not TYL_ClusterChanceGate(cfg.clusters.trees) then
        return false
    end

    local treeMinDist = TYL_SpreadMinDistance(cfg.clusters.trees)

    local sourceTree, srcX, srcY, srcZ = TYL_FindTreeClusterSource(square, px, py, pz)

    if not sourceTree then
        return false
    end

    local sourceSquare = sourceTree:getSquare()

    if not sourceSquare then
        return false
    end

    local cell = (TYL_C.cell or TYL_C.apiCell())

    if not cell then
        return false
    end

    local sourceIsLarge = TYL_IsLargeTree(sourceTree)

    local radius = TYL_GetTreeClusterRadius(sourceTree, cfg.clusters.trees)

    local attempts

    if sourceIsLarge then
        attempts = TYL_Random(random_instance, 1, 2)
    else
        attempts = TYL_Random(random_instance, 2, 4)
    end

    local sourceX = srcX or sourceSquare:getX()

    local sourceY = srcY or sourceSquare:getY()

    local sourceZ = srcZ or sourceSquare:getZ()

    for i = 1, attempts do
        local offsetX = TYL_Random(random_instance, -radius, radius)

        local offsetY = TYL_Random(random_instance, -radius, radius)

        if offsetX ~= 0 or offsetY ~= 0 then
            local tx = sourceX + offsetX
            local ty = sourceY + offsetY
            local targetSquare = TYL_SquareAt(tx, ty, sourceZ)

            if targetSquare then
                local tt = TYL_TerrainAt(targetSquare, tx, ty, sourceZ)

                if tt.name then
                    if
                        tt.natural
                        and not TYL_SquareHasTree(targetSquare, tx, ty, sourceZ)
                        and not (treeMinDist > 1 and TYL_FindNearbyTree(targetSquare, treeMinDist - 1, tx, ty, sourceZ))
                    then
                        local newTree = TYL_SpawnTree(targetSquare, sourceTree, tx, ty, sourceZ)

                        if newTree then
                            break
                        end
                    end
                end
            end
        end
    end

    return true
end

M.TYL_SpawnTree = TYL_SpawnTree
M.TYL_SpawnTreeCluster = TYL_SpawnTreeCluster

return M
