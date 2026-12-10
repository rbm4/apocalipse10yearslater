local Admin = require("TYL_AdminDecay")
local StoryCatalog = require("Urban/TYL_SurvivorStoryCatalog")
local SurvivorBuildings = require("Core/TYL_SurvivorBuildings")
local AgingJobs = require("Aging/TYL_AgingJobs")
local NativeSync = require("Core/TYL_NativeSync")
local BuildingDecay = require("Core/TYL_BuildingDecay")
local BPLib = require("ApocalipseBR_BPLib")
local C = require("Core/TYL_Cache")
local Data = require("Core/TYL_Data")
local Progress = require("Core/TYL_DecayProgress")
local MP = require("Core/TYL_Multiplayer")
local Rules = require("Core/TYL_Ruleset")
local U = require("Core/TYL_Utils")
local Blend = require("Vegetation/TYL_VegetationBlend")

local M = {}
local OWNER = "apocalipse10yearslater"
local jobs = BPLib.Jobs.forMod(OWNER)
local agingProbeJobs = BPLib.Jobs.forMod(OWNER .. ".aging.probe")
local adminJobs = BPLib.Jobs.forMod(OWNER .. ".admin")
local adminPatches = {}
local ADMIN_PATCH_CAP = 4
local serviceNow = isServer() and GameTime and GameTime.getServerTimeMills or getTimestampMs
local SERVICE_KEY = OWNER .. ".decay"
local SEED_DELAY_MS = 800
local IDLE_DELAY_MS = 1000
local MAINTENANCE_DELAY_MS = 100
local PRUNE_INTERVAL_MS = 30000
local TRACE_INTERVAL_MS = 10000
local LOAD_DECAY_BUDGET_MS = 100
local CHUNK_WIDTH = 8
local CANDIDATE_PROBES = 16
local MAX_SCAN_ADVANCES = 64
local EXHAUSTED_RECHECK_MS = 5000
local PATCH_CAP = 2
local AGING_PROBE_CAP = 64
local MIN_PLAYER_DISTANCE = 12
local NEARBY_RADIUS = 4
local PATCH_OFFSETS = {
    {0, 0}, {0, -1}, {1, 0}, {0, 1}, {-1, 0},
    {-1, -1}, {1, -1}, {1, 1}, {-1, 1},
}
local SEARCH_EDGES = {{-1, -1, 1, 0}, {1, -1, 0, 1}, {1, 1, -1, 0}, {-1, 1, 0, -1}}

