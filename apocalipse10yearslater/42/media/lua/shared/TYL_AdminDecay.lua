local M = {
    MODULE = "TYLTreeGen",
    COMMAND = "TYL_forceDecay",
    CLEAR_BUILDING_ROLL_CACHE = "TYL_clearBuildingRollCache",
    LIST_SURVIVOR_STORIES = "TYL_listSurvivorStories",
    FORCE_SURVIVOR_STORY = "TYL_forceSurvivorStory",
}
local MAX_DISTANCE = 12

function M.isAdmin(player)
    return player ~= nil and player:isAccessLevel("admin")
end

function M.canTarget(player, x, y, z)
    return type(x) == "number" and x % 1 == 0 and type(y) == "number" and y % 1 == 0
        and type(z) == "number" and z == math.floor(player:getZ())
        and math.abs(x - math.floor(player:getX())) <= MAX_DISTANCE
        and math.abs(y - math.floor(player:getY())) <= MAX_DISTANCE
end

return M
