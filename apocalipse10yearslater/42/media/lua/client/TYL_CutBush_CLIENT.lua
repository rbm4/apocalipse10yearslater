if isServer and isServer() then return end

local MARKER_KEY = "TYLReclamationBlend"
local VERSION_KEY = "TYLReclamationBlendVersion"
local ROLE_KEY = "TYLReclamationBlendRole"
local LAYER_KEY = "TYLReclamationBlendVisualLayer"
local RENDER_SIGNATURE_KEY = "TYLReclamationRenderSignature"
local VERSION = 1
local COMMAND_MODULE = "TYLReclamation"
local COMMAND_REFRESH = "refreshFloorLayer"
local ATTACHMENT_PREFIX = "TYLReclamationVisual:"
local RETRY_INTERVAL = 8
local RETRY_LIFETIME = 180

local pending = {}
local tick = 0
local tickRegistered = false
local onTick

local function listSize(list)
    return list and list:size() or 0
end

local function objectSpriteName(object)
    local sprite = object and object:getSprite() or nil
    return (sprite and sprite:getName()) or (object and object:getSpriteName() or nil)
end

local function isAnyMarker(object)
    local data = object and object:hasModData() and object:getModData() or nil
    return data and data[MARKER_KEY] == true
end

local function isMarker(object)
    local data = object and object:hasModData() and object:getModData() or nil
    return data and data[MARKER_KEY] == true and tonumber(data[VERSION_KEY]) == VERSION
end

local function isAttachment(instance)
    local name = instance and instance:getName() or nil
    return name and string.sub(name, 1, #ATTACHMENT_PREFIX) == ATTACHMENT_PREFIX
end

local function removeAttachments(object)
    if not object then return end
    local attached = object:getAttachedAnimSprite()
    for index = listSize(attached) - 1, 0, -1 do
        if isAttachment(attached:get(index)) then object:RemoveAttachedAnim(index) end
    end
end

local function underlyingFloor(square)
    local floor = nil
    local objects = square and square:getObjects() or nil
    for index = 0, listSize(objects) - 1 do
        local object = objects:get(index)
        if object and not isAnyMarker(object) then
            local sprite = object:getSprite()
            local properties = sprite and sprite:getProperties() or nil
            if properties and properties:has(IsoFlagType.solidfloor) then floor = object end
        end
    end
    return floor
end

local function collectVisuals(square)
    local result = {}
    if not square then return result end
    local expected = nil
    local squareData = square:hasModData() and square:getModData() or nil
    if squareData and squareData[RENDER_SIGNATURE_KEY] ~= nil then
        expected = tostring(squareData[RENDER_SIGNATURE_KEY])
    end
    local objects = square and square:getObjects() or nil
    for index = 0, listSize(objects) - 1 do
        local object = objects:get(index)
        if isMarker(object) then
            local data = object:getModData()
            local sprite = objectSpriteName(object)
            local role = tostring(data[ROLE_KEY] or "")
            local signature = role .. "=" .. tostring(sprite or "")
            if sprite and sprite ~= "" and (expected == nil or expected == signature) then
                result[#result + 1] = {
                    marker = object,
                    role = role,
                    sprite = sprite,
                    layer = tonumber(data[LAYER_KEY]) or 10,
                }
            end
        end
    end
    table.sort(result, function(a, b)
        if a.layer ~= b.layer then return a.layer < b.layer end
        if a.role ~= b.role then return a.role < b.role end
        return a.sprite < b.sprite
    end)
    if #result > 1 then return { result[1] } end
    return result
end

local function visualSignature(square)
    local visuals = collectVisuals(square)
    local parts = {}
    for index = 1, #visuals do parts[index] = visuals[index].role .. "=" .. visuals[index].sprite end
    return table.concat(parts, "|"), visuals
end

local function refreshFloor(square, expectedSignature)
    if not square then return false end
    local signature, visuals = visualSignature(square)
    if expectedSignature ~= nil and signature ~= tostring(expectedSignature) then return false end

    local objects = square:getObjects()
    local currentMarkers = {}
    for index = 0, listSize(objects) - 1 do
        local object = objects:get(index)
        removeAttachments(object)
        if isMarker(object) then currentMarkers[#currentMarkers + 1] = object end
    end

    if #visuals == 0 then
        for index = 1, #currentMarkers do currentMarkers[index]:setDoRender(false) end
        return true
    end

    local floor = underlyingFloor(square)
    if not floor then return false end
    local rendered = 0
    for index = 1, #visuals do
        local visual = visuals[index]
        local registered = IsoSpriteManager.instance:getSprite(visual.sprite)
        if registered then
            local sprite = IsoSprite.new()
            sprite:LoadSingleTexture(visual.sprite)
            sprite:AddProperties(registered)
            sprite:setName(ATTACHMENT_PREFIX .. visual.role .. ":" .. visual.sprite)
            sprite:setTileType(registered:getTileType())
            sprite:setAnimate(false)
            floor:addAttachedAnimSpriteInstance(sprite:newInstance())
            visual.marker:setDoRender(false)
            rendered = rendered + 1
        end
    end
    if rendered == #visuals then
        for index = 1, #currentMarkers do currentMarkers[index]:setDoRender(false) end
        return true
    end

    for index = 1, #currentMarkers do currentMarkers[index]:setDoRender(true) end
    return false
end

local function pendingKey(args)
    return tostring(args.x) .. ":" .. tostring(args.y) .. ":" .. tostring(args.z)
end

local function hasPending()
    for _ in pairs(pending) do return true end
    return false
end

local function registerTick()
    if tickRegistered then return end
    Events.OnTick.Add(onTick)
    tickRegistered = true
end

local function queueRefresh(args, delay)
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
    if not x or not y or not z or not getCell() then return end
    local square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z))
    if not square then return end
    args.x, args.y, args.z = math.floor(x), math.floor(y), math.floor(z)
    args.nextAttempt = tick + (delay or RETRY_INTERVAL)
    args.expiresAt = tick + RETRY_LIFETIME
    pending[pendingKey(args)] = args
    registerTick()
