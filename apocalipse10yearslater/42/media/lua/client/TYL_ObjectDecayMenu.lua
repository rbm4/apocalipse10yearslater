function TYL_OD_RefuseItem()
    return false
end

local TYL_OD_MODULE = "TYLTreeGen"
local TYL_OD_COMMAND = "TYL_removeVegetation"
local TYL_OD_BLEND_PREFIX = "street_curbs_01_blend_"

local function TYL_L(key, fallback)
    local ok, text = pcall(getText, key)
    if ok and type(text) == "string" and text ~= "" and text ~= key then return text end
    return fallback
end

local TYL_OD_Detect
local removeCursorClass
local kindAt

local TYLODRemoveVegetation = ISBaseTimedAction:derive("TYLODRemoveVegetation")

function TYLODRemoveVegetation:new(character, square, kind)
    local o = ISBaseTimedAction.new(self, character)
    o.square = square
    o.kind = kind or "furniture"
    o.tylRemove = true
    o.stopOnWalk = true
    o.stopOnRun = true
    o.maxTime = o:getDuration()
    return o
end

function TYLODRemoveVegetation:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    return 100
end

function TYLODRemoveVegetation:isValid()
    return kindAt(self.square, self.kind)
end

function TYLODRemoveVegetation:waitToStart()
    self.character:faceLocation(self.square:getX(), self.square:getY())
    return self.character:shouldBeTurning()
end

function TYLODRemoveVegetation:update()
    self.character:faceLocation(self.square:getX(), self.square:getY())
    self.character:setMetabolicTarget(Metabolics.LightWork)
end

local FORAGE_ANIM = (CharacterActionAnims and CharacterActionAnims.Forage) or "Forage"

function TYLODRemoveVegetation:start()
    self:setActionAnim(FORAGE_ANIM)
    self:setOverrideHandModels(nil, nil)
    self.sound = self.character:playSound("RemoveGrass")
end

function TYLODRemoveVegetation:stopSound()
    if self.sound and self.sound ~= 0 then
        self.character:stopOrTriggerSound(self.sound)
        self.sound = nil
    end
end

function TYLODRemoveVegetation:stop()
    self:stopSound()
    ISBaseTimedAction.stop(self)
end

function TYLODRemoveVegetation:perform()
    self:stopSound()
    sendClientCommand(self.character, TYL_OD_MODULE, TYL_OD_COMMAND, {
        x = self.square:getX(), y = self.square:getY(), z = self.square:getZ(), kind = self.kind,
    })
    ISBaseTimedAction.perform(self)
end

local function TYL_OD_Marked(obj)
    if not (obj and obj.getModData) then
        return false
    end

    local md = nil

    pcall(function()
        md = obj:getModData()
    end)

    return (md and md.TYLObjectOvergrown and md.TYLODOriginal) and true or false
end

local function TYL_OD_Block(obj, blocked)
    blocked[obj] = true

    pcall(function()
        local c = obj:getContainer()
        if c then
            blocked[c] = true
        end
    end)

    pcall(function()
        for i = 0, obj:getContainerCount() - 1 do
            local c = obj:getContainerByIndex(i)
            if c then
                blocked[c] = true
            end
        end
    end)
end

local function TYL_OD_Strip(context, blocked)
    if not (context and context.options and context.removeOption) then
        return
    end

    for i = #context.options, 1, -1 do
        local opt = context.options[i]

        if opt then
            if (opt.target and blocked[opt.target])
                or (opt.param1 and blocked[opt.param1])
                or (opt.param2 and blocked[opt.param2]) then
                if context.removeOption then
                    context:removeOption(opt)
                elseif opt.name then
                    context:removeOptionByName(opt.name)
                end
            elseif opt.subMenu then
                TYL_OD_Strip(opt.subMenu, blocked)
            end
        end
    end
end

local function TYL_OD_SpriteName(obj)
    local name = nil
    pcall(function() name = obj:getSprite():getName() end)
    if not name then
        pcall(function() name = obj:getSpriteName() end)
    end
    return name
end

local function TYL_OD_IsOvergrownSprite(name)
    return type(name) == "string"
        and (name:find("_Simon_MD_", 1, true) ~= nil or name:find("_overgrown_", 1, true) ~= nil)
end

local function TYL_OD_IsOwnedVegetation(name)
    return type(name) == "string"
        and (name:sub(1, 11) == "e_newgrass_" or name:sub(1, 13) == "d_plants_tyl_")
