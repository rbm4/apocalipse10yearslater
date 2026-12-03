local NativeSync = require("Core/TYL_NativeSync")
local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local Cluster = require("Vegetation/TYL_Cluster")
local Bushes = require("Vegetation/TYL_Bushes")
local Vines = require("Vegetation/TYL_Vines")

local TYL_Abs = U.TYL_Abs
local TYL_AddObject = U.TYL_AddObject
local TYL_Clamped = U.TYL_Clamped
local TYL_ClusterChanceGate = Cluster.TYL_ClusterChanceGate
local TYL_ClusterFalloff = Cluster.TYL_ClusterFalloff
local TYL_ClusterRadius = Cluster.TYL_ClusterRadius
local TYL_DATA = Cfg.TYL_DATA
local TYL_DirtyTile = U.TYL_DirtyTile
local TYL_DirtyTileAt = U.TYL_DirtyTileAt
local TYL_FindNearbyBush = Cluster.TYL_FindNearbyBush
local TYL_GrassSeamlessFactor = Cluster.TYL_GrassSeamlessFactor
local TYL_InstanceOf = U.TYL_InstanceOf
local TYL_IsObjectBlockingTree = Cluster.TYL_IsObjectBlockingTree
local TYL_Max = U.TYL_Max
local TYL_Min = U.TYL_Min
local TYL_ObjList = U.TYL_ObjList
local TYL_ObjListAt = U.TYL_ObjListAt
local TYL_HasRoom = U.TYL_HasRoom
local TYL_Outside = U.TYL_Outside
local TYL_PlaceObject = U.TYL_PlaceObject
local TYL_Random = U.TYL_Random
local TYL_RandomElement = U.TYL_RandomElement
local TYL_RemoveVinesFromBrokenFence = Vines.TYL_RemoveVinesFromBrokenFence
local TYL_SafeRemoveObject = U.TYL_SafeRemoveObject
local TYL_SpawnBush = Bushes.TYL_SpawnBush
local TYL_SpawnBushIndoorRoof = Bushes.TYL_SpawnBushIndoorRoof
local TYL_Solid = U.TYL_Solid
local TYL_SpreadMinDistance = Cluster.TYL_SpreadMinDistance
local TYL_SquareAt = U.TYL_SquareAt
local TYL_SquareHasGroundCover = Cluster.TYL_SquareHasGroundCover
local TYL_TerrainAt = U.TYL_TerrainAt
local TYL_StartsWith = U.TYL_StartsWith
local TYL_ToNumber = U.TYL_ToNumber
local TYL_ToString = U.TYL_ToString
local TYL_ZInVerticalRange = U.TYL_ZInVerticalRange
local random_instance = U.random_instance

local M = {}

local TYL_IsBrokenOpening = Cluster.TYL_IsBrokenOpening
local TYL_HasNearbyBrokenOpening = Cluster.TYL_HasNearbyBrokenOpening
local TYL_IsExteriorOpening = Cluster.TYL_IsExteriorOpening
local TYL_SquareHasBrokenOpening = Cluster.TYL_SquareHasBrokenOpening
local TYL_FindNearestOpening = Cluster.TYL_FindNearestOpening
local TYL_SpreadSurfacePatch = Cluster.TYL_SpreadSurfacePatch

local function TYL_SpawnOpeningCluster(openingSquare, cfg, px, py, pz)
    if not openingSquare or not cfg then
        return
    end

    local cell = (TYL_C.cell or TYL_C.apiCell())

    if not cell then
        return
    end

    local z = pz or openingSquare:getZ()

    if not TYL_ZInVerticalRange(z, TYL_DATA.GRASS_MAX_Z) then
        return
    end

    local openingBonus = TYL_ToNumber(cfg.overgrowthOpeningBonusPercentage) or 0

    if openingBonus <= 0 then
        return
    end

    if not TYL_ClusterChanceGate(cfg.clusters.grass) then
        return
    end

    TYL_SpreadSurfacePatch(openingSquare, cfg, "interior", px, py, z)

    local bushesPercentage = TYL_ToNumber(cfg.bushesPercentage) or 0
    local bushMinDist = TYL_SpreadMinDistance(cfg.clusters.bushes)
    local bushesPlaced = 0
    local centerX = px or openingSquare:getX()
    local centerY = py or openingSquare:getY()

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

