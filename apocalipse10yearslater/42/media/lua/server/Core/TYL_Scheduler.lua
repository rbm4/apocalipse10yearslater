local M = {}

local TYL_C = require("Core/TYL_Cache")
local Opt = require("Core/TYL_Optimization")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local VB = require("Vegetation/TYL_VegetationBlend")
local MP = require("Core/TYL_Multiplayer")
local Ruleset = require("Core/TYL_Ruleset")
local Rec = Ruleset.Rec
local function info(...) if TYL_VERBOSE then print(...) end end

local TYL_ProcessLoadedSquare = Ruleset.TYL_ProcessLoadedSquare

local TYL_B_DrainTick = VB.TYL_B_DrainTick
local TYL_B_HasQueued = VB.TYL_B_HasQueued
local TYL_B_QueuedCount = VB.TYL_B_QueuedCount
local TYL_B_InvalidateTopologyAround = VB.TYL_B_InvalidateTopologyAround
local TYL_B_ResetStabilityAt = VB.TYL_B_ResetStabilityAt
local TYL_ClearTickCaches = U.TYL_ClearTickCaches
local TYL_DATA = Cfg.TYL_DATA
local TYL_DirtyTileAt = U.TYL_DirtyTileAt
local TYL_Floor = U.TYL_Floor
local TYL_ChunkW = U.TYL_ChunkW
local TYL_GetConfig = Cfg.TYL_GetConfig
local TYL_InvalidateConfig = Cfg.TYL_InvalidateConfig
local TYL_IsSquareInRange = Opt.TYL_IsSquareInRange
local TYL_IsXYInRange = Opt.TYL_IsXYInRange
local TYL_MarkTileDone = U.TYL_MarkTileDone
local TYL_NowMs = U.TYL_NowMs
local TYL_SquareAt = U.TYL_SquareAt
local TYL_TileKey = U.TYL_TileKey
local TYL_ToNumber = U.TYL_ToNumber
local TYL_TouchPlayerBox = MP.TYL_TouchPlayerBox
local TYL_UpdatePlayerBoxes = MP.TYL_UpdatePlayerBoxes
local TYL_Abs = math.abs
local TYL_Sqrt = math.sqrt

local function TYL_RingFor(x, y)
    local best = nil
    local boxes = TYL_C.boxList
    local cx = TYL_Floor(x / TYL_C.CHUNK)
    local cy = TYL_Floor(y / TYL_C.CHUNK)

    for i = 1, TYL_C.boxCount do
        local box = boxes[i]
        local d = TYL_Abs(cx - TYL_Floor(box.px / TYL_C.CHUNK))
        local dy = TYL_Abs(cy - TYL_Floor(box.py / TYL_C.CHUNK))

        if dy > d then
            d = dy
        end

        if best == nil or d < best then
            best = d
        end
    end

    if best == nil then
        return 0
    end

    if best > TYL_C.RING_MAX then
        best = TYL_C.RING_MAX
    end

    return best
end

local function TYL_InBaseRadius(x, y, radius)
    if radius <= 0 then
        return true
    end
    local boxes = TYL_C.boxList
    for i = 1, TYL_C.boxCount do
        local box = boxes[i]
        local r = box.r or radius
        local ax, ay = x - box.px, y - box.py
        if ax < 0 then ax = -ax end
        if ay < 0 then ay = -ay end
        if ax <= r and ay <= r then
            return true
        end
    end
    return false
end

local function TYL_ClassFor(x, y)
    local best = 3
    if TYL_C.lookOn and not TYL_InBaseRadius(x, y, TYL_C.lookRadius or 0) then
        return 3
    end
    local boxes = TYL_C.boxList

    for i = 1, TYL_C.boxCount do
        local box = boxes[i]
        local ax = x - box.px
        local ay = y - box.py

        if ax < 0 then ax = -ax end
        if ay < 0 then ay = -ay end

        if (ax > ay and ax or ay) <= TYL_C.VICINITY_R then
            best = 2
        end
    end

    local predTicks = TYL_C.predTicks
    local feet = TYL_C.footList

    for i = 1, TYL_C.footN do
        local f = TYL_C.footLast[feet[i]]

        if f and f.spd and f.spd >= TYL_C.WALK_MIN and f.dirx then
            local dx = x - f.x
            local dy = y - f.y
            local ahead = dx * f.dirx + dy * f.diry

            if ahead >= 0 then
                local lat = dx * f.diry - dy * f.dirx

                if lat < 0 then
                    lat = -lat
                end

                local cw = f.veh == 1 and (8 + f.spd * 12) or 5
                local pd = f.spd * predTicks

                if pd < TYL_C.PRED_MIN then
                    pd = TYL_C.PRED_MIN
                elseif pd > TYL_C.PRED_MAX then
                    pd = TYL_C.PRED_MAX
                end

                if lat <= cw and ahead <= pd then
                    local c = f.spd >= TYL_C.EMERGENCY_SPD and 0 or 1

                    if c < best then
                        best = c
                    end
                end
            end
        end
    end

    return best
end

local function TYL_Compact(h)
    local head, tail = h.head, h.tail
    if head < TYL_C.COMPACT_AT or head <= tail - head then
        return
    end
    local q, nq, n = h.q, TYL_C.NewArray(), 0
    for i = head, tail do
        n = n + 1
        nq[n] = q[i]
    end
    h.q, h.head, h.tail = nq, 1, n
end

local function TYL_PushRing(class, ring, job)
    local idx = class * TYL_C.RING_SPAN + ring
    local bucket = TYL_C.rings[idx]

    if bucket == nil then
        bucket = { q = TYL_C.NewArray(), head = 1, tail = 0 }
        TYL_C.rings[idx] = bucket
    end

    job.ring = idx
    job.rr = ring
    bucket.tail = bucket.tail + 1
    bucket.q[bucket.tail] = job

    if idx < TYL_C.ringMin then
        TYL_C.ringMin = idx
    end
end

local function TYL_PopRing()
    local r = TYL_C.ringMin
    local limit = TYL_C.RING_LIMIT

    while r < limit do
        local bucket = TYL_C.rings[r]

        if bucket == nil then
            r = r + 1
        else
            while bucket.head <= bucket.tail do
                local job = bucket.q[bucket.head]

                bucket.q[bucket.head] = nil
                bucket.head = bucket.head + 1

                if bucket.head > bucket.tail then
                    bucket.head = 1
                    bucket.tail = 0
                else
                    TYL_Compact(bucket)
                end

                if job ~= nil and TYL_C.queueSet[job.key] == job then
                    TYL_C.ringMin = r
                    return job, TYL_Floor(r / TYL_C.RING_SPAN)
                end
            end

            TYL_C.rings[r] = nil
            r = r + 1
        end
    end

    TYL_C.ringMin = limit

    return nil
end

local function TYL_FifoPush(fifo, value, cap)
    if fifo.count >= cap then
        return false
    end

    fifo.tail = fifo.tail + 1
    fifo.q[fifo.tail] = value
    fifo.count = fifo.count + 1

    return true
end

local function TYL_FifoPop(fifo)
    if fifo.count <= 0 then
        return nil
    end

    local value = fifo.q[fifo.head]
    fifo.q[fifo.head] = nil
    fifo.head = fifo.head + 1
    fifo.count = fifo.count - 1

    if fifo.head > fifo.tail then
        fifo.head = 1
        fifo.tail = 0
    else
        TYL_Compact(fifo)
    end

    return value
end

local function TYL_NewJob(x, y, z, key, a)
    local pool = TYL_C.jobPool
    local n = TYL_C.jobPoolN
    local job

    if n > 0 then
        job = pool[n]
        pool[n] = nil
        TYL_C.jobPoolN = n - 1
    else
        job = {}
    end

    job.x = x
    job.y = y
    job.z = z
    job.key = key
    job.a = a or 0
    job.t = TYL_C.tick

    return job
end

local function TYL_RecycleJob(job)
    if TYL_C.jobPoolN < TYL_C.JOB_POOL_CAP then
        TYL_C.jobPoolN = TYL_C.jobPoolN + 1
        TYL_C.jobPool[TYL_C.jobPoolN] = job
    end
end

local function TYL_MarkDirty(x, y, z)
    local cw = TYL_ChunkW()
    local k = ((TYL_Floor(x / cw) + 8192) * 16384 + (TYL_Floor(y / cw) + 8192)) * 32 + z
    local set = TYL_C.dirtySet

    if set[k] then
        return
    end

    local e = TYL_NewJob(TYL_Floor(x / cw), TYL_Floor(y / cw), z, k, 0)

    if not TYL_FifoPush(TYL_C.dirtyChunks, e, TYL_C.DIRTY_CAP) then
        TYL_RecycleJob(e)
        return
    end

    set[k] = true
end

local function TYL_DropJob(job)
    TYL_C.queueSet[job.key] = nil
    job.ring = nil
    TYL_C.pendingJobs = TYL_C.pendingJobs - 1
    TYL_C.PendAdd(job.x, job.y, job.z, -1)

    if TYL_C.pendingJobs < 0 then
        TYL_C.pendingJobs = 0
    end

    TYL_RecycleJob(job)
end

local function TYL_PromoteSig()
    local cw = TYL_ChunkW()
    local sig = 0
    for i = 1, TYL_C.footN do
        local f = TYL_C.footLast[TYL_C.footList[i]]
        if f and f.x then
            local oct = 25
            if f.dirx and (f.spd or 0) >= TYL_C.WALK_MIN then
                oct = TYL_Floor(f.dirx * 2 + 2.5) * 5 + TYL_Floor(f.diry * 2 + 2.5)
            end
            sig = (sig * 31 + TYL_Floor(f.x / cw) * 131 + TYL_Floor(f.y / cw) * 7 + oct) % 1000000007
        end
    end
    if sig ~= TYL_C.promoteSig then
        TYL_C.promoteSig = sig
        TYL_C.promoteLeft = TYL_C.RING_LIMIT + 1
    end
end

