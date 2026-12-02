local Sched = require("Core/TYL_Scheduler")
local Data = require("Core/TYL_Data")
local MP = require("Core/TYL_Multiplayer")
local function info(...) if TYL_VERBOSE then print(...) end end

local TYL_OnSquareLoaded = Sched.TYL_OnSquareLoaded
local TYL_OnChunkLoaded = Sched.TYL_OnChunkLoaded
local TYL_OnPlayerMoved = Sched.TYL_OnPlayerMoved
local TYL_Tick = Sched.TYL_Tick
local TYL_OnClientCommand = MP.TYL_OnClientCommand
local TYL_InvalidateConfig = Data.TYL_InvalidateConfig

local M = {}

info("TYL: server scripts loaded (budgeted frame-slicing architecture, boolean sandbox toggles)")

local startMarked = false
if Events.OnGameStart then
    Events.OnGameStart.Add(function()
        if not startMarked then
            startMarked = true
            info("TYL: OnGameStart fired")
        end
    end)
end

if Events.LoadChunk then
    Events.LoadChunk.Add(TYL_OnChunkLoaded)
elseif Events.LoadGridsquare then
    print("TYL: WARNING - Events.LoadChunk unavailable; falling back to LoadGridsquare")
    Events.LoadGridsquare.Add(TYL_OnSquareLoaded)
else
    print("TYL: WARNING - no chunk/square load events on this build")
end

Events.OnPlayerUpdate.Add(TYL_OnPlayerMoved)

Events.OnTick.Add(TYL_Tick)
if Events.OnSave then
    Events.OnSave.Add(function()
        local C = require("Core/TYL_Cache")
        if not C.HeavyPop then return end
        local j = C.HeavyPop()
        while j do
            C.HeavyRunJob(j)
            j = C.HeavyPop()
        end
    end)
end

if Events.OnClientCommand then
    Events.OnClientCommand.Add(TYL_OnClientCommand)
end

if Events.OnSandboxOptionsChanged then
    Events.OnSandboxOptionsChanged.Add(TYL_InvalidateConfig)
end

return M
