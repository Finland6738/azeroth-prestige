-- Badges/Provider: the texture, texture coordinates and label of a rank badge, a seal and a category emblem, and the
-- layer stack of a celebration emblem (docs/specs/ui-style.md §6 and §7.1, SPEC-08 §14.5). Lua 5.1. Pure data and pure
-- functions: no frame, no event, no game API. New in Azeroth Prestige.
--
-- The files are drawn by tools/make_badges.py, which owns their names; tools/check_addon.py checks that every one of
-- them exists. A rank is a step 1..104 (Ladder.StepInfo) or the id of an apex rank ("LEGEND"); a category is one of
-- Ladder.CATEGORIES or "GLOBAL". A function never raises: a wrong input gives nil and a code ("BAD_STEP", "BAD_APEX",
-- "BAD_CATEGORY"), and while the switches "ui", "celebrations" and "badges" are all off every function gives nil,
-- "OFF" (ADR 0017: "badges" is the switch of the surfaces of M4).
--
-- Options (all optional): size = the points the picture is shown at (up to 16 the 16 px file is used), highContrast
-- (absent: the saved setting, M3.7) =
-- true for the `_hc` variant (§8.1; the layers of a celebration emblem have none: the high contrast of a celebration is
-- the plate behind it).
local _, ns = ...

local Provider = {}
ns.Badges, ns.modules = Provider, ns.modules or {}
ns.modules.Badges = Provider

local Ladder, Features, L = ns.Ladder, ns.Features, ns.L
local type, ipairs, pairs = type, ipairs, pairs
local tsort = table.sort

Provider.ROOT = "Interface\\AddOns\\AzerothPrestige\\Media\\"
-- The format of the celebration layers; tools/make_badges.py writes the same one (SPEC-08 §14.7: the client loading PNG
-- files is still to be tried in game).
Provider.LAYER_EXT = ".png"
Provider.ICON, Provider.SMALL, Provider.LEGEND_ICON, Provider.SEAL, Provider.LAYER = 64, 16, 128, 32, 256
Provider.GLOBAL = "GLOBAL"
-- The layers of an emblem from the bottom up, with their numbers in the stack of ui-style §7.1.
Provider.LAYERS = { { id = "ring", order = 4 }, { id = "frame", order = 5 }, { id = "symbol", order = 6 },
	{ id = "numeral", order = 7 } }

local APEX = {}
for _, apex in ipairs(Ladder.APEX) do APEX[apex.id] = apex end
local TIERS = {}
for _, tier in ipairs(Ladder.TIERS) do TIERS[tier.id] = tier end
local CATEGORIES = { [Provider.GLOBAL] = "Global" }   -- a proper name, like the categories (ADR 0010)
for _, id in ipairs(Ladder.CATEGORIES) do CATEGORIES[id] = Ladder.CATEGORY_NAMES[id] end

function Provider.Enabled()
	return Features.On("ui") or Features.On("celebrations") or Features.On("badges")
end

-- size in points (nil: the large picture), high contrast
local function options(opts)
	if type(opts) ~= "table" then opts = {} end
	local hc = opts.highContrast
	-- unless the caller says, the player's choice (account.settings.highContrast, ui-style §8.1), on every surface
	if hc == nil then hc = ns.Config ~= nil and ns.Config:Get("account.settings.highContrast") == true end
	return type(opts.size) == "number" and opts.size or nil, hc == true
end

-- A picture of Media/: the whole texture, since every badge has its own file (an atlas would change only this file).
local function picture(file, pixels, out)
	out.texture = Provider.ROOT .. file
	out.coords = { 0, 1, 0, 1 }
	out.pixels = pixels
	return out
end

-- The icon of a subject at the size asked: `stem`[_16][_hc].tga
local function icon(stem, large, opts, out)
	local size, hc = options(opts)
	local small = size ~= nil and size <= Provider.SMALL
	out.highContrast = hc
	return picture("Badges\\" .. stem .. (small and "_16" or "") .. (hc and "_hc" or "") .. ".tga",
		small and Provider.SMALL or large, out)
end

