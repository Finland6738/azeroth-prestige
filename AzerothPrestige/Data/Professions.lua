-- Professions: the absolute skill cap, the secondary skill lines and the recipes with the skill they require, for
-- Artisan (SPEC-03 §7.6, §7.12.5, §7.12.8, SPEC-01 §9.12). Lua 5.1. Pure data and pure functions: no game API, no _G.
-- New in Azeroth Prestige.
--
-- Curation notes (SPEC-11 Q26, Q29, risk R13): nothing here is copied from a third-party database. The skill lines
-- and the recipes come from the development export (src = "api") or from what the owner observes in the game
-- (src = "obs"). The export lists only the recipes of the profession windows the owner opened (so far the
-- Leatherworking window, client 1.60.1 build 71139), so other professions have no recipe here yet. The client gives
-- neither the required skill nor the rare flag: a recipe without rs counts as rs = 0 (10 PP, 50 if rare, Q26). The
-- position of a profession in GetProfessions says whether it is secondary (`lines` is only the fallback, for M0.9).
-- Made-up sample data for the tests is in Tests/fixtures/content_sample.lua (never shipped). Raise `version` whenever
-- the content changes.
--
--   MAX_SKILL = 300 (🔍 V10)
--   lines[skillLineID] = { sec = secondary profession }
--   recipes[recipeID] = { rs = required skill 1..300, rare, src }
local _, ns = ...
local Professions = { version = 1, MAX_SKILL = 300, lines = {}, recipes = {} }
ns.Professions, ns.modules = Professions, ns.modules or {}
ns.modules.Professions = Professions

local type = type

function Professions.Recipe(recipeID) return Professions.recipes[recipeID] end

-- true or false when the table knows the skill line, nil when it does not. The fallback of the position in
-- GetProfessions (SPEC-03 §7.12.5): Trackers/Artisan.lua does not use it until M0.9 says so.
function Professions.IsSecondary(skillLineID)
	local line = Professions.lines[skillLineID]
	if type(line) ~= "table" then return nil end
	return line.sec == true
end

-- Replaces the content (the content block below, written by tools/gen_content.py, or a fixture in the tests).
function Professions.Set(data)
	data = type(data) == "table" and data or {}
	Professions.version = data.version or Professions.version
	Professions.MAX_SKILL = data.MAX_SKILL or Professions.MAX_SKILL
	Professions.lines = type(data.lines) == "table" and data.lines or {}
	Professions.recipes = type(data.recipes) == "table" and data.recipes or {}
end

