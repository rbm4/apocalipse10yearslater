local Containers = require("Aging/Containers/TYL_ContainerAging")
local Generators = require("Aging/Objects/TYL_GeneratorAging")
local WorldItems = require("Aging/WorldItems/TYL_WorldItemAging")

local Debug = require("Aging/TYL_AgingDebug")

local M = {}

local phases = {
    {list = function(square) return square:getObjects() end,
        enabled = function(rates) return rates.containers > 0 or rates.generators > 0 end},
    {list = function(square) return square:getStaticMovingObjects() end,
        enabled = function(rates) return rates.containers > 0 end},
    {list = function(square) return square:getWorldObjects() end,
        enabled = function(rates) return rates.ground > 0 end},
}

function M.hasWork(square, rates)
    return (rates.ground > 0 and not square:getWorldObjects():isEmpty())
        or (rates.containers > 0 and not square:getStaticMovingObjects():isEmpty())
        or ((rates.containers > 0 or rates.generators > 0) and square:getObjects():size() > 1)
end

local function stepObject(object, state, hour, rates, debug)
    if state.container == nil then
        if state.phase == 1 and (rates.generators > 0 or debug.generators)
            and instanceof(object, "IsoGenerator") then
            local target = debug.generators and Debug.location(state.target)
            Generators.apply(object, hour, rates.generators, target)
        end
        state.container = 0
        return false
    end
    if rates.containers <= 0 or state.container >= object:getContainerCount() then return true end

    local container = object:getContainerByIndex(state.container)
    local target = debug.containers and string.format("%s object=%d slot=%d",
        Debug.location(state.target), state.index, state.container)
    if container then
        if not state.contents then state.contents = Containers.new(container) end
        if state.contents.stack[1].container == container then
            if not Containers.step(state.contents, hour, rates.containers, rates.canChance, target) then
                return false
            end
        else
            Debug.log("container aging", target, "container_changed")
        end
    elseif state.contents then
        Debug.log("container aging", target, "container_removed")
    end
    state.contents, state.container = nil, state.container + 1
    return false
end

function M.step(state, hour, cfg, canEdit, cell)
    local square = state.target
    local rates, debug = cfg.aging, cfg.decayDebug
    local allowed, reason
    if cell:getGridSquare(state.x, state.y, state.z) == square then
        allowed, reason = canEdit(square, cfg)
    else
        reason = "square_unloaded"
    end
    if not allowed or (not state.phase and not M.hasWork(square, rates)) then
        local decision = reason or "no_work_remaining"
        local target = string.format("%d,%d,%d", state.x, state.y, state.z)
        Debug.log("container aging", debug.containers and rates.containers > 0 and target, decision)
        Debug.log("ground item aging", debug.ground and rates.ground > 0 and target, decision)
        Debug.log("generator aging", debug.generators and rates.generators > 0 and target, decision)
        return true, false
    end
    state.phase = state.phase or 1
    local phase = phases[state.phase]
    if not phase then return true, true end
    if not phase.enabled(rates) then
        state.phase, state.index, state.object, state.container, state.contents = state.phase + 1, nil, nil, nil, nil
        return false
    end

    local list = phase.list(square)
    local index = math.min(state.index or list:size() - 1, list:size() - 1)
    if index < 0 then
        state.phase, state.index, state.object, state.container, state.contents = state.phase + 1, nil, nil, nil, nil
        return false
    end

    local object = list:get(index)
    if state.object ~= object then
        state.object, state.container, state.contents, state.world = object, nil, nil, {}
    end
    state.index = index
    local done
    if state.phase == 3 then
        local location = (debug.ground or debug.containers)
            and string.format("%s groundObject=%d", Debug.location(square), index)
        done = WorldItems.step(object, state.world, hour, rates.ground, rates.canChance,
            debug.ground and location, debug.containers and location)
    elseif state.phase == 1 or instanceof(object, "IsoDeadBody") then
        done = stepObject(object, state, hour, rates, debug)
    else
        done = true
    end
    if done then state.index, state.object = index - 1, nil end
    return false
end

return M
