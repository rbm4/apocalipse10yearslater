local NativeSync = require("Core/TYL_NativeSync")
local BPLib = require("ApocalipseBR_BPLib")
local C = require("Core/TYL_Cache")
local Data = require("Core/TYL_Data")
local Progress = require("Core/TYL_DecayProgress")
local MP = require("Core/TYL_Multiplayer")
local Rules = require("Core/TYL_Ruleset")
local U = require("Core/TYL_Utils")
local Blend = require("Vegetation/TYL_VegetationBlend")

local M = {}
local jobs = BPLib.Jobs.forMod("apocalipse10yearslater")
local DECAY_INTERVAL = 10
local TRACE_INTERVAL = 300
local CANDIDATE_PROBES = 16
local DECAY_QUEUE_CAP = 2
local MIN_PLAYER_DISTANCE = 12
local SIGHT_RADIUS = 96

local decayTickets = {}
local blendTicket
local pruneRequested = false
local playerCursor = 0
local nextTraceTick = 0

local function inRange(box, x, y, z, cfg)
    local radius = math.floor(cfg.optimization.radius)
    local player = box.player
    return math.abs(x - math.floor(player:getX())) <= radius
        and math.abs(y - math.floor(player:getY())) <= radius
        and math.abs(z - math.floor(player:getZ())) <= cfg.verticalRadius
end

local function outsidePlayerView(x, y, z)
    for i = 1, C.boxCount do
        local player = C.boxList[i].player
        local px = math.floor(player:getX())
        local py = math.floor(player:getY())
        local pz = math.floor(player:getZ())
        local distance = math.max(math.abs(px - x), math.abs(py - y))
        if distance < MIN_PLAYER_DISTANCE then return false end
        if distance <= SIGHT_RADIUS then
            local result = LosUtil.lineClear(C.cell, px, py, pz, x, y, z, false)
            if tostring(result) ~= "Blocked" then return false end
        end
    end
    return true
end

local function playerBox(player)
    for i = 1, C.boxCount do
        if C.boxList[i].player == player then return C.boxList[i] end
    end
end

local function active(ticket)
    return ticket and (ticket.status == "pending" or ticket.status == "running")
end

local function sampleTrace(cfg)
    if not cfg.perfLog or C.tick < nextTraceTick then return false end
    nextTraceTick = C.tick + TRACE_INTERVAL
    return true
end

local function traceJob(state, details)
    print(string.format("[TYL decay] tick=%d job=%d square=%d,%d,%d %s",
        C.tick, state.ticket.sequence, state.x, state.y, state.z, details))
end

