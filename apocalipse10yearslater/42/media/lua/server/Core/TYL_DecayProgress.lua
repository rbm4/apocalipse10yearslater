local M = {}
local SQUARE_TAG = "TYLD1"
local FALLBACK_TAG = "TYL_DecayUnserializedV1"
local STAGE_BASE = string.byte("A") - 1

M.LEGACY_COMPLETE = "~"
M.COMPLETE = "!"

local function fallbackKey(square)
    return square:getX() .. ":" .. square:getY() .. ":" .. square:getZ()
end

local function validStamp(stamp)
    return stamp == M.COMPLETE or stamp == M.LEGACY_COMPLETE
        or (type(stamp) == "string" and #stamp == 1 and stamp >= "A" and stamp <= "Z")
end

function M.read(square)
    if square:hasModData() then
        local stamp = square:getModData()[SQUARE_TAG]
        if validStamp(stamp) then return stamp end
    end
    if square:getZ() ~= 0 then
        local fallback = ModData.get(FALLBACK_TAG)
        local stamp = fallback and fallback[fallbackKey(square)]
        if validStamp(stamp) then return stamp end
    end
end

function M.lastStage(stamp)
    return stamp and string.byte(stamp) - STAGE_BASE or 0
end

local function write(square, stamp)
    if square:shouldSave() then
        square:getModData()[SQUARE_TAG] = stamp
        if square:getZ() ~= 0 then
            local fallback = ModData.get(FALLBACK_TAG)
            if fallback then fallback[fallbackKey(square)] = nil end
        end
    else
        ModData.getOrCreate(FALLBACK_TAG)[fallbackKey(square)] = stamp
        if square:hasModData() then square:getModData()[SQUARE_TAG] = nil end
    end
end

function M.writeStage(square, stage)
    write(square, string.char(STAGE_BASE + stage))
end

function M.finish(square)
    write(square, M.COMPLETE)
end

-- Move the stamp when a non-ground square loses its last object or gains one again.
function M.preserve(square)
    if square:shouldSave() then
        local fallback = ModData.get(FALLBACK_TAG)
        local key = fallback and fallbackKey(square)
        local stamp = key and fallback[key]
        if stamp then
            if validStamp(stamp) then
                local data = square:getModData()
                if not validStamp(data[SQUARE_TAG]) then data[SQUARE_TAG] = stamp end
            end
            fallback[key] = nil
        end
        return
    end
    local stamp = square:hasModData() and square:getModData()[SQUARE_TAG]
    if validStamp(stamp) then write(square, stamp) end
end

return M
