local Sched = require("Core/TYL_Scheduler")
local Data = require("Core/TYL_Data")
local MP = require("Core/TYL_Multiplayer")
local function info(...) if TYL_VERBOSE then print(...) end end

local TYL_WakeDecay = Sched.TYL_WakeDecay
local TYL_OnClientCommand = MP.TYL_OnClientCommand
local TYL_InvalidateConfig = Data.TYL_InvalidateConfig

local M = {}

info("TYL: server scripts loaded (scheduled server decay)")

if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(TYL_WakeDecay) end
if Events.OnServerStarted then Events.OnServerStarted.Add(TYL_WakeDecay) end
if Events.OnGameStart then Events.OnGameStart.Add(TYL_WakeDecay) end
if Events.OnClientCommand then
    Events.OnClientCommand.Add(TYL_OnClientCommand)
end

if Events.OnSandboxOptionsChanged then
    Events.OnSandboxOptionsChanged.Add(function()
        TYL_InvalidateConfig()
        TYL_WakeDecay()
    end)
end

return M
