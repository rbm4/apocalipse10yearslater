local TYL_BAR_MODULE = "TYLTreeGen"
local TYL_BAR_COMMAND = "TYL_dismantleBarricade"

local function TYL_L(key, fallback)
    local text = nil

    if type(getText) == "function" then
        pcall(function()
            text = getText(key)
        end)
    end

    if type(text) == "string" and text ~= "" and text ~= key then
        return text
    end

    return fallback
end

local TYLBarDisassemble = ISBaseTimedAction:derive("TYLBarDisassemble")

function TYLBarDisassemble:new(character, square, obj)
    local o = {}
    setmetatable(o, self)
    self.__index = self
    o.character = character
    o.square = square
    o.obj = obj
    o.stopOnWalk = true
    o.stopOnRun = true
    o.maxTime = 300
    return o
end

function TYLBarDisassemble:isValid()
    return self.character ~= nil and self.square ~= nil and self.obj ~= nil
end

function TYLBarDisassemble:start()
    if self.obj and self.character and self.character.faceThisObject then
        pcall(function()
            self.character:faceThisObject(self.obj)
        end)
    end
end

function TYLBarDisassemble:perform()
    if self.square and type(sendClientCommand) == "function" then
        local args = {
            x = self.square:getX(),
            y = self.square:getY(),
            z = self.square:getZ(),
        }
        sendClientCommand(self.character, TYL_BAR_MODULE, TYL_BAR_COMMAND, args)
    end

    ISBaseTimedAction.perform(self)
end

local function TYL_BarFindTarget(worldobjects)
    if not worldobjects then
        return nil
    end

    for _, obj in ipairs(worldobjects) do
        if obj and obj.getModData then
            local md = nil
            pcall(function()
                md = obj:getModData()
            end)
            if md and md.TYLBarricade then
                return obj
            end
        end
    end

    return nil
end

local function TYL_BarHasTools(inv)
    if not inv then
        return false
    end

    local hammer = false
    local saw = false

    pcall(function()
        hammer = inv:containsType("Hammer") == true
    end)
    pcall(function()
        saw = inv:containsType("Saw") == true
    end)
    if not saw then
        pcall(function()
            saw = inv:containsType("GardenSaw") == true
        end)
    end

    return hammer and saw
end

local function TYL_OnFillWorldObjectContextMenu(player, context, worldobjects, test)
    if test and ISWorldObjectContextMenu and ISWorldObjectContextMenu.Test then
        return
    end

    local obj = TYL_BarFindTarget(worldobjects)

    if not obj then
        return
    end

    local playerObj = nil

    pcall(function()
        playerObj = getSpecificPlayer(player)
    end)

    if not playerObj then
        return
    end

    local inv = nil

    pcall(function()
        inv = playerObj:getInventory()
    end)

    if TYL_BarHasTools(inv) then
        context:addOption(TYL_L("ContextMenu_TYL_DismantleBarricade", "Dismantle Barricade"), worldobjects, function()
            local square = obj:getSquare()
            if not square then
                return
            end
            ISTimedActionQueue.add(TYLBarDisassemble:new(playerObj, square, obj))
        end)
    else
        local option = context:addOption(
            TYL_L("ContextMenu_TYL_DismantleBarricadeTools", "Dismantle Barricade (Hammer + Saw)"),
            worldobjects, nil)
        option.notSelectable = true
    end
end

Events.OnFillWorldObjectContextMenu.Add(TYL_OnFillWorldObjectContextMenu)