end

local function TYL_OD_IsVegOverlay(name)
    return type(name) == "string" and name ~= "blends_natural_01_87"
        and name:sub(1, 18) == "blends_natural_01_"
end

local function TYL_OD_HasMd(obj)
    local ok, has = pcall(function() return obj:hasModData() end)
    return ok and has
end

function TYL_OD_Detect(square)
    local found = nil
    local function mark(kind, obj)
        found = found or { square = square }
        found[kind] = true
        if obj and not found.object and obj ~= square:getFloor() then found.object = obj end
    end

    local md = nil
    pcall(function()
        if square:hasModData() then md = square:getModData() end
    end)
    if md and not md.TYLBCLEAN
        and (md.TYLBBLEND or md.TYLBATT or md.TYLBFULL or md.TYLBFLOOR) then
        mark("blend")
    end

    local list = nil
    pcall(function() list = square:getObjects() end)
    local n = 0
    pcall(function() n = list:size() end)
    for i = 0, n - 1 do
        local obj = list:get(i)
        if obj then
            if TYL_OD_Marked(obj) then
                mark("overgrown", obj)
            else
                local name = TYL_OD_SpriteName(obj)
                if TYL_OD_IsOvergrownSprite(name) then
                    mark("overgrown", obj)
                elseif TYL_OD_IsOwnedVegetation(name) then
                    mark("vegetation", obj)
                elseif name and name:sub(1, #TYL_OD_BLEND_PREFIX) == TYL_OD_BLEND_PREFIX then
                    mark("blend", obj)
                elseif TYL_OD_HasMd(obj) then
                    local md = obj:getModData()
                    if md.TYLPIECE == true then mark("blend", obj)
                    elseif md.TYLBush == true then mark("bush", obj) end
                end
            end
        end
    end
    local floor = nil
    pcall(function() floor = square:getFloor() end)
    if floor then
        pcall(function()
            local a = floor:getAttachedAnimSprite()
            if not a then return end
            for i = 0, a:size() - 1 do
                local inst = a:get(i)
                local ps = inst and inst.parentSprite or nil
                if ps == nil and inst and inst.getParentSprite then ps = inst:getParentSprite() end
                local nm = ps and ps:getName() or nil
                if TYL_OD_IsVegOverlay(nm) then
                    mark("blend", floor)
                    return
                end
            end
        end)
    end
    return found
end

local function TYL_OD_Kinds(square)
    local k = { grass = false, blend = false, bush = false }
    local hit = TYL_OD_Detect(square)
    if hit then
        k.grass = hit.vegetation == true
        k.blend = hit.blend == true
    end
    local list = square:getObjects()
    for i = 0, list:size() - 1 do
        local obj = list:get(i)
        if obj:hasModData() and obj:getModData().TYLBush == true then
            k.bush = true
            break
        end
    end
    if not k.grass then
        local ok, g = pcall(square.getGrassLike, square)
        local floor = square:getFloor()
        for i = 0, (ok and g) and g:size() - 1 or -1 do
            if g:get(i) ~= floor then k.grass = true; break end
        end
    end
    return k
end

local function areaCoords(cursor, x, y, z)
    local out = {}
    local ok, list = pcall(cursor.getSquares, cursor, x, y, z)
    for i = 1, (ok and type(list) == "table") and #list or 0 do
        local s = list[i]
        if s then out[#out + 1] = s:getX(); out[#out + 1] = s:getY(); out[#out + 1] = s:getZ() end
    end
    return out
end

local function cutValid(square, mode)
    return square ~= nil and TYL_OD_Kinds(square)[mode] == true
end

local clientAreas = {}

local function hookVanillaCutting()
    local C = ISScytheGrassCursor
    if C and not C.tylHook then
        C.tylHook = true
        local origNew, origValid, origArea, origCreate = C.new, C.isValid, C.isValidArea, C.create
        function C:new(character, scythe, ...)
            local o = origNew(self, character, scythe, ...)
            o.tylMode = TYL_OD_NextCutMode or "vanilla"
            TYL_OD_NextCutMode = nil
            return o
        end
        function C:isValid(square, ...)
            local mode = self.tylMode or "vanilla"
            if mode == "vanilla" then return origValid(self, square, ...) end
            return cutValid(square, mode)
        end
        if origArea then
            function C:isValidArea(x, y, z, ...)
                local mode = self.tylMode or "vanilla"
                if mode == "vanilla" then return origArea(self, x, y, z, ...) end
                local ok, list = pcall(self.getSquares, self, x, y, z)
                for i = 1, (ok and type(list) == "table") and #list or 0 do
                    if cutValid(list[i], mode) then return true end
                end
                return false
            end
        end
        function C:create(x, y, z, ...)
            local mode = self.tylMode or "vanilla"
            local area = areaCoords(self, x, y, z)
            clientAreas[#clientAreas + 1] = { mode = mode, area = area }
            if #clientAreas > 8 then table.remove(clientAreas, 1) end
            sendClientCommand(self.character, TYL_OD_MODULE, "TYL_cutMode", { mode = mode, area = area })
            return origCreate(self, x, y, z, ...)
        end
    end
    if ISScything and not ISScything.tylClientHook then
        ISScything.tylClientHook = true
        local origValid = ISScything.isValid
        function ISScything:isValid(...)
            if not isClient() then return origValid(self, ...) end
            if not self.tylArea then
                local sq = self.sq
                self.tylArea = { mode = "vanilla" }
                for i = #clientAreas, 1, -1 do
                    local e, hit = clientAreas[i], false
                    for j = 1, sq and #e.area or 0, 3 do
                        if e.area[j] == sq:getX() and e.area[j + 1] == sq:getY() and e.area[j + 2] == sq:getZ() then hit = true; break end
                    end
                    if hit then self.tylArea = table.remove(clientAreas, i); break end
                end
            end
            local area = self.tylArea
            if area.mode == "vanilla" then return origValid(self, ...) end
            self.tylValidN = (self.tylValidN or 0) - 1
            if self.tylValidN <= 0 then
                self.tylValid = false
                local cell = getCell()
                for j = 1, #area.area, 3 do
                    if cutValid(cell:getGridSquare(area.area[j], area.area[j + 1], area.area[j + 2]), area.mode) then
                        self.tylValid = true
                        break
                    end
                end
                self.tylValidN = 30
            end
            return self.tylValid == true
        end
    end
end

local function findScythe(playerObj)
    local inv = playerObj:getInventory()
    local tags = ItemTag and { ItemTag.SCYTHE, ItemTag.HAND_SCYTHE } or { "Scythe", "HandScythe" }
    for i = 1, 2 do
        if tags[i] ~= nil then
            local item = inv:getFirstTagRecurse(tags[i])
            if item then return item end
        end
    end
    return nil
end

local CUT_OPTIONS = {
    { "grass", "ContextMenu_TYL_CutGrass", "Scythe: Cut Grass", "ContextMenu_TYL_CutGrassTip",
        "Cuts grass and tall grass on the highlighted area. Terrain and natural blends stay." },
    { "blend", "ContextMenu_TYL_CutBlend", "Scythe: Cut Blend", "ContextMenu_TYL_CutBlendTip",
        "Removes the natural blend on the highlighted area. The original floor stays." },
    { "bush", "ContextMenu_TYL_CutBush", "Scythe: Cut Bushes", "ContextMenu_TYL_CutBushTip",
        "Removes bushes on the highlighted area." },
}

local function addTip(option, text)
    local tip = option and ISWorldObjectContextMenu and ISWorldObjectContextMenu.addToolTip and ISWorldObjectContextMenu.addToolTip()
    if tip then
        tip.description = text
        option.toolTip = tip
    end
end

local function vanillaGardening(context)
    local W, F = ISWorldObjectContextMenu or {}, ISFarmingMenu or {}
    local fns = {}
    for _, f in ipairs({ W.onScytheGrass or false, W.onRemoveGrass or false, F.onPlow or false, F.onShovel or false,
        F.onSeed or false, F.onWater or false, F.onHarvest or false }) do
        if f then fns[f] = true end
    end
    local label = TYL_L("ContextMenu_Gardening", "Gardening")
    for _, opt in ipairs(context.options) do
        if opt and opt.subOption then
            local sub = context:getSubMenu(opt.subOption)
            if sub and opt.name == label then return sub end
            for _, o in ipairs(sub and sub.options or {}) do
                if o and o.onSelect and fns[o.onSelect] then return sub end
            end
        end
    end
    return nil
end

local function hasOption(menu, name)
    for _, opt in ipairs(menu.options) do
        if opt and opt.name == name then return opt end
    end
    return nil
end

local function nearbyKinds(square)
    local k = { grass = false, blend = false, bush = false }
    local cell = getCell()
    for dy = -1, 1 do
        for dx = -1, 1 do
            local s = cell:getGridSquare(square:getX() + dx, square:getY() + dy, square:getZ())
            if s then
                local sk = TYL_OD_Kinds(s)
                k.grass, k.blend, k.bush = k.grass or sk.grass, k.blend or sk.blend, k.bush or sk.bush
            end
        end
    end
    return k
end

local function TYL_OD_AddCutMenu(garden, playerObj, square)
    if not ISScytheGrassCursor then return end
    local scythe = findScythe(playerObj)
    if not scythe then return end
    local kinds = nearbyKinds(square)
    for _, c in ipairs(CUT_OPTIONS) do
        local mode = c[1]
        local name = TYL_L(c[2], c[3])
        if kinds[mode] and not hasOption(garden, name) then
            local o = garden:addOption(name, nil, function()
                TYL_OD_NextCutMode = mode
                if ISWorldObjectContextMenu and ISWorldObjectContextMenu.onScytheGrass then
                    ISWorldObjectContextMenu.onScytheGrass(playerObj, scythe)
                else
                    getCell():setDrag(ISScytheGrassCursor:new(playerObj, scythe), playerObj:getPlayerNum())
                end
            end)
            if o then
                o.iconTexture = scythe.getTex and scythe:getTex() or nil
                addTip(o, TYL_L(c[4], c[5]))
            end
        end
    end
end

local function gardenMenu(context, playerObj, square, hasRemove)
    local g = vanillaGardening(context)
    if g then return g end
    if not hasRemove then
        if not findScythe(playerObj) then return nil end
        local k = nearbyKinds(square)
        if not (k.grass or k.blend or k.bush) then return nil end
    end
    g = ISContextMenu:getNew(context)
    context:addSubMenu(context:addOption(TYL_L("ContextMenu_Gardening", "Gardening")), g)
    return g
end

local REMOVALS = {
    { "grass", "ContextMenu_TYL_RemoveGrass", "Remove Grass", "ContextMenu_TYL_RemoveGrassTip",
        "Removes grass tile by tile. Terrain and natural blends stay." },
    { "blend", "ContextMenu_TYL_RemoveBlend", "Remove Natural Blend", "ContextMenu_TYL_RemoveBlendTip",
        "Removes the natural blend tile by tile. Grass and the original floor stay." },
    { "furniture", "ContextMenu_TYL_RemoveVegetation", "Remove Vegetation", "ContextMenu_TYL_RemoveVegetationTip",
        "Clears the overgrowth from this furniture." },
}

kindAt = function(square, kind)
    if not square then return false end
    if kind == "furniture" then
        local hit = TYL_OD_Detect(square)
        return hit ~= nil and hit.overgrown == true
    end
    return TYL_OD_Kinds(square)[kind] == true
end

local function queueRemoval(playerObj, square, kind)
    local q = ISTimedActionQueue.getTimedActionQueue and ISTimedActionQueue.getTimedActionQueue(playerObj)
    for _, a in ipairs(q and q.queue or {}) do
        if a.tylRemove and a.square == square and a.kind == kind then return end
    end
    if luautils and luautils.walkAdj and not luautils.walkAdj(playerObj, square, true) then return end
    ISTimedActionQueue.add(TYLODRemoveVegetation:new(playerObj, square, kind))
end

local RemoveCursor = nil
removeCursorClass = function()
    if RemoveCursor or not ISRemovePlantCursor then return RemoveCursor end
    RemoveCursor = ISRemovePlantCursor:derive("TYLRemoveVegetationCursor")
    function RemoveCursor:new(character, kind)
        local o = ISRemovePlantCursor.new(self, character, "tyl_" .. kind)
        o.tylKind = kind
        return o
    end
    function RemoveCursor:isValid(square)
        return kindAt(square, self.tylKind)
    end
    function RemoveCursor:getRemovableObject(square)
        if not kindAt(square, self.tylKind) then return nil end
        local hit = TYL_OD_Detect(square)
        if self.tylKind == "furniture" then return square:getFloor() end
        return (self.tylKind ~= "blend" and hit and hit.object) or square:getFloor()
    end
    function RemoveCursor:create(x, y, z)
        local square = getCell():getGridSquare(x, y, z)
        if self:isValid(square) then queueRemoval(self.character, square, self.tylKind) end
    end
    function RemoveCursor:getAPrompt()
        for _, r in ipairs(REMOVALS) do
            if r[1] == self.tylKind then return TYL_L(r[2], r[3]) end
        end
    end
    return RemoveCursor
end

local function vanillaRemoveGrass(context)
    local fn = ISWorldObjectContextMenu and ISWorldObjectContextMenu.onRemoveGrass
    if not fn then return nil end
    local function scan(menu)
        for _, o in ipairs(menu.options) do
            if o and o.onSelect == fn then return o end
            local sub = o and o.subOption and menu.getSubMenu and menu:getSubMenu(o.subOption)
            local hit = sub and scan(sub)
            if hit then return hit end
        end
    end
    return scan(context)
end

local function TYL_OD_AddOption(player, context, worldobjects, test)
    if test or not (context and worldobjects) then
        return
    end

    local blocked = nil
    for _, obj in ipairs(worldobjects) do
        if TYL_OD_Marked(obj) then
            blocked = blocked or {}
            TYL_OD_Block(obj, blocked)
        end
    end
    if blocked then
        TYL_OD_Strip(context, blocked)
    end

    local playerObj = getSpecificPlayer(player)
    if not playerObj then
        return
    end
    local square, present, seen = nil, {}, {}
    local furnitureSquare = nil
    for _, obj in ipairs(worldobjects) do
        local sq = obj.getSquare and obj:getSquare() or nil
        if sq and not furnitureSquare and kindAt(sq, "furniture") then
            furnitureSquare = sq
        end
    end
    for _, obj in ipairs(worldobjects) do
        local sq = obj.getSquare and obj:getSquare() or nil
        if sq and not seen[sq] then
            seen[sq] = true
            square = square or sq
            local any = false
            for _, r in ipairs(REMOVALS) do
                if r[1] ~= "furniture" and kindAt(sq, r[1]) then present[r[1]] = true; any = true end
            end
            if any then square = sq; break end
        end
    end
    if furnitureSquare then
        present.furniture = true
        square = square or furnitureSquare
    end
    if not square then
        return
    end
    local vanillaGrass = vanillaRemoveGrass(context)
    local tylGrass = TYL_OD_Detect(square)
    if vanillaGrass and not (tylGrass and tylGrass.vegetation) then present.grass = nil end
    local anyRemoval = present.grass or present.blend or present.furniture

    local garden = nil
    local ok, err = pcall(function()
        garden = gardenMenu(context, playerObj, square, anyRemoval)
        if garden then TYL_OD_AddCutMenu(garden, playerObj, square) end
    end)
    if not ok then print("[TYL menu] gardening error: " .. tostring(err)) end

    for _, r in ipairs(REMOVALS) do
        local text = TYL_L(r[2], r[3])
        local top = hasOption(context, text)
        if top and top ~= vanillaGrass then context:removeOptionByName(text) end
    end
    if not garden then return end
    local menu = garden
    for _, r in ipairs(REMOVALS) do
        local kind, text = r[1], TYL_L(r[2], r[3])
        if present[kind] then
            local function onSelect()
                if kind == "furniture" then
                    queueRemoval(playerObj, furnitureSquare or square, kind)
                    return
                end
                local C = removeCursorClass()
                if C then
                    getCell():setDrag(C:new(playerObj, kind), playerObj:getPlayerNum())
                else
                    queueRemoval(playerObj, square, kind)
                end
            end
            local opt = (kind == "grass" and vanillaGrass) or hasOption(menu, text)
            if opt then
                opt.onSelect = onSelect
                opt.tylODRemove = true
            else
                opt = menu:addOption(text, worldobjects, onSelect)
                if opt then opt.tylODRemove = true end
            end
            addTip(opt, TYL_L(r[4], r[5]))
        end
    end
end

local function TYL_OD_AddOptionSafe(player, context, worldobjects, test)
    local ok, err = pcall(TYL_OD_AddOption, player, context, worldobjects, test)
    if not ok then
        print("[TYL menu] error: " .. tostring(err))
    end
end

local function register()
    hookVanillaCutting()
    if TYL_OD_MENU_HANDLER then
        Events.OnFillWorldObjectContextMenu.Remove(TYL_OD_MENU_HANDLER)
    end
    TYL_OD_MENU_HANDLER = TYL_OD_AddOptionSafe
    Events.OnFillWorldObjectContextMenu.Add(TYL_OD_AddOptionSafe)
end
Events.OnGameStart.Add(register)
