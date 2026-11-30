-- Badges/Provider.lua (M3.3, ui-style §6 and §7.1): the texture, coordinates and label of a rank, a seal and a category,
-- the layer stack of a celebration emblem, the high contrast variant, the switches (ADR 0017), and that every texture
-- the provider can answer exists in Media/ with the size it says. The pictures themselves (dots, pips, differences in
-- greyscale) are checked by tools/check_badges.py.

local function B() return NS.Badges end
local function on() before_boot(function(M) M.features = { ui = true } end) end
local function file(path) return "Interface\\AddOns\\AzerothPrestige\\Media\\" .. path end

-- width and height of a TGA or PNG header
local function sizeOf(data)
	if data:sub(2, 4) == "PNG" then
		local function number(at)
			local a, b, c, d = data:byte(at, at + 3)
			return ((a * 256 + b) * 256 + c) * 256 + d
		end
		return number(17), number(21)
	end
	return data:byte(13) + 256 * data:byte(14), data:byte(15) + 256 * data:byte(16)
end

describe("with the switches off", function()
	before_boot(function(M) M.features = { ui = false, celebrations = false } end)

	it("answers OFF to everything (ADR 0017)", function()
		eq(NS.Features.ui, false)
		falsy(B().Enabled())
		for _, call in ipairs({ function() return B().Rank(1) end, function() return B().Seal("LEGEND") end,
			function() return B().Category("VAN") end, function() return B().Emblem("VAN", 1) end,
			function() return B().AllTextures() end }) do
			local result, why = call()
			eq(result, nil)
			eq(why, "OFF")
		end
	end)

	it("answers with the switch of either the window or the celebrations", function()
		NS.Features.celebrations = true
		notNil(B().Rank(1))
		NS.Features.celebrations = false
		NS.Features.ui = true
		notNil(B().Rank(1))
		NS.Features.ui = false
		eq(B().Rank(1), nil)
	end)
end)