-- What a rank is: its id, name, family and, for a material rank, its division. nil and a code for anything else.
local function describe(rank)
	local out
	if type(rank) == "number" then
		local _, divisionIndex, id, family = Ladder.StepInfo(rank)
		if not id then return nil, "BAD_STEP" end
		local division = Ladder.DIVISIONS[divisionIndex]
		out = { rank = id, step = rank, family = family, apex = false, division = division,
			pips = divisionIndex, numeral = #Ladder.DIVISIONS + 1 - divisionIndex }
	elseif type(rank) == "string" and APEX[rank] then
		out = { rank = rank, family = APEX[rank].family, apex = true, pips = 0 }
	else
		return nil, "BAD_APEX"
	end
	out.name = L["RANK_" .. out.rank]
	out.label = out.division and (out.name .. " " .. out.division) or out.name
	out.familyName = L["FAMILY_" .. out.family]
	out.dot = "family-" .. out.family:lower()   -- the theme token of the family colour (ui-style §3.3)
	return out
end

-- The badge of a rank: { texture, coords, pixels, rank, name, label ("Gold III", "Legend"), step, division, pips,
-- numeral, apex, family, familyName, dot, highContrast }.
function Provider.Rank(rank, opts)
	if not Provider.Enabled() then return nil, "OFF" end
	local out, why = describe(rank)
	if not out then return nil, why end
	local id = out.rank:lower()
	if out.apex then
		return icon("apex_" .. id, out.rank == "LEGEND" and Provider.LEGEND_ICON or Provider.ICON, opts, out)
	end
	return icon("rank_" .. id .. "_" .. out.division:lower(), Provider.ICON, opts, out)
end

-- The historic seal of an apex rank held before ("Ex-Legend"), a 32 px overlay for the bottom left of a badge.
function Provider.Seal(apexId, opts)
	if not Provider.Enabled() then return nil, "OFF" end
	if type(apexId) ~= "string" or not APEX[apexId] then return nil, "BAD_APEX" end
	local out = describe(apexId)
	out.label = L["BADGE_EX"]:format(out.name)
	local _, hc = options(opts)
	out.highContrast = hc
	return picture("Badges\\seal_" .. apexId:lower() .. (hc and "_hc" or "") .. ".tga", Provider.SEAL, out)
end

-- The emblem of a category (or "GLOBAL"): { texture, coords, pixels, category, label, highContrast }. A composed badge
-- is this emblem beside the badge of the rank (SPEC-08 §14.5).
function Provider.Category(category, opts)
	if not Provider.Enabled() then return nil, "OFF" end
	if type(category) ~= "string" or not CATEGORIES[category] then return nil, "BAD_CATEGORY" end
	return icon("cat_" .. category:lower(), Provider.ICON, opts, { category = category, label = CATEGORIES[category] })
end

-- The celebration emblem of a rank in a category: the description of the rank (as Provider.Rank) with category,
-- categoryName and layers = { { id, order, texture, coords, pixels, tint }, ... } from the bottom up, all of the same
-- size. Only the ring has a tint (the family token: it is drawn white). An apex has no numeral.
function Provider.Emblem(category, rank, opts)
	if not Provider.Enabled() then return nil, "OFF" end
	if type(category) ~= "string" or not CATEGORIES[category] then return nil, "BAD_CATEGORY" end
	local out, why = describe(rank)
	if not out then return nil, why end
	local _, hc = options(opts)
	out.highContrast = hc
	out.category, out.categoryName = category, CATEGORIES[category]
	local names = { ring = "ring_" .. out.family:lower(), frame = "frame_" .. out.rank:lower(),
		symbol = "symbol_" .. category:lower(), numeral = out.numeral and ("numeral_" .. out.numeral) or nil }
	out.layers = {}
	for _, layer in ipairs(Provider.LAYERS) do
		if names[layer.id] then
			local entry = picture("Emblem\\" .. names[layer.id] .. Provider.LAYER_EXT, Provider.LAYER,
				{ id = layer.id, order = layer.order, tint = layer.id == "ring" and out.dot or nil })
			out.layers[#out.layers + 1] = entry
		end
	end
	return out
end

-- Every texture the provider can answer, sorted, as { path, pixels }: for the offline check and the probes. nil, "OFF"
-- like the rest.
function Provider.AllTextures()
	if not Provider.Enabled() then return nil, "OFF" end
	local seen = {}
	local function add(entry) seen[entry.texture] = entry.pixels end
	local ranks = {}
	for step = 1, Ladder.STEPS do ranks[#ranks + 1] = step end
	for _, apex in ipairs(Ladder.APEX) do ranks[#ranks + 1] = apex.id end
	local variants = { {}, { size = Provider.SMALL }, { highContrast = true },
		{ size = Provider.SMALL, highContrast = true } }
	for _, opts in ipairs(variants) do
		for _, rank in ipairs(ranks) do add(Provider.Rank(rank, opts)) end
		for category in pairs(CATEGORIES) do add(Provider.Category(category, opts)) end
		for _, apex in ipairs(Ladder.APEX) do add(Provider.Seal(apex.id, opts)) end
	end
	for category in pairs(CATEGORIES) do
		for _, rank in ipairs(ranks) do
			for _, layer in ipairs(Provider.Emblem(category, rank).layers) do add(layer) end
		end
	end
	local out = {}
	for path, pixels in pairs(seen) do out[#out + 1] = { path = path, pixels = pixels } end
	tsort(out, function(a, b) return a.path < b.path end)
	return out
end
