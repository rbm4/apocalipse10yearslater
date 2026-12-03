pcall(require, "OptionScreens/SandboxOptions")
pcall(require, "OptionScreens/ServerSettingsScreen")
local DecayPresets = require("TYL_DecayPresets")

local GROUPS = {
    { key = "TYL.indoorOvergrowth", custom = 5, fields = { "TYL.interiorBlendSpread", "TYL.bushesIndoor", "TYL.overgrowthOpeningBonusPercentage", "TYL.overgrowthOpeningRadius", "TYL.interiorSpreadDistance", "TYL.interiorSpreadChance", "TYL.interiorPatchSize", "TYL.interiorClumping" },
      levels = { { 0, false, 0, 4, 4, 40, 4, 60 }, { 1, false, 12, 4, 3, 24, 4, 60 }, { 1, false, 27, 4, 3, 24, 4, 60 }, { 2, true, 42, 6, 4, 30, 4, 60 } } },
    { key = "TYL.vegetationPreset", custom = 4, fields = { "TYL.treePercentage", "TYL.bushesPercentage", "TYL.grassPercentage", "TYL.floorleavesPercentage", "TYL.customGrassPercentage" },
      levels = DecayPresets.vegetation.levels, previous = DecayPresets.vegetation.previous },
    { key = "TYL.blendPreset", custom = 4, fields = { "TYL.blendWildness", "TYL.noiseSizePercentage" },
      levels = { { 1, 20 }, { 1, 20 }, { 2, 20 } } },
    { key = "TYL.reclamationPreset", custom = 5, fields = { "TYL.blendAbandonment" },
      levels = { { 1 }, { 2 }, { 2 }, { 3 } } },
    { key = "TYL.vinePreset", custom = 4, fields = { "TYL.vinePercentage" },
      levels = { { 35 }, { 55 }, { 75 } } },
    { key = "TYL.roadOvergrowth", custom = 5, fields = { "TYL.treePercentageOnRoad", "TYL.bushesPercentageOnRoad", "TYL.grassPercentageOnRoad", "TYL.floorleavesPercentageOnRoad", "TYL.customGrassPercentageOnRoad", "TYL.enableRoadGrowth", "TYL.roadClusterDropoffPercentage" },
      levels = DecayPresets.road.levels, previous = DecayPresets.road.previous },
    { key = "TYL.surfaceCracks", custom = 5, fields = { "TYL.roadCrackOverlayPercentage", "TYL.dirtCrackOverlayPercentage" },
      levels = DecayPresets.cracks.levels, previous = DecayPresets.cracks.previous },
    { key = "TYL.buildingDamage", custom = 5, fields = { "TYL.ruinedWindowPercentage", "TYL.ruinedDoorPercentage", "TYL.roofPercentage", "TYL.fencePercentage", "TYL.damagedObjectsPercentage" },
      levels = { { 0, 0, 0, 0, 0 }, { 15, 10, 0, 20, 0 }, { 35, 30, 5, 45, 3 }, { 60, 55, 20, 75, 12 } } },
    { key = "TYL.trashLevel", custom = 5, fields = { "TYL.trashPercentage", "TYL.trashNearObjectsPercentage", "TYL.trashOnRoadPercentage", "TYL.trashPercentageInterior" },
      levels = DecayPresets.trash.levels, previous = DecayPresets.trash.previous },
    { key = "TYL.barricadedHouses", custom = 5, fields = { "TYL.barricadePercentage", "TYL.barricadedHousePercentage", "TYL.barricadeOpeningPercentage" },
      levels = { { 60, 20, 100 }, { 30, 10, 15 }, { 60, 20, 25 }, { 80, 30, 35 } } },
    { key = "TYL.animalLevel", custom = 4, fields = { "TYL.animalsPercentage" },
      levels = { { 5 }, { 1 }, { 2 } } },
    { key = "TYL.performancePreset", custom = 4, fields = { "TYL.optimizationRadius" },
      levels = { { 40 }, { 50 }, { 50 }, [5] = { 10 }, [6] = { 20 }, [7] = { 30 }, [8] = { 0 } } },
}
local DOUBLE = { ["TYL.roadClusterDropoffPercentage"] = true }