local function TYL_UpdateOpeningSquare(square, px, py, pz)
    square:RecalcProperties()
    U.TYL_MarkEditedAt(px or square:getX(), py or square:getY(), pz or square:getZ())
end

local fenceSkip = {}
local fenceOK = {}

local FENCE_STOP = {
    fence = true, fences = true, broken = true, damaged = true, destroyed = true,
    destroy = true, left = true, right = true, debris = true, overlay = true,
    post = true, posts = true, pillar = true, gate = true, wood = true,
    wooden = true, metal = true, wire = true, wired = true, chainlink = true,
    small = true, big = true, low = true, high = true, middle = true,
    top = true, bottom = true, single = true, double = true, half = true,
    piece = true, corner = true, north = true, south = true, east = true,
    west = true, n = true, s = true, e = true, w = true, tile = true,
    tiles = true, iso = true, new = true, old = true,
}

local function TYL_FenceIdentifiers(name)
    local set = {}
    local count = 0

    for raw in string.gmatch(name, "[A-Za-z]+") do
        local token = string.lower(raw)

        if not FENCE_STOP[token] then
            set[token] = true
            count = count + 1
        end
    end

    return set, count
end

local function TYL_FenceFamilyMismatch(origName, newName)
    if not origName or not newName or origName == newName then
        return false
    end

    local origSet, origCount = TYL_FenceIdentifiers(origName)
    local newSet, newCount = TYL_FenceIdentifiers(newName)

    if origCount == 0 or newCount == 0 then
        return false
    end

    for token in pairs(origSet) do
        if newSet[token] then
            return false
        end
    end

    return true
end

local function TYL_IsBreakableFence(obj)
    local properties = obj:getProperties()

    if not properties then
        return false
    end

    local isLowFence = properties:has("FenceTypeLow") and properties:get("FenceTypeLow") ~= "Barbwire"

    local isHighFence = properties:getPropertyNames():contains("FenceTypeHigh")

    if not isLowFence and not isHighFence then
        return false
    end

    local brokenFences = BrokenFences.getInstance()

    if not brokenFences then
        return false
    end

    if brokenFences.isBreakableObject and not brokenFences:isBreakableObject(obj) then
        return false
    end
    return brokenFences
end

local function TYL_ProcessFenceDamage(square, obj, cfg, px, py, pz)
    if not obj or cfg.fencePercentage < TYL_Random(random_instance, 1, 101) then
        return false
    end

    local brokenFences = TYL_IsBreakableFence(obj)
    if not brokenFences then return false end
    local properties = obj:getProperties()

    local sprite = obj.getSprite and obj:getSprite()
    local origName = sprite and TYL_ToString(sprite:getName()) or nil

    if origName and fenceSkip[origName] then
        return false
    end

    local roll = TYL_Random(random_instance, 1, 100)

    if roll > 60 and not (origName and fenceOK[origName]) then
        roll = TYL_Random(random_instance, 1, 60)
    end

    if roll <= 60 then
        brokenFences:updateSprite(obj, roll <= 25, roll > 25)

        if origName then
            local newSprite = obj.getSprite and obj:getSprite()
            local newName = newSprite and TYL_ToString(newSprite:getName()) or nil

            if TYL_FenceFamilyMismatch(origName, newName) then
                local ok = pcall(function()
                    obj:setSpriteFromName(origName)
                end)

                if ok then
                    NativeSync.sprite(obj)
                    TYL_UpdateOpeningSquare(square, px, py, pz)
                end

                fenceSkip[origName] = true
                TYL_C.stats.fenceReverted = TYL_C.stats.fenceReverted + 1
                return false
            end

            fenceOK[origName] = true
        end

        if obj:getSprite() ~= sprite then
            U.TYL_MarkEditedAt(px or square:getX(), py or square:getY(), pz or square:getZ())
        end
        return true
    end

    local direction

    if properties:has(IsoFlagType.collideN) then
        direction = TYL_Random(random_instance, 0, 1) == 0 and IsoDirections.N or IsoDirections.S
    elseif properties:has(IsoFlagType.collideW) then
        direction = TYL_Random(random_instance, 0, 1) == 0 and IsoDirections.W or IsoDirections.E
    end

    if direction then
        -- The native destroyFence cascades through adjacent already-damaged fences.
        brokenFences:setDestroyed(obj)
        U.TYL_MarkEditedAt(px or square:getX(), py or square:getY(), pz or square:getZ())
        TYL_RemoveVinesFromBrokenFence(square, px, py, pz)
        return true
    end

    return false
