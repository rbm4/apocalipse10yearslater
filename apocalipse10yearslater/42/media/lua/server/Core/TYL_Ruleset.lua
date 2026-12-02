local M = {}

local TYL_C = require("Core/TYL_Cache")
local Opt = require("Core/TYL_Optimization")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local Cluster = require("Vegetation/TYL_Cluster")
local VB = require("Vegetation/TYL_VegetationBlend")
local VegFix = require("Vegetation/TYL_VegFix")
local Trees = require("Vegetation/TYL_Trees")
local Grass = require("Vegetation/TYL_Grass")
local Bushes = require("Vegetation/TYL_Bushes")
local Vines = require("Vegetation/TYL_Vines")
local Roads = require("Urban/TYL_Roads")
local Interior = require("Urban/TYL_Interior")
local Bar = require("Urban/TYL_Barricades")
local Animals = require("Vegetation/TYL_Animals")
local MP = require("Core/TYL_Multiplayer")
local OD = require("Urban/TYL_ObjectDecay")
local VehGen = require("Urban/TYL_VehicleGeneration")
local function info(...) if TYL_VERBOSE then print(...) end end

local SQ = U.SQ
local TYL_AddObject = U.TYL_AddObject
local TYL_B_DrainTick = VB.TYL_B_DrainTick
local TYL_B_HasQueued = VB.TYL_B_HasQueued
local TYL_B_InvalidateTopologyAround = VB.TYL_B_InvalidateTopologyAround
local TYL_B_MigrateSealedSquare = VB.TYL_B_MigrateSealedSquare
local function TYL_GroundAffinity(x, y, z, kind)
    local f = VB.TYL_B_GroundAffinity
    return f and f(x, y, z, kind) or 1
end
local TYL_B_OnSquareProcessed = VB.TYL_B_OnSquareProcessed
local TYL_B_PATTERN_VERSION = VB.TYL_B_PATTERN_VERSION
local TYL_B_ResetStabilityAt = VB.TYL_B_ResetStabilityAt
local TYL_CheckSquareOn = U.TYL_CheckSquareOn
local TYL_CheckWaterOn = U.TYL_CheckWaterOn
local TYL_IsRoadOn = U.TYL_IsRoadOn
local TYL_ClearTickCaches = U.TYL_ClearTickCaches
local TYL_DATA = Cfg.TYL_DATA
if TYL_DATA and TYL_DATA.BUILD_ID ~= "4a3cc84b" then
    print("TYL: WARNING - TYL_Ruleset.lua and TYL_Data.lua come from different packages - mixed mod files, reinstall all files of one package")
end
local TYL_DirtyTile = U.TYL_DirtyTile
local TYL_DirtyTileAt = U.TYL_DirtyTileAt
local TYL_FindNearbyBush = Cluster.TYL_FindNearbyBush
local TYL_FindNearestOpening = Interior.TYL_FindNearestOpening
local TYL_Floor = U.TYL_Floor
local TYL_GetConfig = Cfg.TYL_GetConfig
local TYL_GetValidAnimalDefs = Animals.TYL_GetValidAnimalDefs
local TYL_HasRoom = U.TYL_HasRoom
local TYL_HasVegetationSourceNear = Cluster.TYL_HasVegetationSourceNear
local TYL_IsNaturalFloor = Cluster.TYL_IsNaturalFloor
local TYL_IsObjectBlockingTree = Cluster.TYL_IsObjectBlockingTree
local TYL_IsRoad = U.TYL_IsRoad
local TYL_IsSquareInRange = Opt.TYL_IsSquareInRange
local TYL_IsXYInRange = Opt.TYL_IsXYInRange
local TYL_IsUrbanObject = Cluster.TYL_IsUrbanObject
local TYL_MarkTileDone = U.TYL_MarkTileDone
local TYL_NamesAt = U.TYL_NamesAt
local TYL_ObjList = U.TYL_ObjList
local TYL_ObjListAt = U.TYL_ObjListAt
local TYL_Outside = U.TYL_Outside
local TYL_PatchNoise = Cluster.TYL_PatchNoise
local TYL_PlaceObject = U.TYL_PlaceObject
local TYL_ProcessBarricade = Interior.TYL_ProcessBarricade
local TYL_ProcessDamagedObject = Interior.TYL_ProcessDamagedObject
local TYL_ProcessFenceDamage = Interior.TYL_ProcessFenceDamage
local TYL_ProcessGenericObject = Interior.TYL_ProcessGenericObject
local TYL_ProcessRuinedWindowDoor = Interior.TYL_ProcessRuinedWindowDoor
local TYL_ProcessSquareBarricades = Bar.TYL_ProcessSquareBarricades
local TYL_ProcessSquareOvergrowth = OD.TYL_ProcessSquareOvergrowth
local TYL_ProcessVine = Vines.TYL_ProcessVine
local TYL_Random = U.TYL_Random
local TYL_RandomElement = U.TYL_RandomElement
local TYL_SafeRemoveObject = U.TYL_SafeRemoveObject
local TYL_Solid = U.TYL_Solid
local TYL_SpawnBush = Bushes.TYL_SpawnBush
local TYL_SpawnBushCluster = Bushes.TYL_SpawnBushCluster
local TYL_SpawnBushIndoorRoof = Bushes.TYL_SpawnBushIndoorRoof
local TYL_SpawnLeafCluster = Grass.TYL_SpawnLeafCluster
local TYL_SpawnOpeningCluster = Interior.TYL_SpawnOpeningCluster
local TYL_SpawnRoadCustomGrassCluster = Roads.TYL_SpawnRoadCustomGrassCluster
local TYL_SpawnRoadGrassCluster = Roads.TYL_SpawnRoadGrassCluster
local TYL_SpawnTrashCluster = Grass.TYL_SpawnTrashCluster
local TYL_SpawnTree = Trees.TYL_SpawnTree
local TYL_SpawnTreeCluster = Trees.TYL_SpawnTreeCluster
local TYL_SpreadMinDistance = Cluster.TYL_SpreadMinDistance
local TYL_Sprite = U.TYL_Sprite
local TYL_SpriteOrMissing = U.TYL_SpriteOrMissing
local TYL_SquareHasGroundCover = Cluster.TYL_SquareHasGroundCover
local TYL_StartsWith = U.TYL_StartsWith
local TYL_TerrainAt = U.TYL_TerrainAt
local TYL_TileKey = U.TYL_TileKey
local TYL_ToNumber = U.TYL_ToNumber
local TYL_ToString = U.TYL_ToString
local TYL_TouchPlayerBox = MP.TYL_TouchPlayerBox
local TYL_UpdatePlayerBoxes = MP.TYL_UpdatePlayerBoxes
local TYL_VegetationPressure = Cluster.TYL_VegetationPressure
local TYL_ZInLimit = U.TYL_ZInLimit
local TYL_ZInVerticalRange = U.TYL_ZInVerticalRange
local random_instance = U.random_instance
local TYL_Abs = math.abs
local TYL_Ceil = math.ceil
local TYL_NowMs = U.TYL_NowMs
local TYL_ProcessSquareVehicles = VehGen.TYL_ProcessSquareVehicles

