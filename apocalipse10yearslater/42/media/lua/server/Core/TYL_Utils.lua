local NativeSync = require("Core/TYL_NativeSync")
local Progress = require("Core/TYL_DecayProgress")
local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")

local TYL_DATA = Cfg.TYL_DATA

local M = {}

local SQ = {}
local SQ_ROAD = {}
local SQ_DWW, SQ_DWN = nil, nil
for _, n in ipairs({ "blends_street_01_96", "blends_street_01_101", "blends_street_01_102", "blends_street_01_103",
    "blends_street_01_80", "blends_street_01_85", "blends_street_01_86", "blends_street_01_87",
    "blends_street_01_32", "blends_street_01_37", "blends_street_01_38", "blends_street_01_39",
    "blends_street_01_64", "blends_street_01_69", "blends_street_01_70", "blends_street_01_71",
    "blends_street_01_48", "blends_street_01_53", "blends_street_01_54", "blends_street_01_55",
    "blends_natural_01_0", "blends_natural_01_5", "blends_natural_01_6", "blends_natural_01_7" }) do
    SQ_ROAD[n] = true
end

function SQ.isTileInArray(name, arr)
    for i = 1, #arr do
        if arr[i] == name then return true end
    end
    return false
end

local function SQ_IsWater(sq)
    return sq:getProperties():has(IsoFlagType.water)
end

function SQ.checkRoad(sq)
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local spr = objs:get(i):getSprite()
        if spr and spr:getProperties() then
            local nm = spr:getName()
            if nm and SQ_ROAD[nm] then return true end
        end
    end
    return false
end

function SQ.checkSquare(sq)
    if SQ_IsWater(sq) or sq:getRoom() or sq:HasStairs() or not sq:hasFloor(true) then
        return false
    end
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        if instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor()) then
            return false
        end
        local spr = o:getSprite()
        local pr = spr and spr:getProperties()
        if pr and pr:isTable() and pr:isTableTop() then
            return false
        end
    end
    if sq:isSolid() or sq:isSolidTrans() then
        return false
    end
    if SQ_DWW == nil then
        SQ_DWW, SQ_DWN = IsoFlagType.DoorWallW or false, IsoFlagType.DoorWallN or false
    end
    if SQ_DWW then
        local p = sq:getProperties()
        if p:has(SQ_DWW) or p:has(SQ_DWN) then return false end
        local cell = sq:getCell()
        local x, y, z = sq:getX(), sq:getY(), sq:getZ()
        local n = cell:getGridSquare(x + 1, y, z)
        if n and n:getProperties():has(SQ_DWW) then return false end
        n = cell:getGridSquare(x, y + 1, z)
        if n and n:getProperties():has(SQ_DWN) then return false end
    end
    return true
end

function SQ.checkWater(sq)
    return not SQ_IsWater(sq)
end
local TYL_StartsWith = luautils.stringStarts
local TYL_InstanceOf = instanceof

local TYL_PRNG_MODULUS = 2147483647
local TYL_PRNG_MULTIPLIER = 48271

local random_instance = {}

do
    local math_floor = math.floor
    local math_abs = math.abs
    local tonumber_ = tonumber

    local seed = 0

    if type(getTimeInMillis) == "function" then
        local ok, v = pcall(getTimeInMillis)

        if ok and type(v) == "number" then
            seed = math_floor(math_abs(v))
        end
    end

    if seed == 0 and type(os) == "table" and type(os.clock) == "function" then
        local ok, v = pcall(os.clock)

        if ok and type(v) == "number" then
            seed = math_floor(math_abs(v * 1000000))
        end
    end

    seed = (seed % (TYL_PRNG_MODULUS - 1)) + 1

    local state = seed

    local function next_state()
        state = (state * TYL_PRNG_MULTIPLIER) % TYL_PRNG_MODULUS
        return state
    end

    function random_instance.random(self, a, b)
        if a == nil then
            return next_state() / TYL_PRNG_MODULUS
        end

        if b == nil then
            b = a
            a = 0
        end

        a = tonumber_(a)
        b = tonumber_(b)

        if not a or not b then
            return 0
        end

        if a ~= math_floor(a) or b ~= math_floor(b) then
            return a + (b - a) * (next_state() / TYL_PRNG_MODULUS)
        end

        local span = b - a

        if span <= 1 then
            return a
        end

        return a + next_state() % span
    end
end

local TYL_Random = random_instance.random

local function TYL_RandomFloat(rng, a, b)
    a = a or 0
    b = b or 1

    local s = (rng or random_instance)
    return a + (b - a) * s.random(s)
end

local TYL_NowMs = nil
do
    local src = nil

    if type(getTimeInMillis) == "function" then
        if pcall(function()
            return type(getTimeInMillis()) == "number"
        end) then
            src = function()
                local v = getTimeInMillis()
                if type(v) == "number" then
                    return v
                end
                return 0
            end
        end
    end

    if src == nil and type(os) == "table" and type(os.clock) == "function" then
        if pcall(function()
            return type(os.clock()) == "number"
        end) then
            src = function()
                return os.clock() * 1000
            end
        end
    end

    TYL_NowMs = src or function()
        return 0
    end
