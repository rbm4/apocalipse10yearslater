local M = {}
local pending
local snapshot = false

function M.isSnapshot()
    return snapshot
end

function M.withSnapshot(fn)
    local previous = snapshot
    snapshot = true
    local ok, err = pcall(fn)
    snapshot = previous
    if not ok then error(err, 0) end
end

local function sendSprite(obj, square)
    if obj:getSquare() == square and obj:getObjectIndex() >= 0 then
        obj:transmitUpdatedSpriteToClients()
    end
end

local function flushSprites(square, objects)
    for obj in pairs(objects) do
        local ok, err = pcall(sendSprite, obj, square)
        if not ok then print("TYL: native sprite update failed: " .. tostring(err)) end
    end
end

function M.sprite(obj)
    if snapshot or not isServer() then return end
    local square = obj:getSquare()
    if not square then return end

    if pending then
        local objects = pending.sprites[square]
        if not objects then
            objects = {}
            pending.sprites[square] = objects
        end
        objects[obj] = true
    else
        sendSprite(obj, square)
    end
end

function M.squareData(square)
    if snapshot or not isServer() then return end
    if pending then
        pending.squareData[square] = true
    else
        square:transmitModdata()
    end
end

-- Finish sprite edits before a native add or removal shifts object indices.
function M.flushSquare(square)
    if snapshot then return end
    local objects = pending and pending.sprites[square]
    if not objects then return end
    pending.sprites[square] = nil
    flushSprites(square, objects)
end

-- Flush on both success and failure. Each batch ends before the worker yields to BPLib.
function M.batch(fn, ...)
    if snapshot or not isServer() or pending then return fn(...) end

    local batch = {sprites = {}, squareData = {}}
    pending = batch
    local ok, result = pcall(fn, ...)
    pending = nil
    for square, objects in pairs(batch.sprites) do flushSprites(square, objects) end
    for square in pairs(batch.squareData) do
        local sent, err = pcall(square.transmitModdata, square)
        if not sent then print("TYL: native square metadata update failed: " .. tostring(err)) end
    end
    if not ok then error(result, 0) end
    return result
end

return M
