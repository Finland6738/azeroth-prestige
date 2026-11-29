-- The content tables of M2 (M2.2, SPEC-03 §7.12.8, SPEC-01 §9.12): Data/Encounters.lua, Quests.lua, Zones.lua,
-- Secrets.lua and Professions.lua. Types and ranges, the references between the entries, the uniqueness of the ids,
-- the pure readers, and what the shipped tables hold: the recipes of the owner's in-game export (issue #42), nothing
-- else yet (SPEC-11 Q29).
-- The sample data is made up (Tests/fixtures/content_sample.lua). New in Azeroth Prestige.

local function isInt(v) return type(v) == "number" and v == math.floor(v) and v > -math.huge and v < math.huge end
local function isId(v) return isInt(v) and v > 0 end
local function inRange(v, lo, hi) return type(v) == "number" and v == v and v >= lo and v <= hi end
local function isLevel(v) return isInt(v) and v >= 1 and v <= 63 end
local SRC = { api = true, obs = true }
local SIZES = { [5] = true, [10] = true, [20] = true, [40] = true }

-- The problems of the five tables { encounters, quests, zones, secrets, professions }, as English lines.
local function check(t)
	local out = {}
	local function bad(fmt, ...) out[#out + 1] = fmt:format(...) end
	local function src(where, v) if not SRC[v] then bad("%s: src %s", where, tostring(v)) end end

	local enc = t.encounters or {}
	if not isId(enc.version) then bad("encounters: version") end
	local owner = {}
	for instanceID, inst in pairs(enc.instances or {}) do
		local w = "instance " .. tostring(instanceID)
		if not isId(instanceID) then bad("%s: id", w) end
		if not isLevel(inst.l) then bad("%s: l", w) end
		if not SIZES[inst.g] then bad("%s: g", w) end
		if type(inst.raid) ~= "boolean" then bad("%s: raid", w) end
		if type(inst.bosses) ~= "table" or #inst.bosses == 0 then bad("%s: bosses", w) end
		src(w, inst.src)
		local listed = {}
		for _, list in ipairs({ inst.bosses or {}, inst.optional or {} }) do
			for _, id in ipairs(list) do
				if owner[id] and owner[id] ~= instanceID then bad("boss %s: in two instances", tostring(id)) end
				if listed[id] then bad("%s: boss %s twice", w, tostring(id)) end
				owner[id], listed[id] = instanceID, true
				local e = (enc.encounters or {})[id]
				if not e or e.i ~= instanceID then bad("%s: boss %s does not belong to it", w, tostring(id)) end
			end
		end
		local last = false
		for _, id in ipairs(inst.bosses or {}) do if id == inst.last then last = true end end
		if not last then bad("%s: last is not one of its bosses", w) end
	end
	for encounterID, e in pairs(enc.encounters or {}) do
		local w = "encounter " .. tostring(encounterID)
		if not isId(encounterID) then bad("%s: id", w) end
		if not (enc.instances or {})[e.i] then bad("%s: instance %s unknown", w, tostring(e.i)) end
		if e.l ~= nil and not isLevel(e.l) then bad("%s: l", w) end
		src(w, e.src)
	end

	local q = t.quests or {}
	if not isId(q.version) then bad("quests: version") end
	for questID, entry in pairs(q.quests or {}) do
		local w = "quest " .. tostring(questID)
		if not isId(questID) then bad("%s: id", w) end
		if entry.l ~= nil and not isLevel(entry.l) then bad("%s: l", w) end
		if entry.e ~= nil and type(entry.e) ~= "boolean" then bad("%s: e", w) end
		if entry.rp ~= nil and type(entry.rp) ~= "boolean" then bad("%s: rp", w) end
		src(w, entry.src)
	end
	for chainId, chain in pairs(q.chains or {}) do
		local w = "chain " .. tostring(chainId)
		if type(chainId) ~= "string" or not chainId:find("^[%w_]+$") or #chainId > 16 then bad("%s: id", w) end
		if not (isInt(chain.v) and inRange(chain.v, 500, 2000)) then bad("%s: v", w) end
		if type(chain.q) ~= "table" or #chain.q == 0 then bad("%s: q", w) end
		local seen = {}
		for _, questID in ipairs(chain.q or {}) do
			if not isId(questID) or seen[questID] then bad("%s: quest %s", w, tostring(questID)) end
			seen[questID] = true
		end
		src(w, chain.src)
	end

	local z = t.zones or {}
	if not isId(z.version) then bad("zones: version") end
	local areaOwner = {}
	for mapID, zone in pairs(z.zones or {}) do
		local w = "zone " .. tostring(mapID)
		if not isId(mapID) then bad("%s: id", w) end
		if not isId(zone.c) or zone.c == mapID then bad("%s: c", w) end
		if not (type(zone.w) == "number" and zone.w > 0 and type(zone.h) == "number" and zone.h > 0) then
			bad("%s: w, h", w)
		end
		if type(zone.areas) ~= "table" or #zone.areas == 0 then bad("%s: areas", w) end
		for _, area in ipairs(zone.areas or {}) do
			if not isId(area.a) then bad("%s: area id", w) end
			if not (inRange(area.x, 0, 1) and inRange(area.y, 0, 1)) then bad("%s: area %s point", w, tostring(area.a)) end
			if areaOwner[area.a] then bad("area %s: in two zones", tostring(area.a)) end
			areaOwner[area.a] = mapID
		end
		src(w, zone.src)
	end

	local s = t.secrets or {}
	if not isId(s.version) then bad("secrets: version") end
	local ids = {}
	for i, secret in ipairs(s.list or {}) do
		local w = "secret " .. tostring(secret.id or i)
		if type(secret.id) ~= "string" or not secret.id:find("^[%w_]+$") or #secret.id > 16 then bad("%s: id", w) end
		if ids[secret.id] then bad("%s: id twice", w) end
		ids[secret.id] = true
		if not isId(secret.m) then bad("%s: m", w) end
		if not (inRange(secret.x, 0, 1) and inRange(secret.y, 0, 1)) then bad("%s: point", w) end
		if not inRange(secret.r, 5, 50) then bad("%s: r", w) end
		if not (isInt(secret.v) and inRange(secret.v, 100, 500)) then bad("%s: v", w) end
		src(w, secret.src)
	end

	local p = t.professions or {}
	if not isId(p.version) then bad("professions: version") end
	if not (isInt(p.MAX_SKILL) and inRange(p.MAX_SKILL, 1, 300)) then bad("professions: MAX_SKILL") end
	for lineID, line in pairs(p.lines or {}) do
		if not isId(lineID) or type(line.sec) ~= "boolean" then bad("skill line %s", tostring(lineID)) end
	end
	for recipeID, recipe in pairs(p.recipes or {}) do
		local w = "recipe " .. tostring(recipeID)
		if not isId(recipeID) then bad("%s: id", w) end
		if recipe.rs ~= nil and not (isInt(recipe.rs) and inRange(recipe.rs, 1, 300)) then bad("%s: rs", w) end
		if recipe.rare ~= nil and type(recipe.rare) ~= "boolean" then bad("%s: rare", w) end
		src(w, recipe.src)
	end
	return out
end

local function shipped()
	return { encounters = NS.Encounters, quests = NS.Quests, zones = NS.Zones, secrets = NS.Secrets,
		professions = NS.Professions }
end

local function useSample()
	local sample = T.fixture("content_sample")
	NS.Encounters.Set(sample.encounters)
	NS.Quests.Set(sample.quests)
	NS.Zones.Set(sample.zones)
	NS.Secrets.Set(sample.secrets)
	NS.Professions.Set(sample.professions)
	return sample
end

describe("the shipped content tables", function()
	it("load after the ruleset, each with its version and its readers", function()
		for _, name in ipairs({ "Encounters", "Quests", "Zones", "Secrets", "Professions" }) do
			notNil(NS[name], name)
			eq(NS.modules[name], NS[name])
			eq(NS[name].version, name == "Professions" and 2 or 1, name)
			eq(type(NS[name].Set), "function", name)
		end
		eq(NS.Professions.MAX_SKILL, 300)
	end)

	it("pass every check", function()
		deepEq(check(shipped()), {})
	end)

	it("hold no encounter, quest, zone or secret yet (SPEC-11 Q28, Q29)", function()
		deepEq(NS.Encounters.instances, {})
		deepEq(NS.Encounters.encounters, {})
		deepEq(NS.Quests.quests, {})
		deepEq(NS.Quests.chains, {})
		deepEq(NS.Zones.zones, {})
		deepEq(NS.Secrets.list, {})
	end)

	-- A few entries of the export of issue #42, not the whole table: a later export only adds to it.
	it("hold the skill lines and the Leatherworking recipes of the export", function()
		local P = NS.Professions
		eq(P.IsSecondary(165), false, "Leatherworking")
		eq(P.IsSecondary(393), false, "Skinning")
		eq(P.IsSecondary(129), true, "First Aid")
		eq(P.IsSecondary(185), true, "Cooking")
		eq(P.IsSecondary(356), true, "Fishing")
		for _, recipeID in ipairs({ 2149, 2152, 2881, 3753 }) do
			deepEq(P.Recipe(recipeID), { src = "api" }, tostring(recipeID))
		end
		local n = 0
		for _ in pairs(P.recipes) do n = n + 1 end
		truthy(n >= 593, "recipes: " .. n)
	end)

	it("say every curation rule in the header of their file", function()
		for _, file in ipairs({ "Encounters", "Quests", "Zones", "Secrets", "Professions" }) do
			local source = Mock.ReadSource("AzerothPrestige/Data/" .. file .. ".lua")
			notNil(source, file)
			contains(source, "third-party database", file)
			contains(source, "Tests/fixtures/content_sample.lua", file)
			contains(source, "version", file)
		end
	end)
end)

describe("the checks of the tables (made-up sample)", function()
	it("accept the sample", function()
		deepEq(check(T.fixture("content_sample")), {})
	end)

	-- One broken copy of the sample per case: { what to break, the problem expected }.
	local cases = {
		{ function(t) t.encounters.instances[9001].l = 64 end, "instance 9001: l" },
		{ function(t) t.encounters.instances[9001].g = 25 end, "instance 9001: g" },
		{ function(t) t.encounters.instances[9001].last = 90021 end, "instance 9001: last is not one of its bosses" },
		{ function(t) table.insert(t.encounters.instances[9002].bosses, 90011) end, "boss 90011: in two instances" },
		{ function(t) t.encounters.encounters[90012].i = 9002 end, "instance 9001: boss 90012 does not belong to it" },
		{ function(t) t.encounters.encounters[90099] = { i = 9999, src = "api" } end, "encounter 90099: instance 9999 unknown" },
		{ function(t) t.encounters.encounters[90011].src = "wowhead" end, "encounter 90011: src wowhead" },
		{ function(t) t.quests.quests[90812].l = 0 end, "quest 90812: l" },
		{ function(t) t.quests.chains.c01.v = 2500 end, "chain c01: v" },
		{ function(t) t.quests.chains["a-very-long-chain-id"] = { v = 500, q = { 1 }, src = "obs" } end,
			"chain a-very-long-chain-id: id" },
		{ function(t) t.quests.chains.c02.q = { 90812, 90812 } end, "chain c02: quest 90812" },
		{ function(t) t.zones.zones[9411].areas[1].x = 1.2 end, "zone 9411: area 90362 point" },
		{ function(t) t.zones.zones[9412].areas[1].a = 90362 end, "area 90362: in two zones" },
		{ function(t) t.zones.zones[9421].w = 0 end, "zone 9421: w, h" },
		{ function(t) t.secrets.list[2].id = "s01" end, "secret s01: id twice" },
		{ function(t) t.secrets.list[1].r = 60 end, "secret s01: r" },
		{ function(t) t.secrets.list[1].v = 50 end, "secret s01: v" },
		{ function(t) t.secrets.list[2].y = -0.1 end, "secret s02: point" },
		{ function(t) t.professions.recipes[97187].rs = 301 end, "recipe 97187: rs" },
		{ function(t) t.professions.lines[9185].sec = "yes" end, "skill line 9185" },
		{ function(t) t.professions.MAX_SKILL = 0 end, "professions: MAX_SKILL" },
	}

	it("find each kind of mistake", function()
		for _, case in ipairs(cases) do
			local t = T.fixture("content_sample")
			case[1](t)
			local problems = check(t)
			local found = false
			for _, p in ipairs(problems) do if p == case[2] then found = true end end
			truthy(found, case[2] .. " (got: " .. table.concat(problems, "; ") .. ")")
		end
	end)
end)

describe("the readers (made-up sample)", function()
	it("read the instances and the encounters", function()
		useSample()
		local E = NS.Encounters
		eq(E.Instance(9001).g, 5)
		eq(E.Level(90011), 54)
		eq(E.Level(90013), 55, "a boss without l takes the l of its instance")
		isNil(E.Level(12345))
		eq(E.InstanceOf(90022), 9002)
		isNil(E.InstanceOf(12345))
		truthy(E.IsRequired(9001, 90015))
		falsy(E.IsRequired(9001, 90016), "optional bosses are not needed for the full clear")
		falsy(E.IsRequired(9002, 90011))
		falsy(E.IsRequired(12345, 90011))
	end)

	it("read the quests and the chains that contain a quest", function()
		useSample()
		local Q = NS.Quests
		eq(Q.Quest(90812).l, 30)
		eq(Q.Chain("c01").v, 1000)
		deepEq(Q.ChainsOf(90812), { "c01", "c02" })
		deepEq(Q.ChainsOf(90810), { "c01" })
		deepEq(Q.ChainsOf(1), {})
	end)

	it("derive the continents and the zone of each area", function()
		useSample()
		local Z = NS.Zones
		deepEq(Z.Continents(), { 9414, 9424 })
		deepEq(Z.ZonesOf(9414), { 9411, 9412 })
		deepEq(Z.ZonesOf(1), {})
		eq(Z.ZoneOfArea(90363), 9411)
		eq(Z.ZoneOfArea(90401), 9421)
		isNil(Z.ZoneOfArea(1))
		eq(Z.Zone(9412).c, 9414)
	end)

	it("read the secrets by id and by map", function()
		useSample()
		local S = NS.Secrets
		eq(S.Get("s02").v, 500)
		isNil(S.Get("s99"))
		eq(#S.OnMap(9411), 1)
		eq(S.OnMap(9411)[1].id, "s01")
		deepEq(S.OnMap(1), {})
		truthy(S.HasMap(9421))
		falsy(S.HasMap(9412))
	end)

	it("read the recipes and the secondary lines", function()
		useSample()
		local P = NS.Professions
		eq(P.Recipe(97187).rs, 275)
		truthy(P.Recipe(97187).rare)
		isNil(P.Recipe(1))
		eq(P.IsSecondary(9185), true)
		eq(P.IsSecondary(9171), false)
		isNil(P.IsSecondary(1), "unknown: the caller uses the position in GetProfessions")
	end)

	it("go back to empty with Set(nil), the indexes too", function()
		useSample()
		for _, name in ipairs({ "Encounters", "Quests", "Zones", "Secrets", "Professions" }) do NS[name].Set(nil) end
		deepEq(check(shipped()), {})
		isNil(NS.Encounters.Level(90011))
		deepEq(NS.Quests.ChainsOf(90812), {})
		deepEq(NS.Zones.Continents(), {})
		deepEq(NS.Secrets.OnMap(9411), {})
		isNil(NS.Professions.Recipe(97187))
	end)
end)