end
local TYL_Floor = math.floor
local TYL_Ceil = math.ceil
local TYL_Abs = math.abs
local TYL_Min = math.min
local TYL_Max = math.max
local TYL_ToNumber = tonumber
local TYL_ToString = tostring

local function TYL_TileKey(x, y, z)
    return (x * 16384 + y) * 64 + (z + 32)
end

local function TYL_ChunkKey(cx, cy, z)
    return (cx * 16384 + cy) * 8 + z
end

local function TYL_ClearTickCaches()
    local keys = TYL_C.sqKeys
    local cache = TYL_C.sqCache
    for i = 1, TYL_C.sqKeyN do
        cache[keys[i]] = nil
        keys[i] = nil
    end
    TYL_C.sqKeyN = 0

    keys = TYL_C.objKeys
    cache = TYL_C.objCache
    for i = 1, TYL_C.objKeyN do
        cache[keys[i]] = nil
        keys[i] = nil
    end
    TYL_C.objKeyN = 0

    keys = TYL_C.terKeys
    cache = TYL_C.terCache
    local pool = TYL_C.terPool
    local poolN = TYL_C.terPoolN
    local poolCap = TYL_C.TER_POOL_CAP
    for i = 1, TYL_C.terKeyN do
        local key = keys[i]
        local rec = cache[key]
        cache[key] = nil
        keys[i] = nil

        if rec ~= nil and poolN < poolCap then
            rec.sq = nil
            rec.floor = nil
            rec.blendModData = nil
            poolN = poolN + 1
            pool[poolN] = rec
        end
    end
    TYL_C.terKeyN = 0
    TYL_C.terPoolN = poolN

    keys = TYL_C.matKeys
    cache = TYL_C.matCache
    local objCache = TYL_C.matObjCache
    for i = 1, TYL_C.matKeyN do
        local key = keys[i]
        cache[key] = nil
        TYL_C.matBaseCache[key] = nil
        objCache[key] = nil
        keys[i] = nil
    end
    TYL_C.matKeyN = 0
end

local function TYL_DirtyTileAt(x, y, z)
    local key = (x * 16384 + y) * 64 + (z + 32)

    TYL_C.objCache[key] = nil
    TYL_C.terCache[key] = nil
    TYL_C.matCache[key] = nil
    TYL_C.matBaseCache[key] = nil
    TYL_C.matObjCache[key] = nil
    if TYL_C.bsTick and TYL_C.bsTick[key] ~= nil then
        TYL_C.bsTick[key] = nil
    end
    if TYL_C.bPlan and TYL_C.bPlan[key] ~= nil then
        TYL_C.bPlan[key] = nil
    end
    if TYL_C.bsTick0 then TYL_C.bsTick0[key] = nil end
    if TYL_C.bPlan0 then TYL_C.bPlan0[key] = nil end
    if TYL_C.bDirtyOn then
        local ds = TYL_C.bDirtySet
        if not ds[key] and TYL_C.bDirtyN - (TYL_C.bDirtyH or 1) < 65535 then
            ds[key] = true
            local n = TYL_C.bDirtyN + 1
            TYL_C.bDirtyN = n
            TYL_C.bDirtyX[n] = x
            TYL_C.bDirtyY[n] = y
            TYL_C.bDirtyZ[n] = z
        end
    end
    TYL_C.BlendTileDirty(x, y, z)
    TYL_C.mutations = TYL_C.mutations + 1
end

local function TYL_IsClaimedAt(x, y)
    return isServer() and SafeHouse.getSafehouseOverlapping(x, y, x + 1, y + 1) ~= nil
end

local function TYL_CanEditAt(x, y, z)
    -- Scheduled decay installs a guard. Player vegetation removal uses the same edit helpers.
    return not isClient() and (not TYL_C.decayCanEdit
        or (not TYL_IsClaimedAt(x, y) and TYL_C.decayCanEdit(x, y, z)))
end

local function TYL_RecordEdit(x, y, z)
    if isClient() then return end
    local work = TYL_C.decayWork
    if work then
        local key = x .. ":" .. y .. ":" .. z
        local edit = work.edited[key]
        if not edit then
            edit = {x = x, y = y, z = z}
            work.edited[key] = edit
        end
        work.lastEdit = edit
        if TYL_C.decayStageEdits then TYL_C.decayStageEdits[key] = true end
    end
    if z ~= 0 then
        local cell = TYL_C.cell or TYL_C.apiCell()
        local square
        if TYL_C.decaySquareAt then
            square = TYL_C.decaySquareAt(x, y, z)
        elseif cell then
            square = cell:getGridSquare(x, y, z)
        end
        if square then Progress.preserve(square) end
    end
end

local function TYL_MarkEditedAt(x, y, z)
    TYL_RecordEdit(x, y, z)
    TYL_DirtyTileAt(x, y, z)
end

local function TYL_DirtyTile(square)
    if not square then
        return
    end

    TYL_DirtyTileAt(square:getX(), square:getY(), square:getZ())
