local NativeSync = require("Core/TYL_NativeSync")
local M = {}

local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local Erosion = require("Vegetation/TYL_Erosion")

local TYL_InstanceOf = U.TYL_InstanceOf
local TYL_Sprite = U.TYL_Sprite
local TYL_ToNumber = U.TYL_ToNumber
local TYL_DATA = Cfg.TYL_DATA

local MIGRATION_VERSION = 5
local MIGRATION_KEY = "TYLVF"

local LEGACY_BUSH = {}
local LEGACY_BUSH_PRIORITY = {
    99, 96, 97, 108, 101, 73, 111, 109, 110, 102, 98, 106, 69, 100, 103, 107,
    78, 66, 70, 104, 77, 105, 76, 67, 79, 68, 71, 74, 75, 65, 64, 72, 9,
}
for i = 1, #LEGACY_BUSH_PRIORITY do
    LEGACY_BUSH["f_bushes_1_" .. tostring(LEGACY_BUSH_PRIORITY[i])] = true
end
for i = 33, 47 do LEGACY_BUSH["f_bushes_1_" .. tostring(i)] = true end

local TREE_BASE, BUSH_BASE = {}, {}
for i = 1, #(TYL_DATA.trees or {}) do
    local name = TYL_DATA.trees[i]
    local base = name and name:match("^(.*)_%d+$") or nil
    if base then TREE_BASE[base] = true end
end
for i = 1, #(TYL_DATA.bushes or {}) do
    local name = TYL_DATA.bushes[i]
    if name then BUSH_BASE[name] = true end
end

local GIANT_LEAFY_TARGET = {}
local function TYL_VF_IndexGiantTargets(pool)
    for i = 1, #(pool or {}) do
        local name = pool[i]
        local base = name and name:match("^(.*)_%d+$") or nil
        if base then GIANT_LEAFY_TARGET[base] = name end
    end
end
TYL_VF_IndexGiantTargets(TYL_DATA.treesJumboXL)
TYL_VF_IndexGiantTargets(TYL_DATA.treesJumboXXL)

local function TYL_VF_SpriteName(obj)
    local sprite = obj and obj:getSprite() or nil
    return (sprite and sprite:getName()) or (obj and obj.getSpriteName and obj:getSpriteName()) or nil
end

local function TYL_VF_AttachmentName(inst)
    if not inst then return nil end
    local parent = inst.parentSprite
    if not parent and inst.getParentSprite then parent = inst:getParentSprite() end
    return parent and parent.getName and parent:getName() or nil
end

local function TYL_VF_NormalizeTreeBase(base)
    if not base then return nil end
    return base:gsub("JUMBOXXL", ""):gsub("JUMBOXL", ""):gsub("JUMBO", "")
end

local function TYL_VF_IsLegacyTreeAttachment(name, base)
    if not name or not base then return false end
    local attachedBase, rawIndex = name:match("^(.*)_(%d+)$")
    local index = TYL_ToNumber(rawIndex)
    return attachedBase == base and index ~= nil and index >= 4 and index <= 16
end

local function TYL_VF_Detach(obj, bush, treeBase)
    if not obj or not obj.getAttachedAnimSprite then return 0 end
    local attached = obj:getAttachedAnimSprite()
    if not attached or attached:size() == 0 then return 0 end

    local removed = 0
    for i = 0, attached:size() - 1 do
        local name = TYL_VF_AttachmentName(attached:get(i))
        if (bush and LEGACY_BUSH[name]) or (treeBase and TYL_VF_IsLegacyTreeAttachment(name, treeBase)) then
            removed = removed + 1
        end
    end
    if removed == 0 then return 0 end

    local kept = ArrayList.new()
    for i = 0, attached:size() - 1 do
        local inst = attached:get(i)
        local name = TYL_VF_AttachmentName(inst)
        if not ((bush and LEGACY_BUSH[name]) or (treeBase and TYL_VF_IsLegacyTreeAttachment(name, treeBase))) then
            kept:add(inst)
        end
    end
    obj:setAttachedAnimSprite(kept)
    return removed
