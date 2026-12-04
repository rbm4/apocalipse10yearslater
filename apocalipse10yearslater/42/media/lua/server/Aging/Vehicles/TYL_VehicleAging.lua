local Clock = require("Aging/TYL_AgingClock")
local Containers = require("Aging/Containers/TYL_ContainerAging")
local Armor = require("Aging/Vehicles/TYL_VehicleArmor")

local M = {}

local function parked(vehicle)
    if vehicle:isEngineRunning() or math.abs(vehicle:getCurrentSpeedKmHour()) > 1 then
        return false
    end
    local towing = vehicle:getVehicleTowedBy()
    if towing and (towing:isEngineRunning() or towing:getDriver()) then return false end
    for seat = 0, vehicle:getMaxPassengers() - 1 do
        if vehicle:getCharacter(seat) then return false end
    end
    return true
end

local function agePart(vehicle, part, hour, multiplier, armor)
    local data = part:getModData()
    local days = Clock.elapsed(data, hour, multiplier)
    if days <= 0 then return end

    local condition = part:getCondition()
    local points = Clock.wear(data, days / 10)
    if condition > 0 and points > 0 and not Armor.applyWear(vehicle, armor, part, points) then
        part:setCondition(math.max(0, condition - points))
        vehicle:transmitPartCondition(part)
    end

    local id = part:getId()
    if id == "Battery" then
        local battery = part:getInventoryItem()
        if battery and instanceof(battery, "DrainableComboItem") and battery:getCurrentUses() > 0 then
            local uses = Clock.wear(battery:getModData(), days * battery:getMaxUses() * 0.04 / 30,
                "TYLAgingBatteryWearV1")
            if uses > 0 then
                battery:setCurrentUses(math.max(0, battery:getCurrentUses() - uses))
                vehicle:transmitPartUsedDelta(part)
            end
        end
    elseif id == "GasTank" then
        local fuel = part:getContainerContentAmount()
        if fuel > 0 then
            part:setContainerContentAmount(fuel * 0.99 ^ (days / 30))
            vehicle:transmitPartModData(part)
        end
    end
end

function M.step(state, hour, cfg, canEdit)
    local vehicle = state.target
    local square = vehicle:getSquare()
    local rates = cfg.aging
    if (rates.vehicles <= 0 and rates.containers <= 0) or vehicle:isRemovedFromWorld()
        or not square or not canEdit(square, cfg) then return true, false end
    if not parked(vehicle) then return true, true end

    if state.part == nil then
        state.part = 0
        if rates.vehicles > 0 then
            state.armor = Armor.scan(vehicle)
            local days = Clock.elapsed(vehicle:getModData(), hour, rates.vehicles)
            local rust = vehicle:getRust()
            if days > 0 and rust < 1 then
                vehicle:setRust(math.min(1, rust + days * 0.05 / 30))
                vehicle:transmitRust()
            end
        end
        return false
    end

    if state.part >= vehicle:getPartCount() then return true, true end
    local part = vehicle:getPartByIndex(state.part)
    local container = rates.containers > 0 and part:getItemContainer()
    if not state.partStarted then
        if rates.vehicles > 0 then agePart(vehicle, part, hour, rates.vehicles, state.armor) end
        state.partStarted = true
        if container then state.contents = Containers.new(container) end
    end

    if state.contents and container and state.contents.stack[1].container == container
        and not Containers.step(state.contents, hour, rates.containers, rates.canChance) then return false end
    state.part, state.partStarted, state.contents = state.part + 1, nil, nil
    return false
end

return M
