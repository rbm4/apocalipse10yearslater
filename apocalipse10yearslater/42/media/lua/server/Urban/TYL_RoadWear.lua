local Cfg = require("Core/TYL_Data")
local NativeSync = require("Core/TYL_NativeSync")
local Progress = require("Core/TYL_DecayProgress")
local U = require("Core/TYL_Utils")

local M = {}
local VERSION = 1
local TAG = "TYLRoadWear"
-- Four divides the B42 chunk width. The patch stays inside the origin's loaded chunk.
local WIDTH = 4
local AREA = WIDTH * WIDTH
local STREET = "blends_streetoverlays_01_"
local FAINT = {0, 6, 10, 15, 16, 18}
local CRACKED = {1, 7, 11, 17, 23, 25, 31}
local BROKEN = {2, 4, 5, 8, 9, 14, 21, 22, 24, 26, 27, 28, 29}
local CARDINAL = {{-1, 0}, {1, 0}, {0, -1}, {0, 1}}
local roadSprites = {}
for _, name in ipairs(Cfg.TYL_DATA.road) do roadSprites[name] = true end

local function attachedName(attachment)
    local sprite = attachment and attachment:getParentSprite()
    return sprite and sprite:getName()
end

local function isLegacyCrack(name)
    if not name then return false end
    local index = tonumber(name:match("^blends_streetoverlays_01_(%d+)$")
        or name:match("^blends_dirtoverlays_01_(%d+)$"))
    return index ~= nil and index <= 30
end

local function isCrack(name)
    return name and (name:match("^blends_streetoverlays_01_%d+$")
        or name:match("^blends_dirtoverlays_01_%d+$") or name:match("^d_streetcracks_1_%d+$")) ~= nil
end

function M.hasCrackOverlay(square)
    local floor = square and square:getFloor()
    local attached = floor and floor:getAttachedAnimSprite()
    for i = 0, attached and attached:size() - 1 or -1 do
        if isCrack(attachedName(attached:get(i))) then return true end
    end
    return false
end

local function roadFloor(square)
    if not square or square:getZ() ~= 0 or square:getRoom() then return nil end
    local floor = square:getFloor()
    if not floor then return nil end
    local original = square:hasModData() and square:getModData().TYLBFLOOR
    if roadSprites[original or floor:getSpriteName()] then return floor end
end

local function current(square)
    return square:hasModData() and square:getModData()[TAG] == VERSION
end

local function enabled(cfg)
    return cfg.optimization.cracks and cfg.roadCrackOverlayPercentage > 0
end

function M.needsWork(square, cfg)
    return enabled(cfg) and not current(square) and roadFloor(square) ~= nil
end

local function touchesNaturalGround(x, y, z)
    for _, offset in ipairs(CARDINAL) do
        local nx, ny = x + offset[1], y + offset[2]
        local neighbor = U.TYL_SquareAt(nx, ny, z)
        if neighbor then
            local terrain = U.TYL_TerrainAt(neighbor, nx, ny, z)
            if terrain.natural and not U.TYL_HasRoom(terrain) then return true end
        end
    end
    return false
end

local function begin(state, chance)
    local x = math.floor(state.x / WIDTH) * WIDTH
    local y = math.floor(state.y / WIDTH) * WIDTH
    local origin = (state.y - y) * WIDTH + state.x - x + 1
    return {x = x, y = y, origin = origin, scan = 1, apply = 1, tiles = {}, chance = chance}
end

local function scan(work, index, z)
    local column = (index - 1) % WIDTH
    local row = math.floor((index - 1) / WIDTH)
    local x, y = work.x + column, work.y + row
    local square = U.TYL_SquareAt(x, y, z)
    if roadFloor(square) then
        local edge = touchesNaturalGround(x, y, z)
        work.tiles[index] = {
            x = x, y = y, column = column, row = row, edge = edge,
            score = U.TYL_Hash2D(x, y, 523) + (edge and 0.65 or 0),
        }
    end
end

