local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local Cluster = require("Vegetation/TYL_Cluster")
local Bushes = require("Vegetation/TYL_Bushes")

local TYL_Abs = U.TYL_Abs
local TYL_AddTileObject = U.TYL_AddTileObject
local TYL_Clamped = U.TYL_Clamped
local TYL_ClusterChanceGate = Cluster.TYL_ClusterChanceGate
local TYL_ClusterFalloff = Cluster.TYL_ClusterFalloff
local TYL_ClusterRadius = Cluster.TYL_ClusterRadius
local TYL_DATA = Cfg.TYL_DATA
local TYL_FindNearbyBush = Cluster.TYL_FindNearbyBush
local TYL_Floor = U.TYL_Floor
local TYL_GrassSeamlessFactor = Cluster.TYL_GrassSeamlessFactor
local TYL_HasRoom = U.TYL_HasRoom
local TYL_IsNaturalFloor = Cluster.TYL_IsNaturalFloor
local TYL_IsObjectBlockingTree = Cluster.TYL_IsObjectBlockingTree
local TYL_IsRoofSquare = Cluster.TYL_IsRoofSquare
local TYL_InteriorExposed = Cluster.TYL_InteriorExposed
local TYL_SpreadSurfacePatch = Cluster.TYL_SpreadSurfacePatch
local TYL_Max = U.TYL_Max
local TYL_Min = U.TYL_Min
local TYL_ObjList = U.TYL_ObjList
local TYL_ObjListAt = U.TYL_ObjListAt
local TYL_Outside = U.TYL_Outside
local TYL_PlaceObject = U.TYL_PlaceObject
local TYL_Random = U.TYL_Random
local TYL_RandomElement = U.TYL_RandomElement
local TYL_SafeRemoveObject = U.TYL_SafeRemoveObject
local TYL_SpriteOrMissing = U.TYL_SpriteOrMissing
local TYL_SpawnBush = Bushes.TYL_SpawnBush
local TYL_SpreadMinDistance = Cluster.TYL_SpreadMinDistance
local TYL_SquareHasGroundCover = Cluster.TYL_SquareHasGroundCover
local TYL_Solid = U.TYL_Solid
local TYL_SquareAt = U.TYL_SquareAt
local TYL_StartsWith = U.TYL_StartsWith
local TYL_TerrainAt = U.TYL_TerrainAt
local TYL_TerrainOf = U.TYL_TerrainOf
local TYL_ToNumber = U.TYL_ToNumber
local TYL_ToString = U.TYL_ToString
local TYL_ZInVerticalRange = U.TYL_ZInVerticalRange
local random_instance = U.random_instance

local M = {}

local function TYL_RemoveVinesFromBrokenFence(square, px, py, pz)
    if not square then
        return
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end

    for i = objects.n, 1, -1 do
        local obj = objects[i]

        if obj then
            local spriteName = obj:getSpriteName()

            if spriteName and TYL_StartsWith(TYL_ToString(spriteName), "f_wallvines_") then
                TYL_SafeRemoveObject(square, obj, px, py, pz)
            end
        end
    end
end

local function TYL_AddVine(square, spriteName, px, py, pz)
    if not square or not spriteName then
        return
    end

    if not TYL_SpriteOrMissing(spriteName) then
        return
    end

    if TYL_IsRoofSquare(square, px, py, pz) then
        return
    end
    local objects = px and TYL_ObjListAt(square, px, py, pz) or TYL_ObjList(square)
    for i = 1, objects.n do
        local nm = objects[i] and objects[i]:getSpriteName()
        if nm and TYL_StartsWith(TYL_ToString(nm), "roofs_") then
            return
        end
    end

    if TYL_C.vegBlocked and TYL_C.vegBlocked(square, spriteName, px, py, pz) then
        return
    end

    local obj = IsoObject.new((TYL_C.cell or TYL_C.apiCell()), square, spriteName)

    if obj then
        TYL_C.vegGateChecked = obj
        if TYL_AddTileObject(square, obj, px, py, pz) then
            U.TYL_Tx(obj)
            U.TYL_TxMd(obj)
        end
    end