local function TYL_SweepStale(radius)
    TYL_PromoteSig()
    local promote = (TYL_C.promoteLeft or 0) > 0
    if (TYL_C.pendingJobs < TYL_C.SWEEP_MIN and not promote) or radius <= 0 then
        return
    end
    local dropRing = TYL_Floor(radius / 10) + 3
    local left = TYL_C.SWEEP_PER_TICK
    if TYL_C.pendingJobs < TYL_C.SWEEP_MIN then
        left = TYL_C.PROMOTE_PER_TICK
    end
    local limit = TYL_C.RING_LIMIT
    local r, i = TYL_C.sweepR, TYL_C.sweepI
    local rings, qs = TYL_C.rings, TYL_C.queueSet
    local visited = 0
    local live = TYL_C.sweepLive or 0
    while left > 0 and visited <= limit do
        local b = rings[r]
        if b == nil or i > b.tail then
            if b ~= nil and b.tail - b.head + 1 >= TYL_C.COMPACT_AT and live * 2 < b.tail - b.head + 1 then
                local q, nq, n = b.q, TYL_C.NewArray(), 0
                for k = b.head, b.tail do
                    local v = q[k]
                    if v ~= nil then
                        n = n + 1
                        nq[n] = v
                    end
                end
                b.q, b.head, b.tail = nq, 1, n
                left = left - n
            end
            live = 0
            r = r + 1
            if r >= limit then r = 0 end
            i = 0
            visited = visited + 1
            if promote then
                TYL_C.promoteLeft = TYL_C.promoteLeft - 1
                if TYL_C.promoteLeft <= 0 then
                    promote = false
                    if TYL_C.pendingJobs < TYL_C.SWEEP_MIN then
                        break
                    end
                end
            end
        else
            if i < b.head then i = b.head end
            local q = b.q
            while i <= b.tail and left > 0 do
                local job = q[i]
                if job ~= nil and qs[job.key] == job then
                    local jr = TYL_RingFor(job.x, job.y)
                    if jr > dropRing and not TYL_IsXYInRange(job.x, job.y, radius) then
                        q[i] = nil
                        local x, y, z = job.x, job.y, job.z
                        TYL_DropJob(job)
                        TYL_MarkDirty(x, y, z)
                        TYL_C.stats.sweptStale = (TYL_C.stats.sweptStale or 0) + 1
                    else
                        local cls = promote and TYL_ClassFor(job.x, job.y) or nil
                        if cls and (cls * TYL_C.RING_SPAN + jr <= r - TYL_C.RING_DRIFT
                            or (cls * TYL_C.RING_SPAN + jr < r and TYL_Floor(r / TYL_C.RING_SPAN) > cls)) then
                            q[i] = nil
                            TYL_PushRing(cls, jr, job)
                            TYL_C.stats.promoted = (TYL_C.stats.promoted or 0) + 1
                        else
                            live = live + 1
                        end
                    end
                elseif job ~= nil then
                    q[i] = nil
                end
                i = i + 1
                left = left - 1
            end
        end
    end
    TYL_C.sweepR, TYL_C.sweepI, TYL_C.sweepLive = r, i, live
end

local function TYL_EnqueueSquare(x, y, z, cfg, a, fromLedger)
    local key = TYL_TileKey(x, y, z)

    if TYL_C.doneTiles[key] ~= nil then
        TYL_C.stats.skipped = TYL_C.stats.skipped + 1
        return false, "done"
    end

    if TYL_C.queueSet[key] ~= nil then
        return false, "dupe"
    end

    if not TYL_IsXYInRange(x, y, cfg.optimization.radius) then
        TYL_C.stats.deferred = TYL_C.stats.deferred + 1
        return false, "deferred"
    end

    if TYL_C.pendingJobs >= TYL_C.JOB_CAP then
        TYL_C.stats.admitCapped = (TYL_C.stats.admitCapped or 0) + 1
        if not fromLedger then
            TYL_MarkDirty(x, y, z)
        end
        return false, "capped"
    end

    local ring = TYL_RingFor(x, y)
    local job = TYL_NewJob(x, y, z, key, a)

    TYL_C.queueSet[key] = job
    TYL_PushRing(TYL_ClassFor(x, y), ring, job)
    TYL_C.pendingJobs = TYL_C.pendingJobs + 1
    TYL_C.PendAdd(x, y, z, 1)
    TYL_C.stats.queued = TYL_C.stats.queued + 1

    if TYL_C.pendingJobs > TYL_C.stats.pendingPeak then
        TYL_C.stats.pendingPeak = TYL_C.pendingJobs
    end

    return true
end

local function TYL_RetryPush(x, y, z, key, a)
    local entry = TYL_NewJob(x, y, z, key, a)

    if TYL_FifoPush(TYL_C.retryQueue, entry, TYL_C.RETRY_CAP) then
        return true
    end

    TYL_C.stats.retryEvicted = TYL_C.stats.retryEvicted + 1
    TYL_MarkDirty(x, y, z)
    TYL_RecycleJob(entry)

    return false
end

local function TYL_ChunkLoaded(cell, ox, oy, cw, z)
    local m = cw - 1
    local h = TYL_Floor(cw / 2)
    return cell:getGridSquare(ox, oy, z) ~= nil or cell:getGridSquare(ox + m, oy, z) ~= nil
        or cell:getGridSquare(ox, oy + m, z) ~= nil or cell:getGridSquare(ox + m, oy + m, z) ~= nil
        or cell:getGridSquare(ox + h, oy + h, z) ~= nil
end

local function TYL_ReadmitDirty(e, cfg)
    local cell = TYL_C.cell
    local cw = TYL_ChunkW()
    local ox, oy = e.x * cw, e.y * cw
    local pending = false
    local seen = false

    if not cell or not TYL_ChunkLoaded(cell, ox, oy, cw, e.z) then
        TYL_C.stats.dirtyUnloadedDrops = (TYL_C.stats.dirtyUnloadedDrops or 0) + 1
        return false
    end

    for lx = 0, cw - 1 do
        local x = ox + lx

        for ly = 0, cw - 1 do
            local y = oy + ly
            local key = TYL_TileKey(x, y, e.z)

            if TYL_C.doneTiles[key] == nil and TYL_C.queueSet[key] == nil then
                if TYL_IsXYInRange(x, y, cfg.optimization.radius) then
                    if cell and cell:getGridSquare(x, y, e.z) then
                        local _, why = TYL_EnqueueSquare(x, y, e.z, cfg, nil, true)
                        if why == "capped" then
                            pending = true
                        end
                        seen = true
                    end
                else
                    pending = true
                end
            end
        end
    end

    if seen then
        TYL_C.stats.readmitted = TYL_C.stats.readmitted + 1
    end

    return pending
end

local TYL_EnterE = { x = 0, y = 0, z = 0 }
local function TYL_EnterChunk(cx, cy, cfg)
    local base = ((cx + 8192) * 16384 + (cy + 8192)) * 32
    local set = TYL_C.dirtySet
    for z = 0, 7 do
        if set[base + z] then
            TYL_EnterE.x, TYL_EnterE.y, TYL_EnterE.z = cx, cy, z
            TYL_ReadmitDirty(TYL_EnterE, cfg)
            TYL_C.stats.enterAdmits = (TYL_C.stats.enterAdmits or 0) + 1
        end
    end
end
local function TYL_AdmitEnteringChunks(cfg)
    if TYL_C.dirtyChunks.count <= 0 then
        return
    end
    local cw = TYL_ChunkW()
    for i = 1, TYL_C.boxCount do
        local b = TYL_C.boxList[i]
        if b and b.minX and (b.minX ~= b._tx0 or b.minY ~= b._ty0 or b.maxX ~= b._tx1 or b.maxY ~= b._ty1) then
            local cx0, cx1 = TYL_Floor(b.minX / cw), TYL_Floor(b.maxX / cw)
            local cy0, cy1 = TYL_Floor(b.minY / cw), TYL_Floor(b.maxY / cw)
            local o0, o1, p0, p1 = b._tc0, b._tc1, b._tr0, b._tr1
            b._tx0, b._ty0, b._tx1, b._ty1 = b.minX, b.minY, b.maxX, b.maxY
            b._tc0, b._tc1, b._tr0, b._tr1 = cx0, cx1, cy0, cy1
            for cx = cx0, cx1 do
                for cy = cy0, cy1 do
                    if cx == cx0 or cx == cx1 or cy == cy0 or cy == cy1
                        or o0 == nil or cx <= o0 or cx >= o1 or cy <= p0 or cy >= p1 then
                        TYL_EnterChunk(cx, cy, cfg)
                    end
                end
            end
        end
    end
end

local function TYL_ChunkBucket(x, y)
    local last = TYL_C.CHUNK_BUCKETS
    if x == nil then
        return last
    end
    local cw = TYL_ChunkW()
    local cx = x + cw * 0.5
    local cy = y + cw * 0.5
    local best = last
    if TYL_C.lookOn then
        local rr = TYL_C.lookRadius or 0
        if not (TYL_InBaseRadius(x, y, rr) or TYL_InBaseRadius(x + cw - 1, y, rr)
            or TYL_InBaseRadius(x, y + cw - 1, rr) or TYL_InBaseRadius(x + cw - 1, y + cw - 1, rr)) then
            return last
        end
    end
    local feet = TYL_C.footList
    for i = 1, TYL_C.footN do
        local f = TYL_C.footLast[feet[i]]
        if f and f.x then
            local dx = cx - f.x
            local dy = cy - f.y
            local d = TYL_Sqrt(dx * dx + dy * dy)
            local dc = d / cw
            local tier = 3
            if dc <= 1.5 then
                tier = 0
            elseif f.dirx and (f.spd or 0) >= TYL_C.WALK_MIN then
                local cos = (dx * f.dirx + dy * f.diry) / d
                local lat = dx * f.diry - dy * f.dirx
                if lat < 0 then lat = -lat end
                local cwid = cw * 1.5 + (f.veh == 1 and f.spd * 12 or 0)
                if cos > 0 and lat <= cwid then
                    tier = 1
                elseif cos > 0.5 then
                    tier = 2
                elseif cos > -0.3 then
                    tier = 3
                else
                    tier = 4
                end
            end
            local band = dc < 3 and 0 or (dc < 6 and 1 or (dc < 12 and 2 or 3))
            local b = tier * 4 + band + 1
            if b < best then
                best = b
            end
        end
    end
    return best
end

local function TYL_PushChunkRec(rec)
    local k = TYL_ChunkBucket(rec.x, rec.y)
    local b = TYL_C.chunkBuckets[k]
    if b == nil then
        b = { q = TYL_C.NewArray(), h = 1, t = 0 }
        TYL_C.chunkBuckets[k] = b
    end
    b.t = b.t + 1
    b.q[b.t] = rec
    TYL_C.chunkQN = TYL_C.chunkQN + 1
end

local function TYL_ReprioChunks()
    TYL_C.chunkReprio = false
    TYL_C.chunkReprioTick = TYL_C.tick
    TYL_C.chunkSortN = TYL_C.chunkQN
    if TYL_C.chunkQN < 2 then
        return
    end
    local all, n = {}, 0
    for k = 1, TYL_C.CHUNK_BUCKETS do
        local b = TYL_C.chunkBuckets[k]
        if b then
            for i = b.h, b.t do
                n = n + 1
                all[n] = b.q[i]
            end
        end
    end
    TYL_C.chunkBuckets = {}
    TYL_C.chunkQN = 0
    for i = 1, n do
        TYL_PushChunkRec(all[i])
    end
    TYL_C.stats.chunkReprios = (TYL_C.stats.chunkReprios or 0) + 1
end