end

local function TYL_VF_Tx(obj)
    if isServer and isServer() and obj and obj.transmitUpdatedSpriteToClients then
        pcall(NativeSync.sprite, obj)
    end
end

local function TYL_VF_RepairBareGiant(obj, md, spriteName)
    if not TYL_InstanceOf(obj, "IsoTree") or not md
        or md.TYLTree ~= true or md.TYLStaticTree ~= true then return false end
    local base, rawIndex = nil, nil
    if spriteName then base, rawIndex = spriteName:match("^(.*)_(%d+)$") end
    if TYL_ToNumber(rawIndex) ~= 0 then return false end
    local target = base and GIANT_LEAFY_TARGET[base] or nil
    if not target or target == spriteName then return false end
    local sprite = TYL_Sprite and TYL_Sprite(target) or nil
    if not sprite then error("missing giant-tree foliage sprite " .. tostring(target)) end
    local changed = false
    if obj.setSprite then
        changed = pcall(obj.setSprite, obj, sprite)
    elseif obj.setSpriteFromName then
        changed = pcall(obj.setSpriteFromName, obj, target)
    end
    if not changed then error("unable to apply giant-tree foliage sprite " .. tostring(target)) end
    TYL_VF_Tx(obj)
    return true
end

local function TYL_VF_Health(obj)
    if obj and obj.getHealth then
        local ok, health = pcall(obj.getHealth, obj)
        if ok then return health end
    end
    return nil
end

local function TYL_VF_MigrateObject(square, obj, owned)
    if not obj then return nil, 0, false end

    local md = obj.hasModData and obj:hasModData() and obj:getModData() or nil
    local spriteName = TYL_VF_SpriteName(obj)
    if TYL_VF_RepairBareGiant(obj, md, spriteName) then
        return "tree", 0, false, true
    end
    local bushIndex = spriteName and TYL_ToNumber(spriteName:match("^f_bushes_1_(%d+)$")) or nil
    local ledgerBush = false
    if not (md and md.TYLBush == true) and owned and owned.bush > 0
        and bushIndex ~= nil and bushIndex >= 0 and bushIndex <= 15 then
        owned.bush = owned.bush - 1
        ledgerBush = true
    end
    if (md and md.TYLBush == true) or ledgerBush then
        if md and md.TYLER == true then return nil, 0, false end
        local legacyBush = md and md.TYLBush == true and bushIndex ~= nil
            and bushIndex >= 8 and bushIndex <= 15
        if not ledgerBush and not BUSH_BASE[spriteName] and not legacyBush then return nil, 0, false end
        local removed = (ledgerBush or legacyBush) and 0 or TYL_VF_Detach(obj, true, nil)
        local managed = nil
        if BUSH_BASE[spriteName] or ledgerBush or legacyBush then
            managed = Erosion.TYL_ER_ClaimExisting(square, obj, "bush")
        end
        if managed then
            TYL_VF_Tx(managed)
            return "bush", removed, true
        end
        if removed > 0 then
            TYL_VF_Tx(obj)
            return "bush", removed, false
        end
        return nil, 0, false
    end

    if not TYL_InstanceOf(obj, "IsoTree") then return nil, 0, false end
    if md and md.TYLER == true then return nil, 0, false end
    local trunkName = spriteName
    local treeBase = trunkName and trunkName:match("^(.*)_%d+$") or nil
    if not treeBase or not TREE_BASE[TYL_VF_NormalizeTreeBase(treeBase)] then return nil, 0, false end
    if trunkName:find("JUMBO", 1, true) then return nil, 0, false end

    local ownedTree = md and md.TYLTree == true
    if owned and trunkName and (owned.exact[trunkName] or 0) > 0 then
        owned.exact[trunkName] = owned.exact[trunkName] - 1
        if (owned.tree[treeBase] or 0) > 0 then owned.tree[treeBase] = owned.tree[treeBase] - 1 end
        ownedTree = true
    elseif owned and treeBase and (owned.tree[treeBase] or 0) > 0 then
        owned.tree[treeBase] = owned.tree[treeBase] - 1
        ownedTree = true
    end
    local removed = TYL_VF_Detach(obj, false, treeBase)
    if removed == 0 and not ownedTree then return nil, 0, false end

    local health = TYL_VF_Health(obj)
    local managed = nil
    if TREE_BASE[treeBase] then
        managed = Erosion.TYL_ER_ClaimExisting(square, obj, "tree")
    end
    if managed then
        if health ~= nil and managed.setHealth then pcall(managed.setHealth, managed, health) end
        TYL_VF_Tx(managed)
        return "tree", removed, true
    end

    if removed > 0 then
        if obj.initTree then pcall(obj.initTree, obj) end
        if health ~= nil and obj.setHealth then pcall(obj.setHealth, obj, health) end
        TYL_VF_Tx(obj)
        return "tree", removed, false
    end
    return nil, 0, false
