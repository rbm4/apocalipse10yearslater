require "TimedActions/ISBaseTimedAction"

TYL_CutBushAction = ISBaseTimedAction:derive("TYL_CutBushAction")

function TYL_CutBushAction:isValid()
    return self.character ~= nil
        and not self.character:isDead()
        and self.object ~= nil
        and self.square ~= nil
end

function TYL_CutBushAction:update()
    self.character:faceThisObject(self.object)
end

function TYL_CutBushAction:start()
    self.character:faceThisObject(self.object)
    self:setActionAnim((CharacterActionAnims and CharacterActionAnims.Forage) or "Forage")
    self.sound = self.character:getEmitter():playSound("BushRustle")
end

function TYL_CutBushAction:stop()
    if self.sound then
        local em = self.character:getEmitter()
        if em.stopSoundByID then em:stopSoundByID(self.sound) else em:stopSound(self.sound) end
        self.sound = nil
    end
    ISBaseTimedAction.stop(self)
end

function TYL_CutBushAction:perform()
    if self.sound then
        local em = self.character:getEmitter()
        if em.stopSoundByID then em:stopSoundByID(self.sound) else em:stopSound(self.sound) end
        self.sound = nil
    end

    if self.square and self.object then
        self.square:transmitRemoveItemFromSquare(self.object)
        self.square:RemoveTileObject(self.object)

        if self.character:getInventory() and ZombRand(1, 4) == 1 then
            self.character:getInventory():AddItem("Base.Twigs")
        end
    end

    ISBaseTimedAction.perform(self)
end

function TYL_CutBushAction:new(character, square, object)
    local o = ISBaseTimedAction.new(self, character)
    o.character = character
    o.square = square
    o.object = object
    o.maxTime = 100
    o.stopOnWalk = true
    o.stopOnRun = true
    o.stopOnAim = true
    return o
end