local nearbyRings = {}
for distance = 0, NEARBY_RADIUS do
    local ring = {}
    for dx = -distance, distance do
        for dy = -distance, distance do
            if math.max(math.abs(dx), math.abs(dy)) == distance then
                ring[#ring + 1] = {dx, dy}
            end
        end
    end
    nearbyRings[distance + 1] = ring
end

local patches = {}
local agingProbeBatch
local blendTicket
local pruneRequested = false
local playerCursor = 0
local reseedPlayer
local nextSeedAt, nextAgingAt = 0, 0
local nextPruneAt
local clockStart
local trace
local nextTraceMs
local loadDecayBudget = LOAD_DECAY_BUDGET_MS
local loadDecayRemaining = loadDecayBudget

local function inRange(box, x, y, cfg)
    local radius = math.floor(cfg.optimization.radius)
    local player = box.player
    return math.abs(x - math.floor(player:getX())) <= radius
        and math.abs(y - math.floor(player:getY())) <= radius
end

local function minimumPlayerDistance(cfg)
    if not cfg.decayRequireDistance then return 0 end
    return math.max(1, math.min(MIN_PLAYER_DISTANCE, math.floor(cfg.optimization.radius / 2)))
end

-- A whole rectangle can be ruled out by one player's distance alone.
local function nearbyPlayer(x1, y1, x2, y2, distance)
    if distance == 0 then return end
    for i = 1, C.boxCount do
        local box = C.boxList[i]
        if math.max(math.abs(box.px - x1), math.abs(box.px - x2),
            math.abs(box.py - y1), math.abs(box.py - y2)) < distance
        then
            return box
        end
    end
end

local function isNearPlayer(x, y, distance)
    if distance == 0 then return false end
    for i = 1, C.boxCount do
        local player = C.boxList[i].player
        local px = math.floor(player:getX())
        local py = math.floor(player:getY())
        if math.max(math.abs(px - x), math.abs(py - y)) < distance then return true end
    end
    return false
end

local function canAge(square, cfg)
    local x, y, z = square:getX(), square:getY(), square:getZ()
    if C.cell:getGridSquare(x, y, z) ~= square then return false, "square_unloaded" end
    if isNearPlayer(x, y, minimumPlayerDistance(cfg)) then return false, "near_player" end
    if U.TYL_IsClaimedAt(x, y) then return false, "safehouse" end
    return true
end

local discoverAging, revisitAging, resetAging = AgingJobs.new(
    BPLib, OWNER, Data.TYL_GetConfig, canAge, function() return C.cell end)

local function resetAgingWorld()
    nextAgingAt = 0
    agingProbeBatch = nil
    adminPatches = {}
    resetAging()
end
if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(resetAgingWorld) end
if Events.OnDisconnect then Events.OnDisconnect.Add(resetAgingWorld) end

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

local function countTrace(key, amount)
    if trace then trace.counts[key] = (trace.counts[key] or 0) + (amount or 1) end
end

local function flushTrace(now)
    if now < nextTraceMs then return end
    nextTraceMs = now + TRACE_INTERVAL_MS

    local fields = {}
    for key, value in pairs(trace.counts) do fields[#fields + 1] = key .. "=" .. value end
    for name, stage in pairs(trace.stages) do
        fields[#fields + 1] = string.format(
            "stage.%s[finished=%d disabled=%d failed=%d pending=%d deferred=%d checked=%d editedSquares=%d maxMs=%.1f]",
            name, stage.finished, stage.disabled, stage.failed, stage.pending, stage.deferred, stage.checked,
            stage.edits, stage.maxMs)
    end
    table.sort(fields)
    local pending = 0
    for i = 1, #patches do
        if not patches[i].finished then pending = pending + 1 end
    end
    fields[#fields + 1] = string.format("patchesPending=%d maintenanceMaxMs=%.1f", pending, trace.maxMaintenanceMs)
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
    local sequence = state.ticket and state.ticket.sequence
    local ticketLabel = sequence and tostring(sequence) or "-"
    if name then
        local stage = trace.stages[name]
        if not stage then
            stage = {
                finished = 0, disabled = 0, failed = 0, pending = 0, deferred = 0, checked = 0, edits = 0, maxMs = 0,
            }
            trace.stages[name] = stage
        end
        local edits = editedSquareCount(stageEdits)
        stage[result] = stage[result] + 1
        stage.edits = stage.edits + edits
        stage.maxMs = math.max(stage.maxMs, elapsedMs)
        if elapsedMs > trace.maxStageMs then
            trace.maxStageMs = elapsedMs
            trace.slowestStage = string.format("%s/%.1fms/ticket:%s/square:%d,%d,%d/editedSquares:%d",
                name, elapsedMs, ticketLabel, state.x, state.y, state.z, edits)
        end
    end
    if state.markedComplete then
        countTrace("tilesMarkedComplete")
        local edits = editedSquareCount(state.edited)
        countTrace(edits > 0 and "tilesWithJobEdits" or "tilesWithoutJobEdits")
        trace.lastComplete = string.format("%d,%d,%d/ticket:%s/editedSquares:%d",
            state.x, state.y, state.z, ticketLabel, edits)
    end
end

local function finishJob(outcome)
    countTrace(outcome)
    return true
end

local function rememberEdit(box, edit)
    if not edit then return end
    local focus = box.decayFocus
    if focus and edit.x == focus.x and edit.y == focus.y and edit.z == focus.z then return end
    box.decayFocus = {
        x = edit.x, y = edit.y, z = edit.z, ring = 1, offset = 0,
        rotation = math.floor(U.TYL_Hash2D(edit.x, edit.y, 613 + edit.z) * NEARBY_RADIUS * 8),
    }
end

local function advanceNearby(box, focus, ring)
    focus.offset = focus.offset + 1
    if focus.offset == #ring then
        focus.ring, focus.offset = focus.ring + 1, 0
        if focus.ring > #nearbyRings then box.decayFocus = nil end
    end
end

local function seedSearch(box, radius, exclusionDistance, now)
    local chunkX, chunkY = math.floor(box.px / CHUNK_WIDTH), math.floor(box.py / CHUNK_WIDTH)
    local search = box.decaySearch
    if search and search.x == chunkX and search.y == chunkY and search.radius == radius
        and search.exclusionDistance == exclusionDistance then
        if not search.retryAt then return search end
        if now < search.retryAt then return end
    end

    search = {
        x = chunkX, y = chunkY, radius = radius, exclusionDistance = exclusionDistance,
        chunkRadius = math.ceil(radius / CHUNK_WIDTH),
        playerTile = (box.py % CHUNK_WIDTH) * CHUNK_WIDTH + box.px % CHUNK_WIDTH,
        tile = 0, ring = 0, offset = 0,
        rotation = math.floor(U.TYL_Hash2D(box.px, box.py, 619) * radius * 8),
    }
    box.decaySearch = search
    return search
end

local function searchChunk(search)
    local ring = search.ring
    if ring == 0 then return search.x * CHUNK_WIDTH, search.y * CHUNK_WIDTH end
    local sideLength = 2 * ring
    local offset = (search.offset + search.rotation) % (8 * ring)
    local edge = SEARCH_EDGES[math.floor(offset / sideLength) + 1]
    local step = offset % sideLength
    return (search.x + edge[1] * ring + edge[3] * step) * CHUNK_WIDTH,
        (search.y + edge[2] * ring + edge[4] * step) * CHUNK_WIDTH
end

local function advanceSearchChunk(search, now)
    search.tile = 0
    search.offset = search.offset + 1
    if search.offset >= math.max(1, 8 * search.ring) then
        search.ring, search.offset = search.ring + 1, 0
        if search.ring > search.chunkRadius then
            search.retryAt = now + EXHAUSTED_RECHECK_MS
            countTrace("scheduleSleep.area_exhausted")
        end
    end
end

local buildings

local function protectExteriorOpening(obj, cfg, state)
    local opposite = obj:getOppositeSquare()
    if not opposite then return true end
    if state.sweepAllowsEdit then return BuildingDecay.definitionAt(opposite) ~= nil end
    local owned, protect = buildings.discover(opposite, cfg)
    return owned and protect
end

local function decaySquare(state, cfg, overBudget, ruleStep, building)
    local storyPhase = state.storyPhase or state.housePhase or state.cleanupPhase
    if not storyPhase and not state.sweepAllowsEdit and not state.started then
        state.started = true
        countTrace("jobsStarted")
    end
    local x, y, z = state.x, state.y, state.z
    local area = state.adminArea
    local distance = area and 0 or minimumPlayerDistance(cfg)
    local square = C.cell:getGridSquare(x, y, z)
    if not square then return state.buildingExtension and "no_square" or "square_unloaded" end
    -- Exterior walls and roof sprites can occupy a square without a solid floor.
    if not square:getFloor() and (not state.buildingExtension or square:getObjects():isEmpty()) then return "no_floor" end
    if U.TYL_IsClaimedAt(x, y) then return "safehouse" end
    if building then
        local owner, source = BuildingDecay.definitionAt(square)
        if owner ~= building and (not state.buildingExtension or owner or source == "map_unavailable") then
            return "outside_building"
        end
    elseif state.sweepAllowsEdit then
        if BuildingDecay.definitionAt(square) then return "building_owned" end
    elseif buildings.discover(square, cfg, area ~= nil) then
        if not area then discoverAging(square, cfg, z == 0) end
        return "building_owned"
    end
    state.protectExteriorOpening = (not building or state.buildingExtension) and protectExteriorOpening or nil
    if building and not state.cleanupPhase and not state.agingDiscovered then
        discoverAging(square, cfg, false)
        state.agingDiscovered = true
    end
    if not storyPhase and not state.replayDecay and Progress.read(square) == Progress.COMPLETE
        and not Rules.TYL_HasCompletedWork(square, cfg) and not state.roadWear then
        return finishJob("jobExit.already_complete"), "already_complete"
    end

    local started = U.TYL_NowMs()
    if isNearPlayer(x, y, distance) then return "near_player" end
    C.decayCanEdit = function(targetX, targetY, targetZ)
        if state.unloaded then return false end
        if area then
            if targetZ ~= area.z or math.abs(targetX - area.x) > 1 or math.abs(targetY - area.y) > 1 then
                return false
            end
        elseif state.sweepAllowsEdit then
            if not state.sweepAllowsEdit(targetX, targetY) then return false end
        elseif not building and targetZ ~= 0 then
            return false
        end
        local live = C.cell:getGridSquare(targetX, targetY, targetZ)
        if not live then
            state.unloaded = true
            return false
        end
        if targetX == x and targetY == y and targetZ == z then
            if live ~= square then state.unloaded = true end
            return not state.unloaded
        end
        local targetBuilding = BuildingDecay.definitionAt(live)
        if not building then
            if targetBuilding then return false end
        elseif targetBuilding ~= building then
            -- Exterior boards and linked door panels can extend beyond the room tile.
            local adjacentExterior = storyPhase and not targetBuilding and targetZ == z
                and (math.abs(targetX - x) + math.abs(targetY - y) == 1
                    or state.doorEditSquares and state.doorEditSquares[live])
            if not adjacentExterior then return false end
        end
        return not isNearPlayer(targetX, targetY, distance)
    end
    local stageEdits
    if trace and not storyPhase and not state.sweepAllowsEdit then
        stageEdits = {}
        state.stageName, state.stageResult, state.markedComplete, state.alreadyComplete = nil, nil, nil, nil
        state.roadDeferred, state.roadMigrated = nil, nil
    end
    state.lastEdit = nil
    state.unloaded, state.stageFailed = nil, nil
    C.decayWork = state
    C.decayStageEdits = stageEdits
    local ok, finished = pcall(NativeSync.batch, ruleStep, square, cfg, state, overBudget)
    C.decayStageEdits = nil
    C.decayWork = nil
    C.decayCanEdit = nil
    U.TYL_ClearTickCaches()

    C.lastGenMs = U.TYL_NowMs() - started
    if stageEdits then recordStage(state, stageEdits, C.lastGenMs) end
    state.targetUnloaded = C.cell:getGridSquare(x, y, z) ~= square
    if state.unloaded or state.targetUnloaded then return "square_unloaded" end
    if not ok then
        countTrace("jobExit.error")
        print("TYL: decay checkpoint failed: " .. tostring(finished))
        return "mutation_failed"
    end
    if state.stageFailed then return "mutation_failed" end
    if storyPhase then return finished end
    if not finished then
        countTrace("checkpointsAdvanced")
        return false
    end
    if stageEdits then
        if state.markedComplete then return finishJob("jobsCompleted") end
        if state.alreadyComplete then return finishJob("jobExit.already_complete"), "already_complete" end
        if state.roadDeferred then return finishJob("jobExit.road_wear_deferred") end
        if state.roadMigrated then return finishJob("jobsRoadWearUpdated") end
        if state.stageName == "graffiti" then return finishJob("jobsGraffitiChecked") end
        return finishJob("jobExit.stage_failed")
    end
    return true
end

buildings = BuildingDecay.new(OWNER .. ".building", serviceNow, countTrace, decaySquare)

M.TYL_SetBuildingLookupEnabled = buildings.setLookupEnabled
M.TYL_LookupLoadedBuildings = buildings.lookupChunk

local function liveAdmin(player)
    return isServer() and Admin.isAdmin(player) and getPlayerByOnlineID(player:getOnlineID()) == player
end

local function runAdminDecay(patch, overBudget)
    local cfg = Data.TYL_GetConfig()
    if not C.cell or not cfg or cfg._sbxPending or not liveAdmin(patch.player)
        or not Admin.canTarget(patch.player, patch.x, patch.y, patch.z) then
        return finishJob("adminPatchStopped")
    end
    while patch.next <= #PATCH_OFFSETS and not overBudget() do
        local state = patch.target
        if not state then
            local offset = PATCH_OFFSETS[patch.next]
            local x, y = patch.x + offset[1], patch.y + offset[2]
            local square = C.cell:getGridSquare(x, y, patch.z)
            local blocked
            if not square then
                blocked = "square_unloaded"
            elseif not square:getFloor() then
                blocked = "no_floor"
            elseif U.TYL_IsClaimedAt(x, y) then
                blocked = "safehouse"
            end
            if not blocked then
                discoverAging(square, cfg, patch.z == 0)
                local stamp = Progress.read(square)
                local replay = stamp == Progress.COMPLETE or stamp == Progress.LEGACY_COMPLETE
                state = {x = x, y = y, z = patch.z, edited = {}, adminArea = patch, ticket = patch.ticket,
                    replayDecay = replay, skipAnimalSpawns = replay}
                patch.target = state
            elseif cfg.decayDebug.buildings then
                print(string.format("[TYL building probe] square=%d,%d,%d blocked=%s", x, y, patch.z, blocked))
            end
        end
        local result = state and decaySquare(state, cfg, overBudget, Rules.TYL_DecayStep)
        if result ~= false then
            if result == true then patch.completed = patch.completed + 1 end
            if result == "building_owned" then patch.buildingTiles = patch.buildingTiles + 1 end
            patch.target, patch.next = nil, patch.next + 1
        end
    end
    if patch.next <= #PATCH_OFFSETS then return false end
    print(string.format("TYL: admin decay at %d,%d,%d processed %d of %d squares, handled by building decay=%d",
        patch.x, patch.y, patch.z, patch.completed, #PATCH_OFFSETS, patch.buildingTiles))
    return finishJob("adminPatchesCompleted")
end

function M.TYL_ClearBuildingRollCache(player)
    if not C.gmdReady or not liveAdmin(player) then return end
    buildings.clearRollCache()
    print(string.format("TYL: %s cleared the survivor building roll cache", player:getUsername()))
end

function M.TYL_AdminSurvivorStory(player, command, args)
    if not liveAdmin(player) or type(args) ~= "table" or type(args.requestID) ~= "number" then return end
    local response = {requestID = args.requestID, status = "unavailable"}
    local x, y, z = args.x, args.y, args.z
    local cfg = Data.TYL_GetConfig()
    local cell = C.gmdReady and C.apiCell()
    if cell and cfg and not cfg._sbxPending and cfg.optimization.radius >= 1 and Admin.canTarget(player, x, y, z) then
        local square = cell:getGridSquare(x, y, z)
        local building = square and square:getFloor() and BuildingDecay.definitionAt(square)
        if building and not SurvivorBuildings.isClaimed(building) and not U.TYL_IsClaimedAt(x, y) then
            if command == Admin.LIST_SURVIVOR_STORIES then
                local ids = {}
                for _, story in ipairs(StoryCatalog.forBuilding(building).stories) do
                    ids[#ids + 1] = story.id
                end
                table.sort(ids)
                response.status = #ids > 0 and "list" or "ineligible"
                response.storyIDs, response.buildingID = ids, building:getIDString()
            elseif args.buildingID == building:getIDString() and type(args.storyID) == "string" then
                C.cell = cell
                response.status = buildings.forceStory(square, cfg, building, args.storyID)
                if response.status == "queued" then
                    print(string.format("TYL: %s forced survivor story %s at %d,%d,%d",
                        player:getUsername(), args.storyID, x, y, z))
                end
            end
        end
    end
    sendServerCommand(player, Admin.MODULE, command, response)
end

function M.TYL_QueueAdminDecay(player, args)
    if not liveAdmin(player) or type(args) ~= "table" then return end
    local x, y, z = args.x, args.y, args.z
    if not Admin.canTarget(player, x, y, z) or not C.gmdReady then return end
    local cell = C.apiCell()
    local square = cell and cell:getGridSquare(x, y, z)
    if not square or not square:getFloor() or U.TYL_IsClaimedAt(x, y) then return end

    local owner = player:getOnlineID()
    local pending = 0
    for id, ticket in pairs(adminPatches) do
        if active(ticket) then pending = pending + 1 else adminPatches[id] = nil end
    end
    if adminPatches[owner] or pending >= ADMIN_PATCH_CAP then return end
    C.cell = cell
    local patch = {player = player, x = x, y = y, z = z, next = 1, completed = 0, buildingTiles = 0}
    patch.ticket = adminJobs.start(runAdminDecay, patch)
    if patch.ticket then
        adminPatches[owner] = patch.ticket
        print(string.format("TYL: %s queued admin decay at %d,%d,%d", player:getUsername(), x, y, z))
        countTrace("adminPatchesQueued")
    end
end

function M.TYL_PrepareRegionDecay()
    if not C.gmdReady then return end
    local cfg = Data.TYL_GetConfig()
    if not cfg or cfg._sbxPending or cfg.optimization.radius < 1 then return end
    C.cell = C.apiCell()
    if not C.cell then return end
    if C.boxCount > 0 then MP.TYL_UpdatePlayerBoxes() end
    return C.cell, cfg
end

function M.TYL_DecayRegionSquare(state, cfg, overBudget)
    local result = decaySquare(state, cfg, overBudget, Rules.TYL_DecayStep)
    if result == "no_floor" or result == "building_owned" or result == "safehouse" then return true end
    if type(result) == "string" or state.roadDeferred or state.snapshotDeferred then return "retry" end
    return result
end

local function decayLoadingChunk(chunk, cfg, overBudget, handledBySweep, buildingLookup)
    if chunk:getMinLevel() > 0 or chunk:getMaxLevel() < 0 then return end
    local distance = minimumPlayerDistance(cfg)
    local originX, originY
    C.decaySquareAt = function(x, y, z)
        local localX, localY = x - originX, y - originY
        if localX >= 0 and localX < CHUNK_WIDTH and localY >= 0 and localY < CHUNK_WIDTH then
            return chunk:getGridSquare(localX, localY, z)
        end
    end
    C.decayCanEdit = function(x, y, z)
        if z ~= 0 then return false end
        local square = C.decaySquareAt(x, y, z)
        return square ~= nil and not BuildingDecay.definitionAt(square) and not isNearPlayer(x, y, distance)
    end

    for localY = 0, CHUNK_WIDTH - 1 do
        for localX = 0, CHUNK_WIDTH - 1 do
            if overBudget() then return end
            local square = chunk:getGridSquare(localX, localY, 0)
            if square and square:getFloor() and not U.TYL_IsClaimedAt(square:getX(), square:getY()) then
                local x, y = square:getX(), square:getY()
                if handledBySweep then
                    if handledBySweep(x, y) then return end
                    handledBySweep = nil
                end
                local buildingOwned
                if buildingLookup then
                    buildingOwned = BuildingDecay.definitionAt(square) ~= nil
                else
                    buildingOwned = buildings.discover(square, cfg)
                end
                discoverAging(square, cfg, true)
                originX, originY = x - localX, y - localY
                if not buildingOwned and not isNearPlayer(x, y, distance)
                    and (Progress.read(square) ~= Progress.COMPLETE or Rules.TYL_HasCompletedWork(square, cfg))
                then
                    local state = {x = x, y = y, z = 0, edited = {},
                        protectExteriorOpening = protectExteriorOpening}
                    C.decayWork = state
                    while not overBudget() do
                        local finished = Rules.TYL_DecayStep(square, cfg, state, overBudget)
                        if finished then break end
                    end
                    C.decayWork = nil
                    U.TYL_ClearTickCaches()
                    if state.markedComplete then countTrace("loadTilesComplete") end
                    if state.snapshotDeferred then countTrace("loadTilesDeferred") end
                end
            end
        end
    end
end

function M.TYL_SetBudgets(chunkLoadMs, tickMs)
    loadDecayBudget = chunkLoadMs
    loadDecayRemaining = math.min(loadDecayRemaining, chunkLoadMs)
    if BPLib.Jobs.setTickBudget then BPLib.Jobs.setTickBudget(tickMs) end
end

-- GameServer runs map preupdate before OnTickEvenPaused. Reset here for the next
-- frame so every cell integrated in the current preupdate shares the same allowance.
function M.TYL_ResetLoadDecayBudget()
    loadDecayRemaining = loadDecayBudget
end

function M.TYL_DecayOnChunkLoad(chunk, handledBySweep, buildingLookup)
    if loadDecayRemaining <= 0 then
        countTrace("loadChunksSkippedBudget")
        return
    end
    if not C.gmdReady or C.decayWork or C.decayCanEdit or NativeSync.isSnapshot() then return end
    local started = U.TYL_NowMs()
    local deadline = started + loadDecayRemaining
    local function overBudget()
        return U.TYL_NowMs() >= deadline
    end
    local ok, err = pcall(function()
        local cfg = Data.TYL_GetConfig()
        if not cfg or cfg._sbxPending or cfg.optimization.radius < 1 then return end
        C.cell = C.apiCell()
        if not C.cell then return end
        if cfg.decayRequireDistance then MP.TYL_UpdatePlayerBoxes() end
        U.TYL_ClearTickCaches()
        NativeSync.withSnapshot(function()
            decayLoadingChunk(chunk, cfg, overBudget, handledBySweep, buildingLookup)
        end)
    end)
    C.decayWork, C.decayCanEdit, C.decaySquareAt = nil, nil, nil
    U.TYL_ClearTickCaches()
    local elapsed = math.max(0, U.TYL_NowMs() - started)
    loadDecayRemaining = loadDecayRemaining - elapsed
    countTrace("loadChunksVisited")
    countTrace("loadDecayMs", elapsed)
    if loadDecayRemaining <= 0 then countTrace("loadBudgetHits") end
    if not ok then print("TYL: chunk-load decay failed: " .. tostring(err)) end
end

local function targetReserved(x, y, z)
    for i = 1, #patches do
        local target = patches[i].target
        if target and target.x == x and target.y == y and target.z == z then return true end
    end
    return false
end

local function finishPatch(patch, box, outcome)
    patch.finished, patch.target = true, nil
    if box then
        rememberEdit(box, patch.lastEdit)
        if outcome == "patchesCompleted" then box.failedDecaySeed = nil end
    end
    return finishJob(outcome)
end

local function rollNewSeed(patch, box, reason)
    box.decayFocus = nil
    if box.decaySearch and box.decaySearch.retryAt then box.decaySearch = nil end
    box.failedDecaySeed = {x = patch.x, y = patch.y, z = patch.z, retryAt = serviceNow() + 4 * SEED_DELAY_MS}
    reseedPlayer = patch.player
    nextSeedAt = 0
    return finishPatch(patch, nil, "patchExit." .. reason)
end

local runPatch
local function enqueuePatch(patch)
    local ticket, rejected = jobs.start(runPatch, patch)
    patch.ticket = ticket
    if not ticket then
        countTrace("scheduleSkip.bplib_" .. string.gsub(rejected or "rejected", " ", "_"))
    end
    return ticket ~= nil
end

runPatch = function(patch, overBudget)
    local box = playerBox(patch.player)
    if isClient() or not box or (isServer() and getPlayerByOnlineID(patch.player:getOnlineID()) ~= patch.player) then
        return finishPatch(patch, nil, "patchExit.player_left")
    end
    local cfg = Data.TYL_GetConfig()
    if not C.cell or not cfg or cfg._sbxPending or cfg.optimization.radius < 1 then
        return finishPatch(patch, box, "patchExit.unavailable")
    end

    while not overBudget() do
        if not patch.target then
            local target = patch.targets[patch.next]
            if targetReserved(target.x, target.y, target.z) then
                countTrace("patchSkip.already_queued")
            else
                patch.target = target
                target.edited = {}
            end
        end
        if patch.target then
            local target = patch.target
            if not inRange(box, target.x, target.y, cfg) then return rollNewSeed(patch, box, "out_of_range") end
            target.ticket = patch.ticket
            local result = decaySquare(target, cfg, overBudget, Rules.TYL_DecayStep)
            patch.lastEdit = target.lastEdit or patch.lastEdit
            if result == "near_player" or result == "building_owned" or result == "safehouse" then
                countTrace("patchSkip." .. result)
            elseif type(result) == "string" then
                return rollNewSeed(patch, box, result)
            end
            if result then patch.target = nil end
        end
        if not patch.target then
            patch.next = patch.next + 1
            if patch.next > #patch.targets then return finishPatch(patch, box, "patchesCompleted") end
        end
    end

    countTrace("jobYield.budget")
    -- A pending Jobs.start step holds the head of its BPLib lane. Finish this ticket
    -- and append the continuation so other patches and maintenance can make progress.
    enqueuePatch(patch)
    return true
end

local function servicePatches()
    for i = #patches, 1, -1 do
        local patch = patches[i]
        if not patch.finished then
            local box = playerBox(patch.player)
            if not box then
                if active(patch.ticket) then BPLib.Jobs.cancel(patch.ticket) end
                finishPatch(patch, nil, "patchExit.player_left")
            elseif patch.ticket and not active(patch.ticket) then
                rollNewSeed(patch, box, patch.ticket.status)
            end
        end
        if patch.finished then
            table.remove(patches, i)
        elseif not patch.ticket then
            enqueuePatch(patch)
        end
    end
end

local function patchSquare(cfg, box, x, y, z, exclusionDistance)
    if not inRange(box, x, y, cfg) or nearbyPlayer(x, y, x, y, exclusionDistance)
        or U.TYL_IsClaimedAt(x, y) then return end
    local square = C.cell:getGridSquare(x, y, z)
    if square and square:getFloor() then return square end
end

local function runAgingProbes(batch, overBudget)
    local cfg = Data.TYL_GetConfig()
    if not C.cell or not cfg or cfg._sbxPending or cfg.optimization.radius < 1 then return true end
    local exclusionDistance = minimumPlayerDistance(cfg)
    while batch.next <= #batch.seeds and not overBudget() do
        local seed = batch.seeds[batch.next]
        local box = playerBox(seed.player)
        if box then
            local offset = PATCH_OFFSETS[batch.offset]
            local square = patchSquare(cfg, box, seed.x + offset[1], seed.y + offset[2], seed.z, exclusionDistance)
            if square and not batch.seen[square] then
                batch.seen[square] = true
                discoverAging(square, cfg, true)
            end
            batch.offset = batch.offset + 1
        end
        if not box or batch.offset > #PATCH_OFFSETS then
            batch.next, batch.offset = batch.next + 1, 1
        end
    end
    return batch.next > #batch.seeds
end

local function enqueueAgingProbe(square, player, x, y, z)
    local batch = agingProbeBatch
    if not batch or not active(batch.ticket) then
        batch = {seeds = {}, centers = {}, seen = {}, next = 1, offset = 1}
        batch.ticket = agingProbeJobs.start(runAgingProbes, batch)
        if not batch.ticket then return false end
        agingProbeBatch = batch
    end
    local centers = batch.centers[player]
    if centers and centers[square] then return true end
    if #batch.seeds >= AGING_PROBE_CAP then return false end
    if not centers then
        centers = {}
        batch.centers[player] = centers
    end
    centers[square] = true
    batch.seeds[#batch.seeds + 1] = {player = player, x = x, y = y, z = z}
    return true
end

local function queueCandidate(cfg, box, x, y, z, nearby, exclusionDistance, now, square)
    if not square then
        countTrace("probeSkip.missing_square")
        return false
    end
    if not square:getFloor() then
        countTrace("probeSkip.no_floor")
        return false
    end
    if U.TYL_IsClaimedAt(x, y) then
        countTrace("probeSkip.safehouse")
        return false
    end
    if buildings.discover(square, cfg) then
        discoverAging(square, cfg, true)
        countTrace("probeSkip.building_owned")
        return false
    end
    local stamp = Progress.read(square)
    if stamp == Progress.COMPLETE and not Rules.TYL_HasCompletedWork(square, cfg) then
        local rates = cfg.aging
        if (rates.vehicles > 0 or rates.containers > 0 or rates.ground > 0 or rates.generators > 0)
            and not enqueueAgingProbe(square, box.player, x, y, z) then
            countTrace("probeYield.aging_queue_full")
            return "rejected"
        end
        countTrace("probeSkip.already_complete")
        return false
    end

    discoverAging(square, cfg, true)
    local failed = box.failedDecaySeed
    if failed and x == failed.x and y == failed.y and z == failed.z and now < failed.retryAt then
        countTrace("probeSkip.failed_seed")
        return false
    end
    if targetReserved(x, y, z) then
        countTrace("probeSkip.already_queued")
        return false
    end
    local seed = {x = x, y = y, z = z, edited = {}}
    local targets = {seed}
    for i = 2, #PATCH_OFFSETS do
        local offset = PATCH_OFFSETS[i]
        local nx, ny = x + offset[1], y + offset[2]
        local neighbor = patchSquare(cfg, box, nx, ny, z, exclusionDistance)
        if neighbor then
            local buildingOwned = buildings.discover(neighbor, cfg)
            discoverAging(neighbor, cfg, true)
            if not buildingOwned and (Progress.read(neighbor) ~= Progress.COMPLETE
                or Rules.TYL_HasCompletedWork(neighbor, cfg)) then
                targets[#targets + 1] = {x = nx, y = ny, z = z}
            end
        end
    end
    local patch = {x = x, y = y, z = z, player = box.player, next = 1, target = seed, targets = targets}
    if not enqueuePatch(patch) then return "rejected" end
    patches[#patches + 1] = patch
    countTrace("patchesQueued")
    countTrace(nearby and "patchesQueuedNearEdit" or "patchesQueuedFromPlayer")
    if stamp then countTrace("patchesQueuedWithProgress") end
    return true
end

local function hasPatch(player)
    for i = 1, #patches do
        if patches[i].player == player then return true end
    end
    return false
end

local function groundChunk(x, y)
    local chunk = C.cell:getChunkForGridSquare(x, y, 0)
    if chunk and chunk:getMinLevel() <= 0 and chunk:getMaxLevel() >= 0 then return chunk end
end

local function scheduleDecay(cfg, now)
    if C.boxCount == 0 then
        playerCursor = 0
        countTrace("scheduleSkip.no_players")
        return
    end
    if #patches >= PATCH_CAP then
        countTrace("scheduleSkip.patch_queue_full")
        return
    end

    local box = reseedPlayer and playerBox(reseedPlayer)
    reseedPlayer = nil
    if not box or hasPatch(box.player) then
        for _ = 1, C.boxCount do
            playerCursor = playerCursor % C.boxCount + 1
            local candidate = C.boxList[playerCursor]
            if not hasPatch(candidate.player) then box = candidate; break end
        end
    end
    if not box or hasPatch(box.player) then
        countTrace("scheduleSkip.players_have_patches")
        return
    end
    local radius = math.floor(cfg.optimization.radius)
    if radius < 1 then
        countTrace("scheduleSkip.empty_range")
        return
    end
    local exclusionDistance = minimumPlayerDistance(cfg)
    if exclusionDistance > 0 then
        -- Keep discovering the building beneath the player even though it is excluded as a seed.
        local underPlayer = C.cell:getGridSquare(box.px, box.py, 0)
        if underPlayer and underPlayer:getFloor() then buildings.discover(underPlayer, cfg) end
    end

    local focus = box.decayFocus
    if focus and (math.abs(focus.x - box.px) > radius + NEARBY_RADIUS
        or math.abs(focus.y - box.py) > radius + NEARBY_RADIUS
        or focus.z ~= 0
        or nearbyPlayer(focus.x - NEARBY_RADIUS, focus.y - NEARBY_RADIUS,
            focus.x + NEARBY_RADIUS, focus.y + NEARBY_RADIUS, exclusionDistance)
        or not C.cell:getChunkForGridSquare(
            focus.x - focus.x % CHUNK_WIDTH, focus.y - focus.y % CHUNK_WIDTH, focus.z))
    then
        box.decayFocus = nil
    end

    local loadedX, loadedY, chunk
    local probes = 0
    for _ = 1, MAX_SCAN_ADVANCES do
        if probes >= CANDIDATE_PROBES then break end
        if BPLib.Jobs.checkpoint() then
            countTrace("scheduleYield.seed_budget")
            return
        end
        local focus = box.decayFocus
        if focus then
            local ring = nearbyRings[focus.ring]
            local offset = ring[(focus.offset + focus.rotation) % #ring + 1]
            local x, y, z = focus.x + offset[1], focus.y + offset[2], focus.z
            local result
            if inRange(box, x, y, cfg) then
                if not nearbyPlayer(x, y, x, y, exclusionDistance) then
                    probes = probes + 1
                    result = queueCandidate(cfg, box, x, y, z, true, exclusionDistance, now,
                        C.cell:getGridSquare(x, y, z))
                end
            else
                countTrace("probeSkip.local_out_of_range")
            end
            if result == "rejected" then return end
            advanceNearby(box, focus, ring)
            if result then return end
        else
            local search = seedSearch(box, radius, exclusionDistance, now)
            if not search then return end
            local chunkX, chunkY = searchChunk(search)
            if nearbyPlayer(chunkX, chunkY, chunkX + CHUNK_WIDTH - 1, chunkY + CHUNK_WIDTH - 1, exclusionDistance) then
                countTrace("seedSkip.near_player_chunk")
                advanceSearchChunk(search, now)
            else
                if chunkX ~= loadedX or chunkY ~= loadedY then
                    loadedX, loadedY = chunkX, chunkY
                    chunk = groundChunk(chunkX, chunkY)
                end
                if not chunk then
                    probes = probes + 1
                    countTrace("probeSkip.chunk_unloaded")
                    advanceSearchChunk(search, now)
                else
                    local tile = search.tile
                    if search.ring == 0 and exclusionDistance == 0 then
                        tile = (tile + search.playerTile) % (CHUNK_WIDTH * CHUNK_WIDTH)
                    end
                    local localX = tile % CHUNK_WIDTH
                    local localY = math.floor(tile / CHUNK_WIDTH)
                    local x, y = chunkX + localX, chunkY + localY
                    local result
                    local nearby = nearbyPlayer(x, y, x, y, exclusionDistance)
                    if nearby then
                        -- Continue at the first column outside this player's exclusion rectangle.
                        search.tile = search.tile + math.min(CHUNK_WIDTH - localX, nearby.px + exclusionDistance - x)
                    else
                        if inRange(box, x, y, cfg) then
                            probes = probes + 1
                            result = queueCandidate(cfg, box, x, y, 0, false, exclusionDistance, now,
                                chunk:getGridSquare(localX, localY, 0))
                        end
                        if result == "rejected" then return end
                        search.tile = search.tile + 1
                    end
                    if search.tile == CHUNK_WIDTH * CHUNK_WIDTH then advanceSearchChunk(search, now) end
                    if result then return end
                end
            end
            if search.retryAt then return end
        end
    end
    countTrace(box.decayFocus and "scheduleYield.near_edit_scan" or "scheduleYield.seed_scan")
end

local function maintainWorld()
    if isClient() then countTrace("maintenanceExit.client"); return end
    if C.boxCount == 0 then countTrace("maintenanceExit.no_players"); return end
    local cfg = Data.TYL_GetConfig()
    if not cfg then countTrace("maintenanceExit.no_config"); return end
    local radius = math.floor(cfg.optimization.radius)
    if radius < 1 or cfg._sbxPending then return end
    if not C.cell then countTrace("maintenanceExit.no_cell"); return end
    local started = trace and U.TYL_NowMs()
    local prune = pruneRequested
    pruneRequested = false
    local distance = minimumPlayerDistance(cfg)
    C.decayCanEdit = function(x, y)
        return not isNearPlayer(x, y, distance)
    end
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

local function serviceDecay()
    local now = serviceNow()
    clockStart = clockStart or now
    C.tick = math.max(C.tick, math.floor((now - clockStart) / MAINTENANCE_DELAY_MS))
    C.cell = C.apiCell()
    if not C.cell or not C.gmdReady then return IDLE_DELAY_MS end

    MP.TYL_UpdatePlayerBoxes()
    local cfg = Data.TYL_GetConfig()
    if cfg and cfg.perfLog then
        if not trace then
            trace = newTrace()
            nextTraceMs = now + TRACE_INTERVAL_MS
        end
    elseif cfg then
        trace = nil
    end
    servicePatches()
    if trace then flushTrace(now) end
    if not cfg or cfg._sbxPending or cfg.optimization.radius < 1 then
        nextSeedAt = 0
        return IDLE_DELAY_MS
    end

    buildings.scheduleLookup()
    if now >= nextAgingAt then
        revisitAging()
        nextAgingAt = now + IDLE_DELAY_MS
    end
    if C.boxCount == 0 then
        nextSeedAt = 0
        return IDLE_DELAY_MS
    end
    if now >= nextSeedAt then
        scheduleDecay(cfg, now)
        nextSeedAt = now + SEED_DELAY_MS
    end
    nextPruneAt = nextPruneAt or now + PRUNE_INTERVAL_MS
    if now >= nextPruneAt then
        pruneRequested = true
        nextPruneAt = now + PRUNE_INTERVAL_MS
    end
    local needsMaintenance = pruneRequested or Blend.TYL_B_HasQueued() or (C.holdN or 0) > 0
    if needsMaintenance and not active(blendTicket) then
        local reason
        blendTicket, reason = jobs.defer(maintainWorld)
        if blendTicket then
            countTrace("maintenanceQueued")
        else
            countTrace("maintenanceExit.bplib_" .. string.gsub(reason or "rejected", " ", "_"))
        end
    end
    return (needsMaintenance or #patches > 0) and MAINTENANCE_DELAY_MS or SEED_DELAY_MS
end

local function serviceCallback()
    local ok, delay = pcall(serviceDecay)
    if not ok then
        print("TYL: decay service failed: " .. tostring(delay))
        delay = IDLE_DELAY_MS
    end
    BPLib.Coalesce.latest(SERVICE_KEY, serviceCallback, delay, OWNER)
end

function M.TYL_WakeDecay()
    if not isClient() then BPLib.Coalesce.latest(SERVICE_KEY, serviceCallback, 0, OWNER) end
end

function TYL_Stats()
    return C.stats
end

return M
