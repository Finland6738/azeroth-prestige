-- MADE-UP SAMPLE DATA, never shipped: the content tables of SPEC-03 §7.12.8 (Data/Encounters.lua, Quests.lua,
-- Zones.lua, Secrets.lua, Professions.lua) filled with invented ids and values, in the 9000-99999 range that the
-- specification uses for its examples. Nothing here comes from the game or from a database of it (SPEC-11 Q29, risk
-- R13). Read by Tests/test_content.lua and Tests/test_trackers_base.lua through T.fixture("content_sample"), and handed
-- to the Set function of each table.
return {
	encounters = {
		version = 1,
		instances = {
			[9001] = { l = 55, g = 5, raid = false, last = 90015,
				bosses = { 90011, 90012, 90013, 90014, 90015 }, optional = { 90016 }, src = "api" },
			[9002] = { l = 60, g = 40, raid = true, last = 90022, bosses = { 90021, 90022 }, optional = {}, src = "api" },
		},
		encounters = {
			[90011] = { i = 9001, l = 54, src = "obs" },
			[90012] = { i = 9001, l = 54, src = "api" },
			[90013] = { i = 9001, src = "api" },
			[90014] = { i = 9001, l = 55, src = "api" },
			[90015] = { i = 9001, l = 56, src = "api" },
			[90016] = { i = 9001, l = 55, src = "obs" },
			[90021] = { i = 9002, l = 62, src = "api" },
			[90022] = { i = 9002, l = 63, src = "api" },
		},
	},
	quests = {
		version = 1,
		quests = {
			[90812] = { l = 30, e = true, src = "obs" },
			[90813] = { rp = true, src = "obs" },
		},
		chains = {
			c01 = { v = 1000, q = { 90810, 90811, 90812 }, src = "obs" },
			c02 = { v = 500, q = { 90812, 90820 }, src = "obs" },
		},
	},
	zones = {
		version = 1,
		zones = {
			[9411] = { c = 9414, w = 3200, h = 2133, src = "api",
				areas = { { a = 90362, x = 0.52, y = 0.44 }, { a = 90363, x = 0.31, y = 0.70 } } },
			[9412] = { c = 9414, w = 2800, h = 1866, src = "api", areas = { { a = 90370, x = 0.5, y = 0.5 } } },
			[9421] = { c = 9424, w = 4000, h = 2666, src = "api", areas = { { a = 90401, x = 0.25, y = 0.75 } } },
		},
	},
	secrets = {
		version = 1,
		list = {
			{ id = "s01", m = 9411, x = 0.4512, y = 0.3301, r = 15, v = 250, src = "obs" },
			{ id = "s02", m = 9421, x = 0.9, y = 0.1, r = 40, v = 500, src = "obs" },
		},
	},
	professions = {
		version = 1,
		MAX_SKILL = 300,
		lines = { [9171] = { sec = false }, [9185] = { sec = true } },
		recipes = { [92329] = { rs = 1, src = "api" }, [97187] = { rs = 275, rare = true, src = "obs" } },
	},
}
