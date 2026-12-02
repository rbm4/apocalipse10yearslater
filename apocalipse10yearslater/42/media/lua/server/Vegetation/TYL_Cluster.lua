local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")

local SQ = U.SQ
local TYL_Abs = U.TYL_Abs
local TYL_Clamped = U.TYL_Clamped
local TYL_DATA = Cfg.TYL_DATA
local TYL_Floor = U.TYL_Floor
local TYL_HasRoom = U.TYL_HasRoom
local TYL_Hash2D = U.TYL_Hash2D
local TYL_InstanceOf = U.TYL_InstanceOf
local TYL_Max = U.TYL_Max
local TYL_ObjList = U.TYL_ObjList
local TYL_ObjListAt = U.TYL_ObjListAt
local TYL_SquareAt = U.TYL_SquareAt
local TYL_Solid = U.TYL_Solid
local TYL_Outside = U.TYL_Outside
local TYL_PlaceObject = U.TYL_PlaceObject
local TYL_Random = U.TYL_Random
local TYL_RandomElement = U.TYL_RandomElement
local TYL_StartsWith = U.TYL_StartsWith
local TYL_TerrainAt = U.TYL_TerrainAt
local TYL_TerrainOf = U.TYL_TerrainOf
local TYL_ToNumber = U.TYL_ToNumber
local TYL_ToString = U.TYL_ToString
local random_instance = U.random_instance

local M = {}

local function TYL_ClusterRadius(cc)
    local base = TYL_Clamped(cc and cc.size, 1, 8, 3)
    local shape = TYL_Clamped(cc and cc.shape, 0, 100, 50)

    if TYL_Random(random_instance, 1, 100) <= shape then
        if TYL_Random(random_instance, 1, 2) == 1 then
            base = base + 1
        else
            base = base - 1
        end
    end

    return TYL_Clamped(base, 1, 8, 3)
end

local TYL_PATCH_SEED = 1337
local TYL_NOISE_STYLE_COUNT = 4

local function TYL_NoisePeriod(cfg)
    if cfg and cfg._tylNoisePeriod then
        return cfg._tylNoisePeriod
    end

    local pct = TYL_Clamped(cfg and cfg.noiseSizePercentage, 1, 100, 20)
    return 2 + TYL_Floor((pct / 100) * 38 + 0.5)
end

local TYL_PL_P = 67108859
local function TYL_PatchHash(a, b, seed)
    local v = (a * 73856093 + b * 19349663 + seed * 83492791) % TYL_PL_P
    v = (v * v + a * 374761 + 7) % TYL_PL_P
    v = (v * v + b * 668265 + 13) % TYL_PL_P
    return v / TYL_PL_P
end
local function TYL_PatchLattice(x, y, cell, seed)
    local fx, fy = x / cell, y / cell
    local ix, iy = TYL_Floor(fx), TYL_Floor(fy)
    local tx, ty = fx - ix, fy - iy
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    local h = TYL_PatchHash
    local n00, n10 = h(ix, iy, seed), h(ix + 1, iy, seed)
    local n01, n11 = h(ix, iy + 1, seed), h(ix + 1, iy + 1, seed)
    local a = n00 + (n10 - n00) * tx
    local b = n01 + (n11 - n01) * tx
    return a + (b - a) * ty
end

local function TYL_PatchNoise(square, cfg, px, py)
    if not square then
        return 1
    end

    local period = TYL_NoisePeriod(cfg)

    local x = px or square:getX()
    local y = py or square:getY()

    local wa = period * 0.45
    local qx = x + (TYL_PatchLattice(x, y, period * 1.3, TYL_PATCH_SEED + 11) - 0.5) * wa * 2
        + (TYL_PatchLattice(x, y, period * 0.45, TYL_PATCH_SEED + 23) - 0.5) * wa * 0.6
    local qy = y + (TYL_PatchLattice(x, y, period * 1.3, TYL_PATCH_SEED + 17) - 0.5) * wa * 2
        + (TYL_PatchLattice(x, y, period * 0.45, TYL_PATCH_SEED + 29) - 0.5) * wa * 0.6

    local noise = TYL_PatchLattice(qx, qy, period, TYL_PATCH_SEED) * 0.8
        + TYL_PatchLattice(qx, qy, period * 0.4, TYL_PATCH_SEED + 5) * 0.2

    local style = (cfg and cfg._tylNoiseStyle) or TYL_Clamped(cfg and cfg.noiseStyle, 1, TYL_NOISE_STYLE_COUNT, 1)

    local value = noise
    local emptyBelow = 0.3
    local fullAbove = 0.7

    if style == 2 then
        emptyBelow = 0.12
        fullAbove = 0.40
    elseif style == 3 then
        emptyBelow = 0.58
        fullAbove = 0.95
    elseif style == 4 then
        value = 1 - TYL_Abs((2 * noise) - 1)
        emptyBelow = 0.3
        fullAbove = 0.7
    end

    local m = (value - emptyBelow) / (fullAbove - emptyBelow)

    if m < 0 then
        return 0
    end

    if m > 1 then
        return 1
    end

    return m
