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
local TRACE_INTERVAL_MS = 10000
local CANDIDATE_PROBES = 16
local DECAY_QUEUE_CAP = 2
local MIN_PLAYER_DISTANCE = 12
local SIGHT_RADIUS = 96

local decayTickets = {}
local blendTicket
local pruneRequested = false
local playerCursor = 0
local trace
local nextTraceMs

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
        if distance < MIN_PLAYER_DISTANCE then return false, "near_player" end
        if distance <= SIGHT_RADIUS then
            local result = LosUtil.lineClear(C.cell, px, py, pz, x, y, z, false)
            if tostring(result) ~= "Blocked" then return false, "in_player_view" end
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

local function newTrace()
    return {counts = {}, stages = {}, maxStageMs = -1, maxMaintenanceMs = 0}
end

local function countTrace(key)
    if trace then trace.counts[key] = (trace.counts[key] or 0) + 1 end
end

local function flushTrace(now)
    if now < nextTraceMs then return end
    nextTraceMs = now + TRACE_INTERVAL_MS

    local fields = {}
    for key, value in pairs(trace.counts) do fields[#fields + 1] = key .. "=" .. value end
    for name, stage in pairs(trace.stages) do
        fields[#fields + 1] = string.format("stage.%s[finished=%d disabled=%d failed=%d editedSquares=%d maxMs=%.1f]",
            name, stage.finished, stage.disabled, stage.failed, stage.edits, stage.maxMs)
    end
    table.sort(fields)
    local pending = 0
    for i = 1, #decayTickets do
        if active(decayTickets[i].ticket) then pending = pending + 1 end
    end
    fields[#fields + 1] = string.format("pending=%d maintenanceMaxMs=%.1f", pending, trace.maxMaintenanceMs)
    if trace.lastComplete then fields[#fields + 1] = "lastComplete=" .. trace.lastComplete end
    if trace.slowestStage then fields[#fields + 1] = "slowestStage=" .. trace.slowestStage end
    print("[TYL decay] " .. table.concat(fields, " "))
    trace = newTrace()
end

local function editedSquareCount(footprint)
    local count = 0
    for _ in pairs(footprint) do count = count + 1 end
    return count
end

local function recordStage(state, stageEdits, elapsedMs)
    local name, result = state.stageName, state.stageResult
    if name then
        local stage = trace.stages[name]
        if not stage then
            stage = {finished = 0, disabled = 0, failed = 0, edits = 0, maxMs = 0}
            trace.stages[name] = stage
        end
        local edits = editedSquareCount(stageEdits)
        stage[result] = stage[result] + 1
        stage.edits = stage.edits + edits
        stage.maxMs = math.max(stage.maxMs, elapsedMs)
        if elapsedMs > trace.maxStageMs then
            trace.maxStageMs = elapsedMs
            trace.slowestStage = string.format("%s/%.1fms/ticket:%d/square:%d,%d,%d/editedSquares:%d",
                name, elapsedMs, state.ticket.sequence, state.x, state.y, state.z, edits)
        end
    end
    if state.markedComplete then
        countTrace("tilesMarkedComplete")
        local edits = editedSquareCount(state.edited)
        countTrace(edits > 0 and "tilesWithJobEdits" or "tilesWithoutJobEdits")
        trace.lastComplete = string.format("%d,%d,%d/ticket:%d/editedSquares:%d",
            state.x, state.y, state.z, state.ticket.sequence, edits)
    end
end

local function finishJob(outcome)
    countTrace(outcome)
    return true
end

local function decayStep(state, overBudget)
    if not state.started then
        state.started = true
        countTrace("jobsStarted")
    end
    if isClient() then return finishJob("jobExit.client") end
    if overBudget() then
        countTrace("jobYield.budget")
        return false
    end

    local x, y, z = state.x, state.y, state.z
    local box = playerBox(state.player)
    if isServer() and getPlayerByOnlineID(state.player:getOnlineID()) ~= state.player then
        return finishJob("jobExit.player_left")
    end
    local cfg = Data.TYL_GetConfig()
    if not cfg then return finishJob("jobExit.no_config") end
    if cfg._sbxPending then return finishJob("jobExit.sandbox_pending") end
    if not box then return finishJob("jobExit.no_player_box") end
    if not C.cell then return finishJob("jobExit.no_cell") end
    local square = C.cell:getGridSquare(x, y, z)
    if not square then return finishJob("jobExit.square_unloaded") end
    if not inRange(box, x, y, z, cfg) then return finishJob("jobExit.out_of_range") end
    local outside, reason = outsidePlayerView(x, y, z)
    if not outside then return finishJob("jobExit." .. reason) end

    local started = U.TYL_NowMs()
    C.decayCanEdit = function(targetX, targetY, targetZ)
        if targetX == x and targetY == y and targetZ == z then return true end
        return outsidePlayerView(targetX, targetY, targetZ)
    end
    local stageEdits
    if trace then
        stageEdits = {}
        state.stageName, state.stageResult, state.markedComplete, state.alreadyComplete = nil, nil, nil, nil
    end
    C.decayFootprint = state.edited
    C.decayStageEdits = stageEdits
    local ok, finished = pcall(NativeSync.batch, Rules.TYL_DecayStep, square, cfg, state)
    C.decayStageEdits = nil
    C.decayFootprint = nil
    C.decayCanEdit = nil
    U.TYL_ClearTickCaches()

    C.lastGenMs = U.TYL_NowMs() - started
    if stageEdits then recordStage(state, stageEdits, C.lastGenMs) end
    if not ok then
        countTrace("jobExit.error")
        error(finished, 0)
    end
    if not finished then
        countTrace("jobYield.stage_checkpoint")
        return false
    end
    if stageEdits then
        if state.markedComplete then return finishJob("jobsCompleted") end
        if state.alreadyComplete then return finishJob("jobExit.already_complete") end
        return finishJob("jobExit.stage_failed")
    end
    return true
end

local function scheduleDecay(cfg)
    if C.boxCount == 0 then
        playerCursor = 0
        countTrace("scheduleSkip.no_players")
        return
    end
    for i = #decayTickets, 1, -1 do
        local ticket = decayTickets[i].ticket
        if not active(ticket) then
            if ticket.status == "cancelled" then countTrace("jobExit.cancelled") end
            table.remove(decayTickets, i)
        end
    end
    if #decayTickets >= DECAY_QUEUE_CAP then
        countTrace("scheduleSkip.decay_queue_full")
        return
    end
    playerCursor = playerCursor % C.boxCount + 1

    local box = C.boxList[playerCursor]
    local radius = math.floor(cfg.optimization.radius)
    local minZ = math.max(Data.TYL_DATA.MIN_Z, box.playerZ - cfg.verticalRadius)
    local maxZ = math.min(Data.TYL_DATA.MAX_Z, box.playerZ + cfg.verticalRadius)
    if radius < MIN_PLAYER_DISTANCE or minZ > maxZ then
        countTrace("scheduleSkip.empty_range")
        return
    end

    for _ = 1, CANDIDATE_PROBES do
        local x = box.px + ZombRand(-radius, radius + 1)
        local y = box.py + ZombRand(-radius, radius + 1)
        local z = ZombRand(minZ, maxZ + 1)
        local square = C.cell:getGridSquare(x, y, z)
        local stamp = square and Progress.read(square)
        if not square then
            countTrace("probeSkip.square_unloaded")
        elseif stamp == Progress.COMPLETE then
            countTrace("probeSkip.already_complete")
        elseif not square:getFloor() then
            countTrace("probeSkip.no_floor")
        else
            local pending = false
            for i = 1, #decayTickets do
                local state = decayTickets[i]
                if state.x == x and state.y == y and state.z == z then pending = true; break end
            end
            if pending then
                countTrace("probeSkip.already_queued")
            else
                local outside, reason = outsidePlayerView(x, y, z)
                if outside then
                    local state = {x = x, y = y, z = z, player = box.player, edited = {}}
                    local ticket, rejected = jobs.start(decayStep, state)
                    if not ticket then
                        countTrace("scheduleSkip.bplib_" .. string.gsub(rejected or "rejected", " ", "_"))
                        return
                    end
                    state.ticket = ticket
                    decayTickets[#decayTickets + 1] = state
                    countTrace("jobsQueued")
                    if stamp then countTrace("jobsQueuedWithProgress") end
                    return
                end
                countTrace("probeSkip." .. reason)
            end
        end
    end
    countTrace("scheduleSkip.no_eligible_square")
end

local function maintainWorld()
    if isClient() then countTrace("maintenanceExit.client"); return end
    if C.boxCount == 0 then countTrace("maintenanceExit.no_players"); return end
    local cfg = Data.TYL_GetConfig()
    if not cfg then countTrace("maintenanceExit.no_config"); return end
    if not C.cell then countTrace("maintenanceExit.no_cell"); return end
    local started = trace and U.TYL_NowMs()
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
    if trace then trace.maxMaintenanceMs = math.max(trace.maxMaintenanceMs, U.TYL_NowMs() - started) end
    countTrace(ok and "maintenanceCompleted" or "maintenanceExit.error")
    if not ok then error(err, 0) end
end

function M.TYL_Tick()
    if isClient() then return end

    C.tick = C.tick + 1
    C.cell = C.apiCell()
    if C.cell and C.gmdReady and C.tick % DECAY_INTERVAL == 0 then
        MP.TYL_UpdatePlayerBoxes()
        local cfg = Data.TYL_GetConfig()
        if cfg and cfg.perfLog then
            if not trace then
                trace = newTrace()
                nextTraceMs = getTimestampMs() + TRACE_INTERVAL_MS
            end
        elseif cfg then
            trace = nil
        end
        if not cfg then
            countTrace("scheduleSkip.no_config")
        elseif cfg._sbxPending then
            countTrace("scheduleSkip.sandbox_pending")
        else
            scheduleDecay(cfg)
        end
    end

    if C.cell and C.gmdReady and C.boxCount > 0 then
        if C.tick % 300 == 0 then pruneRequested = true end
        if not active(blendTicket) and (pruneRequested or Blend.TYL_B_HasQueued() or (C.holdN or 0) > 0) then
            local reason
            blendTicket, reason = jobs.defer(maintainWorld)
            if blendTicket then
                countTrace("maintenanceQueued")
            else
                countTrace("maintenanceExit.bplib_" .. string.gsub(reason or "rejected", " ", "_"))
            end
        end
    end
    if trace then flushTrace(getTimestampMs()) end
end

function TYL_Stats()
    return C.stats
end

return M
