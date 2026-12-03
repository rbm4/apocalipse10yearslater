local Clock = require("Aging/TYL_AgingClock")
local Squares = require("Aging/TYL_SquareAging")
local Vehicles = require("Aging/Vehicles/TYL_VehicleAging")

local M = {}
local COALESCE_MS = 2000
local HOURS_PER_DAY = 24
local MAX_REVISITS = 16

local function newQueue(BPLib, owner, limit, step, getConfig, canEdit, getCell)
    local jobs = BPLib.Jobs.forMod(owner)
    local pending, registered = {}, {}
    local tracked, revisits = {}, {}
    local head, size, capacity = 1, 0, limit * 8
    local ticket, activeBatch, publication

    local function takeOldest()
        local entry = revisits[head]
        revisits[head], tracked[entry.target] = nil, nil
        head, size = head % capacity + 1, size - 1
        return entry
    end

    local function remember(state, hour)
        if size == capacity then takeOldest() end
        local entry = {target = state.target, x = state.x, y = state.y, z = state.z, due = hour + HOURS_PER_DAY}
        revisits[(head + size - 1) % capacity + 1], tracked[entry.target] = entry, true
        size = size + 1
    end

    local function isActive()
        if not ticket then return false end
        if ticket.status == "pending" or ticket.status == "running" then return true end
        -- If a library cancellation interrupted a batch, release undispatched targets.
        for i = activeBatch.next, #activeBatch do registered[activeBatch[i].target] = nil end
        ticket, activeBatch = nil, nil
        return false
    end

    local function run(batch, overBudget)
        local cfg, cell = getConfig(), getCell()
        if not cfg or cfg._sbxPending or cfg.optimization.radius < 1 or not cell then
            for i = batch.next, #batch do registered[batch[i].target] = nil end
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
        ticket = jobs.start(run, pending)
        if ticket then
            activeBatch, pending = pending, {}
        else
            schedule()
        end
    end

    local function enqueue(state)
        registered[state.target] = true
        pending[#pending + 1] = state
    end

    local function discover(target, x, y, z)
        if ticket then isActive() end
        if not registered[target] and not tracked[target] and #pending < limit then
            enqueue({target = target, x = x, y = y, z = z})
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
    end

    return {discover = discover, revisit = revisit, reset = reset}
end

function M.new(BPLib, owner, getConfig, canEdit, getCell)
    local squares = newQueue(BPLib, owner .. ".aging.square", 128, Squares.step, getConfig, canEdit, getCell)
    local vehicles = newQueue(BPLib, owner .. ".aging.vehicle", 64, Vehicles.step, getConfig, canEdit, getCell)

    local function discover(square, cfg, checkVehicles)
        local rates = cfg.aging
        if Squares.hasWork(square, rates) then
            squares.discover(square, square:getX(), square:getY(), square:getZ())
        end
        if checkVehicles and (rates.vehicles > 0 or rates.containers > 0) then
            local vehicle = square:getVehicleContainer()
            if vehicle then vehicles.discover(vehicle) end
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