end

onTick = function()
    tick = tick + 1
    for key, args in pairs(pending) do
        if tick >= args.expiresAt then
            pending[key] = nil
        elseif tick >= args.nextAttempt then
            local square = getCell():getGridSquare(args.x, args.y, args.z)
            if square and refreshFloor(square, args.signature) then
                pending[key] = nil
            else
                args.nextAttempt = tick + RETRY_INTERVAL
            end
        end
    end
    if not hasPending() then
        Events.OnTick.Remove(onTick)
        tickRegistered = false
    end
end

local function onServerCommand(module, command, args)
    if module ~= COMMAND_MODULE or command ~= COMMAND_REFRESH or not args or not getCell() then return end
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
    if not x or not y or not z then return end
    local square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z))
    if square and refreshFloor(square, args.signature) then return end
    queueRefresh(args)
end

local function onObjectAdded(object)
    if not isMarker(object) then return end
    local square = object:getSquare()
    if not square then return end
    queueRefresh({ x = square:getX(), y = square:getY(), z = square:getZ() }, 1)
end

local function onObjectAboutToBeRemoved(object)
    if not isAnyMarker(object) then return end
    local square = object:getSquare()
    if not square then return end
    queueRefresh({ x = square:getX(), y = square:getY(), z = square:getZ() }, 1)
end

local function onLoadGridSquare(square)
    if not square then return end
    local objects = square:getObjects()
    for i = 1, objects:size() - 1 do
        if isMarker(objects:get(i)) then
            if #collectVisuals(square) > 0 then refreshFloor(square, nil) end
            return
        end
    end
end

Events.OnServerCommand.Add(onServerCommand)
Events.OnObjectAdded.Add(onObjectAdded)
Events.OnObjectAboutToBeRemoved.Add(onObjectAboutToBeRemoved)
Events.LoadGridsquare.Add(onLoadGridSquare)