end

local function TYL_ClusterChanceGate(cc)
    local chance = TYL_Clamped(cc and cc.chance, 0, 100, 100)

    return chance >= TYL_Random(random_instance, 1, 100)
end

local function TYL_GrassSeamlessFactor(cc)
    local seamless = TYL_Clamped(cc and cc.seamless, 0, 100, 60) / 100

    return 0.5 + (0.5 * seamless)
end

local function TYL_SpreadMinDistance(cc)
    return 1 + TYL_Floor(TYL_Clamped(cc and cc.seamless, 0, 100, 60) / 50)
end

local function TYL_ClusterFalloff(dist, radius)
    if not radius or radius < 1 then
        return 0
    end

    dist = TYL_ToNumber(dist) or 1

    if dist < 1 then
        dist = 1
    end

    local falloff = 1 - ((dist - 1) / radius)

    if falloff < 0 then
        return 0
    end

    if falloff > 1 then
        return 1
    end

    return falloff
end

local function TYL_IsNaturalFloor(square, px, py, pz)
    if not square then
        return false
    end

    if px then
        return TYL_TerrainAt(square, px, py, pz).natural
    end

    return TYL_TerrainOf(square).natural
end

local function TYL_IsGrassOrDirtNearSquare(square, radius, px, py, pz)
    if not square then
        return false
    end

    radius = TYL_ToNumber(radius) or 2

    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()

    if not TYL_IsNaturalFloor(square, x, y, z) then
        return false
    end

    for offsetX = -radius, radius do
        for offsetY = -radius, radius do
            if offsetX ~= 0 or offsetY ~= 0 then
                local tx = x + offsetX
                local ty = y + offsetY
                local targetSquare = TYL_SquareAt(tx, ty, z)

                if targetSquare and TYL_IsNaturalFloor(targetSquare, tx, ty, z) then
                    return true
                end
            end
        end
    end

    return false
end

local function TYL_SpawnCluster(square, spriteList, clusterSize, radius, requireNatural, px, py, pz, noStackPrefixes)
    if not square or not spriteList then
        return
    end

    clusterSize = clusterSize or TYL_Random(random_instance, 2, 5)
    radius = radius or 2

    local centerX = px or square:getX()
    local centerY = py or square:getY()
    local centerZ = pz or square:getZ()

    if requireNatural and not TYL_IsGrassOrDirtNearSquare(square, radius, centerX, centerY, centerZ) then
        return
    end

    for i = 1, clusterSize do
        local offsetX = TYL_Random(random_instance, -radius, radius)
        local offsetY = TYL_Random(random_instance, -radius, radius)

        if offsetX ~= 0 or offsetY ~= 0 then
            local tx = centerX + offsetX
            local ty = centerY + offsetY
            local targetSquare = TYL_SquareAt(tx, ty, centerZ)

            if targetSquare then
                local tt = TYL_TerrainAt(targetSquare, tx, ty, centerZ)

                if tt.name then
                    local validTarget = true

                    if requireNatural then
                        validTarget = tt.natural or SQ.checkRoad(targetSquare)
                    end

                    if validTarget then
                        local stackBlocked = false

                        if noStackPrefixes then
                            local tos = TYL_ObjListAt(targetSquare, tx, ty, centerZ)

                            for ti = 1, tos.n do
                                local tname = nil

                                if tos[ti].getSpriteName then
                                    tname = TYL_ToString(tos[ti]:getSpriteName())
                                end

                                if tname then
                                    for tp = 1, #noStackPrefixes do
                                        if TYL_StartsWith(tname, noStackPrefixes[tp]) then
                                            stackBlocked = true
                                            break
                                        end
                                    end
                                end

                                if stackBlocked then
                                    break
                                end
                            end
                        end

                        if not stackBlocked then
                            local randomSprite = TYL_RandomElement(spriteList)

                            if randomSprite then
                                TYL_PlaceObject(targetSquare, randomSprite, tx, ty, centerZ)
                            end
                        end
                    end
                end
            end
        end
    end
