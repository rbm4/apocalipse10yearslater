local TYL_C = require("Core/TYL_Cache")
local Opt = require("Core/TYL_Optimization")

local TYL_GetOptimizationConfig = Opt.TYL_GetOptimizationConfig
local TYL_GetOptimizationLevel = Opt.TYL_GetOptimizationLevel
local TYL_GetSandboxValue = Opt.TYL_GetSandboxValue
local TYL_Floor = math.floor
local TYL_ToNumber = tonumber
local TYL_ToString = tostring

local M = {}

local TYL_DATA = {}

TYL_DATA.TREES_MAX_Z = 0
TYL_DATA.BUSHES_MAX_Z = 0
TYL_DATA.BUSH_MAX_Z = 29
TYL_DATA.GRASS_MAX_Z = 29
TYL_DATA.CUSTOM_GRASS_MAX_Z = 29
TYL_DATA.FLOORLEAVES_MAX_Z = 29
TYL_DATA.TRASH_MAX_Z = 29
TYL_DATA.VINES_MAX_Z = 29
TYL_DATA.VINE_CLUSTER_MAX_Z = 29
TYL_DATA.VEHICLES_MAX_Z = 0
TYL_DATA.ANIMALS_MAX_Z = 0
TYL_DATA.STORIES_MAX_Z = 0

TYL_DATA.MAX_Z = 29
TYL_DATA.MIN_Z = -4
TYL_DATA.BUILD_ID = "4a3cc84b"

TYL_DATA.dylan_JUNK_PREFIXES = { "DylansJunkstacks01_", "DylansJunkstacks02_" }

TYL_DATA.dylan_JUNK_EXTRA = { "barricades_" }

TYL_DATA.junkNoStack = {
    "trash_01_",
    "DylansJunkstacks01_",
    "DylansJunkstacks02_",
    "DylansOvergrown01_",
    "barricades_",
}

TYL_DATA.dylan_JUNK = {}

TYL_DATA.overgrown = {}
TYL_DATA.overgrownSkip = { [11] = true, [12] = true, [15] = true, [19] = true, [20] = true, [34] = true,
    [36] = true, [37] = true, [38] = true, [56] = true, [57] = true }

for TYL_oi = 0, 63 do

    if (TYL_oi <= 47 or TYL_oi >= 58) and not TYL_DATA.overgrownSkip[TYL_oi] then

        TYL_DATA.overgrown[
            #TYL_DATA.overgrown + 1
        ] = "DylansOvergrown01_" .. TYL_oi
    end
end

