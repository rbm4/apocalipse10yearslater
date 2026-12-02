local TYL_C = require("Core/TYL_Cache")
local Cfg = require("Core/TYL_Data")
local U = require("Core/TYL_Utils")
local Bar = require("Urban/TYL_Barricades")
local OD = require("Urban/TYL_ObjectDecay")
local VB = require("Vegetation/TYL_VegetationBlend")

local TYL_GetConfig = Cfg.TYL_GetConfig
local TYL_Floor = U.TYL_Floor
local TYL_ToNumber = U.TYL_ToNumber

local M = {}

local TYL_PlayerBoxes = {}

local function TYL_OwnBox(player)
    local box = TYL_PlayerBoxes[player]

    if box == nil then
        box = {}
        TYL_PlayerBoxes[player] = box

        local ownerN = TYL_C.boxOwnerN + 1
        TYL_C.boxOwnerN = ownerN
        TYL_C.boxOwners[ownerN] = player
    end

    return box
end

local function TYL_LookAhead(player, radius, cfg)
    if radius <= 0 or (cfg and cfg.lowMemory) then
        return 0, 0, 0
    end
    local f = TYL_C.footLast[player]
    if not (f and f.dirx and (f.spd or 0) >= TYL_C.WALK_MIN) then
        return 0, 0, 0
    end
    local cw = TYL_C.CHUNK or 8
    local ext = TYL_C.LOOK_BASE + f.spd * TYL_C.LOOK_PER_SPD
    if ext > TYL_C.LOOK_MAX then ext = TYL_C.LOOK_MAX end
    ext = TYL_Floor(ext / cw + 0.5) * cw
    local dx = f.dirx > 0.38 and 1 or (f.dirx < -0.38 and -1 or 0)
    local dy = f.diry > 0.38 and 1 or (f.diry < -0.38 and -1 or 0)
    return ext, dx, dy
end

local function TYL_FillBox(box, player, px, py, pz, radius, cfg)
    box.player = player
    local ext, dx, dy = TYL_LookAhead(player, radius, cfg)
    box.minX = px - radius - (dx < 0 and ext or 0)
    box.maxX = px + radius + (dx > 0 and ext or 0)
    box.minY = py - radius - (dy < 0 and ext or 0)
    box.maxY = py + radius + (dy > 0 and ext or 0)
    box.r = radius
    box.ext = ext
    TYL_C.lookRadius = radius
    if ext > 0 then
        TYL_C.lookOn = true
    end
    box.playerZ = pz
    box.px = px
    box.py = py
    box.pz = pz
end

local function TYL_ListBox(box)
    if box._tylListEpoch ~= TYL_C.playerEpoch then
        local count = TYL_C.boxCount + 1
        TYL_C.boxList[count] = box
        TYL_C.boxCount = count
        box._tylListEpoch = TYL_C.playerEpoch
    end
end

local function TYL_TouchPlayerBox(player, px, py, pz, cfg)
    if not player then
        return
    end

    local radius = TYL_ToNumber(cfg and cfg.optimization and cfg.optimization.radius) or 0

    if radius < 0 then
        radius = 0
    end

    local box = TYL_OwnBox(player)

    TYL_FillBox(box, player, px, py, pz, radius, cfg)
    TYL_ListBox(box)
end

