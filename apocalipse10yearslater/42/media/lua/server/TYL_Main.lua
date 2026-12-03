local Sched = require("Core/TYL_Scheduler")
local Data = require("Core/TYL_Data")
local MP = require("Core/TYL_Multiplayer")
local Opt = require("Core/TYL_Optimization")
local function info(...) if TYL_VERBOSE then print(...) end end

local TYL_WakeDecay = Sched.TYL_WakeDecay
local TYL_OnClientCommand = MP.TYL_OnClientCommand
local TYL_InvalidateConfig = Data.TYL_InvalidateConfig

local M = {}
local chunkLoadRegistered = false

local function updateChunkLoadRegistration()
    if not isServer() or not Events.LoadChunk or not Events.OnTickEvenPaused then return end
    local sandbox = getSandboxOptions()
    if not sandbox then return end
    local enabled = Opt.TYL_GetSandboxValue(sandbox, "TYL.decayOnChunkLoad", true)
    if enabled == chunkLoadRegistered then return end

    if enabled then
        Sched.TYL_ResetLoadDecayBudget()
        Events.LoadChunk.Add(Sched.TYL_DecayOnChunkLoad)
        Events.OnTickEvenPaused.Add(Sched.TYL_ResetLoadDecayBudget)
    else
        Events.LoadChunk.Remove(Sched.TYL_DecayOnChunkLoad)
        Events.OnTickEvenPaused.Remove(Sched.TYL_ResetLoadDecayBudget)
    end
    chunkLoadRegistered = enabled
end

info("TYL: server scripts loaded (scheduled server decay)")

if Events.OnInitGlobalModData then
    Events.OnInitGlobalModData.Add(TYL_WakeDecay)
    Events.OnInitGlobalModData.Add(updateChunkLoadRegistration)
end
if Events.OnServerStarted then
    Events.OnServerStarted.Add(TYL_WakeDecay)
    Events.OnServerStarted.Add(updateChunkLoadRegistration)
end
if Events.OnGameStart then Events.OnGameStart.Add(TYL_WakeDecay) end
if Events.OnClientCommand then
    Events.OnClientCommand.Add(TYL_OnClientCommand)
end

if Events.OnSandboxOptionsChanged then
    Events.OnSandboxOptionsChanged.Add(function()
        TYL_InvalidateConfig()
        updateChunkLoadRegistration()
        TYL_WakeDecay()
    end)
end

return M