end

local function TYL_SquareAt(x, y, z)
    if TYL_C.decaySquareAt then return TYL_C.decaySquareAt(x, y, z) end
    local key = (x * 16384 + y) * 64 + (z + 32)
    local cache = TYL_C.sqCache
    local hit = cache[key]

    if hit ~= nil then
        if hit == false then
            return nil
        end

        return hit
    end

    local cell = TYL_C.cell or TYL_C.apiCell()
    local sq = nil

    if cell then
        local ok, result = pcall(cell.getGridSquare, cell, x, y, z)

        if ok and result ~= nil and TYL_ToString(result) ~= "null" then
            sq = result
        end
    end

    cache[key] = sq or false
    local n = TYL_C.sqKeyN + 1
    TYL_C.sqKeyN = n
    TYL_C.sqKeys[n] = key

    return sq
end

local function TYL_ObjListAt(square, x, y, z)
    if not square then
        return TYL_C.EMPTY
    end

    local key = (x * 16384 + y) * 64 + (z + 32)
    local cache = TYL_C.objCache
    local list = cache[key]

    if list ~= nil then
        return list
    end

    if square.getLuaTileObjectList then
        list = square:getLuaTileObjectList()
    end

    if list == nil then
        local objects = square:getObjects()

        list = {}

        if objects then
            for i = 0, objects:size() - 1 do
                list[i + 1] = objects:get(i)
            end
        end
    end

    if list.n == nil then
        list.n = #list
    end

    local held = TYL_C.hold and TYL_C.hold[key]
    if held then
        local n = list.n
        for i = 1, held.n do
            n = n + 1
            list[n] = held[i]
        end
        list.n = n
    end

    list._tylTree = nil
    list._tylBush = nil
    list._tylCrack = nil
    list._tylRoof = nil
    list._tylGroundCover = nil
    list._tylBlocking = nil
    list._tylVine = nil
    list._tylBlendOverlay = nil
    list._tylBlendDuplicate = nil
    list._tylExteriorBroken = nil
    list._tylVegetation = nil
    list._tylNames = nil
    list._tylHasBroken = nil

    cache[key] = list
    local n = TYL_C.objKeyN + 1
    TYL_C.objKeyN = n
    TYL_C.objKeys[n] = key

    return list
end

local function TYL_ObjList(square)
    if not square then
        return TYL_C.EMPTY
    end

    return TYL_ObjListAt(square, square:getX(), square:getY(), square:getZ())
end

local function TYL_NamesAt(objects)
    local names = objects._tylNames

    if names == nil then
        local n = objects.n
        names = {}

        for i = 1, n do
            local obj = objects[i]

            if obj and obj.getSpriteName then
                names[i] = obj:getSpriteName()
            end
        end

        objects._tylNames = names
    end

    return names
end

local function perfEngIn()
    local p = TYL_C.perf
    if p.on then
        p.engDepth = p.engDepth + 1
        if p.engDepth == 1 then p.tEng = TYL_NowMs() end
    end
end

local function perfEngOut()
    local p = TYL_C.perf
    if p.on then
        p.engDepth = p.engDepth - 1
        if p.engDepth == 0 then p.engAccum = p.engAccum + (TYL_NowMs() - p.tEng) end
    end
end

local SPECIAL_CLASSES = { "IsoDoor", "IsoWindow", "IsoThumpable", "IsoBarricade",
    "IsoCurtain", "IsoBrokenGlass", "IsoGenerator", "IsoLightSwitch" }
local PLAIN_OBJECT_NAMES = { IsoObject = true, Tree = true }

TYL_C.hold = {}
TYL_C.holdObj = {}
TYL_C.holdQ, TYL_C.holdQH, TYL_C.holdQT, TYL_C.holdN = {}, 1, 0, 0
TYL_C.holdOn = false
TYL_C.HOLD_MAX_TICKS = 180
TYL_C.HOLD_URGENT_AGE = 10
TYL_C.HOLD_URGENT_PER_TICK = 16
TYL_C.HOLD_NEAR = 40
TYL_C.HOLD_CHECKS = 256
TYL_C.HOLD_PLACE = 400

local function HoldInit()
    if TYL_C.hold == nil then
        TYL_C.hold, TYL_C.holdObj = {}, {}
        TYL_C.holdQ, TYL_C.holdQH, TYL_C.holdQT, TYL_C.holdN = {}, 1, 0, 0
    end
end

