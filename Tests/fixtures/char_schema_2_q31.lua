-- AzerothPrestigeCharDB as a development build of M2.11 leaves it (schema 2, never released): the character of
-- char_schema_1.lua migrated to the Q31 ladder (104 steps, round10(100 x (1.048^n - 1) / 0.048)), Global x 4.
-- Peaks: DEL and ART 33 (Silver IV, 7 260), PAT 104 (Dragonite I, 258 510), ADV 15, DIP 2, GP 81 (the M2.11 map).
-- M2.12 keeps the same 104 steps and only raises their thresholds, so this data loads with no change (SPEC-04 §10.6
-- point 9). Read by Tests/test_config.lua through T.fixture("char_schema_2_q31"). Invented data, no real names.
return {
	schema = 2,
	charKey = "Testchar-TestRealm",
	guid = "Player-1-0000A001",
	createdAt = 1764000000,
	rv = 1,
	points = { VAN = 0, DEL = 7000, PAT = 300000, ADV = 2000, DIP = 100, ART = 6850, MER = 0, STE = 0 },
	peak = { VAN = 1, DEL = 33, PAT = 104, ADV = 15, DIP = 2, ART = 33, MER = 1, STE = 1, GP = 81 },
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
