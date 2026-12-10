local Stories = require("Urban/TYL_SurvivorStoryCatalog")
local raccoonCity = getActivatedMods():contains("RaccoonCityB42")

local umbrellaLoot = {
    "AssaultRifle", "556Clip", "556Clip", "556Box", "556Box",
    "Shotgun", "ShotgunShellsBox", "ShotgunShellsBox", "Disinfectant", "Bandage",
}
local rpdLoot = {
    "Pistol", "9mmClip", "9mmClip", "Bullets9mmBox", "Bullets9mmBox", "Bullets9mmBox",
    "Shotgun", "ShotgunShellsBox", "ShotgunShellsBox", "HolsterSimple", "WalkieTalkie4",
}
if raccoonCity then
    umbrellaLoot[#umbrellaLoot + 1] = "SamuraiEdgeAdapter"
    umbrellaLoot[#umbrellaLoot + 1] = "AdapterClip"
    umbrellaLoot[#umbrellaLoot + 1] = "Bullets9mmBox"
    rpdLoot[#rpdLoot + 1] = "SamuraiEdge"
    rpdLoot[#rpdLoot + 1] = "SamuraiEdgeClip"
    rpdLoot[#rpdLoot + 1] = "Bullets9mmBox"
end

Stories.register({
    id = "umbrellacorpsurvivorstory.FailedContainment",
    weight = 8,
    fits = Stories.fitsHouseOrLargeBuilding,
    buildingWide = true,
    clearZombies = true,
    zombiesPerRoom = {min = 1, max = 3, outfits = {{outfit = "UmbrellaCorp_Unit"}}},
    loot = umbrellaLoot,
    boards = 40,
})

Stories.register({
    id = "umbrellacorpsurvivorstory.PoliceEvacuation",
    weight = 8,
    fits = Stories.fitsHouseOrLargeBuilding,
    buildingWide = true,
    clearZombies = true,
    zombiesPerRoom = {min = 1, max = 3, outfits = {
        {outfit = "Police"}, {outfit = "PoliceState"}, {outfit = "Ranger"}, {outfit = "Sheriff_Deputy"},
    }},
    loot = rpdLoot,
    boards = 35,
})

Stories.register({
    id = "umbrellacorpsurvivorstory.RiotSquadHoldout",
    weight = 6,
    fits = Stories.fitsHouseOrLargeBuilding,
    buildingWide = true,
    clearZombies = true,
    zombiesPerRoom = {min = 1, max = 3, outfits = {
        {outfit = "Police_SWAT"}, {outfit = "PoliceRiot", female = 0},
    }},
    loot = rpdLoot,
    boards = 50,
})