end

local function TYL_SquareHasTree(square, px, py, pz)
    if not square then
        return false
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end
    if objects._tylTree ~= nil then
        return objects._tylTree
    end

    for i = 1, objects.n do
        if objects[i] and TYL_InstanceOf(objects[i], "IsoTree") then
            objects._tylTree = true
            return true
        end
    end

    objects._tylTree = false
    return false
end

local LEAF_FALL = { [0] = 100, 100, 85, 70, 55, 45, 30, 20, 12, 8 }
local function TYL_TreeShare(x, y, z)
    local best = 99
    for dy = -3, 3 do
        for dx = -3, 3 do
            local dd = dx * dx + dy * dy
            if dd < best and dd <= 9 then
                local sq = TYL_SquareAt(x + dx, y + dy, z)
                if sq and TYL_SquareHasTree(sq, x + dx, y + dy, z) then best = dd end
            end
        end
    end
    return LEAF_FALL[best] or 0
end

local function TYL_SquareHasBush(square, px, py, pz)
    if not square then
        return false
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end
    if objects._tylBush ~= nil then
        return objects._tylBush
    end

    for i = 1, objects.n do
        local obj = objects[i]
        if obj then
            local modData = obj:hasModData() and obj:getModData() or nil
            local spriteName = obj.getSpriteName and obj:getSpriteName() or nil
            if (modData and modData.TYLBush) or TYL_StartsWith(TYL_ToString(spriteName), "f_bushes_") then
                objects._tylBush = true
                return true
            end
        end
    end

    objects._tylBush = false
    return false
end

local function TYL_FindNearbyTree(square, radius, px, py, pz)
    if not square then
        return nil
    end

    radius = TYL_ToNumber(radius) or 3

    local centerX = px or square:getX()
    local centerY = py or square:getY()
    local centerZ = pz or square:getZ()

    local nearestTree = nil
    local nearestDistance = nil
    local treeX, treeY, treeZ = nil, nil, nil

    for offsetX = -radius, radius do
        for offsetY = -radius, radius do
            if offsetX ~= 0 or offsetY ~= 0 then
                local tx = centerX + offsetX
                local ty = centerY + offsetY
                local targetSquare = TYL_SquareAt(tx, ty, centerZ)

                if targetSquare then
                    local objects = TYL_ObjListAt(targetSquare, tx, ty, centerZ)

                    do
                        for i = 1, objects.n do
                            local obj = objects[i]

                            if obj and TYL_InstanceOf(obj, "IsoTree") then
                                local distance = TYL_Abs(offsetX) + TYL_Abs(offsetY)

                                if not nearestDistance or distance < nearestDistance then
                                    nearestTree = obj
                                    nearestDistance = distance
                                    treeX, treeY, treeZ = tx, ty, centerZ
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return nearestTree, treeX, treeY, treeZ
end

local function TYL_FindNearbyBush(square, radius, px, py, pz)
    if not square then
        return nil
    end

    radius = TYL_ToNumber(radius) or 2

    local centerX = px or square:getX()
    local centerY = py or square:getY()
    local centerZ = pz or square:getZ()

    local nearestBush = nil
    local nearestDistance = nil
    local bushX, bushY, bushZ = nil, nil, nil

    for offsetX = -radius, radius do
        for offsetY = -radius, radius do
            if offsetX ~= 0 or offsetY ~= 0 then
                local tx = centerX + offsetX
                local ty = centerY + offsetY
                local targetSquare = TYL_SquareAt(tx, ty, centerZ)

                if targetSquare then
                    local objects = TYL_ObjListAt(targetSquare, tx, ty, centerZ)

                    do
                        for i = 1, objects.n do
                            local obj = objects[i]

                            if obj then
                                local modData = obj:hasModData() and obj:getModData() or nil
                                local spriteName = obj.getSpriteName and obj:getSpriteName() or nil

                                if (modData and modData.TYLBush)
                                    or TYL_StartsWith(TYL_ToString(spriteName), "f_bushes_") then
                                    local distance = TYL_Abs(offsetX) + TYL_Abs(offsetY)

                                    if not nearestDistance or distance < nearestDistance then
                                        nearestBush = obj
                                        nearestDistance = distance
                                        bushX, bushY, bushZ = tx, ty, centerZ
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return nearestBush, bushX, bushY, bushZ
end

