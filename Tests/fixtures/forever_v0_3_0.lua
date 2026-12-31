-- Both SavedVariables as v0.3.0 leaves them for a character of WoW Forever (schema 2), written by that version on the mock
-- client: a quest, a flight path, a standing and a boss, then a /reload (step L.3b, docs/roadmap/L-azeroth-lib.md).
-- Read by Tests/test_identity.lua through T.fixture("forever_v0_3_0"). Invented data, no real names.
return {
	account = {
		myChars = {
			["Testchar-Ashgrove-Forever"] = { firstSeen = 1767225600, guid = "Player-1-0000A001", lastSeen = 1767229500, publicAlt = false },
		},
		schema = 2,
		settings = {},
	},
	char = {
		bad = {},
		boost = {
			quests = {},
			reps = {},
			spans = {},
		},
		charKey = "Testchar-Ashgrove-Forever",
		compact = {},
		createdAt = 1767225600,
		guid = "Player-1-0000A001",
		ledger = {
			{
				c = { gmx = 30, l = 30, pl = 30 },
				id = "078e0599c9d76cb4",
				k = "q:812",
				pp = 45,
				r = "ADV_QUEST",
				rv = 1,
				t = 1767225700,
				tl = 1,
			},
			{
				c = { gmx = 30, pl = 30 },
				id = "cacdff18be1fa8a8",
				k = "node:23",
				pp = 60,
				r = "PAT_FLIGHT",
				rv = 1,
				t = 1767225800,
				tl = 1,
			},
			{
				c = { gmx = 30, pl = 30, s = 5 },
				id = "0fce4eee4d4c34e1",
				k = "rep:69:5",
				pp = 100,
				r = "ADV_REP_STANDING",
				rv = 1,
				t = 1767225900,
				tl = 1,
			},
			{
				c = { d = 1, g = 5, gmx = 30, l = 30, pl = 30 },
				id = "63ffa81d93dd8a19",
				k = "enc:1234",
				pp = 30,
				r = "DEL_BOSS",
				rv = 1,
				t = 1767225900,
				tl = 1,
			},
		},
		oneTime = { ["ADV_QUEST:q:812"] = 1767225700, ["ADV_REP_STANDING:rep:69:5"] = 1767225900, ["PAT_FLIGHT:node:23"] = 1767225800 },
		peak = { ADV = 2, ART = 1, DEL = 1, DIP = 1, GP = 1, MER = 1, PAT = 1, STE = 1, VAN = 1 },
		points = { ADV = 145, ART = 0, DEL = 30, DIP = 0, MER = 0, PAT = 60, STE = 0, VAN = 0 },
		rv = 1,
		schema = 2,
		settings = {},
		trackers = {
			adventurer = {
				log = {},
				rep = { [69] = 5 },
			},
		},
	},
}