local Rec = (function()
local M = {}

local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")

local TYL_DATA = Cfg.TYL_DATA
local TYL_Hash2D = U.TYL_Hash2D
local TYL_StartsWith = U.TYL_StartsWith
local TYL_ToNumber = U.TYL_ToNumber

local FP_VERSION = "RV1"

local FEATURES = {
    { id = "trees",  flag = "trees",  pct = { "treePercentage", "treePercentageOnRoad" }, cl = "trees", seed = 5101 },
    { id = "bushes", flag = "bushes", pct = { "bushesPercentage", "bushesPercentageOnRoad" }, cl = "bushes", seed = 5102 },
    { id = "grass",  flag = "grass",  pct = { "grassPercentage", "grassPercentageOnRoad" }, cl = "grass", seed = 5103 },
    { id = "custom", flag = "grass",  pct = { "customGrassPercentage", "customGrassPercentageOnRoad" }, seed = 5104 },
    { id = "leaves", flag = nil,      pct = { "floorleavesPercentage", "floorleavesPercentageOnRoad" }, cl = "floorleaves", seed = 5105 },
    { id = "vines",  flag = "vines",  pct = { "vinePercentage", "vinePercentage" }, cl = "vines", seed = 5106 },
}
M.FEATURES = FEATURES
local FEATURE_BY_ID = {}
for i = 1, #FEATURES do
    FEATURE_BY_ID[FEATURES[i].id] = FEATURES[i]
end

local EXTRA_NUM = { "overgrowthOpeningBonusPercentage", "overgrowthOpeningRadius",
    "roadClusterDropoffPercentage", "noiseSizePercentage", "noiseStyle", "verticalRadius" }
local EXTRA_BOOL = { "bushesIndoor", "grassOverlayMode", "blendEnabled" }
local EXTRA_OPT = { "vineNeighbor" }

local function num(v)
    local n = TYL_ToNumber(v)
    if not n then
        return 0
    end
    return n
end

local function isOn(cfg, f)
    if f.flag == nil then
        return true
    end
    return cfg.optimization ~= nil and cfg.optimization[f.flag] == true
end

local function chance(cfg, f, road)
    if not isOn(cfg, f) then
        return 0
    end
    local v = num(cfg[f.pct[road and 2 or 1]])
    if v < 0 then v = 0 end
    if v > 100 then v = 100 end
    return v
end

function M.Fingerprint(cfg)
    local parts = { FP_VERSION }
    for i = 1, #FEATURES do
        local f = FEATURES[i]
        local p = f.id .. "=" .. (isOn(cfg, f) and "1" or "0")
            .. ":" .. num(cfg[f.pct[1]]) .. ":" .. num(cfg[f.pct[2]])
        local c = f.cl and cfg.clusters and cfg.clusters[f.cl]
        if c then
            p = p .. ":" .. num(c.size) .. ":" .. num(c.shape) .. ":" .. num(c.seamless) .. ":" .. num(c.chance)
        end
        parts[#parts + 1] = p
    end
    for i = 1, #EXTRA_NUM do
        parts[#parts + 1] = EXTRA_NUM[i] .. "=" .. num(cfg[EXTRA_NUM[i]])
    end
    for i = 1, #EXTRA_BOOL do
        parts[#parts + 1] = EXTRA_BOOL[i] .. "=" .. (cfg[EXTRA_BOOL[i]] == true and "1" or "0")
    end
    for i = 1, #EXTRA_OPT do
        local o = cfg.optimization and cfg.optimization[EXTRA_OPT[i]]
        parts[#parts + 1] = EXTRA_OPT[i] .. "=" .. (o == true and "1" or "0")
    end
    return table.concat(parts, "|")
end

local ParsedCache = {}
function M.Parse(fp)
    local hit = ParsedCache[fp]
    if hit then
        return hit
    end
    local t = { feat = {}, extra = {} }
    for part in string.gmatch(fp, "[^|]+") do
        local k, v = string.match(part, "^([^=]+)=(.*)$")
        if k then
            local f = FEATURE_BY_ID[k]
            if f then
                local vals = {}
                for n in string.gmatch(v, "[^:]+") do
                    vals[#vals + 1] = TYL_ToNumber(n) or 0
                end
                local on = vals[1] == 1
                t.feat[k] = {
                    on = on,
                    off = on and (vals[2] or 0) or 0,
                    road = on and (vals[3] or 0) or 0,
                    cluster = table.concat(vals, ":", 4),
                }
            else
                t.extra[k] = TYL_ToNumber(v) or 0
            end
        end
    end
    ParsedCache[fp] = t
    return t
end

local Store = nil
local CurEpoch = nil
local CurFp = nil

local function GetStore()
    if Store then
        return Store
    end
    local s = nil
    if ModData and ModData.getOrCreate then
        pcall(function() s = ModData.getOrCreate("TYL_Reconcile") end)
    end
    if not s then
        s = TYL_C._reconcileStore or {}
        TYL_C._reconcileStore = s
    end
    Store = s
    return s
end

function M.SyncEpoch(cfg)
    if not cfg then
        return CurEpoch
    end
    local fp = M.Fingerprint(cfg)
    if fp == CurFp and CurEpoch then
        return CurEpoch
    end
    local s = GetStore()
    if s.fp == nil then
        s.fp = {}
    end
    local found = nil
    for e, v in pairs(s.fp) do
        if v == fp then
            found = TYL_ToNumber(e)
            break
        end
    end
    if not found then
        local n = (TYL_ToNumber(s.n) or 0) + 1
        s.n = n
        s.fp[n] = fp
        found = n
    end
    if s.base == nil then
        s.base = found
    end
    local changed = CurEpoch ~= nil and CurEpoch ~= found
    s.cur = found
    CurEpoch, CurFp = found, fp
    if changed then
        TYL_C.stats.reconcileEpochs = (TYL_C.stats.reconcileEpochs or 0) + 1
    end
    return found, changed
end

function M.CurrentEpoch()
    return CurEpoch
end

function M.BaseEpoch()
    local s = GetStore()
    return TYL_ToNumber(s.base) or CurEpoch
end

local function FpOf(epoch)
    local s = GetStore()
    return s.fp and (s.fp[epoch] or s.fp[TYL_ToNumber(epoch)])
end

function M._Reset()
    Store, CurEpoch, CurFp = nil, nil, nil
    ParsedCache = {}
end

local FAMILIES = {
    { "e_newgrass_", "grass" },
    { "d_plants_tyl_", "custom" },
    { "d_floorleaves_", "leaves" },
    { "f_bushes_", "bushes" },
    { "f_wallvines_", "vines" },
}
local TreePrefixes = nil
local function BuildTreePrefixes()
    local set, out = {}, {}
    local list = TYL_DATA.trees
    if type(list) == "table" then
        for i = 1, #list do
            local base = list[i] and string.match(list[i], "^(e_%a+)")
            if base and not set[base] then
                set[base] = true
                out[#out + 1] = base
            end
        end
    end
    TreePrefixes = out
    return out
end

local FeatureMemo = {}
function M.FeatureOf(name)
    if type(name) ~= "string" then
        return nil
    end
    local hit = FeatureMemo[name]
    if hit ~= nil then
        return hit or nil
    end
    local f = false
    for i = 1, #FAMILIES do
        if TYL_StartsWith(name, FAMILIES[i][1]) then
            f = FAMILIES[i][2]
            break
        end
    end
    if not f then
        local tp = TreePrefixes or BuildTreePrefixes()
        for i = 1, #tp do
            if TYL_StartsWith(name, tp[i]) then
                f = "trees"
                break
            end
        end
    end
    FeatureMemo[name] = f
    return f or nil
end

local function ObjName(obj)
    local nm = nil
    pcall(function()
        if obj.getSpriteName then nm = obj:getSpriteName() end
        if (nm == nil or nm == "") and obj.getSprite then
            local s = obj:getSprite()
            nm = s and s:getName() or nil
        end
    end)
    return nm
end
M.ObjName = ObjName

local function OnPlaced(square, obj)
    local nm = ObjName(obj)
    if not M.FeatureOf(nm) then
        return
    end
    local md = nil
    pcall(function() md = square:getModData() end)
    if not md then
        return
    end
    local cur = md.TYLOWN
    if cur == nil or cur == "" then
        md.TYLOWN = nm
    else
        md.TYLOWN = cur .. "," .. nm
    end
end
M.OnPlaced = OnPlaced
TYL_C.onPlaced = OnPlaced

local function SplitOwn(s)
    local out = {}
    if type(s) == "string" then
        for nm in string.gmatch(s, "[^,]+") do
            out[#out + 1] = nm
        end
    end
    return out
end
M.SplitOwn = SplitOwn

local function FloorName(square)
    local nm = nil
    pcall(function()
        local f = square:getFloor()
        if f then nm = ObjName(f) end
    end)
    return nm
end

function M.OnSealed(square, md)
    if CurEpoch then
        md.TYLVC = CurEpoch
    end
    local fl = FloorName(square)
    if fl then
        md.TYLOF = fl
    end
end

local function ObjectsOf(square)
    local out = {}
    pcall(function()
        local list = square:getObjects()
        for i = 0, list:size() - 1 do
            out[#out + 1] = list:get(i)
        end
    end)
    return out
end

local function HasPlayerBuilt(objs)
    if not instanceof then
        return false
    end
    for i = 1, #objs do
        local o = objs[i]
        local ok, r = pcall(instanceof, o, "IsoThumpable")
        if ok and r then
            return true
        end
    end
    return false
end

local function TopUp(old, new)
    if new <= old then
        return 0
    end
    if old >= 100 then
        return 0
    end
    return 100 * (new - old) / (100 - old)
end
M.TopUp = TopUp

local AddCfgCache = {}
local function AddCfg(cfg, oldP, newP, oldE)
    local key = tostring(oldE) .. ">" .. tostring(CurEpoch)
    local hit = AddCfgCache[key]
    if hit and hit._src == cfg then
        return hit.cfg, hit.any
    end
    local c = {}
    for k, v in pairs(cfg) do
        c[k] = v
    end
    local opt = {}
    for k, v in pairs(cfg.optimization or {}) do
        opt[k] = v
    end
    c.optimization = opt
    local any = false
    for i = 1, #FEATURES do
        local f = FEATURES[i]
        local o, n = oldP.feat[f.id], newP.feat[f.id]
        local tOff = TopUp(o and o.off or 0, n and n.off or 0)
        local tRoad = TopUp(o and o.road or 0, n and n.road or 0)
        c[f.pct[1]] = tOff
        c[f.pct[2]] = tRoad
        if f.id == "vines" then c.vinePercentage = tOff end
        if tOff > 0 or tRoad > 0 then any = true end
    end
    opt.animals, opt.stories, opt.cracks, opt.walls = false, false, false, false
    opt.roofs, opt.generic, opt.barricades, opt.overgrowth = false, false, false, false
    c.animalsPercentage, c.vehiclePercentage = 0, 0
    c.trashPercentage, c.trashNearObjectsPercentage = 0, 0
    c.trashOnRoadPercentage, c.trashPercentageInterior = 0, 0
    c.storiesPercentage, c.damagedObjectsPercentage = 0, 0
    local og = oldP.feat.grass
    local ng = newP.feat.grass
    if not (ng and og and ng.off > og.off) then
        c.overgrowthOpeningBonusPercentage = 0
    end
    c.bushesIndoor = cfg.bushesIndoor == true and not (oldP.extra.bushesIndoor == 1)
    if c.bushesIndoor then any = true end
    AddCfgCache[key] = { _src = cfg, cfg = c, any = any }
    return c, any
end

local function LastNamed(objs, name)
    for i = #objs, 1, -1 do
        if ObjName(objs[i]) == name then
            return objs[i], i
        end
    end
    return nil
end

function M.Reconcile(square, md, x, y, z, cfg, gen)
    local cur = CurEpoch
    if not cur then
        return false
    end
    local oldE = TYL_ToNumber(md.TYLVC) or M.BaseEpoch()
    if oldE == cur then
        md.TYLVC = cur
        return false
    end
    local oldFp, newFp = FpOf(oldE), FpOf(cur)
    if not oldFp or not newFp or oldFp == newFp then
        md.TYLVC = cur
        return false
    end
    local oldP, newP = M.Parse(oldFp), M.Parse(newFp)
    local stats = TYL_C.stats
    stats.reconciled = (stats.reconciled or 0) + 1

    local road = gen.isRoad and gen.isRoad(square, x, y, z) or false
    local objs = ObjectsOf(square)
    local changed = false

    local own = SplitOwn(md.TYLOWN)
    if #own > 0 then
        local avail = {}
        for i = 1, #objs do
            local nm = ObjName(objs[i])
            if nm then avail[nm] = (avail[nm] or 0) + 1 end
        end
        local kept = {}
        for i = 1, #own do
            local nm = own[i]
            if (avail[nm] or 0) > 0 then
                avail[nm] = avail[nm] - 1
                kept[#kept + 1] = nm
            else
                md.TYLVCLR = true
            end
        end
        own = kept
    end

    local keepOwn = {}
    local legacy = md.TYLOWN == nil
    local removedAny = false
    local function thin(nm, idx)
        local fid = M.FeatureOf(nm)
        local f = fid and FEATURE_BY_ID[fid]
        if not f then
            return false
        end
        local o, n = oldP.feat[fid], newP.feat[fid]
        local co = o and (road and o.road or o.off) or 0
        local cn = n and (road and n.road or n.off) or 0
        if n and not n.on then cn = 0 end
        if cn >= co then
            return false
        end
        local keep = (co > 0) and (cn / co) or 0
        return TYL_Hash2D(x * 7 + idx, y, f.seed) >= keep
    end
    local recCustom = 0
    for i = 1, #own do
        if TYL_StartsWith(own[i], "d_plants_tyl_") then recCustom = recCustom + 1 end
    end
    local seenCustom = 0
    for i = 1, #objs do
        local nm = ObjName(objs[i])
        if nm and TYL_StartsWith(nm, "d_plants_tyl_") then
            seenCustom = seenCustom + 1
            if seenCustom > recCustom and thin(nm, 1000 + i) then
                if gen.remove(square, objs[i], x, y, z) then
                    removedAny = true
                end
            end
        end
    end
    if not legacy then
        objs = ObjectsOf(square)
        for i = 1, #own do
            local nm = own[i]
            if thin(nm, i) then
                local obj, oi = LastNamed(objs, nm)
                if obj and gen.remove(square, obj, x, y, z) then
                    table.remove(objs, oi)
                    removedAny = true
                else
                    keepOwn[#keepOwn + 1] = nm
                end
            else
                keepOwn[#keepOwn + 1] = nm
            end
        end
    end
    if not legacy then
        md.TYLOWN = (#keepOwn > 0) and table.concat(keepOwn, ",") or ""
    end
    if removedAny then
        changed = true
        stats.reconcileRemoved = (stats.reconcileRemoved or 0) + 1
    end

    local addCfg, any = AddCfg(cfg, oldP, newP, oldE)
    local blocked = md.TYLVCLR == true or md.TYLBCLEAN ~= nil
        or (md.TYLOF ~= nil and md.TYLOF ~= FloorName(square))
        or HasPlayerBuilt(objs)
    if any and not blocked then
        local before = TYL_C.spawnedObjects or 0
        if gen.nature then pcall(gen.nature, square, addCfg, x, y, z) end
        if gen.vines and addCfg.vinePercentage > 0 then pcall(gen.vines, square, addCfg, x, y, z) end
        if (TYL_C.spawnedObjects or 0) ~= before then
            changed = true
            stats.reconcileAdded = (stats.reconcileAdded or 0) + 1
        end
    elseif any and blocked then
        stats.reconcileBlocked = (stats.reconcileBlocked or 0) + 1
    end

    local ob, nb = oldP.extra.blendEnabled == 1, newP.extra.blendEnabled == 1
    if ob and not nb then
        if gen.blendStrip then gen.blendStrip(x, y, z) end
    elseif nb and not ob then
        if gen.blendRepaint then gen.blendRepaint(x, y, z) end
    elseif nb and changed then
        if gen.blendAdded then gen.blendAdded(square, cfg, x, y, z) end
        if removedAny and gen.blendChanged then gen.blendChanged(x, y, z) end
    end

    md.TYLVC = cur
    return changed
end

local POLL_TICKS = 600
local lastPoll = 0
function M.Poll(tick, rebuildCfg, onChanged)
    if isClient() then
        return false
    end
    if tick - lastPoll < POLL_TICKS then
        return false
    end
    lastPoll = tick
    local cfg = rebuildCfg()
    if not cfg then
        return false
    end
    local _, changed = M.SyncEpoch(cfg)
    if changed then
        AddCfgCache = {}
        if onChanged then onChanged(cfg) end
        return true
    end
    return false
end

return M
end)()

TYL_C.STAGE_NAMES = { "vegfix", "nature", "objects", "damaged", "barricades", "overgrowth", "blend" }
local function TYL_RunStage(name, fn, square, cfg, x, y, z)
    local sm = TYL_C.stageMs
    local t0 = sm and TYL_NowMs() or 0
    local ok, err = pcall(fn, square, cfg, x, y, z)
    if sm then
        sm[name] = (sm[name] or 0) + (TYL_NowMs() - t0)
    end
    if not ok then
        TYL_C.stats.stageFails = (TYL_C.stats.stageFails or 0) + 1
        if TYL_C.stats.stageFails <= 5 then
            print("TYL: " .. name .. " stage failed at " .. tostring(x) .. "," .. tostring(y) .. "," .. tostring(z)
                .. " - " .. tostring(err))
        end
    end
    return ok
end

TYL_C.holdable = function(nm)
    return Rec.FeatureOf(nm) ~= nil or TYL_StartsWith(nm, "trash_01_")
end

local function TYL_SpawnAnimalNow(x, y, z, animalType, breed, entry, validDefs)
    local okAnimal, animal =
        pcall(addAnimal, (TYL_C.cell or TYL_C.apiCell()), x, y, z, animalType, breed, false)

    if okAnimal and animal and TYL_ToString(animal) ~= "null" then
        local adefOk = true
        local getAdef = animal.getAdef
        if getAdef then
            local okAd, ad = pcall(getAdef, animal)
            adefOk = okAd and ad ~= nil and TYL_ToString(ad) ~= "null"
        end
        local getData = animal.getData
        if adefOk and getData then
            local okDt, dt = pcall(getData, animal)
            adefOk = okDt and dt ~= nil and TYL_ToString(dt) ~= "null"
        end
        if not adefOk then
            entry.bad = true
            local keep = {}
            for vi = 1, #validDefs do
                if not validDefs[vi].bad then keep[#keep + 1] = validDefs[vi] end
            end
            for vi = #validDefs, 1, -1 do validDefs[vi] = nil end
            for vi = 1, #keep do validDefs[vi] = keep[vi] end
            if not TYL_C.animalBadWarned then
                TYL_C.animalBadWarned = true
                info("TYL: animal type '" .. tostring(animalType) .. "' has no animal definition - skipped")
            end
            pcall(function() animal:removeFromSquare() end)
            TYL_C.stats.animalsRejected = (TYL_C.stats.animalsRejected or 0) + 1
            animal = nil
        end
    end

    if animal and okAnimal and TYL_ToString(animal) ~= "null" then
        local addToWorld = animal.addToWorld
        local okAdd = addToWorld and pcall(addToWorld, animal)
        local addedToWorld = okAdd and true or false
        if okAdd then
            local randomizeAge = animal.randomizeAge
            if randomizeAge then
                pcall(randomizeAge, animal)
            end
            local broken = false
            if animal.getAdef then
                local okAd, ad = pcall(animal.getAdef, animal)
                broken = not (okAd and ad ~= nil and TYL_ToString(ad) ~= "null")
            end
            if not broken and animal.getData then
                local okDt, dt = pcall(animal.getData, animal)
                broken = not (okDt and dt ~= nil and TYL_ToString(dt) ~= "null")
            end
            if broken then
                pcall(function() animal:removeFromWorld() end)
                pcall(function() animal:removeFromSquare() end)
                TYL_C.stats.animalsRejected = (TYL_C.stats.animalsRejected or 0) + 1
                okAdd = false
            end
        end
        if okAdd then

            if not TYL_C.animalSpawned then
                TYL_C.animalSpawned = true
                info("TYL: first live animal spawned at " .. x .. "," .. y .. "," .. z .. " (" .. tostring(animalType) .. ")")
            end
        elseif animal and not addedToWorld then
            pcall(function() animal:removeFromSquare() end)
        end
    end
end
TYL_C.heavyRun = TYL_C.heavyRun or {}
TYL_C.heavyRun.animal = function(j)
    TYL_SpawnAnimalNow(j.x, j.y, j.z, j.animalType, j.breed, j.entry, j.validDefs)
end

local function TYL_ProcessSquareNature(square, cfg, px, py, pz)
    if not square then
        return
    end

    local z = pz or square:getZ()
    local x = px or square:getX()
    local y = py or square:getY()
    local terrain = TYL_TerrainAt(square, x, y, z)
    local isRoad = false

    if TYL_ZInLimit(z, TYL_DATA.VEHICLES_MAX_Z) then
        isRoad = TYL_IsRoadOn(terrain)

        if isRoad then
            TYL_ProcessSquareVehicles(square, cfg, x, y, z)
        end

        if cfg.optimization.animals and cfg.animalsPercentage >= TYL_Random(random_instance, 1, 500) then
            if TYL_Random(random_instance, 1, 20) == 1 and square:isOutside() then
                local validDefs = TYL_GetValidAnimalDefs()

                if validDefs and #validDefs > 0 then
                    local entry = TYL_RandomElement(validDefs)
                    local def = entry and entry.def

                    if def and TYL_ToString(def) ~= "null" then
                        local getRandomBreed = def.getRandomBreed
                        local okBreed = false
                        local breed = nil

                        if getRandomBreed then
                            okBreed, breed = pcall(getRandomBreed, def)
                        end
                        local animalType = entry.animalType

                        if okBreed and breed and TYL_ToString(breed) ~= "null" and animalType then
                            TYL_C.HeavyPush({ kind = "animal", x = x, y = y, z = z, animalType = animalType,
                                breed = breed, entry = entry, validDefs = validDefs })
                        end
                    end
                end
            end
        end
    end

    if TYL_CheckSquareOn(terrain) and TYL_Solid(terrain) then
        if isRoad then

            if
                cfg.optimization.trees
                and TYL_ZInLimit(z, TYL_DATA.TREES_MAX_Z)
                and cfg.treePercentageOnRoad >= TYL_Random(random_instance, 1, 101)
                and TYL_C.blendOnBlend and TYL_C.blendOnBlend(square, x, y, z, 1.0)
                and not (TYL_C.isSand and TYL_C.isSand(square, x, y, z))
            then
                TYL_SpawnTree(square, nil, x, y, z)
            end

            if
                cfg.optimization.bushes
                and TYL_ZInLimit(z, TYL_DATA.BUSH_MAX_Z)
                and cfg.bushesPercentageOnRoad * 4 >= TYL_Random(random_instance, 1, 101)
            then
                TYL_SpawnBush(square, x, y, z)
            end

            if
                cfg.optimization.grass
                and TYL_ZInLimit(z, TYL_DATA.GRASS_MAX_Z)
                and cfg.grassPercentageOnRoad >= TYL_Random(random_instance, 1, 101)
            then
                TYL_SpawnRoadGrassCluster(square, cfg, x, y, z)
            end

            if
                TYL_ZInLimit(z, TYL_DATA.FLOORLEAVES_MAX_Z)
                and (TYL_ToNumber(cfg.floorleavesPercentageOnRoad) or 0) >= TYL_Random(random_instance, 1, 101)
                and Cluster.TYL_TreeShare(x, y, z) >= TYL_Random(random_instance, 1, 101)
            then
                TYL_PlaceObject(square, TYL_RandomElement(TYL_DATA.floorleaves), x, y, z)
            end

            if
                cfg.optimization.grass
                and TYL_ZInLimit(z, TYL_DATA.CUSTOM_GRASS_MAX_Z)
                and cfg.customGrassPercentageOnRoad >= TYL_Random(random_instance, 1, 101)
            then
                TYL_SpawnRoadCustomGrassCluster(square, cfg, x, y, z)
            end
        else

            local floorSpriteName = terrain.name

            if floorSpriteName then
                local isNatural = TYL_StartsWith(floorSpriteName, "blends_natural_01")

                if isNatural then

                    if
                        cfg.optimization.trees
                        and TYL_ZInLimit(z, TYL_DATA.TREES_MAX_Z)
                        and cfg.treePercentage * TYL_GroundAffinity(x, y, z, "tree") >= TYL_Random(random_instance, 1, 101)
                    then
                        TYL_SpawnTreeCluster(square, cfg, x, y, z)
                    end

                    if
                        cfg.optimization.bushes
                        and TYL_ZInLimit(z, TYL_DATA.BUSHES_MAX_Z)
                        and cfg.bushesPercentage * TYL_GroundAffinity(x, y, z, "bush") >= TYL_Random(random_instance, 1, 101)
                    then
                        TYL_SpawnBushCluster(square, cfg, x, y, z)
                    end
                end
            end
        end
    end

    if TYL_CheckWaterOn(terrain) then
        if TYL_Solid(terrain) then
            local currentFloorTile = terrain.name

            local isInterior = not TYL_Outside(terrain) or TYL_HasRoom(terrain)

            if (z == 0 and not isRoad) or z ~= 0 then

                if not isInterior and currentFloorTile then
                    local pressure = TYL_VegetationPressure(square, x, y, z)

                    local patch = TYL_PatchNoise(square, cfg, x, y)

                    local bushesPercentage = TYL_ToNumber(cfg.bushesPercentage) or 0

                    if
                        cfg.optimization.bushes
                        and TYL_ZInVerticalRange(z, TYL_DATA.BUSH_MAX_Z)
                        and (bushesPercentage * pressure * patch * TYL_GroundAffinity(x, y, z, "bush")) >= TYL_Random(random_instance, 1, 101)
                        and not TYL_IsObjectBlockingTree(square, x, y, z)
                        and not TYL_FindNearbyBush(square, TYL_SpreadMinDistance(cfg.clusters.bushes) - 1, x, y, z)
                    then
                        TYL_SpawnBush(square, x, y, z)
                    end

                    local scatter = TYL_C.groundScatter
                    scatter[1].maxZ = TYL_DATA.GRASS_MAX_Z
                    local grassAff = TYL_GroundAffinity(x, y, z, "grass")
                    scatter[1].chance = cfg.optimization.grass and cfg.grassPercentage * pressure * patch * grassAff or 0
                    scatter[2].maxZ = TYL_DATA.FLOORLEAVES_MAX_Z
                    scatter[2].chance = cfg.floorleavesPercentage
                    scatter[2].nearTree = true
                    scatter[3].maxZ = TYL_DATA.CUSTOM_GRASS_MAX_Z
                    scatter[3].chance = cfg.optimization.grass and cfg.customGrassPercentage * patch * grassAff or 0

                    for si = 1, 3 do
                        local s = scatter[si]
                        if
                            TYL_ZInVerticalRange(z, s.maxZ)
                            and s.chance >= TYL_Random(random_instance, 1, 101)
                            and not TYL_SquareHasGroundCover(square, x, y, z)
                            and (not s.naturalOnly or TYL_IsNaturalFloor(square, x, y, z))
                            and (not s.nearTree or Cluster.TYL_TreeShare(x, y, z) >= TYL_Random(random_instance, 1, 101))
                        then
                            TYL_PlaceObject(square, TYL_RandomElement(s.list), x, y, z)
                        end
                    end
                end
            end
            if cfg.bushesIndoor and cfg.optimization.bushes then
                TYL_SpawnBushIndoorRoof(square, cfg, x, y, z)
            end

            local currentTrashChance = TYL_ToNumber(cfg.trashPercentage) or 0

            local isUrban = false

            if isInterior then
                currentTrashChance = TYL_ToNumber(cfg.trashPercentageInterior) or 0
            elseif isRoad then
                currentTrashChance = TYL_ToNumber(cfg.trashOnRoadPercentage) or 0
            else
                if TYL_HasRoom(terrain) then
                    isUrban = true
                end

                if not isUrban then
                    local objects = TYL_ObjListAt(square, x, y, z)

                    for i = 1, objects.n do
                        if TYL_IsUrbanObject(objects[i]) then
                            isUrban = true
                            break
                        end
                    end
                end

                if isUrban then
                    currentTrashChance = TYL_ToNumber(cfg.trashNearObjectsPercentage) or 0
                end
            end

            currentTrashChance = TYL_ToNumber(currentTrashChance) or 0

            if
                TYL_ZInVerticalRange(z, TYL_DATA.TRASH_MAX_Z)
                and currentTrashChance > 0
                and currentTrashChance >= TYL_Random(random_instance, 1, 101)
            then
                if isUrban and not isInterior and not isRoad then
                    TYL_SpawnTrashCluster(square, cfg, x, y, z)
                else
                    local currentFloorName = terrain.name

                    if currentFloorName then
                        local roll = TYL_Random(random_instance, 0, 51)

                        local spriteType = "trash_01_" .. TYL_ToString(roll)

                        local newSprite = IsoObject.new((TYL_C.cell or TYL_C.apiCell()), square, spriteType)

                        if newSprite then
                            TYL_AddObject(square, newSprite, x, y, z)
                            if U.TYL_InteractiveSprite(spriteType) then
                                square:RecalcProperties()
                            end
                            U.TYL_Tx(newSprite)
                        end
                    end
                end
            end

            if cfg.optimization.stories and TYL_ZInLimit(z, TYL_DATA.STORIES_MAX_Z) then
                if cfg.storiesPercentage >= TYL_Random(random_instance, 1, 1001) then
                    if TYL_Random(random_instance, 0, 200) == 1 then
                        local zone = square:getZone()
                        local squareChunk = square:getChunk()
                        local storyName = TYL_RandomElement(TYL_DATA.stories)

                        if storyName then
                            local rzs = getWorld():getRandomizedZoneList():get(storyName)

                            if zone and squareChunk and rzs then
                                local objects = TYL_ObjListAt(square, x, y, z)

                                for i = objects.n, 1, -1 do
                                    local object = objects[i]

                                    if
                                        object
                                        and object:getProperties()
                                        and object:getProperties():has(IsoFlagType.canBeRemoved)
                                    then
                                        TYL_SafeRemoveObject(square, object, x, y, z)
                                    end
                                end

                                local storyZone =
                                    Zone.new("debugstoryzone", "debugstoryzone", x - 20, y - 20, z, x + 20, y + 20)

                                storyZone:setPickedXForZoneStory(x)
                                storyZone:setPickedYForZoneStory(y)
                                storyZone:setX(x - (rzs:getMinimumWidth() / 2))
                                storyZone:setY(y - (rzs:getMinimumHeight() / 2))
                                storyZone:setW(rzs:getMinimumWidth() + 2)
                                storyZone:setH(rzs:getMinimumHeight() + 2)

                                rzs:randomizeZoneStory(storyZone)
                            end
                        end
                    end
                end
            end
        end
    end
end

local function TYL_ProcessSquareDamagedObjects(square, cfg, px, py, pz)
    if not square or cfg.damagedObjectsPercentage <= 0 then
        return
    end

    local objects = TYL_ObjListAt(square, px or square:getX(), py or square:getY(), pz or square:getZ())

    for i = 1, objects.n do
        local obj = objects[i]

        if obj then
            TYL_ProcessDamagedObject(square, obj, cfg)
        end
    end
end

local function TYL_ProcessSquareObjects(square, cfg, px, py, pz)
    if not square then
        return
    end

    local sqZ = pz or square:getZ()
    local x = px or square:getX()
    local y = py or square:getY()

    local objects = TYL_ObjListAt(square, x, y, sqZ)

    if objects.n == 0 then
        return
    end

    local names = TYL_NamesAt(objects)

    for i = objects.n, 1, -1 do
        local obj = objects[i]
        local spriteName = names[i]
        local skipObject = false

        if obj and spriteName then

            if
                cfg.optimization.roofs
                and sqZ > 1
                and SQ.isTileInArray(spriteName, TYL_DATA.roof_top)
                and cfg.roofPercentage >= TYL_Random(random_instance, 1, 101)
            then
                pcall(function()
                    sledgeDestroy(obj)
                end)

                TYL_DirtyTileAt(x, y, sqZ)

                if TYL_Random(random_instance, 1, 100) <= 80 then
                    TYL_PlaceObject(
                        square,
                        TYL_DATA.roof_destroy[TYL_Random(random_instance, 1, #TYL_DATA.roof_destroy + 1)],
                        x,
                        y,
                        sqZ
                    )
                end

                skipObject = true
            end

            if not skipObject and cfg.optimization.cracks then
                if
                    SQ.isTileInArray(spriteName, TYL_DATA.road)
                    and cfg.roadCrackOverlayPercentage >= TYL_Random(random_instance, 1, 101)
                then
                    local blendsType = "street"

                    if TYL_Random(random_instance, 1, 10) == 1 then
                        blendsType = "dirt"
                    end

                    local overlayName = "blends_"
                        .. blendsType
                        .. "overlays_01_"
                        .. TYL_ToString(TYL_Random(random_instance, 0, 31))

                    local overlay = TYL_Sprite(overlayName)

                    if overlay then
                        local att = obj:getAttachedAnimSprite()
                        if not att then
                            obj:setAttachedAnimSprite(ArrayList.new())
                            att = obj:getAttachedAnimSprite()
                        end
                        att:add(overlay:newInstance())

                        obj:transmitUpdatedSpriteToClients()
                        obj:transmitModData()

                        skipObject = true
                    end
                end

                if
                    not skipObject
                    and SQ.isTileInArray(spriteName, TYL_DATA.natural)
                    and not (obj:hasModData() and obj:getModData().TYLPIECE == true)
                    and cfg.dirtCrackOverlayPercentage >= TYL_Random(random_instance, 1, 101)
                then
                    local overlayName = "blends_dirtoverlays_01_" .. TYL_ToString(TYL_Random(random_instance, 0, 31))

                    local overlay = TYL_Sprite(overlayName)

                    if overlay then
                        local att = obj:getAttachedAnimSprite()
                        if not att then
                            obj:setAttachedAnimSprite(ArrayList.new())
                            att = obj:getAttachedAnimSprite()
                        end
                        att:add(overlay:newInstance())

                        obj:transmitUpdatedSpriteToClients()
                        obj:transmitModData()

                        skipObject = true
                    end
                end
            end

            if not skipObject and cfg.optimization.vines then
                TYL_ProcessVine(square, obj, cfg, px, py, sqZ)
            end

            if not skipObject then
                TYL_ProcessFenceDamage(square, obj, cfg, px, py, sqZ)

                TYL_ProcessRuinedWindowDoor(square, obj, cfg, px, py, sqZ)

                if cfg.optimization.barricades then
                    TYL_ProcessBarricade(square, obj, cfg)
                end

                if cfg.optimization.generic then
                    TYL_ProcessGenericObject(square, obj, px, py, sqZ)
                end
            end
        end
    end
end

local RecGen = {
    nature = function(square, cfg, x, y, z)
        TYL_ProcessSquareNature(square, cfg, x, y, z)
    end,
    vines = function(square, cfg, x, y, z)
        local objects = TYL_ObjListAt(square, x, y, z)
        for i = objects.n, 1, -1 do
            local obj = objects[i]
            if obj then
                TYL_ProcessVine(square, obj, cfg, x, y, z)
            end
        end
    end,
    isRoad = function(square, x, y, z)
        return TYL_IsRoadOn(TYL_TerrainAt(square, x, y, z)) and true or false
    end,
    remove = function(square, obj, x, y, z)
        return TYL_SafeRemoveObject(square, obj, x, y, z)
    end,
    blendAdded = function(square, cfg, x, y, z)
        TYL_B_OnSquareProcessed(square, cfg, x, y, z)
    end,
    blendChanged = function(x, y, z)
        if VB.TYL_B_OnVegetationChanged then VB.TYL_B_OnVegetationChanged(x, y, z) end
    end,
    blendStrip = function(x, y, z)
        if VB.TYL_B_StripAt then VB.TYL_B_StripAt(x, y, z) end
    end,
    blendRepaint = function(x, y, z)
        TYL_B_InvalidateTopologyAround(x, y, z, true, false)
    end,
}
M.RecGen = RecGen
M.Rec = Rec

local function TYL_ProcessLoadedSquare(square, cfg, force, sx, sy, sz)
    if isClient() or not square then
        return false
    end

    local x = sx or square:getX()
    local y = sy or square:getY()
    local z = sz or square:getZ()

    local key = TYL_TileKey(x, y, z)

    if TYL_C.doneTiles[key] then
        TYL_C.stats.skipped = TYL_C.stats.skipped + 1
        return false
    end

    local modData = square:getModData()

    if modData["TYLVEG"] or modData["TYLOWN"] ~= nil then
        TYL_RunStage("vegfix", VegFix.TYL_VF_MigrateSquare, square, nil, x, y, z)
    end

    if modData["TYLHOLD"] ~= nil and not (TYL_C.hold and TYL_C.hold[key]) then
        TYL_C.stats.holdRestored = (TYL_C.stats.holdRestored or 0) + U.TYL_HoldRestore(square, x, y, z)
    end

    if modData["TYLVEG"] then
        if TYL_C.hold and TYL_C.hold[key] then
            U.TYL_HoldFlushAt(x, y, z)
        end
        if modData["TYLBMIG"] == nil and cfg and cfg.blendEnabled then
            modData["TYLBMIG"] = true

            if TYL_B_MigrateSealedSquare(square, x, y, z) then
                TYL_C.stats.migrated = (TYL_C.stats.migrated or 0) + 1
            end
        end

        if cfg and cfg.blendEnabled and (modData["TYLBMIGV"] or 0) < TYL_B_PATTERN_VERSION then
            modData["TYLBMIGV"] = TYL_B_PATTERN_VERSION

            if modData["TYLBBLEND"] ~= nil or modData["TYLBFULL"] ~= nil or modData["TYLBFLOOR"] ~= nil
                or (VB.TYL_B_NeedsRepaint and VB.TYL_B_NeedsRepaint(square)) then
                VB.TYL_B_InvalidateForMigration(x, y, z)
                TYL_C.stats.migrated = (TYL_C.stats.migrated or 0) + 1
            end
        end

        local okE, ce = pcall(Rec.CurrentEpoch)
        if not okE then ce = nil end
        if ce and modData["TYLVC"] ~= ce then
            local ok, err = pcall(Rec.Reconcile, square, modData, x, y, z, cfg, RecGen)
            if not ok then
                TYL_C.stats.reconcileFails = (TYL_C.stats.reconcileFails or 0) + 1
                if TYL_C.stats.reconcileFails <= 5 then
                    print("TYL: reconcile failure at " .. x .. "," .. y .. "," .. z .. " - " .. tostring(err))
                end
                modData["TYLVC"] = ce
            end
        end

        TYL_MarkTileDone(key)
        TYL_C.stats.skipped = TYL_C.stats.skipped + 1
        return false
    end

    if not force then
        local inRange

        if sx ~= nil and sy ~= nil then
            inRange = TYL_IsXYInRange(sx, sy, cfg.optimization.radius)
        else
            inRange = TYL_IsSquareInRange(square, cfg.optimization.radius)
        end

        if not inRange then
            TYL_C.stats.deferred = TYL_C.stats.deferred + 1
            return false, true
        end
    end

    local before = TYL_C.mutations
    TYL_C.holdOn = cfg.blendEnabled == true

    TYL_RunStage("nature", TYL_ProcessSquareNature, square, cfg, x, y, z)

    TYL_RunStage("objects", TYL_ProcessSquareObjects, square, cfg, x, y, z)

    TYL_RunStage("damaged", TYL_ProcessSquareDamagedObjects, square, cfg, x, y, z)

    if cfg.optimization.barricades and not cfg.viewpointCompatibility then
        TYL_RunStage("barricades", TYL_ProcessSquareBarricades, square, cfg, x, y, z)
    end

    if cfg.optimization.overgrowth and not cfg.viewpointCompatibility then
        TYL_RunStage("overgrowth", TYL_ProcessSquareOvergrowth, square, cfg, x, y, z)
    end

    TYL_C.holdOn = false

    if TYL_C.mutations ~= before then
        TYL_RunStage("blend", TYL_B_OnSquareProcessed, square, cfg, x, y, z)
        TYL_C.stats.generated = TYL_C.stats.generated + 1
    end

    TYL_C.stats.tiles = TYL_C.stats.tiles + 1

    modData["TYLVEG"] = true
    modData["TYLVEGP"] = nil
    modData["TYLVF"] = VegFix.VERSION
    pcall(Rec.OnSealed, square, modData)
    TYL_MarkTileDone(key)

    if isServer() then
        square:transmitModdata()

        local p = TYL_C.perf
        if p.on and p.w then
            p.w.sealed = p.w.sealed + 1
            p.w.tx = p.w.tx + 1
        end
    end

    return true
end

M.TYL_ProcessLoadedSquare = TYL_ProcessLoadedSquare

return M
