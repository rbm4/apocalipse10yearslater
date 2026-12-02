local TYL_C = require("Core/TYL_Cache")

local TYL_ToNumber = tonumber

local M = {}

local TYL_OPTIMIZATION = {
    [1] = {
        name = "Potato",
        radius = 25,
        trees = true,
        bushes = true,
        grass = true,
        blend = false,
        vines = false,
        vineNeighbor = false,
        cracks = false,
        walls = false,
        roofs = false,
        generic = false,
        stories = false,
        barricades = false,
        animals = false,
        overgrowth = false,
    },

    [2] = {
        name = "Low-end",
        radius = 50,
        trees = true,
        bushes = true,
        grass = true,
        blend = true,
        vines = true,
        vineNeighbor = false,
        cracks = false,
        walls = false,
        roofs = false,
        generic = false,
        stories = false,
        barricades = false,
        animals = false,
        overgrowth = false,
    },

    [3] = {
        name = "Mid-range",
        radius = 65,
        trees = true,
        bushes = true,
        grass = true,
        blend = true,
        vines = true,
        vineNeighbor = true,
        cracks = true,
        walls = true,
        roofs = false,
        generic = false,
        stories = false,
        barricades = true,
        animals = false,
        overgrowth = true,
    },

    [4] = {
        name = "High-end",
        radius = 80,
        trees = true,
        bushes = true,
        grass = true,
        blend = true,
        vines = true,
        vineNeighbor = true,
        cracks = true,
        walls = true,
        roofs = true,
        generic = true,
        stories = true,
        barricades = true,
        animals = true,
        overgrowth = true,
    },

    [5] = {
        name = "NASA",
        radius = 160,
        trees = true,
        bushes = true,
        grass = true,
        blend = true,
        vines = true,
        vineNeighbor = true,
        cracks = true,
        walls = true,
        roofs = true,
        generic = true,
        stories = true,
        barricades = true,
        animals = true,
        overgrowth = true,
    },
}

local function TYL_GetSandboxValue(sandbox, name, default)
    local option = sandbox:getOptionByName(name)

    if option then
        local value = option:getValue()

        if value ~= nil then
            return value
        end
    end

    return default
end

local function TYL_GetOptimizationLevel(sandbox)
    local value = TYL_ToNumber(TYL_GetSandboxValue(sandbox, "TYL.optimizationPreset", 4)) or 4

    if value < 1 or value > 5 then
        value = 4
    end

    return value
end

local function TYL_GetOptimizationConfig(level)
    return TYL_OPTIMIZATION[level] or TYL_OPTIMIZATION[4]
end

local function TYL_IsXYInRange(x, y, radius)
    radius = TYL_ToNumber(radius) or 0

    if radius <= 0 then
        return true
    end

    local boxes = TYL_C.boxList

    for i = 1, TYL_C.boxCount do
        local box = boxes[i]

        if x >= box.minX and x <= box.maxX and y >= box.minY and y <= box.maxY then
            return true
        end
    end

    return false
end

local function TYL_IsSquareInRange(square, radius)
    if not square then
        return false
    end

    radius = TYL_ToNumber(radius) or 0

    if radius <= 0 then
        return true
    end

    local squareX = square:getX()
    local squareY = square:getY()

    local boxes = TYL_C.boxList

    for i = 1, TYL_C.boxCount do
        local box = boxes[i]

        if squareX >= box.minX and squareX <= box.maxX and squareY >= box.minY and squareY <= box.maxY then
            return true
        end
    end

    return false
end

M.TYL_GetOptimizationConfig = TYL_GetOptimizationConfig
M.TYL_GetOptimizationLevel = TYL_GetOptimizationLevel
M.TYL_GetSandboxValue = TYL_GetSandboxValue
M.TYL_IsSquareInRange = TYL_IsSquareInRange
M.TYL_IsXYInRange = TYL_IsXYInRange

return M
