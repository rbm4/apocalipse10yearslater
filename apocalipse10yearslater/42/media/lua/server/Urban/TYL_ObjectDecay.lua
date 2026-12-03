local NativeSync = require("Core/TYL_NativeSync")
local TYL_C = require("Core/TYL_Cache")
local U = require("Core/TYL_Utils")

local TYL_NamesAt = U.TYL_NamesAt
local TYL_ObjList = U.TYL_ObjList
local TYL_ObjListAt = U.TYL_ObjListAt
local TYL_SquareAt = U.TYL_SquareAt
local TYL_InstanceOf = U.TYL_InstanceOf
local TYL_ToNumber = U.TYL_ToNumber
local TYL_ToString = U.TYL_ToString

local M = {}

function TYL_OD_RefuseItem()
    return false
end

local function TYL_OD_LockContainer(obj, locked)
    local function apply(c)
        if c and c.setAcceptItemFunction then
            pcall(function()
                if locked then
                    c:setAcceptItemFunction("TYL_OD_RefuseItem")
                else
                    c:setAcceptItemFunction("")
                end
            end)
        end
    end

    pcall(function()
        apply(obj:getContainer())
    end)

    pcall(function()
        local n = 0
        pcall(function()
            n = obj:getContainerCount()
        end)
        for i = 0, n - 1 do
            apply(obj:getContainerByIndex(i))
        end
    end)
end

local TYL_OD_MAPPINGS = {
    { over = "appliances_com_overgrown_01_Simon_MD_", max = 102 },
    { over = "appliances_cooking_overgrown_01_Simon_MD_", max = 71 },
    { over = "appliances_refrigeration_overgrown_01_Simon_MD_", max = 47 },
    { over = "furniture_bedding_overgrown_01_Simon_MD_", max = 95 },
    { over = "furniture_seating_indoor_overgrown_01_Simon_MD_", max = 63 },
    { over = "furniture_shelving_overgrown_Simon_MD_",
      vanilla = "furniture_shelving_01_", max = 55 },
    { over = "furniture_storage_overgrown_01_Simon_MD_", max = 63 },
    { over = "furniture_storage_overgrown_02_Simon_MD_", max = 61 },
    { over = "furniture_tables_high_overgrown_01_Simon_MD_", max = 63 },
    { over = "furniture_tables_low_overgrown_01_Simon_MD_", max = 21 },
    { over = "industry_overgrown_01_Simon_MD_", max = 63, indoorOnly = true },
    { over = "industry_overgrown_02_Simon_MD_", max = 159, indoorOnly = true },
    { over = "industry_overgrown_02_Simon_MD_", min = 160, max = 183,
      shift = 32, indoorOnly = true },
    { over = "trashcontainers_overgrown_01_Simon_MD_", max = 34 },
    { over = "fixtures_counters_overgrown_01_Simon_MD_", max = 159 },
    { over = "fixtures_bathroom_Simon_MD_",
      vanilla = "fixtures_bathroom_01_", min = 0, max = 11 },
    { over = "fixtures_bathroom_Simon_MD_",
      vanilla = "fixtures_bathroom_01_", min = 24, max = 27, shift = -12 },
    { over = "fixtures_bathroom_Simon_MD_",
      vanilla = "fixtures_bathroom_01_", min = 32, max = 35, shift = -16 },
    { over = "fixtures_bathroom_Simon_MD_",
      vanilla = "fixtures_bathroom_01_", min = 40, max = 67, shift = -16 },
    { over = "fixtures_bathroom_Simon_MD_",
      vanilla = "fixtures_sinks_01_", min = 0, max = 35, shift = 56 },
    { over = "location_restaurant_diner_overgrown_01_Simon_MD_", max = 71 },
    { over = "location_shop_fossoil_overgrown_Simon_MD_", max = 69 },
    { over = "location_shop_generic_overgrown_Simon_MD_", max = 110 },
    { over = "location_business_office_generic_overgrown_01_Simon_MD_", max = 57 },
    { over = "location_business_machinery_overgrown_01_Simon_MD_", max = 77 },
    { over = "location_community_cemetary_overgrown_Simon_MD_", max = 43 },
    { over = "location_community_police_overgrown_01_Simon_MD_", max = 43 },
    { over = "location_restaurant_bar_overgrown_01_", max = 74 },
    { over = "recreational_overgrown_01_Simon_MD_", max = 53 },
    { over = "security_01_overgrown_Simon_MD_", min = 13, max = 13 },
}

