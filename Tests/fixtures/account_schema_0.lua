-- AzerothPrestigeDB as a build before schema 1 could have left it: no `schema` field (SPEC-04 §10.6 points 3 and 8).
-- Read by Tests/test_config.lua through T.fixture("account_schema_0"). Invented data, no real names.
return {
	myChars = {
		["Oldmain-TestRealm"] = { guid = "Player-1-0000B001", firstSeen = 1764000000, lastSeen = 1764100000,
			publicAlt = false },
		["Oldalt-TestRealm"] = { guid = "Player-1-0000B002", firstSeen = 1764050000, lastSeen = 1764060000 },
	},
	settings = { kept = "yes" },
}