local function TYL_UpdatePlayerBoxes()
    local cfg = TYL_GetConfig()
    local epoch = TYL_C.playerEpoch + 1
    TYL_C.playerEpoch = epoch

    if not cfg then
        local owners = TYL_C.boxOwners
        for i = 1, TYL_C.boxOwnerN do
            TYL_PlayerBoxes[owners[i]] = nil
            owners[i] = nil
        end
        TYL_C.boxOwnerN = 0

        for i = 1, TYL_C.boxCount do
            TYL_C.boxList[i] = nil
        end
        TYL_C.boxCount = 0

        local foot = TYL_C.footList
        for i = 1, TYL_C.footN do
            TYL_C.footLast[foot[i]] = nil
            foot[i] = nil
        end
        TYL_C.footN = 0

        return false
    end

    local radius = TYL_ToNumber(cfg.optimization.radius) or 0

    if radius < 0 then
        radius = 0
    end

    local count = 0

    local function addPlayer(player)
        if not player then
            return
        end

        local box = TYL_PlayerBoxes[player]

        if box and box._tylEpoch == epoch then
            return
        end

        local px = TYL_Floor(player:getX())
        local py = TYL_Floor(player:getY())
        local pz = TYL_Floor(player:getZ())

        box = TYL_OwnBox(player)
        TYL_FillBox(box, player, px, py, pz, radius, cfg)
        box._tylEpoch = epoch

        count = count + 1
        TYL_C.boxList[count] = box
        box._tylListEpoch = epoch
    end

    if not isClient() then
        addPlayer(getPlayer())

        local players = getOnlinePlayers()
        local playerN = players and players:size() or 0

        for i = 0, playerN - 1 do
            addPlayer(players:get(i))
        end
    end

    local owners = TYL_C.boxOwners
    local ownerN = TYL_C.boxOwnerN

    for i = ownerN, 1, -1 do
        local player = owners[i]
        local box = TYL_PlayerBoxes[player]

        if box == nil or box._tylEpoch ~= epoch then
            TYL_PlayerBoxes[player] = nil
            owners[i] = owners[ownerN]
            owners[ownerN] = nil
            ownerN = ownerN - 1
        end
    end

    TYL_C.boxOwnerN = ownerN

    local foot = TYL_C.footList
    local footN = TYL_C.footN

    for i = footN, 1, -1 do
        local player = foot[i]

        if TYL_PlayerBoxes[player] == nil then
            TYL_C.footLast[player] = nil
            foot[i] = foot[footN]
            foot[footN] = nil
            footN = footN - 1
        end
    end

    TYL_C.footN = footN

    local oldCount = TYL_C.boxCount
    TYL_C.boxCount = count

    for i = count + 1, oldCount do
        TYL_C.boxList[i] = nil
    end

    return count ~= oldCount
end

local function TYL_OnClientCommand(module, command, player, args)
    local p = TYL_C.perf
    if p.on and p.w then p.w.mpCmds = p.w.mpCmds + 1 end
    if isClient() then
        return
    end

    if module ~= "TYLTreeGen" then
        return
    end

    if command == "TYL_dismantleBarricade" then
        Bar.TYL_BarHandleDismantle(player, args)
    elseif command == "TYL_removeVegetation" then
        OD.TYL_HandleRemoveVegetation(player, args)
    elseif command == "TYL_cutMode" then
        OD.TYL_SetCutMode(player, args)
    elseif command == "TYL_removeBlend" then
        if player and args then
            local x = TYL_ToNumber(args.x)
            local y = TYL_ToNumber(args.y)
            local z = TYL_ToNumber(args.z)

            if x and y and z then
                local inReach = true

                if player.getX then
                    local px = TYL_ToNumber(player:getX())
                    local py = TYL_ToNumber(player:getY())
                    local pz = TYL_ToNumber(player:getZ())

                    if px and py and pz then
                        local dx = px - x
                        local dy = py - y
                        local dz = (pz - z) * 4
                        inReach = dx * dx + dy * dy + dz * dz <= 36
                    end
                end

                if inReach then
                    local done = false
                    if VB.TYL_B_RemoveVegetationAt then
                        done = VB.TYL_B_RemoveVegetationAt(x, y, z)
                    end
                    VB.TYL_B_RemoveBlendAt(x, y, z)
                end
            end
        end
    end
end

M.TYL_OnClientCommand = TYL_OnClientCommand
M.TYL_TouchPlayerBox = TYL_TouchPlayerBox
M.TYL_UpdatePlayerBoxes = TYL_UpdatePlayerBoxes

return M