for _, m in ipairs(TYL_OD_MAPPINGS) do
    m.pre = m.vanilla or (m.over:gsub("_overgrown", ""):gsub("_Simon_MD", ""))
    m.min = m.min or 0
end

local function TYL_OD_GetSpriteName(obj)
    if not obj then
        return nil
    end

    local sprite = nil

    pcall(function()
        sprite = obj:getSprite()
    end)

    if not sprite then
        return nil
    end

    local name = nil

    pcall(function()
        name = sprite:getName()
    end)

    return name
end

local OD_MATCH_T, OD_MATCH_I, OD_MATCH_N = {}, {}, 0
local TYL_OD_MatchScan
local function TYL_OD_Match(name)
    if not name then
        return nil
    end
    local t = OD_MATCH_T[name]
    if t == nil then
        local i
        t, i = TYL_OD_MatchScan(name)
        if OD_MATCH_N >= 4096 then
            OD_MATCH_T, OD_MATCH_I, OD_MATCH_N = {}, {}, 0
        end
        OD_MATCH_N = OD_MATCH_N + 1
        OD_MATCH_T[name] = t or false
        OD_MATCH_I[name] = i
        return t, i
    end
    if t == false then
        return nil
    end
    return t, OD_MATCH_I[name]
end

TYL_OD_MatchScan = function(name)
    for _, m in ipairs(TYL_OD_MAPPINGS) do

        local preLen = #m.pre

        if name:sub(1, preLen) == m.pre then

            local rest = name:sub(preLen + 1)

            if rest:match("^%d+$") then

                local n = TYL_ToNumber(rest)

                if n and n >= m.min and n <= m.max then

                    if m.shift and m.shift ~= 0 then
                        return m.over .. (n + m.shift), m.indoorOnly == true
                    end

                    return m.over .. rest, m.indoorOnly == true
                end
            end

        end
    end

    return nil
end

local function TYL_OD_Reverse(name)
    if type(name) ~= "string" then
        return nil
    end
    for _, m in ipairs(TYL_OD_MAPPINGS) do
        local len = #m.over
        if name:sub(1, len) == m.over then
            local rest = name:sub(len + 1)
            if rest:match("^%d+$") then
                local n = (TYL_ToNumber(rest) or -1) - (m.shift or 0)
                if n >= m.min and n <= m.max then
                    return m.pre .. n
                end
            end
        end
    end
    return nil
end

local function TYL_OD_OriginalOf(obj)
    local ok, has = pcall(function() return obj:hasModData() end)
    if ok and has then
        local md = obj:getModData()
        if md and type(md.TYLODOriginal) == "string" then
            return md.TYLODOriginal
        end
    end
    return TYL_OD_Reverse(TYL_OD_GetSpriteName(obj))
end

local function TYL_OD_Target(name)
    return (TYL_OD_Match(name))
end

local function TYL_OD_ModData(obj)
    local modData = nil

    pcall(function()
        modData = obj:getModData()
    end)

    return modData
end

