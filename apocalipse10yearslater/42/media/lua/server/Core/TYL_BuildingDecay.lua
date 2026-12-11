local BPLib = require("ApocalipseBR_BPLib")
local C = require("Core/TYL_Cache")
local Data = require("Core/TYL_Data")
local Rules = require("Core/TYL_Ruleset")
local SurvivorBuildings = require("Core/TYL_SurvivorBuildings")
local Stories = require("Urban/TYL_SurvivorStories")
local StoryCatalog = require("Urban/TYL_SurvivorStoryCatalog")

local M = {}
local RECENT_CAPACITY = 128
local RETRY_MS = 10000
local COMPLETE_MS = 60000
local PROGRESS_MS = 5000
local CHUNK_WIDTH = 8
local LOOKUP_DELAY_MS = 500
local LOOKUP_BATCH_SIZE = 16

local function chunkKeyAt(x, y)
    return (x - x % CHUNK_WIDTH) .. ":" .. (y - y % CHUNK_WIDTH)
end

-- Building-specific rules can use state.building and state.survivor.
local function decayBuildingSquare(square, cfg, state, overBudget)
    return Rules.TYL_DecayStep(square, cfg, state, overBudget)
end

function M.definitionAt(square, grid)
    local building = square:getBuildingDef()
    if building then return building, "live_room" end

    if grid == nil then
        local world = getWorld()
        grid = world and world:getMetaGrid()
    end
    if not grid then return nil, "map_unavailable" end
    local room = grid:getRoomAt(square:getX(), square:getY(), square:getZ())
    if not room then return nil, "no_room" end
    building = room:getBuilding()
    if not building then return nil, "room_without_building" end
    return building, "map_room", room
end