local function HoldAdd(square, obj, kind, px, py, pz)
    HoldInit()
    if TYL_C.holdN >= (TYL_C.HOLD_CAP or 4096) then
        return false
    end
    local nm = obj.getSpriteName and obj:getSpriteName() or nil
    local able = TYL_C.holdable
    if not nm or not able or not able(nm) then
        return false
    end
    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()
    local near = TYL_C.holdNear
    if near and not near(x, y, TYL_C.HOLD_NEAR) then
        return false
    end
    if TYL_C.instantR and (not near or near(x, y, TYL_C.instantR)) then
        return false
    end
    if kind ~= "g" and instanceof and instanceof(obj, "IsoTree") then
        kind = "t"
    end
    local key = (x * 16384 + y) * 64 + (z + 32)
    local e = TYL_C.hold[key]
    if not e then
        e = { sq = square, x = x, y = y, z = z, t = TYL_C.tick or 0, n = 0, k = {} }
        TYL_C.hold[key] = e
        TYL_C.holdN = TYL_C.holdN + 1
        local qt = TYL_C.holdQT + 1
        TYL_C.holdQT = qt
        TYL_C.holdQ[qt] = key
    end
    local n = e.n + 1
    e.n = n
    e[n] = obj
    e.k[n] = kind
    local size = 0
    pcall(function() size = square:getObjects():size() end)
    e.i = e.i or {}
    e.i[n] = size + n - 1
    TYL_C.holdObj[obj] = true
    local md = square:getModData()
    local rec = kind .. ":" .. nm
    local cur = md.TYLHOLD
    md.TYLHOLD = (cur == nil or cur == "") and rec or (cur .. "," .. rec)
    TYL_DirtyTileAt(x, y, z)
    TYL_C.spawnedObjects = TYL_C.spawnedObjects + 1
    return true
end