describe("the badge of a rank", function()
	on()

	it("gives the texture, the whole texture as coordinates and the label", function()
		local wood = B().Rank(1)
		eq(wood.texture, file("Badges\\rank_wood_iv.tga"))
		deepEq(wood.coords, { 0, 1, 0, 1 })
		eq(wood.pixels, 64)
		eq(wood.label, "Wood IV")
		eq(wood.name, "Wood")
		eq(wood.rank, "WOOD")
		eq(wood.step, 1)
		eq(wood.division, "IV")
		eq(wood.pips, 1)
		eq(wood.numeral, 4)
		eq(wood.apex, false)
		eq(wood.family, "FORGE")
		eq(wood.familyName, "Forge Origins")
		eq(wood.dot, "family-forge")
		eq(wood.highContrast, false)
	end)

	it("follows Ladder.StepInfo for every step", function()
		for step = 1, NS.Ladder.STEPS do
			local _, divisionIndex, id, family = NS.Ladder.StepInfo(step)
			local badge = B().Rank(step)
			eq(badge.rank, id)
			eq(badge.family, family)
			eq(badge.pips, divisionIndex, "IV is 1 pip, I is 4")
			eq(badge.numeral, 5 - divisionIndex, "IV is the numeral 4")
			eq(badge.division, NS.Ladder.DIVISIONS[divisionIndex])
			eq(badge.texture, file("Badges\\rank_" .. id:lower() .. "_" .. badge.division:lower() .. ".tga"))
		end
		local top = B().Rank(104)
		eq(top.label, "Dragonite I")
		eq(top.pips, 4)
		eq(top.numeral, 1)
		eq(B().Rank(55).label, "Dark Iron II")
		eq(B().Rank(55).texture, file("Badges\\rank_dark_iron_ii.tga"))
	end)

	it("uses the 16 px file up to 16 points and the large one above", function()
		eq(B().Rank(38, { size = 14 }).texture, file("Badges\\rank_gold_iii_16.tga"))
		eq(B().Rank(38, { size = 16 }).pixels, 16)
		eq(B().Rank(38, { size = 17 }).texture, file("Badges\\rank_gold_iii.tga"))
		eq(B().Rank(38, { size = 96 }).pixels, 64)
		eq(B().Rank(38, "big").pixels, 64, "options that are no table are ignored")
		eq(B().Rank(38, { size = "14" }).pixels, 64)
	end)

	it("has a high contrast variant at both sizes", function()
		local large = B().Rank(1, { highContrast = true })
		eq(large.texture, file("Badges\\rank_wood_iv_hc.tga"))
		eq(large.highContrast, true)
		eq(B().Rank(1, { highContrast = true, size = 14 }).texture, file("Badges\\rank_wood_iv_16_hc.tga"))
		eq(B().Rank(1, { highContrast = 1 }).highContrast, false)
	end)

	it("knows the apex ranks, without division or pips", function()
		for _, apex in ipairs(NS.Ladder.APEX) do
			local badge = B().Rank(apex.id)
			eq(badge.apex, true)
			eq(badge.pips, 0)
			eq(badge.division, nil)
			eq(badge.numeral, nil)
			eq(badge.label, apex.name)
			eq(badge.family, "ASCENSION")
			eq(badge.dot, "family-ascension")
			eq(badge.pixels, apex.id == "LEGEND" and 128 or 64)
		end
		eq(B().Rank("LEGEND").texture, file("Badges\\apex_legend.tga"))
		eq(B().Rank("LEGEND", { size = 14 }).texture, file("Badges\\apex_legend_16.tga"))
		eq(B().Rank("LEGEND", { size = 14 }).pixels, 16)
		eq(B().Rank("CHALLENGER", { highContrast = true }).texture, file("Badges\\apex_challenger_hc.tga"))
	end)

	it("answers a code for a wrong rank, never an error", function()
		for _, bad in ipairs({ 0, 105, 1.5, -1 }) do
			local result, why = B().Rank(bad)
			eq(result, nil)
			eq(why, "BAD_STEP", tostring(bad))
		end
		for _, bad in ipairs({ "WOOD", "legend", "", true, {} }) do
			local result, why = B().Rank(bad)
			eq(result, nil)
			eq(why, "BAD_APEX", tostring(bad))
		end
		eq(select(2, B().Rank(nil)), "BAD_APEX")
	end)

	it("answers a colour token every theme has", function()
		for step = 1, NS.Ladder.STEPS, 4 do
			local token = B().Rank(step).dot
			for id, theme in pairs(NS.Theme.themes) do notNil(theme[token], id .. " " .. token) end
		end
	end)
end)

describe("in Italian", function()
	before_boot(function(M)
		M.player.locale = "itIT"
		M.features = { ui = true }
	end)

	it("keeps the rank names and translates the family", function()
		local badge = B().Rank(33)
		eq(badge.label, "Silver IV")
		eq(badge.familyName, "Metalli Nobili e Arcani")
		eq(B().Rank("TITAN").familyName, "Ascensione Eterna")
		eq(B().Seal("LEGEND").label, "Ex-Legend")
	end)
end)

describe("seals and category emblems", function()
	on()

	it("give the historic seal of every apex rank, 32 px", function()
		for _, apex in ipairs(NS.Ladder.APEX) do
			local seal = B().Seal(apex.id)
			eq(seal.texture, file("Badges\\seal_" .. apex.id:lower() .. ".tga"))
			eq(seal.pixels, 32)
			eq(seal.label, "Ex-" .. apex.name)
		end
		eq(B().Seal("TITAN", { highContrast = true }).texture, file("Badges\\seal_titan_hc.tga"))
		for _, bad in ipairs({ "GOLD", 1 }) do eq(select(2, B().Seal(bad)), "BAD_APEX") end
	end)

	it("give the emblem of the 8 categories and of the Global", function()
		for _, id in ipairs(NS.Ladder.CATEGORIES) do
			local emblem = B().Category(id)
			eq(emblem.texture, file("Badges\\cat_" .. id:lower() .. ".tga"))
			eq(emblem.label, NS.Ladder.CATEGORY_NAMES[id])
			eq(emblem.category, id)
		end
		eq(B().Category("GLOBAL").label, "Global")
		eq(B().Category("DEL", { size = 16, highContrast = true }).texture, file("Badges\\cat_del_16_hc.tga"))
		for _, bad in ipairs({ "del", "NONE", 1 }) do eq(select(2, B().Category(bad)), "BAD_CATEGORY") end
	end)
end)