end

local function TYL_IsVineWallBlocked(name)
    if not name then
        return false
    end

    name = TYL_ToString(name)

    local blacklist = TYL_DATA.vineWallBlacklist

    if blacklist then
        for i = 1, #blacklist do
            if TYL_StartsWith(name, blacklist[i]) then
                return true
            end
        end
    end

    return false
end

local function TYL_SquareHasVine(square, px, py, pz)
    if not square then
        return false
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end
    if objects._tylVine ~= nil then
        return objects._tylVine
    end

    for i = 1, objects.n do
        local obj = objects[i]
        if obj then
            local spriteName = obj:getSpriteName()
            if spriteName and TYL_StartsWith(TYL_ToString(spriteName), "f_wallvines_") then
                objects._tylVine = true
                return true
            end
        end
    end

    objects._tylVine = false
    return false
end

local function TYL_GetClimbableWallAbove(square, allowInterior, px, py, pz)
    if not square then
        return nil
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end

    for i = 1, objects.n do
        local obj = objects[i]

        if obj then
            local spriteName = obj:getSpriteName()

            if spriteName then
                spriteName = TYL_ToString(spriteName)

                if
                    TYL_StartsWith(spriteName, "walls_")
                    and not TYL_StartsWith(spriteName, "walls_detailling")
                    and not TYL_StartsWith(spriteName, "walls_exterior_roofs")
                    and not TYL_IsVineWallBlocked(spriteName)
                    and (allowInterior or not TYL_StartsWith(spriteName, "walls_interior"))
                then
                    return obj
                end
            end
        end
    end

    return nil
end

