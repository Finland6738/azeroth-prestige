-- AzerothPrestigeCharDB as v0.1.0 (schema 1) leaves it: the ladder of 22 tiers x 4 divisions (88 steps, +6% per step),
-- so every `peak` is a step of that ladder (SPEC-04 §10.6 point 7, M2.11). The points are explained by compacted
-- aggregates and one recent boss, so the recompute after the migration gives the same totals.
-- Old peaks: DEL and ART 29 (Silver IV, 6 850), PAT 88 (Dragonite I, 263 460), ADV 14 (Tin III, 1 890),
-- DIP 2 (Wood III, 100), GP 69 (Topaz I x 4: GP 363 342 with 3 categories at the old Silver IV).
-- Read by Tests/test_config.lua through T.fixture("char_schema_1"). Invented data, no real names.
return {
	schema = 1,
	charKey = "Testchar-TestRealm",
	guid = "Player-1-0000A001",
	createdAt = 1764000000,
	rv = 1,
	points = { VAN = 0, DEL = 7000, PAT = 300000, ADV = 2000, DIP = 100, ART = 6850, MER = 0, STE = 0 },
	peak = { VAN = 1, DEL = 29, PAT = 88, ADV = 14, DIP = 2, ART = 29, MER = 1, STE = 1, GP = 69 },
	ledger = {
		{ id = "9f3a0c1d2b4e5f60", t = 1764200000, r = "DEL_BOSS", k = "enc:1234",
			c = { l = 55, d = 1, g = 5, pl = 52, gmx = 54 }, pp = 55, rv = 1, tl = 1 },
	},
	compact = {
		["DEL_BOSS:enc:1200"] = { n = 120, pp = 6945, pv = 0, t1 = 1762000000, t2 = 1763000000 },
		["PAT_ZONE:area:1"] = { n = 1, pp = 300000, pv = 0, t1 = 1762000000, t2 = 1763000000 },
		["ADV_QUEST:q:100"] = { n = 40, pp = 2000, pv = 0, t1 = 1762000000, t2 = 1763000000 },
		["DIP_HELP:p:1"] = { n = 1, pp = 100, pv = 0, t1 = 1762000000, t2 = 1763000000 },
		["ART_CRAFT:item:1"] = { n = 300, pp = 6850, pv = 0, t1 = 1762000000, t2 = 1763000000 },
	},
	oneTime = { ["PAT_FLIGHT:node:23"] = 1762100000 },
	boost = { spans = {}, quests = {}, reps = {} },
	trackers = {},
	bad = {},
	settings = {},
}