local function isCombo(c)
    return c.isCombobox or c.Type == "ISComboBox"
end

local function isTick(c)
    return c.isTickBox or c.Type == "ISTickBox"
end

local function read(c)
    if isCombo(c) then
        return c.selected
    elseif isTick(c) then
        return c.selected[1] == true
    end
    return tonumber(c:getText())
end

local function write(c, name, v)
    if isCombo(c) then
        c.selected = v
    elseif isTick(c) then
        c.selected[1] = v == true
    elseif DOUBLE[name] then
        c:setText(string.format("%.1f", v))
    else
        c:setText(tostring(math.floor(v)))
    end
end

local function same(a, b)
    if type(b) == "boolean" then
        return (a == true) == b
    end
    return a ~= nil and math.abs(a - b) < 0.001
end

local byKey = {}
for i = 1, #GROUPS do
    byKey[GROUPS[i].key] = GROUPS[i]
end

local function fill(controls, key, lv)
    local g = controls and byKey[key]
    local L = g and g.levels[lv]
    if not L then
        return
    end
    for i = 1, #g.fields do
        local c = controls[g.fields[i]]
        if c then
            write(c, g.fields[i], L[i])
        end
    end
end

local function matches(controls, fields, values)
    for i = 1, #fields do
        local control = controls[fields[i]]
        if control and not same(read(control), values[i]) then return false end
    end
    return true
end

local function check(controls)
    if not controls then
        return
    end
    for gi = 1, #GROUPS do
        local g = GROUPS[gi]
        local combo = controls[g.key]
        local L = combo and g.levels[combo.selected]
        if L and not matches(controls, g.fields, L) then
            local previous = g.previous and g.previous[combo.selected]
            if previous and matches(controls, g.fields, previous) then
                fill(controls, g.key, combo.selected)
            else
                combo.selected = g.custom
            end
        end
    end
end

if SandboxOptionsScreen and SandboxOptionsScreen.onComboBoxSelected and not SandboxOptionsScreen.tylPresets then
    SandboxOptionsScreen.tylPresets = true
    local onCombo = SandboxOptionsScreen.onComboBoxSelected
    SandboxOptionsScreen.onComboBoxSelected = function(self, combo, optionName, ...)
        onCombo(self, combo, optionName, ...)
        pcall(fill, self.controls, optionName, combo and combo.selected)
    end
    local pre = SandboxOptionsScreen.prerender
    SandboxOptionsScreen.prerender = function(self, ...)
        pcall(check, self.controls)
        return pre(self, ...)
    end
end

local function patchPage(page)
    local cls = page and getmetatable(page)
    if type(cls) ~= "table" or cls.tylPresets or not cls.onComboBoxSelected or not cls.prerender then
        return
    end
    cls.tylPresets = true
    local onCombo = cls.onComboBoxSelected
    cls.onComboBoxSelected = function(self, combo, categoryName, optionName, ...)
        onCombo(self, combo, categoryName, optionName, ...)
        if categoryName == "Sandbox" and self.controls then
            pcall(fill, self.controls.Sandbox, optionName, combo and combo.selected)
        end
    end
    local patched = cls.onComboBoxSelected
    local function rewire(sandbox)
        for i = 1, #GROUPS do
            local c = sandbox[GROUPS[i].key]
            if c and c.onChange ~= patched then
                c.onChange = patched
            end
        end
    end
    local pre = cls.prerender
    cls.prerender = function(self, ...)
        if self.controls and self.controls.Sandbox then
            pcall(rewire, self.controls.Sandbox)
            pcall(check, self.controls.Sandbox)
        end
        return pre(self, ...)
    end
end

if ServerSettingsScreen and ServerSettingsScreen.create and not ServerSettingsScreen.tylPresets then
    ServerSettingsScreen.tylPresets = true
    local create = ServerSettingsScreen.create
    ServerSettingsScreen.create = function(self, ...)
        local r = create(self, ...)
        pcall(patchPage, self.pageEdit)
        return r
    end
end
