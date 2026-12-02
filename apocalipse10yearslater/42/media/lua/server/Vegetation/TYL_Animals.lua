local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local TYL_C = require("Core/TYL_Cache")

local TYL_DATA = Cfg.TYL_DATA
local TYL_ToString = U.TYL_ToString

local M = {}

local TYL_ValidAnimalDefs = nil

local function TYL_LogAnimalDefs(n)
    if TYL_C.animalDefsLogged then
        return
    end

    TYL_C.animalDefsLogged = true

    if n > 0 then
        if TYL_VERBOSE then print("TYL: animal scatter ready - " .. n .. " definitions") end
    else
        print("TYL: WARNING - no animal definitions available on this server, live animal scatter disabled")
    end
end

local function TYL_GetValidAnimalDefs()
    if TYL_ValidAnimalDefs ~= nil then
        return TYL_ValidAnimalDefs
    end

    TYL_ValidAnimalDefs = {}

    local okDefs, definitions = pcall(getAllAnimalsDefinitions)

    if not okDefs or not definitions or TYL_ToString(definitions) == "null" then
        TYL_LogAnimalDefs(0)
        return TYL_ValidAnimalDefs
    end

    local allowed = {}
    for _, name in ipairs(TYL_DATA.animalTypes or {}) do allowed[name] = true end

    local okSize, count = pcall(function() return definitions:size() end)
    if not okSize or type(count) ~= "number" then count = 0 end

    for index = 0, count - 1 do
        local okDef, def = pcall(function()
            return definitions:get(index)
        end)

        if okDef and def and TYL_ToString(def) ~= "null" then
            local getAnimalType = def.getAnimalType
            local getRandomBreed = def.getRandomBreed

            if getAnimalType and getRandomBreed then
                local okType, animalType = pcall(getAnimalType, def)
                local okBreed, breed = pcall(getRandomBreed, def)

                if
                    okType
                    and type(animalType) == "string"
                    and allowed[animalType]
                    and okBreed
                    and breed ~= nil
                    and TYL_ToString(breed) ~= "null"
                then
                    local resolves = true
                    if AnimalDefinitions and AnimalDefinitions.getDef then
                        local okLookup, found = pcall(AnimalDefinitions.getDef, animalType)
                        resolves = okLookup and found ~= nil and TYL_ToString(found) ~= "null"
                    end
                    if resolves then
                        allowed[animalType] = nil
                        TYL_ValidAnimalDefs[#TYL_ValidAnimalDefs + 1] = {
                            def = def,
                            animalType = animalType,
                        }
                    end
                end
            end
        end
    end

    TYL_LogAnimalDefs(#TYL_ValidAnimalDefs)

    return TYL_ValidAnimalDefs
end

M.TYL_GetValidAnimalDefs = TYL_GetValidAnimalDefs

return M
