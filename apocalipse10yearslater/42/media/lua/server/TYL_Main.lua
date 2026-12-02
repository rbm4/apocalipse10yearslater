local Sched = require("Core/TYL_Scheduler")
local Data = require("Core/TYL_Data")
local MP = require("Core/TYL_Multiplayer")
local function info(...) if TYL_VERBOSE then print(...) end end

local TYL_Tick = Sched.TYL_Tick
local TYL_OnClientCommand = MP.TYL_OnClientCommand
local TYL_InvalidateConfig = Data.TYL_InvalidateConfig

local M = {}

info("TYL: server scripts loaded (scheduled server decay)")

local startMarked = false
if Events.OnGameStart then
    Events.OnGameStart.Add(function()
        if not startMarked then
            startMarked = true
            info("TYL: OnGameStart fired")
        end
    end)
end

Events.OnTick.Add(TYL_Tick)
if Events.OnClientCommand then
    Events.OnClientCommand.Add(TYL_OnClientCommand)
end

if Events.OnSandboxOptionsChanged then
    Events.OnSandboxOptionsChanged.Add(TYL_InvalidateConfig)
end

return M
