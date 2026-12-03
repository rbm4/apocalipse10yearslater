local Scheduler = require("Core/TYL_Scheduler")
local U = require("Core/TYL_Utils")

local M = {}
local DATA_KEY = "TYLRegionDecayV1"
local CELL_WIDTH = 64
local CHUNK_WIDTH = 8
local CHUNKS_PER_SIDE = CELL_WIDTH / CHUNK_WIDTH
local CHUNKS_PER_CELL = CHUNKS_PER_SIDE * CHUNKS_PER_SIDE
local META_CELL_WIDTH = 256
local CELL_SCAN_LIMIT = 128
local LOAD_TIMEOUT_MS = 30000
local RETRY_MS = 30000
local IDLE_POLL_MS = 1000

local source, regions, done
local regionIndex, nextX, nextY
local current, deferred, hasDeferred, announcedComplete
local nextPoll = 0
local warnedMissingBridge = false

local function log(message)
    print("[TYL region decay] " .. message)
end

local function customRegions(zones)
    local minX = getCellMinX() * META_CELL_WIDTH
    local minY = getCellMinY() * META_CELL_WIDTH
    local maxX = (getCellMaxX() + 1) * META_CELL_WIDTH - 1
    local maxY = (getCellMaxY() + 1) * META_CELL_WIDTH - 1
    local result = {}
    for _, zone in ipairs(zones) do
        if zone.enabled and type(zone.id) == "string" and not zone.id:match("^AutoSafeZone_%d+$")
            and type(zone.x1) == "number" and type(zone.y1) == "number"
            and type(zone.x2) == "number" and type(zone.y2) == "number" then
            local x1 = math.max(minX, math.min(zone.x1, zone.x2))
            local y1 = math.max(minY, math.min(zone.y1, zone.y2))
            local x2 = math.min(maxX, math.max(zone.x1, zone.x2))
            local y2 = math.min(maxY, math.max(zone.y1, zone.y2))
            if x1 <= x2 and y1 <= y2 then
                result[#result + 1] = {
                    minX = math.floor(x1 / CELL_WIDTH), maxX = math.floor(x2 / CELL_WIDTH),
                    minY = math.floor(y1 / CELL_WIDTH), maxY = math.floor(y2 / CELL_WIDTH),
                    minChunkX = math.floor(x1 / CHUNK_WIDTH), maxChunkX = math.floor(x2 / CHUNK_WIDTH),
                    minChunkY = math.floor(y1 / CHUNK_WIDTH), maxChunkY = math.floor(y2 / CHUNK_WIDTH),
                }
            end
        end
    end
    return result
end

local function resetCursor()
    regionIndex, nextX, nextY = 1, nil, nil
    deferred, hasDeferred = {}, false
end

