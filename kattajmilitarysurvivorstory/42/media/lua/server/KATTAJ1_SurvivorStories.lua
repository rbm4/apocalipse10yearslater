local Stories = require("Urban/TYL_SurvivorStoryCatalog")

local loot = {
    "AssaultRifle", "556Clip", "556Clip", "556Box", "556Box", "556Box",
    "Pistol", "9mmClip", "9mmClip", "Bullets9mmBox", "Bullets9mmBox",
    "WalkieTalkie4", "Bandage",
}
if getActivatedMods():contains("RaccoonCityB42") then
    loot[#loot + 1] = "benellim4super90"
    loot[#loot + 1] = "ShotgunShellsBox"
    loot[#loot + 1] = "ShotgunShellsBox"
end

for _, color in ipairs({"Black", "Desert", "Green", "White"}) do
    local prefix = "KATTAJ1_Army_" .. color .. "_"
    Stories.register({
        id = "kattajmilitarysurvivorstory." .. color .. "SquadLastStand",
        weight = 6,
        fits = Stories.fitsHouseOrLargeBuilding,
        buildingWide = true,
        clearZombies = true,
        zombiesPerRoom = {min = 1, max = 3, outfits = {
            {outfit = prefix .. "Patriot"}, {outfit = prefix .. "Defender"}, {outfit = prefix .. "Vanguard"},
        }},
        loot = loot,
        boards = 35,
    })
end
