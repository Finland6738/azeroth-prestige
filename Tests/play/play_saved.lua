-- Saved data of every older version, damaged data, and data of a newer version, which is only read. In every scene the
-- character then plays, reloads and logs out.
local function after()
	play.step("the data as it was loaded")
	play.saved()
	Mock.Advance(40)
	play.quest(812)
	play.discover(90362, 9411)
	play.commands({ "/azp stats", "/azp debug" })
	play.reload()
	Mock.Advance(20)
	play.quest(813)
	play.finish()
end

local function char(fields)
	local out = { schema = 2, charKey = "Testchar-TestRealm", guid = "Player-1-0000A001", createdAt = 1764000000, rv = 1 }
	for k, v in pairs(fields) do out[k] = v end
	return out
end

local function scene(name, saved) play.scene(name, play.found(saved), after) end

-- older versions ---------------------------------------------------------------------------------------------------
scene("schema 0", { AzerothPrestigeDB = T.fixture("account_schema_0"), AzerothPrestigeCharDB = T.fixture("char_schema_0") })
scene("schema 1, v0.1.0", { AzerothPrestigeCharDB = T.fixture("char_schema_1") })
scene("schema 2 of a development build", { AzerothPrestigeCharDB = T.fixture("char_schema_2_q31") })
play.scene("schema 2, v0.3.0 on WoW Forever", function(M)
	M.player.realm, M.player.surname, M.player.level = "", "Ashgrove", 30
	local old = T.fixture("forever_v0_3_0")
	M.SetSavedVariables({ AzerothPrestigeDB = old.account, AzerothPrestigeCharDB = old.char })
end, after)

-- damaged data -----------------------------------------------------------------------------------------------------
scene("not tables", { AzerothPrestigeDB = "garbage", AzerothPrestigeCharDB = 7 })
scene("fields of the wrong type", { AzerothPrestigeDB = { schema = 2, myChars = 3, settings = "x" },
	AzerothPrestigeCharDB = char({ rv = 0, settings = 5, points = "x", peak = { DEL = "y", PAT = 0 / 1, GP = 500 }, ledger = "x",
		compact = 4, oneTime = true, boost = { spans = 3 }, trackers = { delver = 1, artisan = { skill = "x" } }, bad = 9 }) })
scene("broken events", { AzerothPrestigeCharDB = char({
	points = { DEL = 90000, PAT = 1 }, peak = { DEL = 60 },
	ledger = {
		{ t = 1 }, 7, "text", { id = "0000000000000001", t = 1767000000, r = "NO_RULE", k = "enc:1", pp = 5, rv = 1, tl = 1 },
		{ id = "0000000000000002", t = 1767000000, r = "PAT_FLIGHT", k = "node:23", c = {}, pp = -4, rv = 1, tl = 1 },
		{ id = "0000000000000003", t = 1767000000, r = "PAT_FLIGHT", k = "node:24", c = {}, pp = 60, rv = 1, tl = 1 },
		{ id = "0000000000000003", t = 1767000000, r = "PAT_FLIGHT", k = "node:24", c = {}, pp = 60, rv = 1, tl = 1 },
		{ id = "0000000000000004", t = 4000000000, r = "PAT_FLIGHT", k = "node:25", c = {}, pp = 60, rv = 1, tl = 1 },
	},
	compact = { ["PAT_FLIGHT:node:9"] = { n = "many", pp = 1 }, ["X"] = 4, ["ADV_QUEST:q:1"] = { n = 1, pp = 45, pv = 0,
		t1 = 1762000000, t2 = 1763000000 } } }) })

-- a newer version: never written -------------------------------------------------------------------------------------
scene("read-only, both", { AzerothPrestigeDB = { schema = 99, settings = {}, myChars = {} },
	AzerothPrestigeCharDB = { schema = 99, points = { DEL = "a new shape" }, ledger = { { newer = true } } } })
scene("read-only, the character alone", { AzerothPrestigeCharDB = { schema = 99, peak = { DEL = 12 }, points = { DEL = 800 } } })
