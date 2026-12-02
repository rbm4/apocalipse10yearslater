local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")

local TYL_DATA = Cfg.TYL_DATA
if TYL_DATA and TYL_DATA.BUILD_ID ~= "4a3cc84b" then
    print("TYL: WARNING - TYL_VegetationBlend.lua and TYL_Data.lua come from different packages - mixed mod files, reinstall all files of one package")
end
local TYL_Floor = U.TYL_Floor
local TYL_Hash2D = U.TYL_Hash2D
local TYL_SquareAt = U.TYL_SquareAt
local TYL_ToNumber = U.TYL_ToNumber

local M = {}
local DF = { map = {}, n = 0, cap = 20000, on = (TYL_TEST_DEFER_OFF ~= true), wx = 0, wy = 0 }

local TYL_B_PATTERN_VERSION = 19

function DF.perfTx()
    local p = TYL_C.perf
    if p and p.on and p.w then p.w.tx = p.w.tx + 1 end
end

local function KEY(x, y, z)
    return (x * 16384 + y) * 64 + (z + 32)
end

local BLOCKS = TYL_DATA.blend_blocks
local ATLAS = BLOCKS.atlas
local FAM_ORDER = BLOCKS.order
local LAYERS = BLOCKS.layers
local DEFS = BLOCKS.defs

local FullNameToMat = {}
local OwnAtlasName = {}
local FullList = {}
local Ready = false

function DF.IntStr(v)
    return string.format("%d", v)
end

local function AtlasName(idx)
    return ATLAS .. "_" .. DF.IntStr(idx)
end

local SolidCache = {}
local function IsSolidFloorSprite(name)
    if type(name) ~= "string" then
        return false
    end
    local hit = SolidCache[name]
    if hit ~= nil then
        return hit
    end
    local spr = U.TYL_Sprite(name)
    if not spr then
        SolidCache[name] = false
        return false
    end
    local res = true
    pcall(function()
        local props = spr:getProperties()
        if props and props.has then
            res = props:has(IsoFlagType.solidfloor) == true
        elseif props and props.Is then
            res = props:Is(IsoFlagType.solidfloor) == true
        end
    end)
    SolidCache[name] = res
    return res
end

local function SetObjectSprite(obj, name)
    local reg = U.TYL_Sprite(name)
    if not obj or not reg then
        return false
    end
    return pcall(function()
        if obj.setSprite then
            obj:setSprite(name)
            obj:setSprite(reg)
        else
            obj:setSpriteFromName(name)
        end
    end)
end

local function SpriteNameOf(obj)
    local nm = nil
    if obj then
        pcall(function() nm = obj:getSpriteName() end)
        if not nm then
            pcall(function() nm = obj:getSprite():getName() end)
        end
    end
    return nm
end

local function IsTagged(obj)
    local ok, has = pcall(obj.hasModData, obj)
    if not ok or not has then
        return false
    end
    local okM, md = pcall(obj.getModData, obj)
    return okM and md ~= nil and md.TYLPIECE == true
end

