local TYL_C = {}

local TYL_CHUNK = 10
TYL_C.CHUNK = TYL_CHUNK

TYL_C.NewArray = table.newarray or function()
    return {}
end

TYL_C.clusterNames = {
    "vines",
    "grass",
    "bushes",
    "trees",
    "trash",
    "floorleaves",
    "road",
}
TYL_C.blendMaterialNames = {
    "dark_grass",
    "medium_grass",
    "light_grass",
    "sand",
    "gravel",
    "dirt",
    "street",
}

TYL_C.tick = 0

TYL_C.BOX_REFRESH_TICKS = 4

TYL_C.CONFIG_REFRESH_TICKS = 600

TYL_C.DRAIN_SQUARES_PER_MS = 32
TYL_C.DRAIN_MIN_SQUARES = 12

TYL_C.SCAN_UNIT_BASE = 96
TYL_C.SCAN_UNITS_PER_MS = 64

TYL_C.RETRY_OFFER_BASE = 32
TYL_C.RETRY_OFFER_PER_MS = 16

TYL_C.CHUNK_ADMIT_SAFETY = 48

TYL_C.PRODUCER_BUDGET_SHARE = 0.35

TYL_C.FALLBACK_BUDGET_MS = 3
TYL_C.FALLBACK_BLEND_MS = 2

TYL_C.chunkBuckets = {}
TYL_C.chunkQN = 0
TYL_C.CHUNK_QUEUE_CAP = 4096
TYL_C.CHUNK_BUCKETS = 20
TYL_C.chunkReprio = false
TYL_C.chunkSig = 0
TYL_C.chunkSortN = 0
TYL_C.chunkReprioTick = 0
TYL_C.CHUNK_REPRIO_MIN_TICKS = 15

TYL_C.chunkState = { ox = nil, oy = nil }

TYL_C.jobPool = TYL_C.NewArray()
TYL_C.jobPoolN = 0
TYL_C.JOB_POOL_CAP = 4096
TYL_C.JOB_CAP = 24576
TYL_C.SWEEP_MIN = 2048
TYL_C.SWEEP_PER_TICK = 1024
TYL_C.COMPACT_AT = 2048
TYL_C.sweepR, TYL_C.sweepI = 0, 0

TYL_C.terPool = TYL_C.NewArray()
TYL_C.terPoolN = 0
TYL_C.TER_POOL_CAP = 4096

TYL_C.SIG_CHUNK = 10

TYL_C.RING_MAX = 128

TYL_C.SCAN_HORIZON = 120
TYL_C.SCAN_FASTFWD = 2048

TYL_C.rings = {}
TYL_C.ringMin = 0
TYL_C.queueSet = {}
TYL_C.blkPend = {}
TYL_C.blkPendN = 0
TYL_C.BlendPendClear = nil
function TYL_C.PendAdd(x, y, z, d)
    local k = (math.floor(x / 8) * 16384 + math.floor(y / 8)) * 64 + (z + 32)
    local o = TYL_C.blkPend[k]
    local n = (o or 0) + d
    if n <= 0 then
        if o ~= nil then TYL_C.blkPendN = TYL_C.blkPendN - 1 end
        TYL_C.blkPend[k] = nil
        if TYL_C.BlendPendClear then
            TYL_C.BlendPendClear(math.floor(x / 8) * 8, math.floor(y / 8) * 8, z)
        end
    else
        if o == nil then TYL_C.blkPendN = TYL_C.blkPendN + 1 end
        TYL_C.blkPend[k] = n
    end
end
TYL_C.pendingJobs = 0

TYL_C.RING_SPAN = TYL_C.RING_MAX + 1
TYL_C.RING_LIMIT = 4 * TYL_C.RING_SPAN
TYL_C.RING_DRIFT = 2
TYL_C.VICINITY_R = 12
TYL_C.WALK_MIN = 0.06
TYL_C.EMERGENCY_SPD = 0.75
TYL_C.PRED_MIN = 16
TYL_C.PRED_MAX = 120
TYL_C.LOOK_BASE = 16
TYL_C.LOOK_PER_SPD = 16
TYL_C.LOOK_MAX = 56
TYL_C.PROMOTE_PER_TICK = 512
TYL_C.JOB_AGE_PROMOTE = 600
TYL_C.predTicks = 60
TYL_C.drainEMA = 0
TYL_C.lastDrained = 0