end

function M.TYL_VF_MigrateSquare(square)
    if not square or (isClient and isClient()) then return false end
    local md = square:getModData()
    if (TYL_ToNumber(md[MIGRATION_KEY]) or 0) >= MIGRATION_VERSION then return false end

    local owned = nil
    if not md.TYLVCLR and type(md.TYLOWN) == "string" then
        owned = { exact = {}, tree = {}, bush = 0 }
        for name in string.gmatch(md.TYLOWN, "[^,]+") do
            owned.exact[name] = (owned.exact[name] or 0) + 1
            if BUSH_BASE[name] then owned.bush = owned.bush + 1 end
            local base = name:match("^(.*)_%d+$")
            if base and TREE_BASE[base] then owned.tree[base] = (owned.tree[base] or 0) + 1 end
        end
    end

    local objects, snapshot = square:getObjects(), {}
    if objects then
        for i = 0, objects:size() - 1 do snapshot[#snapshot + 1] = objects:get(i) end
    end
    local bushes, trees, removed, claimed, changed, failed = 0, 0, 0, 0, 0, false
    for i = 1, #snapshot do
        local ok, kind, count, wasClaimed, wasChanged = pcall(TYL_VF_MigrateObject, square, snapshot[i], owned)
        if not ok then
            failed = true
            TYL_C.stats.vegFixFails = (TYL_C.stats.vegFixFails or 0) + 1
            if TYL_C.stats.vegFixFails <= 5 then
                print("TYL: vegetation cleanup failure at " .. tostring(square:getX()) .. ","
                    .. tostring(square:getY()) .. "," .. tostring(square:getZ()) .. " - " .. tostring(kind))
            end
        elseif kind then
            removed = removed + (count or 0)
            if wasClaimed then claimed = claimed + 1 end
            if wasChanged then changed = changed + 1 end
            if kind == "bush" then bushes = bushes + 1 else trees = trees + 1 end
        end
    end

    if not failed then md[MIGRATION_KEY] = MIGRATION_VERSION end
    if removed > 0 or claimed > 0 or changed > 0 then
        TYL_C.stats.vegFixedBushes = (TYL_C.stats.vegFixedBushes or 0) + bushes
        TYL_C.stats.vegFixedTrees = (TYL_C.stats.vegFixedTrees or 0) + trees
        TYL_C.stats.vegFixedAttachments = (TYL_C.stats.vegFixedAttachments or 0) + removed
        TYL_C.stats.vegErosionClaimed = (TYL_C.stats.vegErosionClaimed or 0) + claimed
        TYL_C.stats.vegFixedGiantSprites = (TYL_C.stats.vegFixedGiantSprites or 0) + changed
        if square.invalidateRenderChunkLevel then pcall(square.invalidateRenderChunkLevel, square, 256) end
        return true
    end
    return false
end

M._MigrateObject = TYL_VF_MigrateObject
M._IsLegacyTreeAttachment = TYL_VF_IsLegacyTreeAttachment
M.VERSION = MIGRATION_VERSION

return M