-- @content-begin: tools/gen_content.py rewrites the lines up to @content-end from a content export (entries with
-- src = "obs" are hand corrections and are kept). Edit an entry by hand only with src = "obs".
Professions.Set({
	version = 2,
	MAX_SKILL = 300,
	lines = {
		[129] = { sec = true },
		[165] = { sec = false },
		[185] = { sec = true },
		[356] = { sec = true },
		[393] = { sec = false },
	},
	recipes = {
		[2149] = { src = "api" },   -- Handstitched Leather Boots
		[2152] = { src = "api" },   -- Light Armor Kit
		[2153] = { src = "api" },   -- Handstitched Leather Pants
		[2158] = { src = "api" },   -- Fine Leather Boots
		[2159] = { src = "api" },   -- Fine Leather Cloak
		[2160] = { src = "api" },   -- Embossed Leather Vest
		[2161] = { src = "api" },   -- Embossed Leather Boots
		[2162] = { src = "api" },   -- Embossed Leather Cloak
		[2163] = { src = "api" },   -- White Leather Jerkin
		[2164] = { src = "api" },   -- Fine Leather Gloves
		[2165] = { src = "api" },   -- Medium Armor Kit
		[2166] = { src = "api" },   -- Toughened Leather Armor
		[2167] = { src = "api" },   -- Gray Leather Boots
		[2168] = { src = "api" },   -- Dark Leather Cloak
		[2169] = { src = "api" },   -- Dark Leather Tunic
		[2881] = { src = "api" },   -- Light Leather
		[3753] = { src = "api" },   -- Handstitched Leather Belt
		[3756] = { src = "api" },   -- Embossed Leather Gloves
		[3759] = { src = "api" },   -- Embossed Leather Pants
		[3760] = { src = "api" },   -- Hillman's Cloak
		[3761] = { src = "api" },   -- Fine Leather Tunic
		[3762] = { src = "api" },   -- Hillman's Leather Vest
		[3763] = { src = "api" },   -- Fine Leather Belt
		[3764] = { src = "api" },   -- Hillman's Leather Gloves
		[3765] = { src = "api" },   -- Dark Leather Gloves
		[3766] = { src = "api" },   -- Dark Leather Belt
		[3767] = { src = "api" },   -- Hillman's Belt
		[3768] = { src = "api" },   -- Hillman's Shoulders
		[3769] = { src = "api" },   -- Dark Leather Shoulders
		[3770] = { src = "api" },   -- Toughened Leather Gloves
		[3771] = { src = "api" },   -- Barbaric Gloves
		[3772] = { src = "api" },   -- Green Leather Armor
		[3773] = { src = "api" },   -- Guardian Armor
		[3774] = { src = "api" },   -- Green Leather Belt
		[3775] = { src = "api" },   -- Guardian Belt
		[3776] = { src = "api" },   -- Green Leather Bracers
		[3777] = { src = "api" },   -- Guardian Leather Bracers
		[3778] = { src = "api" },   -- Gem-studded Leather Belt
		[3779] = { src = "api" },   -- Barbaric Belt
		[3780] = { src = "api" },   -- Heavy Armor Kit
		[3816] = { src = "api" },   -- Cured Light Hide
		[3817] = { src = "api" },   -- Cured Medium Hide
		[3818] = { src = "api" },   -- Cured Heavy Hide
		[4096] = { src = "api" },   -- Raptor Hide Harness
		[4097] = { src = "api" },   -- Raptor Hide Belt
		[5244] = { src = "api" },   -- Kodo Hide Bag
		[6661] = { src = "api" },   -- Barbaric Harness
		[6702] = { src = "api" },   -- Murloc Scale Belt
		[6703] = { src = "api" },   -- Murloc Scale Breastplate
		[6704] = { src = "api" },   -- Thick Murloc Armor
		[6705] = { src = "api" },   -- Murloc Scale Bracers
		[7126] = { src = "api" },   -- Handstitched Leather Vest
		[7133] = { src = "api" },   -- Fine Leather Pants
		[7135] = { src = "api" },   -- Dark Leather Pants
		[7147] = { src = "api" },   -- Guardian Pants
		[7149] = { src = "api" },   -- Barbaric Leggings
		[7151] = { src = "api" },   -- Barbaric Shoulders
		[7153] = { src = "api" },   -- Guardian Cloak
		[7156] = { src = "api" },   -- Guardian Gloves
		[7953] = { src = "api" },   -- Deviate Scale Cloak
		[7954] = { src = "api" },   -- Deviate Scale Gloves
		[7955] = { src = "api" },   -- Deviate Scale Belt
		[8322] = { src = "api" },   -- Moonglow Vest
		[9058] = { src = "api" },   -- Handstitched Leather Cloak
		[9059] = { src = "api" },   -- Handstitched Leather Bracers
		[9060] = { src = "api" },   -- Light Leather Quiver
		[9062] = { src = "api" },   -- Small Leather Ammo Pouch
		[9064] = { src = "api" },   -- Rugged Leather Pants
		[9065] = { src = "api" },   -- Light Leather Bracers
		[9068] = { src = "api" },   -- Light Leather Pants
		[9070] = { src = "api" },   -- Black Whelp Cloak
		[9072] = { src = "api" },   -- Red Whelp Gloves
		[9074] = { src = "api" },   -- Nimble Leather Gloves
		[9145] = { src = "api" },   -- Fletcher's Gloves
		[9146] = { src = "api" },   -- Herbalist's Gloves
		[9147] = { src = "api" },   -- Earthen Leather Shoulders
		[9148] = { src = "api" },   -- Pilferer's Gloves
		[9149] = { src = "api" },   -- Heavy Earthen Gloves
		[9193] = { src = "api" },   -- Heavy Quiver
		[9194] = { src = "api" },   -- Heavy Leather Ammo Pouch
		[9195] = { src = "api" },   -- Dusky Leather Leggings
		[9196] = { src = "api" },   -- Dusky Leather Armor
		[9197] = { src = "api" },   -- Green Whelp Armor
		[9198] = { src = "api" },   -- Frost Leather Cloak
		[9201] = { src = "api" },   -- Dusky Bracers
		[9202] = { src = "api" },   -- Green Whelp Bracers
		[9206] = { src = "api" },   -- Dusky Belt
		[9207] = { src = "api" },   -- Dusky Boots
		[9208] = { src = "api" },   -- Swift Boots
		[10482] = { src = "api" },   -- Cured Thick Hide
		[10487] = { src = "api" },   -- Thick Armor Kit
		[10490] = { src = "api" },   -- Comfortable Leather Hat
		[10499] = { src = "api" },   -- Nightscape Tunic
		[10507] = { src = "api" },   -- Nightscape Headband
		[10509] = { src = "api" },   -- Turtle Scale Gloves
		[10511] = { src = "api" },   -- Turtle Scale Breastplate
		[10516] = { src = "api" },   -- Nightscape Shoulders
		[10518] = { src = "api" },   -- Turtle Scale Bracers
		[10520] = { src = "api" },   -- Big Voodoo Robe
		[10525] = { src = "api" },   -- Tough Scorpid Breastplate
		[10529] = { src = "api" },   -- Wild Leather Shoulders
		[10531] = { src = "api" },   -- Big Voodoo Mask
		[10533] = { src = "api" },   -- Tough Scorpid Bracers
		[10542] = { src = "api" },   -- Tough Scorpid Gloves
		[10544] = { src = "api" },   -- Wild Leather Vest
		[10546] = { src = "api" },   -- Wild Leather Helmet
		[10548] = { src = "api" },   -- Nightscape Pants
		[10550] = { src = "api" },   -- Nightscape Cloak
		[10552] = { src = "api" },   -- Turtle Scale Helm
		[10554] = { src = "api" },   -- Tough Scorpid Boots
		[10556] = { src = "api" },   -- Turtle Scale Leggings
		[10558] = { src = "api" },   -- Nightscape Boots
		[10560] = { src = "api" },   -- Big Voodoo Pants
		[10562] = { src = "api" },   -- Big Voodoo Cloak
		[10564] = { src = "api" },   -- Tough Scorpid Shoulders
		[10566] = { src = "api" },   -- Wild Leather Boots
		[10568] = { src = "api" },   -- Tough Scorpid Leggings
		[10570] = { src = "api" },   -- Tough Scorpid Helm
		[10572] = { src = "api" },   -- Wild Leather Leggings
		[10574] = { src = "api" },   -- Wild Leather Cloak
		[10619] = { src = "api" },   -- Dragonscale Gauntlets
		[10621] = { src = "api" },   -- Wolfshead Helm
		[10630] = { src = "api" },   -- Gauntlets of the Sea
		[10632] = { src = "api" },   -- Helm of Fire
		[10647] = { src = "api" },   -- Feathered Breastplate
		[10650] = { src = "api" },   -- Dragonscale Breastplate
		[14930] = { src = "api" },   -- Quickdraw Quiver
		[14932] = { src = "api" },   -- Thick Leather Ammo Pouch
		[16650] = { src = "api" },   -- Wildthorn Mail
		[16661] = { src = "api" },   -- Storm Gauntlets
		[16728] = { src = "api" },   -- Helm of the Great Chief
		[16746] = { src = "api" },   -- Invulnerable Mail
		[19047] = { src = "api" },   -- Cured Rugged Hide
		[19048] = { src = "api" },   -- Heavy Scorpid Bracers
		[19049] = { src = "api" },   -- Wicked Leather Gauntlets
		[19050] = { src = "api" },   -- Green Dragonscale Breastplate
		[19051] = { src = "api" },   -- Heavy Scorpid Vest
		[19052] = { src = "api" },   -- Wicked Leather Bracers
		[19053] = { src = "api" },   -- Chimeric Gloves
		[19054] = { src = "api" },   -- Red Dragonscale Breastplate
		[19055] = { src = "api" },   -- Runic Leather Gauntlets
		[19058] = { src = "api" },   -- Rugged Armor Kit
		[19059] = { src = "api" },   -- Volcanic Leggings
		[19060] = { src = "api" },   -- Green Dragonscale Leggings
		[19061] = { src = "api" },   -- Living Shoulders
		[19062] = { src = "api" },   -- Ironfeather Shoulders
		[19063] = { src = "api" },   -- Chimeric Boots
		[19064] = { src = "api" },   -- Heavy Scorpid Gauntlets
		[19065] = { src = "api" },   -- Runic Leather Bracers
		[19066] = { src = "api" },   -- Frostsaber Boots
		[19067] = { src = "api" },   -- Stormshroud Pants
		[19068] = { src = "api" },   -- Warbear Harness
		[19070] = { src = "api" },   -- Heavy Scorpid Belt
		[19071] = { src = "api" },   -- Wicked Leather Headband
		[19072] = { src = "api" },   -- Runic Leather Belt
		[19073] = { src = "api" },   -- Chimeric Leggings
		[19074] = { src = "api" },   -- Frostsaber Leggings
		[19075] = { src = "api" },   -- Heavy Scorpid Leggings
		[19076] = { src = "api" },   -- Volcanic Breastplate
		[19077] = { src = "api" },   -- Blue Dragonscale Breastplate
		[19078] = { src = "api" },   -- Living Leggings
		[19079] = { src = "api" },   -- Stormshroud Armor
		[19080] = { src = "api" },   -- Warbear Woolies
		[19081] = { src = "api" },   -- Chimeric Vest
		[19082] = { src = "api" },   -- Runic Leather Headband
		[19083] = { src = "api" },   -- Wicked Leather Pants
		[19084] = { src = "api" },   -- Devilsaur Gauntlets
		[19085] = { src = "api" },   -- Black Dragonscale Breastplate
		[19086] = { src = "api" },   -- Ironfeather Breastplate
		[19087] = { src = "api" },   -- Frostsaber Gloves
		[19088] = { src = "api" },   -- Heavy Scorpid Helm
		[19089] = { src = "api" },   -- Blue Dragonscale Shoulders
		[19090] = { src = "api" },   -- Stormshroud Shoulders
		[19091] = { src = "api" },   -- Runic Leather Pants
		[19092] = { src = "api" },   -- Wicked Leather Belt
		[19093] = { src = "api" },   -- Onyxia Scale Cloak
		[19094] = { src = "api" },   -- Black Dragonscale Shoulders
		[19095] = { src = "api" },   -- Living Breastplate
		[19097] = { src = "api" },   -- Devilsaur Leggings
		[19098] = { src = "api" },   -- Wicked Leather Armor
		[19100] = { src = "api" },   -- Heavy Scorpid Shoulders
		[19101] = { src = "api" },   -- Volcanic Shoulders
		[19102] = { src = "api" },   -- Runic Leather Armor
		[19103] = { src = "api" },   -- Runic Leather Shoulders
		[19104] = { src = "api" },   -- Frostsaber Tunic
		[19106] = { src = "api" },   -- Onyxia Scale Breastplate
		[19107] = { src = "api" },   -- Black Dragonscale Leggings
		[20648] = { src = "api" },   -- Medium Leather
		[20649] = { src = "api" },   -- Heavy Leather
		[20650] = { src = "api" },   -- Thick Leather
		[20853] = { src = "api" },   -- Corehound Boots
		[20854] = { src = "api" },   -- Molten Helm
		[20855] = { src = "api" },   -- Black Dragonscale Boots
		[21943] = { src = "api" },   -- Gloves of the Greatfather
		[22331] = { src = "api" },   -- Rugged Leather
		[22711] = { src = "api" },   -- Shadowskin Gloves
		[22727] = { src = "api" },   -- Core Armor Kit
		[22815] = { src = "api" },   -- Gordok Ogre Suit
		[22921] = { src = "api" },   -- Girdle of Insight
		[22922] = { src = "api" },   -- Mongoose Boots
		[22923] = { src = "api" },   -- Swift Flight Bracers
		[22926] = { src = "api" },   -- Chromatic Cloak
		[22927] = { src = "api" },   -- Hide of the Wild
		[22928] = { src = "api" },   -- Shifting Cloak
		[23190] = { src = "api" },   -- Heavy Leather Ball
		[23399] = { src = "api" },   -- Barbaric Bracers
		[23628] = { src = "api" },   -- Heavy Timbermaw Belt
		[23629] = { src = "api" },   -- Heavy Timbermaw Boots
		[23703] = { src = "api" },   -- Might of the Timbermaw
		[23704] = { src = "api" },   -- Timbermaw Brawlers
		[23705] = { src = "api" },   -- Dawn Treaders
		[23706] = { src = "api" },   -- Golden Mantle of the Dawn
		[23707] = { src = "api" },   -- Lava Belt
		[23708] = { src = "api" },   -- Chromatic Gauntlets
		[23709] = { src = "api" },   -- Corehound Belt
		[23710] = { src = "api" },   -- Molten Belt
		[24121] = { src = "api" },   -- Primal Batskin Jerkin
		[24122] = { src = "api" },   -- Primal Batskin Gloves
		[24123] = { src = "api" },   -- Primal Batskin Bracers
		[24124] = { src = "api" },   -- Blood Tiger Breastplate
		[24125] = { src = "api" },   -- Blood Tiger Shoulders
		[24654] = { src = "api" },   -- Blue Dragonscale Leggings
		[24655] = { src = "api" },   -- Green Dragonscale Gauntlets
		[24703] = { src = "api" },   -- Dreamscale Breastplate
		[24846] = { src = "api" },   -- Spitfire Bracers
		[24847] = { src = "api" },   -- Spitfire Gauntlets
		[24848] = { src = "api" },   -- Spitfire Breastplate
		[24849] = { src = "api" },   -- Sandstalker Bracers
		[24850] = { src = "api" },   -- Sandstalker Gauntlets
		[24851] = { src = "api" },   -- Sandstalker Breastplate
		[24940] = { src = "api" },   -- Black Whelp Tunic
		[26279] = { src = "api" },   -- Stormshroud Gloves
		[28219] = { src = "api" },   -- Polar Tunic
		[28220] = { src = "api" },   -- Polar Gloves
		[28221] = { src = "api" },   -- Polar Bracers
		[28222] = { src = "api" },   -- Icy Scale Breastplate
		[28223] = { src = "api" },   -- Icy Scale Gauntlets
		[28224] = { src = "api" },   -- Icy Scale Bracers
		[28472] = { src = "api" },   -- Bramblewood Helm
		[28473] = { src = "api" },   -- Bramblewood Boots
		[28474] = { src = "api" },   -- Bramblewood Belt
		[44953] = { src = "api" },   -- Winter Boots
		[429354] = { src = "api" },   -- Void-Touched Leather Gloves
		[429869] = { src = "api" },   -- Void-Touched Leather Gauntlets
		[435819] = { src = "api" },   -- Faintly Glowing Leather
		[435904] = { src = "api" },   -- Glowing Gneuro-Linked Cowl
		[435949] = { src = "api" },   -- Glowing Hyperconductive Scale Coif
		[435951] = { src = "api" },   -- Gneuro-Conductive Channeler's Hood
		[435953] = { src = "api" },   -- Rad-Resistant Scale Hood
		[439105] = { src = "api" },   -- Big Voodoo Mask
		[439108] = { src = "api" },   -- Big Voodoo Robe
		[439110] = { src = "api" },   -- Guardian Leather Bracers
		[439112] = { src = "api" },   -- Guardian Belt
		[439114] = { src = "api" },   -- Guardian Pants
		[439116] = { src = "api" },   -- Turtle Scale Breastplate
		[439118] = { src = "api" },   -- Turtle Scale Gloves
		[446183] = { src = "api" },   -- Paranoia Mantle
		[446185] = { src = "api" },   -- Shrieking Spaulders
		[446186] = { src = "api" },   -- Cacophonous Chain Shoulderguards
		[446189] = { src = "api" },   -- Shoulderpads of Obsession
		[446190] = { src = "api" },   -- Wailing Chain Mantle
		[446192] = { src = "api" },   -- Membrane of Dark Neurosis
		[451706] = { src = "api" },   -- Screaming Chain Pauldrons
		[461645] = { src = "api" },   -- Honed Blue Dragonscale Shoulders
		[461649] = { src = "api" },   -- Living Green Dragonscale Leggings
		[461653] = { src = "api" },   -- Brilliant Chromatic Cloak
		[461655] = { src = "api" },   -- Hardened Black Dragonscale Breastplate
		[461657] = { src = "api" },   -- Hardened Black Dragonscale Leggings
		[461659] = { src = "api" },   -- Hardened Black Dragonscale Shoulders
		[461661] = { src = "api" },   -- Masterwork Volcanic Breastplate
		[461663] = { src = "api" },   -- Masterwork Volcanic Shoulders
		[461665] = { src = "api" },   -- Masterwork Volcanic Leggings
		[461673] = { src = "api" },   -- Honed Blue Dragonscale Breastplate
		[461677] = { src = "api" },   -- Living Green Dragonscale Gauntlets
		[461690] = { src = "api" },   -- Mastercrafted Shifting Cloak
		[461692] = { src = "api" },   -- Synthetic Gordok Ogre Suit
		[461706] = { src = "api" },   -- Swift Flight Vambraces
		[461720] = { src = "api" },   -- Living Green Dragonscale Breastplate
		[461722] = { src = "api" },   -- Devilcore Gauntlets
		[461724] = { src = "api" },   -- Devilcore Leggings
		[461754] = { src = "api" },   -- Girdle of Arcane Insight
		[462227] = { src = "api" },   -- Honed Blue Dragonscale Leggings
		[1213513] = { src = "api" },   -- Glowing Chitin Armor Kit
		[1213519] = { src = "api" },   -- Sharpened Chitin Armor Kit
		[1213521] = { src = "api" },   -- Razorbramble Cowl
		[1213523] = { src = "api" },   -- Razorbramble Shoulderpads
		[1213525] = { src = "api" },   -- Razorbramble Leathers
		[1213717] = { src = "api" },   -- Sandstalker Bracers
		[1213720] = { src = "api" },   -- Sandstalker Gauntlets
		[1213723] = { src = "api" },   -- Sandstalker Breastplate
		[1213726] = { src = "api" },   -- Spitfire Bracers
		[1213728] = { src = "api" },   -- Spitfire Gauntlets
		[1213731] = { src = "api" },   -- Spitfire Breastplate
		[1213734] = { src = "api" },   -- Bramblewood Belt
		[1213736] = { src = "api" },   -- Bramblewood Boots
		[1213738] = { src = "api" },   -- Bramblewood Helm
		[1213751] = { src = "api" },   -- Dreamscale Breastplate
		[1214303] = { src = "api" },   -- Dreamscale Kilt
		[1223774] = { src = "api" },   -- Icy Scale Breastplate
		[1223776] = { src = "api" },   -- Icy Scale Gauntlets
		[1223778] = { src = "api" },   -- Icy Scale Bracers
		[1223780] = { src = "api" },   -- Polar Tunic
		[1223782] = { src = "api" },   -- Polar Gloves
		[1223784] = { src = "api" },   -- Polar Bracers
		[1224615] = { src = "api" },   -- Scarlet Infiltrator's Bandana
		[1224616] = { src = "api" },   -- Scarlet Infiltrator's Shoulderpads
		[1224617] = { src = "api" },   -- Scarlet Infiltrator's Vest
		[1224618] = { src = "api" },   -- Scarlet Infiltrator's Bracers
		[1224619] = { src = "api" },   -- Scarlet Infiltrator's Gloves
		[1224620] = { src = "api" },   -- Scarlet Infiltrator's Belt
		[1224621] = { src = "api" },   -- Scarlet Infiltrator's Trousers
		[1224622] = { src = "api" },   -- Scarlet Infiltrator's Shoes
		[1224623] = { src = "api" },   -- Scarlet Huntsman's Coif
		[1224624] = { src = "api" },   -- Scarlet Huntsman's Pauldrons
		[1224625] = { src = "api" },   -- Scarlet Huntsman's Chain
		[1224626] = { src = "api" },   -- Scarlet Huntsman's Wristguards
		[1224627] = { src = "api" },   -- Scarlet Huntsman's Handguards
		[1224628] = { src = "api" },   -- Scarlet Huntsman's Clasp
		[1224629] = { src = "api" },   -- Scarlet Huntsman's Legguards
		[1224630] = { src = "api" },   -- Scarlet Huntsman's Boots
		[1226689] = { src = "api" },   -- Scarlet Quiver
		[1226690] = { src = "api" },   -- Scarlet Ammo Pouch
		[1229432] = { src = "api" },   -- Camp Tent
		[1254965] = { src = "api" },   -- Forceful Rugged Armor Kit
		[1254966] = { src = "api" },   -- Mystic Rugged Armor Kit
		[1254967] = { src = "api" },   -- Pristine Scorpid Leggings
		[1254968] = { src = "api" },   -- Black Dragonscale Helm
		[1254969] = { src = "api" },   -- Blue Dragonscale Helm
		[1254970] = { src = "api" },   -- Red Dragonscale Leggings
		[1254971] = { src = "api" },   -- Charged Scorpid Boots
		[1254972] = { src = "api" },   -- Supple Scorpid Sabatons
		[1254973] = { src = "api" },   -- Charged Scorpid Leggings
		[1254974] = { src = "api" },   -- Supple Scorpid Vest
		[1254975] = { src = "api" },   -- Charged Scorpid Vest
		[1254976] = { src = "api" },   -- Supple Scorpid Helm
		[1254977] = { src = "api" },   -- Charged Scorpid Gauntlets
		[1254978] = { src = "api" },   -- Supple Scorpid Belt
		[1254979] = { src = "api" },   -- Heavy Scorpid Boots
		[1254980] = { src = "api" },   -- Charged Scorpid Bracers
		[1254981] = { src = "api" },   -- Supple Scorpid Shoulders
		[1254982] = { src = "api" },   -- Mender's Mail Belt
		[1254983] = { src = "api" },   -- Skirmisher's Mail Belt
		[1254984] = { src = "api" },   -- Skycaller's Mail Belt
		[1254985] = { src = "api" },   -- Stalker's Mail Belt
		[1254986] = { src = "api" },   -- Mender's Mail Gauntlets
		[1254987] = { src = "api" },   -- Skirmisher's Mail Gauntlets
		[1254988] = { src = "api" },   -- Skycaller's Mail Gauntlets
		[1254989] = { src = "api" },   -- Stalker's Mail Gauntlets
		[1254990] = { src = "api" },   -- Charged Scorpid Shoulders
		[1254991] = { src = "api" },   -- Supple Scorpid Bracers
		[1254992] = { src = "api" },   -- Charged Scorpid Helm
		[1254993] = { src = "api" },   -- Supple Scorpid Leggings
		[1254994] = { src = "api" },   -- Mender's Mail Sabatons
		[1254995] = { src = "api" },   -- Skirmisher's Mail Sabatons
		[1254996] = { src = "api" },   -- Skycaller's Mail Sabatons
		[1254997] = { src = "api" },   -- Stalker's Mail Sabatons
		[1254998] = { src = "api" },   -- Charged Scorpid Belt
		[1254999] = { src = "api" },   -- Supple Scorpid Boots
		[1255000] = { src = "api" },   -- Mender's Mail Bracers
		[1255001] = { src = "api" },   -- Skirmisher's Mail Bracers
		[1255002] = { src = "api" },   -- Skycaller's Mail Bracers
		[1255003] = { src = "api" },   -- Stalker's Mail Bracers
		[1255004] = { src = "api" },   -- Mender's Mail Shoulders
		[1255005] = { src = "api" },   -- Skirmisher's Mail Shoulders
		[1255006] = { src = "api" },   -- Skycaller's Mail Shoulders
		[1255007] = { src = "api" },   -- Stalker's Mail Shoulders
		[1255008] = { src = "api" },   -- Mender's Mail Boots
		[1255009] = { src = "api" },   -- Skirmisher's Mail Boots
		[1255010] = { src = "api" },   -- Skycaller's Mail Boots
		[1255011] = { src = "api" },   -- Stalker's Mail Boots
		[1255012] = { src = "api" },   -- Ironfeather Leggings
		[1255013] = { src = "api" },   -- Warbear Helm
		[1255014] = { src = "api" },   -- Timbermaw Tunic
		[1255015] = { src = "api" },   -- Dawn Armor
		[1255016] = { src = "api" },   -- Living Crown
		[1255017] = { src = "api" },   -- Blue Suede Hat
		[1255018] = { src = "api" },   -- Tooled Leather Pants
		[1255019] = { src = "api" },   -- Blue Suede Bracers
		[1255020] = { src = "api" },   -- Tooled Leather Epaulets
		[1255021] = { src = "api" },   -- Blue Suede Belt
		[1255022] = { src = "api" },   -- Tooled Leather Bracers
		[1255023] = { src = "api" },   -- Wicked Leather Shoulders
		[1255024] = { src = "api" },   -- Blue Suede Armor
		[1255025] = { src = "api" },   -- Tooled Leather Crown
		[1255026] = { src = "api" },   -- Blue Suede Shoulders
		[1255027] = { src = "api" },   -- Tooled Leather Gauntlets
		[1255028] = { src = "api" },   -- Wicked Leather Boots
		[1255029] = { src = "api" },   -- Blue Suede Pants
		[1255030] = { src = "api" },   -- Tooled Leather Armor
		[1255031] = { src = "api" },   -- Mender's Leather Waistguard
		[1255032] = { src = "api" },   -- Skycaller's Leather Waistguard
		[1255033] = { src = "api" },   -- Warden's Leather Waistguard
		[1255034] = { src = "api" },   -- Skulker's Leather Waistguard
		[1255035] = { src = "api" },   -- Prowler's Leather Waistguard
		[1255036] = { src = "api" },   -- Mender's Leather Gauntlets
		[1255037] = { src = "api" },   -- Skycaller's Leather Gauntlets
		[1255038] = { src = "api" },   -- Warden's Leather Gauntlets
		[1255039] = { src = "api" },   -- Skulker's Leather Gauntlets
		[1255040] = { src = "api" },   -- Prowler's Leather Gauntlets
		[1255041] = { src = "api" },   -- Blue Suede Gloves
		[1255042] = { src = "api" },   -- Tooled Leather Boots
		[1255043] = { src = "api" },   -- Mender's Leather Boots
		[1255044] = { src = "api" },   -- Skycaller's Leather Boots
		[1255045] = { src = "api" },   -- Warden's Leather Boots
		[1255046] = { src = "api" },   -- Skulker's Leather Boots
		[1255047] = { src = "api" },   -- Prowler's Leather Boots
		[1255048] = { src = "api" },   -- Blue Suede Shoes
		[1255049] = { src = "api" },   -- Tooled Leather Belt
		[1255050] = { src = "api" },   -- Mender's Leather Bracers
		[1255051] = { src = "api" },   -- Skycaller's Leather Bracers
		[1255052] = { src = "api" },   -- Warden's Leather Bracers
		[1255053] = { src = "api" },   -- Skulker's Leather Bracers
		[1255054] = { src = "api" },   -- Prowler's Leather Bracers
		[1255055] = { src = "api" },   -- Mender's Leather Shoulders
		[1255056] = { src = "api" },   -- Skycaller's Leather Shoulders
		[1255057] = { src = "api" },   -- Warden's Leather Shoulders
		[1255058] = { src = "api" },   -- Skulker's Leather Shoulders
		[1255059] = { src = "api" },   -- Prowler's Leather Shoulders
		[1255060] = { src = "api" },   -- Mender's Leather Shoes
		[1255061] = { src = "api" },   -- Skycaller's Leather Shoes
		[1255062] = { src = "api" },   -- Warden's Leather Shoes
		[1255063] = { src = "api" },   -- Skulker's Leather Shoes
		[1255064] = { src = "api" },   -- Prowler's Leather Shoes
		[1255065] = { src = "api" },   -- Mender's Leather Gloves
		[1255066] = { src = "api" },   -- Skycaller's Leather Gloves
		[1255067] = { src = "api" },   -- Skirmisher's Leather Gloves
		[1255068] = { src = "api" },   -- Warden's Leather Gloves
		[1255069] = { src = "api" },   -- Stalker's Leather Gloves
		[1255070] = { src = "api" },   -- Skulker's Leather Gloves
		[1255071] = { src = "api" },   -- Prowler's Leather Gloves
		[1255073] = { src = "api" },   -- Forceful Thick Armor Kit
		[1255074] = { src = "api" },   -- Mystic Thick Armor Kit
		[1255075] = { src = "api" },   -- Mender's Leather Belt
		[1255076] = { src = "api" },   -- Skycaller's Leather Belt
		[1255077] = { src = "api" },   -- Skirmisher's Leather Belt
		[1255078] = { src = "api" },   -- Warden's Leather Belt
		[1255079] = { src = "api" },   -- Stalker's Leather Belt
		[1255080] = { src = "api" },   -- Skulker's Leather Belt
		[1255081] = { src = "api" },   -- Prowler's Leather Belt
		[1255082] = { src = "api" },   -- Wisdom's Leather Leggings
		[1255083] = { src = "api" },   -- Stormrider's Leather Kilt
		[1255084] = { src = "api" },   -- Totemic Leather Leggings
		[1255085] = { src = "api" },   -- Defender's Leather Kilt
		[1255086] = { src = "api" },   -- Trapper's Leather Legguards
		[1255087] = { src = "api" },   -- Brawler's Leather Legguards
		[1255088] = { src = "api" },   -- Wisdom's Leather Helm
		[1255089] = { src = "api" },   -- Stormrider's Leather Helm
		[1255090] = { src = "api" },   -- Totemic Leather Helm
		[1255091] = { src = "api" },   -- Defender's Leather Helm
		[1255092] = { src = "api" },   -- Trapper's Leather Helm
		[1255093] = { src = "api" },   -- Brawler's Leather Helm
		[1255095] = { src = "api" },   -- Forceful Heavy Armor Kit
		[1255096] = { src = "api" },   -- Mystic Heavy Armor Kit
		[1255097] = { src = "api" },   -- Wisdom's Leather Tunic
		[1255098] = { src = "api" },   -- Stormrider's Leather Tunic
		[1255099] = { src = "api" },   -- Totemic Leather Tunic
		[1255100] = { src = "api" },   -- Defender's Leather Tunic
		[1255101] = { src = "api" },   -- Trapper's Leather Tunic
		[1255102] = { src = "api" },   -- Brawler's Leather Tunic
		[1255103] = { src = "api" },   -- Hillman's Leather Boots
		[1255104] = { src = "api" },   -- Wisdom's Leather Hood
		[1255105] = { src = "api" },   -- Stormrider's Leather Hood
		[1255106] = { src = "api" },   -- Totemic Leather Hood
		[1255107] = { src = "api" },   -- Defender's Leather Hood
		[1255108] = { src = "api" },   -- Trapper's Leather Hood
		[1255109] = { src = "api" },   -- Brawler's Leather Hood
		[1255110] = { src = "api" },   -- Wisdom's Leather Pants
		[1255111] = { src = "api" },   -- Stormrider's Leather Pants
		[1255112] = { src = "api" },   -- Totemic Leather Pants
		[1255113] = { src = "api" },   -- Defender's Leather Pants
		[1255114] = { src = "api" },   -- Trapper's Leather Pants
		[1255115] = { src = "api" },   -- Brawler's Leather Pants
		[1255116] = { src = "api" },   -- Wisdom's Leather Boots
		[1255117] = { src = "api" },   -- Stormrider's Leather Boots
		[1255118] = { src = "api" },   -- Totemic Leather Boots
		[1255119] = { src = "api" },   -- Defender's Leather Boots
		[1255120] = { src = "api" },   -- Trapper's Leather Boots
		[1255121] = { src = "api" },   -- Brawler's Leather Boots
		[1255123] = { src = "api" },   -- Forceful Medium Armor Kit
		[1255124] = { src = "api" },   -- Mystic Medium Armor Kit
		[1255125] = { src = "api" },   -- Wisdom's Leather Gloves
		[1255126] = { src = "api" },   -- Stormrider's Leather Gloves
		[1255127] = { src = "api" },   -- Totemic Leather Gloves
		[1255128] = { src = "api" },   -- Defender's Leather Gloves
		[1255129] = { src = "api" },   -- Trapper's Leather Gloves
		[1255130] = { src = "api" },   -- Brawler's Leather Gloves
		[1255131] = { src = "api" },   -- Wisdom's Leather Armor
		[1255132] = { src = "api" },   -- Stormrider's Leather Armor
		[1255133] = { src = "api" },   -- Totemic Leather Armor
		[1255134] = { src = "api" },   -- Defender's Leather Armor
		[1255135] = { src = "api" },   -- Trapper's Leather Armor
		[1255136] = { src = "api" },   -- Brawler's Leather Armor
		[1255137] = { src = "api" },   -- Wisdom's Leather Belt
		[1255138] = { src = "api" },   -- Stormrider's Leather Belt
		[1255139] = { src = "api" },   -- Totemic Leather Belt
		[1255140] = { src = "api" },   -- Defender's Leather Belt
		[1255141] = { src = "api" },   -- Trapper's Leather Belt
		[1255142] = { src = "api" },   -- Brawler's Leather Belt
		[1255143] = { src = "api" },   -- Moonglow Boots
		[1255144] = { src = "api" },   -- Murloc Scale Shoes
		[1255145] = { src = "api" },   -- Dark Leather Boots
		[1255146] = { src = "api" },   -- Black Whelp Slippers
		[1263031] = { src = "api" },   -- Tanning Rack
		[1263079] = { src = "api" },   -- Sewing Machine
		[1292920] = { src = "api" },   -- Grovekeeper Trousers
		[1292921] = { src = "api" },   -- Grovekeeper Grips
		[1292923] = { src = "api" },   -- Grovekeeper Shoulderpads
		[1292924] = { src = "api" },   -- Grovekeeper Stompers
		[1292925] = { src = "api" },   -- Grovekeeper Kilt
		[1292926] = { src = "api" },   -- Grovekeeper Mitts
		[1292927] = { src = "api" },   -- Grovekeeper Mantle
		[1292928] = { src = "api" },   -- Grovekeeper Sandals
		[1292929] = { src = "api" },   -- Grovekeeper Legguards
		[1292930] = { src = "api" },   -- Grovekeeper Handguards
		[1292931] = { src = "api" },   -- Grovekeeper Pauldrons
		[1292932] = { src = "api" },   -- Grovekeeper Boots
		[1292933] = { src = "api" },   -- Grovekeeper Leggings
		[1292934] = { src = "api" },   -- Grovekeeper Gauntlets
		[1292935] = { src = "api" },   -- Grovekeeper Spaulders
		[1292936] = { src = "api" },   -- Grovekeeper Treads
		[1292937] = { src = "api" },   -- Wildstalker's Legguards
		[1292938] = { src = "api" },   -- Wildstalker's Gauntlets
		[1292939] = { src = "api" },   -- Wildstalker's Spaulders
		[1292940] = { src = "api" },   -- Wildstalker's Greaves
		[1292965] = { src = "api" },   -- Grimstitch Pants
		[1292966] = { src = "api" },   -- Grimstitch Gloves
		[1292967] = { src = "api" },   -- Grimstitch Spaulders
		[1292968] = { src = "api" },   -- Grimstitch Boots
		[1292969] = { src = "api" },   -- Spiritcaller Leggings
		[1292970] = { src = "api" },   -- Spiritcaller Grips
		[1292971] = { src = "api" },   -- Spiritcaller Spaulders
		[1292972] = { src = "api" },   -- Spiritcaller Treads
		[1292973] = { src = "api" },   -- Spiritcaller Pants
		[1292974] = { src = "api" },   -- Spiritcaller Gauntlets
		[1292975] = { src = "api" },   -- Spiritcaller Epaulets
		[1292976] = { src = "api" },   -- Spiritcaller Greaves
		[1294289] = { src = "api" },   -- Centaur Hoofwarmers
		[1297126] = { src = "api" },   -- Bileblister Claws
		[1297127] = { src = "api" },   -- Bileblister Girdle
		[1297128] = { src = "api" },   -- Bileblister Boots
		[1297129] = { src = "api" },   -- Hivethrasher's Claws
		[1297130] = { src = "api" },   -- Hivethrasher's Girdle
		[1297131] = { src = "api" },   -- Hivethrasher's Boots
		[1297132] = { src = "api" },   -- Scalegut Clenchers
		[1297133] = { src = "api" },   -- Scalegut Belt
		[1297134] = { src = "api" },   -- Scalegut Treaders
		[1297135] = { src = "api" },   -- Broodwatcher's Clenchers
		[1297136] = { src = "api" },   -- Broodwatcher's Belt
		[1297137] = { src = "api" },   -- Broodwatcher's Treaders
		[1299914] = { src = "api" },   -- Spiritcaller Kilt
		[1299915] = { src = "api" },   -- Spiritcaller Gloves
		[1299916] = { src = "api" },   -- Spiritcaller Mantle
		[1299917] = { src = "api" },   -- Spiritcaller Boots
		[1301427] = { src = "api" },   -- Cloudy Gustwoven Harness
		[1301428] = { src = "api" },   -- Cloudy Gustwoven Bracers
		[1301429] = { src = "api" },   -- Cloudy Gustwoven Gloves
		[1301430] = { src = "api" },   -- Cloudy Gustwoven Belt
		[1301431] = { src = "api" },   -- Cloudy Gustwoven Trousers
		[1301432] = { src = "api" },   -- Cloudy Gustwoven Boots
		[1301433] = { src = "api" },   -- Cloudy Windraveled Jerkin
		[1301434] = { src = "api" },   -- Cloudy Windraveled Armguards
		[1301435] = { src = "api" },   -- Cloudy Windraveled Mitts
		[1301436] = { src = "api" },   -- Cloudy Windraveled Strap
		[1301437] = { src = "api" },   -- Cloudy Windraveled Pants
		[1301438] = { src = "api" },   -- Cloudy Windraveled Footwraps
		[1301451] = { src = "api" },   -- Azure Gustwoven Harness
		[1301452] = { src = "api" },   -- Azure Gustwoven Bracers
		[1301453] = { src = "api" },   -- Azure Gustwoven Gloves
		[1301454] = { src = "api" },   -- Azure Gustwoven Belt
		[1301455] = { src = "api" },   -- Azure Gustwoven Trousers
		[1301456] = { src = "api" },   -- Azure Gustwoven Boots
		[1301457] = { src = "api" },   -- Azure Windraveled Jerkin
		[1301458] = { src = "api" },   -- Azure Windraveled Armguards
		[1301459] = { src = "api" },   -- Azure Windraveled Mitts
		[1301460] = { src = "api" },   -- Azure Windraveled Strap
		[1301461] = { src = "api" },   -- Azure Windraveled Pants
		[1301462] = { src = "api" },   -- Azure Windraveled Footwraps
		[1301528] = { src = "api" },   -- Cloudy Gustwoven Hood
		[1301529] = { src = "api" },   -- Cloudy Gustwoven Spaulders
		[1301530] = { src = "api" },   -- Cloudy Windraveled Cover
		[1301531] = { src = "api" },   -- Cloudy Windraveled Drapes
		[1301536] = { src = "api" },   -- Azure Gustwoven Hood
		[1301537] = { src = "api" },   -- Azure Gustwoven Spaulders
		[1301538] = { src = "api" },   -- Azure Windraveled Cover
		[1301539] = { src = "api" },   -- Azure Windraveled Drapes
		[1302604] = { src = "api" },   -- Light Leather Reagent Bag
		[1306526] = { src = "api" },   -- Elderwild Waistcord
		[1306527] = { src = "api" },   -- Outlaw's Collar
		[1306528] = { src = "api" },   -- Elderwild Pants
		[1306529] = { src = "api" },   -- Eternity Pauldrons
		[1306530] = { src = "api" },   -- Tranquil Wristguards
		[1306531] = { src = "api" },   -- Mourning Handguards
		[1306532] = { src = "api" },   -- Wild Leather Armor Kit
	},
})
-- @content-end
