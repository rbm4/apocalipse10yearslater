local Debug = require("Aging/TYL_AgingDebug")

local M = {}

-- DAMN's generic coverage map is loaded on clients. Use these part IDs on dedicated servers.
local front = {"EngineDoor", "Windshield", "HeadlightLeft", "HeadlightRight"}
local rear = {"TrunkDoor", "WindshieldRear", "HeadlightRearLeft", "HeadlightRearRight"}
local damnCoverage = {
    DAMNBumperFront = front,
    damnBullbarFront = front,
    damnMetalArmor = {"EngineDoor", "Windshield"},
    DAMNBumperRear = rear,
    damnBullbarRear = rear,
    DAMNWindshieldArmor = {"Windshield"},
    damnWindshieldFrontArmor = {"Windshield"},
    DAMNWindshieldRearArmor = {"WindshieldRear"},
    damnWindshieldRearArmor = {"WindshieldRear"},
    DAMNFrontLeftArmor = {"WindowFrontLeft"},
    DAMNFrontRightArmor = {"WindowFrontRight"},
    DAMNRearLeftArmor = {"WindowRearLeft"},
    DAMNRearRightArmor = {"WindowRearRight"},
    DAMNBackLeftArmor = {"WindowRearLeft"},
    DAMNBackRightArmor = {"WindowRearRight"},
    damnSideArmor = {"DoorFrontLeft", "DoorFrontRight", "DoorRearLeft", "DoorRearRight"},
    DEF89Guards = {"HeadlightLeft", "HeadlightRight"},
}

local function coverage(part, item, damnMap)
    local tuning = ATATuning2 and part:getModData().tuning2
    if type(tuning) == "table" and tuning.model and type(tuning.protection) == "table" then
        return tuning.protection, tuning
    end

    if ATATuning and part:getLuaFunction("update") == "ATATuning.Update.CommonProtection" then
        local parent = part:getParent()
        if parent then return {parent:getId()} end

        local ids = item:getModData().ataProtection
        if type(ids) == "string" then
            local covered = {}
            for id in string.gmatch(ids, "[^;]+") do
                if id ~= "Engine" then covered[#covered + 1] = id end
            end
            return covered
        end
    end

    if DAMN then
        local id = part:getId()
        return (damnMap and damnMap[id]) or damnCoverage[id]
    end
end

local function destroy(vehicle, armor)
    local part = armor.part
    part:setInventoryItem(nil)
    part:setAllModelsVisible(false)

    -- Tuning2's normal uninstall clears the model before its callback.
    if armor.tuning then
        armor.tuning.model = nil
        vehicle:transmitPartModData(part)
    end

    local uninstall = part:getTable("uninstall")
    if uninstall and uninstall.complete then
        VehicleUtils.callLua(uninstall.complete, vehicle, part, armor.item)
    end
    vehicle:transmitPartItem(part)
end

function M.scan(vehicle, logTarget)
    if not ATATuning2 and not ATATuning and not DAMN then return end

    local damnMap = DAMN and DAMN.ArmorProtection and DAMN.ArmorProtection.map
    local armor = {installed = {}, byTarget = {}}
    for index = 0, vehicle:getPartCount() - 1 do
        local part = vehicle:getPartByIndex(index)
        local item = part:getInventoryItem()
        if item then
            local targets, tuning = coverage(part, item, damnMap)
            if targets then
                local entry = {part = part, item = item, tuning = tuning, coverageSize = #targets}
                armor.installed[part:getId()] = entry
                if part:getCondition() <= 0 then
                    destroy(vehicle, entry)
                    Debug.log("vehicle aging", logTarget, "broken_armor_removed",
                        logTarget and "armor=" .. part:getId())
                else
                    for _, id in ipairs(targets) do
                        local target = id ~= part:getId() and (not tuning or id ~= "Engine")
                            and vehicle:getPartById(id)
                        if target and target:getCondition() > 0 and not target:isInventoryItemUninstalled() then
                            entry.hasTarget = true
                            local guards = armor.byTarget[id] or {}
                            armor.byTarget[id] = guards
                            guards[#guards + 1] = entry
                        end
                    end
                end
            end
        end
    end
    return armor
end

local function wear(vehicle, armor, points, logTarget)
    local part = armor.part
    local before = part:getCondition()
    local condition = math.max(0, before - 2 * points)
    part:setCondition(condition)
    vehicle:transmitPartCondition(part)
    if condition == 0 then destroy(vehicle, armor) end
    Debug.log("vehicle aging", logTarget, condition == 0 and "armor_destroyed" or "armor_worn",
        logTarget and string.format("armor=%s condition=%d->%d", part:getId(), before, condition))
end

function M.applyWear(vehicle, armor, part, points, logTarget)
    if not armor then return false end
    local id = part:getId()
    local installed = armor.installed[id]
    if installed then
        -- Armor covering a working part gets its wear from that part's aging clock.
        if not installed.hasTarget and part:getInventoryItem() == installed.item then
            wear(vehicle, installed, points, logTarget)
        end
        return true
    end

    local guards = armor.byTarget[id]
    if guards and not part:isInventoryItemUninstalled() then
        local best
        for _, guard in ipairs(guards) do
            if guard.part:getInventoryItem() == guard.item and guard.part:getCondition() > 0
                and (not best or guard.coverageSize < best.coverageSize) then
                best = guard
            end
        end
        if best then
            wear(vehicle, best, points, logTarget)
            return true
        end
    end
    return false
end

return M