local function cellCoverage(x, y)
    local chunks, indices = {}, {}
    local originX, originY = x * CHUNKS_PER_SIDE, y * CHUNKS_PER_SIDE
    for _, region in ipairs(regions) do
        if x >= region.minX and x <= region.maxX and y >= region.minY and y <= region.maxY then
            local minX = math.max(0, region.minChunkX - originX)
            local maxX = math.min(CHUNKS_PER_SIDE - 1, region.maxChunkX - originX)
            local minY = math.max(0, region.minChunkY - originY)
            local maxY = math.min(CHUNKS_PER_SIDE - 1, region.maxChunkY - originY)
            for cy = minY, maxY do
                for cx = minX, maxX do chunks[cy * CHUNKS_PER_SIDE + cx] = true end
            end
        end
    end
    for index = 0, CHUNKS_PER_CELL - 1 do
        if chunks[index] then indices[#indices + 1] = index end
    end
    local function allowsEdit(targetX, targetY)
        local cx = math.floor(targetX / CHUNK_WIDTH) - originX
        local cy = math.floor(targetY / CHUNK_WIDTH) - originY
        return cx >= 0 and cx < CHUNKS_PER_SIDE and cy >= 0 and cy < CHUNKS_PER_SIDE
            and chunks[cy * CHUNKS_PER_SIDE + cx] == true
    end
    return indices, table.concat(indices, ","), allowsEdit
end

local function nextCell(now)
    for _ = 1, CELL_SCAN_LIMIT do
        local region = regions[regionIndex]
        if not region then
            if hasDeferred then
                resetCursor()
                nextPoll = now + RETRY_MS
            else
                if not announcedComplete and #regions > 0 then log("Custom region sweep complete") end
                announcedComplete = true
                nextPoll = now + IDLE_POLL_MS
            end
            return
        end

        local x, y = nextX or region.minX, nextY or region.minY
        nextX, nextY = x + 1, y
        if nextX > region.maxX then nextX, nextY = region.minX, y + 1 end
        if nextY > region.maxY then regionIndex, nextX, nextY = regionIndex + 1, nil, nil end

        local key = tostring(x) .. ":" .. tostring(y)
        if not deferred[key] then
            local chunks, coverage, allowsEdit = cellCoverage(x, y)
            if done[key] ~= coverage then
                return {x = x, y = y, key = key, chunks = chunks, coverage = coverage,
                    allowsEdit = allowsEdit}
            end
        end
    end
end

local function noBudget()
    return false
end

local function decayChunk(chunk, x, y, cfg, allowsEdit, classifiedBuildings)
    local complete = true
    for z = chunk:getMinLevel(), chunk:getMaxLevel() do
        for localY = 0, CHUNK_WIDTH - 1 do
            for localX = 0, CHUNK_WIDTH - 1 do
                local square = chunk:getGridSquare(localX, localY, z)
                if square and square:getFloor() then
                    local state = {x = x + localX, y = y + localY, z = z, edited = {},
                        sweepAllowsEdit = allowsEdit, classifiedBuildings = classifiedBuildings, skipAnimalSpawns = true}
                    local result
                    repeat
                        result = Scheduler.TYL_DecayRegionSquare(state, cfg, noBudget)
                    until result
                    if result == "retry" then complete = false end
                end
            end
        end
    end
    return complete
end

local function decayCell(cell, cfg, work)
    local complete = true
    local classifiedBuildings = {}
    for _, index in ipairs(work.chunks) do
        local x = work.x * CELL_WIDTH + (index % CHUNKS_PER_SIDE) * CHUNK_WIDTH
        local y = work.y * CELL_WIDTH + math.floor(index / CHUNKS_PER_SIDE) * CHUNK_WIDTH
        local chunk = cell:getChunkForGridSquare(x, y, 0)
        if chunk and not decayChunk(chunk, x, y, cfg, work.allowsEdit, classifiedBuildings) then
            complete = false
        end
    end
    return complete
end

local function retryCurrent(reason)
    log("Will retry cell " .. current.key .. " (" .. reason .. ")")
    deferred[current.key], hasDeferred, current = true, true, nil
end

local function tick(now)
    if getOnlinePlayers():size() > 0 then
        if current then current.loadStarted = nil end
        nextPoll = now + IDLE_POLL_MS
        return
    end

    local server = RegionManager and RegionManager.Server
    local key = RegionManager and RegionManager.Config and RegionManager.Config.MODDATA_KEY
    local data = server and key and ModData.get(key)
    local zones = data and data.zones
    if not zones then
        nextPoll = now + IDLE_POLL_MS
        return
    end

    local cell, cfg = Scheduler.TYL_PrepareRegionDecay()
    if not cell then
        nextPoll = now + IDLE_POLL_MS
        return
    end
    if zones ~= source then
        local saved = ModData.getOrCreate(DATA_KEY)
        source, regions, done, current = zones, customRegions(zones), saved, nil
        announcedComplete = false
        resetCursor()
    end
    if #regions == 0 or announcedComplete then
        nextPoll = now + IDLE_POLL_MS
        return
    end

    if not ApocBRLobbyStreaming or not ApocBRLobbyStreaming.keepCellLoaded then
        if not warnedMissingBridge then log("ApocBRLobbyStreaming is required to load server cells") end
        warnedMissingBridge = true
        nextPoll = now + IDLE_POLL_MS
        return
    end

    current = current or nextCell(now)
    if not current then return end
    local work = current
    local status = ApocBRLobbyStreaming.keepCellLoaded(work.x * CELL_WIDTH, work.y * CELL_WIDTH)
    if status == 0 then
        work.loadStarted = work.loadStarted or now
        if now - work.loadStarted >= LOAD_TIMEOUT_MS then retryCurrent("load timed out") end
    elseif status < 0 then
        -- The bridge reserves -1,-1, which vanilla uses as its loader sentinel.
        if work.x == -1 and work.y == -1 then
            log("Skipping the server's reserved cell " .. work.key)
            current = nil
        else
            retryCurrent("streaming bridge rejected the cell")
        end
    else
        -- preupdate has integrated the cell. Finish all its selected chunks before moving on.
        if decayCell(cell, cfg, work) then
            done[work.key], current = work.coverage, nil
        else
            retryCurrent("unfinished square decay")
        end
    end
end

function M.TYL_TickRegionDecay()
    local now = U.TYL_NowMs()
    if now < nextPoll then return end
    local ok, err = pcall(tick, now)
    if not ok then
        if current then retryCurrent(tostring(err)) else log(tostring(err)) end
        nextPoll = now + RETRY_MS
    end
end

function M.TYL_PauseRegionDecay()
    if current then current.loadStarted = nil end
    nextPoll = 0
end

function M.TYL_HandlesLoadedSquare(x, y)
    return current and math.floor(x / CELL_WIDTH) == current.x and math.floor(y / CELL_WIDTH) == current.y
        and getOnlinePlayers():size() == 0
end

return M
