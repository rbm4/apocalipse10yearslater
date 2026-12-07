local Admin = require("TYL_AdminDecay")
local DebugTools = require("ApocalipseBR_BPLib_DebugTools")
require "ISUI/ISModalDialog"

local function requestDecay(player, x, y, z)
    if Admin.isAdmin(player) and Admin.canTarget(player, x, y, z) then
        sendClientCommand(player, Admin.MODULE, Admin.COMMAND, {x = x, y = y, z = z})
    end
end

local function confirmClearBuildingRollCache(player, button)
    if button.internal == "YES" and Admin.isAdmin(player) then
        sendClientCommand(player, Admin.MODULE, Admin.CLEAR_BUILDING_ROLL_CACHE, {})
    end
end

local function requestClearBuildingRollCache(player)
    local modal = ISModalDialog:new(0, 0, 380, 140, getText("ContextMenu_TYL_ClearBuildingRollCache_Confirm"),
        true, player, confirmClearBuildingRollCache, player:getPlayerNum())
    modal:initialise()
    modal:addToUIManager()
end

local function addDecayOptions(playerIndex, worldObjects, addOption)
    if not isClient() then return end
    local player = getSpecificPlayer(playerIndex)
    if not Admin.isAdmin(player) then return end
    local picked = worldObjects and worldObjects[1]
    local square = picked and picked:getSquare()
    if not square or not square:getFloor() then return end

    local x, y, z = square:getX(), square:getY(), square:getZ()
    if not Admin.canTarget(player, x, y, z) then return end
    addOption(getText("ContextMenu_TYL_ForceDecayArea"), player, requestDecay, x, y, z)
    addOption(getText("ContextMenu_TYL_ClearBuildingRollCache"), player, requestClearBuildingRollCache)
end

DebugTools.register("world", "apocalipse10yearslater:force-decay-area", addDecayOptions)
