local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local Cluster = require("Vegetation/TYL_Cluster")

local TYL_Clamped = U.TYL_Clamped
local TYL_ClusterChanceGate = Cluster.TYL_ClusterChanceGate
local TYL_ClusterRadius = Cluster.TYL_ClusterRadius
local TYL_DATA = Cfg.TYL_DATA
local TYL_Min = U.TYL_Min
local TYL_PlaceObject = U.TYL_PlaceObject
local TYL_Random = U.TYL_Random
local TYL_RandomElement = U.TYL_RandomElement
local TYL_SpawnCluster = Cluster.TYL_SpawnCluster
local TYL_SquareAt = U.TYL_SquareAt
local TYL_SquareHasTree = Cluster.TYL_SquareHasTree
local TYL_Solid = U.TYL_Solid
local TYL_StartsWith = U.TYL_StartsWith
local TYL_TerrainAt = U.TYL_TerrainAt
local random_instance = U.random_instance

local M = {}

local function TYL_SpawnTrashCluster(square, cfg, px, py, pz)
    if cfg and not TYL_ClusterChanceGate(cfg.clusters.trash) then
        return
    end

    local trashCluster = cfg and cfg.clusters and cfg.clusters.trash
    local trashSize = TYL_Clamped(trashCluster and trashCluster.size, 1, 8, 3)

    local trashRadiusProxy = {
        size = trashSize - 1,
        shape = trashCluster and trashCluster.shape,
    }

    TYL_SpawnCluster(
        square,
        TYL_DATA.trash,
        TYL_Random(random_instance, 2, 2 + trashSize),
        TYL_ClusterRadius(trashRadiusProxy),
        false,
        px,
        py,
        pz,
        TYL_DATA.junkNoStack
    )
end

local function TYL_SpawnLeafCluster(square, cfg, px, py, pz)
    if not square then
        return
    end

    if cfg and not TYL_ClusterChanceGate(cfg.clusters.floorleaves) then
        return
    end

    local cell = (TYL_C.cell or TYL_C.apiCell())

    if not cell then
        return
    end

    if not TYL_SquareHasTree(square, px, py, pz) then
        return
    end

    local leafSize = TYL_Clamped(cfg.clusters and cfg.clusters.floorleaves and cfg.clusters.floorleaves.size, 1, 8, 3)

    local clusterSize = TYL_Random(random_instance, leafSize, 4 + leafSize)

    local radius = TYL_Min(4, TYL_ClusterRadius(cfg.clusters.floorleaves))

    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()

    for i = 1, clusterSize do
        local offsetX = TYL_Random(random_instance, -radius, radius)
        local offsetY = TYL_Random(random_instance, -radius, radius)

        if offsetX ~= 0 or offsetY ~= 0 then
            local tx = x + offsetX
            local ty = y + offsetY
            local targetSquare = TYL_SquareAt(tx, ty, z)

            if targetSquare then
                local tt = TYL_TerrainAt(targetSquare, tx, ty, z)

                if TYL_Solid(tt) and tt.name and tt.natural then
                    local randomLeaves = TYL_RandomElement(TYL_DATA.floorleaves)

                    if randomLeaves then
                        TYL_PlaceObject(targetSquare, randomLeaves, tx, ty, z)
                    end
                end
            end
        end
    end
end

M.TYL_SpawnLeafCluster = TYL_SpawnLeafCluster
M.TYL_SpawnTrashCluster = TYL_SpawnTrashCluster

return M
