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

-- numbers and texts at the edge of what is allowed, and one past it
for _, past in ipairs({ 0, 1 }) do
	local now, ledger, bad, chars = 1767225600, {}, {}, {}
	local function event(fields)
		local ev = { id = ("%016x"):format(#ledger + 1), t = now - 3600, r = "PAT_FLIGHT", k = "node:" .. #ledger, c = {}, pp = 60, rv = 1, tl = 1 }
		for k, v in pairs(fields) do ev[k] = v end
		ledger[#ledger + 1] = ev
	end
	event({ id = ("a"):rep(64 + past) })
	event({ r = "PAT_" .. ("A"):rep(60 + past) })
	event({ k = ("k"):rep(64 + past) })
	event({ why = ("w"):rep(64 + past) })
	event({ tl = 3 + past })
	event({ rv = 1 - past })
	event({ pp = 0 - past })
	event({ t = now + 86400 + past })
	for i = 1, 90 + 20 * past do bad[i] = { why = "OLD", at = i, from = "ledger", e = i } end
	for i = 1, 60 do chars[i] = "not a name" end
	chars["Alt-TestRealm"] = { guid = ("g"):rep(64 + past), firstSeen = now + past, lastSeen = now - past, renamedTo = ("r"):rep(64 + past) }
	local choices = past == 0 and { "nebula", "game", "debug", "Dialog", "epic", "low", "global", "left" }
		or { "other", "other", "fatal", "Music", "loud", "high", "all", "below" }
	scene(past == 0 and "at the edge" or "past the edge", {
		AzerothPrestigeDB = { schema = 2, myChars = chars, settings = { theme = choices[1], font = choices[2], logLevel = choices[3],
			animations = past == 0 or 1, cel = { duration = 15 + past, skip = false, wait = { map = past == 0 or "no" } },
			sound = { channel = choices[4], set = choices[5] }, net = { traffic = choices[6] },
			badge = { mode = choices[7], position = choices[8], size = 1.75 + past, opacity = 0.3 - past / 10 } } },
		AzerothPrestigeCharDB = char({ points = { DEL = 500 - past / 2, PAT = -past }, peak = { DEL = 104 + past, GP = 1 - past, ADV = 2.5 },
			ledger = ledger, bad = bad, createdAt = now + past, charKey = ("T"):rep(54 + past) .. "-TestRealm",
			oneTime = { ["PAT_AREA:area:1"] = now + past, ["PAT_AREA:area:2"] = -past }, profileVersion = 1 - past, profileHash = 2 ^ 32 - 1 + past,
			settings = { lastView = ("v"):rep(40 + past), featuredCategory = past == 0 and "ADV" or "XXX" } }) })
end

-- a newer version: never written -------------------------------------------------------------------------------------
scene("read-only, both", { AzerothPrestigeDB = { schema = 99, settings = {}, myChars = {} },
	AzerothPrestigeCharDB = { schema = 99, points = { DEL = "a new shape" }, ledger = { { newer = true } } } })
scene("read-only, the character alone", { AzerothPrestigeCharDB = { schema = 99, peak = { DEL = 12 }, points = { DEL = 800 } } })