local function TYL_PopChunk()
    if TYL_C.chunkQN <= 0 then
        return nil
    end
    if TYL_C.chunkReprio and TYL_C.tick - TYL_C.chunkReprioTick >= TYL_C.CHUNK_REPRIO_MIN_TICKS then
        TYL_ReprioChunks()
    end
    for k = 1, TYL_C.CHUNK_BUCKETS do
        local b = TYL_C.chunkBuckets[k]
        if b and b.h <= b.t then
            local rec = b.q[b.h]
            b.q[b.h] = nil
            b.h = b.h + 1
            if b.h > b.t then
                b.h, b.t = 1, 0
            end
            TYL_C.chunkQN = TYL_C.chunkQN - 1
            return rec.c
        end
    end
    TYL_C.chunkQN = 0
    return nil
end

local function TYL_CheckChunkReprio()
    if TYL_C.chunkQN < 2 then
        TYL_C.chunkSortN = TYL_C.chunkQN
        return
    end
    local cw = TYL_ChunkW()
    local sig = 0
    for i = 1, TYL_C.footN do
        local f = TYL_C.footLast[TYL_C.footList[i]]
        if f and f.x then
            local oct = 25
            if f.dirx and (f.spd or 0) >= TYL_C.WALK_MIN then
                oct = TYL_Floor(f.dirx * 2 + 2.5) * 5 + TYL_Floor(f.diry * 2 + 2.5)
            end
            sig = (sig * 31 + TYL_Floor(f.x / cw) * 131 + TYL_Floor(f.y / cw) * 7 + oct) % 1000000007
        end
    end
    if sig ~= TYL_C.chunkSig or TYL_C.chunkQN > TYL_C.chunkSortN * 2 + 16 then
        TYL_C.chunkSig = sig
        TYL_C.chunkReprio = true
    end
end

local function TYL_OnVegConfigChanged(cfg)
    U.TYL_ClearDone()
    TYL_C.stats.reconcileRequeues = (TYL_C.stats.reconcileRequeues or 0) + 1
    local cw = TYL_ChunkW()
    local radius = TYL_ToNumber(cfg.optimization.radius) or 0
    local R = TYL_C.SCAN_HORIZON
    if radius > 0 and radius < R then
        R = radius
    end
    for i = 1, TYL_C.footN do
        local f = TYL_C.footLast[TYL_C.footList[i]]
        if f and f.x and f.y then
            for z = 0, 3 do
                if z ~= (f.z or 0) then
                    for cy = f.y - R, f.y + R, cw do
                        for cx = f.x - R, f.x + R, cw do
                            TYL_MarkDirty(cx, cy, z)
                        end
                    end
                end
            end
        end
    end
    print("TYL: vegetation settings changed - existing areas are being reconciled incrementally")
end

local function TYL_AdmitChunkLevel(chunk, z, cfg)
    local state = TYL_C.chunkState
    local cm = TYL_ChunkW() - 1

    for lx = 0, cm do
        for ly = 0, cm do
            local square = chunk:getGridSquare(lx, ly, z)

            if square ~= nil then
                local x, y

                if state.ox == nil then
                    local gx = TYL_ToNumber(square:getX())
                    local gy = TYL_ToNumber(square:getY())

                    if not gx or not gy then
                        return
                    end

                    x = TYL_Floor(gx)
                    y = TYL_Floor(gy)
                    state.ox = x - lx
                    state.oy = y - ly
                else
                    x = state.ox + lx
                    y = state.oy + ly
                end

                TYL_C.stats.squaresLoaded = TYL_C.stats.squaresLoaded + 1

                local key = TYL_TileKey(x, y, z)

                if TYL_C.doneTiles[key] ~= nil then
                    TYL_C.stats.skipped = TYL_C.stats.skipped + 1
                elseif TYL_C.queueSet[key] == nil then
                    if TYL_C.pendingJobs >= TYL_C.JOB_CAP then
                        TYL_C.stats.admitCapped = (TYL_C.stats.admitCapped or 0) + 1
                        TYL_MarkDirty(x, y, z)
                        return
                    elseif TYL_IsXYInRange(x, y, cfg.optimization.radius) then
                        local job = TYL_NewJob(x, y, z, key, 0)

                        TYL_C.queueSet[key] = job
                        TYL_PushRing(TYL_ClassFor(x, y), TYL_RingFor(x, y), job)
                        TYL_C.pendingJobs = TYL_C.pendingJobs + 1
                        TYL_C.PendAdd(x, y, z, 1)
                        TYL_C.stats.queued = TYL_C.stats.queued + 1

                        if TYL_C.pendingJobs > TYL_C.stats.pendingPeak then
                            TYL_C.stats.pendingPeak = TYL_C.pendingJobs
                        end
                    else
                        TYL_C.stats.deferred = TYL_C.stats.deferred + 1
                        TYL_MarkDirty(x, y, z)
                    end
                end
            end
        end
    end
end

local function TYL_AdmitChunk(chunk, cfg)
    local state = TYL_C.chunkState
    state.ox, state.oy = nil, nil

    for z = 0, 7 do
        if not pcall(TYL_AdmitChunkLevel, chunk, z, cfg) then
            if state.ox and state.oy then
                TYL_MarkDirty(state.ox, state.oy, z)
            end

            state.ox, state.oy = nil, nil
            TYL_C.stats.chunkScanFails = TYL_C.stats.chunkScanFails + 1
        end
    end
end

local TYL_SCAN_OCT = { 0, 7, 6, 1, 0, 5, 2, 3, 4 }

local function TYL_ScanOctant(bx, by)
    local ix = (bx or 0) + 1
    local iy = (by or 0) + 1

    return TYL_SCAN_OCT[ix * 3 + iy + 1] or 0
end

local function TYL_ScanTileXY(scan)
    local r = scan.r

    if r == 0 then
        return scan.ax, scan.ay
    end

    local len = 8 * r
    local k = (scan.off + scan.i) % len

    local dx, dy

    if k < 2 * r then
        dx = -r + k
        dy = -r
    elseif k < 4 * r then
        dx = r
        dy = -r + (k - 2 * r)
    elseif k < 6 * r then
        dx = r - (k - 4 * r)
        dy = r
    else
        dx = -r
        dy = r - (k - 6 * r)
    end

    return scan.ax + dx, scan.ay + dy
end

local function TYL_ScanAdvance(scan)
    local len = (scan.r == 0) and 1 or (8 * scan.r)

    scan.i = scan.i + 1

    if scan.i >= len then
        scan.r = scan.r + 1
        scan.i = 0
        scan.off = TYL_ScanOctant(scan.bx, scan.by) * scan.r

        if scan.r > scan.sr then
            scan.done = true
        end
    end
end

function TYL_ScanDebugStep(player)
    local last = player and TYL_C.footLast[player]
    local scan = last and last.scan

    if not scan or scan.done then
        return nil
    end

    local x, y = TYL_ScanTileXY(scan)

    TYL_ScanAdvance(scan)

    return x, y, scan.z
end

local function TYL_ScanReset(last, px, py, radius, mvx, mvy)
    local sr = TYL_C.SCAN_HORIZON

    if radius > 0 and radius < sr then
        sr = radius
    end

    local bx = mvx or 0
    local by = mvy or 0

    if bx > 1 then
        bx = 1
    elseif bx < -1 then
        bx = -1
    end

    if by > 1 then
        by = 1
    elseif by < -1 then
        by = -1
    end

    local scan = {
        ax = px,
        ay = py,
        z = last.z or 0,
        sr = sr,
        r = 0,
        i = 0,
        off = 0,
        bx = bx,
        by = by,
        done = false,
    }

    last.scan = scan
    last.scanRadius = radius

    TYL_C.stats.sweepRows = TYL_C.stats.sweepRows + 1

    local ff = 0

    while not scan.done and ff < TYL_C.SCAN_FASTFWD do
        local x, y = TYL_ScanTileXY(scan)
        local key = TYL_TileKey(x, y, scan.z)

        if TYL_C.doneTiles[key] == nil and TYL_C.queueSet[key] == nil then
            break
        end

        TYL_ScanAdvance(scan)
        ff = ff + 1
    end
end

local TYL_SCAN_UNIT_PROBE = 16

local function TYL_ScanStep(last, cfg, cell)
    local scan = last.scan

    if not scan or scan.done then
        return 0
    end

    local x, y = TYL_ScanTileXY(scan)
    local z = scan.z
    local key = TYL_TileKey(x, y, z)
    local units = 1

    if TYL_C.doneTiles[key] == nil and TYL_C.queueSet[key] == nil then
        units = TYL_SCAN_UNIT_PROBE

        local sq = TYL_SquareAt(x, y, z)

        if sq then
            TYL_EnqueueSquare(x, y, z, cfg)
        end
    end

    TYL_ScanAdvance(scan)
    TYL_C.stats.sweepCoords = TYL_C.stats.sweepCoords + 1

    return units
end

TYL_C.holdNear = function(x, y, r)
    local n = TYL_C.footN or 0
    if n == 0 then
        return true
    end
    for i = 1, n do
        local last = TYL_C.footLast[TYL_C.footList[i]]
        if last and last.x ~= nil then
            local dx, dy = x - last.x, y - last.y
            if dx < 0 then dx = -dx end
            if dy < 0 then dy = -dy end
            if dx <= r and dy <= r then
                return true
            end
        end
    end
    return false
end

local function TYL_CapScale(cfg)
    local sp = TYL_DATA and TYL_DATA.speedProfiles
    local prof = cfg and sp and sp[cfg.generationSpeed or 3]
    local k = TYL_ToNumber(prof and prof.capScale) or 1
    if cfg and cfg.lowMemory and k > 1 then
        k = 1
    end
    return k
end

local function TYL_FrameCapMs(cfg)
    local fe = TYL_C.frameEMA
    if not fe or fe <= 0 then
        return nil
    end
    local spd, veh = 0, false
    for i = 1, TYL_C.footN do
        local f = TYL_C.footLast[TYL_C.footList[i]]
        if f and (f.spd or 0) > spd then
            spd, veh = f.spd, f.veh == 1
        end
    end
    local share
    if spd >= TYL_C.DRIVE_SPD or (veh and spd >= TYL_C.WALK_MIN) then
        share = TYL_C.CAP_SHARE_DRIVE
    elseif spd >= TYL_C.WALK_MIN then
        share = TYL_C.CAP_SHARE_MOVE
    elseif TYL_C.catchup then
        share = TYL_C.CAP_SHARE_IDLE
    else
        share = TYL_C.CAP_SHARE_BASE
    end
    share = share * TYL_CapScale(cfg)
    if share > 0.6 then
        share = 0.6
    end
    local cap = fe * share
    if cap < TYL_C.CAP_MIN_MS then
        cap = TYL_C.CAP_MIN_MS
    end
    return cap
end