for TYLdp = 1, 2 do

    for TYLdi = 0, 63 do

        TYL_DATA.dylan_JUNK[#TYL_DATA.dylan_JUNK + 1] = TYL_DATA.dylan_JUNK_PREFIXES[TYLdp] .. TYLdi

    end

end

TYL_DATA.barricades = {

    { "DylansJunkstacks01_27", "DylansJunkstacks01_31", "DylansJunkstacks01_52", "DylansJunkstacks01_54" },

    { "DylansJunkstacks01_24", "DylansJunkstacks01_23", "DylansJunkstacks01_34", "DylansJunkstacks01_30" },

    { "DylansJunkstacks01_45", "DylansJunkstacks01_13", "DylansJunkstacks01_21", "DylansJunkstacks01_20" },

    { "DylansJunkstacks01_22", "DylansJunkstacks01_44", "DylansJunkstacks01_11", "DylansJunkstacks01_17" },

    { "DylansJunkstacks01_1", "DylansJunkstacks01_39", "DylansJunkstacks01_28", "DylansJunkstacks01_59" },

    { "DylansJunkstacks01_8", "DylansJunkstacks01_33", "DylansJunkstacks01_35", "DylansJunkstacks01_61" },

    { "DylansJunkstacks01_15", "DylansJunkstacks01_41", "DylansJunkstacks01_9", "DylansJunkstacks01_18" },

    { "DylansJunkstacks01_12", "DylansJunkstacks01_10", "DylansJunkstacks01_51", "DylansJunkstacks01_56" },

    { "DylansJunkstacks01_3", "DylansJunkstacks01_4", "DylansJunkstacks01_14", "DylansJunkstacks01_16" },

    { "DylansJunkstacks01_55", "DylansJunkstacks01_57", "DylansJunkstacks01_60", "DylansJunkstacks01_62" },

    { "DylansJunkstacks02_0", "DylansJunkstacks02_1", "DylansJunkstacks02_2", "DylansJunkstacks02_3" },

    { "DylansJunkstacks02_12", "DylansJunkstacks02_13", "DylansJunkstacks02_14", "DylansJunkstacks02_15" },

    { "DylansJunkstacks02_32", "DylansJunkstacks02_33", "DylansJunkstacks02_34", "DylansJunkstacks02_35" },

    { "DylansJunkstacks02_36", "DylansJunkstacks02_37", "DylansJunkstacks02_38", "DylansJunkstacks02_39" },

    { "DylansJunkstacks02_40", "DylansJunkstacks02_41", "DylansJunkstacks02_42", "DylansJunkstacks02_43" },

    { "DylansJunkstacks02_44", "DylansJunkstacks02_45", "DylansJunkstacks02_46", "DylansJunkstacks02_47" },

    { "DylansJunkstacks01_25", "DylansJunkstacks01_43", "DylansJunkstacks01_2", "DylansJunkstacks01_26" },

    { "DylansJunkstacks01_42", "DylansJunkstacks01_32", "DylansJunkstacks01_36", "DylansJunkstacks01_19" },

    { "DylansJunkstacks01_6", "DylansJunkstacks01_0", "DylansJunkstacks01_7", "DylansJunkstacks01_5" },

    { "DylansJunkstacks01_63", "DylansJunkstacks01_47", "DylansJunkstacks01_48", "DylansJunkstacks01_58" },

    { "DylansJunkstacks01_29", "DylansJunkstacks01_37", "DylansJunkstacks01_38", "DylansJunkstacks01_40" },

    { "DylansJunkstacks01_46", "DylansJunkstacks01_49", "DylansJunkstacks01_50", "DylansJunkstacks01_53" },

    { "DylansJunkstacks02_4", "DylansJunkstacks02_5", "DylansJunkstacks02_6", "DylansJunkstacks02_7" },

    { "DylansJunkstacks02_8", "DylansJunkstacks02_9", "DylansJunkstacks02_10", "DylansJunkstacks02_11" },

    { "DylansJunkstacks02_16", "DylansJunkstacks02_17", "DylansJunkstacks02_18", "DylansJunkstacks02_19" },

    { "DylansJunkstacks02_20", "DylansJunkstacks02_21", "DylansJunkstacks02_22", "DylansJunkstacks02_23" },

    { "DylansJunkstacks02_48", "DylansJunkstacks02_49", "DylansJunkstacks02_50", "DylansJunkstacks02_51" },

    { "DylansJunkstacks02_52", "DylansJunkstacks02_53", "DylansJunkstacks02_54", "DylansJunkstacks02_55" },

    { "DylansJunkstacks02_56", "DylansJunkstacks02_57", "DylansJunkstacks02_58", "DylansJunkstacks02_59" },

    { "DylansJunkstacks02_60", "DylansJunkstacks02_61", "DylansJunkstacks02_62", "DylansJunkstacks02_63" },

}

TYL_DATA.VERTICAL_RADIUS = 2

TYL_DATA.road = {
    "blends_street_01_0",
    "blends_street_01_5",
    "blends_street_01_16",
    "blends_street_01_21",
    "blends_street_01_32",
    "blends_street_01_37",
    "blends_street_01_38",
    "blends_street_01_39",
    "blends_street_01_48",
    "blends_street_01_53",
    "blends_street_01_54",
    "blends_street_01_55",
    "blends_street_01_64",
    "blends_street_01_69",
    "blends_street_01_70",
    "blends_street_01_71",
    "blends_street_01_80",
    "blends_street_01_85",
    "blends_street_01_86",
    "blends_street_01_87",
    "blends_street_01_96",
    "blends_street_01_101",
    "blends_street_01_102",
    "blends_street_01_103",
    "floors_exterior_tilesandstone_01_3",
    "floors_exterior_tilesandstone_01_4",
    "floors_exterior_tilesandstone_01_5",
    "floors_exterior_tilesandstone_01_6",
}

TYL_DATA.natural = {
    "blends_natural_01_16",
    "blends_natural_01_21",
    "blends_natural_01_22",
    "blends_natural_01_23",
    "blends_natural_01_32",
    "blends_natural_01_37",
    "blends_natural_01_38",
    "blends_natural_01_39",
    "blends_natural_01_48",
    "blends_natural_01_49",
    "blends_natural_01_53",
    "blends_natural_01_54",
    "blends_natural_01_55",
}

TYL_DATA.blend_prefix = "street_curbs_01_blend_"

TYL_DATA.blend_base_prefixes = {
    "blends_street_01",
    "floors_exterior_street_01",
    "floors_exterior_tilesandstone_01",
}

TYL_DATA.blend_materials = {
    dirtgrass = {
        name = "dirtgrass",
        coverKind = "grass",
        full = {
            "blends_natural_01_80",
            "blends_natural_01_85",
            "blends_natural_01_86",
            "blends_natural_01_87",
        },
    },
    dark_grass = {
        name = "dark_grass",
        full = {
            "blends_natural_01_16",
            "blends_natural_01_21",
            "blends_natural_01_22",
            "blends_natural_01_23",
        },
    },
    medium_grass = {
        name = "medium_grass",
        full = {
            "blends_natural_01_32",
            "blends_natural_01_37",
            "blends_natural_01_38",
            "blends_natural_01_39",
        },
    },
    light_grass = {
        name = "light_grass",
        full = {
            "blends_natural_01_53",
            "blends_natural_01_48",
            "blends_natural_01_54",
            "blends_natural_01_55",
        },
    },
    sand = {
        name = "sand",
        full = {
            "blends_natural_01_0",
        },
    },
    gravel = {
        name = "gravel",
        full = {
            "blends_street_01_55",
        },
    },
    dirt = {
        name = "dirt",
        full = {
            "blends_natural_01_69",
            "blends_natural_01_71",
            "blends_natural_01_101",
            "blends_natural_01_102",
            "blends_natural_01_103",
        },
    },
    street = {
        name = "street",
        full = {},
    },
}

TYL_DATA.blend_base_prefix_kinds = {
    { prefix = "blends_street_01", kind = "road" },
    { prefix = "floors_exterior_street_01", kind = "concrete" },
    { prefix = "floors_exterior_tilesandstone_01", kind = "concrete" },
}
TYL_DATA.blend_transition_rules = {
    grass = { all = true, road = true, concrete = true, dirt = true, sand = true, natural = true, other = true },
    dirt = { road = true, concrete = true, grass = true, sand = true, natural = true, other = true },
    sand = { road = true, concrete = true, grass = true, dirt = true, natural = true, other = true },
}

TYL_DATA.blend_grass_families = {
    { name = "dark_grass", weight = 40 },
    { name = "medium_grass", weight = 25 },
    { name = "light_grass", weight = 15 },
    { name = "dirtgrass", weight = 8 },
    { name = "dirt", weight = 12 },
}

TYL_DATA.blend_blocks = {
    atlas = "blends_natural_01",
    order = { "dark_grass", "medium_grass", "light_grass", "sand", "dirt", "dirtgrass" },
    layers = {
        { e = "n", x1 = "w", x2 = "e", eo = 8,  vo = 12, c1 = "n", c2 = "w", co = 1 },
        { e = "w", x1 = "n", x2 = "s", eo = 9,  vo = 13, c1 = "n", c2 = "e", co = 4 },
        { e = "e", x1 = "n", x2 = "s", eo = 10, vo = 14, c1 = "s", c2 = "w", co = 3 },
        { e = "s", x1 = "w", x2 = "e", eo = 11, vo = 15, c1 = "s", c2 = "e", co = 2 },
    },
    defs = {
        dark_grass   = { base = 16, full = { 16, 21, 22, 23 }, excludes = {}, variants = true },
        medium_grass = { base = 32, full = { 32, 37, 38, 39 }, excludes = { "dark_grass" }, variants = true },
        light_grass  = { base = 48, full = { 48, 53, 54, 55 }, excludes = { "dark_grass", "medium_grass" }, variants = true },
        sand         = { base = 0, full = { 0, 5, 6, 7 }, excludes = { "light_grass", "medium_grass", "dark_grass" }, variants = true },
        dirt         = { base = 64, full = { 64, 69, 70, 71 }, excludes = { "light_grass", "medium_grass", "dark_grass", "sand", "dirtgrass" },
                         variants = false, layers = "dirt" },
        dirtgrass    = { base = 80, full = { 80, 85, 86, 87 }, excludes = { "light_grass", "medium_grass", "dark_grass", "sand" },
                         variants = false, layers = "dirt" },
    },
    layers_dirt = {
        { e = "e", x1 = "n", x2 = "s", eo = 10, vo = 10, c1 = "n", c2 = "w", co = 1 },
        { e = "s", x1 = "w", x2 = "e", eo = 11, vo = 11, c1 = "s", c2 = "e", co = 2 },
        { e = "w", x1 = "n", x2 = "s", eo = 9,  vo = 9,  c1 = "s", c2 = "w", co = 3 },
        { e = "n", x1 = "w", x2 = "e", eo = 8,  vo = 8,  c1 = "n", c2 = "e", co = 4 },
    },
}

TYL_DATA.blend_roles = {
    [0] = { role = "t3.missing_se", nw = 0.320, ne = 0.310, se = 0.113, sw = 0.257, en = 0.631, ee = 0.423, es = 0.369, ew = 0.577 },
    [1] = { role = "edge.n", nw = 0.687, ne = 0.306, se = 0.000, sw = 0.007, en = 0.993, ee = 0.306, es = 0.007, ew = 0.694 },
    [2] = { role = "edge.s", nw = 0.000, ne = 0.004, se = 0.674, sw = 0.322, en = 0.004, ee = 0.678, es = 0.996, ew = 0.322 },
    [3] = { role = "t3.missing_nw", nw = 0.114, ne = 0.245, se = 0.315, sw = 0.325, en = 0.359, ee = 0.561, es = 0.641, ew = 0.439 },
    [4] = { role = "t3.missing_nw", nw = 0.119, ne = 0.307, se = 0.312, sw = 0.261, en = 0.427, ee = 0.620, es = 0.573, ew = 0.380 },
    [5] = { role = "edge.e", nw = 0.000, ne = 0.310, se = 0.681, sw = 0.009, en = 0.310, ee = 0.991, es = 0.690, ew = 0.009 },
    [6] = { role = "edge.w", nw = 0.689, ne = 0.003, se = 0.000, sw = 0.309, en = 0.691, ee = 0.003, es = 0.309, ew = 0.997 },
    [7] = { role = "t3.missing_se", nw = 0.322, ne = 0.244, se = 0.106, sw = 0.327, en = 0.566, ee = 0.351, es = 0.434, ew = 0.649 },
    [8] = { role = "t3.missing_se", nw = 0.372, ne = 0.348, se = 0.041, sw = 0.239, en = 0.719, ee = 0.389, es = 0.281, ew = 0.611 },
    [9] = { role = "edge.n", nw = 0.779, ne = 0.221, se = 0.000, sw = 0.000, en = 1.000, ee = 0.221, es = 0.000, ew = 0.779 },
    [10] = { role = "edge.s", nw = 0.000, ne = 0.020, se = 0.651, sw = 0.329, en = 0.020, ee = 0.671, es = 0.980, ew = 0.329 },
    [11] = { role = "t3.missing_nw", nw = 0.134, ne = 0.266, se = 0.295, sw = 0.305, en = 0.400, ee = 0.561, es = 0.600, ew = 0.439 },
    [12] = { role = "t3.missing_nw", nw = 0.139, ne = 0.288, se = 0.293, sw = 0.279, en = 0.428, ee = 0.582, es = 0.572, ew = 0.418 },
    [13] = { role = "edge.e", nw = 0.000, ne = 0.317, se = 0.653, sw = 0.030, en = 0.317, ee = 0.970, es = 0.683, ew = 0.030 },
    [14] = { role = "edge.w", nw = 0.780, ne = 0.000, se = 0.000, sw = 0.220, en = 0.780, ee = 0.000, es = 0.220, ew = 1.000 },
    [15] = { role = "t3.missing_se", nw = 0.374, ne = 0.227, se = 0.037, sw = 0.362, en = 0.601, ee = 0.264, es = 0.399, ew = 0.736 },
    [16] = { role = "t3.missing_sw", nw = 0.323, ne = 0.312, se = 0.261, sw = 0.104, en = 0.635, ee = 0.573, es = 0.365, ew = 0.427 },
    [17] = { role = "edge.n", nw = 0.290, ne = 0.710, se = 0.001, sw = 0.000, en = 0.999, ee = 0.710, es = 0.001, ew = 0.290 },
    [18] = { role = "t3.missing_ne", nw = 0.329, ne = 0.083, se = 0.254, sw = 0.334, en = 0.411, ee = 0.337, es = 0.589, ew = 0.663 },
    [19] = { role = "edge.w", nw = 0.259, ne = 0.000, se = 0.000, sw = 0.741, en = 0.259, ee = 0.000, es = 0.741, ew = 1.000 },
    [20] = { role = "edge.s", nw = 0.000, ne = 0.000, se = 0.262, sw = 0.738, en = 0.000, ee = 0.262, es = 1.000, ew = 0.738 },
    [21] = { role = "t3.missing_ne", nw = 0.257, ne = 0.085, se = 0.324, sw = 0.334, en = 0.342, ee = 0.409, es = 0.658, ew = 0.591 },
    [22] = { role = "edge.e", nw = 0.003, ne = 0.715, se = 0.282, sw = 0.000, en = 0.718, ee = 0.997, es = 0.282, ew = 0.003 },
    [23] = { role = "t3.missing_sw", nw = 0.267, ne = 0.311, se = 0.316, sw = 0.106, en = 0.578, ee = 0.627, es = 0.422, ew = 0.373 },
    [24] = { role = "t3.missing_sw", nw = 0.377, ne = 0.383, se = 0.207, sw = 0.034, en = 0.760, ee = 0.589, es = 0.240, ew = 0.411 },
    [25] = { role = "edge.n", nw = 0.135, ne = 0.865, se = 0.000, sw = 0.000, en = 1.000, ee = 0.865, es = 0.000, ew = 0.135 },
    [26] = { role = "t3.missing_ne", nw = 0.372, ne = 0.023, se = 0.200, sw = 0.405, en = 0.395, ee = 0.222, es = 0.605, ew = 0.778 },
    [27] = { role = "speck.sw", nw = 0.092, ne = 0.000, se = 0.000, sw = 0.908, en = 0.092, ee = 0.000, es = 0.908, ew = 1.000 },
    [28] = { role = "edge.s", nw = 0.008, ne = 0.000, se = 0.295, sw = 0.697, en = 0.008, ee = 0.295, es = 0.992, ew = 0.705 },
    [29] = { role = "t3.missing_ne", nw = 0.267, ne = 0.109, se = 0.307, sw = 0.317, en = 0.375, ee = 0.416, es = 0.625, ew = 0.584 },
    [30] = { role = "edge.e", nw = 0.023, ne = 0.671, se = 0.305, sw = 0.000, en = 0.695, ee = 0.977, es = 0.305, ew = 0.023 },
    [31] = { role = "t3.missing_sw", nw = 0.273, ne = 0.298, se = 0.303, sw = 0.126, en = 0.571, ee = 0.601, es = 0.429, ew = 0.399 },
    [32] = { role = "corner.nw", nw = 0.508, ne = 0.242, se = 0.000, sw = 0.250, en = 0.750, ee = 0.242, es = 0.250, ew = 0.758 },
    [33] = { role = "t3.missing_nw", nw = 0.029, ne = 0.295, se = 0.367, sw = 0.309, en = 0.324, ee = 0.662, es = 0.676, ew = 0.338 },
    [34] = { role = "edge.e", nw = 0.000, ne = 0.480, se = 0.520, sw = 0.000, en = 0.480, ee = 1.000, es = 0.520, ew = 0.000 },
    [35] = { role = "edge.s", nw = 0.000, ne = 0.000, se = 0.543, sw = 0.457, en = 0.000, ee = 0.543, es = 1.000, ew = 0.457 },
    [36] = { role = "t3.missing_sw", nw = 0.295, ne = 0.439, se = 0.259, sw = 0.007, en = 0.734, ee = 0.698, es = 0.266, ew = 0.302 },
    [37] = { role = "corner.ne", nw = 0.265, ne = 0.477, se = 0.257, sw = 0.000, en = 0.742, ee = 0.734, es = 0.258, ew = 0.266 },
    [38] = { role = "t3.missing_sw", nw = 0.308, ne = 0.439, se = 0.244, sw = 0.009, en = 0.747, ee = 0.683, es = 0.253, ew = 0.317 },
    [39] = { role = "t3.missing_se", nw = 0.417, ne = 0.364, se = 0.019, sw = 0.200, en = 0.781, ee = 0.383, es = 0.219, ew = 0.617 },
    [40] = { role = "corner.sw", nw = 0.281, ne = 0.001, se = 0.228, sw = 0.490, en = 0.282, ee = 0.230, es = 0.718, ew = 0.770 },
    [41] = { role = "corner.nw", nw = 0.526, ne = 0.269, se = 0.000, sw = 0.205, en = 0.795, ee = 0.269, es = 0.205, ew = 0.731 },
    [42] = { role = "corner.sw", nw = 0.202, ne = 0.000, se = 0.219, sw = 0.580, en = 0.202, ee = 0.219, es = 0.798, ew = 0.781 },
    [43] = { role = "speck.se", nw = 0.000, ne = 0.000, se = 1.000, sw = 0.000, en = 0.000, ee = 1.000, es = 1.000, ew = 0.000 },
    [44] = { role = "t3.missing_nw", nw = 0.145, ne = 0.207, se = 0.319, sw = 0.329, en = 0.353, ee = 0.526, es = 0.647, ew = 0.474 },
    [45] = { role = "corner.sw", nw = 0.198, ne = 0.000, se = 0.192, sw = 0.610, en = 0.198, ee = 0.192, es = 0.802, ew = 0.808 },
    [46] = { role = "corner.sw", nw = 0.238, ne = 0.000, se = 0.238, sw = 0.524, en = 0.238, ee = 0.238, es = 0.762, ew = 0.762 },
    [47] = { role = "corner.sw", nw = 0.274, ne = 0.001, se = 0.245, sw = 0.479, en = 0.276, ee = 0.247, es = 0.724, ew = 0.753 },
    [48] = { role = "corner.sw", nw = 0.201, ne = 0.000, se = 0.221, sw = 0.578, en = 0.201, ee = 0.221, es = 0.799, ew = 0.779 },
    [49] = { role = "corner.ne", nw = 0.231, ne = 0.533, se = 0.237, sw = 0.000, en = 0.763, ee = 0.769, es = 0.237, ew = 0.231 },
    [50] = { role = "corner.sw", nw = 0.277, ne = 0.001, se = 0.237, sw = 0.484, en = 0.279, ee = 0.239, es = 0.721, ew = 0.761 },
    [51] = { role = "t3.missing_se", nw = 0.408, ne = 0.186, se = 0.022, sw = 0.383, en = 0.595, ee = 0.208, es = 0.405, ew = 0.792 },
    [52] = { role = "t3.missing_sw", nw = 0.307, ne = 0.439, se = 0.245, sw = 0.009, en = 0.746, ee = 0.684, es = 0.254, ew = 0.316 },
    [53] = { role = "corner.nw", nw = 0.518, ne = 0.194, se = 0.001, sw = 0.287, en = 0.712, ee = 0.194, es = 0.288, ew = 0.806 },
    [54] = { role = "edge.e", nw = 0.000, ne = 0.427, se = 0.573, sw = 0.000, en = 0.427, ee = 1.000, es = 0.573, ew = 0.000 },
    [55] = { role = "corner.ne", nw = 0.238, ne = 0.516, se = 0.246, sw = 0.000, en = 0.754, ee = 0.762, es = 0.246, ew = 0.238 },
    [56] = { role = "corner.ne", nw = 0.171, ne = 0.319, se = 0.272, sw = 0.238, en = 0.491, ee = 0.591, es = 0.509, ew = 0.409 },
    [57] = { role = "corner.sw", nw = 0.257, ne = 0.000, se = 0.271, sw = 0.471, en = 0.257, ee = 0.272, es = 0.743, ew = 0.728 },
    [58] = { role = "corner.nw", nw = 0.471, ne = 0.267, se = 0.000, sw = 0.261, en = 0.738, ee = 0.268, es = 0.262, ew = 0.732 },
    [59] = { role = "cross", nw = 0.256, ne = 0.233, se = 0.251, sw = 0.260, en = 0.489, ee = 0.485, es = 0.511, ew = 0.515 },
    [60] = { role = "cross", nw = 0.256, ne = 0.248, se = 0.252, sw = 0.245, en = 0.503, ee = 0.499, es = 0.497, ew = 0.501 },
    [61] = { role = "speck.se", nw = 0.000, ne = 0.000, se = 1.000, sw = 0.000, en = 0.000, ee = 1.000, es = 1.000, ew = 0.000 },
    [62] = { role = "edge.s", nw = 0.040, ne = 0.011, se = 0.350, sw = 0.599, en = 0.052, ee = 0.361, es = 0.948, ew = 0.639 },
    [63] = { role = "corner.sw", nw = 0.327, ne = 0.185, se = 0.155, sw = 0.333, en = 0.512, ee = 0.340, es = 0.488, ew = 0.660 },
    [64] = { role = "corner.sw", nw = 0.198, ne = 0.000, se = 0.192, sw = 0.610, en = 0.198, ee = 0.192, es = 0.802, ew = 0.808 },
    [65] = { role = "edge.w", nw = 0.454, ne = 0.021, se = 0.132, sw = 0.392, en = 0.476, ee = 0.154, es = 0.524, ew = 0.846 },
    [66] = { role = "edge.w", nw = 0.142, ne = 0.000, se = 0.000, sw = 0.858, en = 0.142, ee = 0.000, es = 0.858, ew = 1.000 },
    [67] = { role = "edge.e", nw = 0.045, ne = 0.571, se = 0.369, sw = 0.015, en = 0.616, ee = 0.940, es = 0.384, ew = 0.060 },
    [68] = { role = "corner.nw", nw = 0.323, ne = 0.313, se = 0.175, sw = 0.189, en = 0.636, ee = 0.488, es = 0.364, ew = 0.512 },
    [69] = { role = "cross", nw = 0.286, ne = 0.207, se = 0.217, sw = 0.290, en = 0.492, ee = 0.424, es = 0.508, ew = 0.576 },
    [70] = { role = "t3.missing_ne", nw = 0.363, ne = 0.018, se = 0.216, sw = 0.403, en = 0.381, ee = 0.234, es = 0.619, ew = 0.766 },
    [71] = { role = "t3.missing_ne", nw = 0.356, ne = 0.018, se = 0.237, sw = 0.389, en = 0.374, ee = 0.254, es = 0.626, ew = 0.746 },
    [72] = { role = "corner.ne", nw = 0.241, ne = 0.556, se = 0.203, sw = 0.000, en = 0.797, ee = 0.759, es = 0.203, ew = 0.241 },
    [73] = { role = "edge.n", nw = 0.470, ne = 0.355, se = 0.137, sw = 0.037, en = 0.826, ee = 0.492, es = 0.174, ew = 0.508 },
    [74] = { role = "edge.n", nw = 0.204, ne = 0.796, se = 0.000, sw = 0.000, en = 1.000, ee = 0.796, es = 0.000, ew = 0.204 },
    [75] = { role = "cross", nw = 0.281, ne = 0.272, se = 0.222, sw = 0.225, en = 0.553, ee = 0.494, es = 0.447, ew = 0.506 },
    [76] = { role = "t3.missing_sw", nw = 0.369, ne = 0.375, se = 0.224, sw = 0.033, en = 0.743, ee = 0.598, es = 0.257, ew = 0.402 },
    [77] = { role = "t3.missing_sw", nw = 0.359, ne = 0.365, se = 0.244, sw = 0.032, en = 0.723, ee = 0.609, es = 0.277, ew = 0.391 },
    [78] = { role = "corner.nw", nw = 0.475, ne = 0.255, se = 0.000, sw = 0.270, en = 0.730, ee = 0.255, es = 0.270, ew = 0.745 },
    [79] = { role = "speck.se", nw = 0.000, ne = 0.000, se = 1.000, sw = 0.000, en = 0.000, ee = 1.000, es = 1.000, ew = 0.000 },
    [80] = { role = "edge.s", disabled = true, nw = 0.007, ne = 0.084, se = 0.334, sw = 0.576, en = 0.090, ee = 0.418, es = 0.910, ew = 0.582 },
    [81] = { role = "edge.s", nw = 0.007, ne = 0.000, se = 0.326, sw = 0.667, en = 0.007, ee = 0.326, es = 0.993, ew = 0.674 },
    [82] = { role = "edge.s", nw = 0.012, ne = 0.000, se = 0.259, sw = 0.730, en = 0.012, ee = 0.259, es = 0.988, ew = 0.741 },
    [83] = { role = "edge.s", nw = 0.010, ne = 0.000, se = 0.257, sw = 0.733, en = 0.010, ee = 0.257, es = 0.990, ew = 0.743 },
    [84] = { role = "edge.e", nw = 0.023, ne = 0.640, se = 0.337, sw = 0.000, en = 0.663, ee = 0.977, es = 0.337, ew = 0.023 },
    [85] = { role = "edge.e", nw = 0.023, ne = 0.700, se = 0.277, sw = 0.000, en = 0.723, ee = 0.977, es = 0.277, ew = 0.023 },
    [86] = { role = "edge.e", nw = 0.024, ne = 0.691, se = 0.285, sw = 0.000, en = 0.715, ee = 0.976, es = 0.285, ew = 0.024 },
    [87] = { role = "edge.e", nw = 0.021, ne = 0.547, se = 0.349, sw = 0.084, en = 0.568, ee = 0.896, es = 0.432, ew = 0.104 },
}

TYL_DATA.roof_top = {
    "roofs_01_22",
    "roofs_01_23",
    "roofs_02_22",
    "roofs_02_23",
    "roofs_01_90",
    "roofs_01_91",
    "roofs_01_92",
    "roofs_01_93",
    "roofs_02_90",
    "roofs_02_91",
    "roofs_02_92",
    "roofs_02_93",
    "roofs_05_22",
    "roofs_05_23",
    "roofs_06_22",
    "roofs_06_23",
    "roofs_04_55",
    "floors_exterior_street_01_16",
    "floors_exterior_street_01_17",
    "floors_exterior_street_01_0",
    "floors_exterior_street_01_14",
    "floors_exterior_tilesandstone_01_4",
    "floors_interior_tilesandwood_01_16",
}
TYL_DATA.roof_destroy =
    { "roofs_burnt_01_22", "roofs_03_22", "roofs_03_23", "roofs_04_22", "roofs_04_23", "carpentry_02_58" }

TYL_DATA.trees = {
    "e_carolinasilverbell_1_0",
    "e_easternredbud_1_0",
    "e_americanlinden_1_0",
    "e_americanholly_1_1",
    "e_canadianhemlock_1_1",
    "e_riverbirch_1_0",
    "e_virginiapine_1_0",
    "e_redmaple_1_0",
    "e_cockspurhawthorn_1_0",
    "e_dogwood_1_0",
    "e_yellowwood_1_0",
}

TYL_DATA.treesJumboXL = {
    "e_carolinasilverbellJUMBOXL_1_3",
    "e_easternredbudJUMBOXL_1_3",
    "e_americanlindenJUMBOXL_1_2",
    "e_americanhollyJUMBOXL_1_0",
    "e_canadianhemlockJUMBOXL_1_0",
    "e_riverbirchJUMBOXL_1_2",
    "e_virginiapineJUMBOXL_1_0",
    "e_redmapleJUMBOXL_1_2",
    "e_cockspurhawthornJUMBOXL_1_2",
    "e_dogwoodJUMBOXL_1_3",
    "e_yellowwoodJUMBOXL_1_2",
}

TYL_DATA.treesJumboXXL = {
    "e_carolinasilverbellJUMBOXXL_1_3",
    "e_easternredbudJUMBOXXL_1_3",
    "e_americanlindenJUMBOXXL_1_2",
    "e_americanhollyJUMBOXXL_1_0",
    "e_canadianhemlockJUMBOXXL_1_0",
    "e_riverbirchJUMBOXXL_1_3",
    "e_virginiapineJUMBOXXL_1_0",
    "e_redmapleJUMBOXXL_1_2",
    "e_cockspurhawthornJUMBOXXL_1_3",
    "e_dogwoodJUMBOXXL_1_2",
    "e_yellowwoodJUMBOXXL_1_2",
}

TYL_DATA.vehicleList = {}
TYL_DATA.vehicleDirList = {
    "N",
    "E",
    "S",
    "W",
    "NW",
    "NE",
    "SW",
    "SE",
}
TYL_DATA.vehiculeSide = { "Front", "Rear", "Left", "Right" }
TYL_DATA.grass = {
    "e_newgrass_1_34",
    "e_newgrass_1_33",
    "e_newgrass_1_24",
    "e_newgrass_1_27",
    "e_newgrass_1_28",
    "e_newgrass_1_29",
    "e_newgrass_1_53",
    "e_newgrass_1_52",
    "e_newgrass_1_51",
    "e_newgrass_1_48",
    "e_newgrass_1_73",
    "e_newgrass_1_74",
    "e_newgrass_1_75",
}

TYL_DATA.floorleaves = {
    "d_floorleaves_1_10",
    "d_floorleaves_1_5",
    "d_floorleaves_1_8",
    "d_floorleaves_1_7",
    "d_floorleaves_1_2",
    "d_floorleaves_1_9",
    "d_floorleaves_1_2",
    "d_floorleaves_1_4",
    "d_floorleaves_1_11",
    "d_floorleaves_1_6",
}

TYL_DATA.custom_grass = {
    "d_plants_tyl_1_5",
    "d_plants_tyl_1_6",
    "d_plants_tyl_1_7",
    "d_plants_tyl_1_8",
    "d_plants_tyl_1_9",
    "d_plants_tyl_1_10",
    "d_plants_tyl_1_11",
    "d_plants_tyl_1_12",
    "d_plants_tyl_1_13",
    "d_plants_tyl_1_14",
    "d_plants_tyl_1_15",
    "d_plants_tyl_1_16",
    "d_plants_tyl_1_17",
    "d_plants_tyl_1_18",
    "d_plants_tyl_1_19",
    "d_plants_tyl_1_20",
    "d_plants_tyl_1_21",
    "d_plants_tyl_1_22",
    "d_plants_tyl_1_23",
    "d_plants_tyl_1_24",
    "d_plants_tyl_1_25",
    "d_plants_tyl_1_26",
    "d_plants_tyl_1_27",
    "d_plants_tyl_1_28",
    "d_plants_tyl_1_29",
    "d_plants_tyl_1_30",
    "d_plants_tyl_1_31",
    "d_plants_tyl_1_32",
    "d_plants_tyl_1_33",
    "d_plants_tyl_1_34",
    "d_plants_tyl_1_35",
    "d_plants_tyl_1_36",
    "d_plants_tyl_1_37",
    "d_plants_tyl_1_38",
    "d_plants_tyl_1_39",
    "d_plants_tyl_1_40",
    "d_plants_tyl_1_41",
    "d_plants_tyl_1_42",
    "d_plants_tyl_1_43",
    "d_plants_tyl_1_44",
    "d_plants_tyl_1_45",
    "d_plants_tyl_1_46",
    "d_plants_tyl_1_47",
    "d_plants_tyl_1_48",
    "d_plants_tyl_2_0",
    "d_plants_tyl_2_1",
    "d_plants_tyl_2_2",
    "d_plants_tyl_2_3",
    "d_plants_tyl_2_4",
    "d_plants_tyl_2_5",
    "d_plants_tyl_2_6",
    "d_plants_tyl_2_7",
    "d_plants_tyl_2_8",
    "d_plants_tyl_2_9",
    "d_plants_tyl_2_10",
    "d_plants_tyl_2_11",
    "d_plants_tyl_2_12",
    "d_plants_tyl_2_13",
    "d_plants_tyl_2_14",
    "d_plants_tyl_2_15",
    "d_plants_tyl_2_16",
    "d_plants_tyl_2_17",
    "d_plants_tyl_2_18",
    "d_plants_tyl_2_19",
    "d_plants_tyl_2_20",
    "d_plants_tyl_2_21",
    "d_plants_tyl_2_22",
    "d_plants_tyl_2_23",
    "d_plants_tyl_2_24",
    "d_plants_tyl_2_25",
    "d_plants_tyl_2_26",
    "d_plants_tyl_2_27",
    "d_plants_tyl_2_28",
    "d_plants_tyl_2_29",
    "d_plants_tyl_2_30",
    "d_plants_tyl_2_31",
    "d_plants_tyl_2_32",
    "d_plants_tyl_2_33",
    "d_plants_tyl_2_34",
    "d_plants_tyl_2_35",
    "d_plants_tyl_2_36",
    "d_plants_tyl_2_37",
    "d_plants_tyl_2_38",
    "d_plants_tyl_2_39",
    "d_plants_tyl_2_40",
    "d_plants_tyl_2_41",
    "d_plants_tyl_2_42",
    "d_plants_tyl_2_43",
    "d_plants_tyl_2_44",
    "d_plants_tyl_2_45",
    "d_plants_tyl_2_46",
    "d_plants_tyl_2_47",
    "d_plants_tyl_2_48",
}

TYL_DATA.bushes = {
    "f_bushes_1_0",
    "f_bushes_1_1",
    "f_bushes_1_2",
    "f_bushes_1_3",
    "f_bushes_1_4",
    "f_bushes_1_5",
    "f_bushes_1_6",
    "f_bushes_1_7",
    "f_bushes_1_16",
    "f_bushes_1_17",
    "f_bushes_1_18",
    "f_bushes_1_19",
    "f_bushes_1_20",
    "f_bushes_1_21",
    "f_bushes_1_22",
    "f_bushes_1_23",
}

TYL_DATA.customName = {}
TYL_DATA.customName["d_floorleaves_1_0"] = "Leaves"
TYL_DATA.customName["d_floorleaves_1_1"] = "Leaves"
TYL_DATA.customName["d_floorleaves_1_2"] = "Leaves"
TYL_DATA.customName["d_floorleaves_1_3"] = "Leaves"
TYL_DATA.customName["d_floorleaves_1_4"] = "Leaves"
TYL_DATA.customName["d_floorleaves_1_5"] = "Leaves"
TYL_DATA.customName["d_floorleaves_1_6"] = "Leaves"
TYL_DATA.customName["d_floorleaves_1_7"] = "Leaves"
TYL_DATA.customName["d_floorleaves_1_8"] = "Leaves"
TYL_DATA.customName["d_floorleaves_1_9"] = "Leaves"
TYL_DATA.customName["d_floorleaves_1_10"] = "Leaves"
TYL_DATA.customName["d_floorleaves_1_11"] = "Leaves"
TYL_DATA.customName["d_generic_1_8"] = "Twigs"
TYL_DATA.customName["d_generic_1_9"] = "Small Stump"
TYL_DATA.customName["d_generic_1_10"] = "Small Stump"
TYL_DATA.customName["d_generic_1_11"] = "Twigs"
TYL_DATA.customName["d_generic_1_12"] = "TreeBranch2"
TYL_DATA.customName["d_generic_1_13"] = "StoneTwigs"
TYL_DATA.customName["d_generic_1_14"] = "Twigs"
TYL_DATA.customName["d_generic_1_15"] = "Twigs"
TYL_DATA.customName["d_generic_1_22"] = "LargeStone"
TYL_DATA.customName["d_generic_1_23"] = "FlatStone"
TYL_DATA.customName["d_generic_1_24"] = "4Stones"
TYL_DATA.customName["d_generic_1_25"] = "4Stones"
TYL_DATA.customName["d_generic_1_28"] = "Small Stump"
TYL_DATA.customName["d_generic_1_31"] = "Log"
TYL_DATA.customName["d_generic_1_40"] = "4Stones"
TYL_DATA.customName["d_generic_1_41"] = "Stone2"
TYL_DATA.customName["d_generic_1_42"] = "Stone2"
TYL_DATA.customName["d_generic_1_43"] = "4Stones"
TYL_DATA.customName["d_generic_1_44"] = "Twigs"
TYL_DATA.customName["d_generic_1_45"] = "Twigs"
TYL_DATA.customName["e_newgrass_1_0"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_1"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_2"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_3"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_4"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_5"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_24"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_25"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_26"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_27"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_28"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_29"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_48"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_49"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_50"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_51"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_52"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_53"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_72"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_73"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_74"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_75"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_76"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_77"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_96"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_97"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_98"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_99"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_100"] = "Hedge"
TYL_DATA.customName["e_newgrass_1_101"] = "Hedge"
TYL_DATA.customName["f_bushes_1_8"] = "Hedge"
TYL_DATA.customName["f_bushes_1_9"] = "Hedge"
TYL_DATA.customName["f_bushes_1_10"] = "Hedge"
TYL_DATA.customName["f_bushes_1_11"] = "Hedge"
TYL_DATA.customName["f_bushes_1_12"] = "Hedge"
TYL_DATA.customName["f_bushes_1_13"] = "Hedge"
TYL_DATA.customName["f_bushes_1_14"] = "Hedge"
TYL_DATA.customName["f_bushes_1_15"] = "Hedge"
TYL_DATA.customName["f_bushes_1_24"] = "Hedge"
TYL_DATA.customName["f_bushes_1_25"] = "Hedge"
TYL_DATA.customName["f_bushes_1_26"] = "Hedge"
TYL_DATA.customName["f_bushes_1_27"] = "Hedge"
TYL_DATA.customName["f_bushes_1_28"] = "Hedge"
TYL_DATA.customName["f_bushes_1_29"] = "Hedge"
TYL_DATA.customName["f_bushes_1_30"] = "Hedge"
TYL_DATA.customName["f_bushes_1_31"] = "Hedge"
TYL_DATA.customName["f_bushes_1_96"] = "Hedge"
TYL_DATA.customName["f_bushes_1_97"] = "Hedge"
TYL_DATA.customName["f_bushes_1_98"] = "Hedge"
TYL_DATA.customName["f_bushes_1_99"] = "Hedge"
TYL_DATA.customName["f_bushes_1_100"] = "Hedge"
TYL_DATA.customName["f_bushes_1_101"] = "Hedge"
TYL_DATA.customName["f_bushes_1_102"] = "Hedge"
TYL_DATA.customName["f_bushes_1_103"] = "Hedge"
TYL_DATA.customName["f_bushes_1_104"] = "Hedge"
TYL_DATA.customName["f_bushes_1_105"] = "Hedge"
TYL_DATA.customName["f_bushes_1_106"] = "Hedge"
TYL_DATA.customName["f_bushes_1_107"] = "Hedge"
TYL_DATA.customName["f_bushes_1_108"] = "Hedge"
TYL_DATA.customName["f_bushes_1_109"] = "Hedge"
TYL_DATA.customName["f_bushes_1_110"] = "Hedge"
TYL_DATA.customName["f_bushes_1_111"] = "Hedge"
TYL_DATA.customName["f_bushes_2_0"] = "Hedge"
TYL_DATA.customName["f_bushes_2_1"] = "Hedge"
TYL_DATA.customName["f_bushes_2_2"] = "Hedge"
TYL_DATA.customName["f_bushes_2_3"] = "Hedge"
TYL_DATA.customName["f_bushes_2_4"] = "Hedge"
TYL_DATA.customName["f_bushes_2_5"] = "Hedge"
TYL_DATA.customName["f_bushes_2_6"] = "Hedge"
TYL_DATA.customName["f_bushes_2_7"] = "Hedge"
TYL_DATA.customName["f_bushes_2_8"] = "Ornamental Bush"
TYL_DATA.customName["f_bushes_2_9"] = "Ornamental Bush"
TYL_DATA.customName["f_bushes_2_10"] = "Hedge"
TYL_DATA.customName["f_bushes_2_11"] = "Hedge"
TYL_DATA.customName["f_bushes_2_12"] = "Hedge"
TYL_DATA.customName["f_bushes_2_13"] = "Hedge"
TYL_DATA.customName["f_bushes_2_14"] = "Hedge"
TYL_DATA.customName["f_bushes_2_15"] = "Hedge"
TYL_DATA.customName["f_bushes_2_16"] = "Hedge"
TYL_DATA.customName["f_bushes_2_17"] = "Hedge"
TYL_DATA.customName["f_bushes_2_18"] = "Ornamental Bush"
TYL_DATA.customName["f_bushes_2_19"] = "Ornamental Bush"

TYL_DATA.stories = { 14, 13, 4, 19, 38, 28, 32, 27, 29, 16 }

TYL_DATA.animals = { 9, 26, 28, 25, 23, 22, 20, 21, 15, 11, 12, 8, 27, 6, 5, 0 }

TYL_DATA.animalTypes = {
    "cow", "bull", "cowcalf",
    "ewe", "ram", "lamb",
    "sow", "boar", "piglet",
    "hen", "cockerel", "chick",
    "turkeyhen", "gobblers", "turkeypoult",
    "doe", "buck", "fawn",
    "rabdoe", "rabbuck", "rabkitten",
    "raccoonsow", "raccoonboar", "raccoonkit",
}

TYL_DATA.wallW = {
    "f_wallvines_1_43",
    "f_wallvines_1_42",
    "f_wallvines_1_37",
    "f_wallvines_1_36",
    "f_wallvines_1_31",
    "f_wallvines_1_30",
    "f_wallvines_1_25",
    "f_wallvines_1_24",
}
TYL_DATA.wallW_top = {
    "f_wallvines_1_37",
    "f_wallvines_1_36",
    "f_wallvines_1_31",
    "f_wallvines_1_30",
    "f_wallvines_1_25",
    "f_wallvines_1_24",
}
TYL_DATA.wallW_low = { "f_wallvines_1_25", "f_wallvines_1_24" }
TYL_DATA.wallN = {
    "f_wallvines_1_45",
    "f_wallvines_1_44",
    "f_wallvines_1_39",
    "f_wallvines_1_38",
    "f_wallvines_1_33",
    "f_wallvines_1_32",
    "f_wallvines_1_27",
    "f_wallvines_1_26",
}
TYL_DATA.wallN_top = {
    "f_wallvines_1_39",
    "f_wallvines_1_38",
    "f_wallvines_1_33",
    "f_wallvines_1_32",
    "f_wallvines_1_27",
    "f_wallvines_1_26",
}
TYL_DATA.wallN_low = { "f_wallvines_1_27", "f_wallvines_1_26" }
TYL_DATA.wallNW = {
    "f_wallvines_1_47",
    "f_wallvines_1_46",
    "f_wallvines_1_41",
    "f_wallvines_1_40",
    "f_wallvines_1_34",
    "f_wallvines_1_35",
    "f_wallvines_1_29",
    "f_wallvines_1_28",
}
TYL_DATA.wallNW_top = {
    "f_wallvines_1_41",
    "f_wallvines_1_40",
    "f_wallvines_1_34",
    "f_wallvines_1_35",
    "f_wallvines_1_29",
    "f_wallvines_1_28",
}
TYL_DATA.wallNW_low = { "f_wallvines_1_29", "f_wallvines_1_28" }

TYL_DATA.vineWallBlacklist = {
    "walls_exterior_house_low",
}

TYL_DATA.LOWMEM = {
    density = 0.6,
    scale = { "treePercentage", "bushesPercentage", "grassPercentage", "floorleavesPercentage",
        "customGrassPercentage", "vinePercentage", "treePercentageOnRoad", "bushesPercentageOnRoad",
        "grassPercentageOnRoad", "floorleavesPercentageOnRoad", "customGrassPercentageOnRoad",
        "trashPercentage", "trashNearObjectsPercentage", "trashOnRoadPercentage", "trashPercentageInterior",
        "damagedObjectsPercentage", "storiesPercentage", "animalsPercentage", "vehiclePercentage",
        "interiorSpreadChance", "overgrowthOpeningBonusPercentage", "roadCrackOverlayPercentage",
        "dirtCrackOverlayPercentage" },
    radius = 40, verticalRadius = 2, budgetMs = 4, blendBudgetMs = 3, spawnCap = 200,
}
TYL_DATA.speedProfiles = {
    { budgetMs = 32, spawnCap = 640,  blendBudgetMs = 32, idleTrigger = 12, idleRewalk = 400, mpCreditCap = 3.0, capScale = 0.75 },
    { budgetMs = 48, spawnCap = 1120, blendBudgetMs = 48, idleTrigger = 9,  idleRewalk = 300, mpCreditCap = 3.5, capScale = 1.0 },
    { budgetMs = 64, spawnCap = 1800, blendBudgetMs = 64, idleTrigger = 6,  idleRewalk = 220, mpCreditCap = 4.5, capScale = 1.5 },
    { budgetMs = 80, spawnCap = 2400, blendBudgetMs = 80, idleTrigger = 5,  idleRewalk = 160, mpCreditCap = 5.5, capScale = 2.0 },
    { budgetMs = 96, spawnCap = 3200, blendBudgetMs = 96, idleTrigger = 3,  idleRewalk = 100, mpCreditCap = 7.0, capScale = 2.5 },
}

local function legacyOptions(sandbox, optimization)
    local radiusValue = TYL_ToNumber(TYL_GetSandboxValue(sandbox, "TYL.optimizationRadius", 50)) or 50

    local speedValue = TYL_ToNumber(TYL_GetSandboxValue(sandbox, "TYL.generationSpeed", 3)) or 3

    local function feature(optionName, presetFlag)
        local raw = TYL_GetSandboxValue(sandbox, optionName, nil)

        if raw == nil then
            return presetFlag
        end

        if raw == true or raw == "true" then
            return true
        end

        if raw == false or raw == "false" then
            return false
        end

        local value = TYL_ToNumber(raw)

        if value == 2 then
            return true
        elseif value == 3 then
            return false
        end

        return presetFlag
    end

    return {
        generationSpeed = speedValue,
        optimization = {
            name = optimization.name,
            radius = radiusValue > 0 and radiusValue or optimization.radius,
            trees = feature("TYL.enableTrees", optimization.trees),
            bushes = feature("TYL.enableBushes", optimization.bushes),
            grass = feature("TYL.enableGrass", optimization.grass),
            vines = feature("TYL.enableVines", optimization.vines),
            vineNeighbor = feature("TYL.enableVineNeighbor", optimization.vineNeighbor),
            cracks = feature("TYL.enableCracks", optimization.cracks),
            walls = feature("TYL.enableWalls", optimization.walls),
            roofs = feature("TYL.enableRoofs", optimization.roofs),
            generic = feature("TYL.enableGeneric", optimization.generic),
            stories = feature("TYL.enableStories", optimization.stories),
            barricades = feature("TYL.enableBarricades", optimization.barricades),
            animals = feature("TYL.enableAnimals", optimization.animals),
            overgrowth = feature("TYL.enableObjectOvergrowth", optimization.overgrowth),
        },

        treePercentageOnRoad = TYL_GetSandboxValue(sandbox, "TYL.treePercentageOnRoad", 0),
        bushesPercentageOnRoad = TYL_GetSandboxValue(sandbox, "TYL.bushesPercentageOnRoad", 1),
        grassPercentageOnRoad = TYL_GetSandboxValue(sandbox, "TYL.grassPercentageOnRoad", 60),
        floorleavesPercentageOnRoad = TYL_GetSandboxValue(sandbox, "TYL.floorleavesPercentageOnRoad", 7),
        customGrassPercentageOnRoad = TYL_GetSandboxValue(sandbox, "TYL.customGrassPercentageOnRoad", 0),

        vinePercentage = TYL_GetSandboxValue(sandbox, "TYL.vinePercentage", 55),

        clusters = {
            vines = {
                size = TYL_GetSandboxValue(sandbox, "TYL.clusterSizeVines", 3),
                shape = TYL_GetSandboxValue(sandbox, "TYL.clusterShapeVines", 50),
                seamless = TYL_GetSandboxValue(sandbox, "TYL.clusterSeamlessVines", 60),
                chance = TYL_GetSandboxValue(sandbox, "TYL.clusterChanceVines", 100),
            },
            grass = {
                size = TYL_GetSandboxValue(sandbox, "TYL.clusterSizeGrass", 3),
                shape = TYL_GetSandboxValue(sandbox, "TYL.clusterShapeGrass", 50),
                seamless = TYL_GetSandboxValue(sandbox, "TYL.clusterSeamlessGrass", 60),
                chance = TYL_GetSandboxValue(sandbox, "TYL.clusterChanceGrass", 100),
            },
            bushes = {
                size = TYL_GetSandboxValue(sandbox, "TYL.clusterSizeBushes", 3),
                shape = TYL_GetSandboxValue(sandbox, "TYL.clusterShapeBushes", 50),
                seamless = TYL_GetSandboxValue(sandbox, "TYL.clusterSeamlessBushes", 40),
                chance = TYL_GetSandboxValue(sandbox, "TYL.clusterChanceBushes", 100),
            },
            trees = {
                size = TYL_GetSandboxValue(sandbox, "TYL.clusterSizeTrees", 3),
                shape = TYL_GetSandboxValue(sandbox, "TYL.clusterShapeTrees", 50),
                seamless = TYL_GetSandboxValue(sandbox, "TYL.clusterSeamlessTrees", 40),
                chance = TYL_GetSandboxValue(sandbox, "TYL.clusterChanceTrees", 100),
            },
            trash = {
                size = TYL_GetSandboxValue(sandbox, "TYL.clusterSizeTrash", 3),
                shape = TYL_GetSandboxValue(sandbox, "TYL.clusterShapeTrash", 0),
                seamless = TYL_GetSandboxValue(sandbox, "TYL.clusterSeamlessTrash", 60),
                chance = TYL_GetSandboxValue(sandbox, "TYL.clusterChanceTrash", 100),
            },
            floorleaves = {
                size = TYL_GetSandboxValue(sandbox, "TYL.clusterSizeFloorleaves", 3),
                shape = TYL_GetSandboxValue(sandbox, "TYL.clusterShapeFloorleaves", 0),
                seamless = TYL_GetSandboxValue(sandbox, "TYL.clusterSeamlessFloorleaves", 60),
                chance = TYL_GetSandboxValue(sandbox, "TYL.clusterChanceFloorleaves", 100),
            },
            road = {
                size = TYL_GetSandboxValue(sandbox, "TYL.clusterSizeRoad", 3),
                shape = TYL_GetSandboxValue(sandbox, "TYL.clusterShapeRoad", 50),
                seamless = TYL_GetSandboxValue(sandbox, "TYL.clusterSeamlessRoad", 60),
                chance = TYL_GetSandboxValue(sandbox, "TYL.clusterChanceRoad", 100),
            },
        },
        bushesPercentage = TYL_GetSandboxValue(sandbox, "TYL.bushesPercentage", 7),
        bushesIndoor = TYL_GetSandboxValue(sandbox, "TYL.bushesIndoor", false),
        grassOverlayMode = TYL_GetSandboxValue(sandbox, "TYL.grassOverlayMode", false),
        grassPercentage = TYL_GetSandboxValue(sandbox, "TYL.grassPercentage", 30),
        floorleavesPercentage = TYL_GetSandboxValue(sandbox, "TYL.floorleavesPercentage", 9),
        customGrassPercentage = TYL_GetSandboxValue(sandbox, "TYL.customGrassPercentage", 4),

        verticalRadius = TYL_GetSandboxValue(sandbox, "TYL.verticalRadius", TYL_DATA.VERTICAL_RADIUS),

        overgrowthOpeningRadius = TYL_GetSandboxValue(sandbox, "TYL.overgrowthOpeningRadius", 4),

        treePercentage = TYL_GetSandboxValue(sandbox, "TYL.treePercentage", 2),
        wallPercentage = TYL_GetSandboxValue(sandbox, "TYL.wallPercentage", 3),

        barricadePercentage = TYL_GetSandboxValue(sandbox, "TYL.barricadePercentage", 60),
        barricadedHousePercentage = TYL_GetSandboxValue(sandbox, "TYL.barricadedHousePercentage", 20),
        barricadeOpeningPercentage = TYL_GetSandboxValue(sandbox, "TYL.barricadeOpeningPercentage", 100),

        interiorClumping = TYL_GetSandboxValue(sandbox, "TYL.interiorClumping", 60),
        interiorSpreadDistance = TYL_GetSandboxValue(sandbox, "TYL.interiorSpreadDistance", 3),
        interiorSpreadChance = TYL_GetSandboxValue(sandbox, "TYL.interiorSpreadChance", 24),
        interiorPatchSize = TYL_GetSandboxValue(sandbox, "TYL.interiorPatchSize", 4),
        interiorBlendSpread = TYL_GetSandboxValue(sandbox, "TYL.interiorBlendSpread", 1),
        ruinedWindowPercentage = TYL_GetSandboxValue(sandbox, "TYL.ruinedWindowPercentage", 35),
        ruinedDoorPercentage = TYL_GetSandboxValue(sandbox, "TYL.ruinedDoorPercentage", 30),
        overgrowthOpeningBonusPercentage = TYL_GetSandboxValue(sandbox, "TYL.overgrowthOpeningBonusPercentage", 27),

        trashPercentage = TYL_GetSandboxValue(sandbox, "TYL.trashPercentage", 1),
        trashNearObjectsPercentage = TYL_GetSandboxValue(sandbox, "TYL.trashNearObjectsPercentage", 3),
        trashOnRoadPercentage = TYL_GetSandboxValue(sandbox, "TYL.trashOnRoadPercentage", 1),
        trashPercentageInterior = TYL_GetSandboxValue(sandbox, "TYL.trashPercentageInterior", 7),

        roofPercentage = TYL_GetSandboxValue(sandbox, "TYL.roofPercentage", 5),
        vehiclePercentage = TYL_GetSandboxValue(sandbox, "TYL.vehiclePercentage", 1),
        storiesPercentage = TYL_GetSandboxValue(sandbox, "TYL.storiesPercentage", 1),
        fencePercentage = TYL_GetSandboxValue(sandbox, "TYL.fencePercentage", 45),
        animalsPercentage = TYL_GetSandboxValue(sandbox, "TYL.animalsPercentage", 2),

        damagedObjectsPercentage = TYL_GetSandboxValue(sandbox, "TYL.damagedObjectsPercentage", 3),

        dirtCrackOverlayPercentage = TYL_GetSandboxValue(sandbox, "TYL.dirtCrackOverlayPercentage", 0),
        roadCrackOverlayPercentage = TYL_GetSandboxValue(sandbox, "TYL.roadCrackOverlayPercentage", 0),

        roadClusterDropoffPercentage = TYL_GetSandboxValue(sandbox, "TYL.roadClusterDropoffPercentage", 60.0),

        enableRoadGrowth = TYL_GetSandboxValue(sandbox, "TYL.enableRoadGrowth", true),

        noiseSizePercentage = TYL_GetSandboxValue(sandbox, "TYL.noiseSizePercentage", 20),
        noiseStyle = TYL_GetSandboxValue(sandbox, "TYL.noiseStyle", 2),

        blendEnabled = feature("TYL.blendEnabled", optimization.blend),
        blendAbandonment = TYL_GetSandboxValue(sandbox, "TYL.blendAbandonment", 2),
        blendWildness = TYL_GetSandboxValue(sandbox, "TYL.blendWildness", 1),
    }
end

local SBX = {}
SBX.GROUPS = {
    { id = "indoor", key = "TYL.indoorOvergrowth", def = 3, custom = 5,
      fields = { "interiorBlendSpread", "bushesIndoor", "overgrowthOpeningBonusPercentage", "overgrowthOpeningRadius",
                 "interiorSpreadDistance", "interiorSpreadChance", "interiorPatchSize", "interiorClumping" },
      flags = {},
      levels = { { v = { 0, false, 0, 4, 4, 40, 4, 60 } }, { v = { 1, false, 12, 4, 3, 24, 4, 60 } },
                 { v = { 1, false, 27, 4, 3, 24, 4, 60 } }, { v = { 2, true, 42, 6, 4, 30, 4, 60 } } } },
    { id = "vegetation", key = "TYL.vegetationPreset", def = 2, custom = 4,
      fields = { "treePercentage", "bushesPercentage", "grassPercentage", "floorleavesPercentage", "customGrassPercentage" },
      flags = {},
      levels = { { v = { 1, 4, 15, 3, 2 } }, { v = { 2, 7, 30, 9, 4 } }, { v = { 5, 11, 45, 15, 6 } } } },
    { id = "blends", key = "TYL.blendPreset", def = 2, custom = 4, fields = { "blendWildness", "noiseSizePercentage" },
      flags = {}, levels = { { v = { 1, 20 } }, { v = { 1, 20 } }, { v = { 2, 20 } } } },
    { id = "reclamation", key = "TYL.reclamationPreset", def = 3, custom = 5, fields = { "blendAbandonment" }, flags = {},
      levels = { { v = { 1 } }, { v = { 2 } }, { v = { 2 } }, { v = { 3 } } } },
    { id = "vines", key = "TYL.vinePreset", def = 2, custom = 4, fields = { "vinePercentage" }, flags = {},
      levels = { { v = { 35 } }, { v = { 55 } }, { v = { 75 } } } },
    { id = "furniture", key = "TYL.overgrownFurniture", def = 2,
      fields = {}, flags = { "overgrowth" },
      levels = { { v = {}, on = false }, { v = {}, on = true } } },
    { id = "road", key = "TYL.roadOvergrowth", def = 3, custom = 5,
      fields = { "treePercentageOnRoad", "bushesPercentageOnRoad", "grassPercentageOnRoad", "floorleavesPercentageOnRoad",
                 "customGrassPercentageOnRoad", "enableRoadGrowth", "roadClusterDropoffPercentage" },
      flags = {},
      levels = { { v = { 0, 0, 0, 0, 0, false, 60.0 } }, { v = { 0, 0, 30, 3, 0, true, 45.0 } },
                 { v = { 0, 1, 60, 7, 0, true, 60.0 } }, { v = { 1, 2, 70, 15, 3, true, 70.0 } } } },
    { id = "cracks", key = "TYL.surfaceCracks", def = 1, custom = 5,
      fields = { "roadCrackOverlayPercentage", "dirtCrackOverlayPercentage" }, flags = { "cracks" },
      levels = { { v = { 0, 0 }, on = true }, { v = { 15, 10 }, on = true }, { v = { 30, 25 }, on = true },
                 { v = { 50, 40 }, on = true } } },
    { id = "damage", key = "TYL.buildingDamage", def = 3, custom = 5,
      fields = { "ruinedWindowPercentage", "ruinedDoorPercentage", "wallPercentage", "roofPercentage", "fencePercentage",
                 "damagedObjectsPercentage" },
      flags = { "walls", "roofs", "generic" },
      levels = { { v = { 0, 0, 0, 0, 0, 0 }, on = false }, { v = { 15, 10, 0, 0, 20, 0 }, on = true },
                 { v = { 35, 30, 3, 5, 45, 3 }, on = true }, { v = { 60, 55, 15, 20, 75, 12 }, on = true } } },
    { id = "trash", key = "TYL.trashLevel", def = 3, custom = 5,
      fields = { "trashPercentage", "trashNearObjectsPercentage", "trashOnRoadPercentage", "trashPercentageInterior" },
      flags = {},
      levels = { { v = { 0, 0, 0, 0 } }, { v = { 1, 4, 1, 9 } }, { v = { 1, 3, 1, 7 } }, { v = { 1, 4, 1, 6 } } } },
    { id = "barricades", key = "TYL.barricadedHouses", def = 3, custom = 5,
      fields = { "barricadePercentage", "barricadedHousePercentage", "barricadeOpeningPercentage" }, flags = { "barricades" },
      levels = { { v = { 60, 20, 100 }, on = false }, { v = { 30, 10, 15 }, on = true }, { v = { 60, 20, 25 }, on = true },
                 { v = { 80, 30, 35 }, on = true } } },
    { id = "vehicles", key = "TYL.abandonedVehicles", def = 2, custom = 5,
      fields = { "vehiclePercentage" }, flags = {},
      levels = { { v = { 0 } }, { v = { 1 } }, { v = { 3 } }, { v = { 5 } } } },
    { id = "animals", key = "TYL.animalLevel", def = 3, custom = 4,
      fields = { "animalsPercentage" }, flags = { "animals" },
      levels = { { v = { 5 }, on = false }, { v = { 1 }, on = true }, { v = { 2 }, on = true } } },
    { id = "stories", key = "TYL.storyScenes", def = 2, custom = 4,
      fields = { "storiesPercentage" }, flags = { "stories" },
      levels = { { v = { 1 }, on = false }, { v = { 1 }, on = true }, { v = { 3 }, on = true } } },
}
SBX.CLUSTER_DEF = { vines = { 3, 50, 60, 100 }, grass = { 3, 50, 60, 100 }, bushes = { 3, 50, 40, 100 },
    trees = { 3, 50, 40, 100 }, trash = { 3, 0, 60, 100 }, floorleaves = { 3, 0, 60, 100 }, road = { 3, 50, 60, 100 } }
SBX.CLUSTER_AGE = {
    { trees = { 2, 50, 30, 100 }, bushes = { 3, 50, 35, 100 }, grass = { 3, 50, 55, 100 }, floorleaves = { 2, 0, 50, 100 },
      vines = { 2, 50, 50, 100 }, road = { 2, 50, 50, 100 }, trash = { 3, 0, 60, 100 } },
    { trees = { 3, 50, 45, 100 }, bushes = { 4, 50, 45, 100 }, grass = { 3, 50, 60, 100 }, floorleaves = { 3, 0, 60, 100 },
      vines = { 3, 50, 60, 100 }, road = { 3, 50, 60, 100 }, trash = { 3, 0, 60, 100 } },
    { trees = { 5, 50, 60, 100 }, bushes = { 4, 50, 55, 100 }, grass = { 4, 50, 65, 100 }, floorleaves = { 4, 0, 70, 100 },
      vines = { 4, 50, 70, 100 }, road = { 4, 50, 65, 100 }, trash = { 3, 0, 60, 100 } },
}
SBX.CLUSTER_BY = { trees = "vegetation", bushes = "vegetation", grass = "vegetation", floorleaves = "vegetation",
    vines = "vines", road = "road", trash = "vegetation" }
SBX.PERF_KEY, SBX.PERF_DEF, SBX.PERF_CUSTOM = "TYL.performancePreset", 2, 4
SBX.PERF = { { name = "Performance", radius = 40, speed = 2, fps = 3, catchUp = true },
             { name = "Balanced", radius = 50, speed = 3, fps = 3, catchUp = true },
             { name = "Quality", radius = 80, speed = 4, fps = 3, catchUp = true } }
M.SBX = SBX

local FP_CLUSTER = { trees = "trees", bushes = "bushes", grass = "grass", leaves = "floorleaves", vines = "vines" }
local function SbxClustersFromFp(fp)
    if type(fp) ~= "string" then
        return nil
    end
    local out = {}
    for part in string.gmatch(fp, "[^|]+") do
        local k, v = string.match(part, "^([^=]+)=(.*)$")
        local name = k and FP_CLUSTER[k]
        if name then
            local vals = {}
            for n in string.gmatch(v, "[^:]+") do
                vals[#vals + 1] = TYL_ToNumber(n)
            end
            if vals[4] and vals[7] then
                out[name] = { vals[4], vals[5], vals[6], vals[7] }
            end
        end
    end
    return out
end

local function SbxStore()
    local s = nil
    if ModData and ModData.getOrCreate then
        pcall(function() s = ModData.getOrCreate("TYL_Reconcile") end)
    end
    if not s then
        s = TYL_C._reconcileStore or {}
        TYL_C._reconcileStore = s
    end
    return s
end

local function SbxState()
    if isClient and isClient() then
        return nil
    end
    if ModData and not TYL_C.gmdReady then
        return nil
    end
    local s = SbxStore()
    local st = s.sbx
    if st == nil then
        st = { v = 1, lv = 3, legacy = s.n ~= nil, rel = {} }
        if st.legacy then
            st.clusters = SbxClustersFromFp(s.fp and (s.fp[s.cur] or s.fp[TYL_ToNumber(s.cur)]))
        end
        s.sbx = st
    end
    if st.rel == nil then
        st.rel = {}
    end
    return st
end

local function same(a, b)
    if a == b then
        return true
    end
    local na, nb = TYL_ToNumber(a), TYL_ToNumber(b)
    if na ~= nil and nb ~= nil then
        return na == nb
    end
    return (a == true or a == "true") == (b == true or b == "true")
end

local function differsFromNormal(cfg, g)
    local n = g.levels[g.def]
    for i = 1, #g.fields do
        if not same(cfg[g.fields[i]], n.v[i]) then
            return true
        end
    end
    for i = 1, #g.flags do
        if (cfg.optimization[g.flags[i]] == true) ~= (n.on ~= false) then
            return true
        end
    end
    return false
end

local function matchesAnyLevel(cfg, g)
    for li = 1, #g.levels do
        local v, ok = g.levels[li].v, true
        for i = 1, #g.fields do
            if not same(cfg[g.fields[i]], v[i]) then
                ok = false
                break
            end
        end
        if ok then
            return true
        end
    end
    return false
end

SBX.PREV = {
    vegetation = { [2] = { 3, 12, 50, 20, 8 }, [3] = { 8, 18, 75, 40, 12 } },
    vines = { { 40 }, { 75 }, { 100 } },
    trash = { [2] = { 1, 6, 2, 30 }, [3] = { 1, 5, 1, 25 }, [4] = { 2, 6, 1, 30 } },
    barricades = { [3] = { 60, 25, 100 }, [4] = { 80, 45, 100 } },
}
SBX.PREV2 = {
    reclamation = { [3] = { 3 } },
    blends = { [2] = { 2, 20 } },
    animals = { [2] = { 2 }, [3] = { 5 } },
}
local function matchesVals(cfg, g, v)
    if not v then
        return false
    end
    for i = 1, #g.fields do
        if not same(cfg[g.fields[i]], v[i]) then
            return false
        end
    end
    return true
end
SBX.PREV3 = { barricades = { [2] = { 30, 10, 100 }, [3] = { 60, 20, 100 }, [4] = { 80, 30, 100 } } }
local function matchesPrev(cfg, g, lv, st)
    local p = SBX.PREV[g.id]
    if matchesVals(cfg, g, p and p[lv]) then
        return true
    end
    p = SBX.PREV3[g.id]
    if st ~= nil and (st.lv or 1) < 3 and matchesVals(cfg, g, p and p[lv]) then
        return true
    end
    p = SBX.PREV2[g.id]
    return st ~= nil and (st.lv or 1) < 2 and matchesVals(cfg, g, p and p[lv])
end

local function level(sandbox, key, def, max)
    local v = TYL_ToNumber(TYL_GetSandboxValue(sandbox, key, def)) or def
    if v < 1 or v > max then
        return def
    end
    return TYL_Floor(v)
end

local function applyGroups(cfg, sandbox)
    local st = SbxState()
    local pending = st == nil and not (isClient and isClient())
    local legacy = st and st.legacy == true
    local o = cfg.optimization
    local age = {}
    for gi = 1, #SBX.GROUPS do
        local g = SBX.GROUPS[gi]
        local n = #g.levels + (g.custom and 1 or 0)
        local lv = level(sandbox, g.key, g.def, n)
        age[g.id] = lv
        local keepOld
        if lv ~= g.def then
            keepOld = false
            if legacy and not st.rel[g.id] then
                st.rel[g.id] = true
            end
        elseif st == nil then
            keepOld = differsFromNormal(cfg, g)
        else
            keepOld = legacy and not st.rel[g.id]
        end
        if not keepOld and lv ~= g.custom and g.custom and (not matchesAnyLevel(cfg, g) or matchesPrev(cfg, g, lv, st)) then
            lv = g.custom
            age[g.id] = lv
        end
        if not keepOld then
            if lv == g.custom then
                if not legacy then
                    for i = 1, #g.flags do
                        o[g.flags[i]] = true
                    end
                end
            else
                local L = g.levels[lv]
                for i = 1, #g.fields do
                    cfg[g.fields[i]] = L.v[i]
                end
                for i = 1, #g.flags do
                    o[g.flags[i]] = L.on ~= false
                end
            end
        end
    end
    do
        local lv, yrs = age.reclamation, nil
        if lv == 2 then yrs = 5 elseif lv == 4 then yrs = 20
        elseif lv ~= 3 then
            local a = TYL_ToNumber(cfg.blendAbandonment)
            if a == 2 then yrs = 5 elseif a == 4 then yrs = 20 end
        end
        if yrs then cfg._yrs = yrs end
    end
    do
        local sh = TYL_ToNumber(TYL_GetSandboxValue(sandbox, "TYL.blendShape", 1)) or 1
        if sh >= 2 and sh <= 6 then cfg._shape = TYL_Floor(sh) end
    end
    if cfg.clusters then
        local keep = legacy and st.clusters or nil
        for name, d in pairs(SBX.CLUSTER_DEF) do
            local c = cfg.clusters[name]
            local by = SBX.CLUSTER_BY[name]
            local lv = (age[by] or 2) - (by == "road" and 1 or 0)
            local a = SBX.CLUSTER_AGE[(lv >= 1 and lv <= 3) and lv or 2]
            local v
            if keep then
                v = keep[name] or d
            else
                v = a[name] or d
            end
            if c then
                c.size, c.shape, c.seamless, c.chance = v[1], v[2], v[3], v[4]
            end
        end
    end
    if st ~= nil and not legacy then
        o.trees, o.bushes, o.grass, o.vines, o.vineNeighbor = true, true, true, true, true
    end
    if st ~= nil and not legacy then
        local raw = TYL_ToNumber(TYL_GetSandboxValue(sandbox, "TYL.blendEnabled", 1))
        local b = TYL_GetSandboxValue(sandbox, "TYL.blendEnabled", 1)
        cfg.blendEnabled = not (raw == 3 or b == false or b == "false")
    end
    local pv = level(sandbox, SBX.PERF_KEY, SBX.PERF_DEF, SBX.PERF_CUSTOM)
    local keepOld
    if pv ~= SBX.PERF_DEF then
        keepOld = false
        if legacy and not st.rel.perf then
            st.rel.perf = true
        end
    elseif st == nil then
        local P = SBX.PERF[SBX.PERF_DEF]
        keepOld = not (same(o.radius, P.radius) and same(cfg.generationSpeed, P.speed)
            and same(TYL_GetSandboxValue(sandbox, "TYL.targetFPS", 3), P.fps)
            and same(TYL_GetSandboxValue(sandbox, "TYL.catchUp", true), P.catchUp))
    else
        keepOld = legacy and not st.rel.perf
    end
    if not keepOld then
        if pv == SBX.PERF_CUSTOM then
            local r = TYL_ToNumber(TYL_GetSandboxValue(sandbox, "TYL.optimizationRadius", 50)) or 50
            o.radius = r > 0 and r or SBX.PERF[SBX.PERF_DEF].radius
            o.name = "Custom"
        else
            local P = SBX.PERF[pv]
            o.radius, o.name = P.radius, P.name
            cfg.generationSpeed = P.speed
            cfg._fpsSel, cfg._catchUp = P.fps, P.catchUp
        end
    end
    return pending
end

local function TYL_DHACActive()
    if type(getActivatedMods) ~= "function" then
        return false
    end

    local ok, mods = pcall(getActivatedMods)

    if not ok or mods == nil then
        return false
    end

    if mods.size and mods.get then
        local n = 0

        pcall(function()
            n = mods:size()
        end)

        for i = 0, n - 1 do
            local id = nil

            pcall(function()
                id = mods:get(i)
            end)

            if id == "doorsHaveAChance" then
                return true
            end
        end

        return false
    end

    for _, id in pairs(mods) do
        if id == "doorsHaveAChance" then
            return true
        end
    end

    return false
end

local TYL_CachedConfig = nil

local function TYL_InvalidateConfig()
    TYL_CachedConfig = nil
    TYL_C.configEpoch = TYL_C.configEpoch + 1

    local list = TYL_C.footList
    for i = 1, TYL_C.footN do
        local last = TYL_C.footLast[list[i]]
        if last then
            last.sigX, last.sigY, last.sigZ = nil, nil, nil
        end
    end
end

local function TYL_GetConfig()
    if TYL_CachedConfig ~= nil then
        return TYL_CachedConfig
    end

    local sandbox = getSandboxOptions()

    if not sandbox then
        return nil
    end

    local level = TYL_GetOptimizationLevel(sandbox)

    local optimization = TYL_GetOptimizationConfig(level)

    local cfg = legacyOptions(sandbox, optimization)
    local pending = applyGroups(cfg, sandbox)
    cfg._sbxPending = pending or nil

    local viewpointRaw = TYL_GetSandboxValue(sandbox, "TYL.viewpointCompatibility", false)
    local viewpointCompatibility = viewpointRaw == true or viewpointRaw == "true" or viewpointRaw == 2
    if viewpointCompatibility then cfg.viewpointCompatibility = true end
    TYL_C.viewpointCompatibility = viewpointCompatibility

    local function clamp(value, minValue, maxValue, defaultValue)
        value = TYL_ToNumber(value)

        if not value then
            value = defaultValue
        end

        if value < minValue then
            value = minValue
        elseif value > maxValue then
            value = maxValue
        end

        return value
    end

    cfg.optimization.radius = clamp(cfg.optimization.radius, 0, 1000, 0)
    cfg.generationSpeed = clamp(cfg.generationSpeed, 1, 5, 3)
    local speedProfile = TYL_DATA.speedProfiles[cfg.generationSpeed] or TYL_DATA.speedProfiles[3]
    cfg.budgetMs = speedProfile.budgetMs
    cfg.spawnCap = speedProfile.spawnCap
    cfg.blendBudgetMs = speedProfile.blendBudgetMs
    local perfRaw = TYL_GetSandboxValue(sandbox, "TYL.perfMarkers", false)
    cfg.perfMarkers = perfRaw == true or perfRaw == "true" or perfRaw == 2
    local fpsSel = cfg._fpsSel or TYL_ToNumber(TYL_GetSandboxValue(sandbox, "TYL.targetFPS", 3)) or 3
    local FPS = { 30, 45, 60, 0 }
    cfg.targetFPS = FPS[clamp(fpsSel, 1, 4, 3)] or 60
    local igRaw = TYL_GetSandboxValue(sandbox, "TYL.instantGeneration", false)
    if igRaw == true or igRaw == "true" or igRaw == 2 then
        cfg.instant = true
        cfg.instantRadius = clamp(TYL_ToNumber(TYL_GetSandboxValue(sandbox, "TYL.instantRadius", 30)) or 30, 5, 100, 30)
    end
    cfg.serverBudgetMs = clamp(TYL_ToNumber(TYL_GetSandboxValue(sandbox, "TYL.serverBudgetMs", 0)) or 0, 0, 50, 0)
    local sumRaw = TYL_GetSandboxValue(sandbox, "TYL.perfSummary", true)
    cfg.perfSummary = not (sumRaw == false or sumRaw == "false" or sumRaw == 1)
    local cuRaw = TYL_GetSandboxValue(sandbox, "TYL.catchUp", true)
    cfg.catchUp = not (cuRaw == false or cuRaw == "false" or cuRaw == 1)
    if cfg._catchUp ~= nil then
        cfg.catchUp = cfg._catchUp
    end
    local plRaw = TYL_GetSandboxValue(sandbox, "TYL.perfLog", false)
    cfg.perfLog = plRaw == true or plRaw == "true" or plRaw == 2
    cfg.idleTrigger = speedProfile.idleTrigger
    cfg.idleRewalk = speedProfile.idleRewalk
    cfg.mpCreditCap = speedProfile.mpCreditCap
    cfg.bushesIndoor = cfg.bushesIndoor == true
        or cfg.bushesIndoor == 1
        or cfg.bushesIndoor == "true"
    cfg.grassOverlayMode = cfg.grassOverlayMode == true
        or cfg.grassOverlayMode == 1
        or cfg.grassOverlayMode == 2
        or cfg.grassOverlayMode == "true"

    TYL_C.grassOverlaySet = nil

    if cfg.grassOverlayMode == true then
        local set = {}

        for i = 1, #TYL_DATA.grass do
            set[TYL_DATA.grass[i]] = true
        end

        for i = 1, #TYL_DATA.custom_grass do
            set[TYL_DATA.custom_grass[i]] = true
        end

        TYL_C.grassOverlaySet = set
    end

    TYL_C.dhacActive = TYL_DHACActive()

    if TYL_C.dhacActive and not TYL_C.dhacLogged then
        TYL_C.dhacLogged = true
        if TYL_VERBOSE then print("TYL: Doors Have A Chance detected - damaged open doors are left to its logic") end
    end
    cfg.roadClusterDropoffPercentage = clamp(cfg.roadClusterDropoffPercentage, 0, 100, 60)
    cfg.noiseSizePercentage = clamp(cfg.noiseSizePercentage, 1, 100, 20)
    cfg.noiseStyle = clamp(cfg.noiseStyle, 1, 4, 2)
    cfg.verticalRadius = clamp(cfg.verticalRadius, 0, 8, TYL_DATA.VERTICAL_RADIUS)
    cfg.barricadedHousePercentage = clamp(cfg.barricadedHousePercentage, 0, 100, 25)
    cfg.barricadeOpeningPercentage = clamp(cfg.barricadeOpeningPercentage, 0, 100, 100)
    cfg.interiorClumping = clamp(cfg.interiorClumping, 0, 100, 60)
    cfg.interiorSpreadDistance = clamp(cfg.interiorSpreadDistance, 1, 8, 4)
    cfg.interiorSpreadChance = clamp(cfg.interiorSpreadChance, 0, 100, 40)
    cfg.interiorPatchSize = clamp(cfg.interiorPatchSize, 1, 10, 4)
    cfg.interiorBlendSpread = clamp(cfg.interiorBlendSpread, 0, 2, 2)
    cfg.blendAbandonment = clamp(cfg.blendAbandonment, 1, 4, 4)
    cfg.blendWildness = clamp(cfg.blendWildness, 1, 3, 2)
    cfg.overgrowthOpeningRadius = clamp(cfg.overgrowthOpeningRadius, 1, 10, 4)
    cfg._tylNoisePeriod = 2 + TYL_Floor((cfg.noiseSizePercentage / 100) * 38 + 0.5)
    cfg._tylNoiseStyle = cfg.noiseStyle
    if cfg.clusters then
        local names = TYL_C.clusterNames
        for i = 1, #names do
            local featureCluster = cfg.clusters[names[i]]
            if featureCluster then
                featureCluster.size = clamp(featureCluster.size, 1, 8, 3)
                featureCluster.shape = clamp(featureCluster.shape, 0, 100, 50)
                featureCluster.seamless = clamp(featureCluster.seamless, 0, 100, 60)
                featureCluster.chance = clamp(featureCluster.chance, 0, 100, 100)
            end
        end
    end

    local lmRaw = TYL_GetSandboxValue(sandbox, "TYL.lowMemoryMode", false)
    local lowMem = lmRaw == true or lmRaw == "true" or lmRaw == 2
    if TYL_C.ApplyMemoryCaps then
        TYL_C.ApplyMemoryCaps(lowMem)
    end
    if lowMem then
        cfg.lowMemory = true
        local LM = TYL_DATA.LOWMEM
        for i = 1, #LM.scale do
            local f = LM.scale[i]
            local v = TYL_ToNumber(cfg[f])
            if v then cfg[f] = v * LM.density end
        end
        if cfg.blendWildness > 1 then cfg.blendWildness = 1 end
        if cfg.interiorBlendSpread > 1 then cfg.interiorBlendSpread = 1 end
        if cfg.blendAbandonment >= 3 then cfg.blendAbandonment = cfg.blendAbandonment - 1 end
        if cfg.interiorSpreadDistance > 3 then cfg.interiorSpreadDistance = 3 end
        local r = cfg.optimization.radius
        if r <= 0 or r > LM.radius then cfg.optimization.radius = LM.radius end
        if cfg.verticalRadius > LM.verticalRadius then cfg.verticalRadius = LM.verticalRadius end
        cfg.targetFPS = 60
        if cfg.budgetMs > LM.budgetMs then cfg.budgetMs = LM.budgetMs end
        if cfg.blendBudgetMs > LM.blendBudgetMs then cfg.blendBudgetMs = LM.blendBudgetMs end
        if cfg.spawnCap > LM.spawnCap then cfg.spawnCap = LM.spawnCap end
        cfg.catchUp = true
    end

    if pending then
        return cfg
    end
    TYL_CachedConfig = cfg

    return TYL_CachedConfig
end

local function TYL_OnGlobalModDataReady()
    if not TYL_C.gmdReady then
        TYL_C.gmdReady = true
        TYL_InvalidateConfig()
    end
end
if Events then
    if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(TYL_OnGlobalModDataReady) end
    if Events.OnGameStart then Events.OnGameStart.Add(TYL_OnGlobalModDataReady) end
    if Events.OnServerStarted then Events.OnServerStarted.Add(TYL_OnGlobalModDataReady) end
end

TYL_DATA.trash = TYL_DATA.trash or TYL_C.NewArray()
if #TYL_DATA.trash == 0 then
    for i = 0, 51 do
        TYL_DATA.trash[i + 1] = "trash_01_" .. TYL_ToString(i)
    end
end

TYL_C.groundScatter = {
    { list = TYL_DATA.grass, naturalOnly = false, maxZ = 0, chance = 0 },
    { list = TYL_DATA.floorleaves, naturalOnly = false, maxZ = 0, chance = 0 },
    { list = TYL_DATA.custom_grass, naturalOnly = true, maxZ = 0, chance = 0 },
}

M.TYL_DATA = TYL_DATA
M.TYL_GetConfig = TYL_GetConfig
M.TYL_InvalidateConfig = TYL_InvalidateConfig

return M
