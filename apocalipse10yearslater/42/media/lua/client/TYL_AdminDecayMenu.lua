local Admin = require("TYL_AdminDecay")

local function requestDecay(player, x, y, z)
    if Admin.isAdmin(player) and Admin.canTarget(player, x, y, z) then
        sendClientCommand(player, Admin.MODULE, Admin.COMMAND, {x = x, y = y, z = z})
    end
end

local function addDecayOption(playerIndex, context, worldObjects, test)
    if not isClient() then return end
    local player = getSpecificPlayer(playerIndex)
    if not Admin.isAdmin(player) then return end
    local picked = worldObjects and worldObjects[1]
    local square = picked and picked:getSquare()
    if not square or not square:getFloor() then return end

    local x, y, z = square:getX(), square:getY(), square:getZ()
    if not Admin.canTarget(player, x, y, z) then return end
    if test then return ISWorldObjectContextMenu.setTest() end
    context:addOption(getText("ContextMenu_TYL_ForceDecayArea"), player, requestDecay, x, y, z)
end

Events.OnFillWorldObjectContextMenu.Add(addDecayOption)
