local Sched = require("Core/TYL_Scheduler")
local Admin = require("TYL_AdminDecay")
local Data = require("Core/TYL_Data")
local MP = require("Core/TYL_Multiplayer")
local Opt = require("Core/TYL_Optimization")
local function info(...) if TYL_VERBOSE then print(...) end end

local TYL_WakeDecay = Sched.TYL_WakeDecay
local TYL_OnClientCommand = MP.TYL_OnClientCommand
local TYL_InvalidateConfig = Data.TYL_InvalidateConfig

local M = {}
local RegionDecay = isServer() and require("Core/TYL_RegionDecay")
local buildingLookupEnabled = false
local chunkDecayEnabled = false
local regionDecayRegistered = false
local serverStarted = false

local function decayOnChunkLoad(chunk)
    Sched.TYL_LookupLoadedBuildings(chunk)
    if chunkDecayEnabled then
        local handledBySweep = regionDecayRegistered and RegionDecay.TYL_HandlesLoadedSquare or nil
        Sched.TYL_DecayOnChunkLoad(chunk, handledBySweep, buildingLookupEnabled)
    end
end

local function updateDecayRegistration()
    local sandbox = getSandboxOptions()
    if not sandbox then return end
    local chunkLoadMs = tonumber(Opt.TYL_GetSandboxValue(sandbox, "TYL.chunkLoadBudgetMs", 100)) or 100
    local tickMs = tonumber(Opt.TYL_GetSandboxValue(sandbox, "TYL.tickBudgetMs", 20)) or 20
    Sched.TYL_SetBudgets(math.max(0, math.min(250, chunkLoadMs)), math.max(1, math.min(100, tickMs)))

    if not RegionDecay or not serverStarted or not Events.OnTickEvenPaused then return end
    local autoLoad = Opt.TYL_GetSandboxValue(sandbox, "TYL.autoLoadRegionsWhenEmpty", false) == true
    if autoLoad == true and not regionDecayRegistered then
        Events.OnTickEvenPaused.Add(RegionDecay.TYL_TickRegionDecay)
        regionDecayRegistered = true
    elseif not autoLoad and regionDecayRegistered then
        Events.OnTickEvenPaused.Remove(RegionDecay.TYL_TickRegionDecay)
        RegionDecay.TYL_PauseRegionDecay()
        regionDecayRegistered = false
    end

    if not Events.LoadChunk then return end
    buildingLookupEnabled = Opt.TYL_GetSandboxValue(sandbox, "TYL.buildingLookup", false) == true
    Sched.TYL_SetBuildingLookupEnabled(buildingLookupEnabled)

    local decay = Opt.TYL_GetSandboxValue(sandbox, "TYL.decayOnChunkLoad", true) == true
    if decay ~= chunkDecayEnabled then
        if decay then
            Sched.TYL_ResetLoadDecayBudget()
            Events.OnTickEvenPaused.Add(Sched.TYL_ResetLoadDecayBudget)
        else
            Events.OnTickEvenPaused.Remove(Sched.TYL_ResetLoadDecayBudget)
        end
        chunkDecayEnabled = decay
    end
end

local function warnUnresolvedMaps()
    local maps = getLotDirectories()
    local unresolved = {}
    for i = 0, maps:size() - 1 do
        local map = maps:get(i)
        if not fileExists("media/maps/" .. map .. "/map.info") then
            unresolved[#unresolved + 1] = string.format("%q", map)
        end
    end
    if #unresolved > 0 then
        print("[TYL map warning] Cannot resolve map.info for configured Map= entries: "
            .. table.concat(unresolved, ", ")
            .. ". Check Mods= and the map folder names. Skipped map folders can suppress building and room data in later maps.")
    end
end

info("TYL: server scripts loaded (scheduled server decay)")

if Events.OnInitGlobalModData then
    Events.OnInitGlobalModData.Add(TYL_WakeDecay)
    Events.OnInitGlobalModData.Add(updateDecayRegistration)
end
if isServer() and Events.OnServerStarted then
    Events.OnServerStarted.Add(warnUnresolvedMaps)
    if Events.LoadChunk then Events.LoadChunk.Add(decayOnChunkLoad) end
end
if Events.OnServerStarted then
    Events.OnServerStarted.Add(TYL_WakeDecay)
    Events.OnServerStarted.Add(function()
        -- The world loads saved safehouses after OnInitGlobalModData.
        serverStarted = true
        updateDecayRegistration()
    end)
end
if Events.OnGameStart then
    Events.OnGameStart.Add(TYL_WakeDecay)
    Events.OnGameStart.Add(updateDecayRegistration)
end
if Events.OnClientCommand then
    Events.OnClientCommand.Add(function(module, command, player, args)
        if module == Admin.MODULE and command == Admin.COMMAND then
            Sched.TYL_QueueAdminDecay(player, args)
        elseif module == Admin.MODULE and command == Admin.CLEAR_BUILDING_ROLL_CACHE then
            Sched.TYL_ClearBuildingRollCache(player)
        elseif module == Admin.MODULE and (command == Admin.LIST_SURVIVOR_STORIES
            or command == Admin.FORCE_SURVIVOR_STORY) then
            Sched.TYL_AdminSurvivorStory(player, command, args)
        else
            TYL_OnClientCommand(module, command, player, args)
        end
    end)
end

if Events.OnSandboxOptionsChanged then
    Events.OnSandboxOptionsChanged.Add(function()
        TYL_InvalidateConfig()
        updateDecayRegistration()
        TYL_WakeDecay()
    end)
end

return M
