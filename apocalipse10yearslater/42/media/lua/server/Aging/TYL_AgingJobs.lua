local Clock = require("Aging/TYL_AgingClock")
local Squares = require("Aging/TYL_SquareAging")
local Vehicles = require("Aging/Vehicles/TYL_VehicleAging")

local Debug = require("Aging/TYL_AgingDebug")

local M = {}
local COALESCE_MS = 2000
local HOURS_PER_DAY = 24
local MAX_REVISITS = 16

local function newQueue(BPLib, owner, limit, step, getConfig, canEdit, getCell, logDecision)
    local jobs = BPLib.Jobs.forMod(owner)
    local pending, registered = {}, {}
    local tracked, revisits = {}, {}
    local head, size, capacity = 1, 0, limit * 8
    local ticket, activeBatch, publication
    local queueFullLogged = false

    local function takeOldest()
        local entry = revisits[head]
        revisits[head], tracked[entry.target] = nil, nil
        head, size = head % capacity + 1, size - 1
        return entry
    end

    local function remember(state, hour)
        if size == capacity then takeOldest() end
        local entry = {target = state.target, x = state.x, y = state.y, z = state.z, due = hour + HOURS_PER_DAY}
        revisits[(head + size - 1) % capacity + 1], tracked[entry.target] = entry, entry
        size = size + 1
    end

    local function isActive()
        if not ticket then return false end
        if ticket.status == "pending" or ticket.status == "running" then return true end
        -- If a library cancellation interrupted a batch, release undispatched targets.
        local cfg = getConfig()
        for i = activeBatch.next, #activeBatch do
            local state = activeBatch[i]
            logDecision(cfg, state, "batch_interrupted")
            registered[state.target] = nil
        end
        ticket, activeBatch = nil, nil
        return false
    end

    local function run(batch, overBudget)
        local cfg, cell = getConfig(), getCell()
        if not cfg or cfg._sbxPending or cfg.optimization.radius < 1 or not cell then
            for i = batch.next, #batch do
                logDecision(cfg, batch[i], "aging_unavailable")
                registered[batch[i].target] = nil
            end
            return true
        end
        local hour = Clock.hour()
        while batch.next <= #batch and not overBudget() do
            local state = batch[batch.next]
            local ok, done, complete = pcall(step, state, hour, cfg, canEdit, cell)
            if not ok then
                print("TYL: " .. owner .. " job interrupted: " .. tostring(done))
            end
            if not ok or done then
                registered[state.target] = nil
                if ok and complete then remember(state, hour) end
                batch.next = batch.next + 1
            end
        end
        return batch.next > #batch
    end

    local flush
    local function schedule()
        if publication and publication.status == "pending" then return end
        publication = BPLib.Coalesce.latest(owner, flush, COALESCE_MS, owner)
    end

    flush = function()
        publication = nil
        if #pending == 0 then return end
        if isActive() then
            schedule()
            return
        end

        pending.next = 1
        local reason
        ticket, reason = jobs.start(run, pending)
        if ticket then
            activeBatch, pending = pending, {}
            queueFullLogged = false
        else
            logDecision(getConfig(), pending[1], "batch_submission_deferred", reason)
            schedule()
        end
    end

    local function enqueue(state)
        state.duplicateLogged = false
        registered[state.target] = state
        pending[#pending + 1] = state
    end

    local function discover(cfg, target, x, y, z)
        if ticket then isActive() end
        local existing = registered[target] or tracked[target]
        if existing then
            if not existing.duplicateLogged then
                logDecision(cfg, existing, registered[target] and "already_queued" or "daily_revisit_scheduled")
                existing.duplicateLogged = true
            end
        elseif #pending < limit then
            local state = {target = target, x = x, y = y, z = z}
            enqueue(state)
            logDecision(cfg, state, "queued")
        elseif not queueFullLogged then
            logDecision(cfg, {target = target, x = x, y = y, z = z}, "queue_full")
            queueFullLogged = true
        end
        if #pending > 0 then schedule() end
    end

    local function revisit(hour)
        if ticket then isActive() end
        for _ = 1, MAX_REVISITS do
            local entry = revisits[head]
            if not entry or #pending >= limit or BPLib.Jobs.checkpoint() then break end
            -- A clock rollback also revalidates the target and lets its saved clock rebase.
            if hour < entry.due and hour >= entry.due - HOURS_PER_DAY then break end
            enqueue(takeOldest())
        end
        if #pending > 0 then schedule() end
    end

    local function reset()
        pending, registered, tracked, revisits = {}, {}, {}, {}
        ticket, activeBatch, publication = nil, nil, nil
        head, size = 1, 0
        queueFullLogged = false
    end

    return {discover = discover, revisit = revisit, reset = reset}
end

local function logSquare(cfg, state, decision, details)
    if cfg and cfg.decayDebug.squares then
        Debug.log("square aging", string.format("%d,%d,%d", state.x, state.y, state.z), decision, details)
    end
end

local function logVehicle(cfg, state, decision, details)
    local debug = cfg and cfg.decayDebug
    if not debug then return end
    local vehicle = state.target
    if debug.vehicles or (debug.containers and cfg.aging.containers > 0) then
        local target = string.format("vehicle=%d at=%s", vehicle:getId(), Debug.location(vehicle:getSquare()))
        Debug.log("vehicle aging", debug.vehicles and target, decision, details)
        Debug.log("container aging", debug.containers and cfg.aging.containers > 0 and target, decision, details)
    end
end

function M.new(BPLib, owner, getConfig, canEdit, getCell)
    local squares = newQueue(BPLib, owner .. ".aging.square", 128, Squares.step, getConfig, canEdit, getCell, logSquare)
    local vehicles = newQueue(BPLib, owner .. ".aging.vehicle", 64, Vehicles.step, getConfig, canEdit, getCell, logVehicle)

    local function discover(square, cfg, checkVehicles)
        local rates = cfg.aging
        if Squares.hasWork(square, rates) then
            squares.discover(cfg, square, square:getX(), square:getY(), square:getZ())
        end
        if checkVehicles and (rates.vehicles > 0 or rates.containers > 0) then
            local vehicle = square:getVehicleContainer()
            if vehicle then vehicles.discover(cfg, vehicle) end
        end
    end

    local function revisit()
        local hour = Clock.hour()
        vehicles.revisit(hour)
        squares.revisit(hour)
    end

    local function reset()
        vehicles.reset()
        squares.reset()
    end

    return discover, revisit, reset
end

return M