local function TYL_PickWallVineOverlay(obj)
    local textureName = obj:getTextureName()

    if not textureName then
        return nil, false
    end

    local sprite = obj:getSprite()

    if not sprite then
        return nil, false
    end

    local properties = sprite:getProperties()

    if not properties then
        return nil, false
    end

    local propertyNames = properties:getPropertyNames()

    local isLowWall = TYL_StartsWith(textureName, "fixtures_railings") or propertyNames:contains("FenceTypeLow")

    if propertyNames:contains("WallNW") then
        if isLowWall then
            return TYL_DATA.wallNW_low[TYL_Random(random_instance, 1, #TYL_DATA.wallNW_low + 1)], isLowWall
        end

        return TYL_DATA.wallNW[TYL_Random(random_instance, 1, #TYL_DATA.wallNW + 1)], isLowWall
    end

    if
        propertyNames:contains("WallW")
        or propertyNames:contains("WindowW")
        or propertyNames:contains("doorW")
        or propertyNames:contains("DoorWallW")
        or propertyNames:contains("attachedW")
        or propertyNames:contains("WallWTrans")
    then
        if isLowWall then
            return TYL_DATA.wallW_low[TYL_Random(random_instance, 1, #TYL_DATA.wallW_low + 1)], isLowWall
        end

        return TYL_DATA.wallW[TYL_Random(random_instance, 1, #TYL_DATA.wallW + 1)], isLowWall
    end

    if propertyNames:contains("WallN") or propertyNames:contains("WindowN") then
        if isLowWall then
            return TYL_DATA.wallN_low[TYL_Random(random_instance, 1, #TYL_DATA.wallN_low + 1)], isLowWall
        end

        return TYL_DATA.wallN[TYL_Random(random_instance, 1, #TYL_DATA.wallN + 1)], isLowWall
    end

    return nil, isLowWall
end

local function TYL_SpawnRoofSpillCluster(square, cfg, px, py, pz)
    if not square or not cfg then
        return
    end

    local grassPercentage = TYL_ToNumber(cfg.grassPercentage) or 0

    if grassPercentage <= 0 then
        return
    end

    if not TYL_ClusterChanceGate(cfg.clusters.vines) then
        return
    end

    local cell = (TYL_C.cell or TYL_C.apiCell())

    if not cell then
        return
    end

    TYL_SpreadSurfacePatch(square, cfg, "roof", px, py, pz)
end

local function TYL_SpawnVineCluster(square, cfg, px, py, pz)
    if not square or not cfg then
        return
    end

    local vinePercentage = TYL_ToNumber(cfg.vinePercentage) or 0

    local seedChance = vinePercentage * 0.5

    if seedChance <= 0 or seedChance < TYL_Random(random_instance, 1, 101) then
        return
    end

    if not TYL_ClusterChanceGate(cfg.clusters.vines) then
        return
    end

    local cell = (TYL_C.cell or TYL_C.apiCell())

    if not cell then
        return
    end

    local z = pz or square:getZ()

    if not TYL_ZInVerticalRange(z, TYL_DATA.VINE_CLUSTER_MAX_Z) then
        return
    end

    local radius = TYL_ClusterRadius(cfg.clusters.vines)

    local grassPercentage = TYL_ToNumber(cfg.grassPercentage) or 0

    local grassFill = grassPercentage * TYL_GrassSeamlessFactor(cfg.clusters.vines)

    local bushesPercentage = TYL_ToNumber(cfg.bushesPercentage) or 0

    local bushMinDist = TYL_SpreadMinDistance(cfg.clusters.bushes)

    local shape = TYL_Clamped(cfg.clusters.vines.shape, 0, 100, 50)
    local centerX = px or square:getX()
    local centerY = py or square:getY()

    if TYL_Random(random_instance, 1, 100) <= shape then
        centerX = centerX + TYL_Random(random_instance, -1, 1)
        centerY = centerY + TYL_Random(random_instance, -1, 1)
    end

    local ditherRange = 0.15 + (0.35 * (shape / 100))

    local bushesPlaced = 0

    for offsetX = -radius, radius do
        for offsetY = -radius, radius do
            local dist = TYL_Max(TYL_Abs(offsetX), TYL_Abs(offsetY))

            if dist >= 1 then
                local tx = centerX + offsetX
                local ty = centerY + offsetY
                local targetSquare = TYL_SquareAt(tx, ty, z)

                local tt = targetSquare and TYL_TerrainAt(targetSquare, tx, ty, z)

                if
                    targetSquare
                    and not TYL_HasRoom(tt)
                    and TYL_Outside(tt)
                    and TYL_Solid(tt)
                    and not TYL_SquareHasGroundCover(targetSquare, tx, ty, z)
                then
                    local falloff = TYL_ClusterFalloff(dist, radius)

                    if falloff > 0 then
                        local fillChance = grassFill
                            * falloff
                            * (1 - ditherRange + (ditherRange * (TYL_Random(random_instance, 1, 100) / 100)))

                        if fillChance >= TYL_Random(random_instance, 1, 101) then
                            local useLeaves = TYL_Random(random_instance, 1, 100) <= 10
                                and Cluster.TYL_TreeShare(tx, ty, z) > 0

                            local spriteList = TYL_DATA.grass

                            if useLeaves then
                                spriteList = TYL_DATA.floorleaves
                            end

                            local randomSprite = TYL_RandomElement(spriteList)

                            if randomSprite then
                                TYL_PlaceObject(targetSquare, randomSprite, tx, ty, z)
                            end

                            if
                                bushesPlaced < 2
                                and dist <= 2
                                and falloff >= 0.5
                                and TYL_ZInVerticalRange(z, TYL_DATA.BUSH_MAX_Z)
                                and (bushesPercentage * 0.5) >= TYL_Random(random_instance, 1, 101)
                                and not TYL_FindNearbyBush(targetSquare, bushMinDist - 1, tx, ty, z)
                                and not TYL_IsObjectBlockingTree(targetSquare, tx, ty, z)
                                and TYL_IsNaturalFloor(targetSquare, tx, ty, z)
                            then
                                if TYL_SpawnBush(targetSquare, tx, ty, z) then
                                    bushesPlaced = bushesPlaced + 1
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function TYL_SpawnVineIndoorCluster(square, cfg, px, py, pz)
    if not square or not cfg then
        return
    end

    local vinePercentage = TYL_ToNumber(cfg.vinePercentage) or 0

    local seedChance = vinePercentage * 0.5

    if seedChance <= 0 or seedChance < TYL_Random(random_instance, 1, 101) then
        return
    end

    if not TYL_ClusterChanceGate(cfg.clusters.vines) then
        return
    end

    local cell = (TYL_C.cell or TYL_C.apiCell())

    if not cell then
        return
    end

    local z = pz or square:getZ()

    if not TYL_ZInVerticalRange(z, TYL_DATA.VINE_CLUSTER_MAX_Z) then
        return
    end

    TYL_SpreadSurfacePatch(square, cfg, "interior", px, py, z)

    local bushesPercentage = TYL_ToNumber(cfg.bushesPercentage) or 0

    if bushesPercentage > 0 then
        local bushMinDist = TYL_SpreadMinDistance(cfg.clusters.bushes)
        local bushesPlaced = 0
        local centerX = px or square:getX()
        local centerY = py or square:getY()

        for offsetY = -1, 1 do
            for offsetX = -1, 1 do
                if offsetX ~= 0 or offsetY ~= 0 then
                    if
                        bushesPlaced < 2
                        and (bushesPercentage * 0.5) >= TYL_Random(random_instance, 1, 101)
                    then
                        local tx = centerX + offsetX
                        local ty = centerY + offsetY
                        local targetSquare = TYL_SquareAt(tx, ty, z)

                        local tt = targetSquare and TYL_TerrainAt(targetSquare, tx, ty, z)

                        if
                            targetSquare
                            and TYL_HasRoom(tt)
                            and not TYL_Outside(tt)
                            and not TYL_FindNearbyBush(targetSquare, bushMinDist - 1, tx, ty, z)
                            and not TYL_IsObjectBlockingTree(targetSquare, tx, ty, z)
                        then
                            if TYL_SpawnBush(targetSquare, tx, ty, z) then
                                bushesPlaced = bushesPlaced + 1
                            end
                        end
                    end
                end
            end
        end
    end
end

local function TYL_ProcessVine(square, obj, cfg, px, py, pz)
    if not cfg.optimization.vines then
        return
    end

    local z = pz or square:getZ()

    if not TYL_ZInVerticalRange(z, TYL_DATA.VINES_MAX_Z) then
        return
    end

    local terrain

    if px then
        terrain = TYL_TerrainAt(square, px, py, z)
    else
        terrain = TYL_TerrainOf(square)
    end

    local indoor = TYL_HasRoom(terrain)

    if indoor and not TYL_InteriorExposed(square, px, py, z) then
        return
    end

    local textureName = obj:getTextureName()

    if not textureName then
        return
    end

    local valid

    if z == 0 then
        valid = TYL_StartsWith(textureName, "walls_")
            or TYL_StartsWith(textureName, "fixtures_")
            or TYL_StartsWith(textureName, "fencing_")
            or (TYL_StartsWith(textureName, "location_")
                and not TYL_StartsWith(textureName, "walls_detailling"))
    else
        valid = TYL_StartsWith(textureName, "walls_")
            and not TYL_StartsWith(textureName, "walls_detailling")
            and not TYL_StartsWith(textureName, "walls_exterior_roofs")
            and not TYL_StartsWith(textureName, "walls_interior")
    end

    if not valid or TYL_IsVineWallBlocked(textureName) then
        return
    end

    if cfg.vinePercentage < TYL_Random(random_instance, 1, 101) then
        return
    end

    local overlay, isLowWall = TYL_PickWallVineOverlay(obj)

    if not overlay then
        return
    end

    TYL_AddVine(square, overlay, px, py, z)

    if z == 0 then
        if indoor then
            TYL_SpawnVineIndoorCluster(square, cfg, px, py, z)
        else
            TYL_SpawnVineCluster(square, cfg, px, py, z)
        end
    end

    if isLowWall then
        return
    end

    local climbed = false

    local climbChance = 0

    if z == 0 then
        climbChance = 40 + TYL_Floor((TYL_ToNumber(cfg.vinePercentage) or 0) * 0.3)
    end

    local columnX = px or square:getX()
    local columnY = py or square:getY()
    local climbZ = z
    local cell = (TYL_C.cell or TYL_C.apiCell())

    if not cell then
        return
    end

    while climbChance > 0 and TYL_Random(random_instance, 1, 100) <= climbChance do
        local nextZ = climbZ + 1

        if not TYL_ZInVerticalRange(nextZ, TYL_DATA.VINES_MAX_Z) then
            break
        end

        local above = TYL_SquareAt(columnX, columnY, nextZ)

        if not above then
            break
        end

        local wallAbove = TYL_GetClimbableWallAbove(above, indoor, columnX, columnY, nextZ)

        if not wallAbove then
            if TYL_IsRoofSquare(above, columnX, columnY, nextZ) then
                TYL_SpawnRoofSpillCluster(above, cfg, columnX, columnY, nextZ)
            end

            break
        end

        if TYL_SquareHasVine(above, columnX, columnY, nextZ) then
            if nextZ == 1 then
                climbed = true
            end
        else
            local aboveOverlay = TYL_PickWallVineOverlay(wallAbove)

            if not aboveOverlay then
                break
            end

            TYL_AddVine(above, aboveOverlay, columnX, columnY, nextZ)

            if indoor then
                TYL_SpawnVineIndoorCluster(above, cfg, columnX, columnY, nextZ)
            else
                TYL_SpawnVineCluster(above, cfg, columnX, columnY, nextZ)
            end

            if nextZ == 1 then
                climbed = true
            end
        end

        climbZ = nextZ
    end

    if climbed or not cfg.optimization.vineNeighbor then
        return
    end

    local needsTop = overlay == "f_wallvines_1_47"
        or overlay == "f_wallvines_1_46"
        or overlay == "f_wallvines_1_43"
        or overlay == "f_wallvines_1_42"
        or overlay == "f_wallvines_1_44"
        or overlay == "f_wallvines_1_45"

    if not needsTop then
        return
    end

    if not TYL_ZInVerticalRange(z + 1, TYL_DATA.VINES_MAX_Z) then
        return
    end

    local neighbour = TYL_SquareAt(columnX, columnY, z + 1)

    if not neighbour then
        return
    end

    local neighbourObjects = TYL_ObjListAt(neighbour, columnX, columnY, z + 1)

    if neighbourObjects.n == 0 then
        return
    end

    local topSprite

    if overlay == "f_wallvines_1_47" or overlay == "f_wallvines_1_46" then
        topSprite = TYL_DATA.wallNW_top[TYL_Random(random_instance, 1, #TYL_DATA.wallNW_top + 1)]
    elseif overlay == "f_wallvines_1_43" or overlay == "f_wallvines_1_42" then
        topSprite = TYL_DATA.wallW_top[TYL_Random(random_instance, 1, #TYL_DATA.wallW_top + 1)]
    else
        topSprite = TYL_DATA.wallN_top[TYL_Random(random_instance, 1, #TYL_DATA.wallN_top + 1)]
    end

    for i = 1, neighbourObjects.n do
        local neighbourObject = neighbourObjects[i]

        if neighbourObject then
            local neighbourSprite = neighbourObject:getSpriteName()

            if
                neighbourSprite
                and TYL_StartsWith(TYL_ToString(neighbourSprite), "walls_")
                and not TYL_StartsWith(TYL_ToString(neighbourSprite), "walls_detailling")
                and not TYL_StartsWith(TYL_ToString(neighbourSprite), "walls_exterior_roofs")
                and not TYL_IsVineWallBlocked(neighbourSprite)
                and (indoor or not TYL_StartsWith(TYL_ToString(neighbourSprite), "walls_interior"))
            then
                TYL_AddVine(neighbour, topSprite, columnX, columnY, z + 1)

                break
            end
        end
    end
end

M.TYL_ProcessVine = TYL_ProcessVine
M.TYL_RemoveVinesFromBrokenFence = TYL_RemoveVinesFromBrokenFence

return M
