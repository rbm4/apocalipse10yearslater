local BPLib = require("ApocalipseBR_BPLib")
local C = require("Core/TYL_Cache")
local Data = require("Core/TYL_Data")
local Rules = require("Core/TYL_Ruleset")
local SurvivorBuildings = require("Core/TYL_SurvivorBuildings")
local Stories = require("Urban/TYL_SurvivorStories")
local StoryCatalog = require("Urban/TYL_SurvivorStoryCatalog")

local M = {}
local MAX_QUEUED = 4
local RECENT_CAPACITY = 128
local RETRY_MS = 10000
local COMPLETE_MS = 60000
local PROGRESS_MS = 5000
local CHUNK_WIDTH = 8

-- Building-specific rules can use state.building and state.survivor.
local function decayBuildingSquare(square, cfg, state, overBudget)
    return Rules.TYL_DecayStep(square, cfg, state, overBudget)
end

function M.definitionAt(square)
    local building = square:getBuildingDef()
    if building then return building, "live_room" end

    local world = getWorld()
    local grid = world and world:getMetaGrid()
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

    local function finish(job, partial, cfg)
        recentSlot = recentSlot % RECENT_CAPACITY + 1
        local evicted = recentOrder[recentSlot]
        if evicted and recent[evicted.id] == evicted then recent[evicted.id] = nil end
        local entry = {id = job.id, untilMs = now() + (partial and RETRY_MS or COMPLETE_MS)}
        recentOrder[recentSlot], recent[job.id] = entry, entry
        queued[job.id] = nil
        count(partial and "buildingPassesPartial" or "buildingPassesComplete")
        if cfg and cfg.decayDebug.buildings then
            local story = job.encounter and job.encounter.story.id or "-"
            local decisions = {}
            for reason, amount in pairs(job.decisions) do decisions[#decisions + 1] = reason .. "=" .. amount end
            table.sort(decisions)
            print(string.format("TYL: building %s %s ticket=%d survivor=%s story=%s tiles=%d storyTiles=%d unloadedSpans=%d deferredTiles=%d%s",
                job.id, partial and "will retry" or "finished", job.ticket.sequence, tostring(job.survivor),
                story, job.tiles, job.storyTiles, job.unloadedSpans, job.deferredTiles,
                #decisions > 0 and (" decisions=" .. table.concat(decisions, ",")) or ""))
        end
        return true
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

        job.started = true
        local rooms = job.building:getRooms()
        local encounter = job.encounter
        local scope = encounter and encounter.record.scope
        local loadedChunks = {}
        while not overBudget() do
            if job.room >= rooms:size() then
                if job.house and not job.housePartial then
                    job.house.done = true
                    job.house.lootDone = true
                    job.house.squares = nil
                end
                if encounter and not job.storyPartial then
                    encounter.record.done = true
                    encounter.record.completedSquares = nil
                    count("survivorStoriesComplete")
                end
                return finish(job, job.partial, cfg)
            end
            local room = rooms:get(job.room)
            local z = room:getZ()
            local rects = room:getRects()
            if encounter and job.rect == 0 and not job.bounds then
                job.storyArea = not scope or scope[room:getIDString()]
                job.storyRoom = job.storyArea and StoryCatalog.matchesRoom(encounter.story, room)
            end
            if job.rect >= rects:size() then
                job.room, job.rect = job.room + 1, 0
            else
                if not job.bounds then
                    local rect = rects:get(job.rect)
                    job.bounds = {x = rect:getX(), x2 = rect:getX2(), y2 = rect:getY2()}
                    job.x, job.y = job.bounds.x, rect:getY()
                end
                local bounds = job.bounds
                if job.y >= bounds.y2 or bounds.x >= bounds.x2 then
                    job.bounds, job.rect = nil, job.rect + 1
                else
                    local chunkX = job.x - job.x % CHUNK_WIDTH
                    local chunkY = job.y - job.y % CHUNK_WIDTH
                    local key = chunkX .. ":" .. chunkY
                    local loaded = loadedChunks[key]
                    if loaded == nil then
                        loaded = C.cell:getChunkForGridSquare(chunkX, chunkY, 0) ~= nil
                        loadedChunks[key] = loaded
                    end
                    local state = job.target
                    if not loaded then
                        job.partial, job.target = true, nil
                        if job.storyArea then job.storyPartial = true end
                        if job.house then job.housePartial = true end
                        job.unloadedSpans = job.unloadedSpans + 1
                        job.x = chunkX + CHUNK_WIDTH
                    else
                        if not state then
                            state = {x = job.x, y = job.y, z = z, building = job.building,
                                survivor = job.survivor, edited = {}, ticket = job.ticket,
                                encounter = encounter, storyRoom = job.storyRoom, definitionAt = M.definitionAt,
                                house = job.house, houseLootOnly = job.houseLootOnly, roomName = room:getName()}
                            job.target = state
                        end
                        local rule = state.housePhase and Stories.houseStep
                            or (state.storyPhase and Stories.step or decayBuildingSquare)
                        local done, reason = decaySquare(state, cfg, overBudget, rule, job.building)
                        if done then
                            local decision = reason or (done ~= true and done) or (state.roadDeferred and "road_deferred")
                            if cfg.decayDebug.buildings and decision then
                                job.decisions[decision] = (job.decisions[decision] or 0) + 1
                            end
                            local deferred = done == "square_unloaded" or done == "near_player"
                                or done == "mutation_failed" or state.roadDeferred or state.snapshotDeferred
                            if deferred then
                                job.partial = true
                                if job.storyArea then job.storyPartial = true end
                                if job.house and not state.storyPhase then job.housePartial = true end
                                job.deferredTiles = job.deferredTiles + 1
                            end
                            local key = state.x .. ":" .. state.y .. ":" .. state.z
                            if state.housePhase then
                                state.housePhase = nil
                                if done == true and not deferred then job.house.squares[key] = true end
                            elseif state.storyPhase then
                                if done == true then job.storyTiles = job.storyTiles + 1 end
                            elseif state.markedComplete then
                                job.tiles = job.tiles + 1
                                count("buildingTilesComplete")
                            end
                            local nextPhase = false
                            if done == true and not deferred and not state.storyPhase then
                                if job.house and not job.house.squares[key] then
                                    state.housePhase = true
                                    nextPhase = true
                                elseif job.storyArea and not Stories.squareComplete(encounter.record, state) then
                                    state.storyPhase = true
                                    nextPhase = true
                                end
                            end
                            if not nextPhase then
                                job.target = nil
                                job.x = job.x + 1
                            end
                        end
                    end
                    if job.x >= bounds.x2 then job.x, job.y = bounds.x, job.y + 1 end
                end
            end
        end
        scheduleProgress(cfg)
        return false
    end

    local function discover(square, cfg, adminProbe)
        local building, source = M.definitionAt(square)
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
        local survivor, rolled, pool, classification = SurvivorBuildings.classify(
            building, cfg.survivorBuildingPercentage, cfg.survivorBuildingInterval, cfg.decayDebug.buildings)
        if rolled then
            count("survivorBuildingsRolled")
            if survivor then count("survivorBuildingsMarked") end
        end
        local last = recent[id]
        if last and last.untilMs > now() then
            logSkip(cfg, id, square, "recent_pass")
            return true, survivor
        end

        local pending = 0
        for key, job in pairs(queued) do
            local status = job.ticket.status
            if status == "pending" or status == "running" then
                pending = pending + 1
            else
                queued[key] = nil
            end
        end
        if queued[id] or pending >= MAX_QUEUED then
            logSkip(cfg, id, square, queued[id] and "already_queued" or "building_queue_full")
            return true, survivor
        end
        local job = {id = id, building = building, survivor = survivor, room = 0, rect = 0,
            tiles = 0, storyTiles = 0, unloadedSpans = 0, deferredTiles = 0, decisions = {}}
        local storyStatus = "none"
        if survivor then
            local record, story, rolledStory, roll, weight = Stories.getOrRoll(building, id, pool)
            if rolledStory then
                count("survivorStoryRolled." .. story.id)
                if cfg.decayDebug.buildings then
                    print(string.format("TYL: building %s story=%s roll=%d/%d", id, story.id, roll, weight))
                end
            end
            if record then
                record.house = record.house or {goal = ZombRand(1, 4), added = 0, squares = {}}
                local house = record.house
                if not house.done or (not house.lootDone and house.added < house.goal) then
                    house.squares = house.squares or {}
                    job.house = house
                    -- Older passes skipped looted containers. Apply only the remaining bonus.
                    job.houseLootOnly = house.done
                end
            end
            if story and not record.done then
                job.encounter = {record = record, story = story, spawnFailed = {}}
                storyStatus = story.id
            elseif story then
                storyStatus = "completed"
            else
                storyStatus = "unavailable"
            end
        end
        local ticket, reason = jobs.start(run, job)
        if ticket then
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
        end
        return true, survivor
    end

    return {discover = discover}
end

return M