function M.new(owner, now, count, decaySquare)
    local jobs = BPLib.Jobs.forMod(owner)
    local progressOwner = owner .. ".progress"
    local queued, recent, recentOrder = {}, {}, {}
    local recentSlot = 0
    local skipLogs, skipOrder = {}, {}
    local skipSlot = 0

    local function logSkip(cfg, id, square, reason)
        if not cfg.decayDebug.buildings then return end
        local key = id .. ":" .. reason
        local time = now()
        if skipLogs[key] and skipLogs[key] > time then return end
        if not skipLogs[key] then
            skipSlot = skipSlot % RECENT_CAPACITY + 1
            local evicted = skipOrder[skipSlot]
            if evicted then skipLogs[evicted] = nil end
            skipOrder[skipSlot] = key
        end
        skipLogs[key] = time + RETRY_MS
        print(string.format("TYL: building %s skipped at %d,%d,%d reason=%s",
            id, square:getX(), square:getY(), square:getZ(), reason))
    end
    local publication, publishProgress

    local function scheduleProgress(cfg)
        if cfg.perfLog and (not publication or publication.status ~= "pending") then
            publication = BPLib.Coalesce.latest(progressOwner, publishProgress, PROGRESS_MS, progressOwner)
        end
    end

    publishProgress = function()
        publication = nil
        local cfg = Data.TYL_GetConfig()
        if not cfg or not cfg.perfLog then return end

        local entries = {}
        for id, job in pairs(queued) do
            local status = job.ticket.status
            if status == "pending" or status == "running" then
                entries[#entries + 1] = string.format(
                    "building=%s ticket=%d status=%s roomsProcessed=%d/%d rectsProcessed=%d tiles=%d storyTiles=%d unloadedSpans=%d deferredTiles=%d",
                    id, job.ticket.sequence, job.started and "scanning" or "queued", job.room,
                    job.building:getRooms():size(), job.rect, job.tiles, job.storyTiles, job.unloadedSpans, job.deferredTiles)
            end
        end
        if #entries == 0 then return end

        table.sort(entries)
        print("[TYL building decay] " .. table.concat(entries, " | "))
        scheduleProgress(cfg)
    end

    local function finish(job, partial, cfg, stopReason)
        recentSlot = recentSlot % RECENT_CAPACITY + 1
        local evicted = recentOrder[recentSlot]
        if evicted and recent[evicted.id] == evicted then recent[evicted.id] = nil end
        local entry = {id = job.id, partial = partial, untilMs = now() + (partial and RETRY_MS or COMPLETE_MS)}
        recentOrder[recentSlot], recent[job.id] = entry, entry
        queued[job.id] = nil
        count(partial and "buildingPassesPartial" or "buildingPassesComplete")
        if cfg and cfg.decayDebug.buildings then
            local story = job.encounter and job.encounter.story.id or "-"
            local decisions = {}
            for reason, amount in pairs(job.decisions) do decisions[#decisions + 1] = reason .. "=" .. amount end
            table.sort(decisions)
            print(string.format("TYL: building %s %s ticket=%d survivor=%s story=%s tiles=%d storyTiles=%d unloadedSpans=%d deferredTiles=%d%s",
                job.id, stopReason or (partial and "will retry" or "finished"), job.ticket.sequence, tostring(job.survivor),
                story, job.tiles, job.storyTiles, job.unloadedSpans, job.deferredTiles,
                #decisions > 0 and (" decisions=" .. table.concat(decisions, ",")) or ""))
        end
        return true
    end

    local function processTile(job, cfg, overBudget, loadedChunks)
        local bounds = job.bounds
        local border = job.phase == "border"
        local cleanup = job.phase == "cleanup"
        local survivors = job.phase == "survivors"
        local key = job.x .. ":" .. job.y .. ":" .. bounds.z
        local result = job.decayResults[key]
        local encounter = job.encounter
        local housePending = survivors and job.house and not job.house.squares[key]
        local storyPending = survivors and bounds.storyArea and not Stories.squareComplete(encounter.record, key)
        local eligible = (survivors and (result == "ready" or result == "furniture")
            and (housePending or storyPending))
            or (not survivors and result == nil and not (border and job.borderSeen[key])
                and not (cleanup and job.cleaned[key] ~= nil))
        if not eligible then
            job.x = job.x + 1
            return
        end

        local chunkX = job.x - job.x % CHUNK_WIDTH
        local chunkY = job.y - job.y % CHUNK_WIDTH
        local chunkKey = chunkX .. ":" .. chunkY
        if (survivors or cleanup) and job.retainedChunks and job.retainedChunks[chunkKey] then
            job.x = chunkX + CHUNK_WIDTH
            return
        end
        local loaded = loadedChunks[chunkKey]
        if loaded == nil then
            loaded = C.cell:getChunkForGridSquare(chunkX, chunkY, 0) ~= nil
            loadedChunks[chunkKey] = loaded
        end
        if not loaded then
            if job.loadedChunks[chunkKey] then return "chunk_unloaded" end
            job.partial, job.target = true, nil
            if not border then
                if cleanup or bounds.storyArea then job.storyPartial = true end
                if job.house then job.housePartial = true end
            end
            job.unloadedSpans = job.unloadedSpans + 1
            job.x = chunkX + CHUNK_WIDTH
            return
        end

        job.loadedChunks[chunkKey] = true
        if not border and not job.seenChunks[chunkKey] then
            job.seenChunks[chunkKey] = true
            SurvivorBuildings.seenChunk(job.id, chunkKey)
        end
        if storyPending and job.cleaned and not job.cleaned[key] then
            job.partial, job.storyPartial = true, true
            job.x = job.x + 1
            return
        end
        local state = job.target
        if not state then
            state = {x = job.x, y = job.y, z = bounds.z, building = job.building,
                buildingExtension = border, survivor = job.survivor, edited = {},
                ticket = job.ticket, encounter = encounter, definitionAt = M.definitionAt,
                storyRoom = bounds.storyRoom, zombieTileBlocked = result == "furniture",
                house = job.house, houseLootOnly = job.houseLootOnly, houseBarricades = job.houseBarricades,
                roomName = bounds.roomName, roomID = bounds.roomID, cleanupPhase = cleanup,
                housePhase = housePending, storyPhase = survivors and not housePending}
            job.target = state
        end
        if survivors then
            local record = job.record
            record.appliedChunks = record.appliedChunks or {}
            record.appliedChunks[chunkKey] = true
        end
        local rule = cleanup and Stories.clearZombies or state.housePhase and Stories.houseStep
            or (state.storyPhase and Stories.step or decayBuildingSquare)
        local done, reason = decaySquare(state, cfg, overBudget, rule, job.building)
        if not done then return end
        if done == "square_unloaded" and (state.targetUnloaded
            or not C.cell:getChunkForGridSquare(chunkX, chunkY, 0)) then
            return "chunk_unloaded"
        end

        local decision = reason or (done ~= true and done) or (state.roadDeferred and "road_deferred")
        if cfg.decayDebug.buildings and decision then
            job.decisions[decision] = (job.decisions[decision] or 0) + 1
        end
        local deferred = done == "square_unloaded" or done == "near_player"
            or done == "mutation_failed" or state.roadDeferred or state.snapshotDeferred
        if deferred then
            job.partial = true
            if not border then
                if cleanup or bounds.storyArea then job.storyPartial = true end
                if job.house and not state.storyPhase then job.housePartial = true end
            end
            job.deferredTiles = job.deferredTiles + 1
        end
        local ready = done == true and not deferred
        if cleanup then
            job.cleaned[key] = ready
        elseif state.housePhase then
            if ready then job.house.squares[key] = true end
        elseif state.storyPhase then
            if ready then job.storyTiles = job.storyTiles + 1 end
        else
            if border then
                job.borderSeen[key] = true
            else
                -- Only original room tiles can earn eligibility for the survivor pass.
                job.decayResults[key] = ready and "ready" or "unavailable"
                if ready and state.storyRoom then
                    local square = C.cell:getGridSquare(state.x, state.y, state.z)
                    if square and Stories.hasBlockingFurniture(square) then job.decayResults[key] = "furniture" end
                end
            end
            if state.markedComplete then
                job.tiles = job.tiles + 1
                count("buildingTilesComplete")
            end
        end
        if state.housePhase and storyPending and ready then
            state.housePhase, state.storyPhase = nil, true
        else
            job.target = nil
            job.x = job.x + 1
        end
    end

    local function stopUnloaded(job, cfg)
        count("buildingJobsStoppedUnloaded")
        return finish(job, true, cfg, "stopped after unload")
    end

    local function run(job, overBudget)
        local cfg = Data.TYL_GetConfig()
        if SurvivorBuildings.isClaimed(job.building) then
            queued[job.id] = nil
            count("buildingJobsStoppedSafehouse")
            if cfg and cfg.decayDebug.buildings then
                print(string.format("TYL: building %s stopped ticket=%d reason=safehouse", job.id, job.ticket.sequence))
            end
            return true
        end
        if not C.cell or not cfg or cfg._sbxPending or cfg.optimization.radius < 1 then
            if cfg and cfg.decayDebug.buildings then
                print(string.format("TYL: building %s deferred ticket=%d reason=decay_unavailable",
                    job.id, job.ticket.sequence))
            end
            return finish(job, true, cfg)
        end

        if not C.cell:getChunkForGridSquare(job.originX, job.originY, 0) then
            return stopUnloaded(job, cfg)
        end

        job.started = true
        local rooms = job.building:getRooms()
        local encounter = job.encounter
        local scope = encounter and encounter.record.scope
        local loadedChunks = {}
        while not overBudget() do
            local border = job.phase == "border"
            if job.room >= rooms:size() then
                if job.phase == "cleanup" then
                    job.phase, job.room, job.rect = "rooms", 0, 0
                elseif job.phase == "rooms" then
                    job.phase, job.room, job.rect = "border", 0, 0
                elseif border and (job.house or encounter) then
                    job.phase, job.room, job.rect = "survivors", 0, 0
                else
                    if job.house and not job.housePartial then
                        job.house.done = true
                        job.house.lootDone = true
                        if not cfg.viewpointCompatibility then job.house.doorsDone = true end
                        if job.houseBarricades and cfg.forceSurvivorBarricades then job.house.forcedBarricadesDone = true end
                        job.house.forcedBarricadesStarted = nil
                        job.house.squares = nil
                    end
                    if encounter and not job.storyPartial then
                        encounter.record.done = true
                        encounter.record.completedSquares = nil
                        count("survivorStoriesComplete")
                    end
                    return finish(job, job.partial, cfg)
                end
            else
                local room = rooms:get(job.room)
                local rects = room:getRects()
                if job.rect >= rects:size() then
                    job.room, job.rect = job.room + 1, 0
                else
                    if not job.bounds then
                        local rect = rects:get(job.rect)
                        local storyArea = not border and encounter and (not scope or scope[room:getIDString()])
                        local padding = border and 1 or 0
                        job.bounds = {
                            x = rect:getX() - padding,
                            x2 = rect:getX2() + padding,
                            y = rect:getY() - padding,
                            y2 = rect:getY2() + padding,
                            z = room:getZ() + (job.roof and 1 or 0),
                            storyArea = storyArea,
                            storyRoom = storyArea and StoryCatalog.matchesRoom(encounter.story, room),
                            roomName = room:getName(),
                            roomID = storyArea and encounter.story.zombiesPerRoom and room:getIDString(),
                        }
                        job.x, job.y = job.bounds.x, job.bounds.y
                    end
                    local bounds = job.bounds
                    if job.y >= bounds.y2 or bounds.x >= bounds.x2 then
                        job.bounds = nil
                        if border and not job.roof then
                            -- Check the floor above the footprint for roof tiles and overhangs.
                            job.roof = true
                        else
                            job.roof, job.rect = nil, job.rect + 1
                        end
                    else
                        if processTile(job, cfg, overBudget, loadedChunks) == "chunk_unloaded" then
                            return stopUnloaded(job, cfg)
                        end
                        if job.x >= bounds.x2 then job.x, job.y = bounds.x, job.y + 1 end
                    end
                end
            end
        end
        scheduleProgress(cfg)
        return false
    end

    local function countActiveJobs()
        local pending = 0
        for id, job in pairs(queued) do
            local status = job.ticket.status
            if status == "pending" or status == "running" then
                pending = pending + 1
            else
                queued[id] = nil
            end
        end
        return pending
    end

    local function discover(square, cfg, adminProbe, building, pending, forcedStoryID)
        local source
        if not building then building, source = M.definitionAt(square) end
        local id = building and building:getIDString()
        if adminProbe and cfg.decayDebug.buildings then
            print(string.format("[TYL building probe] square=%d,%d,%d source=%s building=%s",
                square:getX(), square:getY(), square:getZ(), source, id or "-"))
        end
        if not building then return end
        if SurvivorBuildings.isClaimed(building) then
            count("buildingDiscoveriesSkippedSafehouse")
            logSkip(cfg, id, square, "safehouse")
            return true, true
        end
        local survivor, pool, classification, forcedStory
        if forcedStoryID then
            pool = StoryCatalog.forBuilding(building)
            forcedStory = pool.byId[forcedStoryID]
            if not forcedStory then return true, nil, nil, "ineligible" end
            survivor, classification = true, "admin_forced"
        else
            local rolled
            survivor, rolled, pool, classification = SurvivorBuildings.classify(
                building, cfg.survivorBuildingPercentage, cfg.survivorBuildingInterval, cfg.decayDebug.buildings)
            if rolled then
                count("survivorBuildingsRolled")
                if survivor then count("survivorBuildingsMarked") end
            end
            SurvivorBuildings.seenChunk(id, chunkKeyAt(square:getX(), square:getY()))
            local last = recent[id]
            if last and last.untilMs > now() then
                logSkip(cfg, id, square, "recent_pass")
                return true, survivor, last.partial and last.untilMs
            end
        end

        pending = pending or countActiveJobs()
        local previousJob = queued[id]
        if previousJob and not forcedStory then
            logSkip(cfg, id, square, "already_queued")
            return true, survivor
        end
        if not previousJob and pending >= cfg.buildingDecayQueueLimit then
            logSkip(cfg, id, square, "building_queue_full")
            return true, survivor, now() + LOOKUP_DELAY_MS, "busy"
        end
        local job = {id = id, building = building, survivor = survivor, phase = "rooms", room = 0, rect = 0,
            originX = square:getX(), originY = square:getY(), loadedChunks = {},
            decayResults = {}, borderSeen = {}, seenChunks = {},
            retainedChunks = not forcedStory and SurvivorBuildings.retainedChunks(id),
            tiles = 0, storyTiles = 0, unloadedSpans = 0, deferredTiles = 0, decisions = {}}
        local storyStatus = "none"
        if survivor then
            local record, story, rolledStory, roll, weight
            if forcedStory then
                story = forcedStory
                record = Stories.newRecord(building, story, pool)
            else
                record, story, rolledStory, roll, weight = Stories.getOrRoll(building, id, pool)
            end
            if rolledStory then
                count("survivorStoryRolled." .. story.id)
                if cfg.decayDebug.buildings then
                    print(string.format("TYL: building %s story=%s roll=%d/%d", id, story.id, roll, weight))
                end
            end
            if record then
                job.record = record
                record.house = record.house or {goal = ZombRand(1, 4), added = 0, squares = {}}
                local house = record.house
                local doorsPending = not house.doorsDone and not cfg.viewpointCompatibility
                if doorsPending and not house.doorsStarted then
                    house.doorsStarted = true
                    house.squares = {}
                end
                local barricadesPending = cfg.forceSurvivorBarricades and not house.forcedBarricadesDone
                if barricadesPending and not house.forcedBarricadesStarted then
                    house.forcedBarricadesStarted = true
                    house.squares = {}
                end
                if not house.done or doorsPending or barricadesPending or (not house.lootDone and house.added < house.goal) then
                    house.squares = house.squares or {}
                    job.house = house
                    job.houseBarricades = barricadesPending
                    -- Completed house passes only need pending door, loot, or barricade work.
                    job.houseLootOnly = house.done
                end
            end
            if story and not record.done then
                job.encounter = {record = record, story = story, spawnFailed = {}}
                if rolledStory and story.clearZombies and SurvivorBuildings.claimStoryCleanup(id) then
                    job.phase, job.cleaned = "cleanup", {}
                end
                storyStatus = story.id
            elseif story then
                storyStatus = "completed"
            else
                storyStatus = "unavailable"
            end
        end
        local ticket, reason = jobs.start(run, job)
        if ticket then
            if forcedStory then
                if previousJob then BPLib.Jobs.cancel(previousJob.ticket) end
                SurvivorBuildings.replaceStory(id, job.record)
                SurvivorBuildings.seenChunk(id, chunkKeyAt(job.originX, job.originY))
                recent[id] = nil
            end
            job.ticket, queued[id] = ticket, job
            count("buildingsQueued")
            if cfg.decayDebug.buildings then
                print(string.format("TYL: building %s queued ticket=%d at %d,%d,%d survivor=%s classification=%s story=%s",
                    id, ticket.sequence, square:getX(), square:getY(), square:getZ(), tostring(survivor),
                    classification, storyStatus))
            end
            scheduleProgress(cfg)
        else
            logSkip(cfg, id, square, reason or "scheduler_rejected")
            return true, survivor, now() + LOOKUP_DELAY_MS, "busy"
        end
        return true, survivor, nil, "queued"
    end

    local function forceStory(square, cfg, building, storyID)
        local _, _, _, status = discover(square, cfg, false, building, nil, storyID)
        return status or "unavailable"
    end

    local lookupOwner = owner .. ".lookup"
    local lookupEnabled, lookupTicket
    local lookupQueue, lookupById = {}, {}
    local lookupHead, lookupTail = 1, 0
    local publishLookup

    local function scheduleLookup()
        if lookupHead <= lookupTail
            and (not lookupTicket or lookupTicket.status ~= "pending") then
            lookupTicket = BPLib.Coalesce.latest(lookupOwner, publishLookup, LOOKUP_DELAY_MS, lookupOwner)
        end
    end

    local function clearLookup()
        if lookupTicket then BPLib.Coalesce.cancel(lookupOwner, lookupOwner) end
        lookupTicket = nil
        lookupQueue, lookupById = {}, {}
        lookupHead, lookupTail = 1, 0
    end

    local function clearRollCache()
        for _, job in pairs(queued) do
            BPLib.Jobs.cancel(job.ticket)
        end
        queued, recent, recentOrder = {}, {}, {}
        recentSlot = 0
        clearLookup()
        SurvivorBuildings.clearRolls()
    end

    if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(clearLookup) end
    if Events.OnDisconnect then Events.OnDisconnect.Add(clearLookup) end

    local function setLookupEnabled(enabled)
        lookupEnabled = enabled
    end

    publishLookup = function()
        lookupTicket = nil
        local cfg, cell = Data.TYL_GetConfig(), C.apiCell()
        if not cfg or cfg._sbxPending or not cell then
            scheduleLookup()
            return
        end
        if cfg.optimization.radius < 1 then
            clearLookup()
            return
        end
        C.cell = cell

        local time = now()
        -- Leave waiting entries in place while there are no job slots.
        local pending = countActiveJobs()
        local last = math.min(lookupTail, lookupHead + LOOKUP_BATCH_SIZE - 1)
        while lookupHead <= last and pending < cfg.buildingDecayQueueLimit and not BPLib.Jobs.checkpoint() do
            local entry = lookupQueue[lookupHead]
            lookupQueue[lookupHead] = nil
            lookupHead = lookupHead + 1
            if queued[entry.id] or (not lookupEnabled and not entry.regenerated) then
                entry.retryAt = nil
            elseif not entry.retryAt or entry.retryAt <= time then
                entry.retryAt = nil
                for _, point in pairs(entry.points) do
                    local square = cell:getGridSquare(point.x, point.y, point.z)
                    local building = square and M.definitionAt(square)
                    if building and building:getIDString() == entry.id then
                        local _, _, retryAt = discover(square, cfg, false, building, pending)
                        if queued[entry.id] then pending = pending + 1 end
                        entry.retryAt = retryAt
                        break
                    end
                end
            end
            if entry.retryAt then
                lookupTail = lookupTail + 1
                lookupQueue[lookupTail] = entry
            else
                lookupById[entry.id] = nil
            end
        end
        if lookupHead > lookupTail then lookupHead, lookupTail = 1, 0 end
        scheduleLookup()
    end

    local function lookupChunk(chunk)
        if not C.gmdReady then return end
        local regenerated = isServer() and chunk:isNewChunk()
        if not lookupEnabled and not regenerated then return end
        local cfg = Data.TYL_GetConfig()
        local scan = lookupEnabled and cfg and not cfg._sbxPending and cfg.optimization.radius >= 1
        if not scan and not regenerated then return end
        local world = getWorld()
        local grid = world and world:getMetaGrid() or false
        local seen = {}
        for z = chunk:getMinLevel(), chunk:getMaxLevel() do
            for y = 0, CHUNK_WIDTH - 1 do
                for x = 0, CHUNK_WIDTH - 1 do
                    local square = chunk:getGridSquare(x, y, z)
                    local building = square and M.definitionAt(square, grid)
                    if building and not seen[building] then
                        seen[building] = true
                        local id = building:getIDString()
                        local wx, wy = square:getX(), square:getY()
                        local chunkKey = chunkKeyAt(wx, wy)
                        local reset = regenerated and not SurvivorBuildings.isClaimed(building)
                            and SurvivorBuildings.resetRegeneratedBuilding(id, chunkKey)
                        if reset then
                            local job = queued[id]
                            if job then BPLib.Jobs.cancel(job.ticket) end
                            recent[id], queued[id] = nil, nil
                            count("survivorBuildingsResetOnRegeneration")
                            if cfg and not cfg._sbxPending then logSkip(cfg, id, square, "regenerated_chunk") end
                        end
                        if scan or reset then
                            local entry = lookupById[id]
                            if not entry then
                                entry = {id = id, points = {}}
                                lookupTail = lookupTail + 1
                                lookupQueue[lookupTail], lookupById[id] = entry, entry
                            end
                            if reset then
                                entry.regenerated = true
                                entry.retryAt = nil
                            end
                            -- Keep one coordinate per chunk. Any still-loaded part can start the pass.
                            entry.points[chunkKey] = {x = wx, y = wy, z = z}
                        end
                    end
                end
            end
        end
        scheduleLookup()
    end

    return {discover = discover, forceStory = forceStory, lookupChunk = lookupChunk, scheduleLookup = scheduleLookup,
        setLookupEnabled = setLookupEnabled, clearRollCache = clearRollCache}
end

return M