TYL_C.IDLE_REWALK_EVERY = 150
TYL_C.lastRewalkTick = 0

TYL_C.retryQueue = nil
TYL_C.RETRY_CAP = 16384
TYL_C.RETRY_ATTEMPTS = 4

local function newFifo()
    return { q = TYL_C.NewArray(), head = 1, tail = 0, count = 0 }
end
TYL_C.newFifo = newFifo

TYL_C.retryQueue = newFifo()
TYL_C.dirtyChunks = newFifo()

TYL_C.spawnedObjects = 0

TYL_C.sqCache = {}
TYL_C.sqKeys = TYL_C.NewArray()
TYL_C.sqKeyN = 0

TYL_C.objCache = {}
TYL_C.objKeys = TYL_C.NewArray()
TYL_C.objKeyN = 0
TYL_C.terCache = {}
TYL_C.terKeys = TYL_C.NewArray()
TYL_C.terKeyN = 0
TYL_C.matCache = {}
TYL_C.matBaseCache = {}
TYL_C.matObjCache = {}
TYL_C.matKeys = TYL_C.NewArray()
TYL_C.matKeyN = 0

TYL_C.apiCell = getCell
TYL_C.apiSprite = getSprite
TYL_C.cell = nil
TYL_C.spriteCache = {}

TYL_C.topoBlk, TYL_C.topoBlk0, TYL_C.topoBlkN = {}, {}, 0
TYL_C.TOPO_BLK_CAP = 8192
TYL_C.topoBad, TYL_C.topoBadN = {}, 0
TYL_C.TOPO_BAD_CAP = 16384
TYL_C.gmdReady = false
TYL_C.MEMO_CAP = 20000

TYL_C.doneTiles = {}
TYL_C.doneRing = TYL_C.NewArray()
TYL_C.doneCount = 0
TYL_C.doneRingHead = 1
TYL_C.doneRingTail = 1
TYL_C.DONE_CAP = 120000

TYL_C.boxList = TYL_C.NewArray()
TYL_C.boxCount = 0
TYL_C.boxOwners = TYL_C.NewArray()
TYL_C.boxOwnerN = 0
TYL_C.playerEpoch = 0

TYL_C.footLast = {}
TYL_C.footList = TYL_C.NewArray()
TYL_C.footN = 0

TYL_C.mutations = 0

TYL_C.configEpoch = 0

TYL_C.scanEpoch = 0

TYL_C.bootReady = false

TYL_C.genAnnounced = false

TYL_C.deferAnnounced = false

TYL_C.boxWarnAnnounced = false

TYL_C.tickAnnounced = false

TYL_C.animalDefsLogged = false
TYL_C.animalSpawned = false

TYL_C.blendStab = {}
TYL_C.blendStabN = 0
TYL_C.BLEND_STAB_LIMIT = 3
TYL_C.BLEND_STAB_CAP = 10000

TYL_C.blendDropWarned = false

TYL_C.matIds = {}
TYL_C.colSig = {}
TYL_C.winHist = { 0, 0, 0, 0, 0, max = 0 }
TYL_C.colSigN = 0
TYL_C.colB, TYL_C.colR, TYL_C.colG = 8, 10, 26
TYL_C.matIdNext = 0

TYL_C.EMPTY = { n = 0 }

TYL_C.g3 = { {}, {}, {} }
TYL_C.blendScratch = {
    g = {},
    gr = {},
    quads = {},
    target = {},
    plan = {},
    card = { false, false, false, false },
}

TYL_C.stats = {
    tiles = 0,
    generated = 0,
    skipped = 0,
    deferred = 0,
    blendTiles = 0,
    blendSkipped = 0,
    blendWindows = 0,
    blendWindowsQ3 = 0,
    blendStabilized = 0,
    msBlend = 0,
    msSched = 0,
    crossings = 0,
    squaresLoaded = 0,
    chunksLoaded = 0,
    chunkScanFails = 0,
    queued = 0,
    drained = 0,
    droppedUnloaded = 0,
    pendingPeak = 0,
    sweepCoords = 0,
    sweepRows = 0,
    retryOffers = 0,
    retryEvicted = 0,
    retryDropped = 0,
    spriteMissing = 0,
    fenceReverted = 0,
    idleRewalks = 0,
    ruleFails = 0,
    droppedRange = 0,
    readmitted = 0,
    blendOverflow = 0,
    budgetStops = 0,
    prodStops = 0,
    blendStops = 0,
    chunkQueuePeak = 0,
    chunkScanDrops = 0,
    drainDeferred = 0,
    blendDropped = 0,
    reclassed = 0,
}