local function TYL_TickBudgetMs(cfg)
    local budget = TYL_ToNumber(cfg and cfg.budgetMs) or TYL_C.FALLBACK_BUDGET_MS

    if budget < 1 then
        budget = 1
    end

    local boxes = TYL_C.boxCount
    local credit = 1

    if boxes > 1 then
        local cap = TYL_ToNumber(cfg and cfg.mpCreditCap) or 2.5
        credit = 1 + 0.25 * (boxes - 1)

        if credit > cap then
            credit = cap
        end

        budget = budget * credit
    end

    budget = budget * TYL_C.adaptScale

    if TYL_C.catchup then
        local room = TYL_C.ADAPT_TARGET_MS * 0.9 - (TYL_C.frameEMA - TYL_C.tylEMA) - budget
        local extra = budget * (TYL_C.CATCHUP_SCALE - 1)
        if room < extra then extra = room end
        if extra > 0 then
            budget = budget + extra
        end
    end

    local cap = TYL_FrameCapMs(cfg)
    TYL_C.frameCap = cap
    if cap and budget > cap then
        budget = cap
    end

    local p = TYL_C.perf

    if p.on and p.w then
        local w = p.w
        w.budgetSum = w.budgetSum + budget
        w.budgetN = w.budgetN + 1
        w.creditSum = w.creditSum + credit
        w.boxesSum = w.boxesSum + boxes
        w.boxesN = w.boxesN + 1
        p.curBudget = budget
    end

    return budget
end

local function TYL_BlendBudgetMs(cfg)
    local budget = TYL_ToNumber(cfg and cfg.blendBudgetMs) or TYL_C.FALLBACK_BLEND_MS
    local share = (TYL_ToNumber(cfg and cfg.budgetMs) or TYL_C.FALLBACK_BUDGET_MS) * TYL_C.BLEND_SHARE

    if budget > share then
        budget = share
    end

    if budget < 1 then
        budget = 1
    end

    local boxes = TYL_C.boxCount

    if boxes > 1 then
        local cap = TYL_ToNumber(cfg and cfg.mpCreditCap) or 2.5
        local credit = 1 + 0.25 * (boxes - 1)

        if credit > cap then
            credit = cap
        end

        budget = budget * credit
    end

    return budget * TYL_C.adaptScale
end

local function TYL_RunProducers(cfg, deadline, budgetMs)
    local cell = TYL_C.cell

    if not cell then
        return
    end

    local chunksLeft = TYL_C.CHUNK_ADMIT_SAFETY

    while chunksLeft >= 1 do
        local chunk = TYL_PopChunk()

        if not chunk then
            break
        end

        chunksLeft = chunksLeft - 1

        TYL_AdmitChunk(chunk, cfg)
        TYL_C.stats.chunksAdmitted = (TYL_C.stats.chunksAdmitted or 0) + 1

        if TYL_NowMs() > deadline then
            TYL_C.stats.prodStops = TYL_C.stats.prodStops + 1
            return
        end
    end

    if (TYL_C.tick % TYL_C.DIRTY_EVERY) == 0 then
        local n = TYL_C.DIRTY_PER_PASS

        while n > 0 do
            local e = TYL_FifoPop(TYL_C.dirtyChunks)

            if not e then break end

            TYL_C.dirtySet[e.key] = nil

            if TYL_ReadmitDirty(e, cfg) then
                if TYL_FifoPush(TYL_C.dirtyChunks, e, TYL_C.DIRTY_CAP) then
                    TYL_C.dirtySet[e.key] = true
                else
                    TYL_RecycleJob(e)
                end
            else
                TYL_RecycleJob(e)
            end

            n = n - 1
        end

        if TYL_NowMs() > deadline then
            return
        end
    end

    local offers = TYL_C.RETRY_OFFER_BASE + budgetMs * TYL_C.RETRY_OFFER_PER_MS

    while offers >= 1 and TYL_C.retryQueue.count > 0 do
        offers = offers - 1

        local entry = TYL_FifoPop(TYL_C.retryQueue)

        if not entry then
            break
        end

        TYL_C.stats.retryOffers = TYL_C.stats.retryOffers + 1

        if TYL_C.doneTiles[entry.key] ~= nil or TYL_C.queueSet[entry.key] ~= nil then
            TYL_C.stats.retryDropped = TYL_C.stats.retryDropped + 1
            TYL_RecycleJob(entry)
        else
            local ok, reason = TYL_EnqueueSquare(entry.x, entry.y, entry.z, cfg, entry.a)

            if ok or (reason ~= "deferred" and reason ~= "capped") then
                TYL_RecycleJob(entry)
            else
                local a = entry.a + 1

                if a >= TYL_C.RETRY_ATTEMPTS then
                    TYL_C.stats.retryEvicted = TYL_C.stats.retryEvicted + 1
                    TYL_MarkDirty(entry.x, entry.y, entry.z)
                    TYL_RecycleJob(entry)
                else
                    entry.a = a

                    if not TYL_FifoPush(TYL_C.retryQueue, entry, TYL_C.RETRY_CAP) then
                        TYL_C.stats.retryEvicted = TYL_C.stats.retryEvicted + 1
                        TYL_MarkDirty(entry.x, entry.y, entry.z)
                        TYL_RecycleJob(entry)
                    end
                end
            end
        end
    end

    local unitsLeft = TYL_C.SCAN_UNIT_BASE + budgetMs * TYL_C.SCAN_UNITS_PER_MS

    while unitsLeft > 0 do
        local stepped = false

        for i = 1, TYL_C.footN do
            local last = TYL_C.footLast[TYL_C.footList[i]]

            if last and last.scan and not last.scan.done then
                unitsLeft = unitsLeft - TYL_ScanStep(last, cfg, cell)

                stepped = true

                if unitsLeft <= 0 then
                    break
                end
            end
        end

        if not stepped then
            break
        end
    end
end