local function TYL_IsWallObject(obj)
    if not obj then
        return false
    end

    local sprite = obj:getSprite()

    if not sprite then
        return false
    end

    local properties = sprite:getProperties()

    if not properties then
        return false
    end

    return properties:has("WallN")
        or properties:has("WallW")
        or properties:has("WallNW")
        or properties:has("WallNTrans")
        or properties:has("WallWTrans")
        or properties:has("DoorWallN")
        or properties:has("DoorWallW")
        or properties:has("WindowN")
        or properties:has("WindowW")
end

local function TYL_IsUrbanObject(obj)
    if not obj then
        return false
    end

    if TYL_InstanceOf(obj, "IsoTree") then
        return false
    end

    if TYL_InstanceOf(obj, "BaseVehicle") then
        return true
    end

    local spriteName = obj:getSpriteName()

    if not spriteName then
        return false
    end

    spriteName = TYL_ToString(spriteName)

    if TYL_StartsWith(spriteName, "f_") then
        return false
    end

    if TYL_StartsWith(spriteName, "e_") then
        return false
    end

    if
        TYL_StartsWith(spriteName, "walls_")
        or TYL_StartsWith(spriteName, "fixtures_")
        or TYL_StartsWith(spriteName, "fencing_")
        or TYL_StartsWith(spriteName, "location_")
        or TYL_StartsWith(spriteName, "street_")
        or TYL_StartsWith(spriteName, "industry_")
    then
        return true
    end

    return false
end

local function TYL_IsObjectBlockingTree(square, px, py, pz)
    if not square then
        return true
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end
    local cached = objects._tylBlocking
    if cached ~= nil then
        return cached
    end

    local blocked = false

    for i = 1, objects.n do
        local obj = objects[i]

        if obj then
            if TYL_InstanceOf(obj, "IsoTree") then
                blocked = true
            elseif TYL_IsWallObject(obj) then
                blocked = true
            elseif TYL_IsUrbanObject and TYL_IsUrbanObject(obj) then
                blocked = true
            end

            if blocked then
                break
            end
        end
    end

    if not blocked and square:isVehicleIntersecting() then
        blocked = true
    end

    objects._tylBlocking = blocked
    return blocked
end

local function TYL_IsVegetationSpriteName(spriteName)
    if not spriteName then
        return false
    end

    spriteName = TYL_ToString(spriteName)

    return TYL_StartsWith(spriteName, "e_newgrass_")
        or TYL_StartsWith(spriteName, "f_bushes_")
        or TYL_StartsWith(spriteName, "d_floorleaves_")
        or TYL_StartsWith(spriteName, "f_wallvines_")
        or TYL_StartsWith(spriteName, "blends_natural_01")
        or TYL_StartsWith(spriteName, "floors_exterior_natural_")
end

local function TYL_SquareHasVegetation(square, px, py, pz)
    if not square then
        return false
    end

    local terrain

    if px then
        terrain = TYL_TerrainAt(square, px, py, pz)
    else
        terrain = TYL_TerrainOf(square)
    end

    if TYL_IsVegetationSpriteName(terrain.name) then
        return true
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end
    if objects._tylVegetation ~= nil then
        return objects._tylVegetation
    end

    for i = 1, objects.n do
        local obj = objects[i]
        if obj then
            if TYL_InstanceOf(obj, "IsoTree") or TYL_IsVegetationSpriteName(obj:getSpriteName()) then
                objects._tylVegetation = true
                return true
            end
        end
    end

    objects._tylVegetation = false
    return false
end