TYL_C.idleTicks = 0

TYL_C.ADAPT_TARGET_MS = 33.3
TYL_C.ADAPT_SCALE_MIN = 0.25
TYL_C.ADAPT_STEP = 0.05
TYL_C.ADAPT_ENTER = { 1.00, 1.35, 3.00 }
TYL_C.ADAPT_EXIT = { 0.92, 1.20, 2.60 }
TYL_C.ADAPT_FLOOR = { [0] = 1.0, 0.75, 0.5, 0.25 }
TYL_C.ADAPT_HOLD_TICKS = 30
TYL_C.adaptLevel = 0
TYL_C.adaptLevelTick = 0
TYL_C.CATCHUP_SCALE = 1.5
TYL_C.CAP_SHARE_DRIVE = 0.12
TYL_C.CAP_SHARE_MOVE = 0.18
TYL_C.CAP_SHARE_BASE = 0.25
TYL_C.CAP_SHARE_IDLE = 0.35
TYL_C.CAP_MIN_MS = 1.5
TYL_C.frameCap = nil
TYL_C.SPIKE_MS = 50
TYL_C.SPIKE_GAP_MS = 2000
TYL_C.spikeLastMs = 0
TYL_C.spikePrints = 0
TYL_C.spkSq = { ms = 0 }
TYL_C.tylEMA = 0
TYL_C.CATCHUP_MIN_JOBS = 256
TYL_C.CATCHUP_STILL_TICKS = 30
TYL_C.catchup = false
TYL_C.tickLast = 0
TYL_C.frameEMA = 0
TYL_C.adaptScale = 1
TYL_C.adaptLag = 1
TYL_C.govMs = nil
TYL_C.govAllowed = 0
TYL_C.tylLast = 0
TYL_C.lastGap = 0
TYL_C.driving = false
TYL_C.DRIVE_SPD = 0.15

TYL_C.BLEND_SHARE = 0.35
TYL_C.BLEND_PAUSE_PEND = 800
TYL_C.BLEND_HOLD_TICKS = 100
TYL_C.lastMoveTick = 0

TYL_C.grassOverlaySet = nil
TYL_C.interactiveSprites = {}

TYL_C.dhacActive = false
TYL_C.dhacLogged = false

TYL_C.DIRTY_CAP = 16384
TYL_C.DIRTY_EVERY = 15
TYL_C.DIRTY_PER_PASS = 16
TYL_C.dirtySet = {}

TYL_C.RULEFAIL_DIRTY_CAP = 5000

TYL_C.HOLD_CAP = 4096
TYL_C.LOWMEM_CAPS = { JOB_CAP = 8192, CHUNK_QUEUE_CAP = 2048, RETRY_CAP = 4096, DIRTY_CAP = 8192,
    TOPO_BLK_CAP = 4096, TOPO_BAD_CAP = 8192, HOLD_CAP = 2048 }
function TYL_C.ApplyMemoryCaps(on)
    local def = TYL_C.capDefaults
    if def == nil then
        def = {}
        for k in pairs(TYL_C.LOWMEM_CAPS) do def[k] = TYL_C[k] end
        TYL_C.capDefaults = def
    end
    for k, v in pairs(TYL_C.LOWMEM_CAPS) do
        TYL_C[k] = on and v or def[k]
    end
end

TYL_C.perf = {
    on = false, w = nil, seen = nil, lastT = 0,
    engAccum = 0, engDepth = 0, tEng = 0, curBudget = 0, curBlend = 0,
}