local function TYL_OD_Parts(obj)
    local parts = { obj }
    local seen = { [obj] = true }

    if obj.getSpriteGridObjects and ArrayList and ArrayList.new then
        pcall(function()
            local list = ArrayList.new()
            obj:getSpriteGridObjects(list)

            local n = 0

            pcall(function()
                n = list:size()
            end)

            for i = 0, n - 1 do
                local o = list:get(i)

                if o and not seen[o] then
                    seen[o] = true
                    parts[#parts + 1] = o
                end
            end
        end)
    end

    return parts
end

local TYL_OD_VEG_PREFIXES = { "e_newgrass_", "d_plants_tyl_", "f_bushes_", "d_floorleaves_", "f_wallvines_",
    "blends_grassoverlays_", "blends_natural_01_", "floors_exterior_natural_" }
local TYL_OD_VegMemo, TYL_OD_VegMemoN = {}, 0

local function TYL_OD_IsVegName(name)
    if not name then
        return false
    end
    local hit = TYL_OD_VegMemo[name]
    if hit ~= nil then
        return hit
    end
    hit = false
    for i = 1, #TYL_OD_VEG_PREFIXES do
        local pre = TYL_OD_VEG_PREFIXES[i]
        if string.sub(name, 1, #pre) == pre then
            hit = true
            break
        end
    end
    if hit and name == "blends_natural_01_87" then
        hit = false
    end
    if TYL_OD_VegMemoN > 4096 then
        TYL_OD_VegMemo, TYL_OD_VegMemoN = {}, 0
    end
    TYL_OD_VegMemo[name] = hit
    TYL_OD_VegMemoN = TYL_OD_VegMemoN + 1
    return hit
end
M.TYL_OD_IsVegName = TYL_OD_IsVegName

local function TYL_OD_SquareHasVeg(n, x, y, z)
    local okM, md = pcall(n.getModData, n)
    if okM and md and md.TYLBBLEND ~= nil then
        return true
    end
    local objects = TYL_ObjListAt(n, x, y, z)
    for i = 1, objects.n do
        local obj = objects[i]
        if obj then
            local nm = TYL_OD_GetSpriteName(obj)
            if TYL_OD_IsVegName(nm) then
                return true
            end
            local okA, att = pcall(obj.getAttachedAnimSprite, obj)
            if okA and att and not att:isEmpty() then
                for k = 0, att:size() - 1 do
                    local inst = att:get(k)
                    local okN, an = pcall(function()
                        local sp = inst:getParentSprite()
                        return sp and sp:getName()
                    end)
                    if okN and TYL_OD_IsVegName(an) then
                        return true
                    end
                end
            end
        end
    end
    return false
end

local function TYL_OD_IsOutside(square)
    local out = false
    pcall(function()
        out = square:isOutside() and true or false
    end)
    return out
end

local TYL_OD_TOUCH5 = { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local function TYL_OD_IsTouched(square, indoorOnly, px, py, pz)
    if indoorOnly and TYL_OD_IsOutside(square) then
        return false
    end
    local x0 = px or square:getX()
    local y0 = py or square:getY()
    local z0 = pz or square:getZ()
    for k = 1, 5 do
        local d = TYL_OD_TOUCH5[k]
        local nx, ny = x0 + d[1], y0 + d[2]
        local n = (k == 1) and square or TYL_SquareAt(nx, ny, z0)
        if n and TYL_OD_SquareHasVeg(n, nx, ny, z0) then
            return true
        end
    end
    return false
end

local function TYL_OD_SquareExposed(square, indoorOnly, cache, px, py, pz)
    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()
    local key = ((x * 16384 + y) * 64 + (z + 32)) * 2 + (indoorOnly and 1 or 0)
    local cached = cache[key]

    if cached == nil then
        cached = TYL_OD_IsTouched(square, indoorOnly, x, y, z)
        cache[key] = cached
    end

    return cached
end

local function TYL_OD_Transmit(obj)
    if NativeSync.isSnapshot() then return end
    if obj.transmitModData then
        pcall(function()
            obj:transmitModData()
        end)
    end

    if obj.transmitUpdatedSpriteToClients then
        pcall(NativeSync.sprite, obj)
    end
end

local function TYL_OD_Convert(obj, name, target)
    if not obj.setSpriteFromName then
        return false
    end

    local square = obj:getSquare()
    if not square then return false end
    local x, y, z = square:getX(), square:getY(), square:getZ()
    if not U.TYL_CanEditAt(x, y, z) then return false end

    local ok = pcall(function()
        obj:setSpriteFromName(target)
    end)

    if not ok then
        return false
    end

    local modData = TYL_OD_ModData(obj)

    if modData then
        modData.TYLODOriginal = name
        modData.TYLObjectOvergrown = true
    end

    U.TYL_MarkEditedAt(x, y, z)
    TYL_OD_Transmit(obj)

    return true
end

local function TYL_OD_IsLow(o)
    local low = false
    pcall(function()
        local p = o:getProperties()
        if p then
            low = p:has("IsTable") or p:has("IsTableTop") or p:has("Surface")
        end
    end)
    return low
end

local function TYL_OD_IsUpperStacked(obj)
    local sq = nil
    pcall(function() sq = obj:getSquare() end)
    if not sq then
        return false
    end
    local list = nil
    pcall(function() list = sq:getObjects() end)
    local n = 0
    pcall(function() n = list:size() end)
    local myIdx, myLow = -1, TYL_OD_IsLow(obj)
    for i = 0, n - 1 do
        if list:get(i) == obj then myIdx = i break end
    end
    for i = 0, n - 1 do
        local o = list:get(i)
        if o and o ~= obj then
            local nm = TYL_OD_GetSpriteName(o)
            if nm and (TYL_OD_Match(nm) or TYL_OD_Reverse(nm)) then
                local oLow = TYL_OD_IsLow(o)
                if oLow and not myLow then
                    return true
                end
                if oLow == myLow and i < myIdx then
                    return true
                end
            end
        end
    end
    return false
end

local function TYL_OD_ProcessGroup(obj, st)
    local parts = TYL_OD_Parts(obj)

    for _, p in ipairs(parts) do
        st.done[p] = true
    end

    local pending = nil
    local hasMarked = false
    local blocked = false

    for _, p in ipairs(parts) do
        local modData = TYL_OD_ModData(p)

        if modData and modData.TYLODOriginal then
            hasMarked = true
        elseif modData and modData.TYLODCleared then
            return
        else
            local name = TYL_OD_GetSpriteName(p)
            local target, indoorOnly = TYL_OD_Match(name)

            if target then
                local ok, sprite = pcall(getSprite, target)

                if ok and sprite then
                    pending = pending or {}
                    pending[#pending + 1] = { p, name, target, indoorOnly }
                else
                    blocked = true
                end
            end
        end
    end

    if not pending then
        return
    end

    do
        local keep = {}
        for _, c in ipairs(pending) do
            if not TYL_OD_IsUpperStacked(c[1]) then keep[#keep + 1] = c end
        end
        if #keep == 0 then
            return
        end
        pending = keep
    end

    if not hasMarked then

        if blocked then
            return
        end

        local exposed = false

        for _, c in ipairs(pending) do
            local sq = nil

            pcall(function()
                sq = c[1]:getSquare()
            end)

            if sq and TYL_OD_SquareExposed(sq, c[4], st.exposedCache) then
                exposed = true
                break
            end
        end

        if not exposed then
            return
        end
    end

    for _, c in ipairs(pending) do
        local sq = c[1]:getSquare()
        if not sq or not U.TYL_CanEditAt(sq:getX(), sq:getY(), sq:getZ()) then return end
    end
    for _, c in ipairs(pending) do
        TYL_OD_Convert(c[1], c[2], c[3])
    end
end

local TYL_OD_TouchCfg = nil
local TYL_OD_TouchSeen, TYL_OD_TouchSeenN = {}, 0
function M.TYL_OD_TouchAt(x, y, z, cfg)
    if isClient() or type(getSprite) ~= "function" then
        return
    end
    cfg = cfg or TYL_OD_TouchCfg
    if TYL_C.viewpointCompatibility or not cfg or not cfg.optimization
        or not cfg.optimization.overgrowth or cfg.viewpointCompatibility then
        return
    end
    local key = (x * 16384 + y) * 64 + (z + 32)
    if TYL_OD_TouchSeen[key] then
        return
    end
    if TYL_OD_TouchSeenN >= 8192 then
        TYL_OD_TouchSeen, TYL_OD_TouchSeenN = {}, 0
    end
    TYL_OD_TouchSeen[key] = true
    TYL_OD_TouchSeenN = TYL_OD_TouchSeenN + 1
    local st = nil
    for oy = -1, 1 do
        for ox = -1, 1 do
            local nx, ny = x + ox, y + oy
            local sq = TYL_SquareAt(nx, ny, z)
            if sq then
                local objects = TYL_ObjListAt(sq, nx, ny, z)
                local names = TYL_NamesAt(objects)
                for i = 1, objects.n do
                    local obj = objects[i]
                    if names[i] and TYL_OD_Target(names[i]) then
                        local modData = TYL_OD_ModData(obj)
                        if not (modData and (modData.TYLODOriginal or modData.TYLODCleared)) then
                            st = st or { done = {}, exposedCache = {} }
                            if not st.done[obj] then
                                st.done[obj] = true
                                TYL_OD_ProcessGroup(obj, st)
                            end
                        end
                    end
                end
            end
        end
    end
end

M.TYL_ProcessSquareOvergrowth = function(square, cfg, px, py, pz)
    if isClient() or not square then
        return
    end

    if TYL_C.viewpointCompatibility or not cfg or not cfg.optimization
        or not cfg.optimization.overgrowth or cfg.viewpointCompatibility then
        return
    end
    TYL_OD_TouchCfg = cfg

    if type(getSprite) ~= "function" then
        return
    end

    local objects

    if px then
        objects = TYL_ObjListAt(square, px, py, pz)
    else
        objects = TYL_ObjList(square)
    end

    if objects.n == 0 then
        return
    end

    local names = TYL_NamesAt(objects)
    local found = false

    for i = 1, objects.n do
        local obj = objects[i]

        if names[i] and TYL_OD_Target(names[i]) then
            local modData = TYL_OD_ModData(obj)

            if not (modData and modData.TYLODOriginal) then
                found = true
                break
            end
        end
    end

    if not found then
        return
    end

    local st = { done = {}, exposedCache = {} }

    for i = 1, objects.n do
        local obj = objects[i]

        if not st.done[obj] and names[i] and TYL_OD_Target(names[i]) then
            local modData = TYL_OD_ModData(obj)

            if not (modData and (modData.TYLODOriginal or modData.TYLODCleared)) then
                st.done[obj] = true
                TYL_OD_ProcessGroup(obj, st)
            end
        end
    end
end

local function TYL_OD_RestoreGroup(obj)
    local restored = false

    for _, p in ipairs(TYL_OD_Parts(obj)) do
        local original = TYL_OD_OriginalOf(p)

        if original and p.setSpriteFromName then
            local ok = pcall(function()
                p:setSpriteFromName(original)
            end)

            if ok then
                local okH, has = pcall(function() return p:hasModData() end)
                if okH and has then
                    local modData = p:getModData()
                    modData.TYLODOriginal = nil
                    modData.TYLObjectOvergrown = nil
                end
                local okM, md2 = pcall(function() return p:getModData() end)
                if okM and md2 then
                    md2.TYLODCleared = true
                end
                TYL_OD_LockContainer(p, false)
                local square = p:getSquare()
                if square then U.TYL_MarkEditedAt(square:getX(), square:getY(), square:getZ()) end
                TYL_OD_Transmit(p)
                restored = true
            end
        end
    end

    return restored
end

M.TYL_HandleRemoveVegetation = function(player, args)
    if isClient() or not player or not args then
        return false
    end

    local x = TYL_ToNumber(args.x)
    local y = TYL_ToNumber(args.y)
    local z = TYL_ToNumber(args.z)
    local sprite = TYL_ToString(args.sprite)

    if sprite == "" or sprite == "nil" then sprite = nil end
    if not x or not y or not z then
        return false
    end

    if player.getX then
        local px = TYL_ToNumber(player:getX())
        local py = TYL_ToNumber(player:getY())
        local pz = TYL_ToNumber(player:getZ())

        if px and py and pz then
            local dx = px - x
            local dy = py - y
            local dz = (pz - z) * 4

            if dx * dx + dy * dy + dz * dz > 36 then
                print("TYL: Remove Vegetation at " .. x .. "," .. y .. "," .. z .. " ignored - player too far away")
                return false
            end
        end
    end

    local cell = TYL_C.cell or TYL_C.apiCell()

    if not cell then
        return false
    end

    local square = TYL_SquareAt(x, y, z)

    if not square then
        return false
    end

    local kind = args.kind
    local restored = false
    if kind == nil or kind == "furniture" then
        local objects = TYL_ObjList(square)
        for i = 1, objects.n do
            local obj = objects[i]
            if (sprite == nil or TYL_OD_GetSpriteName(obj) == sprite) and TYL_OD_OriginalOf(obj) then
                if TYL_OD_RestoreGroup(obj) then restored = true end
            end
        end
    end

    local okVB, VBm = pcall(require, "Vegetation/TYL_VegetationBlend")
    if not (okVB and VBm) then return restored end
    if kind == "grass" then
        restored = VBm.TYL_B_MowAt(x, y, z, true) or restored
    elseif kind == "blend" then
        restored = VBm.TYL_B_RemoveKindsAt(x, y, z, { blend = true }) or restored
        VBm.TYL_B_FlushRepaint()
    elseif kind == nil then
        restored = VBm.TYL_B_RemoveVegetationAt(x, y, z) or restored
    end
    return restored
end

M.TYL_OD_Target = TYL_OD_Target
M.TYL_OD_Reverse = TYL_OD_Reverse

local CUT_KINDS = { blend = { blend = true }, bush = { bush = true } }
local MODES = { vanilla = true, grass = true, blend = true, bush = true }
local cutAreas = {}

local function playerKey(player)
    local ok, name = pcall(function() return player:getUsername() end)
    return (ok and name) or "sp"
end

local function sqKey(x, y, z) return x .. "," .. y .. "," .. z end

M.TYL_SetCutMode = function(player, args)
    if isClient() or not player or type(args) ~= "table" then return end
    local mode = MODES[args.mode] and args.mode or "vanilla"
    local e = { mode = mode, set = {}, list = {} }
    local xs = type(args.area) == "table" and args.area or {}
    for i = 1, math.min(#xs, 3 * 64) - 2, 3 do
        local x, y, z = TYL_ToNumber(xs[i]), TYL_ToNumber(xs[i + 1]), TYL_ToNumber(xs[i + 2])
        if x and y and z then
            e.set[sqKey(x, y, z)] = true
            e.list[#e.list + 1] = x; e.list[#e.list + 1] = y; e.list[#e.list + 1] = z
        end
    end
    local k = playerKey(player)
    local q = cutAreas[k] or {}
    q[#q + 1] = e
    if #q > 8 then table.remove(q, 1) end
    cutAreas[k] = q
end

local function blendModule()
    local ok, VBm = pcall(require, "Vegetation/TYL_VegetationBlend")
    return ok and VBm or nil
end

local function computeSquares(action)
    local sq = action.sq
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local r = TYL_ToNumber(action.radius) or 1
    local C = ISScytheGrassCursor
    if C and C.getSquares then
        local cur = setmetatable({ radius = r, maxRadius = r, character = action.character }, { __index = C })
        cur.isValid = function() return true end
        local ok, list = pcall(C.getSquares, cur, x, y, z)
        if ok and type(list) == "table" and #list > 0 then return list end
    end
    local out, cell = {}, getCell()
    for dy = 0, r - 1 do
        for dx = 0, r - 1 do
            local s = cell:getGridSquare(x + dx, y + dy, z)
            if s then out[#out + 1] = s end
        end
    end
    return out
end

local function actionArea(action)
    if action.tylArea then return action.tylArea end
    local sq = action.sq
    if not sq then return nil end
    local q = cutAreas[playerKey(action.character)]
    local key = sqKey(sq:getX(), sq:getY(), sq:getZ())
    local e = nil
    for i = q and #q or 0, 1, -1 do
        if q[i].set[key] then e = q[i]; table.remove(q, i); break end
    end
    local area = { mode = e and e.mode or "vanilla", squares = {} }
    if e then
        local cell = getCell()
        for i = 1, #e.list, 3 do
            local s = cell:getGridSquare(e.list[i], e.list[i + 1], e.list[i + 2])
            if s then area.squares[#area.squares + 1] = s end
        end
    else
        area.squares = computeSquares(action)
    end
    action.tylArea = area
    return area
end
M.TYL_ScytheArea = actionArea

local function cuttable(VBm, square, mode)
    if mode == "grass" then return VBm.TYL_B_HasMowable(square) end
    return VBm.TYL_B_HasKinds(square, CUT_KINDS[mode])
end

local function hookScything()
    if not ISScything or ISScything.tylServerHook then return end
    ISScything.tylServerHook = true
    local origValid, origComplete, origStop = ISScything.isValid, ISScything.complete, ISScything.stop

    function ISScything:isValid(...)
        if isClient() then return origValid(self, ...) end
        local area = actionArea(self)
        if not area or area.mode == "vanilla" then return origValid(self, ...) end
        self.tylValidN = (self.tylValidN or 0) - 1
        if self.tylValidN <= 0 then
            local VBm = blendModule()
            self.tylValid = false
            for i = 1, VBm and #area.squares or 0 do
                if cuttable(VBm, area.squares[i], area.mode) then self.tylValid = true; break end
            end
            self.tylValidN = 30
        end
        return self.tylValid == true
    end

    function ISScything:stop(...)
        if not isClient() then actionArea(self) end
        if origStop then return origStop(self, ...) end
    end

    function ISScything:complete(...)
        local area = actionArea(self)
        local VBm = blendModule()
        if not (area and VBm and VBm.TYL_B_MowAt) then return origComplete(self, ...) end
        local list, mode = area.squares, area.mode
        if mode == "vanilla" then
            local ok, r = pcall(origComplete, self, ...)
            for i = 1, #list do
                local s = list[i]
                pcall(VBm.TYL_B_MowAt, s:getX(), s:getY(), s:getZ(), false)
            end
            if not ok then print("TYL: scything error: " .. tostring(r)) end
            return ok and r or true
        end
        for i = 1, #list do
            local s = list[i]
            if mode == "grass" then
                pcall(VBm.TYL_B_MowAt, s:getX(), s:getY(), s:getZ(), true)
            else
                pcall(VBm.TYL_B_RemoveKindsAt, s:getX(), s:getY(), s:getZ(), CUT_KINDS[mode])
            end
        end
        pcall(VBm.TYL_B_FlushRepaint)
        return true
    end
end
M.TYL_HookScything = hookScything

hookScything()
if Events then
    if Events.OnGameStart then Events.OnGameStart.Add(hookScything) end
    if Events.OnServerStarted then Events.OnServerStarted.Add(hookScything) end
end

TYL_C.odTouch = function(square, obj)
    local okN, nm = pcall(function() return obj:getSpriteName() end)
    if not okN or not TYL_OD_IsVegName(nm) then
        return
    end
    M.TYL_OD_TouchAt(square:getX(), square:getY(), square:getZ())
end
TYL_C.odTouchAt = function(x, y, z)
    M.TYL_OD_TouchAt(x, y, z)
end

return M