local VEG_GATED = { "e_newgrass_", "d_plants_tyl_", "f_bushes_", "f_wallvines_", "d_floorleaves_" }
local VegGateMemo, VegGateMemoN = {}, 0
local function TYL_VegGated(name)
    if type(name) ~= "string" then
        return false
    end
    local v = VegGateMemo[name]
    if v == nil then
        v = false
        for i = 1, #VEG_GATED do
            local p = VEG_GATED[i]
            if string.sub(name, 1, #p) == p then v = true break end
        end
        if VegGateMemoN >= 4096 then VegGateMemo, VegGateMemoN = {}, 0 end
        VegGateMemo[name] = v
        VegGateMemoN = VegGateMemoN + 1
    end
    return v
end
local function TYL_VegBlocked(square, name, px, py, pz)
    if TYL_C.vegGateBypass or not TYL_VegGated(name) then
        return false
    end
    local x, y, z = px, py, pz
    if not x then
        x, y, z = square:getX(), square:getY(), square:getZ()
    end
    local sand = TYL_C.isSand
    if sand and sand(square, x, y, z) then
        return true
    end
    local gate = TYL_C.vegGate
    return gate ~= nil and not gate(square, x, y, z)
end
TYL_C.vegBlocked = TYL_VegBlocked

local function TYL_AddObject(square, obj, px, py, pz)
    if not square or not obj then
        return false
    end
    local x, y, z = px or square:getX(), py or square:getY(), pz or square:getZ()
    if not TYL_CanEditAt(x, y, z) then return false end
    if TYL_C.vegGate and TYL_C.vegGateChecked ~= obj then
        local okN, nm = pcall(obj.getSpriteName, obj)
        if okN and TYL_VegBlocked(square, nm, px, py, pz) then
            return false
        end
    end
    if TYL_C.holdOn and HoldAdd(square, obj, "o", px, py, pz) then
        return true
    end

    local special = false
    local kind = obj.getObjectName and obj:getObjectName() or nil
    if instanceof and not PLAIN_OBJECT_NAMES[kind] then
        for i = 1, #SPECIAL_CLASSES do
            if instanceof(obj, SPECIAL_CLASSES[i]) then
                special = true
                break
            end
        end
    end

    local add = special and square.AddSpecialObject or square.AddTileObject
    if not add then
        add = square.AddSpecialObject or square.AddTileObject
    end

    if not add then
        return false
    end

    NativeSync.flushSquare(square)
    perfEngIn()
    add(square, obj)
    perfEngOut()
    TYL_MarkEditedAt(x, y, z)

    TYL_C.spawnedObjects = TYL_C.spawnedObjects + 1
    local onPlaced = TYL_C.onPlaced
    if onPlaced then
        pcall(onPlaced, square, obj)
    end
    local odTouch = TYL_C.odTouch
    if odTouch then
        pcall(odTouch, square, obj)
    end

    return true
end

local function TYL_AddTileObject(square, obj, px, py, pz)
    if not square or not obj then
        return false
    end
    local x, y, z = px or square:getX(), py or square:getY(), pz or square:getZ()
    if not TYL_CanEditAt(x, y, z) then return false end
    if TYL_C.vegGate and TYL_C.vegGateChecked ~= obj then
        local okN, nm = pcall(obj.getSpriteName, obj)
        if okN and TYL_VegBlocked(square, nm, px, py, pz) then
            return false
        end
    end
    if TYL_C.holdOn and HoldAdd(square, obj, "g", px, py, pz) then
        return true
    end

    local add = square.AddTileObject

    if not add then
        return false
    end

    NativeSync.flushSquare(square)
    perfEngIn()
    add(square, obj)
    perfEngOut()
    TYL_MarkEditedAt(x, y, z)

    TYL_C.spawnedObjects = TYL_C.spawnedObjects + 1
    local onPlaced = TYL_C.onPlaced
    if onPlaced then
        pcall(onPlaced, square, obj)
    end
    local odTouch = TYL_C.odTouch
    if odTouch then
        pcall(odTouch, square, obj)
    end

    return true
end

local function TYL_Sprite(name)
    if not name then
        return nil
    end

    local cache = TYL_C.spriteCache
    local hit = cache[name]

    if hit ~= nil then
        return hit or nil
    end

    perfEngIn()
    local ok, sprite = pcall(TYL_C.apiSprite, name)
    perfEngOut()

    if not ok then
        sprite = nil
    end

    cache[name] = sprite or false

    local p = TYL_C.perf
    if p.on and p.w then
        p.w.newSprites = p.w.newSprites + 1
    end

    return sprite
end

local function TYL_SpriteOrMissing(name)
    local sprite = TYL_Sprite(name)

    if not sprite then
        TYL_C.stats.spriteMissing = TYL_C.stats.spriteMissing + 1
    end

    return sprite
end

local function TYL_InteractiveSprite(name)
    local cache = TYL_C.interactiveSprites
    local hit = cache[name]

    if hit ~= nil then
        return hit
    end

    local interactive = false
    local sprite = TYL_Sprite(name)

    if sprite then
        pcall(function()
            local props = sprite:getProperties()

            if props == nil then
                return
            end

            if props.has then
                interactive = props:has("Container") == true
                    or props:has("PickUp") == true
            elseif props.Is then
                interactive = props:Is("Container") == true
                    or props:Is("PickUp") == true
            else
                interactive = true
            end
        end)
    end

    cache[name] = interactive
    return interactive
end

local function TYL_PlaceObject(square, spriteName, px, py, pz)
    if not square or not spriteName then
        return nil
    end

    if not TYL_SpriteOrMissing(spriteName) then
        return nil
    end
    if TYL_VegBlocked(square, spriteName, px, py, pz) then
        return nil
    end

    perfEngIn()
    local obj = IsoObject.new((TYL_C.cell or TYL_C.apiCell()), square, spriteName)
    perfEngOut()
    if not obj then
        return nil
    end

    local added
    local overlay = TYL_C.grassOverlaySet

    TYL_C.vegGateChecked = obj
    if overlay and overlay[spriteName] then
        added = TYL_AddTileObject(square, obj, px, py, pz)
    else
        added = TYL_AddObject(square, obj, px, py, pz)

        if added and TYL_InteractiveSprite(spriteName) and square.RecalcProperties then
            pcall(function()
                square:RecalcProperties()
            end)
        end
    end
    TYL_C.vegGateChecked = nil
    if not added then return nil end

    if not NativeSync.isSnapshot() and not (TYL_C.holdObj and TYL_C.holdObj[obj]) then
        obj:transmitCompleteItemToClients()
    end
    return obj
end

local function TYL_Tx(obj)
    if not NativeSync.isSnapshot() and obj and obj:getObjectIndex() >= 0 and not (TYL_C.holdObj and TYL_C.holdObj[obj]) then
        obj:transmitCompleteItemToClients()
    end
end
local function HoldPut(square, obj, kind, x, y, z, at)
    local wasOn = TYL_C.holdOn
    TYL_C.holdOn = false
    if TYL_C.holdObj then TYL_C.holdObj[obj] = nil end
    local nm = obj.getSpriteName and obj:getSpriteName() or nil
    NativeSync.flushSquare(square)
    perfEngIn()
    local put = false
    if at then
        put = pcall(function()
            if at < square:getObjects():size() then
                square:AddTileObject(obj, at)
            else
                square:AddTileObject(obj)
            end
        end)
    end
    if not put then
        square:AddTileObject(obj)
    end
    if kind ~= "g" then
        if nm and TYL_InteractiveSprite(nm) and square.RecalcProperties then
            pcall(function()
                square:RecalcProperties()
            end)
        end
    end
    perfEngOut()
    TYL_C.holdOn = wasOn
    local onPlaced = TYL_C.onPlaced
    if onPlaced then
        pcall(onPlaced, square, obj)
    end
    local odTouch = TYL_C.odTouch
    if odTouch then
        pcall(odTouch, square, obj)
    end
    TYL_MarkEditedAt(x, y, z)
    if not NativeSync.isSnapshot() then obj:transmitCompleteItemToClients() end
end

local function TYL_HoldRestore(square, x, y, z)
    local md = square:getModData()
    local rec = md.TYLHOLD
    md.TYLHOLD = nil
    if type(rec) ~= "string" or rec == "" then
        return 0
    end
    local n = 0
    for kind, nm in string.gmatch(rec, "(%a):([^,]+)") do
        local spr = TYL_Sprite(nm)
        if spr then
            local obj = nil
            pcall(function()
                if kind == "t" then
                    obj = IsoTree.new(square, spr)
                    if obj and obj.initTree then obj:initTree() end
                else
                    obj = IsoObject.new((TYL_C.cell or TYL_C.apiCell()), square, nm)
                end
            end)
            if obj then
                HoldPut(square, obj, kind, x, y, z)
                n = n + 1
            end
        end
    end
    TYL_DirtyTileAt(x, y, z)
    return n
end

local function HoldRelease(key)
    local e = TYL_C.hold[key]
    if not e or TYL_IsClaimedAt(e.x, e.y) then
        return 0
    end
    TYL_C.hold[key] = nil
    TYL_C.holdN = TYL_C.holdN - 1
    local x, y, z = e.x, e.y, e.z
    local cell = TYL_C.cell or (TYL_C.apiCell and TYL_C.apiCell())
    local sq = cell and cell:getGridSquare(x, y, z) or nil
    if sq ~= e.sq then
        for i = 1, e.n do
            TYL_C.holdObj[e[i]] = nil
        end
        if sq then
            return TYL_HoldRestore(sq, x, y, z)
        end
        TYL_C.doneTiles[key] = nil
        return 0
    end
    local gate = TYL_C.vegGate
    local keep = not gate or gate(sq, x, y, z)
    for i = 1, e.n do
        local o = e[i]
        local put = keep
        if not put then
            local okN, nm = pcall(o.getSpriteName, o)
            put = not (okN and TYL_VegGated(nm))
        end
        if put then
            TYL_C.vegGateChecked = o
            HoldPut(sq, o, e.k[i], x, y, z, e.i and e.i[i])
        else
            TYL_C.holdObj[o] = nil
        end
    end
    local md = sq:getModData()
    md.TYLHOLD = nil
    TYL_DirtyTileAt(x, y, z)
    return e.n
end

local function TYL_HoldFlushAt(x, y, z)
    if (TYL_C.holdN or 0) > 0 then
        HoldRelease((x * 16384 + y) * 64 + (z + 32))
    end
end
TYL_C.holdFlushAt = TYL_HoldFlushAt

local function TYL_HoldTick()
    HoldInit()
    if TYL_C.holdN <= 0 then
        TYL_C.holdQ, TYL_C.holdQH, TYL_C.holdQT = {}, 1, 0
        return
    end
    local q = TYL_C.holdQ
    local pend = TYL_C.holdPending
    local near = TYL_C.holdNear
    local now = TYL_C.tick or 0
    local checks, placed = TYL_C.HOLD_CHECKS, 0
    local urgentLeft = TYL_C.HOLD_URGENT_PER_TICK
    local dirty = TYL_C.holdDirty and TYL_C.holdDirty() or false
    local qh, qt = TYL_C.holdQH, TYL_C.holdQT
    local stop = qt
    while qh <= stop and checks > 0 and placed < TYL_C.HOLD_PLACE do
        local key = q[qh]
        q[qh] = nil
        qh = qh + 1
        checks = checks - 1
        local e = TYL_C.hold[key]
        if e then
            local age = now - e.t
            local why = nil
            local p = false
            if age >= 2 and not (dirty and age < 30) then
                p = pend and pend(e.x, e.y, e.z) or false
            end
            if p == true and urgentLeft > 0 and age >= TYL_C.HOLD_URGENT_AGE and TYL_C.blendHoldFar
                and TYL_C.holdUrgent then
                urgentLeft = urgentLeft - 1
                TYL_C.holdUrgent(e.x, e.y, e.z)
            end
            if age >= 2 and not (dirty and age < 30) and not p then
                why = "holdPainted"
            elseif p == "edge" then
                why = "holdEdge"
            elseif age >= TYL_C.HOLD_MAX_TICKS then
                why = "holdTimeout"
            elseif near and not near(e.x, e.y, TYL_C.HOLD_NEAR) then
                why = "holdFar"
            end
            if why and not TYL_IsClaimedAt(e.x, e.y) then
                local st = TYL_C.stats
                if st then st[why] = (st[why] or 0) + 1 end
                placed = placed + HoldRelease(key)
            else
                qt = qt + 1
                q[qt] = key
            end
        end
    end
    if qh > qt then
        qh, qt = 1, 0
        TYL_C.holdQ = {}
    end
    TYL_C.holdQH, TYL_C.holdQT = qh, qt
end

local function TYL_TerrainAt(square, x, y, z)
    local key = (x * 16384 + y) * 64 + (z + 32)
    local cache = TYL_C.terCache
    local t = cache[key]

    if t ~= nil then
        return t
    end

    local floor = square:getFloor()
    local name = nil

    if floor then
        local sprite = floor:getSprite()

        if sprite then
            name = sprite:getName()
        end
    end

    local poolN = TYL_C.terPoolN

    if poolN > 0 then
        t = TYL_C.terPool[poolN]
        TYL_C.terPool[poolN] = nil
        TYL_C.terPoolN = poolN - 1
    else
        t = {}
    end

    t.sq = square
    t.x = x
    t.y = y
    t.z = z
    t.floor = floor
    t.name = name
    t.hasFloor = floor ~= nil
    t.natural = name ~= nil and TYL_StartsWith(name, "blends_natural_01")
    t.outside = nil
    t.room = nil
    t.solid = nil
    t.road = nil
    t.checked = nil
    t.water = nil
    t.blendBase = nil
    t.blendModData = nil
    t.building = nil
    t.barFloor = nil

    cache[key] = t
    local n = TYL_C.terKeyN + 1
    TYL_C.terKeyN = n
    TYL_C.terKeys[n] = key

    return t
end
local function TYL_IsSandAt(square, x, y, z)
    local t = square and TYL_TerrainAt(square, x, y, z) or nil
    local nm = t and t.name or nil
    if type(nm) ~= "string" or string.sub(nm, 1, 18) ~= "blends_natural_01_" then
        return false
    end
    local idx = tonumber(string.sub(nm, 19))
    return idx ~= nil and idx < 16
end
TYL_C.isSand = TYL_IsSandAt

local function TYL_Outside(t)
    if t.outside == nil then
        t.outside = t.sq:isOutside() and true or false
    end

    return t.outside
end

local function TYL_HasRoom(t)
    if t.room == nil then
        t.room = t.sq:getRoom() ~= nil
    end

    return t.room
end

local function TYL_Solid(t)
    if t.solid == nil then
        t.solid = t.sq:isSolidFloor() and true or false
    end

    return t.solid
end

local function TYL_TerrainOf(square)
    return TYL_TerrainAt(square, square:getX(), square:getY(), square:getZ())
end

local function TYL_IsRoadOn(t)
    local square = t.sq

    if t.road == nil then
        local original = square:getModData()["TYLBFLOOR"]

        if original ~= nil then
            local isBase = false
            local prefixes = TYL_DATA.blend_base_prefixes

            if prefixes then
                for i = 1, #prefixes do
                    if TYL_StartsWith(original, prefixes[i]) then
                        isBase = true
                        break
                    end
                end
            end

            t.road = isBase
        else
            t.road = SQ.checkRoad(square) and true or false
        end
    end

    return t.road
end

local function TYL_IsRoad(square)
    return TYL_IsRoadOn(TYL_TerrainOf(square))
end

local function TYL_CheckSquareOn(t)
    if t.checked == nil then
        t.checked = SQ.checkSquare(t.sq) and true or false
    end

    return t.checked
end

local function TYL_CheckSquare(square)
    return TYL_CheckSquareOn(TYL_TerrainOf(square))
end

local function TYL_CheckWaterOn(t)
    if t.water == nil then
        t.water = SQ.checkWater(t.sq) and true or false
    end

    return t.water
end

local function TYL_CheckWater(square)
    return TYL_CheckWaterOn(TYL_TerrainOf(square))
end

local function TYL_ClearDone()
    TYL_C.doneTiles = {}
    TYL_C.doneRing = TYL_C.NewArray()
    TYL_C.doneRingHead = 1
    TYL_C.doneRingTail = 1
    TYL_C.doneCount = 0
end

local function TYL_MarkTileDone(key)
    local done = TYL_C.doneTiles

    if done[key] ~= nil then
        return
    end

    local ring = TYL_C.doneRing
    local cap = TYL_C.DONE_CAP

    if TYL_C.doneCount >= cap then
        local head = TYL_C.doneRingHead
        local old = ring[head]

        if old ~= nil then
            done[old] = nil
        end

        TYL_C.doneRingHead = head % cap + 1
        TYL_C.doneCount = cap - 1
    end

    done[key] = true

    local tail = TYL_C.doneRingTail
    ring[tail] = key
    TYL_C.doneRingTail = tail % cap + 1
    TYL_C.doneCount = TYL_C.doneCount + 1
end

local function TYL_RandomElement(list)
    if type(list) ~= "table" then
        return nil
    end

    local count = #list

    if count < 1 then
        return nil
    end

    return list[TYL_Random(random_instance, 1, count + 1)]
end

local function TYL_ZInLimit(z, maxZ)
    if z == nil then
        return false
    end

    if maxZ == nil then
        return true
    end

    return z >= 0 and z <= maxZ
end

local function TYL_ZInVerticalRange(z, maxZ)
    if z == nil then
        return false
    end

    if maxZ == nil then
        maxZ = TYL_DATA.MAX_Z
    end

    return z >= TYL_DATA.MIN_Z and z <= maxZ
end

local function TYL_Clamped(value, minValue, maxValue, defaultValue)
    value = TYL_ToNumber(value)

    if not value then
        value = defaultValue
    end

    if value < minValue then
        return minValue
    end

    if value > maxValue then
        return maxValue
    end

    return value
end

local function TYL_Hash2D(x, y, seed)
    local h = (x * 374761393 + y * 668265263 + seed * 1274126177) % 2147483647

    h = (h * 48271) % 2147483647

    return h / 2147483647
end

local function TYL_SafeRemoveObject(square, obj, px, py, pz)
    if not square or not obj or not square:getObjects():contains(obj) then return false end
    local x, y, z = px or square:getX(), py or square:getY(), pz or square:getZ()
    if not TYL_CanEditAt(x, y, z) then return false end

    local affected = {}
    if obj:getSpriteGrid() then
        if NativeSync.isSnapshot() then return false end
        local parts = obj:getSpriteGridObjectsExcludingSelf(ArrayList.new())
        for i = 0, parts:size() - 1 do
            local part = parts:get(i)
            local partSquare = part:getSquare()
            if partSquare then
                if not TYL_CanEditAt(partSquare:getX(), partSquare:getY(), partSquare:getZ()) then
                    return false
                end
                affected[#affected + 1] = {part, partSquare}
            end
        end
    end

    NativeSync.flushSquare(square)
    for i = 1, #affected do NativeSync.flushSquare(affected[i][2]) end
    perfEngIn()
    local ok
    if NativeSync.isSnapshot() then
        ok = pcall(square.RemoveTileObject, square, obj, false)
    else
        ok = pcall(square.transmitRemoveItemFromSquare, square, obj)
    end
    perfEngOut()
    local removed = not square:getObjects():contains(obj)
    if removed then TYL_MarkEditedAt(x, y, z) end
    for i = 1, #affected do
        local part, partSquare = affected[i][1], affected[i][2]
        if not partSquare:getObjects():contains(part) then
            TYL_MarkEditedAt(partSquare:getX(), partSquare:getY(), partSquare:getZ())
        end
    end
    return ok and removed
end

M.SQ = SQ
M.TYL_Abs = TYL_Abs
M.TYL_AddObject = TYL_AddObject
M.TYL_AddTileObject = TYL_AddTileObject
M.TYL_Ceil = TYL_Ceil
M.TYL_CheckSquare = TYL_CheckSquare
M.TYL_CheckSquareOn = TYL_CheckSquareOn
M.TYL_CheckWater = TYL_CheckWater
M.TYL_CheckWaterOn = TYL_CheckWaterOn
M.TYL_IsRoadOn = TYL_IsRoadOn
M.TYL_Clamped = TYL_Clamped
M.TYL_ClearTickCaches = TYL_ClearTickCaches
M.TYL_DirtyTile = TYL_DirtyTile
M.TYL_DirtyTileAt = TYL_DirtyTileAt
M.TYL_IsClaimedAt = TYL_IsClaimedAt
M.TYL_CanEditAt = TYL_CanEditAt
M.TYL_MarkEditedAt = TYL_MarkEditedAt
M.TYL_RecordEdit = TYL_RecordEdit
M.TYL_Floor = TYL_Floor
M.TYL_HasRoom = TYL_HasRoom
M.TYL_Hash2D = TYL_Hash2D
M.TYL_ClearDone = TYL_ClearDone
M.TYL_InstanceOf = TYL_InstanceOf
M.TYL_IsRoad = TYL_IsRoad
M.TYL_MarkTileDone = TYL_MarkTileDone
M.TYL_NowMs = TYL_NowMs
M.TYL_Max = TYL_Max
M.TYL_Min = TYL_Min
M.TYL_NamesAt = TYL_NamesAt
M.TYL_ObjList = TYL_ObjList
M.TYL_ObjListAt = TYL_ObjListAt
M.TYL_Tx = TYL_Tx
M.TYL_HoldTick = TYL_HoldTick
M.TYL_HoldRestore = TYL_HoldRestore
M.TYL_HoldFlushAt = TYL_HoldFlushAt
M.TYL_Outside = TYL_Outside
M.TYL_PlaceObject = TYL_PlaceObject
M.TYL_InteractiveSprite = TYL_InteractiveSprite
M.TYL_Random = TYL_Random
M.TYL_RandomElement = TYL_RandomElement
M.TYL_RandomFloat = TYL_RandomFloat
M.TYL_SafeRemoveObject = TYL_SafeRemoveObject
M.TYL_Solid = TYL_Solid
M.TYL_Sprite = TYL_Sprite
M.TYL_SpriteOrMissing = TYL_SpriteOrMissing
M.TYL_SquareAt = TYL_SquareAt
M.TYL_StartsWith = TYL_StartsWith
M.TYL_TerrainAt = TYL_TerrainAt
M.TYL_TerrainOf = TYL_TerrainOf
M.TYL_ChunkKey = TYL_ChunkKey
M.TYL_TileKey = TYL_TileKey
M.TYL_ToNumber = TYL_ToNumber
local TYL_CHUNK_W = nil
local function TYL_ChunkW()
    if TYL_CHUNK_W then return TYL_CHUNK_W end
    local w = nil
    pcall(function()
        local sq = IsoCell.getCellSizeInSquares()
        local ch = IsoCell.getCellSizeInChunks()
        if sq and ch and ch > 0 then w = math.floor(sq / ch + 0.5) end
    end)
    if not w or w < 4 or w > 16 then
        w = nil
        pcall(function()
            w = (getCore():getGameVersion():getMajor() >= 42) and 8 or 10
        end)
    end
    TYL_CHUNK_W = w or 8
    return TYL_CHUNK_W
end

M.TYL_ChunkW = TYL_ChunkW
M.TYL_ToString = TYL_ToString
M.TYL_ZInLimit = TYL_ZInLimit
M.TYL_ZInVerticalRange = TYL_ZInVerticalRange
M.random_instance = random_instance

return M
