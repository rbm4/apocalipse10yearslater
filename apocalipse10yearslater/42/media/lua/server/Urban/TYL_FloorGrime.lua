local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local NativeSync = require("Core/TYL_NativeSync")
local Cluster = require("Vegetation/TYL_Cluster")

local M = {}
local SPRITE_PREFIX = "overlay_grime_floor_01_"
local TAG = "TYLGrimeVersion"
local VERSION = 1
local FAINT = {13, 14, 23}
local STAINED = {20, 22, 42}
local roadSprites = {}
for _, name in ipairs(Cfg.TYL_DATA.road) do roadSprites[name] = true end

local function grimeSprite(square, md, x, y, z)
    local terrain = U.TYL_TerrainAt(square, x, y, z)
    if not terrain.name or terrain.natural or md.TYLBFULL or not U.TYL_CheckWaterOn(terrain) then return end

    local threshold = 0.72
    if roadSprites[md.TYLBFLOOR or terrain.name] then
        threshold = 0.80
    elseif U.TYL_HasRoom(terrain) then
        threshold = 0.69
    end

    -- Sample world coordinates so the pattern continues across decay patches and chunks.
    local score = 0.78 * Cluster.TYL_PatchLattice(x, y, 7, 701 + 17 * z)
        + 0.22 * Cluster.TYL_PatchLattice(x, y, 3, 719 + 17 * z)
    if score < threshold then return end
    local palette = score >= threshold + 0.06 and STAINED or FAINT
    local variant = math.floor(U.TYL_Hash2D(x, y, 911 + z) * #palette) + 1
    return SPRITE_PREFIX .. palette[variant]
end

function M.apply(square, x, y, z)
    if not U.TYL_CanEditAt(x, y, z) then return end
    local md = square:getModData()
    if md[TAG] then return end
    local name = grimeSprite(square, md, x, y, z)
    if name then
        local floor = assert(square:getFloor(), "grime needs a floor")
        local sprite = assert(U.TYL_Sprite(name), "missing grime sprite " .. name)
        if not floor:isAttachedAnimSprite(sprite) then
            floor:addAttachedAnimSprite(sprite)
            assert(floor:isAttachedAnimSprite(sprite), "grime sprite was not attached")
            U.TYL_RecordEdit(x, y, z)
            NativeSync.sprite(floor)
        end
    end

    md[TAG] = VERSION
end

return M