end

local function TYL_RecalcDoorArea(square, px, py, pz)
    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()

    for oy = -1, 1 do
        for ox = -1, 1 do
            local sq = square

            if ox ~= 0 or oy ~= 0 then
                sq = TYL_SquareAt(x + ox, y + oy, z)
            end

            if sq then
                if sq.RecalcProperties then
                    pcall(function()
                        sq:RecalcProperties()
                    end)
                end

                if ox ~= 0 or oy ~= 0 then
                    TYL_DirtyTileAt(x + ox, y + oy, z)
                end
            end
        end
    end
end

local function TYL_DHACManagedDoor(obj)
    local open = false

    pcall(function()
        open = obj:IsOpen() and true or false
    end)

    if not open then
        return false
    end

    local hp, maxhp = nil, nil

    pcall(function()
        hp = TYL_ToNumber(obj:getHealth())
        maxhp = TYL_ToNumber(obj:getMaxHealth())
    end)

    return hp ~= nil and maxhp ~= nil and maxhp > 0 and hp < maxhp
end

local function TYL_ProcessRuinedWindowDoor(square, obj, cfg, px, py, pz)
    if not obj then
        return false
    end

    if TYL_InstanceOf(obj, "IsoWindow") then
        if cfg.ruinedWindowPercentage < TYL_Random(random_instance, 1, 101) or obj:isDestroyed() then
            return false
        end

        local ok = false

        NativeSync.flushSquare(square)
        pcall(function()
            obj:smashWindow()
            ok = obj:isDestroyed()
        end)

        if not ok then
            return false
        end

        TYL_UpdateOpeningSquare(square, px, py, pz)
        if TYL_C.blendOpened then
            TYL_C.blendOpened(square, px or square:getX(), py or square:getY(), pz or square:getZ())
        end

        return true
    end

    if TYL_InstanceOf(obj, "IsoDoor") then
        if cfg.ruinedDoorPercentage < TYL_Random(random_instance, 1, 101) or obj:isDestroyed() then
            return false
        end

        if TYL_C.dhacActive and TYL_DHACManagedDoor(obj) then
            return false
        end

        local ddIdx = -1
        local gdIdx = -1

        pcall(function()
            if IsoDoor.getDoubleDoorIndex then
                local v = IsoDoor.getDoubleDoorIndex(obj)

                if type(v) == "number" then
                    ddIdx = v
                end
            end
        end)

        pcall(function()
            if IsoDoor.getGarageDoorIndex then
                local v = IsoDoor.getGarageDoorIndex(obj)

                if type(v) == "number" then
                    gdIdx = v
                end
            end
        end)

        local parts = {obj}
        if ddIdx >= 0 then
            for i = 1, 4 do
                local part = IsoDoor.getDoubleDoorObject(obj, i)
                if part and part ~= obj then parts[#parts + 1] = part end
            end
        elseif gdIdx >= 0 then
            parts = {}
            local part = IsoDoor.getGarageDoorFirst(obj)
            while part do
                parts[#parts + 1] = part
                part = IsoDoor.getGarageDoorNext(part)
            end
        end
        local affected = {}
        for i = 1, #parts do
            local part = parts[i]
            local sq = part:getSquare()
            if not sq or not U.TYL_CanEditAt(sq:getX(), sq:getY(), sq:getZ()) then return false end
            affected[i] = sq
        end

        for i = 1, #affected do NativeSync.flushSquare(affected[i]) end
        local ok = false

        if ddIdx >= 0 and IsoDoor.destroyDoubleDoor then
            pcall(function()
                ok = IsoDoor.destroyDoubleDoor(obj) and true or false
            end)
        elseif gdIdx >= 0 and IsoDoor.destroyGarageDoor then
            pcall(function()
                ok = IsoDoor.destroyGarageDoor(obj) and true or false
            end)
        end

        if not ok then
            if ddIdx >= 0 or gdIdx >= 0 then
                return false
            end

            pcall(function()
                obj:destroy()
                ok = true
            end)
        end

        if not ok then
            return false
        end

        for i = 1, #parts do
            local sq = affected[i]
            if not sq:getObjects():contains(parts[i]) then
                U.TYL_MarkEditedAt(sq:getX(), sq:getY(), sq:getZ())
            end
        end
        TYL_RecalcDoorArea(square, px, py, pz)
        TYL_UpdateOpeningSquare(square, px, py, pz)
        if TYL_C.blendOpened then
            TYL_C.blendOpened(square, px or square:getX(), py or square:getY(), pz or square:getZ())
        end

        return true
    end

    return false
end

local function TYL_ProcessBarricade(square, obj, cfg, storyOpening)
    if not obj or (not storyOpening and cfg.barricadePercentage < TYL_Random(random_instance, 1, 101)) then
        return false
    end

    local shouldBarricade = false

    if TYL_InstanceOf(obj, "IsoWindow") then
        shouldBarricade = not obj:IsOpen()
            and not obj:isDestroyed()
            and obj:isBarricadeAllowed()
            and not obj:isBarricaded()
    elseif TYL_InstanceOf(obj, "IsoDoor") then
        shouldBarricade = not obj:IsOpen()
            and not obj:isDestroyed()
            and obj:isBarricadeAllowed()
            and not obj:isBarricaded()
    end

    if not shouldBarricade then
        return false
    end

    local opposite = obj:getOppositeSquare()
    if opposite and not U.TYL_CanEditAt(opposite:getX(), opposite:getY(), opposite:getZ()) then return false end

    NativeSync.flushSquare(square)
    if opposite and opposite ~= square then NativeSync.flushSquare(opposite) end
    if TYL_InstanceOf(obj, "IsoWindow") then
        obj:addBarricadesDebug(TYL_Random(random_instance, 2, 5), TYL_Random(random_instance, 0, 5) == 0)
    elseif TYL_InstanceOf(obj, "IsoDoor") then
        obj:addRandomBarricades()
    end

    local sent = {}
    for _, getter in ipairs({ "getBarricadeOnSameSquare", "getBarricadeOnOppositeSquare" }) do
        local fn = obj[getter]
        if fn then
            local okB, b = pcall(fn, obj)
            if okB and b and not sent[b] then
                sent[b] = true
                local sq = b:getSquare()
                if sq then U.TYL_MarkEditedAt(sq:getX(), sq:getY(), sq:getZ()) end
                if isServer() then pcall(b.transmitCompleteItemToClients, b) end
            end
        end
    end

    return true
end

local function TYL_ProcessDamagedObject(square, obj, cfg)
    if
        not obj
        or cfg.damagedObjectsPercentage <= 0
        or cfg.damagedObjectsPercentage < TYL_Random(random_instance, 1, 101)
    then
        return false
    end

    if TYL_InstanceOf(obj, "IsoDoor") then
        return false
    end

    if obj.isDestroyed and obj:isDestroyed() then
        return false
    end

    if not obj.getHealth or not obj.getMaxHealth or not obj.setHealth then
        return false
    end

    local health = obj:getHealth()
    local maxHealth = obj:getMaxHealth()

    if not health or not maxHealth or maxHealth <= 0 then
        return false
    end

    if health < maxHealth then
        return false
    end

    -- SyncIsoObject addresses an object with a signed byte index.
    local index = obj:getObjectIndex()
    if index < 0 or (isServer() and index > 127 and not NativeSync.isSnapshot()) then return false end
    local damagePercent = TYL_Random(random_instance, 25, 90)

    obj:setHealth(math.floor(maxHealth * (1 - damagePercent / 100)))
    U.TYL_MarkEditedAt(square:getX(), square:getY(), square:getZ())
    if isServer() and not NativeSync.isSnapshot() then obj:sync() end

    return true
end

local function TYL_ProcessGenericObject(square, obj, px, py, pz)
    local textureName = obj and obj:getTextureName()

    if not textureName or not TYL_StartsWith(TYL_ToString(textureName), "d_generic_") then
        return false
    end

    local replacement = IsoObject.new((TYL_C.cell or TYL_C.apiCell()), square, TYL_ToString(textureName))
    if not replacement then return false end
    local custom = TYL_DATA.customName[TYL_ToString(textureName)]
    if custom then replacement:setName(custom) end

    if not TYL_SafeRemoveObject(square, obj, px, py, pz) then return false end
    if not TYL_AddObject(square, replacement, px, py, pz) then return false end
    U.TYL_Tx(replacement)

    return true
end

local TYL_Hash2D = U.TYL_Hash2D
local function TYL_IndoorVegOnBlend(square, x, y, z)
    if isClient() or not square then
        return
    end
    local cfg = Cfg.TYL_GetConfig and Cfg.TYL_GetConfig() or nil
    if not cfg or not cfg.optimization or not cfg.optimization.grass then
        return
    end
    local chance = TYL_ToNumber(cfg.interiorSpreadChance) or 0
    local bonus = TYL_ToNumber(cfg.overgrowthOpeningBonusPercentage) or 0
    if chance <= 0 or bonus <= 0 then
        return
    end
    if not TYL_ZInVerticalRange(z, TYL_DATA.GRASS_MAX_Z) then
        return
    end
    local t = TYL_TerrainAt(square, x, y, z)
    if TYL_Outside(t) or not TYL_HasRoom(t) or not TYL_Solid(t) then
        return
    end
    local md = square:getModData()
    if not md or md.TYLIV then
        return
    end
    md.TYLIV = true
    if TYL_C.holdFlushAt then TYL_C.holdFlushAt(x, y, z) end
    if TYL_SquareHasGroundCover(square, x, y, z) then
        return
    end
    if TYL_Hash2D(x, y, 4711 + z * 13) * 100 < chance then
        local list = TYL_DATA.grass
        if list and #list > 0 then
            local i = 1 + math.floor(TYL_Hash2D(x, y, 4721 + z * 13) * #list)
            if i > #list then i = #list end
            TYL_PlaceObject(square, list[i], x, y, z)
        end
    end
    local bushes = TYL_ToNumber(cfg.bushesPercentage) or 0
    if cfg.bushesIndoor and bushes > 0 and TYL_Hash2D(x, y, 4733 + z * 13) * 100 < bushes * 0.5 then
        TYL_SpawnBushIndoorRoof(square, cfg, x, y, z)
    end
end
M.TYL_IndoorVegOnBlend = TYL_IndoorVegOnBlend
TYL_C.indoorVegOnBlend = TYL_IndoorVegOnBlend

function M.TYL_RequiresLiveObjectDecay(obj, cfg)
    if cfg.fencePercentage > 0 and TYL_IsBreakableFence(obj) then return true end
    local window = TYL_InstanceOf(obj, "IsoWindow")
    local door = TYL_InstanceOf(obj, "IsoDoor")
    if not (door or window) or obj:isDestroyed() then return false end
    return (window and cfg.ruinedWindowPercentage > 0)
        or (door and cfg.ruinedDoorPercentage > 0)
        or (cfg.optimization.barricades and cfg.barricadePercentage > 0)
end

M.TYL_FindNearestOpening = TYL_FindNearestOpening
M.TYL_ProcessBarricade = TYL_ProcessBarricade
M.TYL_ProcessDamagedObject = TYL_ProcessDamagedObject
M.TYL_ProcessFenceDamage = TYL_ProcessFenceDamage
M.TYL_ProcessGenericObject = TYL_ProcessGenericObject
M.TYL_ProcessRuinedWindowDoor = TYL_ProcessRuinedWindowDoor
M.TYL_SpawnOpeningCluster = TYL_SpawnOpeningCluster

return M
