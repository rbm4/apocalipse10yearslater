local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local Cluster = require("Vegetation/TYL_Cluster")
local Erosion = require("Vegetation/TYL_Erosion")

local TYL_ER_Place = Erosion.TYL_ER_Place
local TYL_Clamped = U.TYL_Clamped
local TYL_ClusterChanceGate = Cluster.TYL_ClusterChanceGate
local TYL_DATA = Cfg.TYL_DATA
local TYL_FindNearbyBush = Cluster.TYL_FindNearbyBush
local TYL_IsObjectBlockingTree = Cluster.TYL_IsObjectBlockingTree
local TYL_IsRoofSquare = Cluster.TYL_IsRoofSquare
local TYL_Max = U.TYL_Max
local TYL_Random = U.TYL_Random
local TYL_RandomElement = U.TYL_RandomElement
local TYL_SpreadMinDistance = Cluster.TYL_SpreadMinDistance
local TYL_Sprite = U.TYL_Sprite
local TYL_SquareAt = U.TYL_SquareAt
local TYL_SquareHasBush = Cluster.TYL_SquareHasBush
local TYL_StartsWith = U.TYL_StartsWith
local TYL_TerrainAt = U.TYL_TerrainAt
local TYL_TerrainOf = U.TYL_TerrainOf
local TYL_ZInVerticalRange = U.TYL_ZInVerticalRange
local TYL_HasRoom = U.TYL_HasRoom
local TYL_Outside = U.TYL_Outside
local TYL_Solid = U.TYL_Solid
local TYL_ToNumber = U.TYL_ToNumber
local TYL_ToString = U.TYL_ToString
local random_instance = U.random_instance

local M = {}

local function TYL_GetBushClusterRadius(cc)
    local base = TYL_Clamped(cc and cc.size, 1, 8, 3)

    return TYL_Random(random_instance, TYL_Max(1, base - 1), base)
end

local function TYL_FindBushClusterSource(square, px, py, pz)
    return TYL_FindNearbyBush(square, 4, px, py, pz)
end

local function TYL_SpawnBush(square, px, py, pz)
    if not square then
        return false
    end

    local currentFloorTile

    if px then
        currentFloorTile = TYL_TerrainAt(square, px, py, pz).name
    else
        currentFloorTile = TYL_TerrainOf(square).name
    end

    if not currentFloorTile then
        return false
    end

    local tr = px and TYL_TerrainAt(square, px, py, pz) or TYL_TerrainOf(square)
    local isHard = tr and not tr.natural
    if not isHard and not tr then
        isHard = (pz or square:getZ()) > 0 or TYL_IsRoofSquare(square, px, py, pz)
    end
    if isHard then
        local onBlend = TYL_C.blendOnBlend
        local x, y, z = px or square:getX(), py or square:getY(), pz or square:getZ()
        local md = square:hasModData() and square:getModData() or nil
        local painted = md ~= nil and not md.TYLBCLEAN and (md.TYLBFULL or md.TYLBBLEND or md.TYLBFLOOR)
        if not painted and not (onBlend and onBlend(square, x, y, z, 0.5)) then
            return false
        end
    end

    if TYL_SquareHasBush(square, px, py, pz) then
        return false
    end

    local randomBush = TYL_RandomElement(TYL_DATA.bushes)

    if not randomBush then
        return false
    end

    local bushSprite = TYL_Sprite(randomBush)

    if not bushSprite then
        return false
    end

    if TYL_IsObjectBlockingTree(square, px, py, pz) then
        return false
    end

    if TYL_C.vegBlocked and TYL_C.vegBlocked(square, randomBush, px, py, pz) then
        return false
    end

    local candidate = IsoObject.new((TYL_C.cell or TYL_C.apiCell()), square, randomBush)

    if not candidate then
        return false
    end

    local managedBush = TYL_ER_Place(square, candidate, "bush", px, py, pz)
    if not managedBush then return false end

    U.TYL_Tx(managedBush)
    U.TYL_TxMd(managedBush)

    return true
end

local function TYL_SpawnBushCluster(square, cfg, px, py, pz)
    if not square then
        return false
    end

    if not TYL_ClusterChanceGate(cfg.clusters.bushes) then
        return false
    end

    local bushMinDist = TYL_SpreadMinDistance(cfg.clusters.bushes)

    local sourceBush, srcX, srcY, srcZ = TYL_FindBushClusterSource(square, px, py, pz)

    if not sourceBush then
        return false
    end

    local cell = (TYL_C.cell or TYL_C.apiCell())

    if not cell then
        return false
    end

    local sourceSquare = sourceBush:getSquare()

    if not sourceSquare then
        return false
    end

    local radius = TYL_GetBushClusterRadius(cfg.clusters.bushes)

    local attempts = TYL_Random(random_instance, 2, 4)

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
                        and not TYL_SquareHasBush(targetSquare, tx, ty, sourceZ)
                        and not TYL_IsObjectBlockingTree(targetSquare, tx, ty, sourceZ)
                        and not TYL_FindNearbyBush(targetSquare, bushMinDist - 1, tx, ty, sourceZ)
                    then
                        TYL_SpawnBush(targetSquare, tx, ty, sourceZ)
                    end
                end
            end
        end
    end

    return true
end

local function TYL_SpawnBushIndoorRoof(square, cfg, px, py, pz)
    if not square or not cfg or not cfg.bushesIndoor then
        return false
    end

    local z = pz or square:getZ()

    if not TYL_ZInVerticalRange(z, TYL_DATA.BUSH_MAX_Z) then
        return false
    end

    local isRoof = TYL_IsRoofSquare(square, px, py, pz)

    if not isRoof then
        local x = px or square:getX()
        local y = py or square:getY()
        local t = TYL_TerrainAt(square, x, y, z)

        if TYL_Outside(t) or not TYL_HasRoom(t) then
            return false
        end

        if not TYL_Solid(t) or not t.hasFloor then
            return false
        end
    end

    local md = square:hasModData() and square:getModData() or nil
    local onBlend = TYL_C.blendOnBlend
    local bx, by = px or square:getX(), py or square:getY()
    local hasBlend = md ~= nil and not md.TYLBCLEAN and (md.TYLBFULL or md.TYLBBLEND or md.TYLBFLOOR) and true or false
    if not hasBlend and not (onBlend and onBlend(square, bx, by, z, 0.5)) then
        return false
    end

    if TYL_IsObjectBlockingTree(square, px, py, pz) then
        return false
    end

    if TYL_FindNearbyBush(square, TYL_SpreadMinDistance(cfg.clusters.bushes) - 1, px, py, pz) then
        return false
    end

    return TYL_SpawnBush(square, px, py, pz)
end

M.TYL_SpawnBush = TYL_SpawnBush
M.TYL_SpawnBushCluster = TYL_SpawnBushCluster
M.TYL_SpawnBushIndoorRoof = TYL_SpawnBushIndoorRoof

return M
