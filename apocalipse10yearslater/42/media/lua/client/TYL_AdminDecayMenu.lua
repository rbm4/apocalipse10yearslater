local Admin = require("TYL_AdminDecay")
local DebugTools = require("ApocalipseBR_BPLib_DebugTools")
require "ISUI/ISModalDialog"
require "ISUI/ISComboBox"

local storyRequestID = 0
local pendingStoryRequest
local storyMessages = {
    busy = "ContextMenu_TYL_ForceStory_Busy",
    ineligible = "ContextMenu_TYL_ForceStory_Ineligible",
    queued = "ContextMenu_TYL_ForceStory_Queued",
    unavailable = "ContextMenu_TYL_ForceStory_Unavailable",
}

local function requestStory(player, command, args)
    if not Admin.isAdmin(player) or not Admin.canTarget(player, args.x, args.y, args.z) then return end
    storyRequestID = storyRequestID + 1
    args.requestID = storyRequestID
    pendingStoryRequest = {id = storyRequestID, player = player, command = command, target = args}
    sendClientCommand(player, Admin.MODULE, command, args)
end

local function requestStoryList(player, x, y, z)
    requestStory(player, Admin.LIST_SURVIVOR_STORIES, {x = x, y = y, z = z})
end

local function confirmStory(selection, button)
    if button.internal ~= "YES" then return end
    local storyID = selection.combo:getSelectedText()
    if not storyID then return end
    local target = selection.target
    requestStory(selection.player, Admin.FORCE_SURVIVOR_STORY, {
        x = target.x, y = target.y, z = target.z, buildingID = selection.buildingID, storyID = storyID,
    })
end

local function showStoryPicker(request, args)
    local selection = {player = request.player, target = request.target, buildingID = args.buildingID}
    local dialog = ISModalDialog:new(0, 0, 520, 145, getText("ContextMenu_TYL_ForceStory_Prompt"),
        true, selection, confirmStory, request.player:getPlayerNum())
    dialog:initialise()
    local combo = ISComboBox:new(16, 55, dialog:getWidth() - 32, getTextManager():getFontHeight(UIFont.Small) + 8)
    combo:initialise()
    for _, storyID in ipairs(args.storyIDs) do combo:addOption(storyID) end
    dialog:addChild(combo)
    selection.combo = combo
    dialog:addToUIManager()
end

Events.OnServerCommand.Add(function(module, command, args)
    local request = pendingStoryRequest
    if module ~= Admin.MODULE or not request or command ~= request.command
        or not args or args.requestID ~= request.id then return end
    pendingStoryRequest = nil
    if not Admin.isAdmin(request.player) then return end
    if args.status == "list" then
        showStoryPicker(request, args)
    else
        local message = getText(storyMessages[args.status] or storyMessages.unavailable)
        local dialog = ISModalDialog:new(0, 0, 380, 135, message, false, nil, nil, request.player:getPlayerNum())
        dialog:initialise()
        dialog:addToUIManager()
    end
end)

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
    if square:getBuildingDef() then
        addOption(getText("ContextMenu_TYL_ForceStory"), player, requestStoryList, x, y, z)
    end
end

DebugTools.register("world", "apocalipse10yearslater:force-decay-area", addDecayOptions)
