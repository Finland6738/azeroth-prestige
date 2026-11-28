-- AzerothPrestigeCharDB as a build before schema 1 could have left it: no `schema` field, one broken ledger event
-- (no rule id) and a one-time key saved as `true` (SPEC-04 §10.6 points 3, 4 and 8).
-- Read by Tests/test_config.lua through T.fixture("char_schema_0"). Invented data, no real names.
return {
	charKey = "Testchar-TestRealm",
	guid = "Player-1-0000A001",
	createdAt = 1764000000,
	rv = 1,
	points = { VAN = 0, DEL = 120, PAT = 15, ADV = 40, DIP = 0, ART = 0, MER = 0, STE = 0 },
	peak = { VAN = 1, DEL = 3, PAT = 2, ADV = 2, DIP = 1, ART = 1, MER = 1, STE = 1, GP = 2 },
	ledger = {
		{ id = "9f3a0c1d2b4e5f60", t = 1764200000, r = "DEL_BOSS", k = "enc:1234",
			c = { l = 55, d = 1, g = 5, pl = 52, gmx = 54 }, pp = 55, rv = 1, tl = 1 },
		{ id = "a1c07e9b33d21f08", t = 1764203600, k = "q:812", pp = 0, rv = 1, tl = 1 },
		{ id = "b2d18f0a44e32a19", t = 1764207200, r = "PAT_FLIGHT", k = "node:23", c = { pl = 30, gmx = 30 },
			pp = 15, rv = 1, tl = 1 },
	},
	compact = { ["DEL_BOSS:enc:1200"] = { n = 2, pp = 65, pv = 0, t1 = 1763000000, t2 = 1763100000 } },
	oneTime = { ["PAT_FLIGHT:node:23"] = 1764207200, ["PAT_FLIGHT:node:24"] = true },
	boost = { spans = {}, quests = {}, reps = {} },
	settings = {},
}
