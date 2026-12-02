local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local Cluster = require("Vegetation/TYL_Cluster")
local VB = require("Vegetation/TYL_VegetationBlend")

local TYL_Abs = U.TYL_Abs
local TYL_B_OnVegetationChanged = VB.TYL_B_OnVegetationChanged
local TYL_Clamped = U.TYL_Clamped
local TYL_ClusterChanceGate = Cluster.TYL_ClusterChanceGate
local TYL_ClusterFalloff = Cluster.TYL_ClusterFalloff
local TYL_ClusterRadius = Cluster.TYL_ClusterRadius
local TYL_DATA = Cfg.TYL_DATA
local TYL_GrassSeamlessFactor = Cluster.TYL_GrassSeamlessFactor
local TYL_HasNaturalEdgeNear = Cluster.TYL_HasNaturalEdgeNear
local TYL_HasRoom = U.TYL_HasRoom
local TYL_IsRoadOn = U.TYL_IsRoadOn
local TYL_Max = U.TYL_Max
local TYL_Min = U.TYL_Min
local TYL_PatchNoise = Cluster.TYL_PatchNoise
local TYL_PlaceObject = U.TYL_PlaceObject
local TYL_Random = U.TYL_Random
local TYL_RandomElement = U.TYL_RandomElement
local TYL_SquareAt = U.TYL_SquareAt
local TYL_SquareHasCrackOverlay = Cluster.TYL_SquareHasCrackOverlay
local TYL_SquareHasGroundCover = Cluster.TYL_SquareHasGroundCover
local TYL_TerrainAt = U.TYL_TerrainAt
local TYL_ToNumber = U.TYL_ToNumber
local random_instance = U.random_instance

local M = {}

local function TYL_SpawnRoadEdgeCluster(square, cfg, spriteList, basePercentage, px, py, pz)
    if not square or not cfg or not spriteList then
        return
    end

    if not cfg.enableRoadGrowth then
        return
    end

    basePercentage = TYL_ToNumber(basePercentage) or 0

    if basePercentage <= 0 then
        return
    end

    if not TYL_ClusterChanceGate(cfg.clusters.road) then
        return
    end

    local centerX = px or square:getX()
    local centerY = py or square:getY()
    local z = pz or square:getZ()

    if not TYL_HasNaturalEdgeNear(square, centerX, centerY, z) then
        return
    end

    local cell = (TYL_C.cell or TYL_C.apiCell())

    if not cell then
        return
    end

    local road = cfg.clusters.road

    local radius = TYL_Min(3, TYL_ClusterRadius(road))

    local dropoff = TYL_Clamped(cfg.roadClusterDropoffPercentage, 0, 100, 60) / 100

    local grassFill = basePercentage * TYL_GrassSeamlessFactor(road)

    local shape = TYL_Clamped(road.shape, 0, 100, 50)
    local ditherRange = 0.15 + (0.35 * (shape / 100))

    for offsetX = -radius, radius do
        for offsetY = -radius, radius do
            local dist = TYL_Max(TYL_Abs(offsetX), TYL_Abs(offsetY))

            local decay = dropoff ^ dist

            local tx = centerX + offsetX
            local ty = centerY + offsetY
            local targetSquare = TYL_SquareAt(tx, ty, z)

            local tt = targetSquare and TYL_TerrainAt(targetSquare, tx, ty, z)

            if
                targetSquare
                and U.TYL_CanEditAt(tx, ty, z)
                and not TYL_HasRoom(tt)
                and TYL_IsRoadOn(tt)
                and not TYL_SquareHasGroundCover(targetSquare, tx, ty, z)
            then
                local falloff = TYL_ClusterFalloff(dist + 1, radius + 1)

                if falloff > 0 then
                    local crackBoost = 1

                    if TYL_SquareHasCrackOverlay(targetSquare, tx, ty, z) then
                        crackBoost = 1.5
                    end

                    local patch = TYL_PatchNoise(targetSquare, cfg, tx, ty)

                    local fillChance = grassFill
                        * decay
                        * falloff
                        * crackBoost
                        * patch
                        * (1 - ditherRange + (ditherRange * (TYL_Random(random_instance, 1, 100) / 100)))

                    if fillChance >= TYL_Random(random_instance, 1, 101) then
                        local randomSprite = TYL_RandomElement(spriteList)

                        if randomSprite then
                            if TYL_C.vegGate then
                                local md = targetSquare:getModData()
                                if md and md["TYLBSEED"] ~= true then
                                    md["TYLBSEED"] = true
                                    U.TYL_MarkEditedAt(tx, ty, z)
                                    TYL_B_OnVegetationChanged(tx, ty, z)
                                end
                            end
                            if TYL_PlaceObject(targetSquare, randomSprite, tx, ty, z) then
                                TYL_B_OnVegetationChanged(tx, ty, z)
                            end
                        end
                    end
                end
            end
        end
    end
end

local function TYL_SpawnRoadGrassCluster(square, cfg, px, py, pz)
    TYL_SpawnRoadEdgeCluster(square, cfg, TYL_DATA.grass, TYL_ToNumber(cfg and cfg.grassPercentageOnRoad) or 0, px, py, pz)
end

local function TYL_SpawnRoadCustomGrassCluster(square, cfg, px, py, pz)
    TYL_SpawnRoadEdgeCluster(
        square,
        cfg,
        TYL_DATA.custom_grass,
        TYL_ToNumber(cfg and cfg.customGrassPercentageOnRoad) or 0,
        px,
        py,
        pz
    )
end

M.TYL_SpawnRoadCustomGrassCluster = TYL_SpawnRoadCustomGrassCluster
M.TYL_SpawnRoadGrassCluster = TYL_SpawnRoadGrassCluster

return M
