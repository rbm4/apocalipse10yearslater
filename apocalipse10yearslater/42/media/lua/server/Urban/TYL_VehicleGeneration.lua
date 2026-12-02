local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")

local TYL_DATA = Cfg.TYL_DATA
local TYL_Random = U.TYL_Random
local TYL_RandomElement = U.TYL_RandomElement
local TYL_RandomFloat = U.TYL_RandomFloat
local TYL_ToString = U.TYL_ToString
local random_instance = U.random_instance
local TYL_C = require("Core/TYL_Cache")

local M = {}

local function TYL_SpawnVehicleNow(j)
    local cell = TYL_C.cell
    local square = cell and cell:getGridSquare(j.x, j.y, j.z)
    if not square then
        TYL_C.stats.heavyUnloaded = (TYL_C.stats.heavyUnloaded or 0) + 1
        return
    end
    local vehicle = addVehicleDebug(j.vtype, IsoDirections[j.vdir], nil, square)
    if vehicle then
        vehicle:setRust(1.0)
        local sides, blood = TYL_DATA.vehiculeSide, j.blood
        if sides and blood then
            for i = 1, #sides do
                local side = sides[i]
                if side and blood[i] then
                    vehicle:setBloodIntensity(side, blood[i])
                end
            end
        end
    end
end
TYL_C.heavyRun = TYL_C.heavyRun or {}
TYL_C.heavyRun.vehicle = TYL_SpawnVehicleNow

local function TYL_ProcessSquareVehicles(square, cfg, x, y, z)
    if not square or not cfg then
        return
    end

    if cfg.vehiclePercentage >= TYL_Random(random_instance, 1, 1001) then
        if TYL_Random(random_instance, 1, 5) == 2 then
            local vehicleType = TYL_RandomElement(TYL_DATA.vehicleList)
            local vehicleDirection = TYL_RandomElement(TYL_DATA.vehicleDirList)

            if vehicleType and vehicleDirection then
                local blood = {}
                if TYL_DATA.vehiculeSide then
                    for i = 1, #TYL_DATA.vehiculeSide do
                        blood[i] = TYL_RandomFloat(random_instance, 0.0, 1.0)
                    end
                end
                TYL_C.HeavyPush({ kind = "vehicle", x = x or square:getX(), y = y or square:getY(),
                    z = z or square:getZ(), vtype = TYL_ToString(vehicleType), vdir = vehicleDirection, blood = blood })
            end
        end
    end
end

M.TYL_ProcessSquareVehicles = TYL_ProcessSquareVehicles

return M