local function TYL_HasVegetationSourceNear(square, radius, px, py, pz)
    if not square then
        return false
    end

    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()

    if TYL_IsNaturalFloor(square, x, y, z) then
        return true
    end

    radius = TYL_ToNumber(radius) or 2

    for offsetX = -radius, radius do
        for offsetY = -radius, radius do
            local tx = x + offsetX
            local ty = y + offsetY
            local targetSquare = TYL_SquareAt(tx, ty, z)

            local tt = targetSquare and TYL_TerrainAt(targetSquare, tx, ty, z)

            if targetSquare and TYL_Outside(tt) and not TYL_HasRoom(tt) and TYL_SquareHasVegetation(targetSquare, tx, ty, z) then
                return true
            end
        end
    end

    return false
end

local function TYL_VegetationPressure(square, px, py, pz)
    if not square then
        return 0
    end

    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()

    if TYL_IsNaturalFloor(square, x, y, z) then
        return 1
    end

    local weighted = 0

    for offsetX = -2, 2 do
        for offsetY = -2, 2 do
            if offsetX ~= 0 or offsetY ~= 0 then
                local tx = x + offsetX
                local ty = y + offsetY
                local targetSquare = TYL_SquareAt(tx, ty, z)

                local tt = targetSquare and TYL_TerrainAt(targetSquare, tx, ty, z)

                if
                    targetSquare
                    and tt.natural
                    and TYL_Outside(tt)
                    and not TYL_HasRoom(tt)
                then
                    local dist = TYL_Max(TYL_Abs(offsetX), TYL_Abs(offsetY))

                    if dist == 1 then
                        weighted = weighted + 1
                    else
                        weighted = weighted + 0.5
                    end
                end
            end
        end
    end

    if weighted >= 2 then
        return 1
    end

    return weighted / 2
end

local function TYL_SquareHasCrackOverlay(square, px, py, pz)
    if not square then
        return false
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end
    if objects._tylCrack ~= nil then
        return objects._tylCrack
    end

    for i = 1, objects.n do
        local obj = objects[i]
        if obj then
            local anim = obj:getAttachedAnimSprite()
            if anim and anim:size() > 0 then
                objects._tylCrack = true
                return true
            end
        end
    end

    objects._tylCrack = false
    return false
end

local function TYL_IsRoofSquare(square, px, py, pz)
    if not square then
        return false
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end
    if objects._tylRoof ~= nil then
        return objects._tylRoof
    end

    for i = 1, objects.n do
        local obj = objects[i]
        if obj then
            local spriteName = obj:getSpriteName()
            if spriteName then
                spriteName = TYL_ToString(spriteName)
                if
                    TYL_StartsWith(spriteName, "walls_exterior_roofs")
                    or TYL_StartsWith(spriteName, "location_roofs_")
                    or SQ.isTileInArray(spriteName, TYL_DATA.roof_top)
                then
                    objects._tylRoof = true
                    return true
                end
            end
        end
    end

    objects._tylRoof = false
    return false
end

local function TYL_SquareHasGroundCover(square, px, py, pz)
    if not square then
        return false
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end
    if objects._tylGroundCover ~= nil then
        return objects._tylGroundCover
    end

    for i = 1, objects.n do
        local obj = objects[i]
        if obj then
            local spriteName = obj:getSpriteName()
            if spriteName then
                spriteName = TYL_ToString(spriteName)
                if TYL_StartsWith(spriteName, "e_newgrass_")
                    or TYL_StartsWith(spriteName, "d_floorleaves_")
                    or TYL_StartsWith(spriteName, "d_plants_tyl_") then
                    objects._tylGroundCover = true
                    return true
                end
            end
        end
    end

    objects._tylGroundCover = false
    return false
end

local function TYL_HasNaturalEdgeNear(square, px, py, pz)
    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()

    for offsetX = -1, 1 do
        for offsetY = -1, 1 do
            if offsetX ~= 0 or offsetY ~= 0 then
                local tx = x + offsetX
                local ty = y + offsetY
                local neighbour = TYL_SquareAt(tx, ty, z)

                local nt = neighbour and TYL_TerrainAt(neighbour, tx, ty, z)

                if
                    neighbour
                    and nt.natural
                    and not TYL_HasRoom(nt)
                    and TYL_Outside(nt)
                then
                    return true
                end
            end
        end
    end

    return false
end

