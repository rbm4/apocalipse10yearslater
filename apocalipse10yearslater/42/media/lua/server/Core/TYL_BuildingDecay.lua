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

function M.new(owner, now, count, decaySquare)
    local jobs = BPLib.Jobs.forMod(owner)
    local progressOwner = owner .. ".progress"
    local queued, recent, recentOrder = {}, {}, {}
    local recentSlot = 0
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
        if cfg and cfg.perfLog then
            local story = job.encounter and job.encounter.story.id or "-"
            print(string.format("TYL: building %s %s ticket=%d survivor=%s story=%s tiles=%d storyTiles=%d unloadedSpans=%d deferredTiles=%d",
                job.id, partial and "will retry" or "finished", job.ticket.sequence, tostring(job.survivor),
                story, job.tiles, job.storyTiles, job.unloadedSpans, job.deferredTiles))
        end
        return true
    end

    local function run(job, overBudget)
        if SurvivorBuildings.isClaimed(job.building) then
            queued[job.id] = nil
            count("buildingJobsStoppedSafehouse")
            return true
        end
        local cfg = Data.TYL_GetConfig()
        if not C.cell or not cfg or cfg._sbxPending or cfg.optimization.radius < 1 then
            return finish(job, true)
        end

        job.started = true
        local rooms = job.building:getRooms()
        local encounter = job.encounter
        local scope = encounter and encounter.record.scope
        local loadedChunks = {}
        while not overBudget() do
            if job.room >= rooms:size() then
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
            if job.rect >= rects:size() or (job.scopeOnly and not job.storyArea) then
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
                        job.unloadedSpans = job.unloadedSpans + 1
                        job.x = chunkX + CHUNK_WIDTH
                    else
                        if not state then
                            state = {x = job.x, y = job.y, z = z, building = job.building,
                                survivor = job.survivor, edited = {}, ticket = job.ticket,
                                encounter = encounter, storyRoom = job.storyRoom}
                            job.target = state
                        end
                        local rule = state.storyPhase and Stories.step or decayBuildingSquare
                        local done = decaySquare(state, cfg, overBudget, rule, job.building)
                        if done then
                            if done == "square_unloaded" or done == "near_player"
                                or done == "mutation_failed" or state.roadDeferred then
                                job.partial = true
                                if job.storyArea then job.storyPartial = true end
                                job.deferredTiles = job.deferredTiles + 1
                            end
                            if state.markedComplete and not state.storyPhase then
                                job.tiles = job.tiles + 1
                                count("buildingTilesComplete")
                            elseif state.storyPhase and done == true then
                                job.storyTiles = job.storyTiles + 1
                            end
                            if done == true and job.storyArea and not state.storyPhase
                                and not Stories.squareComplete(encounter.record, state) then
                                state.storyPhase = true
                            else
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

    local function discover(square, cfg)
        local building = square:getBuildingDef()
        if not building then return end
        if SurvivorBuildings.isClaimed(building) then
            count("buildingDiscoveriesSkippedSafehouse")
            return
        end
        local survivor, rolled, pool = SurvivorBuildings.classify(
            building, cfg.survivorBuildingPercentage, cfg.survivorBuildingInterval, cfg.perfLog)
        if rolled then
            count("survivorBuildingsRolled")
            if survivor then count("survivorBuildingsMarked") end
        end
        local groundOnly = building:getMaxLevel() <= 0 and building:getMinLevel() >= 0
        if groundOnly and not survivor then return end
        local id = building:getIDString()
        local last = recent[id]
        if last and last.untilMs > now() then return end

        local pending = 0
        for key, job in pairs(queued) do
            local status = job.ticket.status
            if status == "pending" or status == "running" then
                pending = pending + 1
            else
                queued[key] = nil
            end
        end
        if queued[id] or pending >= MAX_QUEUED then return end
        local job = {id = id, building = building, survivor = survivor, room = 0, rect = 0,
            tiles = 0, storyTiles = 0, unloadedSpans = 0, deferredTiles = 0}
        if survivor then
            local record, story, rolledStory, roll, weight = Stories.getOrRoll(building, id, pool)
            if rolledStory then
                count("survivorStoryRolled." .. story.id)
                if cfg.perfLog then
                    print(string.format("TYL: building %s story=%s roll=%d/%d", id, story.id, roll, weight))
                end
            end
            if story and not record.done then
                job.encounter = {record = record, story = story, spawnFailed = {}}
                job.scopeOnly = groundOnly and record.scope ~= nil
            elseif groundOnly then
                return
            end
        end
        local ticket = jobs.start(run, job)
        if ticket then
            job.ticket, queued[id] = ticket, job
            count("buildingsQueued")
            if cfg.perfLog then
                print(string.format("TYL: building %s queued ticket=%d at %d,%d,%d survivor=%s",
                    id, ticket.sequence, square:getX(), square:getY(), square:getZ(), tostring(survivor)))
                scheduleProgress(cfg)
            end
        end
    end

    return {discover = discover}
end

return M
