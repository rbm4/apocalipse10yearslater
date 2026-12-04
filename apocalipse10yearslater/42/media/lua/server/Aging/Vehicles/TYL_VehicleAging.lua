local Clock = require("Aging/TYL_AgingClock")
local Containers = require("Aging/Containers/TYL_ContainerAging")
local Armor = require("Aging/Vehicles/TYL_VehicleArmor")

local Debug = require("Aging/TYL_AgingDebug")

local M = {}

local function parkedBlock(vehicle)
    if vehicle:isEngineRunning() then return "engine_running" end
    if math.abs(vehicle:getCurrentSpeedKmHour()) > 1 then return "moving" end
    local towing = vehicle:getVehicleTowedBy()
    if towing and (towing:isEngineRunning() or towing:getDriver()) then return "being_towed" end
    for seat = 0, vehicle:getMaxPassengers() - 1 do
        if vehicle:getCharacter(seat) then return "occupied" end
    end
end

local function agePart(vehicle, part, hour, multiplier, armor, target)
    local data = part:getModData()
    local days, reason = Clock.elapsed(data, hour, multiplier)
    if days <= 0 then return Debug.log("vehicle aging", target, reason) end

    local condition = part:getCondition()
    local points = Clock.wear(data, days / 10)
    if condition <= 0 then
        Debug.log("vehicle aging", target, "part_already_broken")
    elseif points <= 0 then
        Debug.log("vehicle aging", target, "fractional_part_wear_carried")
    elseif Armor.applyWear(vehicle, armor, part, points, target) then
        Debug.log("vehicle aging", target, "part_protected_by_armor")
    else
        local remaining = math.max(0, condition - points)
        part:setCondition(remaining)
        vehicle:transmitPartCondition(part)
        Debug.log("vehicle aging", target, "part_worn",
            target and string.format("condition=%d->%d", condition, remaining))
    end

    local id = part:getId()
    if id == "Battery" then
        local battery = part:getInventoryItem()
        if battery and instanceof(battery, "DrainableComboItem") and battery:getCurrentUses() > 0 then
            local uses = Clock.wear(battery:getModData(), days * battery:getMaxUses() * 0.04 / 30,
                "TYLAgingBatteryWearV1")
            if uses > 0 then
                local before = battery:getCurrentUses()
                local remaining = math.max(0, before - uses)
                battery:setCurrentUses(remaining)
                vehicle:transmitPartUsedDelta(part)
                Debug.log("vehicle aging", target, "battery_drained",
                    target and string.format("uses=%d->%d", before, remaining))
            else
                Debug.log("vehicle aging", target, "fractional_battery_drain_carried")
            end
        else
            Debug.log("vehicle aging", target, "no_usable_battery")
        end
    elseif id == "GasTank" then
        local fuel = part:getContainerContentAmount()
        if fuel > 0 then
            local remaining = fuel * 0.99 ^ (days / 30)
            part:setContainerContentAmount(remaining)
            vehicle:transmitPartModData(part)
            Debug.log("vehicle aging", target, "fuel_evaporated",
                target and string.format("fuel=%.3f->%.3f", fuel, remaining))
        else
            Debug.log("vehicle aging", target, "tank_empty")
        end
    end
end

function M.step(state, hour, cfg, canEdit)
    local vehicle = state.target
    local square = vehicle:getSquare()
    local rates, debug = cfg.aging, cfg.decayDebug
    local location = (debug.vehicles or debug.containers)
        and string.format("vehicle=%d at=%s", vehicle:getId(), Debug.location(square))
    local target = debug.vehicles and location
    local allowed, reason
    if rates.vehicles <= 0 and rates.containers <= 0 then
        reason = "disabled"
    elseif vehicle:isRemovedFromWorld() then
        reason = "vehicle_removed"
    elseif not square then
        reason = "square_unloaded"
    else
        allowed, reason = canEdit(square, cfg)
    end
    if not allowed then
        Debug.log("vehicle aging", target, reason or "edit_blocked")
        Debug.log("container aging", debug.containers and rates.containers > 0 and location, reason or "edit_blocked")
        return true, false
    end
    local parkedReason = parkedBlock(vehicle)
    if parkedReason then
        Debug.log("vehicle aging", target, parkedReason)
        Debug.log("container aging", debug.containers and rates.containers > 0 and location, parkedReason)
        return true, true
    end

    if state.part == nil then
        state.part = 0
        if rates.vehicles > 0 then
            state.armor = Armor.scan(vehicle, target)
            local days, clockReason = Clock.elapsed(vehicle:getModData(), hour, rates.vehicles)
            local rust = vehicle:getRust()
            if days <= 0 then
                Debug.log("vehicle aging", target, clockReason)
            elseif rust >= 1 then
                Debug.log("vehicle aging", target, "rust_at_limit")
            else
                local updated = math.min(1, rust + days * 0.05 / 30)
                vehicle:setRust(updated)
                vehicle:transmitRust()
                Debug.log("vehicle aging", target, "rust_added",
                    target and string.format("rust=%.4f->%.4f", rust, updated))
            end
        else
            Debug.log("vehicle aging", target, "vehicle_wear_disabled")
        end
        return false
    end

    if state.part >= vehicle:getPartCount() then
        Debug.log("vehicle aging", target, "scan_complete")
        return true, true
    end
    local part = vehicle:getPartByIndex(state.part)
    local partTarget = location and location .. " part=" .. part:getId()
    local container = rates.containers > 0 and part:getItemContainer()
    if not state.partStarted then
        if rates.vehicles > 0 then agePart(vehicle, part, hour, rates.vehicles, state.armor, debug.vehicles and partTarget) end
        state.partStarted = true
        if container then state.contents = Containers.new(container) end
    end

    if state.contents then
        local cargoTarget = debug.containers and partTarget
        if not container or state.contents.stack[1].container ~= container then
            Debug.log("container aging", cargoTarget, "vehicle_container_changed")
        elseif not Containers.step(state.contents, hour, rates.containers, rates.canChance, cargoTarget) then
            return false
        end
    end
    state.part, state.partStarted, state.contents = state.part + 1, nil, nil
    return false
end

return M