local function TYL_IsBrokenOpening(obj)
    if not obj then
        return false
    end

    if TYL_InstanceOf(obj, "IsoWindow") then
        if obj.isDestroyed and obj:isDestroyed() then
            return true
        end

        if obj.IsOpen and obj:IsOpen() then
            return true
        end

        if obj.isSmashed and obj:isSmashed() then
            return true
        end

        return false
    end

    if TYL_InstanceOf(obj, "IsoDoor") then
        if obj.isDestroyed and obj:isDestroyed() then
            return true
        end

        if obj.IsOpen and obj:IsOpen() then
            return true
        end

        return false
    end

    return false
end

local function TYL_TileHasBrokenOpening(objects)
    local cached = objects._tylHasBroken

    if cached ~= nil then
        return cached
    end

    local found = false

    for i = 1, objects.n do
        if TYL_IsBrokenOpening(objects[i]) then
            found = true
            break
        end
    end

    objects._tylHasBroken = found
    return found
end

local function TYL_HasNearbyBrokenOpening(square, radius, px, py, pz)
    if not square then
        return false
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

            if targetSquare then
                local objects = TYL_ObjListAt(targetSquare, tx, ty, z)

                if TYL_TileHasBrokenOpening(objects) then
                    return true
                end
            end
        end
    end

    return false
end

local function TYL_IsExteriorOpening(square, px, py, pz)
    if not square then
        return false
    end

    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()
    local selfT = TYL_TerrainAt(square, x, y, z)

    if TYL_Outside(selfT) then
        return true
    end

    for offsetX = -1, 1 do
        for offsetY = -1, 1 do
            if offsetX ~= 0 or offsetY ~= 0 then
                local tx = x + offsetX
                local ty = y + offsetY
                local neighbour = TYL_SquareAt(tx, ty, z)

                if neighbour then
                    local nt = TYL_TerrainAt(neighbour, tx, ty, z)

                    if TYL_Outside(nt) and not TYL_HasRoom(nt) then
                        return true
                    end
                end
            end
        end
    end

    return false
end

local function TYL_SquareHasBrokenOpening(square, px, py, pz)
    if not square then
        return false
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end
    local cached = objects._tylExteriorBroken
    if cached ~= nil then
        return cached
    end

    if TYL_TileHasBrokenOpening(objects) then
        local result = TYL_IsExteriorOpening(square, px, py, pz)
        objects._tylExteriorBroken = result
        return result
    end

    objects._tylExteriorBroken = false
    return false
end

local function TYL_FindNearestOpening(square, searchRadius, px, py, pz)
    if not square then
        return nil, nil
    end

    searchRadius = TYL_ToNumber(searchRadius) or 4

    if searchRadius < 1 then
        return nil, nil
    end

    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()

    for dist = 1, searchRadius do
        for offsetX = -dist, dist do
            for offsetY = -dist, dist do
                if TYL_Max(TYL_Abs(offsetX), TYL_Abs(offsetY)) == dist then
                    local tx = x + offsetX
                    local ty = y + offsetY
                    local targetSquare = TYL_SquareAt(tx, ty, z)

                    if TYL_SquareHasBrokenOpening(targetSquare, tx, ty, z) then
                        return targetSquare, dist, tx, ty, z
                    end
                end
            end
        end
    end

    return nil, nil
end

local function TYL_InteriorExposed(square, px, py, pz)
    if not square then
        return false
    end

    if TYL_HasNearbyBrokenOpening(square, 4, px, py, pz) then
        return true
    end

    if square.isOutside then
        local out = false
        pcall(function()
            out = square:isOutside() and true or false
        end)
        if out then
            return false
        end
    end

    return TYL_IsExteriorOpening(square, px, py, pz)
end