describe("the celebration emblem", function()
	on()

	it("stacks ring, material frame, category symbol and numeral, from the bottom up", function()
		local emblem = B().Emblem("DEL", 38)
		eq(emblem.label, "Gold III")
		eq(emblem.categoryName, "Delver")
		local ids, orders, paths = {}, {}, {}
		for i, layer in ipairs(emblem.layers) do
			ids[i], orders[i], paths[i] = layer.id, layer.order, layer.texture
			eq(layer.pixels, 256)
			deepEq(layer.coords, { 0, 1, 0, 1 })
		end
		deepEq(ids, { "ring", "frame", "symbol", "numeral" })
		deepEq(orders, { 4, 5, 6, 7 })
		deepEq(paths, { file("Emblem\\ring_noble.png"), file("Emblem\\frame_gold.png"),
			file("Emblem\\symbol_del.png"), file("Emblem\\numeral_3.png") })
		eq(emblem.layers[1].tint, "family-noble", "the ring is white, tinted by the family token")
		for i = 2, 4 do eq(emblem.layers[i].tint, nil) end
	end)

	it("shows the numeral of the division and none for an apex", function()
		eq(B().Emblem("VAN", 1).layers[4].texture, file("Emblem\\numeral_4.png"), "Wood IV")
		eq(B().Emblem("VAN", 4).layers[4].texture, file("Emblem\\numeral_1.png"), "Wood I")
		local apex = B().Emblem("GLOBAL", "LEGEND")
		eq(#apex.layers, 3)
		eq(apex.layers[1].texture, file("Emblem\\ring_ascension.png"))
		eq(apex.layers[2].texture, file("Emblem\\frame_legend.png"))
		eq(apex.layers[3].texture, file("Emblem\\symbol_global.png"))
	end)

	it("keeps the same layers in high contrast", function()
		local plain, contrast = B().Emblem("ART", 90), B().Emblem("ART", 90, { highContrast = true })
		eq(contrast.highContrast, true)
		deepEq(contrast.layers, plain.layers)
	end)

	it("answers a code for a wrong input", function()
		eq(select(2, B().Emblem("X", 1)), "BAD_CATEGORY")
		eq(select(2, B().Emblem("VAN", 0)), "BAD_STEP")
		eq(select(2, B().Emblem("VAN", "GOLD")), "BAD_APEX")
	end)
end)

describe("every texture", function()
	on()

	it("of every step, apex, seal, category and emblem layer exists with the size the provider says", function()
		local all = B().AllTextures()
		local wrong, extensions = {}, {}
		for _, entry in ipairs(all) do
			local data = T.media(entry.path)
			if not data then
				wrong[#wrong + 1] = entry.path .. " is missing"
			else
				local w, h = sizeOf(data)
				if w ~= entry.pixels or h ~= entry.pixels then
					wrong[#wrong + 1] = entry.path .. " is " .. w .. "x" .. h
				end
			end
			local extension = entry.path:match("%.(%w+)$")
			extensions[extension] = (extensions[extension] or 0) + 1
		end
		deepEq(wrong, {})
		-- 104 material, 9 apex and 9 category pictures x 2 sizes x 2 contrasts, 9 seals x 2; 35 + 9 + 5 + 4 layers
		eq(extensions.tga, (104 + 9 + 9) * 4 + 18)
		eq(extensions.png, 35 + 9 + 5 + 4)
		eq(#all, 559)
	end)

	it("is found only under its exact name", function()
		eq(T.media(file("Badges\\rank_wood_v.tga")), nil)
		notNil(T.media(file("Badges\\rank_wood_iv.tga")))
	end)
end)