function DF.Init()
    local mats = TYL_DATA.blend_materials
    if mats then
        for matName, def in pairs(mats) do
            if def and def.full then
                for i = 1, #def.full do
                    FullNameToMat[def.full[i]] = matName
                end
            end
        end
    end

    for matName, def in pairs(DEFS) do
        for off = 0, 15 do
            OwnAtlasName[AtlasName(def.base + off)] = true
        end
        local list = {}
        for i = 1, #def.full do
            local nm = AtlasName(def.full[i])
            FullNameToMat[nm] = matName
            list[#list + 1] = nm
        end
        FullList[matName] = list
    end

    Ready = true
    TYL_C.bDirtyOn = not isClient()
end

local LP = 67108859
local LAT = { cur = {}, old = {}, n = 0, cap = 60000 }
local function Lattice(ix, iy, seed)
    local t = LAT.cur[seed]
    if t == nil then
        t = {}
        LAT.cur[seed] = t
    end
    local k = ix * 65536 + iy
    local v = t[k]
    if v ~= nil then
        return v
    end
    local o = LAT.old[seed]
    v = o and o[k]
    if v == nil then
        local h = (ix * 73856093 + iy * 19349663 + seed * 83492791) % LP
        h = (h * h + ix * 374761 + 7) % LP
        h = (h * h + iy * 668265 + 13) % LP
        h = (h * h + seed * 1013) % LP
        v = h / LP
    end
    if LAT.n >= LAT.cap then
        LAT.old, LAT.cur, LAT.n = LAT.cur, {}, 0
        t = {}
        LAT.cur[seed] = t
    end
    t[k] = v
    LAT.n = LAT.n + 1
    return v
end

local function ValueNoise(x, y, cell, seed)
    local fx = x / cell
    local fy = y / cell
    local ix = TYL_Floor(fx)
    local iy = TYL_Floor(fy)
    local tx = fx - ix
    local ty = fy - iy
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    local a, b, c, d
    local t = LAT.cur[seed]
    if t then
        local k = ix * 65536 + iy
        a, b, c, d = t[k], t[k + 65536], t[k + 1], t[k + 65537]
    end
    if a == nil then a = Lattice(ix, iy, seed) end
    if b == nil then b = Lattice(ix + 1, iy, seed) end
    if c == nil then c = Lattice(ix, iy + 1, seed) end
    if d == nil then d = Lattice(ix + 1, iy + 1, seed) end
    local top = a + (b - a) * tx
    local bot = c + (d - c) * tx
    return top + (bot - top) * ty
end

local RegionCuts = nil

local function RegionNoise(x, y, z)
    local seed = 421 + z * 977
    local c = ValueNoise(x, y, 40, seed + 41)
    local amp = 5 + c * 11
    local wx = (ValueNoise(x, y, 11, seed + 17) - 0.5) * amp
    local wy = (ValueNoise(x, y, 11, seed + 29) - 0.5) * amp
    DF.wx, DF.wy = wx, wy
    local px = x + wx
    local py = y + wy
    local wBig = 0.85 - c * 0.4
    return ValueNoise(px, py, 16, seed) * wBig
        + ValueNoise(px, py, 6, seed + 5) * (0.88 - wBig)
        + ValueNoise(px, py, 2.7, seed + 9) * 0.12
end

DF.F_WALL, DF.F_TREE, DF.F_OPEN, DF.F_VINE, DF.F_ROOM = 1, 2, 4, 8, 16
DF.NAT = (TYL_TEST_NATURAL_OFF ~= true)
DF.WALL_PREFIX = { "walls_", "fencing_", "fixtures_railings_", "location_community_cemetary_01_3" }
DF.TREE_PREFIX = { "e_", "vegetation_trees_" }
DF.TreeNameMemo = {}
DF.NM = { own = {}, wall = {}, n = 0 }
function DF.PropsWall(o)
    local props = o:getProperties()
    if props then
        local test = props.has or props.Is
        return test(props, IsoFlagType.collideN) or test(props, IsoFlagType.collideW)
    end
    return false
end
function DF.OpenOf(o)
    if instanceof(o, "IsoWindow") then
        if o:IsOpen() or o:isSmashed() or (o.isDestroyed and o:isDestroyed())
            or (o.isGlassRemoved and o:isGlassRemoved()) then return 2 end
        return 1
    end
    if instanceof(o, "IsoDoor") then
        if o:IsOpen() or (o.isDestroyed and o:isDestroyed()) then return 2 end
        return 1
    end
    if instanceof(o, "IsoThumpable") and o.isDoor and o:isDoor() then
        if o:IsOpen() then return 2 end
        return 1
    end
    return 0
end
function DF.FrameOf(square)
    if DF.FLW == nil then
        DF.FLW = { IsoFlagType.DoorWallW or false, IsoFlagType.DoorWallN or false,
            IsoFlagType.WindowW or false, IsoFlagType.WindowN or false }
    end
    local p = square:getProperties()
    if not p then return false end
    local test = p.has or p.Is
    for k = 1, 4 do
        local fl = DF.FLW[k]
        if fl and test(p, fl) then return true end
    end
    return false
end
DF.EXN = { { 0, -1 }, { 0, 1 } }
DF.EXW = { { -1, 0 }, { 1, 0 } }
DF.EXA = { { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }
function DF.Exterior(square, x, y, z, north)
    local okR, r0 = pcall(square.getRoom, square)
    if not okR then return false end
    if r0 == nil then return true end
    local L = (north == true and DF.EXN) or (north == false and DF.EXW) or DF.EXA
    for k = 1, #L do
        local q = TYL_SquareAt(x + L[k][1], y + L[k][2], z)
        if q == nil or q:getRoom() == nil then return true end
    end
    return false
end
function DF.OpeningAt(square, md, seen)
    local v = md and md["TYLBOPEN"]
    if v ~= nil then return v == true, md end
    local live
    if seen == 2 then live = true
    elseif seen == 1 then live = false
    else
        local ok, fr = pcall(DF.FrameOf, square)
        if not (ok and fr) then return false, md end
        live = true
    end
    if not DF.NOREC then
        md = md or square:getModData()
        md["TYLBOPEN"] = live
    end
    return live, md
end
function DF.FeatOf(o, nm, feat)
    if feat % 2 == 0 then
        local wall = DF.NM.wall[nm]
        if wall == nil then
            wall = false
            for i = 1, #DF.WALL_PREFIX do
                if U.TYL_StartsWith(nm, DF.WALL_PREFIX[i]) then wall = true break end
            end
            if DF.NM.n >= 8192 then DF.NM.own, DF.NM.wall, DF.NM.n = {}, {}, 0 end
            DF.NM.wall[nm] = wall
            DF.NM.n = DF.NM.n + 1
        end
        if not wall then
            local ok, w = pcall(DF.PropsWall, o)
            wall = ok and w == true
        end
        if wall then feat = feat + DF.F_WALL end
    end
    if feat % 16 < 8 and U.TYL_StartsWith(nm, "f_wallvines_") then feat = feat + DF.F_VINE end
    if feat % 4 < 2 then
        local t = DF.TreeNameMemo[nm]
        if t == nil then
            t = U.TYL_StartsWith(nm, "vegetation_trees_")
            if not t and U.TYL_StartsWith(nm, "e_") and not U.TYL_StartsWith(nm, "e_newgrass") then
                if DF.TreeBases == nil then
                    DF.TreeBases = {}
                    local list = TYL_DATA.trees
                    if type(list) == "table" then
                        for i = 1, #list do
                            local base = type(list[i]) == "string" and string.match(list[i], "^(e_%a+_)") or nil
                            if base then DF.TreeBases[base] = true end
                        end
                    end
                end
                local base = string.match(nm, "^(e_%a+_)")
                t = base ~= nil and DF.TreeBases[base] == true
            end
            DF.TreeNameMemo[nm] = t
        end
        if t then feat = feat + DF.F_TREE end
    end
    return feat
end

DF.ZONE_AGE = { TownZone = 0.2, TrailerPark = 0.45, Nav = 0.35, Farm = 0.7, FarmLand = 0.75,
    Vegitation = 0.9, Forest = 0.95, DeepForest = 1.0, PHForest = 0.95, PRForest = 0.95 }
DF.ZoneMemo, DF.ZoneN = {}, 0
function DF.ZoneAge(ix, iy)
    local k = ix * 65536 + iy
    local v = DF.ZoneMemo[k]
    if v ~= nil then return v end
    v = 0.6
    pcall(function()
        local zone = getWorld():getMetaGrid():getZoneAt(ix * 32 + 16, iy * 32 + 16, 0)
        local t = zone and zone:getType()
        if t and DF.ZONE_AGE[t] then v = DF.ZONE_AGE[t] end
    end)
    if DF.ZoneN > 20000 then DF.ZoneMemo, DF.ZoneN = {}, 0 end
    DF.ZoneMemo[k] = v
    DF.ZoneN = DF.ZoneN + 1
    return v
end
function DF.Wild(x, y, z)
    local fx, fy = x / 32 - 0.5, y / 32 - 0.5
    local ix, iy = TYL_Floor(fx), TYL_Floor(fy)
    local tx, ty = fx - ix, fy - iy
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    local a, b = DF.ZoneAge(ix, iy), DF.ZoneAge(ix + 1, iy)
    local c, d = DF.ZoneAge(ix, iy + 1), DF.ZoneAge(ix + 1, iy + 1)
    local zoneAge = (a + (b - a) * tx) + ((c + (d - c) * tx) - (a + (b - a) * tx)) * ty
    return zoneAge * 0.6 + ValueNoise(x, y, 64, 5501 + z * 17) * 0.4
end

function DF.Families()
    return TYL_DATA.blend_grass_families
end

local FieldAt, FamilyNoiseAt
DF.PRot = {}
function DF.RVN(x, y, cell, seed)
    local r = DF.PRot[seed]
    if r == nil then
        local a = (seed * 0.61803) % 1.0 * math.pi
        r = { math.cos(a), math.sin(a), math.cos(a + 0.6458), math.sin(a + 0.6458) }
        DF.PRot[seed] = r
    end
    local c1, s1, c2, s2 = r[1], r[2], r[3], r[4]
    local fx, fy = (x * c1 - y * s1) / cell, (x * s1 + y * c1) / cell
    local ix, iy = TYL_Floor(fx), TYL_Floor(fy)
    local tx, ty = fx - ix, fy - iy
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    local a, b, c, d
    local t = LAT.cur[seed]
    if t then
        local k = ix * 65536 + iy
        a, b, c, d = t[k], t[k + 65536], t[k + 1], t[k + 65537]
    end
    if a == nil then a = Lattice(ix, iy, seed) end
    if b == nil then b = Lattice(ix + 1, iy, seed) end
    if c == nil then c = Lattice(ix, iy + 1, seed) end
    if d == nil then d = Lattice(ix + 1, iy + 1, seed) end
    local top = a + (b - a) * tx
    local n1 = top + ((c + (d - c) * tx) - top) * ty
    local seed2 = seed + 101
    fx, fy = (x * c2 - y * s2) / cell, (x * s2 + y * c2) / cell
    ix, iy = TYL_Floor(fx), TYL_Floor(fy)
    tx, ty = fx - ix, fy - iy
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    a, b, c, d = nil, nil, nil, nil
    t = LAT.cur[seed2]
    if t then
        local k = ix * 65536 + iy
        a, b, c, d = t[k], t[k + 65536], t[k + 1], t[k + 65537]
    end
    if a == nil then a = Lattice(ix, iy, seed2) end
    if b == nil then b = Lattice(ix + 1, iy, seed2) end
    if c == nil then c = Lattice(ix, iy + 1, seed2) end
    if d == nil then d = Lattice(ix + 1, iy + 1, seed2) end
    top = a + (b - a) * tx
    local v = (n1 + (top + ((c + (d - c) * tx) - top) * ty)) * 0.775 - 0.275
    if v < 0 then return 0 elseif v > 1 then return 1 end
    return v
end
function DF.PFbm(x, y, cell, seed)
    return (DF.RVN(x, y, cell, seed) * 2 + DF.RVN(x, y, cell / 2.1, seed + 7)) / 3
end
function DF.PWarp(x, y, seed, amp, cell)
    local c2 = cell * 0.3
    return x + (DF.RVN(x, y, cell, seed) - 0.5) * amp + (DF.RVN(x, y, c2, seed + 3) - 0.5) * amp * 0.45,
        y + (DF.RVN(x, y, cell, seed + 1) - 0.5) * amp + (DF.RVN(x, y, c2, seed + 4) - 0.5) * amp * 0.45
end
function DF.PLayers(x, y, z)
    local zs = z * 977
    local bx, by = DF.PWarp(x, y, 51 + zs, 12, 15)
    local lx, ly = DF.PWarp(x, y, 61 + zs, 9, 11)
    local dx, dy = DF.PWarp(x, y, 71 + zs, 9, 12)
    local gx, gy = DF.PWarp(x, y, 81 + zs, 11, 9)
    return DF.PFbm(bx, by, 22, 52 + zs), DF.PFbm(lx, ly, 14, 62 + zs),
        DF.PFbm(dx, dy, 11, 72 + zs), DF.PFbm(gx, gy, 9, 82 + zs)
end
function DF.PCalibrate()
    local fams, w, tot = DF.Families(), {}, 0
    for i = 1, #fams do w[fams[i].name] = fams[i].weight; tot = tot + fams[i].weight end
    local sm, sl, sd, sg = {}, {}, {}, {}
    local n = 0
    for sy = 0, 39 do
        for sx = 0, 39 do
            n = n + 1
            sm[n], sl[n], sd[n], sg[n] = DF.PLayers(sx * 9 + 100000, sy * 9 + 100000, 0)
        end
    end
    local function cut(t, share)
        table.sort(t)
        local q = TYL_Floor((1 - share) * n)
        if q < 1 then q = 1 end
        if q > n then q = n end
        return share <= 0 and 2 or t[q]
    end
    tot = math.max(tot, 1)
    local sDirt = (w.dirt or 0) / tot
    local sDg = (w.dirtgrass or 0) / tot / (1 - sDirt)
    local sLight = (w.light_grass or 0) / tot / (1 - sDirt - (w.dirtgrass or 0) / tot)
    local sMed = (w.medium_grass or 0) / tot / math.max(0.05, (w.dark_grass or 0) / tot + (w.medium_grass or 0) / tot)
    DF.PCuts = { medium = cut(sm, sMed), light = cut(sl, sLight * 0.8), dirt = cut(sd, sDirt * 0.75),
        dirtgrass = cut(sg, sDg * 1.0) }
    return DF.PCuts
end
DF.PCUTS_DEFAULT = { w = "40,25,15,8,12", medium = 0.5517120760008216, light = 0.6915243031003505,
    dirt = 0.741828664197779, dirtgrass = 0.7243744240418982 }
function DF.PInitCuts()
    local fams, sig = DF.Families(), {}
    local want = { "dark_grass", "medium_grass", "light_grass", "dirtgrass", "dirt" }
    local w = {}
    for i = 1, #fams do w[fams[i].name] = fams[i].weight end
    for i = 1, #want do sig[i] = tostring(w[want[i]] or 0) end
    local d = DF.PCUTS_DEFAULT
    if table.concat(sig, ",") == d.w then
        DF.PCuts = { medium = d.medium, light = d.light, dirt = d.dirt, dirtgrass = d.dirtgrass }
        return DF.PCuts
    end
    return DF.PCalibrate()
end
local function RegionFamily(x, y, z)
    local P = DF.PCuts or DF.PInitCuts()
    local m, l, d, g = DF.PLayers(x, y, z)
    local zs = z * 977
    local fam = "dark_grass"
    if m > P.medium then fam = "medium_grass" end
    if l > P.light then fam = "light_grass" end
    local dv = d - P.dirt
    local pull = dv + 0.12
    if pull < 0 then pull = 0 elseif pull > 0.16 then pull = 0.16 end
    if g - P.dirtgrass + 0.5 * pull > 0 then fam = "dirtgrass" end
    if dv > 0 then return "dirt" end
    local amt = DF.RVN(x, y, 40, 261 + zs) - 0.5 + 0.12 * ((DF.WLD or 2) - 2)
    if DF.RVN(x, y, 5.5, 262 + zs) > 0.80 - 0.25 * amt then return "light_grass" end
    if DF.RVN(x, y, 5.0, 264 + zs) > 0.82 - 0.25 * amt then return "medium_grass" end
    return fam
end

DF.CS = 24
DF.CP = 67108859
function DF.H(a, b, c)
    local v = (a * 73856093 + b * 19349663 + c * 83492791) % DF.CP
    v = (v * v + a * 374761 + 7) % DF.CP
    v = (v * v + b * 668265 + 13) % DF.CP
    v = (v * v + c * 1013) % DF.CP
    return v / DF.CP
end
DF.CellMemo, DF.CellN = {}, 0
function DF.AddSeed(list, x0, y0, sx, sy, r, el, rnd)
    local CS = DF.CS
    local ox = x0 - sx
    if sx - (x0 + CS) > ox then ox = sx - (x0 + CS) end
    if ox < 0 then ox = 0 end
    local oy = y0 - sy
    if sy - (y0 + CS) > oy then oy = sy - (y0 + CS) end
    if oy < 0 then oy = 0 end
    local out = ox > oy and ox or oy
    local a1, a2, a3, a5 = rnd() * 0.3, rnd() * 0.24, rnd() * 0.18, rnd() * 0.1
    local k = el * (1 + a1 + a2 + a3 + a5) * 1.6
    local room = CS - 1 - out
    if r * k > room then r = room / k end
    if r < 1 then return end
    local th = rnd() * 6.2832
    local p1, p2, p3, p5 = rnd() * 6.2832, rnd() * 6.2832, rnd() * 6.2832, rnd() * 6.2832
    list[#list + 1] = { x = sx, y = sy, r = r, reach2 = (r * k) ^ 2, el = el,
        ca = math.cos(th), sa = math.sin(th),
        a1 = a1, c1 = math.cos(p1), s1 = math.sin(p1), a2 = a2, c2 = math.cos(p2), s2 = math.sin(p2),
        a3 = a3, c3 = math.cos(p3), s3 = math.sin(p3), a5 = a5, c5 = math.cos(p5), s5 = math.sin(p5) }
end
function DF.ColonyCell(cx, cy, z)
    local key = (cx * 65536 + cy) * 64 + (z + 32)
    local list = DF.CellMemo[key]
    if list then return list end
    list = {}
    local CS = DF.CS
    local x0, y0 = cx * CS, cy * CS
    local n = 0
    local function rnd()
        n = n + 1
        return DF.H(cx * 131 + n, cy * 71 - n, 5813 + z * 97)
    end
    local w = DF.WildAt(x0 + 12, y0 + 12, z)
    local count = 0
    local u = rnd()
    if u < 0.12 + 0.2 * (1 - w) then count = 0
    elseif u < 0.55 then count = 1
    elseif u < 0.88 then count = 2
    else count = 3 end
    for c = 1, count do
        local sx = x0 + CS * (0.12 + 0.76 * rnd())
        local sy = y0 + CS * (0.12 + 0.76 * rnd())
        local R = (2.5 + 8.5 * rnd() ^ 1.7) * (0.75 + 0.45 * w)
        local el = 1 + 1.2 * rnd() ^ 1.4
        DF.AddSeed(list, x0, y0, sx, sy, R, el, rnd)
        local chains = TYL_Floor(rnd() * (1.6 + 2 * w))
        for ch = 1, chains do
            local phi = rnd() * 6.2832
            local px, py, r = sx, sy, R
            local steps = 2 + TYL_Floor(rnd() * 3)
            for st = 1, steps do
                local d = r * (0.75 + 0.5 * rnd())
                phi = phi + (rnd() - 0.5) * 1.1
                px = px + math.cos(phi) * d
                py = py + math.sin(phi) * d
                r = r * (0.5 + 0.25 * rnd())
                if r < 1.1 then break end
                DF.AddSeed(list, x0, y0, px, py, r, 1 + 0.6 * rnd(), rnd)
            end
        end
        local sats = TYL_Floor(rnd() * 2.6)
        for k = 1, sats do
            local a = rnd() * 6.2832
            local d = R * (1.4 + 0.9 * rnd())
            DF.AddSeed(list, x0, y0, sx + math.cos(a) * d, sy + math.sin(a) * d, 1.2 + 1.8 * rnd(), 1 + 0.5 * rnd(), rnd)
        end
    end
    if DF.CellN >= 4000 then DF.CellMemo, DF.CellN = {}, 0 end
    DF.CellMemo[key] = list
    DF.CellN = DF.CellN + 1
    return list
end
DF.BinV, DF.BinN = {}, 0
function DF.LatD(ix, iy, seed)
    local h = (ix * 73856093 + iy * 19349663 + seed * 83492791) % LP
    h = (h * h + ix * 374761 + 7) % LP
    h = (h * h + iy * 668265 + 13) % LP
    h = (h * h + seed * 1013) % LP
    return h / LP
end
function DF.VNd(x, y, cell, seed)
    local fx, fy = x / cell, y / cell
    local ix, iy = TYL_Floor(fx), TYL_Floor(fy)
    local tx, ty = fx - ix, fy - iy
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    local L = DF.LatD
    local a, b, c, d = L(ix, iy, seed), L(ix + 1, iy, seed), L(ix, iy + 1, seed), L(ix + 1, iy + 1, seed)
    local top, bot = a + (b - a) * tx, c + (d - c) * tx
    return top + (bot - top) * ty
end

function DF.VN2(x, y, cell, sa, sb)
    local fx, fy = x / cell, y / cell
    local ix, iy = TYL_Floor(fx), TYL_Floor(fy)
    local tx, ty = fx - ix, fy - iy
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    local k = ix * 65536 + iy
    local out1
    for pass = 1, 2 do
        local sd = pass == 1 and sa or sb
        local a, b, c, d
        local t = LAT.cur[sd]
        if t then a, b, c, d = t[k], t[k + 65536], t[k + 1], t[k + 65537] end
        if a == nil then a = Lattice(ix, iy, sd) end
        if b == nil then b = Lattice(ix + 1, iy, sd) end
        if c == nil then c = Lattice(ix, iy + 1, sd) end
        if d == nil then d = Lattice(ix + 1, iy + 1, sd) end
        local top, bot = a + (b - a) * tx, c + (d - c) * tx
        if pass == 1 then out1 = top + (bot - top) * ty else return out1, top + (bot - top) * ty end
    end
end

function DF.ColonyBins(ccx, ccy, z)
    local k = (ccx * 4096 + ccy) * 64 + (z + 32)
    local bins = DF.BinV[k]
    if bins == nil then
        if DF.BinN >= 4000 then DF.BinV, DF.BinN = {}, 0 end
        local CS = DF.CS
        bins = {}
        for b = 1, 16 do bins[b] = {} end
        for oy = -1, 1 do
            for ox = -1, 1 do
                local list = DF.ColonyCell(ccx + ox, ccy + oy, z)
                for i = 1, #list do
                    local sd = list[i]
                    for by = 0, 3 do
                        local y0 = ccy * CS + by * 6
                        local dy = sd.y < y0 and y0 - sd.y or (sd.y > y0 + 6 and sd.y - y0 - 6 or 0)
                        for bx = 0, 3 do
                            local x0 = ccx * CS + bx * 6
                            local dx = sd.x < x0 and x0 - sd.x or (sd.x > x0 + 6 and sd.x - x0 - 6 or 0)
                            if dx * dx + dy * dy <= sd.reach2 then
                                local bl = bins[by * 4 + bx + 1]
                                bl[#bl + 1] = sd
                            end
                        end
                    end
                end
            end
        end
        DF.BinV[k] = bins
        DF.BinN = DF.BinN + 1
    end
    return bins
end

function DF.Colony(x, y, z)
    local seed = 6151 + z * 29
    local w1x, w1y = DF.VN2(x, y, 9, seed, seed + 1)
    local w2x, w2y = DF.VN2(x, y, 3.3, seed + 2, seed + 3)
    local w3x, w3y = DF.VNd(x, y, 1.6, seed + 4), DF.VNd(x, y, 1.6, seed + 5)
    local px = x + (w1x - 0.5) * 5 + (w2x - 0.5) * 2.2 + (w3x - 0.5) * 2.4
    local py = y + (w1y - 0.5) * 5 + (w2y - 0.5) * 2.2 + (w3y - 0.5) * 2.4
    local CS = DF.CS
    local ccx, ccy = TYL_Floor(px / CS), TYL_Floor(py / CS)
    local best, second = -0.6, -0.6
    local sbx, sby = TYL_Floor((px - ccx * CS) / 6), TYL_Floor((py - ccy * CS) / 6)
    if sbx < 0 then sbx = 0 elseif sbx > 3 then sbx = 3 end
    if sby < 0 then sby = 0 elseif sby > 3 then sby = 3 end
    do
        do
            local list = DF.ColonyBins(ccx, ccy, z)[sby * 4 + sbx + 1]
            for i = 1, #list do
                local sd = list[i]
                local dx, dy = px - sd.x, py - sd.y
                local d2 = dx * dx + dy * dy
                if d2 < sd.reach2 then
                    local u = (dx * sd.ca + dy * sd.sa) / sd.el
                    local v = dy * sd.ca - dx * sd.sa
                    local rho = math.sqrt(u * u + v * v)
                    local val
                    if rho < 1e-6 then
                        val = 1
                    else
                        local c, s = u / rho, v / rho
                        local c2, s2 = c * c - s * s, 2 * c * s
                        local c3, s3 = c * c2 - s * s2, s * c2 + c * s2
                        local c5, s5 = c3 * c2 - s3 * s2, s3 * c2 + c3 * s2
                        local k = 1 + sd.a1 * (c * sd.c1 + s * sd.s1) + sd.a2 * (c2 * sd.c2 + s2 * sd.s2)
                            + sd.a3 * (c3 * sd.c3 + s3 * sd.s3) + sd.a5 * (c5 * sd.c5 + s5 * sd.s5)
                        val = 1 - rho / (sd.r * k)
                    end
                    if val > best then
                        second = best
                        best = val
                    elseif val > second then
                        second = val
                    end
                end
            end
        end
    end
    if second > -0.3 then
        best = best + 0.3 * (second + 0.3)
    end
    if best > 0.1 then
        local hole = ValueNoise(px, py, 4.5, seed + 7)
        if hole > 0.72 then
            local wgt = (best - 0.1) / 0.4
            if wgt > 1 then wgt = 1 end
            best = best - wgt * (hole - 0.72) * 3.5
        end
    end
    local f = best * 1.8
    if f > 1 then f = 1 elseif f < -1 then f = -1 end
    return f
end
DF.ColV, DF.ColN = {}, 0
function DF.ColonyAt(x, y, z)
    local k = (x * 16384 + y) * 64 + (z + 32)
    local v = DF.ColV[k]
    if v == nil then
        if DF.ColN >= TYL_C.MEMO_CAP then DF.ColV, DF.ColN = {}, 0 end
        v = DF.Colony(x, y, z)
        DF.ColV[k] = v
        DF.ColN = DF.ColN + 1
    end
    return v
end

local function BoundaryField(x, y, z)
    local seed = 7717 + z * 313
    local c = ValueNoise(x, y, 37, seed + 23)
    local amp = 0.6 + c * 0.8
    local lobes = ValueNoise(x, y, 3.5, seed) * (1 - c) + ValueNoise(x, y, 6, seed + 3) * c
    if not DF.NAT then
        return ((lobes - 0.5) * 2.2 + (ValueNoise(x, y, 12, seed + 5) - 0.5) * 0.5
            + (ValueNoise(x, y, 2, seed + 11) - 0.5) * 0.9) * amp
    end
    local f = DF.ColonyAt(x, y, z) * 1.25
        + ((lobes - 0.5) * 0.7 + (ValueNoise(x, y, 2, seed + 11) - 0.5) * 0.5) * amp * 0.5
    do
        f = f * (0.8 + 0.4 * ValueNoise(x, y, 18, 6173 + z * 7)) + (DF.Wild(x, y, z) - 0.55) * 0.5
    end
    return f
end

local NFieldV, NFamV, NCount = {}, {}, 0
local NFieldO, NFamO = {}, {}
local function NoiseSlot(k)
    if NFieldV[k] == nil then
        if NCount >= TYL_C.MEMO_CAP then
            NFieldO, NFamO = NFieldV, NFamV
            NFieldV, NFamV, NCount = {}, {}, 0
            TYL_C.stats.blendCacheRot = (TYL_C.stats.blendCacheRot or 0) + 1
        end
        NCount = NCount + 1
        return true
    end
    return false
end
FieldAt = function(x, y, z)
    local k = (x * 16384 + y) * 64 + (z + 32)
    local v = NFieldV[k]
    if v == nil then
        NoiseSlot(k)
        v = NFieldO[k]
        if v == nil then
            v = BoundaryField(x, y, z)
        end
        NFieldV[k] = v
    end
    return v
end
FamilyNoiseAt = function(x, y, z)
    local k = (x * 16384 + y) * 64 + (z + 32)
    local v = NFamV[k]
    if v == nil then
        v = NFamO[k]
        if v == nil then
            v = RegionFamily(x, y, z)
        end
        if NFieldV[k] == nil then
            NoiseSlot(k)
            NFieldV[k] = NFieldO[k] or BoundaryField(x, y, z)
        end
        NFamV[k] = v
    end
    return v
end

DF.JitV, DF.JitO, DF.JitN = {}, {}, 0
function DF.JitterAt(x, y, z)
    local k = (x * 16384 + y) * 64 + (z + 32)
    local v = DF.JitV[k]
    if v == nil then
        v = DF.JitO[k]
        if v == nil then
            v = DF.VNd(x, y, 1.9, 3307 + z * 5)
        end
        if DF.JitN >= TYL_C.MEMO_CAP then DF.JitO, DF.JitV, DF.JitN = DF.JitV, {}, 0 end
        DF.JitV[k] = v
        DF.JitN = DF.JitN + 1
    end
    return v
end

DF.MAIN_CUT = 0.45
DF.BAY_LO, DF.BAY_HI = 0.6, 0.75
DF.SUPPORT_W = 0.4
DF.FIELD_AMP = 0.5

local function BaseOfFloorName(name)
    if not name then
        return "void"
    end
    local kinds = TYL_DATA.blend_base_prefix_kinds
    if kinds then
        for i = 1, #kinds do
            if U.TYL_StartsWith(name, kinds[i].prefix) then
                return kinds[i].kind
            end
        end
    end
    if U.TYL_StartsWith(name, "blends_water") or U.TYL_StartsWith(name, "floors_exterior_water") then
        return "water"
    end
    if U.TYL_StartsWith(name, "blends_natural_01") or U.TYL_StartsWith(name, "floors_exterior_natural_") then
        return "natural"
    end
    return "other"
end

local function CoverKind(mat)
    local def = TYL_DATA.blend_materials and TYL_DATA.blend_materials[mat]
    if def and def.coverKind then
        return def.coverKind
    end
    if mat == "dirt" or mat == "sand" then
        return mat
    end
    return "grass"
end

local function CanTransition(base, mat)
    if not base or not mat or base == "void" or base == "water" then
        return false
    end
    local rules = TYL_DATA.blend_transition_rules[CoverKind(mat)]
    return rules ~= nil and (rules.all == true or rules[base] == true)
end

local function IsOwnedVegetation(name)
    if type(name) ~= "string" then
        return false
    end
    local v = DF.NM.own[name]
    if v == nil then
        v = U.TYL_StartsWith(name, "e_newgrass_") or U.TYL_StartsWith(name, "d_plants_tyl_")
        if DF.NM.n >= 8192 then DF.NM.own, DF.NM.wall, DF.NM.n = {}, {}, 0 end
        DF.NM.own[name] = v
        DF.NM.n = DF.NM.n + 1
    end
    return v
end

DF.PS_TTL = 1800
TYL_C.MEMO_CAP = TYL_C.MEMO_CAP or 20000
TYL_C.spkB = TYL_C.spkB or {}
TYL_C.bsState = TYL_C.bsState or {}
TYL_C.bsBase = TYL_C.bsBase or {}
TYL_C.bsTick = TYL_C.bsTick or {}
TYL_C.bsCount = TYL_C.bsCount or 0
TYL_C.bsState0 = TYL_C.bsState0 or {}
TYL_C.bsBase0 = TYL_C.bsBase0 or {}
TYL_C.bsTick0 = TYL_C.bsTick0 or {}
local BTick = 0

function DF.BsRotateIfFull()
    if TYL_C.bsCount >= TYL_C.MEMO_CAP then
        TYL_C.bsState0, TYL_C.bsBase0, TYL_C.bsTick0 = TYL_C.bsState, TYL_C.bsBase, TYL_C.bsTick
        TYL_C.bsState, TYL_C.bsBase, TYL_C.bsTick = {}, {}, {}
        TYL_C.bsCount = 0
        TYL_C.stats.blendCacheRot = (TYL_C.stats.blendCacheRot or 0) + 1
    end
end

local function ScanCached(key)
    local t = TYL_C.bsTick[key]
    if t ~= nil and BTick - t <= DF.PS_TTL then
        return TYL_C.bsBase[key], TYL_C.bsState[key]
    end
    if t == nil then
        t = TYL_C.bsTick0[key]
        if t ~= nil and BTick - t <= DF.PS_TTL then
            local b, st = TYL_C.bsBase0[key], TYL_C.bsState0[key]
            DF.BsRotateIfFull()
            TYL_C.bsCount = TYL_C.bsCount + 1
            TYL_C.bsState[key], TYL_C.bsBase[key], TYL_C.bsTick[key] = st, b, t
            return b, st
        end
    end
    return nil, nil
end

local function ScanSquare(square, x, y, z)
    local key = KEY(x, y, z)
    local hit = TYL_C.matCache[key]
    if hit ~= nil then
        return TYL_C.matBaseCache[key], hit
    end
    local pb, ps = ScanCached(key)
    if ps ~= nil then
        return pb, ps
    end

    local md = nil
    if square:hasModData() then
        md = square:getModData()
    end

    local terrain = U.TYL_TerrainAt(square, x, y, z)
    local floorName = terrain and terrain.name or nil
    local orig = md and md["TYLBFLOOR"] or nil
    local base = BaseOfFloorName(type(orig) == "string" and orig or floorName)

    local state = 0
    local feat = 0
    if md and md["TYLBCLEAN"] == true then
        state = md["TYLBCV"] and 4 or 2
    else
        local objects = U.TYL_ObjListAt(square, x, y, z)
        local seenOpen, openNorth = 0, nil
        for i = 1, objects.n do
            local o = objects[i]
            local nm = o and o.getSpriteName and o:getSpriteName() or nil
            if state == 0 and IsOwnedVegetation(nm) then
                state = 1
            end
            if nm then
                feat = DF.FeatOf(o, nm, feat)
            end
            if o and seenOpen < 2 and instanceof then
                local okO, ov = pcall(DF.OpenOf, o)
                if okO and ov > 0 then
                    if ov > seenOpen then seenOpen = ov end
                    local okN, nn = pcall(o.getNorth, o)
                    if okN and nn ~= nil then openNorth = nn == true end
                end
            end
        end
        local isOpen
        isOpen, md = DF.OpeningAt(square, md, seenOpen)
        if isOpen then feat = feat + DF.F_OPEN end
        if z > 0 and feat % 16 < 8 and base ~= "void" then
            local below = TYL_SquareAt(x, y, z - 1)
            if below then
                local ob = U.TYL_ObjListAt(below, x, y, z - 1)
                for k = 1, ob.n do
                    local q = ob[k]
                    local qn = q and q.getSpriteName and q:getSpriteName() or nil
                    if qn and U.TYL_StartsWith(qn, "f_wallvines_") then feat = feat + DF.F_VINE break end
                end
            end
        end
        if state == 0 and md and (md["TYLBCUT"] == true or md["TYLBSEED"] == true) then
            state = 1
        end
        local okR, room = pcall(square.getRoom, square)
        if okR and room ~= nil then
            feat = feat + DF.F_ROOM
            if state == 0 then state = 3 end
        end
    end

    state = state + 8 * feat
    TYL_C.matBaseCache[key] = base
    TYL_C.matCache[key] = state
    local n = TYL_C.matKeyN + 1
    TYL_C.matKeyN = n
    TYL_C.matKeys[n] = key
    if TYL_C.bsTick[key] == nil then
        DF.BsRotateIfFull()
        TYL_C.bsCount = TYL_C.bsCount + 1
    end
    TYL_C.bsState[key] = state
    TYL_C.bsBase[key] = base
    TYL_C.bsTick[key] = BTick
    return base, state
end

function DF.IsLegacyBlendName(name)
    return type(name) == "string"
        and (U.TYL_StartsWith(name, TYL_DATA.blend_prefix) or OwnAtlasName[name] == true)
end

function DF.DetachLegacy(floor, keepStr)
    if not floor or not floor.getAttachedAnimSprite then
        return false
    end
    local keep = {}
    if keepStr then
        for nm in string.gmatch(keepStr, "[^|]+") do
            keep[nm] = (keep[nm] or 0) + 1
        end
    end
    local removed = false
    pcall(function()
        local attached = floor:getAttachedAnimSprite()
        if not attached or attached:isEmpty() then
            return
        end
        local n = attached:size()
        local drop = {}
        for i = n - 1, 0, -1 do
            local inst = attached:get(i)
            local ps = inst and inst.parentSprite or nil
            local nm = ps and ps.getName and ps:getName() or nil
            if nm and DF.IsLegacyBlendName(nm) then
                if (keep[nm] or 0) > 0 then
                    keep[nm] = keep[nm] - 1
                else
                    drop[i] = true
                    removed = true
                end
            end
        end
        if removed then
            local kept = ArrayList.new()
            for i = 0, n - 1 do
                if not drop[i] then
                    kept:add(attached:get(i))
                end
            end
            floor:setAttachedAnimSprite(kept)
        end
    end)
    return removed
end

function DF.MigrateLegacy(square, x, y, z)
    if isClient() or not square then
        return false
    end
    local md = nil
    pcall(function() md = square:getModData() end)
    if not md then
        return false
    end

    local changed = false
    local orig = md["TYLBFLOOR"]
    local full = md["TYLBFULL"]

    local hadState = md["TYLBBLEND"] ~= nil or orig ~= nil or full ~= nil
        or md["TYLBSPECK"] ~= nil or md["TYLBPROM"] ~= nil or md["TYLBCLEAN"] ~= nil
    if not hadState then
        return false
    end

    local list = nil
    pcall(function() list = square:getObjects() end)

    if type(orig) == "string" or type(full) == "string" then
        local target = nil
        if list then
            for i = 0, list:size() - 1 do
                local o = list:get(i)
                local nm = SpriteNameOf(o)
                if nm and FullNameToMat[nm] and not IsTagged(o) then
                    target = o
                    break
                end
            end
        end
        if target and type(orig) == "string" and U.TYL_Sprite(orig) then
            if SetObjectSprite(target, orig) then
                pcall(function() target:transmitUpdatedSpriteToClients() end)
                changed = true
            end
        elseif not target and type(orig) == "string" and U.TYL_Sprite(orig) then
            local hasFloor = false
            pcall(function() hasFloor = square:getFloor() ~= nil end)
            if not hasFloor then
                local cell = TYL_C.cell or (TYL_C.apiCell and TYL_C.apiCell()) or getCell()
                local obj = nil
                pcall(function() obj = IsoObject.new(cell, square, orig) end)
                if obj then
                    local ok = pcall(function() square:transmitAddObjectToSquare(obj, 0) end)
                    if not ok then
                        ok = pcall(function() square:AddTileObject(obj, 0) end)
                    end
                    changed = ok or changed
                end
            end
        end
        md["TYLBFLOOR"] = nil
        md["TYLBFULL"] = nil
        changed = true
    end

    pcall(function() list = square:getObjects() end)
    if list then
        local firstFloor = nil
        local extras = {}
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            local nm = SpriteNameOf(o)
            local reg = nm and U.TYL_Sprite(nm) or nil
            if reg and not IsTagged(o) then
                if IsSolidFloorSprite(nm) then
                    local cur = nil
                    pcall(function() cur = o:getSprite() end)
                    if cur ~= nil and cur ~= reg then
                        if SetObjectSprite(o, nm) then
                            pcall(function() o:transmitUpdatedSpriteToClients() end)
                            changed = true
                        end
                    end
                    if firstFloor == nil then
                        firstFloor = o
                    elseif FullNameToMat[nm] then
                        local att = 0
                        pcall(function()
                            local a = o:getAttachedAnimSprite()
                            att = a and a:size() or 0
                        end)
                        if att == 0 then
                            extras[#extras + 1] = o
                        end
                    end
                elseif DF.IsLegacyBlendName(nm) then
                    extras[#extras + 1] = o
                end
            end
        end
        for k = 1, #extras do
            if U.TYL_SafeRemoveObject(square, extras[k], x, y, z) then
                changed = true
            end
        end
    end

    local floor = nil
    pcall(function() floor = square:getFloor() end)
    if DF.DetachLegacy(floor, md["TYLBATT"]) then
        pcall(function() floor:transmitUpdatedSpriteToClients() end)
        changed = true
    end

    if md["TYLBSPECK"] ~= nil or md["TYLBPROM"] ~= nil then
        md["TYLBSPECK"] = nil
        md["TYLBPROM"] = nil
        changed = true
    end

    if changed then
        pcall(function() square:RecalcProperties() end)
        if isServer() then
            pcall(function() square:transmitModdata() end)
            DF.perfTx()
        end
        U.TYL_DirtyTileAt(x, y, z)
    end
    return changed
end

TYL_C.bPlan = TYL_C.bPlan or {}
TYL_C.bPlanN = TYL_C.bPlanN or 0
TYL_C.bPlan0 = TYL_C.bPlan0 or {}
local function PlanApplied(k, want)
    local P = TYL_C.bPlan
    if P[k] == nil then
        if TYL_C.bPlanN >= TYL_C.MEMO_CAP then
            TYL_C.bPlan0 = P
            P = {}
            TYL_C.bPlan = P
            TYL_C.bPlanN = 0
            TYL_C.stats.blendCacheRot = (TYL_C.stats.blendCacheRot or 0) + 1
        end
        TYL_C.bPlanN = TYL_C.bPlanN + 1
    end
    P[k] = want
end

local SyncPiecesRaw
local function SyncPieces(square, x, y, z, want, str)
    local k = KEY(x, y, z)
    local cur = TYL_C.bPlan[k]
    if cur == nil and TYL_C.bPlan0[k] == want then
        PlanApplied(k, want)
        cur = want
    end
    if cur == want then
        TYL_C.stats.blendSyncSkips = (TYL_C.stats.blendSyncSkips or 0) + 1
        return false
    end
    if str == nil then str = want end
    local changed = SyncPiecesRaw(square, x, y, z, str)
    if not isClient() and square then
        PlanApplied(k, want)
    end
    return changed
end

local AT = {}
function AT.NamesScan(obj, out)
    local n = 0
    local a = obj:getAttachedAnimSprite()
    if a then
        for i = 0, a:size() - 1 do
            local inst = a:get(i)
            local ps = inst and inst.parentSprite or nil
            if ps == nil and inst and inst.getParentSprite then ps = inst:getParentSprite() end
            n = n + 1
            out[n] = (ps and ps.getName and ps:getName()) or "?"
        end
    end
    return n
end
function AT.NamesInto(obj, out)
    local ok, n = pcall(AT.NamesScan, obj, out)
    if not ok then n = 0 end
    for i = n + 1, #out do out[i] = nil end
    return n
end
function AT.Names(obj)
    local out = {}
    AT.NamesInto(obj, out)
    return out
end

function AT.SplitInto(str, t)
    local n = 0
    if str then
        for name in string.gmatch(str, "[^|]+") do
            n = n + 1
            t[n] = name
        end
    end
    for i = n + 1, #t do t[i] = nil end
    return n
end

function AT.Redraw(square)
    pcall(square.invalidateRenderChunkLevel, square, 256)
end

function AT.AttachScan(obj, names)
    local ok = true
    local a = obj:getAttachedAnimSprite()
    if not a then
        a = ArrayList.new()
        obj:setAttachedAnimSprite(a)
    end
    for i = 1, #names do
        local spr = U.TYL_Sprite(names[i])
        if spr then
            a:add(spr:newInstance())
        else
            ok = false
        end
    end
    return ok
end
function AT.AttachAll(obj, names)
    local ok, res = pcall(AT.AttachScan, obj, names)
    return ok and res
end

AT.DI, AT.DN, AT.DD = {}, {}, {}
function AT.DetachScan(obj, names)
    local a = obj:getAttachedAnimSprite()
    if not a then
        return false
    end
    local n = a:size()
    local insts, nms, drop = AT.DI, AT.DN, AT.DD
    for i = 0, n - 1 do
        local inst = a:get(i)
        local ps = inst and inst.parentSprite or nil
        if ps == nil and inst and inst.getParentSprite then ps = inst:getParentSprite() end
        insts[i + 1] = inst
        nms[i + 1] = ps and ps.getName and ps:getName() or false
        drop[i + 1] = false
    end
    local removed = false
    for k = #names, 1, -1 do
        for i = n, 1, -1 do
            if not drop[i] and nms[i] == names[k] then
                drop[i] = true
                removed = true
                break
            end
        end
    end
    if removed then
        local out = ArrayList.new()
        for i = 1, n do
            if not drop[i] then out:add(insts[i]) end
        end
        obj:setAttachedAnimSprite(out)
    end
    for i = 1, n do insts[i] = nil end
    return removed
end
function AT.DetachOurs(obj, names)
    if #names == 0 then
        return false
    end
    local ok, removed = pcall(AT.DetachScan, obj, names)
    return ok and removed
end

function AT.Tx(obj)
    if isServer() then
        pcall(obj.transmitUpdatedSpriteToClients, obj)
        DF.perfTx()
    end
end

function AT.OrigFloorScan(square)
    local list = square:getObjects()
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        if o and not IsTagged(o) then
            local nm = SpriteNameOf(o)
            if nm and IsSolidFloorSprite(nm) then
                return o
            end
        end
    end
    return nil
end
function AT.OrigFloor(square)
    local ok, found = pcall(AT.OrigFloorScan, square)
    return ok and found or nil
end

function AT.SetMd(square, md, want)
    if not md then
        return
    end
    local newV = (want ~= "") and want or nil
    local wasSet = md.TYLBBLEND ~= nil
    if md.TYLBBLEND ~= newV then
        md.TYLBBLEND = newV
        if isServer() and wasSet ~= (newV ~= nil) then
            pcall(square.transmitModdata, square)
            DF.perfTx()
        end
        if not wasSet and newV ~= nil then
            local sx, sy, sz = square:getX(), square:getY(), square:getZ()
            if TYL_C.indoorVegOnBlend then
                pcall(TYL_C.indoorVegOnBlend, square, sx, sy, sz)
            end
            if TYL_C.odTouchAt then
                pcall(TYL_C.odTouchAt, sx, sy, sz)
            end
        end
    end
end
AT.WL, AT.RC, AT.RL, AT.OU = {}, {}, {}, {}

SyncPiecesRaw = function(square, x, y, z, want)
    if isClient() or not square then
        return false
    end
    local okM, md = pcall(square.getModData, square)
    if not okM then md = nil end

    local wantList = AT.WL
    local nWant = AT.SplitInto(want, wantList)

    local objects = U.TYL_ObjListAt(square, x, y, z)
    local tagged = nil
    for i = 1, objects.n do
        local o = objects[i]
        if o and IsTagged(o) then
            tagged = tagged or {}
            tagged[#tagged + 1] = o
        end
    end
    local nTagged = tagged and #tagged or 0
    local floor = AT.OrigFloor(square)

    if not floor then
        local fullObjs = {}
        for n = 1, nTagged do
            local nm = SpriteNameOf(tagged[n])
            if nm and FullNameToMat[nm] ~= nil then fullObjs[#fullObjs + 1] = tagged[n] end
        end
        if #fullObjs > 0 then
            local host = fullObjs[#fullObjs]
            local hostWant = {}
            for n = 2, nWant do hostWant[#hostWant + 1] = wantList[n] end
            if table.concat(AT.Names(host), "|") ~= table.concat(hostWant, "|") then
                pcall(function() host:setAttachedAnimSprite(ArrayList.new()) end)
                AT.AttachAll(host, hostWant)
                AT.Tx(host)
            end
        end
        AT.SetMd(square, md, want)
        return false
    end

    local rec, real, ours = AT.RC, AT.RL, AT.OU
    local nRec = AT.SplitInto(md and md.TYLBATT or nil, rec)
    local nReal = AT.NamesInto(floor, real)
    local nOurs = 0
    local k = nReal
    for n = nRec, 1, -1 do
        local f = k
        while f >= 1 and real[f] ~= rec[n] do f = f - 1 end
        if f >= 1 then
            nOurs = nOurs + 1
            ours[nOurs] = rec[n]
            k = f - 1
        end
    end
    for i = nOurs + 1, #ours do ours[i] = nil end
    for i = 1, TYL_Floor(nOurs / 2) do
        ours[i], ours[nOurs + 1 - i] = ours[nOurs + 1 - i], ours[i]
    end
    if nOurs ~= nRec then
        TYL_C.stats.blendRepaired = (TYL_C.stats.blendRepaired or 0) + 1
    end
    local same = nOurs == nWant
    if same then
        for i = 1, nOurs do
            if ours[i] ~= wantList[i] then same = false break end
        end
    end

    if nTagged == 0 and nOurs == nRec and same then
        AT.SetMd(square, md, want)
        return false
    end

    if nTagged > 0 then
        local w2, o2 = {}, {}
        for i = 1, nWant do w2[i] = wantList[i] end
        for i = 1, nOurs do o2[i] = ours[i] end
        wantList, ours = w2, o2
        for i = nTagged, 1, -1 do
            U.TYL_SafeRemoveObject(square, tagged[i], x, y, z)
        end
    end
    TYL_C.stats.blendLegacyPieces = (TYL_C.stats.blendLegacyPieces or 0) + nTagged

    if not same then
        AT.DetachOurs(floor, ours)
        if nWant > 0 then
            AT.AttachAll(floor, wantList)
        end
        AT.Tx(floor)
    end
    if md then
        md.TYLBATT = (nWant > 0) and want or nil
    end

    AT.SetMd(square, md, want)
    AT.Redraw(square)
    U.TYL_DirtyTileAt(x, y, z)
    return true
end

local PieceOut = {}

local function GridDir(G, d)
    if d == "n" then return G[1][2] end
    if d == "s" then return G[3][2] end
    if d == "e" then return G[2][3] end
    return G[2][1]
end

local function Excluded(def, own)
    if own == nil then
        return false
    end
    local ex = def.excludes
    for i = 1, #ex do
        if ex[i] == own then
            return true
        end
    end
    return false
end

local function WorldedPiecesRef(G, base, x, y, z, skipMat)
    local own = G[2][2]
    local n = 0
    for li = 1, #LAYERS do
        local best = nil
        local bestMat = nil
        for mi = 1, #FAM_ORDER do
            local mat = FAM_ORDER[mi]
            local def = DEFS[mat]
            local L = (def and def.layers == "dirt" and BLOCKS.layers_dirt) and BLOCKS.layers_dirt[li] or LAYERS[li]
            if def and own ~= mat and not Excluded(def, own) and CanTransition(base, mat) then
                local mE = GridDir(G, L.e) == mat
                local mX1 = GridDir(G, L.x1) == mat
                local mX2 = GridDir(G, L.x2) == mat
                if mE and not mX1 and not mX2 then
                    local idx = def.base + L.eo
                    if def.variants ~= false and TYL_Hash2D(x * 8 + L.eo, y, 991 + z * 131 + L.eo * 7) < 0.5 then
                        idx = def.base + L.vo
                    end
                    best = idx
                    bestMat = mat
                end
                if GridDir(G, L.c1) == mat and GridDir(G, L.c2) == mat then
                    best = def.base + L.co
                    bestMat = mat
                end
            end
        end
        if best and skipMat ~= nil and bestMat == skipMat then
            best = nil
            TYL_C.stats.blendSelfSkips = (TYL_C.stats.blendSelfSkips or 0) + 1
        end
        if best then
            n = n + 1
            PieceOut[n] = AtlasName(best)
        end
    end
    return n
end

local MatCode = { [false] = 0 }
local CodeCount = 0
for mi = 1, #FAM_ORDER do
    CodeCount = CodeCount + 1
    MatCode[FAM_ORDER[mi]] = CodeCount
end
local BaseCode, BaseNext = {}, 0
local PatMemo = {}
local AtlasNames = {}
local function AtlasNameFast(idx)
    local nm = AtlasNames[idx]
    if nm == nil then
        nm = AtlasName(idx)
        AtlasNames[idx] = nm
    end
    return nm
end

local function BuildPattern(own, N, S, E, W, base, skipMat)
    local out = { n = 0, skips = 0 }
    local G = { { nil, N, nil }, { W, own, E }, { nil, S, nil } }
    for li = 1, #LAYERS do
        local best, bestMat, alt, eo = nil, nil, nil, nil
        for mi = 1, #FAM_ORDER do
            local mat = FAM_ORDER[mi]
            local def = DEFS[mat]
            local L = (def and def.layers == "dirt" and BLOCKS.layers_dirt) and BLOCKS.layers_dirt[li] or LAYERS[li]
            if def and own ~= mat and not Excluded(def, own) and CanTransition(base, mat) then
                local mE = GridDir(G, L.e) == mat
                local mX1 = GridDir(G, L.x1) == mat
                local mX2 = GridDir(G, L.x2) == mat
                if mE and not mX1 and not mX2 then
                    best = def.base + L.eo
                    alt = (def.variants ~= false) and (def.base + L.vo) or nil
                    eo = L.eo
                    bestMat = mat
                end
                if GridDir(G, L.c1) == mat and GridDir(G, L.c2) == mat then
                    best = def.base + L.co
                    alt, eo = nil, nil
                    bestMat = mat
                end
            end
        end
        if best and skipMat ~= nil and bestMat == skipMat then
            best = nil
            out.skips = out.skips + 1
        end
        if best then
            local k = out.n * 3
            out[k + 1], out[k + 2], out[k + 3] = best, alt or false, eo or false
            out.n = out.n + 1
        end
    end
    return out
end

local function WorldedPieces(G, base, x, y, z, skipMat)
    local own, N, S, E, W = G[2][2], G[1][2], G[3][2], G[2][3], G[2][1]
    local bc = BaseCode[base or false]
    if bc == nil then
        BaseNext = BaseNext + 1
        bc = BaseNext
        BaseCode[base or false] = bc
    end
    local key = (((((MatCode[own or false] * 8 + MatCode[N or false]) * 8 + MatCode[S or false]) * 8
        + MatCode[E or false]) * 8 + MatCode[W or false]) * 8 + MatCode[skipMat or false]) * 64 + bc
    local pat = PatMemo[key]
    if pat == nil then
        pat = BuildPattern(own, N, S, E, W, base, skipMat)
        PatMemo[key] = pat
        TYL_C.stats.blendPatterns = (TYL_C.stats.blendPatterns or 0) + 1
    else
        TYL_C.stats.blendPatternHits = (TYL_C.stats.blendPatternHits or 0) + 1
    end
    if pat.skips > 0 then
        TYL_C.stats.blendSelfSkips = (TYL_C.stats.blendSelfSkips or 0) + pat.skips
    end
    local n = pat.n
    for p = 1, n do
        local k = (p - 1) * 3
        local idx, alt = pat[k + 1], pat[k + 2]
        if alt then
            local eo = pat[k + 3]
            if TYL_Hash2D(x * 8 + eo, y, 991 + z * 131 + eo * 7) < 0.5 then
                idx = alt
            end
        end
        PieceOut[p] = AtlasNameFast(idx)
    end
    return n
end

local FLOOR_BLOCK_FAMILY = { [0] = "sand", "dark_grass", "medium_grass", "light_grass", "dirt", "dirtgrass" }
local function NaturalFloorFamily(square, x, y, z)
    local t = square and U.TYL_TerrainAt(square, x, y, z) or nil
    local nm = t and t.name or nil
    if type(nm) ~= "string" or not U.TYL_StartsWith(nm, "blends_natural_01_") then
        return nil
    end
    local idx = TYL_ToNumber(string.sub(nm, 19))
    if not idx then
        return nil
    end
    return FLOOR_BLOCK_FAMILY[TYL_Floor(idx / 16)]
end

DF.PRUN = 8
DF.PTH = { [5] = 0.58, [10] = 0.5, [20] = 0.42 }
DF.PIL = { [5] = 0.64, [10] = 0.58, [20] = 0.52 }
DF.FRANK = { sand = 0, dark_grass = 1, medium_grass = 2, light_grass = 3, dirt = 4, dirtgrass = 5 }
DF.PGRASS = { dark_grass = true, medium_grass = true, light_grass = true }
DF.PD = { { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }
function DF.NatFam(x, y, z)
    local r = DF.Rm(x, y, z)
    local f = r.nf
    if f == nil then
        local sq = TYL_SquareAt(x, y, z)
        f = (sq and NaturalFloorFamily(sq, x, y, z)) or false
        r.nf = f
    end
    return f or nil
end
function DF.PThick(x, y, z, dx, dy, F)
    local n = 0
    while n <= 4 and DF.NatFam(x, y, z) == F do n = n + 1; x = x + dx; y = y + dy end
    return n
end
function DF.PRunOk(x, y, z, dx, dy, F, g)
    local ax, ay = 1, 0
    if dx ~= 0 then ax, ay = 0, 1 end
    local run = 1
    for sgn = 1, -1, -2 do
        for k = 1, DF.PRUN do
            local px, py = x + sgn * ax * k, y + sgn * ay * k
            if DF.NatFam(px, py, z) == F and DF.NatFam(px + dx, py + dy, z) == g then
                run = run + 1
                if run >= DF.PRUN then return true end
            else
                break
            end
        end
    end
    return false
end
function DF.PField(x, y, z, positive)
    local r = DF.Rm(x, y, z)
    if positive then return DF.RmWarpFbm(r, "pfa", x, y, 391 + z, 4, 4, 5, 392 + z) end
    return DF.RmWarpFbm(r, "pfb", x, y, 393 + z, 4, 4, 5, 394 + z)
end
function DF.PTakes(x, y, z, dx, dy, th)
    return DF.PField(x, y, z, dx + dy > 0) > th
end
function DF.PathSafe(x, y, z)
    local ok, f = pcall(DF.PathFam, x, y, z)
    return ok and f or nil
end
function DF.PathFam(x, y, z)
    local F = DF.NatFam(x, y, z)
    if not F then return nil end
    local yk = DF.YKEY or 10
    local th, ti = DF.PTH[yk] or 0.5, DF.PIL[yk] or 0.58
    for k = 1, 4 do
        local dx, dy = DF.PD[k][1], DF.PD[k][2]
        local g = DF.NatFam(x + dx, y + dy, z)
        if g and g ~= F and DF.PRunOk(x, y, z, dx, dy, F, g) then
            local tF = DF.PThick(x, y, z, -dx, -dy, F)
            local tG = DF.PThick(x + dx, y + dy, z, dx, dy, g)
            local stripF = tF <= 3 and DF.NatFam(x - dx * tF, y - dy * tF, z) == g
            local stripG = tG <= 3 and DF.NatFam(x + dx * (tG + 1), y + dy * (tG + 1), z) == F
            if stripF and tF < tG + (stripG and 0 or 9) then
                if DF.PTakes(x, y, z, dx, dy, th) then
                    local thru = (F == "dirt" and DF.PGRASS[g]) and "dirtgrass" or nil
                    if tF == 1 then return thru end
                    if tF == 2 then
                        local ox, oy = x - dx, y - dy
                        local og = DF.NatFam(ox - dx, oy - dy, z)
                        if og and og ~= F and DF.PTakes(ox, oy, z, -dx, -dy, th) and dx + dy > 0 then
                            return thru
                        end
                    end
                    return g
                end
            elseif not stripG and not stripF then
                local v = DF.PField(x, y, z, true)
                if (DF.FRANK[F] or 0) > (DF.FRANK[g] or 0) then v = 1 - v end
                if v > ti then return g end
            end
        end
    end
    return nil
end

local FULL_OFF = { [0] = true, [5] = true, [6] = true, [7] = true }
local function NaturalFullFloorFamily(square, x, y, z)
    local t = square and U.TYL_TerrainAt(square, x, y, z) or nil
    local nm = t and t.name or nil
    if type(nm) ~= "string" or not U.TYL_StartsWith(nm, "blends_natural_01_") then
        return nil
    end
    local idx = TYL_ToNumber(string.sub(nm, 19))
    if not idx or not FULL_OFF[idx % 16] then
        return nil
    end
    return FLOOR_BLOCK_FAMILY[TYL_Floor(idx / 16)]
end

local function FullPick(mat, x, y, z)
    local src = FullList[mat]
    if not src or #src == 0 then
        return nil
    end
    local list = {}
    for i = 1, #src do
        if IsSolidFloorSprite(src[i]) then
            list[#list + 1] = src[i]
        end
    end
    if #list == 0 then
        return nil
    end
    local h = TYL_Hash2D(x, y, 9151 + z * 131)
    return list[TYL_Floor((h * #list) % #list) + 1]
end

local R = 10
local BLOCK = 8
pcall(function()
    local T = SandboxVars and SandboxVars.TYL
    local pp = T and tonumber(T.performancePreset)
    local old = T and tonumber(T.optimizationPreset)
    if pp == 1 or ((pp == nil or pp == 2) and old and old <= 2) then BLOCK = 6 end
end)
local GRID = BLOCK + 2 * R - 2
TYL_C.colB, TYL_C.colR, TYL_C.colG = BLOCK, R, GRID
DF.DEP = R - 1
local RoundedMain
local SQ, BASE, ST, MAT, MAIN0, MAIN1, GROWN = {}, {}, {}, {}, {}, {}, {}
DF.FEAT = {}
for i = 1, GRID + 2 do
    SQ[i], BASE[i], ST[i], MAT[i], MAIN0[i], MAIN1[i], GROWN[i] = {}, {}, {}, {}, {}, {}, {}
    DF.FEAT[i] = {}
end
local G3 = { {}, {}, {} }

local WEIGHTS = {}
local WSUM = 0
for dy = -2, 2 do
    for dx = -2, 2 do
        local ax, ay = math.abs(dx), math.abs(dy)
        local w
        if ax == 0 and ay == 0 then w = 4
        elseif ax + ay == 1 then w = 2
        elseif ax == 1 and ay == 1 then w = 1.5
        elseif ax == 2 and ay == 2 then w = 0.3
        elseif ax == 2 or ay == 2 then
            w = (ax + ay == 2) and 0.6 or 0.5
        end
        WEIGHTS[#WEIGHTS + 1] = { dx = dx, dy = dy, w = w }
        WSUM = WSUM + w
    end
end

local WDX, WDY, WW, WWS, WN = {}, {}, {}, {}, #WEIGHTS
for k = 1, WN do
    local e = WEIGHTS[k]
    WDX[k], WDY[k], WW[k], WWS[k] = e.dx, e.dy, e.w, e.w * DF.SUPPORT_W
end
local VC = {}
for j = 0, GRID + 2 do VC[j] = {} ; for i = 0, GRID + 2 do VC[j][i] = 0 end end
DF.CC = {}
for j = 0, GRID + 2 do DF.CC[j] = {} ; for i = 0, GRID + 2 do DF.CC[j][i] = 0 end end
function DF.BuildVegCount()
    local CC = DF.CC
    for j = 1, GRID do
        local row, prev, st = VC[j], VC[j - 1], ST[j]
        local crow, cprev = CC[j], CC[j - 1]
        local acc, cacc = 0, 0
        for i = 1, GRID do
            local v = st[i]
            if v == 1 then acc = acc + 1 elseif v == 2 or v == 4 then cacc = cacc + 1 end
            row[i] = prev[i] + acc
            crow[i] = cprev[i] + cacc
        end
    end
end
function DF.ClearedNear(i, j, r)
    local i0, i1, j0, j1 = i - r - 1, i + r, j - r - 1, j + r
    if i0 < 0 then i0 = 0 end
    if j0 < 0 then j0 = 0 end
    if i1 > GRID then i1 = GRID end
    if j1 > GRID then j1 = GRID end
    if i1 <= i0 or j1 <= j0 then return false end
    local CC = DF.CC
    return CC[j1][i1] - CC[j0][i1] - CC[j1][i0] + CC[j0][i0] > 0
end
local function VegIn5(i, j)
    local i0, i1, j0, j1 = i - 3, i + 2, j - 3, j + 2
    if i0 < 0 then i0 = 0 end
    if j0 < 0 then j0 = 0 end
    if i1 > GRID then i1 = GRID end
    if j1 > GRID then j1 = GRID end
    return VC[j1][i1] - VC[j0][i1] - VC[j1][i0] + VC[j0][i0]
end

local function Eligible(i, j)
    local b = BASE[j][i]
    return SQ[j][i] ~= nil and ST[j][i] ~= 2 and ST[j][i] ~= 4 and b ~= nil and b ~= "void" and b ~= "water"
end

local FamilyAt
local function ComputeMain(i, j, wx, wy, z)
    if DF.HARD then
        return nil
    end
    if not Eligible(i, j) then
        return nil
    end
    if ST[j][i] == 3 then
        return nil
    end
    if VegIn5(i, j) == 0 then
        return nil
    end
    local d = 0
    local dv = 0
    local k = 0
    for jj = j - 2, j + 2 do
        local row = ST[jj]
        if row then
            local brow = BASE[jj]
            for ii = i - 2, i + 2 do
                k = k + 1
                local st = row[ii]
                if st == 1 then
                    local w = WW[k]
                    d = d + w
                    dv = dv + w
                elseif st == 0 and brow[ii] == "natural" then
                    d = d + WWS[k]
                end
            end
        else
            k = k + 5
        end
    end
    if dv <= 0 then
        return nil
    end
    d = d / WSUM
    local e
    if DF.NAT then
        e = d + DF.FIELD_AMP * FieldAt(wx, wy, z) + DF.Bias(i, j, wx, wy, z)
        local jn = DF.JitterAt(wx, wy, z)
        e = e
        if d < 0.035 + 0.1 * jn then
            return nil
        end
    else
        e = d + DF.FIELD_AMP * FieldAt(wx, wy, z)
    end
    local keep = e >= DF.MAIN_CUT or (ST[j][i] == 1 and not (DF.NAT and DF.worn)
        and (d < DF.BAY_LO or d >= DF.BAY_HI)
        and not (d < DF.BAY_LO and DF.ClearedNear(i, j, 2)))
    if d <= 0 or not keep then
        return nil
    end
    return FamilyAt(i, j, wx, wy, z)
end

FamilyAt = function(i, j, wx, wy, z)
    local base = BASE[j][i]
    local fam = FamilyNoiseAt(wx, wy, z)
    if not CanTransition(base, fam) then
        fam = nil
        for k = 1, #FAM_ORDER do
            if CanTransition(base, FAM_ORDER[k]) then
                fam = FAM_ORDER[k]
                break
            end
        end
    end
    return fam
end

DF.WildV, DF.WildN = {}, 0
function DF.WildAt(x, y, z)
    local k = (x * 16384 + y) * 64 + (z + 32)
    local v = DF.WildV[k]
    if v == nil then
        if DF.WildN >= TYL_C.MEMO_CAP then DF.WildV, DF.WildN = {}, 0 end
        v = DF.Wild(x, y, z)
        DF.WildV[k] = v
        DF.WildN = DF.WildN + 1
    end
    return v
end
function DF.Bias(i, j, wx, wy, z)
    local b = 0
    local wall, wall2, tree, water = false, false, false, false
    DF.worn = false
    if not DF.anyTerrain then
        return b
    end
    for dy = -2, 2 do
        local fr, br = DF.FEAT[j + dy], BASE[j + dy]
        if fr then
            for dx = -2, 2 do
                local f = fr[i + dx]
                if f and f > 0 then
                    if f % 2 == 1 then
                        if dx >= -1 and dx <= 1 and dy >= -1 and dy <= 1 then wall = true else wall2 = true end
                    end
                    if f % 4 >= 2 then tree = true end
                end
                if br[i + dx] == "water" then water = true end
            end
        end
    end
    if wall then b = b + 0.36 elseif wall2 then b = b + 0.14 end
    if tree then b = b + 0.08 end
    if water then b = b + 0.08 end
    if BASE[j][i] == "road" then
        if BASE[j - 1][i] == "road" and BASE[j + 1][i] == "road"
            and BASE[j][i - 1] == "road" and BASE[j][i + 1] == "road" then
            b = b - 0.12
            DF.worn = true
        else
            b = b + 0.06
        end
    end
    return b
end

DF.ABN, DF.WLD, DF.IRS = 4, 2, 2
DF.AMUL = { 0, 0.45, 0.75, 1.0 }
DF.HARD = true
DF.YR = 1.0
DF.YRS = { [5] = 0.6, [10] = 1.0, [20] = 1.0 }
DF.NZ = { [5] = { 1.5, 2.6 }, [10] = { 1.8, 3.0 }, [20] = { 2.0, 3.3 } }
DF.YKEY = 10
DF.N8X = { -1, 0, 1, -1, 1, -1, 0, 1 }
DF.N8Y = { -1, -1, -1, 0, 0, 1, 1, 1 }
function DF.NbOf(DM, i, j)
    local c, li, lj = 0, nil, nil
    for n = 1, 8 do
        local ii, jj = i + DF.N8X[n], j + DF.N8Y[n]
        local row = DM[jj]
        if row and row[ii] then c = c + 1; li, lj = ii, jj end
    end
    return c, li, lj
end
function DF.Lonely(DM, i, j)
    local c, li, lj = DF.NbOf(DM, i, j)
    if c == 0 then return true end
    if c == 1 then
        local c2 = DF.NbOf(DM, li, lj)
        if c2 == 1 then return true end
    end
    return false
end
function DF.IslF(x, y, z, r)
    r = r or DF.Rm(x, y, z)
    local v = r.isl
    if v == nil then
        local d = r.idir
        if d == nil then d = DF.PFbm(x, y, 13, 391 + z); r.idir = d end
        local wx, wy = DF.PWarp(x, y, 381 + z, 4, 6)
        local u, w = wx + wy, wx - wy
        if d < 0.5 then u, w = w, u end
        v = DF.PFbm(u * 1.1, w * 0.18, 2.2, 382 + z)
        r.isl = v
    end
    return v
end
function DF.RoomKey(sq)
    local r = sq and sq:getRoom() or nil
    if r == nil then return nil end
    local ok, id = pcall(function() local d = r:getRoomDef(); return d and d:getID() end)
    if ok and id ~= nil then return tostring(id) end
    return r
end
function DF.SameRoom(x, y, z, ox, oy)
    local k0 = DF.RoomKey(TYL_SquareAt(x, y, z))
    if k0 == nil then return false end
    if DF.RoomKey(TYL_SquareAt(ox, oy, z)) == k0 then return true end
    for k = 1, 4 do
        if DF.RoomKey(TYL_SquareAt(ox + DF.EXA[k][1], oy + DF.EXA[k][2], z)) == k0 then return true end
    end
    return false
end
DF.BPN = {}
function DF.HasBlendPiece(sq)
    local okF, floor = pcall(sq.getFloor, sq)
    if not okF or not floor then return false end
    local n = AT.NamesInto(floor, DF.BPN)
    for i = 1, n do
        if U.TYL_StartsWith(DF.BPN[i], "blends_natural_") then return true end
    end
    return false
end
DF.OSC, DF.OSCN = {}, 0
function DF.OpenFed(ox, oy, z)
    local key = (ox * 16384 + oy) * 64 + (z + 32)
    local v = DF.OSC[key]
    if v ~= nil then return v end
    v = false
    local sg, sx, sy, sz, sgi, sgj = DF.get, DF.GX, DF.GY, DF.GZ, DF.GI, DF.GJ
    local shd, sox, soy, sdv, sdw = DF.hdepth, DF.oX, DF.oY, DF.dVn, DF.dW
    for k = 0, 4 do
        local ax, ay = ox, oy
        if k > 0 then ax, ay = ox + DF.EXA[k][1], oy + DF.EXA[k][2] end
        local sq = TYL_SquareAt(ax, ay, z)
        if sq then
            local b, st = ScanSquare(sq, ax, ay, z)
            local f = 0
            if st ~= nil and st >= 8 then f = (st - st % 8) / 8; st = st % 8 end
            local outdoor = st ~= 3 and f % 32 < 16
            if outdoor then
                if b == "natural" then v = true break end
                if DF.HasBlendPiece(sq) then v = true break end
                DF.get, DF.GX, DF.GY, DF.GZ = DF.GS, ax, ay, z
                local ok, fam = pcall(DF.HardFam, ax, ay, z, b, st)
                if ok and fam ~= nil then v = true break end
            end
        end
    end
    DF.get, DF.GX, DF.GY, DF.GZ, DF.GI, DF.GJ = sg, sx, sy, sz, sgi, sgj
    DF.hdepth, DF.oX, DF.oY, DF.dVn, DF.dW = shd, sox, soy, sdv, sdw
    if DF.OSCN >= 4096 then DF.OSC, DF.OSCN = {}, 0 end
    DF.OSC[key] = v
    DF.OSCN = DF.OSCN + 1
    return v
end
function DF.SmallIsl(r, key, x, y, seed, reach, d)
    local v = r[key]
    if v == nil then
        local wx, wy = DF.PWarp(x, y, seed, 2.2, 3)
        v = DF.PFbm(wx, wy, 1.9, seed + 1)
        r[key] = v
    end
    local t = d / (reach > 0.1 and reach or 0.1)
    if t >= 1 then return -1 end
    return (v - 0.31 - 0.24 * t) * 7 + (1 - t) * 0.9
end
DF.ROOFK, DF.ROOFT = 0.6, 0.06
DF.IFAR = 0.72
DF.RFC, DF.RFCN = {}, 0
function DF.RoomRects(def)
    local out = {}
    local ok = pcall(function()
        local rs = def:getRects()
        for k = 0, rs:size() - 1 do
            local q = rs:get(k)
            out[#out + 1] = { q:getX(), q:getY(), q:getW(), q:getH() }
        end
    end)
    if ok and #out > 0 then return out end
    ok = pcall(function()
        local x0, y0 = def:getX(), def:getY()
        out = { { x0, y0, def:getX2() - x0, def:getY2() - y0 } }
    end)
    return ok and out or nil
end
function DF.RoomFed(x, y, z)
    local sq = TYL_SquareAt(x, y, z)
    local room = sq and sq:getRoom() or nil
    if room == nil then return false end
    local okD, def = pcall(room.getRoomDef, room)
    if not okD or def == nil then return false end
    local okI, id = pcall(def.getID, def)
    local key = (okI and id ~= nil) and (tostring(id) .. ":" .. z) or nil
    if key and DF.RFC[key] ~= nil then return DF.RFC[key] end
    local rects = DF.RoomRects(def)
    if not rects then return false end
    local k0 = DF.RoomKey(sq)
    local fed, complete = false, true
    for n = 1, #rects do
        local q = rects[n]
        for qy = q[2] - 1, q[2] + q[4] do
            for qx = q[1] - 1, q[1] + q[3] do
                local s2 = TYL_SquareAt(qx, qy, z)
                if s2 == nil then
                    if qx >= q[1] and qx < q[1] + q[3] and qy >= q[2] and qy < q[2] + q[4] then complete = false end
                else
                    local _, st = ScanSquare(s2, qx, qy, z)
                    local f = (st ~= nil and st >= 8) and (st - st % 8) / 8 or 0
                    if f % 8 >= 4 then
                        local inside = DF.RoomKey(s2) == k0
                        if (inside or DF.SameRoom(x, y, z, qx, qy)) and DF.OpenFed(qx, qy, z) then fed = true break end
                    end
                end
            end
            if fed then break end
        end
        if fed then break end
    end
    if key and (fed or complete) then
        if DF.RFCN >= 2048 then DF.RFC, DF.RFCN = {}, 0 end
        DF.RFC[key] = fed
        DF.RFCN = DF.RFCN + 1
    end
    return fed
end
DF.IBIG = 2.2
DF.ROOFTY = { [5] = 0.025, [10] = 0.075, [20] = 0.085 }
DF.RDT = { [5] = 0.6, [10] = 0.53, [20] = 0.47 }
DF.ISL = { [5] = 0.48, [10] = 0.4, [20] = 0.33 }
function DF.SetCfg(cfg)
    if not cfg then return end
    DF.YR = DF.YRS[cfg._yrs or 10] or 1.0
    DF.YKEY = DF.ISL[cfg._yrs or 10] and (cfg._yrs or 10) or 10
    DF.SHAPE = cfg._shape or 1
    DF.ORG = DF.SHAPE >= 2
    DF.ABN = cfg.blendAbandonment or 4
    if cfg._yrs == 20 and DF.ABN == 3 then DF.ABN = 2 end
    DF.WLD = cfg.blendWildness or 2
    DF.IRS = cfg.interiorBlendSpread or 2
end
function DF.Clamp01(v)
    if v < 0 then return 0 elseif v > 1 then return 1 end
    return v
end
DF.RmV, DF.RmO, DF.RmN, DF.RM_CAP = {}, {}, 0, 4096
function DF.Rm(x, y, z)
    local k = (x * 16384 + y) * 64 + (z + 32)
    local r = DF.RmV[k]
    if r == nil then
        r = DF.RmO[k] or {}
        if DF.RmN >= DF.RM_CAP then DF.RmO, DF.RmV, DF.RmN = DF.RmV, {}, 0 end
        DF.RmV[k] = r
        DF.RmN = DF.RmN + 1
    end
    return r
end
function DF.Abandon(x, y, z, r)
    local m = DF.AMUL[DF.ABN] or 0
    if m <= 0 then return 0 end
    r = r or DF.Rm(x, y, z)
    local v = r.ab
    if v == nil then v = DF.PFbm(x, y, 75, 201 + z * 13); r.ab = v end
    return m * (0.68 + 0.32 * DF.Clamp01((v - 0.32) * 2.6))
end
function DF.RmWarpFbm(r, f, x, y, ws, wa, wc, cell, seed)
    local v = r[f]
    if v == nil then
        local wx, wy = DF.PWarp(x, y, ws, wa, wc)
        v = DF.PFbm(wx, wy, cell, seed)
        r[f] = v
    end
    return v
end
function DF.Crack(x, y, z, r)
    local v = r and r.crk
    if v == nil then
        local wx, wy = DF.PWarp(x, y, 211 + z, 9, 11)
        local rg = 1 - math.abs(DF.RVN(wx, wy, 13, 212 + z) - 0.5) * 2
        v = DF.Clamp01((rg - 0.86) / 0.14)
        if r then r.crk = v end
    end
    return v
end
DF.KREACH = { dirt = 0.5, sand = 0.5, dirtgrass = 0.7, light_grass = 0.8, medium_grass = 1.0, dark_grass = 1.25 }
DF.FRONT = { dark_grass = "medium_grass", medium_grass = "light_grass", light_grass = "dirtgrass",
    dirtgrass = "dirtgrass", dirt = "dirt", sand = "sand" }
DF.SMUL = { 0, 0.85, 1.0, 1.15 }
DF.N2X, DF.N2Y, DF.N2D = {}, {}, {}
function DF.N2Init()
    if DF.N2N then return end
    local L = {}
    for dy = -2, 2 do
        for dx = -2, 2 do
            if dx ~= 0 or dy ~= 0 then L[#L + 1] = { dx * dx + dy * dy, dy, dx } end
        end
    end
    table.sort(L, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[3] < b[3]
    end)
    for n = 1, #L do DF.N2D[n], DF.N2Y[n], DF.N2X[n] = L[n][1], L[n][2], L[n][3] end
    DF.N2N = #L
    local Q = {}
    for dy = -4, 4 do
        for dx = -4, 4 do
            local dd = dx * dx + dy * dy
            if dd > 0 and dd <= 17 then Q[#Q + 1] = { dd, dy, dx } end
        end
    end
    table.sort(Q, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[3] < b[3]
    end)
    DF.N4X, DF.N4Y, DF.N4D = {}, {}, {}
    for n = 1, #Q do DF.N4D[n], DF.N4Y[n], DF.N4X[n] = Q[n][1], Q[n][2], Q[n][3] end
    DF.N4N = #Q
end
DF.GI, DF.GJ, DF.GX, DF.GY, DF.GZ = 0, 0, 0, 0, 0
function DF.GW(dx, dy)
    local j, i = DF.GJ + dy, DF.GI + dx
    local br, sr, fr = BASE[j], ST[j], DF.FEAT[j]
    return br and br[i], sr and sr[i], fr and fr[i] or 0
end
function DF.GS(dx, dy)
    local x, y, z = DF.GX + dx, DF.GY + dy, DF.GZ
    local sq = TYL_SquareAt(x, y, z)
    if not sq then return nil, nil, 0 end
    local b, s = ScanSquare(sq, x, y, z)
    if s ~= nil and s >= 8 then return b, s % 8, (s - s % 8) / 8 end
    return b, s, 0
end
function DF.EdgeFam(x, y, z, r)
    local f = r.ef
    if f == nil then
        f = false
        local get = DF.get
        for n = 1, DF.N4N do
            local dx, dy = DF.N4X[n], DF.N4Y[n]
            local b, st = get(dx, dy)
            if b == "natural" and st ~= 3 then
                local sq = TYL_SquareAt(x + dx, y + dy, z)
                f = (sq and NaturalFloorFamily(sq, x + dx, y + dy, z)) or "light_grass"
                break
            end
        end
        r.ef = f
    end
    return f or nil
end
function DF.HardFam(x, y, z, base, st)
    DF.hdepth = -1
    if st == 2 or st == 4 or base == nil or base == "void" or base == "water" then
        return nil
    end
    local room = st == 3
    if not room then
        local _, _, f0 = DF.get(0, 0)
        room = f0 ~= nil and f0 % 32 >= 16
    end
    if base == "natural" and not room then
        return nil
    end
    local up = z > 0 and not room
    local hard = (base == "road" or base == "concrete") and not up
    local roof = up
    if not room and not hard and not roof then
        return nil
    end
    if (room or roof) and DF.IRS <= 0 then
        return nil
    end
    local S = DF.SMUL[DF.ABN] or 0
    if S <= 0 then
        return nil
    end
    DF.N2Init()
    local get = DF.get
    local dN, dT, dO, dG = 99, 99, 99, 99
    DF.oX, DF.oY = 0, 0
    DF.dVn, DF.dW = 99, 99
    local oN, oS, oW, oE = false, false, false, false
    local worn = base == "road"
    for n = 1, DF.N2N do
        local dx, dy, dd = DF.N2X[n], DF.N2Y[n], DF.N2D[n]
        local b, s, f = get(dx, dy)
        if b == "natural" and s ~= 3 and dd < dN then dN = dd end
        if s == 1 and dd < dG then dG = dd end
        if f and f > 0 then
            if f % 4 >= 2 and dd < dT then dT = dd end
            if f % 8 >= 4 and dd < dO then dO = dd; DF.oX, DF.oY = dx, dy end
            if f % 16 >= 8 and dd < DF.dVn then DF.dVn = dd end
            if f % 2 == 1 and dd < DF.dW then DF.dW = dd end
        end
        if dd == 1 then
            if b ~= "road" then worn = false end
            if b ~= "concrete" then
                if dy < 0 then oN = true elseif dy > 0 then oS = true elseif dx < 0 then oW = true else oE = true end
            end
        end
    end
    if dN >= 99 and hard and not room then
        for n = DF.N2N + 1, DF.N4N do
            local b, s = get(DF.N4X[n], DF.N4Y[n])
            if b == "natural" and s ~= 3 then dN = DF.N4D[n]; break end
        end
    end
    if (room and dO >= 99) or (roof and DF.dVn >= 99) then
        for n = DF.N2N + 1, DF.N4N do
            local _, _, f = get(DF.N4X[n], DF.N4Y[n])
            if f and f > 0 then
                if room and dO >= 99 and f % 8 >= 4 then dO = DF.N4D[n]; DF.oX, DF.oY = DF.N4X[n], DF.N4Y[n]; break end
                if roof and DF.dVn >= 99 and f % 16 >= 8 then DF.dVn = DF.N4D[n]; break end
            end
        end
    end
    local r = DF.Rm(x, y, z)
    local v = r.ab
    if v == nil then v = DF.PFbm(x, y, 75, 201 + z * 13); r.ab = v end
    local A = S * (0.68 + 0.32 * DF.Clamp01((v - 0.32) * 2.6))
    local Y = DF.YR or 1
    local lobes = DF.RmWarpFbm(r, "lobes", x, y, 221 + z, 12, 16, 15, 222 + z)
    local og = 0
    local sh = DF.SHAPE or 1
    if sh == 1 then
        local t = DF.RmWarpFbm(r, "tg", x, y, 361 + z, 5, 4, 5, 362 + z)
        og = 2.0 * DF.Clamp01((t - 0.56) * 4) - 0.3
    elseif sh == 2 or sh == 6 then
        local a = DF.RmWarpFbm(r, "og1", x, y, 251 + z, 7, 6, 7, 252 + z)
        local b = DF.RmWarpFbm(r, "og2", x, y, 261 + z, 4, 3, 4, 262 + z)
        og = (a - 0.5) * 3.6 + (b - 0.5) * 1.8
        if sh == 6 then og = 0.35 * og + 1.4 end
    elseif sh == 3 then
        local c = DF.Crack(x, y, z, r)
        local w = DF.RmWarpFbm(r, "og3", x, y, 271 + z, 6, 5, 5, 272 + z)
        og = 2.6 * c + 0.9 * DF.Clamp01((w - 0.62) * 4) - 0.9
    elseif sh == 4 then
        og = -0.7
        if dT < 99 then
            local rd = DF.RmWarpFbm(r, "og4", x, y, 281 + z, 3, 3, 3, 282 + z)
            og = 3.0 * math.exp(-dT / 6) * (0.55 + 0.9 * rd) - 0.5
        end
    elseif sh == 5 then
        local dir = r.odir
        if dir == nil then dir = DF.PFbm(x, y, 60, 291 + z); r.odir = dir end
        local u, v = x, y
        if dir < 0.5 then u, v = y, x end
        local st = r.ostr
        if st == nil then st = DF.RVN(u * 0.3, v * 1.6, 4, 292 + z); r.ostr = st end
        og = (st - 0.5) * 4.2
    end
    if hard and not room then
        if dN >= 99 then
            return nil
        end
        local fam = DF.EdgeFam(x, y, z, r)
        if not fam then return nil end
        local tng = r.tng
        if tng == nil then tng = DF.RVN(x, y, 6, 226 + z); r.tng = tng end
        local T = dT < 99 and math.exp(-dT / 4.5) or 0
        local nz = r.nz
        if nz == nil then
            local f = DF.RmWarpFbm(r, "nzf", x, y, 371 + z, 4, 3, 4, 372 + z)
            nz = DF.Clamp01((0.62 * lobes + 0.38 * f - 0.28) * 2.2); r.nz = nz
        end
        local NZ = DF.NZ[DF.YKEY or 10] or DF.NZ[10]
        if sh == 1 then og = 0 end
        local reach = (NZ[1] + NZ[2] * nz + 0.3 * (DF.WLD or 1) * tng + 0.6 * og) * A * (DF.KREACH[fam] or 1)
            + 0.9 * T * Y
        if sh == 4 then reach = reach + 1.35 * T * Y end
        if base == "road" then
            reach = reach - 0.25
            if worn then reach = reach - 1.4 end
        elseif (oN and oS) or (oW and oE) then
            reach = reach + 0.3
        end
        local d = math.sqrt(dN)
        if sh == 1 then
            local th = DF.ISL[DF.YKEY or 10] or DF.ISL[10]
            local fo = 0.3 * d * (base == "road" and 1.7 or 1) - 0.6 * T
            local dep = (DF.IslF(x, y, z, r) - th) * 9 - fo
            if dep > 0 then
                local c = 0
                for n = 1, 8 do
                    local nx, ny = x + DF.N8X[n], y + DF.N8Y[n]
                    if (DF.IslF(nx, ny, z) - th) * 9 - fo > 0 then c = c + 1; if c >= 3 then break end end
                end
                if c < 3 then dep = 0 end
            end
            DF.hdepth = dep
            if dep <= 0 then return nil end
            if CanTransition(base, fam) then return fam end
            return nil
        end
        if base == "road" and d > 1 then
            d = d + 2.0 * (d - 1)
        end
        DF.hdepth = reach - d
        if d > reach then return nil end
        if CanTransition(base, fam) then return fam end
        return nil
    elseif room then
        local near = dO < 99 and DF.OpenFed(x + DF.oX, y + DF.oY, z) and DF.SameRoom(x, y, z, x + DF.oX, y + DF.oY)
        local hd
        if near then
            local lump = DF.RmWarpFbm(r, "ilump", x, y, 301 + z, 5, 6, 6, 302 + z)
            local reach = (4.2 + 2.4 * lump + 0.6 * og) * Y * A
            if z > 0 then reach = reach * 0.8 end
            if reach > 6 then reach = 6 end
            local d = math.sqrt(dO)
            hd = DF.SmallIsl(r, "iisl", x, y, 311 + z, reach, d) + DF.IBIG * (1 - d / reach)
        else
            if not DF.RoomFed(x, y, z) then return nil end
            hd = DF.SmallIsl(r, "iisl", x, y, 311 + z, 1, DF.IFAR) + DF.IBIG * (1 - DF.IFAR)
            if z > 0 then hd = hd - 0.4 end
        end
        DF.hdepth = hd
        if hd <= 0 then return nil end
        local mx = DF.RmWarpFbm(r, "imix", x, y, 305 + z, 4, 3, 4, 306 + z)
        local gq = (z > 0) and 0.08 or 0
        local fam = "dirt"
        if hd >= 0.8 and mx > 0.44 + gq then fam = "dirtgrass" end
        if hd >= 1.3 and mx > 0.56 + gq and Y >= 1 then fam = "light_grass" end
        if not CanTransition(base, fam) then fam = "dirt" end
        if CanTransition(base, fam) then return fam end
        return nil
    end
    local lump = DF.RmWarpFbm(r, "rlump", x, y, 323 + z, 6, 8, 8, 324 + z)
    local src = DF.dVn < dG and DF.dVn or dG
    if src < 99 then
        local reach = (1.4 + 2.4 * lump + 0.5 * og) * Y * A * DF.ROOFK
        local hd = DF.SmallIsl(r, "risl", x, y, 331 + z, reach, math.sqrt(src))
        if hd > 0 then
            DF.hdepth = hd
            local fam = (hd >= 1.4 and Y >= 1) and "light_grass" or (hd >= 0.6 and "dirtgrass" or "dirt")
            if not CanTransition(base, fam) then fam = "dirt" end
            if CanTransition(base, fam) then return fam end
        end
    end
    local rd = DF.RmWarpFbm(r, "rdirt", x, y, 327 + z, 3, 2.5, 2, 328 + z)
    local th = DF.RDT[DF.YKEY or 10] or DF.RDT[10]
    local dep = (rd - th - (DF.ROOFTY[DF.YKEY or 10] or DF.ROOFT)) * 8 + (DF.dW <= 1 and 0.25 or 0) * A
    DF.hdepth = dep
    if dep <= 0 then return nil end
    if CanTransition(base, "dirt") then return "dirt" end
    return nil
end
function DF.ReclaimMain(i, j, x, y, z)
    if SQ[j][i] == nil then
        return nil
    end
    DF.get, DF.GI, DF.GJ = DF.GW, i, j
    return DF.HardFam(x, y, z, BASE[j][i], ST[j][i])
end
function DF.HardAt(square, x, y, z)
    if not Ready or not square then return nil, -1 end
    local b, s = ScanSquare(square, x, y, z)
    if s ~= nil and s >= 8 then s = s % 8 end
    DF.get, DF.GX, DF.GY, DF.GZ = DF.GS, x, y, z
    local f = DF.HardFam(x, y, z, b, s)
    return f, DF.hdepth
end

DF.LADDER = { "dark_grass", "medium_grass", "light_grass", "dirtgrass" }
DF.LADDER_I = { dark_grass = 1, medium_grass = 2, light_grass = 3 }
DF.DDX, DF.DDY, DF.DDD = {}, {}, {}
do
    local L = {}
    for dy = -3, 3 do
        for dx = -3, 3 do
            local dd = dx * dx + dy * dy
            if dd <= 10 then L[#L + 1] = { dd, dy, dx } end
        end
    end
    table.sort(L, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[3] < b[3]
    end)
    for n = 1, #L do DF.DDD[n], DF.DDY[n], DF.DDX[n] = L[n][1], L[n][2], L[n][3] end
end
DF.hasW, DF.hasT, DF.hasH = true, true, true

function DF.DepthFamily(m, i, j, x, y, z, src)
    local li = DF.LADDER_I[m]
    if not li or not DF.NAT or DF.HARD then
        return m
    end
    local dW, dT, dH = 99, 99, 99
    local needW, needT, needH = DF.hasW, DF.hasT, DF.hasH
    if needW or needT or needH then
        local FEAT, M = DF.FEAT, (src or MAIN1)
        local DDX, DDY, DDD = DF.DDX, DF.DDY, DF.DDD
        for n = 1, #DDD do
            local jj, ii = j + DDY[n], i + DDX[n]
            if needW or needT then
                local fr = FEAT[jj]
                local f = fr and fr[ii]
                if f and f > 0 then
                    if needW and f % 2 == 1 then dW = DDD[n]; needW = false end
                    if needT and f % 4 >= 2 then dT = DDD[n]; needT = false end
                end
            end
            if needH then
                local br = BASE[jj]
                local b = br and br[ii]
                if b and b ~= "natural" and b ~= "void" and b ~= "water" then
                    local mr = M[jj]
                    if not (mr and mr[ii]) then dH = DDD[n]; needH = false end
                end
            end
            if not (needW or needT or needH) then break end
        end
    end
    local base, fam = BASE[j][i], m
    local shade = false
    if dW < 99 then
        local bw = 0.6 + 2.6 * DF.RVN(x, y, 7, 91 + z)
        shade = dW <= bw * bw
    end
    if not shade and dT < 99 then
        local tb = 1.4 + 1.8 * DF.RVN(x, y, 4, 92 + z)
        shade = dT <= tb * tb
    end
    if shade then
        fam = "dark_grass"
    elseif dH < 99 then
        local sw = 0.4 + 2.6 * DF.RVN(x, y, 9, 31 + z)
        if dH <= sw * sw then
            local q = DF.RVN(x, y, 4.5, 83 + z)
            if q > 0.78 and DF.Abandon(x, y, z) > 0.8 then fam = "dirt"
            elseif q > 0.6 then fam = "dirtgrass" else fam = "light_grass" end
        end
    end
    if fam ~= m and CanTransition(base, fam) then
        return fam
    end
    return m
end

function DF.R1(i, j)
    if MAIN1[j][i] ~= nil then
        return true
    end
    if DF.HARD and BASE[j][i] == "natural" and ST[j][i] ~= 3 then
        return true
    end
    local SH = DF.SH
    if SH and j >= DF.SH0 and j <= DF.SH1 and i >= DF.SH0 and i <= DF.SH1 then
        return SH[j][i] == true
    end
    return false
end
local function OrthCount(i, j)
    local n = 0
    if DF.R1(i, j - 1) then n = n + 1 end
    if DF.R1(i, j + 1) then n = n + 1 end
    if DF.R1(i - 1, j) then n = n + 1 end
    if DF.R1(i + 1, j) then n = n + 1 end
    return n
end

local function Orth0(i, j)
    local n = 0
    if MAIN0[j - 1][i] then n = n + 1 end
    if MAIN0[j + 1][i] then n = n + 1 end
    if MAIN0[j][i - 1] then n = n + 1 end
    if MAIN0[j][i + 1] then n = n + 1 end
    return n
end

local function IsIslandSeed(i, j)
    if MAIN0[j][i] == nil then
        return false
    end
    if DF.ClearedNear(i, j, 4) then
        return false
    end
    local c = Orth0(i, j)
    if c == 0 then
        return true
    end
    if c ~= 1 then
        return false
    end
    local ni, nj = i, j
    if MAIN0[j - 1][i] then nj = j - 1 elseif MAIN0[j + 1][i] then nj = j + 1
    elseif MAIN0[j][i - 1] then ni = i - 1 else ni = i + 1 end
    return Orth0(ni, nj) == 1
end

local function Spreadable(i, j)
    local st = ST[j][i]
    if DF.HARD and BASE[j][i] == "natural" then
        return false
    end
    return (st == 0 or st == 1) and Eligible(i, j)
end

DF.DIRS = { { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }
function DF.GrowFrom(sx, sy, dx, dy, z)
    if not DF.NAT then return true end
    local best = TYL_Floor(DF.H(sx * 7, sy * 7, 4409 + z) * 4) + 1
    if best > 4 then best = 4 end
    local d = DF.DIRS[best]
    if d[1] == dx and d[2] == dy then
        return true
    end
    return DF.H(sx * 5 + dx * 11, sy * 5 + dy * 11, 4421 + z) < 0.4
end

local function ContinuityMain(i, j, wx, wy, z)
    local m = MAIN0[j][i]
    if DF.HARD then
        return m, false
    end
    if m ~= nil then
        return m, IsIslandSeed(i, j)
    end
    if not Spreadable(i, j) then
        return nil, false
    end
    local N, S = MAIN0[j - 1][i] ~= nil, MAIN0[j + 1][i] ~= nil
    local Wn, E = MAIN0[j][i - 1] ~= nil, MAIN0[j][i + 1] ~= nil
    local c = (N and 1 or 0) + (S and 1 or 0) + (Wn and 1 or 0) + (E and 1 or 0)
    if c >= 3 or (N and S) or (Wn and E) then
        return FamilyAt(i, j, wx, wy, z), false
    end
    if (N and IsIslandSeed(i, j - 1) and DF.GrowFrom(wx, wy - 1, 0, 1, z))
        or (S and IsIslandSeed(i, j + 1) and DF.GrowFrom(wx, wy + 1, 0, -1, z))
        or (Wn and IsIslandSeed(i - 1, j) and DF.GrowFrom(wx - 1, wy, 1, 0, z))
        or (E and IsIslandSeed(i + 1, j) and DF.GrowFrom(wx + 1, wy, -1, 0, z)) then
        return FamilyAt(i, j, wx, wy, z), true
    end
    return nil, false
end

function DF.DrawsOver(a, b)
    if b == nil then return true end
    local def = DEFS[a]
    return def ~= nil and a ~= b and not Excluded(def, b)
end
function DF.CornerSafe(i, j)
    for jj = j - 1, j + 1 do
        local sr, br = ST[jj], BASE[jj]
        for ii = i - 1, i + 1 do
            local b = br[ii]
            if sr[ii] == 3 or SQ[jj][ii] == nil or b == nil or b == "void" or b == "water" then
                return false
            end
        end
    end
    return true
end
function DF.FloorShows(i, j, x, y, z)
    if BASE[j][i] ~= "natural" then return false end
    local sq = SQ[j][i]
    if sq == true then sq = TYL_SquareAt(x, y, z) end
    if not sq then return false end
    return NaturalFullFloorFamily(sq, x, y, z) or false
end

local function CM(ii, jj)
    return (DF.SMAT or DF.DM)[jj][ii] or nil
end
function DF.CornerDir(i, j)
    local m = CM(i, j)
    if m == nil then return nil end
    local n, e, so, w = CM(i, j - 1) == m, CM(i + 1, j) == m, CM(i, j + 1) == m, CM(i - 1, j) == m
    if (n == so) or (w == e) then return nil end
    local dj = n and 1 or -1
    local di = w and 1 or -1
    if CM(i + di, j + dj) == m or CM(i - di, j - dj) ~= m then return nil end
    if CM(i + di, j - dj) == m or CM(i - di, j + dj) == m then return nil end
    if not DF.DrawsOver(m, CM(i + di, j)) or not DF.DrawsOver(m, CM(i, j + dj)) then return nil end
    return di, dj
end
function DF.CornerFix(i, j)
    local m = MAT[j][i]
    if m == nil then return nil end
    local di, dj = DF.CornerDir(i, j)
    if di == nil or not DF.CornerSafe(i, j) then return m end
    local x, y = DF.OX + i, DF.OY + j
    local h = TYL_Hash2D(x, y, 4447)
    if DF.CornerDir(i - di, j) ~= nil and TYL_Hash2D(x - di, y, 4447) >= h then return m end
    if DF.CornerDir(i, j - dj) ~= nil and TYL_Hash2D(x, y - dj, 4447) >= h then return m end
    local A, B = CM(i + di, j), CM(i, j + dj)
    local base = BASE[j][i]
    local v = A
    if v == nil or not CanTransition(base, v) then
        v = (B ~= nil and CanTransition(base, B)) and B or nil
    end
    if v ~= nil then
        v = DF.DepthFamily(v, i, j, x, y, DF.OZ)
    end
    return v
end

RoundedMain = function(i, j, x, y)
    local m = MAIN1[j][i]
    if m == nil then
        return nil
    end
    if GROWN[j][i] then
        return m
    end
    local R1 = DF.R1
    local N, S = R1(i, j - 1), R1(i, j + 1)
    local Wn, E = R1(i - 1, j), R1(i + 1, j)
    local c = (N and 1 or 0) + (S and 1 or 0) + (Wn and 1 or 0) + (E and 1 or 0)
    if c == 2 and N ~= S then
        local dj = N and -1 or 1
        local di = Wn and -1 or 1
        if R1(i + di, j + dj) then
            local dc = OrthCount(i + di, j + dj)
            if dc >= 3 or (R1(i + 2 * di, j + dj) and R1(i + di, j + 2 * dj)
                and R1(i + 2 * di, j + 2 * dj)) then
                return nil
            end
            if dc == 2 and TYL_Hash2D(x, y, 4441) < TYL_Hash2D(x + di, y + dj, 4441) then
                return nil
            end
        end
    elseif c == 1 then
        local ni, nj = i, j
        if N then nj = j - 1 elseif S then nj = j + 1 elseif Wn then ni = i - 1 else ni = i + 1 end
        if OrthCount(ni, nj) >= 2 then
            return nil
        end
    elseif c == 3 and DF.NAT then
        local di, dj = 0, 0
        if not N then dj = -1 elseif not S then dj = 1 elseif not Wn then di = -1 else di = 1 end
        local pi, pj = dj ~= 0 and 1 or 0, di ~= 0 and 1 or 0
        if R1(i + pi, j + pj) and R1(i - pi, j - pj)
            and not R1(i + pi + di, j + pj + dj) and not R1(i - pi + di, j - pj + dj)
            and R1(i - di + pi, j - dj + pj) and R1(i - di - pi, j - dj - pj)
            and DF.H(x * 3 + di * 7, y * 5 + dj * 7, 7717) < 0.45 then
            return nil
        end
    end
    return m
end

function DF.TopoSetBlk(bk, sig)
    local blk = TYL_C.topoBlk
    if blk[bk] == nil then
        if TYL_C.topoBlkN >= TYL_C.TOPO_BLK_CAP then
            TYL_C.topoBlk0 = blk
            blk = {}
            TYL_C.topoBlk = blk
            TYL_C.topoBlkN = 0
            TYL_C.stats.blendCacheRot = (TYL_C.stats.blendCacheRot or 0) + 1
        end
        TYL_C.topoBlkN = TYL_C.topoBlkN + 1
    end
    blk[bk] = sig
end
local function TopoGet(bk, key)
    local v = TYL_C.topoBlk[bk]
    if v == nil then
        v = TYL_C.topoBlk0[bk]
        if v == nil then
            return nil
        end
        TYL_C.topoBlk0[bk] = nil
        DF.TopoSetBlk(bk, v)
    end
    if TYL_C.topoBad[key] then
        return nil
    end
    return v
end

function DF.RimOk(i, j)
    local b = BASE[j][i]
    return SQ[j][i] ~= nil and b ~= nil and b ~= "void" and b ~= "water"
end
function DF.RimPick(pn, x, y)
    local cov, nc = DF.RIMC or {}, 0
    DF.RIMC = cov
    for p = 1, pn do
        local nm = PieceOut[p]
        local idx = TYL_ToNumber(string.match(nm, "_(%d+)$"))
        local o = idx and idx % 16 or 0
        if o >= 1 and o <= 4 then
            nc = nc + 1
            cov[nc] = nm
        end
    end
    local pick
    if nc > 0 then
        pick = cov[TYL_Floor(TYL_Hash2D(x, y, 4451) * nc) % nc + 1]
    else
        pick = PieceOut[TYL_Floor(TYL_Hash2D(x, y, 4453) * pn) % pn + 1]
    end
    PieceOut[1] = pick
    return 1
end

DF.PID, DF.PIDN = {}, 0
function DF.PlanCode(first, pn)
    if pn > 3 or DF.PIDN >= 4000 then
        return nil
    end
    local PID = DF.PID
    local acc = 0
    if first ~= nil then
        acc = PID[first]
        if acc == nil then
            DF.PIDN = DF.PIDN + 1
            acc = DF.PIDN
            PID[first] = acc
        end
    end
    for p = 1, pn do
        local nm = PieceOut[p]
        local id = PID[nm]
        if id == nil then
            DF.PIDN = DF.PIDN + 1
            id = DF.PIDN
            PID[nm] = id
        end
        acc = acc * 4096 + id
    end
    return acc * 8 + pn
end
function DF.PlanStr(first, pn)
    if first then
        if pn > 0 then
            return first .. "|" .. table.concat(PieceOut, "|", 1, pn)
        end
        return first
    end
    if pn > 0 then
        return table.concat(PieceOut, "|", 1, pn)
    end
    return ""
end

local function PlanFor(i, j, x, y, z)
    local stc = ST[j][i]
    local cleared = (stc == 2 or stc == 4)
    if not Eligible(i, j) and not (cleared and DF.RimOk(i, j)) then
        return nil, 0
    end
    for oy = -1, 1 do
        for ox = -1, 1 do
            G3[oy + 2][ox + 2] = MAT[j + oy][i + ox]
        end
    end
    if DF.HARD and BASE[j][i] ~= "natural" and (G3[1][2] or G3[3][2] or G3[2][1] or G3[2][3]) then
        local ni = { { 1, 2, 0, -1 }, { 3, 2, 0, 1 }, { 2, 1, -1, 0 }, { 2, 3, 1, 0 } }
        for k = 1, 4 do
            local e = ni[k]
            if G3[e[1]][e[2]] == nil then
                local jj, ii = j + e[4], i + e[3]
                if BASE[jj][ii] == "natural" and ST[jj][ii] ~= 3 then
                    local sq = SQ[jj][ii]
                    if sq == true then sq = TYL_SquareAt(x + e[3], y + e[4], z) end
                    G3[e[1]][e[2]] = sq and NaturalFloorFamily(sq, x + e[3], y + e[4], z) or nil
                end
            end
        end
    end
    local base = BASE[j][i]
    if DF.HARD and base == "natural" and not cleared then
        local any = false
        for oy = -1, 1 do
            for ox = -1, 1 do
                if BASE[j + oy][i + ox] ~= "natural" then
                    G3[oy + 2][ox + 2] = nil
                elseif G3[oy + 2][ox + 2] ~= nil then
                    any = true
                end
            end
        end
        if not any then return nil, 0 end
    end
    local own = G3[2][2]
    local first = nil
    local floorFam = nil
    if base == "natural" then
        floorFam = NaturalFullFloorFamily(SQ[j][i], x, y, z)
    end
    if own ~= nil and (base ~= "natural" or NaturalFloorFamily(SQ[j][i], x, y, z) ~= own) then
        first = FullPick(own, x, y, z)
    end
    local pn = WorldedPieces(G3, base, x, y, z, (first == nil) and floorFam or nil)
    if cleared and pn > 1 then
        pn = DF.RimPick(pn, x, y)
    end
    return first, pn
end

local M0Memo = {}
function DF.ResetMainMemo()
    M0Memo = {}
end

function DF.HaloUnloaded(bx, by)
    local x0, x1 = bx - R + 1, bx + BLOCK + R - 2
    local y0, y1 = by - R + 1, by + BLOCK + R - 2
    local xm, ym = bx + TYL_Floor(BLOCK / 2), by + TYL_Floor(BLOCK / 2)
    return TYL_SquareAt(x0, y0, 0) == nil or TYL_SquareAt(xm, y0, 0) == nil
        or TYL_SquareAt(x1, y0, 0) == nil or TYL_SquareAt(x0, ym, 0) == nil
        or TYL_SquareAt(x1, ym, 0) == nil or TYL_SquareAt(x0, y1, 0) == nil
        or TYL_SquareAt(xm, y1, 0) == nil or TYL_SquareAt(x1, y1, 0) == nil
end

DF.CO = (coroutine ~= nil and coroutine.create ~= nil and coroutine.yield ~= nil) and TYL_TEST_NO_CO ~= true
DF.inWorker, DF.deadline, DF.resumed = false, 0, false
DF.W = nil
DF.PX, DF.PY, DF.PZ = nil, nil, nil
function DF.Check()
    if DF.inWorker and U.TYL_NowMs() > DF.deadline then
        coroutine.yield(true)
        DF.resumed = true
    end
end

function DF.FinPass(o0, o1, ox, oy, cz, BASE, ST, MAT, DM)
    local FIN = DF.FINBUF or {}
    DF.FINBUF = FIN
    for j = o0 - 1, o1 + 1 do
        local r = FIN[j] or {}
        FIN[j] = r
        for i = o0 - 1, o1 + 1 do
            local v = DF.CornerFix(i, j)
            if v ~= nil and DF.HARD and BASE[j][i] ~= "natural" and DF.Lonely(DM, i, j) then v = nil end
            r[i] = (v == nil) and false or v
        end
    end
    for j = o0 - 1, o1 + 1 do
        local r, mr = FIN[j], MAT[j]
        for i = o0 - 1, o1 + 1 do
            if DF.HARD and BASE[j][i] == "natural" and ST[j][i] ~= 2 and ST[j][i] ~= 4 then
                mr[i] = DF.PathSafe(ox + i, oy + j, cz)
            else
                mr[i] = r[i] or nil
            end
        end
    end
end
local function RebuildWindow(bx, by, cz)
    if not Ready then
        return
    end
    if DF.OSCN > 0 then DF.OSC, DF.OSCN = {}, 0 end
    if cz < TYL_DATA.MIN_Z or cz > TYL_DATA.MAX_Z then
        return
    end
    if DF.on and DF.HaloUnloaded(bx, by) then
        local k = KEY(bx, by, cz)
        if not DF.map[k] then
            if DF.n >= DF.cap then
                DF.map, DF.n = {}, 0
            end
            DF.map[k] = true
            DF.n = DF.n + 1
        end
        TYL_C.stats.blendDeferredEdge = (TYL_C.stats.blendDeferredEdge or 0) + 1
        return
    end

    local mc, mbc = TYL_C.matCache, TYL_C.matBaseCache
    local anyTerrain = false
    local bsT, bsB, bsS = TYL_C.bsTick, TYL_C.bsBase, TYL_C.bsState
    local zoff = cz + 32
    local o0, o1 = R, R + BLOCK - 1
    local ox, oy = bx - R, by - R
    DF.OX, DF.OY, DF.OZ = ox, oy, cz
    local ids = TYL_C.matIds
    local cs = TYL_C.colSig
    local oyk = oy + 64
    local wsig = (DF.ABN or 0) * 7 + (DF.WLD or 0) * 3 + (DF.IRS or 0) + TYL_Floor((DF.YR or 1) * 100) * 101 + (DF.SHAPE or 1) * 977
    for i = 1, GRID do
        local x = ox + i
        local ck = (x * 16384 + oyk) * 64 + zoff
        local h = cs[ck]
        if h == nil then
            h = 0
            for j = 1, GRID do
                local y = oy + j
                local k = (x * 16384 + y) * 64 + zoff
                local b, s = mbc[k], mc[k]
                if s == nil then
                    local t = bsT[k]
                    if t ~= nil and BTick - t <= DF.PS_TTL then
                        b, s = bsB[k], bsS[k]
                    end
                    if s == nil then
                        local sq = TYL_SquareAt(x, y, cz)
                        if sq then
                            b, s = ScanSquare(sq, x, y, cz)
                        else
                            b = nil
                        end
                    end
                end
                local bid = 0
                if b ~= nil then
                    bid = ids[b]
                    if bid == nil then
                        TYL_C.matIdNext = TYL_C.matIdNext + 1
                        bid = TYL_C.matIdNext
                        ids[b] = bid
                    end
                end
                h = (h * 131 + ((s or 4) + 1) * 17 + bid) % 2147483647
            end
            cs[ck] = h
            TYL_C.colSigN = TYL_C.colSigN + 1
        end
        wsig = (wsig * 1000003 + h) % 2147483647
    end
    local bkey = KEY(bx, by, cz)
    do
        local dirty = false
        for j = o0, o1 do
            for i = o0, o1 do
                local x, y = ox + i, oy + j
                if TYL_SquareAt(x, y, cz) and TopoGet(bkey, KEY(x, y, cz)) ~= wsig then
                    dirty = true
                    break
                end
            end
            if dirty then break end
        end
        if not dirty then
            TYL_C.stats.blendSkipped = (TYL_C.stats.blendSkipped or 0) + BLOCK * BLOCK
            return
        end
    end
    local hasW, hasT, hasH = false, false, false
    for j = 1, GRID do
        local y = oy + j
        local sqr, bsr, str = SQ[j], BASE[j], ST[j]
        local matr, m0r, m1r, gr = MAT[j], MAIN0[j], MAIN1[j], GROWN[j]
        local ftr = DF.FEAT[j]
        local jin = j >= o0 and j <= o1
        for i = 1, GRID do
            local x = ox + i
            matr[i] = nil
            m0r[i] = nil
            m1r[i] = nil
            gr[i] = nil
            local centre = jin and i >= o0 and i <= o1
            local k = (x * 16384 + y) * 64 + zoff
            local b, s = mbc[k], mc[k]
            if s == nil then
                local t = bsT[k]
                if t ~= nil and BTick - t <= DF.PS_TTL then
                    b, s = bsB[k], bsS[k]
                end
            end
            if s ~= nil and not centre then
                sqr[i] = true
            else
                local sq = TYL_SquareAt(x, y, cz)
                sqr[i] = sq
                if sq and s == nil then
                    b, s = ScanSquare(sq, x, y, cz)
                elseif not sq then
                    b, s = nil, nil
                end
            end
            bsr[i] = b
            local bid = 0
            if b ~= nil then
                if b == "water" or b == "road" then anyTerrain = true end
                if b ~= "natural" and b ~= "void" and b ~= "water" then hasH = true end
                bid = ids[b]
                if bid == nil then
                    TYL_C.matIdNext = TYL_C.matIdNext + 1
                    bid = TYL_C.matIdNext
                    ids[b] = bid
                end
            end
            if s ~= nil and s >= 8 then
                anyTerrain = true
                str[i] = s % 8
                local f = (s - s % 8) / 8
                ftr[i] = f
                if f % 2 == 1 then hasW = true end
                if f % 4 >= 2 then hasT = true end
            else
                str[i] = s
                ftr[i] = 0
            end
        end
        if j % 6 == 0 then DF.Check() end
    end

    DF.hasW, DF.hasT, DF.hasH = hasW, hasT, hasH
    DF.Check()

    DF.anyTerrain = anyTerrain
    DF.BuildVegCount()
    DF.SH = nil
    DF.SMAT = nil
    if DF.CC[GRID][GRID] > 0 then
        local saved = {}
        for j = 1, GRID do
            local row = ST[j]
            for i = 1, GRID do
                local v = row[i]
                if v == 2 or v == 4 then
                    saved[#saved + 1] = (j * 4096 + i) * 8 + v
                    row[i] = (v == 4) and 1 or 0
                end
            end
        end
        DF.BuildVegCount()
        local rr = DF.HARD and 5 or 7
        for j = o0 - rr, o1 + rr do
            for i = o0 - rr, o1 + rr do
                MAIN0[j][i] = ComputeMain(i, j, ox + i, oy + j, cz) or DF.ReclaimMain(i, j, ox + i, oy + j, cz) or nil
            end
        end
        local SH = DF.SHBUF or {}
        DF.SHBUF = SH
        for j = o0 - 5, o1 + 5 do
            SH[j] = SH[j] or {}
            local r = SH[j]
            for i = o0 - 5, o1 + 5 do
                local m, g = ContinuityMain(i, j, ox + i, oy + j, cz)
                r[i] = m ~= nil
                MAIN1[j][i] = m
                GROWN[j][i] = (m ~= nil and g) or nil
            end
        end
        local SM = DF.SMATBUF or {}
        DF.SMATBUF = SM
        for j = o0 - 3, o1 + 3 do
            SM[j] = SM[j] or {}
            local r = SM[j]
            for i = o0 - 3, o1 + 3 do
                r[i] = RoundedMain(i, j, ox + i, oy + j) or DF.FloorShows(i, j, ox + i, oy + j, cz)
            end
        end
        DF.SMAT = SM
        for n = 1, #saved do
            local v = saved[n]
            local st = v % 8
            local p = (v - st) / 8
            ST[(p - p % 4096) / 4096][p % 4096] = st
        end
        DF.BuildVegCount()
        DF.SH = SH
        DF.SH0, DF.SH1 = o0 - 5, o1 + 5
    end
    DF.Check()
    local rr7 = DF.HARD and 5 or 7
    for j = o0 - rr7, o1 + rr7 do
        for i = o0 - rr7, o1 + rr7 do
            local wx, wy = ox + i, oy + j
            local mk = (wx * 16384 + wy) * 64 + zoff
            local mv = nil
            if not DF.resumed then mv = M0Memo[mk] end
            if mv == nil then
                mv = ComputeMain(i, j, wx, wy, cz) or DF.ReclaimMain(i, j, wx, wy, cz) or false
                if not DF.resumed then M0Memo[mk] = mv end
            end
            MAIN0[j][i] = mv or nil
        end
        if j % 6 == 0 then DF.Check() end
    end
    DF.Check()
    for j = o0 - 5, o1 + 5 do
        for i = o0 - 5, o1 + 5 do
            local m, g = ContinuityMain(i, j, ox + i, oy + j, cz)
            MAIN1[j][i] = m
            GROWN[j][i] = (m ~= nil and g) or nil
        end
        if j % 6 == 0 then DF.Check() end
    end
    DF.Check()
    local DM = DF.DMBUF or {}
    DF.DMBUF = DM
    for j = o0 - 3, o1 + 3 do
        DM[j] = DM[j] or {}
        local dr, inj = DM[j], (j >= o0 - 1 and j <= o1 + 1)
        for i = o0 - 3, o1 + 3 do
            local m = RoundedMain(i, j, ox + i, oy + j)
            dr[i] = m or DF.FloorShows(i, j, ox + i, oy + j, cz)
            if m ~= nil and inj and i >= o0 - 1 and i <= o1 + 1 then
                m = DF.DepthFamily(m, i, j, ox + i, oy + j, cz)
            end
            MAT[j][i] = m
        end
    end
    DF.DM = DM
    DF.Check()
    DF.FinPass(o0, o1, ox, oy, cz, BASE, ST, MAT, DM)

    for j = o0, o1 do
        for i = o0, o1 do
            local sq = SQ[j][i]
            if sq then
                local x = ox + i
                local y = oy + j
                local key = KEY(x, y, cz)
                local sig = wsig
                if TopoGet(bkey, key) == sig then
                    TYL_C.stats.blendSkipped = (TYL_C.stats.blendSkipped or 0) + 1
                else
                    local okM, md = pcall(sq.getModData, sq)
                    if not okM then md = nil end
                    if md and (md.TYLBFULL ~= nil or md.TYLBFLOOR ~= nil or md.TYLBSPECK ~= nil
                        or md.TYLBPROM ~= nil or md.TYLBMIG16 == nil) then
                        if md then md.TYLBMIG16 = true end
                        DF.MigrateLegacy(sq, x, y, cz)
                    end
                    local first, pn = PlanFor(i, j, x, y, cz)
                    TYL_C.stats.blendTiles = (TYL_C.stats.blendTiles or 0) + 1
                    local code = DF.PlanCode(first, pn)
                    if code ~= nil then
                        local k = KEY(x, y, cz)
                        local cur = TYL_C.bPlan[k]
                        if cur ~= code and not (cur == nil and TYL_C.bPlan0[k] == code) then
                            SyncPieces(sq, x, y, cz, code, DF.PlanStr(first, pn))
                        else
                            SyncPieces(sq, x, y, cz, code)
                        end
                    else
                        SyncPieces(sq, x, y, cz, DF.PlanStr(first, pn))
                    end
                end
            end
        end
        DF.Check()
    end
    DF.TopoSetBlk(bkey, wsig)
    local bad = TYL_C.topoBad
    for j = o0, o1 do
        local row = SQ[j]
        for i = o0, o1 do
            local key = KEY(ox + i, oy + j, cz)
            if row[i] then
                if bad[key] then
                    bad[key] = nil
                    TYL_C.topoBadN = TYL_C.topoBadN - 1
                end
            elseif not bad[key] then
                TYL_C.TopoDrop(ox + i, oy + j, cz)
            end
        end
    end
end

local QX, QY, QZ, QSeen = {}, {}, {}, {}
local QHead, QTail = 1, 0
local QUEUE_CAP = 20000
local OVF_CAP = 32768
local OX, OY, OZ = {}, {}, {}
local OHead, OTail = 1, 0

function DF.WorkerMain(x, y, z)
    while true do
        DF.resumed = false
        RebuildWindow(x, y, z)
        x, y, z = coroutine.yield(false)
    end
end
function DF.RunWindow(x, y, z, deadline)
    if not DF.CO then
        local ok, err = pcall(RebuildWindow, x, y, z)
        return ok, err, false
    end
    if DF.W == nil then
        DF.W = coroutine.create(DF.WorkerMain)
    end
    DF.deadline = deadline
    DF.inWorker = true
    local ok, res = coroutine.resume(DF.W, x, y, z)
    DF.inWorker = false
    if not ok then
        DF.W = nil
        DF.PX = nil
        return false, res, false
    end
    if res == true then
        DF.PX, DF.PY, DF.PZ = x, y, z
        return true, nil, true
    end
    DF.PX = nil
    return true, nil, false
end
function DF.PausedValid()
    local ox, oy, cz = DF.OX, DF.OY, DF.OZ
    for j = R, R + BLOCK - 1 do
        local row = SQ[j]
        for i = R, R + BLOCK - 1 do
            if row[i] ~= TYL_SquareAt(ox + i, oy + j, cz) then
                return false
            end
        end
    end
    return true
end
function DF.DropPaused()
    DF.W, DF.PX, DF.PY, DF.PZ = nil, nil, nil, nil
end

local HasDirty, FCountOf, ProcessLoads
function DF.HasQueued()
    return QHead <= QTail or OHead <= OTail or HasDirty() or FCountOf() > 0 or DF.NDN > 0 or DF.PX ~= nil
end

function DF.QueuedCount()
    local n = FCountOf()
    if QHead <= QTail then n = QTail - QHead + 1 end
    if OHead <= OTail then n = n + (OTail - OHead + 1) end
    return n
end

function DF.Enqueue(x, y, z)
    local k = KEY(x, y, z)
    if QSeen[k] then
        return false
    end
    if QTail - QHead + 1 >= QUEUE_CAP then
        if OTail - OHead + 1 >= OVF_CAP then
            OX[OHead], OY[OHead], OZ[OHead] = nil, nil, nil
            OHead = OHead + 1
            TYL_C.stats.blendDropped = (TYL_C.stats.blendDropped or 0) + 1
        end
        OTail = OTail + 1
        OX[OTail], OY[OTail], OZ[OTail] = x, y, z
        TYL_C.stats.blendOverflow = (TYL_C.stats.blendOverflow or 0) + 1
        return false
    end
    QSeen[k] = true
    QTail = QTail + 1
    QX[QTail], QY[QTail], QZ[QTail] = x, y, z
    return true
end

function DF.QB(v)
    return BLOCK * TYL_Floor(v / BLOCK)
end

local SETTLE = 6
local FTick = 0
local FDue = {}
local FBX, FBY, FBZ = {}, {}, {}
local FCount = 0
FCountOf = function() return FCount end

function DF.EnqueueFar(x, y, z)
    local k = KEY(x, y, z)
    if QSeen[k] then
        return
    end
    local due = FTick + SETTLE
    if FDue[k] == due then
        return
    end
    if FDue[k] == nil then
        FCount = FCount + 1
    end
    FDue[k] = due
    local bx = FBX[due]
    if not bx then
        bx = {}
        FBX[due], FBY[due], FBZ[due] = bx, {}, {}
    end
    local n = #bx + 1
    bx[n], FBY[due][n], FBZ[due][n] = x, y, z
end

function DF.PromoteFar()
    FTick = FTick + 1
    local bx = FBX[FTick]
    if not bx then
        return
    end
    local by, bz = FBY[FTick], FBZ[FTick]
    FBX[FTick], FBY[FTick], FBZ[FTick] = nil, nil, nil
    for n = 1, #bx do
        local x, y, z = bx[n], by[n], bz[n]
        local k = KEY(x, y, z)
        if FDue[k] == FTick then
            FDue[k] = nil
            FCount = FCount - 1
            DF.Enqueue(x, y, z)
        end
    end
end

TYL_C.holdUrgent = function(x, y, z)
    local n = 0
    for by = DF.QB(y - DF.DEP), DF.QB(y + DF.DEP), BLOCK do
        for bx = DF.QB(x - DF.DEP), DF.QB(x + DF.DEP), BLOCK do
            local k = KEY(bx, by, z)
            if FDue[k] ~= nil then
                FDue[k] = nil
                FCount = FCount - 1
                DF.Enqueue(bx, by, z)
                n = n + 1
            end
        end
    end
    if n > 0 then
        TYL_C.stats.holdUrgent = (TYL_C.stats.holdUrgent or 0) + n
    end
    return n
end

DF.NEAR_SETTLE = 3
DF.LB, DF.LBN = {}, 0
DF.ND, DF.NDN = {}, 0
DF.NW = {}
function DF.EnqueueNear(x, y, z)
    local k = KEY(x, y, z)
    local lb = DF.LB[k]
    if lb == nil or BTick - lb >= DF.NEAR_SETTLE or QSeen[k] then
        DF.Enqueue(x, y, z)
        return
    end
    if DF.ND[k] ~= nil then
        return
    end
    local due = lb + DF.NEAR_SETTLE
    DF.ND[k] = due
    DF.NDN = DF.NDN + 1
    local w = DF.NW[due]
    if not w then
        w = {}
        DF.NW[due] = w
    end
    local n = #w
    w[n + 1], w[n + 2], w[n + 3] = x, y, z
end
function DF.PromoteNear()
    for due, w in pairs(DF.NW) do
        if due <= BTick then
            DF.NW[due] = nil
            for n = 1, #w, 3 do
                local x, y, z = w[n], w[n + 1], w[n + 2]
                local k = KEY(x, y, z)
                if DF.ND[k] ~= nil then
                    DF.ND[k] = nil
                    DF.NDN = DF.NDN - 1
                    DF.Enqueue(x, y, z)
                end
            end
        end
    end
end

function DF.EnqueueAround(x, y, z)
    for by = DF.QB(y - DF.DEP), DF.QB(y + DF.DEP), BLOCK do
        local nearY = by <= y + 4 and by + BLOCK - 1 >= y - 4
        for bx = DF.QB(x - DF.DEP), DF.QB(x + DF.DEP), BLOCK do
            if nearY and bx <= x + 4 and bx + BLOCK - 1 >= x - 4 then
                DF.EnqueueNear(bx, by, z)
            else
                DF.EnqueueFar(bx, by, z)
            end
        end
    end
end

TYL_C.bDirtySet = TYL_C.bDirtySet or {}
TYL_C.bDirtyX = TYL_C.bDirtyX or {}
TYL_C.bDirtyY = TYL_C.bDirtyY or {}
TYL_C.bDirtyZ = TYL_C.bDirtyZ or {}
TYL_C.bDirtyN = TYL_C.bDirtyN or 0

TYL_C.bDirtyH = TYL_C.bDirtyH or 1

local LX, LY, LZ = {}, {}, {}
local LHead, LTail = 1, 0
local LOAD_CAP = 65536
local LoadSeen = {}

HasDirty = function()
    return TYL_C.bDirtyH <= TYL_C.bDirtyN or LHead <= LTail
end

local DIRTY_MIN = 64
function DF.ProcessDirty(deadline)
    local n = TYL_C.bDirtyN
    local h = TYL_C.bDirtyH
    if h > n then
        if n ~= 0 or h ~= 1 then
            TYL_C.bDirtyN, TYL_C.bDirtyH = 0, 1
        end
        return
    end
    local DX, DY, DZ, DS = TYL_C.bDirtyX, TYL_C.bDirtyY, TYL_C.bDirtyZ, TYL_C.bDirtySet
    local bsState, bsBase = TYL_C.bsState, TYL_C.bsBase
    local done = 0
    local minZ, maxZ = TYL_DATA.MIN_Z, TYL_DATA.MAX_Z
    while h <= n do
        if deadline and done >= DIRTY_MIN and (done % 16) == 0 and U.TYL_NowMs() > deadline then
            TYL_C.stats.blendDirtyStops = (TYL_C.stats.blendDirtyStops or 0) + 1
            break
        end
        local x, y, z = DX[h], DY[h], DZ[h]
        DX[h], DY[h], DZ[h] = nil, nil, nil
        h = h + 1
        done = done + 1
        TYL_C.bDirtyH = h
        local k = (x ~= nil and y ~= nil and z ~= nil) and KEY(x, y, z) or nil
        if k then DS[k] = nil end
        if k and z >= minZ and z <= maxZ then
            local oldS, oldB = bsState[k], bsBase[k]
            if oldS == nil then
                oldS, oldB = TYL_C.bsState0[k], TYL_C.bsBase0[k]
            end
            local sq = TYL_SquareAt(x, y, z)
            local newB, newS = nil, nil
            if sq then
                newB, newS = ScanSquare(sq, x, y, z)
            end
            if oldS == nil or oldS ~= newS or oldB ~= newB then
                DF.EnqueueAround(x, y, z)
                TYL_C.stats.blendDirtyHits = (TYL_C.stats.blendDirtyHits or 0) + 1
            else
                TYL_C.stats.blendDirtySkips = (TYL_C.stats.blendDirtySkips or 0) + 1
            end
        end
    end
    if h > TYL_C.bDirtyN then
        TYL_C.bDirtyN, TYL_C.bDirtyH = 0, 1
    else
        TYL_C.bDirtyH = h
        local nNow = TYL_C.bDirtyN
        if h > 4096 and h > nNow - h then
            local nx, ny, nz, m = {}, {}, {}, 0
            for q = h, nNow do
                m = m + 1
                nx[m], ny[m], nz[m] = DX[q], DY[q], DZ[q]
            end
            TYL_C.bDirtyX, TYL_C.bDirtyY, TYL_C.bDirtyZ = nx, ny, nz
            TYL_C.bDirtyN, TYL_C.bDirtyH = m, 1
        end
    end
end

DF.WT, DF.WTN, DF.WAIT_CAP, DF.WAIT_MAX = {}, 0, 8192, 600
DF.NOW = {}
function DF.InBoxes(x, y)
    local boxes = TYL_C.boxList
    for i = 1, TYL_C.boxCount do
        local b = boxes[i]
        if x >= b.minX and x <= b.maxX and y >= b.minY and y <= b.maxY then
            return true
        end
    end
    return false
end
function DF.PendAround(x, y, z)
    if (TYL_C.boxCount or 0) > 0 then
        local x0, y0, x1, y1 = x - DF.DEP, y - DF.DEP, x + BLOCK - 1 + DF.DEP, y + BLOCK - 1 + DF.DEP
        if not (DF.InBoxes(x0, y0) and DF.InBoxes(x1, y0) and DF.InBoxes(x0, y1) and DF.InBoxes(x1, y1)) then
            return true
        end
    end
    local bp = TYL_C.blkPend
    if TYL_C.blkPendN <= 0 then
        return false
    end
    local cx, cy, zo = TYL_Floor(x / 8), TYL_Floor(y / 8), z + 32
    for by = cy - 1, cy + 1 do
        for bx = cx - 1, cx + 1 do
            if bp[(bx * 16384 + by) * 64 + zo] then
                return true
            end
        end
    end
    return false
end
function DF.PopWindow()
    while QHead <= QTail do
        local x, y, z = QX[QHead], QY[QHead], QZ[QHead]
        local k = KEY(x, y, z)
        QSeen[k] = nil
        QX[QHead], QY[QHead], QZ[QHead] = nil, nil, nil
        QHead = QHead + 1
        if QHead > QTail then
            QHead, QTail = 1, 0
        end
        local now = DF.NOW[k]
        DF.NOW[k] = nil
        local w = DF.WT[k]
        if now or (w and BTick - w[1] >= DF.WAIT_MAX) or not DF.PendAround(x, y, z) then
            if w then
                DF.WT[k] = nil
                DF.WTN = DF.WTN - 1
            end
            return x, y, z
        end
        if not w then
            if DF.WTN >= DF.WAIT_CAP then
                return x, y, z
            end
            DF.WT[k] = { BTick, x, y, z }
            DF.WTN = DF.WTN + 1
        end
        TYL_C.stats.blendWaited = (TYL_C.stats.blendWaited or 0) + 1
    end
    return nil
end
TYL_C.BlendPendClear = function(bx, by, z)
    if DF.WTN == 0 then
        return
    end
    for wy = by - BLOCK, by + BLOCK, BLOCK do
        for wx = bx - BLOCK, bx + BLOCK, BLOCK do
            local qx, qy = DF.QB(wx), DF.QB(wy)
            if DF.WT[KEY(qx, qy, z)] then
                DF.Enqueue(qx, qy, z)
            end
        end
    end
end
function DF.WaitSweep()
    if DF.WTN == 0 then
        return
    end
    for _, w in pairs(DF.WT) do
        if BTick - w[1] >= DF.WAIT_MAX then
            DF.Enqueue(w[2], w[3], w[4])
        end
    end
end

function DF.FlushQueue()
    QX, QY, QZ, QSeen = {}, {}, {}, {}
    QHead, QTail = 1, 0
    OX, OY, OZ = {}, {}, {}
    OHead, OTail = 1, 0
    FDue, FBX, FBY, FBZ, FCount = {}, {}, {}, {}, 0
    DF.ND, DF.NDN, DF.NW = {}, 0, {}
    DF.WT, DF.WTN, DF.NOW = {}, 0, {}
    DF.DropPaused()
    TYL_C.bDirtySet, TYL_C.bDirtyX, TYL_C.bDirtyY, TYL_C.bDirtyZ, TYL_C.bDirtyN = {}, {}, {}, {}, 0
    TYL_C.bDirtyH = 1
    LX, LY, LZ, LoadSeen = {}, {}, {}, {}
    LHead, LTail = 1, 0
end

function DF.InvalidateSigs(x, y, z)
    local dep = DF.DEP
    local x0, x1, y0, y1 = x - dep, x + dep, y - dep, y + dep
    for by = DF.QB(y0), DF.QB(y1), BLOCK do
        for bx = DF.QB(x0), DF.QB(x1), BLOCK do
            if bx >= x0 and bx + BLOCK - 1 <= x1 and by >= y0 and by + BLOCK - 1 <= y1 then
                TYL_C.TopoDropBlock(bx, by, z)
            else
                local ya, yb = by > y0 and by or y0, (by + BLOCK - 1 < y1) and (by + BLOCK - 1) or y1
                local xa, xb = bx > x0 and bx or x0, (bx + BLOCK - 1 < x1) and (bx + BLOCK - 1) or x1
                for yy = ya, yb do
                    for xx = xa, xb do
                        TYL_C.TopoDrop(xx, yy, z)
                    end
                end
            end
        end
    end
end

DF.IR = {}
function DF.DeferSigs(x, y, z)
    local rows = DF.IR
    local a, b = x - DF.DEP, x + DF.DEP
    for yy = y - DF.DEP, y + DF.DEP do
        local rk = KEY(0, yy, z)
        local r = rows[rk]
        if not r then
            rows[rk] = { yy, z, a, b }
        else
            local n, merged = #r, false
            for i = 3, n, 2 do
                if a <= r[i + 1] + 1 and b >= r[i] - 1 then
                    if a < r[i] then r[i] = a end
                    if b > r[i + 1] then r[i + 1] = b end
                    merged = true
                    break
                end
            end
            if not merged then r[n + 1], r[n + 2] = a, b end
        end
    end
end

function DF.FlushDeferredSigs()
    local rows = DF.IR
    DF.IR = {}
    for _, r in pairs(rows) do
        local yy, z = r[1], r[2]
        for i = 3, #r, 2 do
            for xx = r[i], r[i + 1] do
                TYL_C.TopoDrop(xx, yy, z)
            end
        end
    end
end

function DF.TYL_B_InvalidateForMigration(x, y, z)
    DF.DeferSigs(x, y, z)
    DF.EnqueueAround(x, y, z)
end

function DF.TYL_B_InvalidateTopologyAround(x, y, z, enqueue, enqueueNeighbours)
    DF.InvalidateSigs(x, y, z)
    if enqueue or enqueueNeighbours then
        DF.EnqueueAround(x, y, z)
    end
end

function DF.TYL_B_ResetStabilityAt(x, y, z)
end

local WinErrPrints = 0
function DF.TYL_B_DrainTick(cfg, budgetMs, holdFar, spareMs)
    if not Ready then
        return
    end
    DF.FlushDeferredSigs()
    DF.SetCfg(cfg)
    if not cfg or not cfg.blendEnabled then
        DF.FlushQueue()
        return
    end
    local SP = TYL_C.spkB
    local tf = U.TYL_NowMs()
    pcall(AT.FlushRepaint)
    DF.ResetMainMemo()
    if TYL_C.colSigN > 0 then TYL_C.colSig, TYL_C.colSigN = {}, 0 end
    BTick = BTick + 1
    if BTick % 60 == 0 then
        DF.WaitSweep()
        if DF.WTN == 0 then DF.NOW = {} end
    end
    local budget = TYL_ToNumber(budgetMs) or 4
    local t0 = U.TYL_NowMs()
    SP.flush = t0 - tf
    local extra = TYL_ToNumber(spareMs) or 0
    local deadline = t0 + budget + extra
    DF.ProcessDirty(t0 + budget * 0.5)
    local t1 = U.TYL_NowMs()
    SP.dirty = t1 - t0
    ProcessLoads(t1 + budget * 0.25)
    SP.loads = U.TYL_NowMs() - t1
    SP.win, SP.winN, SP.worst = 0, 0, 0
    if not holdFar then
        DF.PromoteFar()
    end
    if DF.NDN > 0 then
        DF.PromoteNear()
    end

    if QTail - QHead + 1 < QUEUE_CAP / 4 then
        local n = 256
        while n > 0 and OHead <= OTail do
            local x, y, z = OX[OHead], OY[OHead], OZ[OHead]
            OX[OHead], OY[OHead], OZ[OHead] = nil, nil, nil
            OHead = OHead + 1
            DF.Enqueue(x, y, z)
            n = n - 1
        end
        if OHead > OTail then
            OHead, OTail = 1, 0
        end
    end

    if QHead > QTail and DF.PX == nil then
        return
    end

    local tw = U.TYL_NowMs()
    if deadline < tw + 1 then deadline = tw + 1 end
    local hardCap = 24 + (budget + extra) * 12
    local processed = 0

    while processed < hardCap do
        if processed > 0 and U.TYL_NowMs() > deadline then
            TYL_C.stats.blendStops = (TYL_C.stats.blendStops or 0) + 1
            break
        end
        local x, y, z
        local resuming = false
        if DF.PX ~= nil then
            x, y, z = DF.PX, DF.PY, DF.PZ
            if DF.PausedValid() then
                resuming = true
            else
                DF.DropPaused()
                TYL_C.stats.blendResumeDrops = (TYL_C.stats.blendResumeDrops or 0) + 1
                DF.Enqueue(x, y, z)
                x = nil
            end
        end
        if not resuming then
            x, y, z = DF.PopWindow()
            if not x then
                break
            end
        end
        local fk = KEY(x, y, z)
        if FDue[fk] ~= nil then
            FDue[fk] = nil
            FCount = FCount - 1
        end
        local ta = U.TYL_NowMs()
        local ok, err, paused
        if resuming then
            DF.deadline = deadline
            DF.inWorker = true
            local okR, res = coroutine.resume(DF.W)
            DF.inWorker = false
            if not okR then
                DF.DropPaused()
                ok, err, paused = false, res, false
            elseif res == true then
                ok, paused = true, true
            else
                DF.PX = nil
                ok, paused = true, false
            end
            TYL_C.stats.blendResumes = (TYL_C.stats.blendResumes or 0) + 1
        else
            ok, err, paused = DF.RunWindow(x, y, z, deadline)
        end
        local dw = U.TYL_NowMs() - ta
        if dw > SP.worst then SP.worst, SP.wx, SP.wy, SP.wz = dw, x, y, z end
        local WH = TYL_C.winHist
        local hb = dw < 2 and 1 or dw < 4 and 2 or dw < 8 and 3 or dw < 16 and 4 or 5
        WH[hb] = WH[hb] + 1
        if dw > WH.max then WH.max = dw end
        if paused then
            TYL_C.stats.blendPauses = (TYL_C.stats.blendPauses or 0) + 1
            break
        end
        processed = processed + 1
        if DF.LB[fk] == nil then
            if DF.LBN >= 16384 then DF.LB, DF.LBN = {}, 0 end
            DF.LBN = DF.LBN + 1
        end
        DF.LB[fk] = BTick
        if not ok then
            WinErrPrints = (WinErrPrints or 0) + 1
            if WinErrPrints <= 10 then
                print("TYL: blend window error at " .. x .. "," .. y .. "," .. z .. ": " .. tostring(err))
            end
        end
    end

    SP.win, SP.winN = U.TYL_NowMs() - tw, processed
    TYL_C.stats.blendWindows = (TYL_C.stats.blendWindows or 0) + processed
end

function DF.TYL_B_OnVegetationChanged(x, y, z)
    if isClient() then
        return
    end
    local sq = TYL_SquareAt(x, y, z)
    if sq then
        local md = nil
        pcall(function() md = sq:getModData() end)
        if md and md["TYLBCLEAN"] then
            md["TYLBCLEAN"] = nil
            md["TYLBCV"] = nil
            if isServer() then pcall(function() sq:transmitModdata() end) end
        end
    end
    U.TYL_DirtyTileAt(x, y, z)
    DF.TYL_B_InvalidateTopologyAround(x, y, z, true, true)
end

function DF.TYL_B_OnSquareProcessed(square, cfg, px, py, pz)
    if isClient() or not square or not cfg or not cfg.blendEnabled then
        return
    end
    local x = px or square:getX()
    local y = py or square:getY()
    local z = pz or square:getZ()
    U.TYL_DirtyTileAt(x, y, z)
end

function DF.NeedsRepaint(square)
    local md = nil
    pcall(function() md = square:getModData() end)
    if md and (md.TYLBBLEND ~= nil or md.TYLBFULL ~= nil or md.TYLBFLOOR ~= nil) then
        return true
    end
    local list = nil
    pcall(function() list = square:getObjects() end)
    if list then
        for i = 0, list:size() - 1 do
            local nm = SpriteNameOf(list:get(i))
            if IsOwnedVegetation(nm) or DF.IsLegacyBlendName(nm) then
                return true
            end
        end
    end
    return false
end

function DF.TYL_B_MigrateSealedSquare(square, px, py, pz)
    if isClient() or not square then
        return false
    end
    if DF.NeedsRepaint(square) then
        local x = px or square:getX()
        local y = py or square:getY()
        local z = pz or square:getZ()
        DF.TYL_B_InvalidateForMigration(x, y, z)
        return true
    end
    return false
end

function AT.IsVegOverlay(nm)
    return type(nm) == "string" and nm ~= "blends_natural_01_87"
        and (U.TYL_StartsWith(nm, "blends_natural_01_") or OwnAtlasName[nm] == true)
end

function AT.RemainingVeg(square, x, y, z, blendOnly)
    if TYL_C.holdFlushAt then TYL_C.holdFlushAt(x, y, z) end
    local objects = U.TYL_ObjListAt(square, x, y, z)
    for i = 1, objects.n do
        local o = objects[i]
        local nm = o and o.getSpriteName and o:getSpriteName() or nil
        if (not blendOnly and IsOwnedVegetation(nm)) or (o and IsTagged(o)) then
            return true
        end
    end
    local floor = AT.OrigFloor(square)
    if floor then
        local names = AT.Names(floor)
        for n = 1, #names do
            if AT.IsVegOverlay(names[n]) then return true end
        end
    end
    return false
end

function DF.TYL_B_RemoveBlendAt(x, y, z, blendOnly)
    if isClient() then
        return false
    end
    x, y, z = TYL_ToNumber(x), TYL_ToNumber(y), TYL_ToNumber(z)
    if not x or not y or not z then
        return false
    end
    local square = TYL_SquareAt(x, y, z)
    if not square then
        return false
    end

    DF.MigrateLegacy(square, x, y, z)
    SyncPiecesRaw(square, x, y, z, "")
    local floor = AT.OrigFloor(square)
    if floor then
        local names = AT.Names(floor)
        local strip = {}
        for n = 1, #names do
            if AT.IsVegOverlay(names[n]) then strip[#strip + 1] = names[n] end
        end
        if #strip > 0 then
            AT.DetachOurs(floor, strip)
            AT.Tx(floor)
            AT.Redraw(square)
        end
    end
    TYL_C.bPlan[KEY(x, y, z)] = nil
    TYL_C.bPlan0[KEY(x, y, z)] = nil

    local done = not AT.RemainingVeg(square, x, y, z, blendOnly)
    local md = nil
    pcall(function() md = square:getModData() end)
    local left = {}
    if not done and floor then
        local names = AT.Names(floor)
        for n = 1, #names do
            if AT.IsVegOverlay(names[n]) then left[#left + 1] = names[n] end
        end
        print("TYL: Remove Vegetation at " .. x .. "," .. y .. "," .. z
            .. " could not remove: " .. (#left > 0 and table.concat(left, "|") or "objects"))
    end
    if md then
        if done then
            md["TYLBCLEAN"] = true
            md["TYLBATT"] = nil
        else
            md["TYLBCV"] = nil
            md["TYLBATT"] = (#left > 0) and table.concat(left, "|") or nil
        end
        md["TYLBBLEND"] = nil
        if isServer() then pcall(function() square:transmitModdata() end) DF.perfTx() end
    end

    U.TYL_DirtyTileAt(x, y, z)
    DF.TYL_B_InvalidateTopologyAround(x, y, z, true, true)
    return done
end

function DF.TYL_B_StripAt(x, y, z)
    if isClient() then
        return false
    end
    local square = TYL_SquareAt(x, y, z)
    if not square then
        return false
    end
    DF.MigrateLegacy(square, x, y, z)
    SyncPiecesRaw(square, x, y, z, "")
    TYL_C.bPlan[KEY(x, y, z)] = nil
    TYL_C.bPlan0[KEY(x, y, z)] = nil
    TYL_C.TopoDrop(x, y, z)
    U.TYL_DirtyTileAt(x, y, z)
    return true
end

AT.KINDS_ALL = { grass = true, blend = true, bush = true }
AT.PendingBlocks = {}
AT.PendingCount = 0

function AT.QueueRepaint(x, y, z)
    for by = DF.QB(y - DF.DEP), DF.QB(y + DF.DEP), BLOCK do
        for bx = DF.QB(x - DF.DEP), DF.QB(x + DF.DEP), BLOCK do
            local k = KEY(bx, by, z)
            if not AT.PendingBlocks[k] then
                AT.PendingBlocks[k] = { bx, by, z }
                AT.PendingCount = AT.PendingCount + 1
            end
        end
    end
end

function AT.FlushRepaint()
    if AT.PendingCount == 0 then return end
    local cfg = Cfg.TYL_GetConfig and Cfg.TYL_GetConfig() or nil
    local pend = AT.PendingBlocks
    AT.PendingBlocks = {}
    AT.PendingCount = 0
    if not (cfg and cfg.blendEnabled) then return end
    DF.ResetMainMemo()
    for _, b in pairs(pend) do
        pcall(RebuildWindow, b[1], b[2], b[3])
    end
end

function AT.RemoveKindsAt(x, y, z, kinds)
    if TYL_C.holdFlushAt then TYL_C.holdFlushAt(x, y, z) end
    if isClient() then
        return false
    end
    x, y, z = TYL_ToNumber(x), TYL_ToNumber(y), TYL_ToNumber(z)
    if not x or not y or not z then
        return false
    end
    local square = TYL_SquareAt(x, y, z)
    if not square then
        return false
    end
    kinds = kinds or AT.KINDS_ALL

    local removedAny, hadVeg = false, false
    local live = square:getObjects()
    local objects = { n = live:size() }
    for i = 1, objects.n do objects[i] = live:get(i - 1) end
    for i = objects.n, 1, -1 do
        local obj = objects[i]
        local nm = obj and obj.getSpriteName and obj:getSpriteName() or nil
        local grass = IsOwnedVegetation(nm)
        local take = (kinds.grass and grass) or (kinds.blend and obj and IsTagged(obj))
        if not take and kinds.bush and obj and obj:hasModData() then
            take = obj:getModData().TYLBush == true
        end
        if take then
            if grass then hadVeg = true end
            if U.TYL_SafeRemoveObject(square, obj, x, y, z) then removedAny = true end
        end
    end

    local cleared = false
    if kinds.blend then
        local md = nil
        pcall(function() md = square:getModData() end)
        local hasState = md ~= nil and (md.TYLBBLEND ~= nil or md.TYLBATT ~= nil or md.TYLBFULL ~= nil or md.TYLBFLOOR ~= nil)
        local blendOnly = not kinds.grass
        if removedAny or hasState or AT.RemainingVeg(square, x, y, z, blendOnly) then
            if md and (hadVeg or md["TYLBCUT"] or md["TYLBSEED"]) then md["TYLBCV"] = true end
            if md then md["TYLBCUT"] = nil; md["TYLBSEED"] = nil end
            cleared = DF.TYL_B_RemoveBlendAt(x, y, z, blendOnly)
            removedAny = true
        end
    elseif removedAny or kinds.external then
        U.TYL_DirtyTileAt(x, y, z)
        DF.TYL_B_InvalidateTopologyAround(x, y, z, true, true)
        removedAny = true
    end
    if removedAny then AT.QueueRepaint(x, y, z) end
    return cleared or (removedAny and not kinds.blend)
end

function AT.VanillaGrass(square)
    local ok, list = pcall(square.getGrassLike, square)
    if not ok or not list then return nil end
    local floor = square:getFloor()
    local out = nil
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        if o and o ~= floor and not IsTagged(o) then
            out = out or {}
            out[#out + 1] = o
        end
    end
    return out
end

function AT.MowAt(x, y, z, withVanilla)
    if TYL_C.holdFlushAt then TYL_C.holdFlushAt(x, y, z) end
    if isClient() then return false end
    local square = TYL_SquareAt(x, y, z)
    if not square then return false end
    local cut, tyl = false, false
    local live = square:getObjects()
    for i = live:size() - 1, 0, -1 do
        local obj = live:get(i)
        local nm = obj and obj.getSpriteName and obj:getSpriteName() or nil
        if IsOwnedVegetation(nm) and U.TYL_SafeRemoveObject(square, obj, x, y, z) then
            cut, tyl = true, true
        end
    end
    if withVanilla then
        local v = AT.VanillaGrass(square)
        for i = 1, v and #v or 0 do
            if U.TYL_SafeRemoveObject(square, v[i], x, y, z) then cut = true end
        end
    end
    if tyl then
        local md = square:getModData()
        md["TYLBCUT"] = true
        md["TYLVCLR"] = true
    end
    if cut then U.TYL_DirtyTileAt(x, y, z) end
    return cut
end

function AT.HasMowable(square)
    if (TYL_C.holdN or 0) > 0 and square and TYL_C.holdFlushAt then TYL_C.holdFlushAt(square:getX(), square:getY(), square:getZ()) end
    if not square then return false end
    local list = square:getObjects()
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        if IsOwnedVegetation(o:getSprite() and o:getSprite():getName() or nil) then return true end
    end
    return AT.VanillaGrass(square) ~= nil
end

function AT.HasKinds(square, kinds)
    if (TYL_C.holdN or 0) > 0 and square and TYL_C.holdFlushAt then TYL_C.holdFlushAt(square:getX(), square:getY(), square:getZ()) end
    if not square then return false end
    kinds = kinds or AT.KINDS_ALL
    local cmd = square:hasModData() and square:getModData() or nil
    local cleared = cmd ~= nil and cmd.TYLBCLEAN == true
    local list = square:getObjects()
    for i = 0, list:size() - 1 do
        local obj = list:get(i)
        local nm = obj:getSprite() and obj:getSprite():getName() or nil
        if kinds.grass and IsOwnedVegetation(nm) then return true end
        if kinds.blend and IsTagged(obj) and not cleared then return true end
        if kinds.bush and obj:hasModData() and obj:getModData().TYLBush == true then return true end
    end
    if kinds.blend then
        local md = square:hasModData() and square:getModData() or nil
        if md and not md.TYLBCLEAN and (md.TYLBBLEND or md.TYLBATT or md.TYLBFULL or md.TYLBFLOOR) then return true end
        local x, y, z = square:getX(), square:getY(), square:getZ()
        if not cleared and AT.RemainingVeg(square, x, y, z, true) then return true end
    end
    return false
end

function DF.TYL_B_RemoveVegetationAt(x, y, z)
    local cleared = AT.RemoveKindsAt(x, y, z, AT.KINDS_ALL)
    AT.FlushRepaint()
    return cleared
end

function DF.TYL_B_EnsureFloor(square, x, y, z)
    return DF.MigrateLegacy(square, x or square:getX(), y or square:getY(), z or square:getZ())
end
TYL_B_EnsureFloorGlobal = DF.TYL_B_EnsureFloor

function DF.PushLoad(x, y, z)
    local k = KEY(x, y, z)
    if LoadSeen[k] then
        return
    end
    if LTail - LHead + 1 >= LOAD_CAP then
        TYL_C.stats.blendLoadDrops = (TYL_C.stats.blendLoadDrops or 0) + 1
        return
    end
    LoadSeen[k] = true
    LTail = LTail + 1
    LX[LTail], LY[LTail], LZ[LTail] = x, y, z
end

function DF.LoadCheckSquare(x, y, z)
    local sq = TYL_SquareAt(x, y, z)
    if not sq or not sq:hasModData() then
        return
    end
    local md = sq:getModData()
    if md.TYLVEG == nil then
        return
    end
    if DF.NeedsRepaint(sq) then
        U.TYL_DirtyTileAt(x, y, z)
        DF.TYL_B_InvalidateTopologyAround(x, y, z, true, true)
    end
end

local LOAD_MIN = 32
ProcessLoads = function(deadline)
    if LHead > LTail then
        return
    end
    local done = 0
    while LHead <= LTail do
        if done >= LOAD_MIN and (done % 8) == 0 and U.TYL_NowMs() > deadline then
            TYL_C.stats.blendLoadStops = (TYL_C.stats.blendLoadStops or 0) + 1
            break
        end
        local x, y, z = LX[LHead], LY[LHead], LZ[LHead]
        LX[LHead], LY[LHead], LZ[LHead] = nil, nil, nil
        LHead = LHead + 1
        LoadSeen[KEY(x, y, z)] = nil
        done = done + 1
        local ok, err = pcall(DF.LoadCheckSquare, x, y, z)
        if not ok then
            WinErrPrints = (WinErrPrints or 0) + 1
            if WinErrPrints <= 10 then
                print("TYL: blend load check error: " .. tostring(err))
            end
        end
    end
    if LHead > LTail then
        LHead, LTail = 1, 0
    end
    TYL_C.stats.blendLoadChecks = (TYL_C.stats.blendLoadChecks or 0) + done
end

function DF.LoadHookActive()
    if isClient() or not Ready then
        return false
    end
    local cfg = Cfg.TYL_GetConfig and Cfg.TYL_GetConfig() or nil
    return cfg ~= nil and cfg.blendEnabled
end

function DF.OnLoadGridsquare(square)
    if square and DF.LoadHookActive() then
        DF.PushLoad(square:getX(), square:getY(), square:getZ())
    end
end

function DF.OnLoadChunk(chunk)
    if not chunk or not DF.LoadHookActive() then
        return
    end
    local cw = (U.TYL_ChunkW and U.TYL_ChunkW()) or 8
    local minZ, maxZ = TYL_DATA.MIN_Z, TYL_DATA.MAX_Z
    local ox, oy = nil, nil
    local oz = (minZ > 0) and minZ or 0
    for lx = 0, cw - 1 do
        for ly = 0, cw - 1 do
            local sq = chunk:getGridSquare(lx, ly, oz)
            if sq then
                ox, oy = sq:getX() - lx, sq:getY() - ly
                break
            end
        end
        if ox then break end
    end
    if not ox then
        return
    end
    TYL_C.stats.blendChunkLoads = (TYL_C.stats.blendChunkLoads or 0) + 1
    if DF.n > 0 then
        for by = DF.QB(oy - R), DF.QB(oy + cw + R), BLOCK do
            for bx = DF.QB(ox - R), DF.QB(ox + cw + R), BLOCK do
                for z = minZ, maxZ do
                    local k = KEY(bx, by, z)
                    if DF.map[k] then
                        DF.map[k] = nil
                        DF.n = DF.n - 1
                        DF.Enqueue(bx, by, z)
                        TYL_C.stats.blendDeferredResumed = (TYL_C.stats.blendDeferredResumed or 0) + 1
                    end
                end
            end
        end
    end
    local lo, hi = nil, nil
    pcall(function() lo = chunk:getMinLevel() end)
    pcall(function() hi = chunk:getMaxLevel() end)
    lo = TYL_ToNumber(lo) or 0
    hi = TYL_ToNumber(hi) or 7
    if lo < minZ then lo = minZ end
    if hi > maxZ then hi = maxZ end
    local function level(z)
        for ly = 0, cw - 1 do
            for lx = 0, cw - 1 do
                local sq = chunk:getGridSquare(lx, ly, z)
                if sq and sq:hasModData() then
                    DF.PushLoad(ox + lx, oy + ly, z)
                end
            end
        end
    end
    for z = lo, hi do
        pcall(level, z)
    end
end

if Events and Events.LoadChunk and Events.LoadChunk.Add then
    Events.LoadChunk.Add(function(chunk)
        local ok, err = pcall(DF.OnLoadChunk, chunk)
        if not ok then print("TYL: blend chunk hook error: " .. tostring(err)) end
    end)
elseif Events and Events.LoadGridsquare and Events.LoadGridsquare.Add then
    Events.LoadGridsquare.Add(function(sq)
        local ok, err = pcall(DF.OnLoadGridsquare, sq)
        if not ok then print("TYL: blend load hook error: " .. tostring(err)) end
    end)
end

if not Ready then
    local ok, err = pcall(DF.Init)
    if not ok then
        print("TYL: blend layer init FAILED: " .. tostring(err))
    end
end

M.TYL_B_DrainTick = DF.TYL_B_DrainTick
M.TYL_B_HasQueued = DF.HasQueued
M.TYL_B_ReleaseWaits = function()
    for _, w in pairs(DF.WT) do
        DF.NOW[KEY(w[2], w[3], w[4])] = true
        DF.Enqueue(w[2], w[3], w[4])
    end
end
M.TYL_B_QueuedCount = DF.QueuedCount
M.TYL_B_InvalidateTopologyAround = DF.TYL_B_InvalidateTopologyAround
M.TYL_B_ResetStabilityAt = DF.TYL_B_ResetStabilityAt
M.TYL_B_OnSquareProcessed = DF.TYL_B_OnSquareProcessed
M.TYL_B_OnVegetationChanged = DF.TYL_B_OnVegetationChanged
M.TYL_B_MigrateSealedSquare = DF.TYL_B_MigrateSealedSquare
M.TYL_B_InvalidateForMigration = DF.TYL_B_InvalidateForMigration
M.TYL_B_RemoveBlendAt = DF.TYL_B_RemoveBlendAt
M.TYL_B_StripAt = DF.TYL_B_StripAt
M.TYL_B_RemoveVegetationAt = DF.TYL_B_RemoveVegetationAt
M.TYL_B_RemoveKindsAt = AT.RemoveKindsAt
M.TYL_B_MowAt = AT.MowAt
M.TYL_B_HasMowable = AT.HasMowable
M.TYL_B_HasKinds = AT.HasKinds
M.TYL_B_FlushRepaint = AT.FlushRepaint
M.TYL_B_PATTERN_VERSION = TYL_B_PATTERN_VERSION
function M.TYL_B_OnBlend(square, x, y, z, depth)
    local ok, f, d = pcall(DF.HardAt, square, x, y, z)
    return ok and f ~= nil and (d or -1) >= (depth or 0)
end
TYL_C.blendOnBlend = M.TYL_B_OnBlend
TYL_C.vegGate = function(square, x, y, z)
    if not Ready then return true end
    for k = 0, 4 do
        local q, ax, ay = square, x, y
        if k > 0 then
            ax, ay = x + DF.EXA[k][1], y + DF.EXA[k][2]
            q = TYL_SquareAt(ax, ay, z)
        end
        if q then
            local b = ScanSquare(q, ax, ay, z)
            if b == "natural" and z == 0 and not TYL_C.isSand(q, ax, ay, z) then return true end
            if q:hasModData() then
                local md = q:getModData()
                if md["TYLBBLEND"] ~= nil or md["TYLBSEED"] == true or md["TYLBCUT"] == true then return true end
            end
            local ok, f, d = pcall(DF.HardAt, q, ax, ay, z)
            if ok and f ~= nil and (d or -1) >= 0 then return true end
        end
    end
    return false
end
TYL_C.blendOpened = function(square, x, y, z)
    if not square or isClient() then return end
    local ok, md = pcall(square.getModData, square)
    if not ok or not md or md["TYLBOPEN"] == true then return end
    md["TYLBOPEN"] = true
    DF.OSC, DF.OSCN = {}, 0
    U.TYL_DirtyTileAt(x, y, z)
    pcall(DF.TYL_B_InvalidateTopologyAround, x, y, z, true, true)
    DF.RFC, DF.RFCN = {}, 0
    for k = 0, 4 do
        local ax, ay = x, y
        if k > 0 then ax, ay = x + DF.EXA[k][1], y + DF.EXA[k][2] end
        local q = TYL_SquareAt(ax, ay, z)
        local room = q and q:getRoom() or nil
        local okD, def = false, nil
        if room then okD, def = pcall(room.getRoomDef, room) end
        local rects = okD and def and DF.RoomRects(def) or nil
        if rects then
            for n = 1, #rects do
                local rc = rects[n]
                for qy = rc[2], rc[2] + rc[4] - 1, 6 do
                    for qx = rc[1], rc[1] + rc[3] - 1, 6 do
                        pcall(DF.TYL_B_InvalidateTopologyAround, qx, qy, z, true, true)
                    end
                end
            end
        end
    end
end
M._FamilyNoiseAt = function(x, y, z) return FamilyNoiseAt(x, y, z) end
M._PCalibrate = function() local P = DF.PCalibrate() return P.medium, P.light, P.dirt, P.dirtgrass end
DF.FAM_AFF = { dark_grass = 1.25, medium_grass = 1.1, light_grass = 0.9, dirtgrass = 0.65, dirt = 0.4, sand = 0.4 }
function M.TYL_B_GroundAffinity(x, y, z, kind)
    local ok, v = pcall(function()
        if not Ready or not DF.NAT then return 1 end
        local w = DF.WildAt(x, y, z)
        local col = DF.ColonyAt(x, y, z)
        local t = (col + 0.55) / 1.1
        if t < 0 then t = 0 elseif t > 1 then t = 1 end
        t = t * t * (3 - 2 * t)
        if kind == "grass" then
            return (0.75 + 0.5 * w) * (0.2 + 2.1 * t)
        end
        if kind == "bush" then
            local fa = DF.FAM_AFF[FamilyNoiseAt(x, y, z)] or 1
            return fa * (0.6 + 0.8 * w) * (0.35 + 1.1 * t)
        end
        local fa = DF.FAM_AFF[FamilyNoiseAt(x, y, z)] or 1
        if kind == "tree" then
            return (0.55 + 0.9 * w) * (fa < 0.7 and 0.6 or 1)
        end
        return fa * (0.6 + 0.8 * w)
    end)
    return (ok and type(v) == "number") and v or 1
end
TYL_C.holdPending = function(x, y, z)
    if DF.PX ~= nil then
        return true
    end
    local edge = false
    for by = DF.QB(y - DF.DEP), DF.QB(y + DF.DEP), BLOCK do
        for bx = DF.QB(x - DF.DEP), DF.QB(x + DF.DEP), BLOCK do
            local k = KEY(bx, by, z)
            if QSeen[k] or FDue[k] ~= nil or DF.ND[k] ~= nil then
                return true
            end
            if DF.map[k] then
                edge = true
            end
        end
    end
    return edge and "edge" or false
end
function M.TYL_B_PruneDeferred()
    if DF.n <= 0 then
        return 0
    end
    local drop, nd = {}, 0
    for k in pairs(DF.map) do
        local z = k % 64 - 32
        local t = (k - (z + 32)) / 64
        local y = t % 16384
        local x = (t - y) / 16384
        local h = TYL_Floor(BLOCK / 2)
        if TYL_SquareAt(x + h, y + h, z) == nil then
            nd = nd + 1
            drop[nd] = k
        end
    end
    for i = 1, nd do
        DF.map[drop[i]] = nil
    end
    DF.n = DF.n - nd
    if DF.n < 0 then DF.n = 0 end
    return nd
end
TYL_C.holdDirty = function() return HasDirty() end
M.TYL_B_EnsureFloor = DF.TYL_B_EnsureFloor
M.TYL_B_NeedsRepaint = DF.NeedsRepaint
M._RegionFamily = RegionFamily
M._OpeningAt = function(x, y, z)
    local sq = TYL_SquareAt(x, y, z); local seen = 0
    local ob = U.TYL_ObjListAt(sq, x, y, z)
    for k = 1, ob.n do local v = DF.OpenOf(ob[k]); if v > seen then seen = v end end
    local md = sq:hasModData() and sq:getModData() or nil
    local v = DF.OpeningAt(sq, md, seen)
    return tostring(v) .. ":live" .. seen
end
M._Ext = function(x, y, z, north) local sq = TYL_SquareAt(x, y, z); local ok, v = pcall(DF.Exterior, sq, x, y, z, north); return tostring(ok) .. ":" .. tostring(v) end
M._Same = function(x, y, z, ox, oy) local ok, v = pcall(DF.SameRoom, x, y, z, ox, oy); return tostring(ok) .. ":" .. tostring(v) end
M._Fed = function(x, y, z) DF.OSC, DF.OSCN = {}, 0; return tostring(DF.OpenFed(x, y, z)) end
M._PathFam = function(x, y, z) return tostring(DF.PathFam(x, y, z)) .. ":" .. tostring(DF.NatFam(x, y, z)) end
M._HardAt = function(x, y, z) local sq = TYL_SquareAt(x, y, z); local f, d = DF.HardAt(sq, x, y, z) return tostring(f) .. ":" .. string.format("%.2f", d or -9) .. ":" .. tostring(DF.ABN) .. ":" .. tostring(DF.YR) end
M._SetDeferEdges = function(v) DF.on = (v ~= false) end
M._DeferredCount = function() return DF.n end
M._OnLoadChunk = function(chunk) return DF.OnLoadChunk(chunk) end
M._WorldedPiecesRef = WorldedPiecesRef
M._WorldedPieces = WorldedPieces
M._PieceOut = PieceOut
M._BoundaryField = BoundaryField
M._IsSolidFloorSprite = IsSolidFloorSprite

return M