function TYL_C.PerfWindow(stats)
    return {
        ticks = 0, active = 0, tStart = 0,
        prodMs = 0, prodMax = 0, drainMs = 0, drainMax = 0, blendMs = 0, blendMax = 0,
        wallMs = 0, wallMax = 0, frameMs = 0, frameMax = 0, lastFrame = 0,
        engMs = 0, engMax = 0,
        budgetSum = 0, budgetN = 0, blendBudgetSum = 0, blendBudgetN = 0,
        drained = 0, sealed = 0, fails = 0, dropped = 0, placed = 0, mutations = 0,
        newSprites = 0, capTicks = 0, placedMax = 0, pendPeak = 0,
        tx = 0, mpCmds = 0, boxesSum = 0, boxesN = 0, creditSum = 0,
        spikes = 0, spikeGen = 0, spikeIdle = 0, frames = 0,
        tickProd = 0, tickDrain = 0, tickBlend = 0,
        engBase = 0, drainedBase = 0, mutBase = 0, failsBase = 0, droppedBase = 0,
        spikePrints = 0, framePrints = 0, suppressed = 0,
        drained0 = stats.drained, fails0 = stats.ruleFails, dropped0 = stats.droppedUnloaded,
        droppedRange0 = stats.droppedRange, blendOvf0 = stats.blendOverflow,
        drainDef0 = stats.drainDeferred, blendDrop0 = stats.blendDropped,
        prodStops0 = stats.prodStops, drainStops0 = stats.budgetStops, blendStops0 = stats.blendStops,
    }
end

function TYL_C.TopoDrop(x, y, z)
    local B = TYL_C.colB
    local bk = ((B * math.floor(x / B)) * 16384 + B * math.floor(y / B)) * 64 + (z + 32)
    if TYL_C.topoBlk[bk] == nil and TYL_C.topoBlk0[bk] == nil then
        return
    end
    local key = (x * 16384 + y) * 64 + (z + 32)
    local bad = TYL_C.topoBad
    if bad[key] then
        return
    end
    if TYL_C.topoBadN >= TYL_C.TOPO_BAD_CAP then
        TYL_C.topoBlk, TYL_C.topoBlk0, TYL_C.topoBlkN = {}, {}, 0
        TYL_C.topoBad, TYL_C.topoBadN = {}, 0
        TYL_C.stats.topoWipes = (TYL_C.stats.topoWipes or 0) + 1
        return
    end
    bad[key] = true
    TYL_C.topoBadN = TYL_C.topoBadN + 1
end
function TYL_C.TopoDropBlock(bx, by, z)
    local bk = (bx * 16384 + by) * 64 + (z + 32)
    if TYL_C.topoBlk[bk] ~= nil then
        TYL_C.topoBlk[bk] = nil
        TYL_C.topoBlkN = TYL_C.topoBlkN - 1
    end
    TYL_C.topoBlk0[bk] = nil
end

function TYL_C.BlendTileDirty(x, y, z)
    if TYL_C.colSigN > 0 then
        local B, R, G = TYL_C.colB, TYL_C.colR, TYL_C.colG
        local cs = TYL_C.colSig
        local by = B * math.floor((y - G + R) / B)
        while by <= y + R - 1 do
            cs[(x * 16384 + (by - R + 64)) * 64 + (z + 32)] = nil
            by = by + B
        end
    end
    TYL_C.TopoDrop(x, y, z)
end

TYL_C.HEAVY_CAP = 64
TYL_C.heavyQ = { q = {}, h = 1, t = 0 }
TYL_C.heavyRun = TYL_C.heavyRun or {}
function TYL_C.HeavyRunJob(j)
    local fn = TYL_C.heavyRun[j.kind]
    if fn then
        local ok, err = pcall(fn, j)
        if not ok then
            TYL_C.stats.heavyFails = (TYL_C.stats.heavyFails or 0) + 1
            if TYL_C.stats.heavyFails <= 5 then
                print("TYL: " .. tostring(j.kind) .. " spawn failed at " .. tostring(j.x) .. "," .. tostring(j.y)
                    .. "," .. tostring(j.z) .. " - " .. tostring(err))
            end
        end
    end
end
function TYL_C.HeavyPush(j)
    local Q = TYL_C.heavyQ
    if Q.t - Q.h + 1 >= TYL_C.HEAVY_CAP or not TYL_C.heavyDefer then
        TYL_C.HeavyRunJob(j)
        return
    end
    Q.t = Q.t + 1
    Q.q[Q.t] = j
end
function TYL_C.HeavyPop()
    local Q = TYL_C.heavyQ
    if Q.h > Q.t then
        return nil
    end
    local j = Q.q[Q.h]
    Q.q[Q.h] = nil
    Q.h = Q.h + 1
    if Q.h > Q.t then
        Q.h, Q.t = 1, 0
    end
    return j
end

return TYL_C