local function plan(work)
    local core, count = nil, 0
    for i = 1, AREA do
        local tile = work.tiles[i]
        if tile then
            count = count + 1
            if not core or tile.score > core.score then core = tile end
        end
    end
    if not core then return end

    local patchChance = math.min(100, work.chance * (core.edge and 3.5 or 2.5))
    if U.TYL_Hash2D(work.x, work.y, 521) * 100 >= patchChance then return end
    local size = math.max(1, math.floor(count * work.chance / patchChance + 0.5))
    local patch = {core}
    core.selected = true
    while #patch < size do
        local nextTile
        for i = 1, AREA do
            local tile = work.tiles[i]
            if tile and not tile.selected then
                for _, member in ipairs(patch) do
                    if math.abs(tile.column - member.column) + math.abs(tile.row - member.row) == 1 then
                        if not nextTile or tile.score > nextTile.score then nextTile = tile end
                        break
                    end
                end
            end
        end
        if not nextTile then break end
        nextTile.selected = true
        patch[#patch + 1] = nextTile
    end

    for i, tile in ipairs(patch) do
        local palette = FAINT
        if i == 1 and #patch >= 3 then
            palette = BROKEN
            work.heavy = tile
        elseif i <= math.ceil(#patch / 2) and #patch > 1 then
            palette = CRACKED
        end
        local pick = math.floor(U.TYL_Hash2D(tile.x, tile.y, 527) * #palette) + 1
        tile.overlay = STREET .. palette[pick]
    end
end

local function apply(tile, z)
    local x, y = tile.x, tile.y
    local square = U.TYL_SquareAt(x, y, z)
    if not square then return nil end
    local floor = roadFloor(square)
    if not floor or current(square) then return true end
    if not U.TYL_CanEditAt(x, y, z) then return false end

    local edited = false
    if tile.overlay then
        local overlay = assert(U.TYL_Sprite(tile.overlay), "missing road wear sprite " .. tile.overlay)
        if not floor:isAttachedAnimSprite(overlay) then
            floor:addAttachedAnimSprite(overlay)
            assert(floor:isAttachedAnimSprite(overlay), "road wear sprite was not attached")
            edited = true
        end
    end

    local hadDecay = Progress.read(square) ~= nil or (square:hasModData() and square:getModData().TYLVEG == true)
    local attached = floor:getAttachedAnimSprite()
    local kept = false
    for i = attached and attached:size() - 1 or -1, 0, -1 do
        local name = attachedName(attached:get(i))
        if not kept and tile.overlay and name == tile.overlay then
            kept = true
        elseif hadDecay and isLegacyCrack(name) then
            floor:RemoveAttachedAnim(i)
            edited = true
        end
    end
    square:getModData()[TAG] = VERSION
    if edited then
        U.TYL_MarkEditedAt(x, y, z)
        NativeSync.sprite(floor)
    end
    return true
end

function M.step(square, cfg, state, overBudget)
    if not enabled(cfg) or not roadFloor(square) then return "finished" end
    local chance = math.min(100, 2 * cfg.roadCrackOverlayPercentage)
    local work = state.roadWear
    if not work and current(square) then return "finished" end
    if not work or work.chance ~= chance then
        work = begin(state, chance)
        state.roadWear = work
    end

    -- One square per resume. Nothing crosses a yield with a live square or sprite reference.
    if work.scan <= AREA then
        scan(work, work.scan, state.z)
        work.scan = work.scan + 1
        return "pending"
    end
    if not work.planned then
        if overBudget() then return "pending" end
        plan(work)
        work.planned = true
        return "pending"
    end

    while work.apply <= AREA do
        local index = work.apply
        work.apply = index + 1
        local tile = work.tiles[index]
        if index ~= work.origin and tile and tile ~= work.heavy then
            local applied = apply(tile, state.z)
            if applied == nil then return "unloaded" end
            if not applied then work.blocked = true end
            return "pending"
        end
    end
    -- Leave the origin eligible for retry while any neighbor is visible. Finished neighbors
    -- keep their own decay stamps and their road-wear checkpoint across retries.
    if work.blocked then return "deferred" end
    local origin = work.tiles[work.origin]
    -- The final checkpoint uses a fresh budget and eligibility check for the origin.
    if work.heavy and work.heavy ~= origin then
        local applied = apply(work.heavy, state.z)
        if applied == nil then return "unloaded" end
        if not applied then return "deferred" end
        work.heavy = nil
        return "pending"
    end
    if origin then
        local applied = apply(origin, state.z)
        if applied == nil then return "unloaded" end
        if not applied then return "deferred" end
    end
    return "finished"
end

return M