local function TYL_DrainQueues(cfg, deadline, budgetMs)
    local cell = TYL_C.cell

    if not cell then
        return
    end

    if TYL_C.pendingJobs == 0 then
        return
    end

    local hardCap = TYL_C.DRAIN_MIN_SQUARES + budgetMs * TYL_C.DRAIN_SQUARES_PER_MS
    local radius = TYL_ToNumber(cfg and cfg.optimization.radius) or 0
    local dropRing = 999

    if radius > 0 then
        dropRing = TYL_Floor(radius / 10) + 3
    end

    TYL_SweepStale(radius)

    local processed = 0
    local reclass = 96
    local discards = hardCap * 8

    while processed < hardCap do
        local job, poppedClass = TYL_PopRing()

        if not job then
            return
        end

        local x = job.x
        local y = job.y
        local z = job.z
        local key = job.key
        local a0 = job.a or 0

        local class = TYL_ClassFor(x, y)

        if class == 3 and TYL_C.tick - (job.t or TYL_C.tick) > TYL_C.JOB_AGE_PROMOTE
            and TYL_InBaseRadius(x, y, radius) then
            class = 2
        end

        local ring = TYL_RingFor(x, y)

        if ring > dropRing and not TYL_IsXYInRange(x, y, radius) then
            TYL_DropJob(job)
            TYL_MarkDirty(x, y, z)
            TYL_C.stats.droppedRange = TYL_C.stats.droppedRange + 1
            discards = discards - 1
            if discards <= 0 then
                return
            end
        elseif reclass > 0 and (class ~= poppedClass
            or ring - job.rr >= TYL_C.RING_DRIFT or job.rr - ring >= TYL_C.RING_DRIFT) then
            reclass = reclass - 1
            TYL_C.stats.reclassed = TYL_C.stats.reclassed + 1
            TYL_PushRing(class, ring, job)
        else
            TYL_DropJob(job)

            processed = processed + 1

            local square = cell:getGridSquare(x, y, z)

            if not square then
                TYL_C.stats.droppedUnloaded = TYL_C.stats.droppedUnloaded + 1
                TYL_MarkDirty(x, y, z)

                local a = a0 + 1

                if a >= TYL_C.RETRY_ATTEMPTS then
                    TYL_C.stats.retryEvicted = TYL_C.stats.retryEvicted + 1
                else
                    TYL_RetryPush(x, y, z, key, a)
                end
            else
                local tq = TYL_NowMs()
                local logOn = cfg.perfLog
                local h0 = logOn and (collectgarbage("count")) or 0
                if logOn then TYL_C.stageMs = {} end
                local ok, processedFlag, deferredFlag = pcall(TYL_ProcessLoadedSquare, square, cfg, nil, x, y, z)
                local dq = TYL_NowMs() - tq
                local SQ = TYL_C.spkSq
                if dq > SQ.ms then
                    SQ.ms, SQ.x, SQ.y, SQ.z = dq, x, y, z
                    if logOn then
                        local h1 = (collectgarbage("count")) or 0
                        local t, parts = TYL_C.stageMs or {}, {}
                        for i = 1, #TYL_C.STAGE_NAMES do
                            local nm = TYL_C.STAGE_NAMES[i]
                            if t[nm] then parts[#parts + 1] = string.format("%s=%.0f", nm, t[nm]) end
                        end
                        SQ.detail = string.format(" [stages %s | heap %.0f->%.0f MB%s]", table.concat(parts, " "),
                            (h0 or 0) / 1024, h1 / 1024, ((h0 or 0) - h1 > 51200) and " GC" or "")
                    end
                end
                TYL_C.stageMs = nil

                if not ok then
                    TYL_C.stats.ruleFails = TYL_C.stats.ruleFails + 1

                    if TYL_C.stats.ruleFails <= TYL_C.RULEFAIL_DIRTY_CAP then
                        TYL_MarkDirty(x, y, z)
                    end

                    if TYL_C.stats.ruleFails <= 5 then
                        print("TYL: ruleset failure at " .. x .. "," .. y .. "," .. z .. " - " .. tostring(processedFlag))
                    end

                    processedFlag = false
                elseif processedFlag == false and deferredFlag then
                    TYL_MarkDirty(x, y, z)
                    TYL_C.stats.drainDeferred = TYL_C.stats.drainDeferred + 1
                end

                TYL_C.stats.drained = TYL_C.stats.drained + 1

                if processedFlag and not TYL_C.genAnnounced then
                    TYL_C.genAnnounced = true
                    info("TYL: generation active (first square sealed)")
                end
            end
        end

        if TYL_NowMs() > deadline then
            TYL_C.stats.budgetStops = TYL_C.stats.budgetStops + 1
            return
        end
    end
end

local function TYL_OnSquareLoaded(square)
    if isClient() or not square then
        return
    end

    TYL_C.stats.squaresLoaded = TYL_C.stats.squaresLoaded + 1

    local gx = TYL_ToNumber(square:getX())
    local gy = TYL_ToNumber(square:getY())
    local gz = TYL_ToNumber(square:getZ())

    if not gx or not gy or not gz then
        return
    end

    local x = TYL_Floor(gx)
    local y = TYL_Floor(gy)
    local z = TYL_Floor(gz)

    if z < 0 or z > 7 then
        return
    end

    local key = TYL_TileKey(x, y, z)

    if TYL_C.doneTiles[key] ~= nil or TYL_C.queueSet[key] ~= nil then
        return
    end

    local cfg = TYL_GetConfig()

    if not cfg then
        return
    end

    TYL_EnqueueSquare(x, y, z, cfg)
end

local function TYL_OnChunkLoaded(chunk)
    TYL_C.chunkLoads = (TYL_C.chunkLoads or 0) + 1
    if isClient() or not chunk then
        return
    end

    if not chunk.getGridSquare then
        return
    end

    TYL_C.stats.chunksLoaded = TYL_C.stats.chunksLoaded + 1

    local mx, my

    local cm = TYL_ChunkW() - 1

    for lx = 0, cm do
        for ly = 0, cm do
            local square = chunk:getGridSquare(lx, ly, 0)

            if square then
                local gx = TYL_ToNumber(square:getX())
                local gy = TYL_ToNumber(square:getY())

                if gx and gy then
                    mx = TYL_Floor(gx) - lx
                    my = TYL_Floor(gy) - ly
                end

                break
            end
        end

        if mx then
            break
        end
    end

    if TYL_C.chunkQN + 1 > TYL_C.CHUNK_QUEUE_CAP then
        TYL_C.stats.chunkScanDrops = TYL_C.stats.chunkScanDrops + 1

        if mx and my then
            TYL_MarkDirty(mx, my, 0)
        end

        return
    end

    TYL_PushChunkRec({ c = chunk, x = mx, y = my })

    local depth = TYL_C.chunkQN

    if depth > TYL_C.stats.chunkQueuePeak then
        TYL_C.stats.chunkQueuePeak = depth
    end
end

local function TYL_OnPlayerMoved(player)
    if isClient() or not player then
        return
    end

    local pxRaw = TYL_ToNumber(player:getX())
    local pyRaw = TYL_ToNumber(player:getY())
    local pzRaw = TYL_ToNumber(player:getZ())

    if not pxRaw or not pyRaw or not pzRaw then
        return
    end

    local playerX = TYL_Floor(pxRaw)
    local playerY = TYL_Floor(pyRaw)
    local playerZ = TYL_Floor(pzRaw)

    local last = TYL_C.footLast[player]

    if last and last.x == playerX and last.y == playerY and last.z == playerZ then
        return
    end

    local cfg = TYL_GetConfig()

    if not cfg then
        return
    end

    local radius = TYL_ToNumber(cfg.optimization.radius) or 0

    if radius < 0 then
        radius = 0
    end

    if not last then
        last = {}
        TYL_C.footLast[player] = last
    end

    if not last.listed then
        last.listed = true
        local n = TYL_C.footN + 1
        TYL_C.footN = n
        TYL_C.footList[n] = player
    end

    local mvx = 0
    local mvy = 0

    if last.x ~= nil then
        mvx = playerX - last.x
        mvy = playerY - last.y

        local dist = TYL_Sqrt(mvx * mvx + mvy * mvy)

        if dist >= 1 and dist <= 40 then
            TYL_C.lastMoveTick = TYL_C.tick
            local dt = TYL_C.tick - (last.moveTick or TYL_C.tick)

            if dt < 1 then
                dt = 1
            end

            local inst = dist / dt

            if inst > 2.5 then
                inst = 2.5
            end

            local spd = last.spd or 0

            if inst > spd * 2 then
                spd = inst
            else
                spd = spd * 0.6 + inst * 0.4
            end

            last.spd = spd
            last.dirx = mvx / dist
            last.diry = mvy / dist
        end

        if mvx > 32 then
            mvx = 32
        elseif mvx < -32 then
            mvx = -32
        end

        if mvy > 32 then
            mvy = 32
        elseif mvy < -32 then
            mvy = -32
        end
    end

    last.moveTick = TYL_C.tick
    last.x, last.y, last.z = playerX, playerY, playerZ
    last.mvx, last.mvy = mvx, mvy

    local veh = 0

    if player.getVehicle then
        local ok, v = pcall(player.getVehicle, player)

        if ok and v ~= nil and v ~= false then
            local ok2, kmh = pcall(v.getCurrentSpeedKmHour, v)

            if ok2 and type(kmh) == "number" then
                veh = 1
            end
        end
    end

    last.veh = veh

    TYL_TouchPlayerBox(player, playerX, playerY, playerZ, cfg)

    local sig = TYL_C.SIG_CHUNK
    local sigX = TYL_Floor(playerX / sig)
    local sigY = TYL_Floor(playerY / sig)

    if last.sigX == sigX and last.sigY == sigY and last.sigZ == playerZ then
        return
    end

    last.sigX, last.sigY, last.sigZ = sigX, sigY, playerZ
    TYL_C.stats.crossings = TYL_C.stats.crossings + 1

    if not TYL_C.bootReady then
        return
    end

    TYL_ScanReset(last, playerX, playerY, radius, mvx, mvy)
end

local GOV_GROW_MS = 0.2
local GOV_PROBE_MS = 0.01
local GOV_MIN_MS = 0.5
local GOV_STUCK_TICKS = 180

local function TYL_GearTotal(cfg)
    local b = TYL_ToNumber(cfg and cfg.budgetMs) or TYL_C.FALLBACK_BUDGET_MS
    local bb = TYL_ToNumber(cfg and cfg.blendBudgetMs) or TYL_C.FALLBACK_BLEND_MS
    if bb > b * TYL_C.BLEND_SHARE then bb = b * TYL_C.BLEND_SHARE end
    local credit = 1
    local boxes = TYL_C.boxCount
    if boxes > 1 then
        local cap = TYL_ToNumber(cfg and cfg.mpCreditCap) or 2.5
        credit = 1 + 0.25 * (boxes - 1)
        if credit > cap then credit = cap end
    end
    return (b + bb) * credit, b + bb
end

local function TYL_RunFrame(cfg, budgetMs)
    TYL_C.heavyDefer = not (cfg and cfg.instant)
    TYL_C.lastHeavyMs, TYL_C.lastHeavyKind = 0, nil
    local hj = TYL_C.HeavyPop and TYL_C.HeavyPop()
    if hj then
        local th = TYL_NowMs()
        TYL_C.HeavyRunJob(hj)
        local dh = TYL_NowMs() - th
        TYL_C.lastHeavyMs, TYL_C.lastHeavyKind = dh, hj.kind
        TYL_C.stats.heavyRun = (TYL_C.stats.heavyRun or 0) + 1
        if dh > (TYL_C.stats.heavyMaxMs or 0) then TYL_C.stats.heavyMaxMs = dh end
        budgetMs = budgetMs - dh
        if budgetMs < 0.5 then
            return
        end
    end
    local ts = TYL_NowMs()

    local drained = TYL_C.stats.drained - TYL_C.lastDrained
    TYL_C.lastDrained = TYL_C.stats.drained
    TYL_C.drainEMA = TYL_C.drainEMA * 0.9 + drained * 0.1

    local ema = TYL_C.drainEMA

    if ema < 1 then
        ema = 1
    end

    local pt = TYL_C.pendingJobs / ema + 60

    if pt > 300 then
        pt = 300
    end

    TYL_C.predTicks = pt

    local p = TYL_C.perf
    local tp = TYL_NowMs()

    if p.on and p.w then
        p.w.active = p.w.active + 1
    end

    TYL_RunProducers(cfg, ts + budgetMs * TYL_C.PRODUCER_BUDGET_SHARE, budgetMs)

    if p.on and p.w then
        local w = p.w
        local d = TYL_NowMs() - tp
        w.prodMs = w.prodMs + d
        if d > w.prodMax then w.prodMax = d end
        w.tickProd = d
    end

    local td = TYL_NowMs()

    TYL_DrainQueues(cfg, ts + budgetMs, budgetMs)

    if p.on and p.w then
        local w = p.w
        local d = TYL_NowMs() - td
        w.drainMs = w.drainMs + d
        if d > w.drainMax then w.drainMax = d end
        w.tickDrain = d
    end

    TYL_C.stats.msSched = TYL_C.stats.msSched + (TYL_NowMs() - ts)
end

local function TYL_InstantPass(cfg)
    local R = cfg.instantRadius or 30
    local radius = TYL_ToNumber(cfg.optimization.radius) or 0
    if radius > 0 and R > radius then
        R = radius
    end
    TYL_C.instantR = R
    TYL_C.heavyDefer = false
    local cell = TYL_C.cell
    if not cell or not TYL_C.bootReady then
        return 0
    end
    local sig = TYL_C.chunkLoads or 0
    for i = 1, TYL_C.footN do
        local f = TYL_C.footLast[TYL_C.footList[i]]
        if f and f.x then
            sig = sig * 31 + f.x * 7 + f.y * 13 + (f.z or 0)
        end
    end
    if sig == TYL_C.instSig and (TYL_C.instLeft or 0) == 0 then
        return 0
    end
    if (TYL_C.chunkLoads or 0) ~= TYL_C.instLoads then
        TYL_C.instLoads = TYL_C.chunkLoads or 0
        TYL_C.instNone = {}
    end
    TYL_C.instSig = sig
    local none = TYL_C.instNone or {}
    TYL_C.instNone = none
    for i = 1, TYL_C.footN do
        local p = TYL_C.footList[i]
        local f = TYL_C.footLast[p]
        if f and f.x and type(p) ~= "string" then
            pcall(TYL_TouchPlayerBox, p, f.x, f.y, f.z or 0, cfg)
        end
    end
    local done, qs = TYL_C.doneTiles, TYL_C.queueSet
    local vr = TYL_ToNumber(cfg.verticalRadius) or 2
    local n = 0
    for i = 1, TYL_C.footN do
        local f = TYL_C.footLast[TYL_C.footList[i]]
        local px, py, pz = f and f.x, f and f.y, f and f.z or 0
        if px and py then
            local z0, z1 = pz - vr, pz + vr
            if z0 < 0 then z0 = 0 end
            if z1 > 7 then z1 = 7 end
            for z = z0, z1 do
                for y = py - R, py + R do
                    for x = px - R, px + R do
                        local key = (x * 16384 + y) * 64 + (z + 32)
                        if done[key] == nil and none[key] == nil then
                            local square = cell:getGridSquare(x, y, z)
                            if not square then
                                none[key] = true
                            else
                                local job = qs[key]
                                if job then
                                    TYL_DropJob(job)
                                end
                                local ok, err = pcall(TYL_ProcessLoadedSquare, square, cfg, nil, x, y, z)
                                if not ok then
                                    TYL_C.stats.ruleFails = TYL_C.stats.ruleFails + 1
                                    if TYL_C.stats.ruleFails <= 5 then
                                        print("TYL: ruleset failure at " .. x .. "," .. y .. "," .. z .. " - " .. tostring(err))
                                    end
                                end
                                n = n + 1
                                if done[key] == nil then
                                    none[key] = true
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    TYL_C.instLeft = 0
    TYL_C.stats.instantSquares = (TYL_C.stats.instantSquares or 0) + n
    local g = 0
    while TYL_B_HasQueued() and g < 16 do
        local okB, errB = pcall(TYL_B_DrainTick, cfg, 1e9, false, 0)
        if not okB then
            TYL_C.stats.blendErrors = (TYL_C.stats.blendErrors or 0) + 1
            if TYL_C.stats.blendErrors <= 5 then
                print("TYL: blend drain error: " .. tostring(errB))
            end
            break
        end
        g = g + 1
    end
    if TYL_C.holdN and TYL_C.holdN > 0 and U.TYL_HoldTick then
        local c, p = TYL_C.HOLD_CHECKS, TYL_C.HOLD_PLACE
        TYL_C.HOLD_CHECKS, TYL_C.HOLD_PLACE = 1e9, 1e9
        pcall(U.TYL_HoldTick)
        TYL_C.HOLD_CHECKS, TYL_C.HOLD_PLACE = c, p
    end
    return n
end

local function TYL_PerfEnd(t0, cfg)
    local perf = TYL_C.perf
    local w = perf.w
    local stats = TYL_C.stats
    local wall = TYL_NowMs() - t0
    local drainedT = stats.drained - w.drainedBase
    local placed = TYL_C.spawnedObjects
    local pend = TYL_C.pendingJobs

    w.wallMs = w.wallMs + wall
    if wall > w.wallMax then w.wallMax = wall end
    w.drained = w.drained + drainedT
    w.fails = w.fails + (stats.ruleFails - w.failsBase)
    w.dropped = w.dropped + (stats.droppedUnloaded - w.droppedBase)
    w.placed = w.placed + placed
    if placed > w.placedMax then w.placedMax = placed end
    w.mutations = w.mutations + (TYL_C.mutations - w.mutBase)

    local tickEng = perf.engAccum - w.engBase
    w.engMs = w.engMs + tickEng
    if tickEng > w.engMax then w.engMax = tickEng end

    if pend > w.pendPeak then w.pendPeak = pend end

    local cap = TYL_ToNumber(cfg and cfg.spawnCap) or 0
    if cap > 0 and placed >= cap then
        w.capTicks = w.capTicks + 1
    end

    local ceiling = perf.curBudget + perf.curBlend
    if ceiling < 1 then ceiling = 1 end

    local thresh = ceiling * 1.5
    if thresh < 8 then thresh = 8 end

    if wall > thresh then
        w.spikes = w.spikes + 1

        if drainedT > 0 or placed > 0 or w.tickBlend > 0 then
            w.spikeGen = w.spikeGen + 1
        else
            w.spikeIdle = w.spikeIdle + 1
        end

        if w.spikePrints < 6 then
            w.spikePrints = w.spikePrints + 1
            print(string.format(
                "TYL perf SPIKE t=%d wall %.1fms (prod %.1f drain %.1f blend %.1f, engine %.1f) budget %d+%d frame %dms | drained %d placed %d pend %d",
                TYL_C.tick, wall, w.tickProd, w.tickDrain, w.tickBlend, tickEng,
                TYL_Floor(perf.curBudget), TYL_Floor(perf.curBlend), TYL_Floor(w.lastFrame),
                drainedT, placed, pend))
        else
            w.suppressed = w.suppressed + 1
        end
    end

    local fr = w.lastFrame

    if fr > 50 and wall < fr * 0.4 then
        w.frames = w.frames + 1

        if w.framePrints < 6 then
            w.framePrints = w.framePrints + 1
            print(string.format(
                "TYL perf FRAME t=%d gap %dms vs TYL wall %.1fms (engine %.1f) - cost landed outside the TYL tick (deferred engine work, GC or other systems)",
                TYL_C.tick, TYL_Floor(fr), wall, tickEng))
        else
            w.suppressed = w.suppressed + 1
        end
    end

    if (TYL_C.tick % 300) == 0 and w.ticks > 0 then
        local n = w.ticks
        local secs = (TYL_NowMs() - w.tStart) / 1000

        local function av(s, c)
            if c > 0 then return s / c end
            return 0
        end

        local tickUsed = w.prodMs + w.drainMs
        local tickCfg = av(w.budgetSum, w.budgetN)
        local blendCfg = av(w.blendBudgetSum, w.blendBudgetN)
        local pct = 0
        if tickCfg > 0 then pct = TYL_Floor(av(tickUsed, w.active) / tickCfg * 100 + 0.5) end

        print(string.format(
            "TYL perf t=%d win %dt %.1fs active %d/%d: wall avg %.1f max %.1f (prod %.1f/%.1f drain %.1f/%.1f blend %.1f/%.1f) engine avg %.1f max %.1f | frame avg %.1f max %.1f",
            TYL_C.tick, n, secs, w.active, n,
            av(w.wallMs, n), w.wallMax,
            av(w.prodMs, n), w.prodMax, av(w.drainMs, n), w.drainMax, av(w.blendMs, n), w.blendMax,
            av(w.engMs, n), w.engMax, av(w.frameMs, n), w.frameMax))

        print(string.format(
            "TYL perf budgets: tick %.1f of %.1fms (%d%%) stops P%d D%d | blend %.1f of %.1fms stops %d | adapt %.2f | spawnCap %d: max %d/t overCap %dt | newSprites %d | tx %d mpCmds %d boxes %d credit %.2f",
            av(tickUsed, w.active), tickCfg, pct,
            stats.prodStops - w.prodStops0, stats.budgetStops - w.drainStops0,
            av(w.blendMs, w.blendBudgetN), blendCfg, stats.blendStops - w.blendStops0,
            TYL_C.adaptScale,
            TYL_Floor(TYL_ToNumber(cfg and cfg.spawnCap) or 0), w.placedMax, w.capTicks,
            w.newSprites, w.tx, w.mpCmds,
            TYL_Floor(av(w.boxesSum, w.boxesN)), av(w.creditSum, w.budgetN)))

        local retryN = TYL_C.retryQueue.count or 0
        local chunkN = TYL_C.chunkQN

        print(string.format(
            "TYL perf work: drained %d sealed %d fails %d dropped %d rng %d | placed %d mutations %d | pend %d peak %d retry %d dirty %d blendQ %d blendOvf %d drainDef %d blendDrop %d | spikes %d (gen %d idle %d) frameGaps %d%s",
            w.drained, w.sealed, w.fails, w.dropped, stats.droppedRange - w.droppedRange0,
            w.placed, w.mutations,
            TYL_C.pendingJobs, w.pendPeak, retryN, TYL_C.dirtyChunks.count or 0,
            TYL_B_QueuedCount(), stats.blendOverflow - w.blendOvf0,
            stats.drainDeferred - w.drainDef0, stats.blendDropped - w.blendDrop0,
            w.spikes, w.spikeGen, w.spikeIdle, w.frames,
            w.suppressed > 0 and (" suppressed " .. w.suppressed) or ""))

        perf.w = TYL_C.PerfWindow(stats)
    end
end

local SUM_PERIOD_MS = 600000
local Sum = { t0 = 0, n = 0, ms = 0, max = 0, over8 = 0, over16 = 0,
              gapN = 0, gapMs = 0, slow = 0, allowed = 0 }
local function TYL_PerfSummaryTick(cfg, used, now)
    if not cfg or not cfg.perfSummary or cfg.perfMarkers then
        return
    end
    local S = Sum
    if S.t0 == 0 then
        S.t0 = now
        S.g0 = TYL_C.stats.drained or 0
        S.w0 = TYL_C.stats.blendWindows or 0
    end
    S.n = S.n + 1
    S.ms = S.ms + used
    if used > S.max then S.max = used end
    if used > 8 then S.over8 = S.over8 + 1 end
    if used > 16 then S.over16 = S.over16 + 1 end
    local gap = TYL_C.lastGap or 0
    if gap > 0 then
        S.gapN = S.gapN + 1
        S.gapMs = S.gapMs + gap
        if gap > 33.4 then S.slow = S.slow + 1 end
    end
    S.allowed = S.allowed + (TYL_C.govAllowed or 0)
    if now - S.t0 < SUM_PERIOD_MS then
        return
    end
    local fps = S.gapN > 0 and (1000 / (S.gapMs / S.gapN)) or 0
    print(string.format(
        "TYL perf (10 min): tyl avg %.2f ms max %.1f ms, ticks >8ms %d >16ms %d | allowance avg %.1f ms | tick rate ~%.0f/s, gaps >33ms %d | generated %d, blend windows %d, queue %d%s",
        S.ms / S.n, S.max, S.over8, S.over16,
        S.allowed / S.n, fps, S.slow,
        (TYL_C.stats.drained or 0) - S.g0, (TYL_C.stats.blendWindows or 0) - S.w0,
        TYL_C.pendingJobs or 0, isServer() and (" | players " .. tostring(TYL_C.boxCount)) or ""))
    Sum = { t0 = now, n = 0, ms = 0, max = 0, over8 = 0, over16 = 0,
            gapN = 0, gapMs = 0, slow = 0, allowed = 0,
            g0 = TYL_C.stats.drained or 0, w0 = TYL_C.stats.blendWindows or 0 }
end

local PL = { n = 0, gen = 0, blend = 0, tot = 0, max = 0, bud = 0, c0 = nil, d0 = nil, cu = 0 }
local function TYL_PerfLogTick(used)
    local S = PL
    local st = TYL_C.stats
    if S.c0 == nil then
        S.c0, S.d0, S.m0 = st.chunksAdmitted or 0, st.drained or 0, st.migrated or 0
    end
    S.n = S.n + 1
    S.gen = S.gen + (TYL_C.lastGenMs or 0)
    S.blend = S.blend + (TYL_C.lastBlendMs or 0)
    S.tot = S.tot + used
    if used > S.max then S.max = used end
    S.bud = S.bud + (TYL_C.lastBudgetMs or 0)
    if TYL_C.catchup then S.cu = S.cu + 1 end
    TYL_C.lastGenMs, TYL_C.lastBlendMs = 0, 0
    if S.n < 300 then
        return
    end
    local spd = 0
    for i = 1, TYL_C.footN do
        local f = TYL_C.footLast[TYL_C.footList[i]]
        if f and (f.spd or 0) > spd then spd = f.spd end
    end
    local n = S.n
    print(string.format(
        "TYL PERF: queue=%d chunksQueued=%d processed=%d squares=%d waitingNeighbours=%d retry=%d held=%d generationMs=%.1f blendMs=%.1f (windows=%.1f/%d dirty=%.1f loads=%.1f flush=%.1f) clearMs=%.2f totalMs=%.1f maxMs=%.1f budgetMs=%.1f speed=%.1f catchup=%s pressure=%d migrated=%d heapMB=%d tylEntries=%d",
        TYL_C.pendingJobs or 0, TYL_C.chunkQN or 0,
        (st.chunksAdmitted or 0) - S.c0, (st.drained or 0) - S.d0,
        (VB._DeferredCount and VB._DeferredCount() or 0), TYL_C.retryQueue.count or 0, TYL_C.holdN or 0,
        S.gen / n, S.blend / n, (S.win or 0) / n, S.winN or 0, (S.dirty or 0) / n, (S.loads or 0) / n,
        (S.flush or 0) / n, (S.clear or 0) / n, S.tot / n, S.max, S.bud / n,
        spd * 60, tostring(S.cu * 2 >= n), TYL_C.adaptLevel or 0, (st.migrated or 0) - (S.m0 or 0),
        math.floor(((collectgarbage("count")) or 0) / 1024),
        (TYL_C.topoBlkN or 0) + (TYL_C.topoBadN or 0) + (TYL_C.doneCount or 0) + (TYL_C.bPlanN or 0) + (TYL_C.bsCount or 0)))
    PL = { n = 0, gen = 0, blend = 0, tot = 0, max = 0, bud = 0,
           c0 = st.chunksAdmitted or 0, d0 = st.drained or 0, cu = 0, m0 = st.migrated or 0 }
end

local function TYL_Tick()
    if isClient() then
        return
    end

    local perf = TYL_C.perf
    local t0

    local tn = TYL_NowMs()
    local fr = 0

    if TYL_C.tickLast > 0 then
        fr = tn - TYL_C.tickLast
        if fr < 0 then fr = 0 end
        if fr > 1000 then fr = 1000 end

        local fe = TYL_C.frameEMA
        TYL_C.frameEMA = fe > 0 and (fe * 0.9 + fr * 0.1) or fr
    end

    TYL_C.tickLast = tn

    local desired = 1
    local fe = TYL_C.frameEMA
    local target = TYL_C.ADAPT_TARGET_MS
    local ratio = fe / target

    local lvl = TYL_C.adaptLevel
    local nl = lvl
    while nl < 3 and ratio >= TYL_C.ADAPT_ENTER[nl + 1] do
        nl = nl + 1
    end
    if nl > lvl then
        lvl = nl
        TYL_C.adaptLevelTick = TYL_C.tick
    elseif lvl > 0 and ratio < TYL_C.ADAPT_EXIT[lvl]
        and TYL_C.tick - TYL_C.adaptLevelTick >= TYL_C.ADAPT_HOLD_TICKS then
        lvl = lvl - 1
        TYL_C.adaptLevelTick = TYL_C.tick
    end
    TYL_C.adaptLevel = lvl

    if ratio > 1 then
        desired = target / fe
    end
    local floor = TYL_C.ADAPT_FLOOR[lvl] or TYL_C.ADAPT_SCALE_MIN
    if lvl == 0 then
        desired = 1
    elseif desired < floor then
        desired = floor
    end
    if desired < TYL_C.ADAPT_SCALE_MIN then desired = TYL_C.ADAPT_SCALE_MIN end

    local as = TYL_C.adaptScale

    if desired > as then
        as = as + TYL_C.ADAPT_STEP
        if as > desired then as = desired end
    elseif desired < as then
        as = as - TYL_C.ADAPT_STEP
        if as < desired then as = desired end
    end

    TYL_C.adaptLag = as
    TYL_C.lastGap = fr

    if perf.on and perf.w then
        t0 = tn
        local w = perf.w
        w.ticks = w.ticks + 1
        if w.tStart == 0 then w.tStart = tn end

        if fr > 0 then
            w.frameMs = w.frameMs + fr
            if fr > w.frameMax then w.frameMax = fr end
            w.lastFrame = fr
        end

        w.engBase = perf.engAccum
        w.drainedBase = TYL_C.stats.drained
        w.mutBase = TYL_C.mutations
        w.failsBase = TYL_C.stats.ruleFails
        w.droppedBase = TYL_C.stats.droppedUnloaded
        w.tickProd, w.tickDrain, w.tickBlend = 0, 0, 0
        perf.curBudget, perf.curBlend = 0, 0
    end

    TYL_C.tick = TYL_C.tick + 1

    if not TYL_C.tickAnnounced then
        TYL_C.tickAnnounced = true
        info("TYL: first OnTick received (world is ticking)")
    end

    local cell = TYL_C.apiCell()
    TYL_C.cell = cell

    if TYL_C.boxCount == 0 or (TYL_C.tick % TYL_C.BOX_REFRESH_TICKS) == 0 then
        TYL_UpdatePlayerBoxes()
    end

    local cfgE = TYL_GetConfig()
    if cfgE and cell then
        TYL_AdmitEnteringChunks(cfgE)
    end

    local driving = false

    for i = 1, TYL_C.footN do
        local f = TYL_C.footLast[TYL_C.footList[i]]

        if f and f.spd and f.spd > 0 and TYL_C.tick - (f.moveTick or 0) > 10 then
            f.spd = 0
        end

        if f and f.veh == 1 and (f.spd or 0) > TYL_C.DRIVE_SPD then
            driving = true
        end
    end

    if driving and not TYL_C.driving then
        TYL_C.stats.driveEpisodes = (TYL_C.stats.driveEpisodes or 0) + 1
    end
    TYL_C.driving = driving

    if (TYL_C.tick % TYL_C.CONFIG_REFRESH_TICKS) == 0 then
        TYL_InvalidateConfig()
    end

    local cfg = TYL_GetConfig()

    if cfg and not cfg._sbxPending and cfg ~= TYL_C._recCfg then
        TYL_C._recCfg = cfg
        local ok, _, changed = pcall(Rec.SyncEpoch, cfg)
        if ok and changed then
            pcall(TYL_OnVegConfigChanged, cfg)
        elseif not ok and not TYL_C._recWarned then
            TYL_C._recWarned = true
            print("TYL: config reconciliation disabled - " .. tostring(_))
        end
    end

    local perfOn = cfg ~= nil and cfg.perfMarkers == true

    if perf.on ~= perfOn then
        perf.on = perfOn

        if perfOn then
            perf.w = TYL_C.PerfWindow(TYL_C.stats)
            perf.seen = {}
            print("TYL perf markers ON: window 300 ticks, spike > max(8ms, 1.5x budget), frame-gap > 50ms")
        else
            perf.w = nil
            perf.seen = nil
        end
    end

    if not TYL_C.bootReady and TYL_C.boxCount > 0 then
        TYL_C.bootReady = true

        local o = cfg and cfg.optimization or {}

        info("TYL: boot gate open - radius "
            .. tostring(cfg and cfg.optimization.radius)
            .. ", gear " .. tostring(cfg and cfg.generationSpeed)
            .. ", budgetMs " .. tostring(cfg and cfg.budgetMs)
            .. ", preset " .. tostring(o.name)
            .. " | features:"
            .. " trees=" .. (o.trees and "Y" or "N")
            .. " bushes=" .. (o.bushes and "Y" or "N")
            .. " grass=" .. (o.grass and "Y" or "N")
            .. " vines=" .. (o.vines and "Y" or "N")
            .. " cracks=" .. (o.cracks and "Y" or "N")
            .. " walls=" .. (o.walls and "Y" or "N")
            .. " roofs=" .. (o.roofs and "Y" or "N")
            .. " generic=" .. (o.generic and "Y" or "N")
            .. " stories=" .. (o.stories and "Y" or "N")
            .. " barricades=" .. (o.barricades and "Y" or "N")
            .. " animals=" .. (o.animals and "Y" or "N")
            .. " overgrowth=" .. (o.overgrowth and "Y" or "N")
            .. " blend=" .. tostring(cfg and cfg.blendEnabled))

        local radius = TYL_ToNumber(cfg and cfg.optimization.radius) or 0

        for i = 1, TYL_C.boxCount do
            local box = TYL_C.boxList[i]
            local player = box and box.player

            if player then
                local last = TYL_C.footLast[player]

                if not last then
                    last = {}
                    TYL_C.footLast[player] = last
                end

                if not last.listed then
                    last.listed = true
                    local n = TYL_C.footN + 1
                    TYL_C.footN = n
                    TYL_C.footList[n] = player
                end

                last.x, last.y, last.z = box.px, box.py, box.playerZ
                last.mvx, last.mvy = 0, 0
                last.sigX = TYL_Floor(box.px / TYL_C.SIG_CHUNK)
                last.sigY = TYL_Floor(box.py / TYL_C.SIG_CHUNK)
                last.sigZ = box.playerZ
                TYL_ScanReset(last, box.px, box.py, radius, 0, 0)
            end
        end

        TYL_C.scanEpoch = TYL_C.configEpoch
    end

    if not TYL_C.bootReady and not TYL_C.boxWarnAnnounced and TYL_C.tick >= 600 then
        TYL_C.boxWarnAnnounced = true
        print("TYL: WARNING - no player boxes after 600 ticks, generation still deferred")
    end

    if cfg and TYL_C.bootReady and TYL_C.scanEpoch ~= TYL_C.configEpoch then
        TYL_C.scanEpoch = TYL_C.configEpoch

        local radius = TYL_ToNumber(cfg.optimization.radius) or 0

        for i = 1, TYL_C.footN do
            local last = TYL_C.footLast[TYL_C.footList[i]]

            if last and last.x ~= nil
                and (last.scan == nil or last.scanRadius ~= radius) then
                TYL_ScanReset(last, last.x, last.y, radius, 0, 0)
            end
        end
    end

    TYL_C.spawnedObjects = 0

    if cfg then
        TYL_C.adaptScale = TYL_C.adaptLag or 1
        TYL_C.govAllowed = TYL_GearTotal(cfg) * TYL_C.adaptScale

        local backlog = TYL_C.pendingJobs + TYL_C.chunkQN * 64
        TYL_C.catchup = cfg.catchUp ~= false
            and TYL_C.frameEMA > 0
            and not TYL_C.driving
            and TYL_C.adaptLevel == 0
            and TYL_C.tick - TYL_C.lastMoveTick >= TYL_C.CATCHUP_STILL_TICKS
            and backlog >= TYL_C.CATCHUP_MIN_JOBS

        TYL_CheckChunkReprio()
    end

    if cfg then
        local workPending = TYL_C.pendingJobs > 0
            or TYL_C.retryQueue.count > 0
            or TYL_C.chunkQN > 0
            or TYL_C.dirtyChunks.count > 0

        if not workPending then
            for i = 1, TYL_C.footN do
                local last = TYL_C.footLast[TYL_C.footList[i]]

                if last and last.scan and not last.scan.done then
                    workPending = true
                    break
                end
            end
        end

        local mainBudget = TYL_TickBudgetMs(cfg)
        local mainUsed = 0
        TYL_C.lastBudgetMs = mainBudget

        if workPending then
            TYL_C.idleTicks = 0
            local tm = TYL_NowMs()
            local okF, errF = pcall(TYL_RunFrame, cfg, mainBudget)
            if not okF then
                TYL_C.stats.frameErrors = (TYL_C.stats.frameErrors or 0) + 1
                if TYL_C.stats.frameErrors <= 5 then
                    print("TYL: generation frame error: " .. tostring(errF))
                end
            end
            mainUsed = TYL_NowMs() - tm
            TYL_C.lastGenMs = mainUsed
        else
            TYL_C.idleTicks = TYL_C.idleTicks + 1

            if TYL_C.bootReady
                and (TYL_C.tick - TYL_C.lastRewalkTick) >= TYL_C.IDLE_REWALK_EVERY then
                local radius = TYL_ToNumber(cfg.optimization.radius) or 0

                TYL_C.lastRewalkTick = TYL_C.tick

                for i = 1, TYL_C.footN do
                    local last = TYL_C.footLast[TYL_C.footList[i]]

                    if last and last.x ~= nil then
                        TYL_ScanReset(last, last.x, last.y, radius, last.mvx or 0, last.mvy or 0)
                    end
                end

                TYL_C.stats.idleRewalks = TYL_C.stats.idleRewalks + 1
            end
        end

        if cfg.instant then
            local okI, errI = pcall(TYL_InstantPass, cfg)
            if not okI then
                TYL_C.stats.frameErrors = (TYL_C.stats.frameErrors or 0) + 1
                if TYL_C.stats.frameErrors <= 5 then
                    print("TYL: instant generation error: " .. tostring(errI))
                end
            end
        else
            TYL_C.instantR = nil
        end

        TYL_C.blendHoldFar = false
        if TYL_B_HasQueued() then
            local hold = (TYL_C.pendingJobs > TYL_C.BLEND_PAUSE_PEND
                and (TYL_C.tick - TYL_C.lastMoveTick) < TYL_C.BLEND_HOLD_TICKS)

            do
            local tb = TYL_NowMs()
            local bb = TYL_BlendBudgetMs(cfg)
            local fcap = TYL_C.frameCap
            local rem = nil
            if fcap then
                rem = fcap - mainUsed
                local lim = rem * 0.4
                if lim < 0.5 then lim = 0.5 end
                if bb > lim then bb = lim end
            end

            if perf.on and perf.w then
                local w = perf.w
                perf.curBlend = bb
                w.blendBudgetSum = w.blendBudgetSum + bb
                w.blendBudgetN = w.blendBudgetN + 1
            end

            local spare = 0
            if not hold then
                spare = mainBudget - mainUsed
                if spare < 0 then spare = 0 end
                if rem then
                    local room = rem - 2.5 * bb
                    if room < 0 then room = 0 end
                    if spare > room then spare = room end
                end
            end
            TYL_C.blendSpare = spare

            TYL_C.blendHoldFar = hold
            local okB, errB = pcall(TYL_B_DrainTick, cfg, bb, hold, spare)
            if not okB then
                TYL_C.stats.blendErrors = (TYL_C.stats.blendErrors or 0) + 1
                if TYL_C.stats.blendErrors <= 5 then
                    print("TYL: blend drain error: " .. tostring(errB))
                end
            end

            local bms = TYL_NowMs() - tb
            TYL_C.stats.msBlend = TYL_C.stats.msBlend + bms
            TYL_C.lastBlendMs = bms

            if perf.on and perf.w then
                local w = perf.w
                w.blendMs = w.blendMs + bms
                if bms > w.blendMax then w.blendMax = bms end
                w.tickBlend = bms
            end
            end
        end
    end

    if VB.TYL_B_PruneDeferred and TYL_C.tick % 300 == 0 then
        local okP, nP = pcall(VB.TYL_B_PruneDeferred)
        if okP and nP then
            TYL_C.stats.deferPruned = (TYL_C.stats.deferPruned or 0) + nP
        end
    end

    if (TYL_C.holdN or 0) > 0 then
        local okH, errH = pcall(U.TYL_HoldTick)
        if not okH then
            TYL_C.stats.holdErrors = (TYL_C.stats.holdErrors or 0) + 1
            if TYL_C.stats.holdErrors <= 5 then
                print("TYL: spawn hold error: " .. tostring(errH))
            end
        end
    end

    local tcl = TYL_NowMs()
    TYL_ClearTickCaches()
    local clearMs = TYL_NowMs() - tcl

    local used = TYL_NowMs() - tn
    if cfg and cfg.perfLog then
        local heap = (collectgarbage("count"))
        if type(heap) ~= "number" then heap = 0 end
        local h0 = TYL_C.spkHeap or heap
        TYL_C.spkHeap = heap
        if used >= TYL_C.SPIKE_MS and TYL_C.spikePrints < 40 and tn - TYL_C.spikeLastMs >= TYL_C.SPIKE_GAP_MS then
            TYL_C.spikePrints = TYL_C.spikePrints + 1
            TYL_C.spikeLastMs = tn
            local B, SQ = TYL_C.spkB or {}, TYL_C.spkSq
            print(string.format(
                "TYL SPIKE: tick=%.0f ms (budget %.1f cap %.1f) gen=%.0f slowestSquare=%.0f ms at %s,%s,%s | blend=%.0f flush=%.0f dirty=%.0f loads=%.0f windows=%.0f ms/%.0f slowestWindow=%.0f ms at %s,%s,%s | clear=%.0f | heap %.0f->%.0f MB%s",
                used, TYL_C.lastBudgetMs or 0, TYL_C.frameCap or 0, TYL_C.lastGenMs or 0,
                SQ.ms, tostring(SQ.x), tostring(SQ.y), tostring(SQ.z),
                TYL_C.lastBlendMs or 0, B.flush or 0, B.dirty or 0, B.loads or 0, B.win or 0, B.winN or 0,
                B.worst or 0, tostring(B.wx), tostring(B.wy), tostring(B.wz), clearMs,
                math.floor(h0 / 1024), math.floor(heap / 1024),
                ((heap < h0 - 51200) and " (Java GC ran during this tick)" or "") .. (SQ.detail or "")
                .. ((TYL_C.lastHeavyMs or 0) > 0 and string.format(" [spawn %s=%.0f ms]", tostring(TYL_C.lastHeavyKind),
                    TYL_C.lastHeavyMs) or "")))
            SQ.detail = nil
        end
    end
    TYL_C.spkSq.ms = 0
    if cfg and cfg.perfLog then
        local B = TYL_C.spkB
        if B then
            PL.win = (PL.win or 0) + (B.win or 0)
            PL.winN = (PL.winN or 0) + (B.winN or 0)
            PL.dirty = (PL.dirty or 0) + (B.dirty or 0)
            PL.loads = (PL.loads or 0) + (B.loads or 0)
            PL.flush = (PL.flush or 0) + (B.flush or 0)
        end
        PL.clear = (PL.clear or 0) + clearMs
    end
    if TYL_C.spkB then TYL_C.spkB.flush, TYL_C.spkB.dirty, TYL_C.spkB.loads, TYL_C.spkB.win, TYL_C.spkB.winN, TYL_C.spkB.worst = 0, 0, 0, 0, 0, 0 end
    TYL_C.tylLast = used
    TYL_C.tylEMA = TYL_C.tylEMA > 0 and (TYL_C.tylEMA * 0.9 + used * 0.1) or used
    TYL_PerfSummaryTick(cfg, used, tn)
    if cfg and cfg.perfLog then
        TYL_PerfLogTick(used)
    end

    if t0 then
        TYL_PerfEnd(t0, cfg)
    end
end

function TYL_Stats()
    return TYL_C.stats
end

function TYL_MarkAreaDirty(x, y, z, radius)
    if isClient() then
        return
    end

    x = TYL_Floor(TYL_ToNumber(x) or 0)
    y = TYL_Floor(TYL_ToNumber(y) or 0)
    z = TYL_Floor(TYL_ToNumber(z) or 0)
    radius = TYL_Floor(TYL_ToNumber(radius) or 8)

    local cfg = TYL_GetConfig()

    if not cfg then
        return
    end

    local cell = TYL_C.cell or TYL_C.apiCell()

    if not cell then
        return
    end

    TYL_C.cell = cell

    for tx = x - radius, x + radius do
        for ty = y - radius, y + radius do
            local key = TYL_TileKey(tx, ty, z)

            TYL_C.doneTiles[key] = nil
            TYL_DirtyTileAt(tx, ty, z)
            TYL_B_ResetStabilityAt(tx, ty, z)

            local sq = cell:getGridSquare(tx, ty, z)

            if sq then
                sq:getModData()["TYLVEG"] = nil

                TYL_ProcessLoadedSquare(sq, cfg, true)
            end
        end
    end
end

function TYL_OnTerrainChanged(x, y, z)
    if isClient() then
        return
    end

    x = TYL_Floor(TYL_ToNumber(x))
    y = TYL_Floor(TYL_ToNumber(y))
    z = TYL_Floor(TYL_ToNumber(z))

    if not x or not y or not z then
        return
    end

    TYL_DirtyTileAt(x, y, z)
    TYL_B_ResetStabilityAt(x, y, z)
    TYL_B_InvalidateTopologyAround(x, y, z, true, false)

    TYL_C.doneTiles[TYL_TileKey(x, y, z)] = nil

    local cell = TYL_C.cell or TYL_C.apiCell()

    if not cell then
        return
    end

    TYL_C.cell = cell

    local square = cell:getGridSquare(x, y, z)

    if square then
        square:getModData()["TYLVEG"] = nil

        local cfg = TYL_GetConfig()

        if cfg then
            TYL_ProcessLoadedSquare(square, cfg, true)
        end
    end
end

function M.TYL_ScanDebugStep(player)
    local last = TYL_C.footLast[player]
    local cell = TYL_C.cell or TYL_C.apiCell()
    local cfg = TYL_GetConfig()

    if not last or not last.scan or last.scan.done or not cell or not cfg then
        return nil
    end

    local x, y = TYL_ScanTileXY(last.scan)
    local z = last.scan.z
    local key = TYL_TileKey(x, y, z)

    local what

    if TYL_C.doneTiles[key] ~= nil then
        what = "sealed"
    elseif TYL_C.queueSet[key] ~= nil then
        what = "queued"
    else
        local sq = cell:getGridSquare(x, y, z)

        if not sq then
            what = "unloaded"
        else
            local ok = TYL_EnqueueSquare(x, y, z, cfg)
            what = ok and "enqueued" or "skipped"
        end
    end

    TYL_ScanAdvance(last.scan)

    return x, y, z, what
end

M.TYL_OnSquareLoaded = TYL_OnSquareLoaded
M.TYL_OnChunkLoaded = TYL_OnChunkLoaded
M.TYL_OnPlayerMoved = TYL_OnPlayerMoved
M.TYL_ProcessLoadedSquare = TYL_ProcessLoadedSquare
M.TYL_Tick = TYL_Tick
M._PopChunk = TYL_PopChunk
M._ChunkBucket = TYL_ChunkBucket

return M