local function TYL_SpreadSurfacePatch(square, cfg, mode, px, py, pz)
    if not square or not cfg then
        return 0
    end

    local cell = (TYL_C.cell or TYL_C.apiCell())

    if not cell then
        return 0
    end

    local chance = TYL_Clamped(TYL_ToNumber(cfg.interiorSpreadChance), 0, 100, 40)

    if chance <= 0 then
        return 0
    end

    local spread = TYL_Clamped(TYL_ToNumber(cfg.interiorSpreadDistance), 1, 8, 4)
    local clumping = TYL_Clamped(TYL_ToNumber(cfg.interiorClumping), 0, 100, 60)
    local patchSize = TYL_Clamped(TYL_ToNumber(cfg.interiorPatchSize), 1, 10, 4)

    local budget = patchSize * patchSize

    local retention = 1 - (clumping / 150)

    local z = pz or square:getZ()
    local startX = px or square:getX()
    local startY = py or square:getY()

    local isRoofMode = mode == "roof"

    local visited = {}
    local queue = { { x = startX, y = startY, d = 0 } }
    visited[startX * 100000 + startY] = true

    local head = 1
    local placed = 0
    local counted = 0

    while head <= #queue and counted < budget do
        local node = queue[head]
        head = head + 1

        for offsetY = -1, 1 do
            for offsetX = -1, 1 do
                if (offsetX ~= 0 or offsetY ~= 0) and node.d < spread
                    and counted < budget
                then
                    local nx = node.x + offsetX
                    local ny = node.y + offsetY
                    local vkey = nx * 100000 + ny

                    if not visited[vkey] then
                        visited[vkey] = true

                        local target = TYL_SquareAt(nx, ny, z)

                        if target then
                            local tt = TYL_TerrainAt(target, nx, ny, z)
                            local valid
                            if isRoofMode then
                                valid = not TYL_HasRoom(tt)
                                    and TYL_Outside(tt)
                                    and TYL_IsRoofSquare(target, nx, ny, z)
                            else
                                valid = TYL_HasRoom(tt)
                                    and not TYL_Outside(tt)
                                    and TYL_Solid(tt)
                            end

                            if valid then
                                local step = node.d + 1
                                local grows

                                if TYL_SquareHasGroundCover(target, nx, ny, z) then
                                    grows = true
                                else
                                    local density = chance * (retention ^ (step - 1))
                                    grows = density >= TYL_Random(random_instance, 1, 101)

                                    if grows then
                                        local useLeaves = step >= 2
                                            and TYL_Random(random_instance, 1, 100) <= 25
                                            and TYL_TreeShare(nx, ny, z) > 0

                                        local spriteList = useLeaves and TYL_DATA.floorleaves or TYL_DATA.grass
                                        local sprite = spriteList[TYL_Random(random_instance, 1, #spriteList + 1)]

                                        if sprite then
                                            TYL_PlaceObject(target, sprite, nx, ny, z)
                                            placed = placed + 1
                                        end
                                    end
                                end

                                if grows then
                                    counted = counted + 1
                                    queue[#queue + 1] = { x = nx, y = ny, d = step }
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return placed
end

M.TYL_ClusterChanceGate = TYL_ClusterChanceGate
M.TYL_ClusterFalloff = TYL_ClusterFalloff
M.TYL_ClusterRadius = TYL_ClusterRadius
M.TYL_FindNearbyBush = TYL_FindNearbyBush
M.TYL_FindNearbyTree = TYL_FindNearbyTree
M.TYL_GrassSeamlessFactor = TYL_GrassSeamlessFactor
M.TYL_HasNaturalEdgeNear = TYL_HasNaturalEdgeNear
M.TYL_HasVegetationSourceNear = TYL_HasVegetationSourceNear
M.TYL_IsNaturalFloor = TYL_IsNaturalFloor
M.TYL_IsObjectBlockingTree = TYL_IsObjectBlockingTree
M.TYL_IsRoofSquare = TYL_IsRoofSquare
M.TYL_IsUrbanObject = TYL_IsUrbanObject
M.TYL_PatchNoise = TYL_PatchNoise
M.TYL_SpawnCluster = TYL_SpawnCluster
M.TYL_SpreadMinDistance = TYL_SpreadMinDistance
M.TYL_SquareHasBush = TYL_SquareHasBush
M.TYL_SquareHasCrackOverlay = TYL_SquareHasCrackOverlay
M.TYL_SquareHasGroundCover = TYL_SquareHasGroundCover
M.TYL_SquareHasTree = TYL_SquareHasTree
M.TYL_TreeShare = TYL_TreeShare
M.TYL_SpreadSurfacePatch = TYL_SpreadSurfacePatch
M.TYL_VegetationPressure = TYL_VegetationPressure
M.TYL_FindNearestOpening = TYL_FindNearestOpening
M.TYL_HasNearbyBrokenOpening = TYL_HasNearbyBrokenOpening
M.TYL_InteriorExposed = TYL_InteriorExposed
M.TYL_IsBrokenOpening = TYL_IsBrokenOpening
M.TYL_IsExteriorOpening = TYL_IsExteriorOpening
M.TYL_SquareHasBrokenOpening = TYL_SquareHasBrokenOpening

return M