local function traceSkipped(cfg, reason)
    if sampleTrace(cfg) then
        print(string.format("[TYL decay] tick=%d queue=%d/%d skipped (%s)",
            C.tick, #decayTickets, DECAY_QUEUE_CAP, reason))
    end
end

local function yieldJob(state, reason)
    if state.yields then
        state.yields = state.yields + 1
        if state.yields == 1 then traceJob(state, "yield (" .. reason .. ")") end
    end
    return false
end

local function finishJob(state, outcome)
    if state.yields then
        local edits = 0
        for _ in pairs(state.edited) do edits = edits + 1 end
        traceJob(state, string.format("%s yields=%d editedSquares=%d", outcome, state.yields, edits))
    end
    return true
end

local function decayStep(state, overBudget)
    if isClient() then return true end
    if overBudget() then return yieldJob(state, "BPLib budget") end

    local x, y, z = state.x, state.y, state.z
    local box = playerBox(state.player)
    if isServer() and getPlayerByOnlineID(state.player:getOnlineID()) ~= state.player then
        return finishJob(state, "deferred (player left)")
    end
    local cfg = Data.TYL_GetConfig()
    local square = C.cell and C.cell:getGridSquare(x, y, z)
    if not cfg or cfg._sbxPending or not box or not square or not inRange(box, x, y, z, cfg)
        or not outsidePlayerView(x, y, z) then
        return finishJob(state, "deferred (square no longer eligible)")
    end

    local started = U.TYL_NowMs()
    C.decayCanEdit = function(targetX, targetY, targetZ)
        if targetX == x and targetY == y and targetZ == z then return true end
        return outsidePlayerView(targetX, targetY, targetZ)
    end
    C.decayFootprint = state.edited
    local ok, finished = pcall(NativeSync.batch, Rules.TYL_DecayStep, square, cfg, state)
    C.decayFootprint = nil
    C.decayCanEdit = nil
    U.TYL_ClearTickCaches()

    C.lastGenMs = U.TYL_NowMs() - started
    if not ok then
        finishJob(state, "failed")
        error(finished, 0)
    end
    if not finished then return yieldJob(state, "stage checkpoint") end
    if state.yields and Progress.read(square) ~= Progress.COMPLETE then
        return finishJob(state, "deferred (stage failure)")
    end
    return finishJob(state, "complete")
end

local function scheduleDecay(cfg)
    if C.boxCount == 0 then
        playerCursor = 0
        return
    end
    for i = #decayTickets, 1, -1 do
        if not active(decayTickets[i].ticket) then table.remove(decayTickets, i) end
    end
    if #decayTickets >= DECAY_QUEUE_CAP then
        traceSkipped(cfg, "decay queue full")
        return
    end
    playerCursor = playerCursor % C.boxCount + 1

    local box = C.boxList[playerCursor]
    local radius = math.floor(cfg.optimization.radius)
    local minZ = math.max(Data.TYL_DATA.MIN_Z, box.playerZ - cfg.verticalRadius)
    local maxZ = math.min(Data.TYL_DATA.MAX_Z, box.playerZ + cfg.verticalRadius)
    if radius < MIN_PLAYER_DISTANCE or minZ > maxZ then
        traceSkipped(cfg, "empty candidate range")
        return
    end

    for _ = 1, CANDIDATE_PROBES do
        local x = box.px + ZombRand(-radius, radius + 1)
        local y = box.py + ZombRand(-radius, radius + 1)
        local z = ZombRand(minZ, maxZ + 1)
        local square = C.cell:getGridSquare(x, y, z)
        local stamp = square and Progress.read(square)
        if square and stamp ~= Progress.COMPLETE and (stamp or square:getFloor()) then
            local pending = false
            for i = 1, #decayTickets do
                local state = decayTickets[i]
                if state.x == x and state.y == y and state.z == z then pending = true; break end
            end
            if not pending and outsidePlayerView(x, y, z) then
                local state = {x = x, y = y, z = z, player = box.player, edited = {}}
                local ticket, reason = jobs.start(decayStep, state)
                if not ticket then
                    traceSkipped(cfg, reason or "BPLib rejected the job")
                    return
                end
                state.ticket = ticket
                decayTickets[#decayTickets + 1] = state
                if sampleTrace(cfg) then
                    state.yields = 0
                    traceJob(state, string.format("queued by OnTick queue=%d/%d player=%d/%d completedStages=%d",
                        #decayTickets, DECAY_QUEUE_CAP, playerCursor, C.boxCount, Progress.lastStage(stamp)))
                end
                return
            end
        end
    end
    traceSkipped(cfg, "no eligible square")
end

local function maintainWorld()
    if isClient() or C.boxCount == 0 then return end
    local cfg = Data.TYL_GetConfig()
    if not cfg or not C.cell then return end
    local prune = pruneRequested
    pruneRequested = false
    C.decayCanEdit = outsidePlayerView
    local ok, err = pcall(NativeSync.batch, function()
        if Blend.TYL_B_HasQueued() then Blend.TYL_B_DrainTick(cfg, 1, false, 0) end
        if prune and cfg.blendEnabled then Blend.TYL_B_PruneDeferred(true) end
        if (C.holdN or 0) > 0 then U.TYL_HoldTick() end
    end)
    C.decayCanEdit = nil
    U.TYL_ClearTickCaches()
    if not ok then error(err, 0) end
end

function M.TYL_Tick()
    if isClient() then return end

    C.tick = C.tick + 1
    C.cell = C.apiCell()
    if not C.cell or not C.gmdReady then return end
    if C.tick % DECAY_INTERVAL == 0 then
        MP.TYL_UpdatePlayerBoxes()
        local cfg = Data.TYL_GetConfig()
        if cfg and not cfg._sbxPending then scheduleDecay(cfg) end
    end

    if C.boxCount == 0 then return end
    if C.tick % 300 == 0 then pruneRequested = true end
    if not active(blendTicket) and (pruneRequested or Blend.TYL_B_HasQueued() or (C.holdN or 0) > 0) then
        blendTicket = jobs.defer(maintainWorld)
    end
end

function TYL_Stats()
    return C.stats
end

return M
