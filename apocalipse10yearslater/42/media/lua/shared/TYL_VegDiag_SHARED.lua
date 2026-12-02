local VEG_PREFIXES = { "e_newgrass_", "d_plants_tyl_", "f_bushes_", "d_generic_",
    "d_floorleaves_", "f_wallvines_", "blends_natural_01_", "blends_grassoverlays_" }
local SPECIAL = { "IsoDoor", "IsoWindow", "IsoThumpable", "IsoBarricade", "IsoCurtain",
    "IsoBrokenGlass", "IsoGenerator", "IsoLightSwitch" }

local function spriteName(o)
    local sprite = o:getSprite()
    return (sprite and sprite:getName()) or o:getSpriteName()
end

local function isVeg(name)
    if not name then return false end
    for i = 1, #VEG_PREFIXES do
        local p = VEG_PREFIXES[i]
        if string.sub(name, 1, #p) == p then return true end
    end
    return false
end

local function isRealSpecial(o)
    for i = 1, #SPECIAL do
        if instanceof(o, SPECIAL[i]) then return true end
    end
    return false
end

local function repairSpecialList(square)
    local ok, list = pcall(square.getSpecialObjects, square)
    if not ok or not list or list:isEmpty() then return end
    for i = list:size() - 1, 0, -1 do
        local o = list:get(i)
        if o and not isRealSpecial(o) and isVeg(spriteName(o)) then
            pcall(list.remove, list, o)
        end
    end
end

local function repairFloor(square)
    if isClient and isClient() then return end
    if not TYL_B_EnsureFloorGlobal or not square:hasModData() then return end
    local md = square:getModData()
    if md.TYLBFULL or md.TYLBFLOOR then
        pcall(TYL_B_EnsureFloorGlobal, square, square:getX(), square:getY(), square:getZ())
    end
end

local function onLoadSquare(square)
    if not square then return end
    repairSpecialList(square)
    repairFloor(square)
end

Events.LoadGridsquare.Add(onLoadSquare)
