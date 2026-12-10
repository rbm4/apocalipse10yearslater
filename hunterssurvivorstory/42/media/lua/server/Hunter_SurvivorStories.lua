local Stories = require("Urban/TYL_SurvivorStoryCatalog")
local raccoonCity = getActivatedMods():contains("RaccoonCityB42")

local wardLoot = {
    "Shotgun", "ShotgunShellsBox", "ShotgunShellsBox", "ShotgunShellsBox",
    "Pistol", "9mmClip", "9mmClip", "Bullets9mmBox", "Bullets9mmBox",
    "Bandage", "Disinfectant", "FirstAidKit",
}
local churchLoot = {
    "Shotgun", "ShotgunShellsBox", "ShotgunShellsBox",
    "Revolver_Short", "Bullets38Box", "Bullets38Box", "HandTorch", "Bandage",
}
if raccoonCity then
    wardLoot[#wardLoot + 1] = "benellim4super90"
    wardLoot[#wardLoot + 1] = "ShotgunShellsBox"
    churchLoot[#churchLoot + 1] = "SamuraiEdge"
    churchLoot[#churchLoot + 1] = "SamuraiEdgeClip"
    churchLoot[#churchLoot + 1] = "Bullets9mmBox"
end

Stories.register({
    id = "hunterssurvivorstory.QuarantinedWard",
    weight = 400,
    fits = function(signals)
        return signals.roomAreas.hospitalroom or signals.roomAreas.hospitalhallway
    end,
    buildingWide = true,
    clearZombies = true,
    zombiesPerRoom = {min = 1, max = 3, outfits = {
        {outfit = "HunterBetaOutfit"}, {outfit = "HunterGammaOutfit"}, {outfit = "HunterAlphaOutfit"},
    }},
    loot = wardLoot,
    boards = 35,
})

Stories.register({
    id = "hunterssurvivorstory.FailedSanctuary",
    weight = 400,
    fits = function(signals)
        local rooms = signals.roomAreas
        -- Prisons and schools can have a chapel in the same building.
        return rooms.church and not (rooms.prisoncells or rooms.school or rooms.classroom)
    end,
    buildingWide = true,
    clearZombies = true,
    zombiesPerRoom = {min = 1, max = 3, outfits = {
        {outfit = "HunterAlphaOutfit"}, {outfit = "HunterBetaOutfit"},
    }},
    loot = churchLoot,
    boards = 45,
})
