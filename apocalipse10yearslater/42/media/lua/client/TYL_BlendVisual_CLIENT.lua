if isServer and isServer() then return end

local PREFIX = "TYLBV:"
local pending = {}
local tick = 0
local spriteCache = {}
local refreshErrs = 0
local function stripOurs(floor)
    local att = floor:getAttachedAnimSprite()
    if not att then return end
    for i = att:size() - 1, 0, -1 do
        local inst = att:get(i)
        local nm = nil
        pcall(function() nm = inst:getName() end)
        if not nm then
            pcall(function() nm = inst:getParentSprite():getName() end)
        end
        if nm and string.sub(nm, 1, #PREFIX) == PREFIX then
            floor:RemoveAttachedAnim(i)
        end
    end
end

local function proxySprite(name)
    local s = spriteCache[name]
    if s then return s end
    local registered = IsoSpriteManager.instance:getSprite(name)
    if not registered then return nil end
    s = IsoSprite.new()
    s:LoadSingleTexture(name)
    s:AddProperties(registered)
    s:setName(PREFIX .. name)
    pcall(function() s:setTileType(registered:getTileType()) end)
    s:setAnimate(false)
    spriteCache[name] = s
    return s
end

local function refresh(square)
    local floor = square:getFloor()
    if not floor then return false end
    local md = square:getModData()
    local names = md and md.TYLBBLEND or nil
    if md and md.TYLBCLEAN then names = nil end

    stripOurs(floor)
    if true then
        return true
    end
    if not names or names == "" then
        return true
    end

    local list = {}
    for name in string.gmatch(names, "[^|]+") do list[#list + 1] = name end
    local att = floor:getAttachedAnimSprite()
    local ok = true
    for i = #list, 1, -1 do
        local spr = proxySprite(list[i])
        if spr then
            local inst = spr:newInstance()
            local placed = false
            if att then
                placed = pcall(function() att:add(0, inst) end)
            end
            if not placed then
                floor:addAttachedAnimSpriteInstance(inst)
                att = floor:getAttachedAnimSprite()
            end
        else
            ok = false
        end
    end
    return ok
end

function TYL_BlendVisual_Refresh(x, y, z)
    local cell = getCell()
    local sq = cell and cell:getGridSquare(x, y, z) or nil
    if sq then
        local ok, res = pcall(refresh, sq)
        if not ok and refreshErrs < 10 then
            refreshErrs = refreshErrs + 1
            print("[TYL blend] refresh error: " .. tostring(res))
        end
        return ok and res
    end
    return false
end

local tickOn = false
local function onTick()
    tick = tick + 1
    local any = false
    for k, p in pairs(pending) do
        if p.steps[1] and tick >= p.steps[1] then
            table.remove(p.steps, 1)
            TYL_BlendVisual_Refresh(p.x, p.y, p.z)
        end
        if p.steps[1] then any = true else pending[k] = nil end
    end
    if not any then
        Events.OnTick.Remove(onTick)
        tickOn = false
    end
end

local function queue(x, y, z)
    local k = x .. ":" .. y .. ":" .. z
    pending[k] = { x = x, y = y, z = z, steps = { tick + 1, tick + 10, tick + 30, tick + 60 } }
    if not tickOn then
        tickOn = true
        Events.OnTick.Add(onTick)
    end
end

local function onServerCommand(module, command, args)
    if module ~= "TYLTreeGen" or command ~= "TYL_blendVisual" or not args then return end
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
    if x and y and z then
        queue(x, y, z)
    end
end

local function onLoadGridsquare(square)
    local md = square and square:hasModData() and square:getModData() or nil
    if md and md.TYLBBLEND then
        pcall(refresh, square)
    end
end

Events.OnServerCommand.Add(onServerCommand)
Events.LoadGridsquare.Add(onLoadGridsquare)
