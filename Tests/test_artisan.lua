-- Trackers/Artisan.lua (M2.6, SPEC-03 §7.6, §7.12.5, SPEC-02 §8.2, §8.6.2, SPEC-01 §9.12.2, SPEC-11 Q24, Q26, Q27):
-- the skill points and the absolute maximum, the recipes learned live or found in the player's own window, the first
-- craft and the repeated ones with the diminishing returns and the daily cap, the anti-boost verdicts and the switch.
-- The content here is made up (never shipped). New in Azeroth Prestige.
--
-- The clock starts at 2026-01-01 00:00:00 UTC; Mock.StepClock moves it without running the timers, Mock.Advance runs
-- them.
local SMITH, COOK, MINE, HERB = 9171, 9185, 9172, 9173
local PLAIN, RARE, UNLISTED, OTHER = 92329, 97187, 92400, 92401   -- the first two are in the sample content

local function A() return NS.Artisan end
local function tracker() return NS.Artisan.tracker end
local function ledger() return AzerothPrestigeCharDB.ledger end
local function saved() return AzerothPrestigeCharDB.trackers.artisan end
local function skipped() return tracker().skipped end

local function events(rule)
	local out = {}
	for _, ev in ipairs(ledger()) do
		if not rule or ev.r == rule then out[#out + 1] = ev end
	end
	return out
end
local function count(rule) return #events(rule) end
local function points() return NS.Ledger:Points().ART or 0 end
local function sum(rule)
	local n = 0
	for _, ev in ipairs(events(rule)) do n = n + ev.pp end
	return n
end
-- The event with the context key k (events of the same second are not in the order they were added).
local function at(k)
	for _, ev in ipairs(ledger()) do
		if ev.k == k then return ev end
	end
	fail("no event " .. k)
end
local function only(rule)
	local list = events(rule)
	eq(#list, 1, "events of " .. tostring(rule))
	return list[1]
end

local function on(level)
	return function(M)
		M.features = { artisan = true, backfill = false }
		M.player.level = level or 30
	end
end

local function content() NS.Professions.Set(T.fixture("content_sample").professions) end

local function helper(level) Mock.group.Set{ members = { { level = level or 45 } } } end
local function alone()
	Mock.group.Leave()
	Mock.StepClock(10)
end

-- The client's professions: { skillLine, rank [, max] } by position (prof1, prof2, archaeology, fishing, cooking).
local function professions(...)
	for i = 1, 5 do Mock.professions[i] = nil end
	for i = 1, select("#", ...) do
		local p = select(i, ...)
		if p then Mock.professions[i] = { skillLine = p[1], rank = p[2], max = p[3] or 300 } end
	end
end
local function changed() Mock.Fire("SKILL_LINES_CHANGED") end
local function rankTo(index, rank) Mock.SkillUp(index, rank) end

-- The professions as the character has them at the login, read as the baseline.
local function withProfessions(...)
	professions(...)
	Mock.Advance(5)
end

-- The window of the profession opens with the list (recipeID -> learned) and the scan runs.
local function open(line, list)
	Mock.OpenTradeSkill(line, list)
	Mock.Advance(2)
end

-- A recipe learned with the event of the client.
local function learn(id) Mock.LearnRecipe(id) end

local function cast(id, guid) Mock.Cast(id, guid) end

-- A recipe the character knows and has crafted once.
local function crafted(id)
	learn(id)
	cast(id)
	Mock.StepClock(2)
end

---------------------------------------------------------------------------------------------------------------------
describe("the pure parts", function()
	it("have the constants of SPEC-03 §7.12.5", function()
		eq(A().LOGIN_DELAY, 5)
		eq(A().PRIMARY_SLOTS, 2)
		eq(NS.Professions.MAX_SKILL, 300)
	end)

	it("name a craft by the short hash of its castGUID, else by the milliseconds of the clock", function()
		local guid = "Cast-3-3782-0-1-92329-0000000001"
		eq(A().Occurrence(guid, 1500), NS.Hash.Short(guid, 8))
		eq(#A().Occurrence(guid), 8)
		truthy(A().Occurrence(guid) ~= A().Occurrence(guid .. "2"))
		eq(A().Occurrence(nil, 1234567.8), "1234567")
		eq(A().Occurrence("", 12), "12")
		eq(A().Occurrence(Mock.SECRET, 12), "12", "a secret castGUID is never hashed")
		isNil(A().Occurrence(nil, nil))
		isNil(A().Occurrence(Mock.SECRET, nil))
		isNil(A().Occurrence(nil, -1))
	end)

	it("take the required skill and the rare flag from the table, else 0 (Q26)", function()
		content()
		deepEq({ A().RequiredSkill(PLAIN) }, { 1, false })
		deepEq({ A().RequiredSkill(RARE) }, { 275, true })
		deepEq({ A().RequiredSkill(UNLISTED) }, { 0, false })
		NS.Professions.Set{ recipes = { [PLAIN] = { rare = true }, [RARE] = { rs = -4 }, [OTHER] = 7 } }
		deepEq({ A().RequiredSkill(PLAIN) }, { 0, true })
		deepEq({ A().RequiredSkill(RARE) }, { 0, false })
		deepEq({ A().RequiredSkill(OTHER) }, { 0, false })
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the shipped recipes", function()
	before_boot(on(30))

	it("are read from the generated table, without a required skill or a rare flag (Q26)", function()
		for _, recipeID in ipairs({ 2149, 2881 }) do
			notNil(NS.Professions.Recipe(recipeID), tostring(recipeID))
			deepEq({ A().RequiredSkill(recipeID) }, { 0, false })
		end
		withProfessions({ 165, 100 })
		learn(2149)
		local ev = only("ART_RECIPE")
		eq(ev.k, "rc:2149")
		eq(ev.c.rs, 0)
		eq(ev.pp, 10)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("skill points", function()
	before_boot(on(30))

	it("take the first reading as the baseline, 5 s after the login", function()
		professions({ SMITH, 150 }, { MINE, 90 })
		Mock.Advance(4)
		isNil(saved() and saved().skill)
		Mock.Advance(1)
		deepEq(saved().skill, { [SMITH] = 150, [MINE] = 90 })
		eq(saved().read, true)
		eq(count(), 0)
	end)

	it("gives 5 PP for every point of a primary profession, one event each, at the time of the change", function()
		withProfessions({ SMITH, 150 })
		Mock.StepClock(60)
		rankTo(1, 151)
		local ev = only("ART_SKILL")
		eq(ev.pp, 5)
		eq(ev.k, "sk:9171:151")
		isNil(ev.c.sec)
		isNil(ev.why)
		eq(ev.t, GetServerTime())
		rankTo(1, 154)
		eq(count("ART_SKILL"), 4)
		eq(at("sk:9171:153").pp, 5)
		eq(points(), 20)
	end)

	it("gives 3 PP for a secondary profession: any position after the first two", function()
		withProfessions({ SMITH, 10 }, { MINE, 10 }, false, { HERB, 10 }, { COOK, 10 })
		rankTo(2, 11)
		rankTo(4, 11)
		rankTo(5, 11)
		isNil(at("sk:9172:11").c.sec)
		eq(at("sk:9173:11").c.sec, 1)
		eq(at("sk:9185:11").pp, 3)
		eq(points(), 5 + 3 + 3)
	end)

	it("counts every point once: the same reading, a rank lost and regained, a profession taken again", function()
		withProfessions({ SMITH, 100 })
		rankTo(1, 102)
		changed()
		changed()
		eq(count(), 2)
		rankTo(1, 90)
		eq(saved().skill[SMITH], 102, "a baseline never goes down")
		rankTo(1, 102)
		eq(count(), 2)
		professions()
		changed()
		professions({ SMITH, 1 })
		changed()
		rankTo(1, 102)
		eq(count(), 2, "dropped and learned again")
		rankTo(1, 103)
		eq(count(), 3)
	end)

	it("counts a point once across a /reload, and what changed while the addon was away", function()
		withProfessions({ SMITH, 100 })
		rankTo(1, 101)
		Mock.Reload()
		Mock.Advance(5)
		eq(count(), 1)
		Mock.professions[1].rank = 103
		Mock.Reload()
		Mock.Advance(5)
		eq(count(), 3)
		eq(sum("ART_SKILL"), 15)
	end)

	it("counts the first point of a profession learned after the first reading", function()
		withProfessions({ SMITH, 100 })
		professions({ SMITH, 100 }, { MINE, 1 })
		changed()
		eq(only("ART_SKILL").k, "sk:9172:1")
		rankTo(2, 2)
		eq(count(), 2)
	end)

	it("counts a new profession of a character that had none at the login", function()
		Mock.Advance(5)
		eq(saved().read, true)
		professions({ SMITH, 1 })
		changed()
		eq(only("ART_SKILL").pp, 5)
	end)

	it("takes only the baseline of a profession first seen above rank 1: it may have been hidden before", function()
		withProfessions({ SMITH, 100 })
		professions({ SMITH, 100 }, { MINE, 75 })
		changed()
		eq(count(), 0)
		eq(saved().skill[MINE], 75)
	end)

	it("does not count a profession at rank 1 found by the very first reading", function()
		professions({ SMITH, 1 })
		changed()
		Mock.Advance(5)
		eq(count(), 0)
		eq(saved().skill[SMITH], 1)
	end)

	it("an empty reading before the login one is not the first reading", function()
		changed()
		isNil(saved() and saved().read)
		professions({ SMITH, 1 })
		changed()
		eq(count(), 0)
	end)

	it("ignores a rank of 0, a rank beyond reason and a secret rank", function()
		withProfessions({ SMITH, 0 }, { MINE, 40 })
		isNil(saved().skill[SMITH])
		rankTo(1, 200)
		eq(count(), 0, "the first real rank is the baseline")
		rankTo(2, A().MAX_RANK + 1)
		rankTo(2, Mock.SECRET)
		eq(count(), 0)
		eq(saved().skill[MINE], 40)
		eq(tracker().counts.errors, 0)
		rankTo(2, 41)
		eq(count(), 1)
	end)

	it("reads the rank without modifiers", function()
		withProfessions({ SMITH, 100 })
		Mock.professions[1].modifier = 15
		changed()
		eq(count(), 0)
	end)

	it("a skill point earned while boosted is voided and stays used", function()
		withProfessions({ SMITH, 100 })
		helper(45)
		rankTo(1, 101)
		eq(only("ART_SKILL").pp, 0)
		eq(only("ART_SKILL").why, "BOOST:G")
		alone()
		rankTo(1, 100)
		rankTo(1, 101)
		eq(count(), 1)
		rankTo(1, 102)
		eq(points(), 5)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("a profession at its maximum", function()
	before_boot(on(60))

	it("gives ART_SKILL_MAX 1500 PP once, with the points that led there", function()
		withProfessions({ SMITH, 298 })
		rankTo(1, 299)
		eq(count("ART_SKILL_MAX"), 0)
		rankTo(1, 300)
		local ev = only("ART_SKILL_MAX")
		eq(ev.pp, 1500)
		eq(ev.k, "skm:9171")
		eq(count("ART_SKILL"), 2)
		changed()
		Mock.Reload()
		Mock.Advance(5)
		eq(count("ART_SKILL_MAX"), 1)
		eq(points(), 1510)
	end)

	it("is not the cap of the training rank, and not a profession already there at the first reading", function()
		withProfessions({ SMITH, 74, 75 }, { MINE, 300 })
		rankTo(1, 75)
		changed()
		eq(count("ART_SKILL_MAX"), 0)
	end)

	it("takes the maximum from Data/Professions.lua", function()
		NS.Professions.Set{ MAX_SKILL = 150 }
		withProfessions({ SMITH, 149 })
		rankTo(1, 150)
		eq(only("ART_SKILL_MAX").k, "skm:9171")
		NS.Professions.Set{ MAX_SKILL = 300 }
	end)

	it("is counted once for each profession, a secondary one too", function()
		withProfessions({ SMITH, 299 }, false, false, false, { COOK, 299 })
		rankTo(1, 300)
		rankTo(5, 300)
		eq(count("ART_SKILL_MAX"), 2)
		eq(at("skm:9185").pp, 1500)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("recipes", function()
	before_boot(on(30))

	it("takes the first reading of a profession window as its baseline, without points", function()
		open(SMITH, { [PLAIN] = true, [RARE] = true, [UNLISTED] = false })
		eq(count(), 0)
		deepEq(saved().recipes, { [PLAIN] = SMITH, [RARE] = SMITH })
		notNil(saved().scanned[SMITH])
	end)

	it("reads the window once, a second after the last change", function()
		Mock.OpenTradeSkill(SMITH, { [PLAIN] = true })
		Mock.Advance(0.5)
		Mock.Fire("TRADE_SKILL_LIST_UPDATE")
		Mock.Advance(0.7)
		isNil(saved() and saved().recipes)
		Mock.Advance(1)
		deepEq(saved().recipes, { [PLAIN] = SMITH })
	end)

	it("gives a recipe learned live: 10 + skill / 10, once, keyed by the recipe", function()
		content()
		learn(PLAIN)
		local ev = only("ART_RECIPE")
		eq(ev.k, "rc:92329")
		eq(ev.c.rs, 1)
		eq(ev.pp, 10)
		isNil(ev.why)
		learn(PLAIN)
		open(SMITH, { [PLAIN] = true })
		open(SMITH)
		eq(count(), 1)
		eq(saved().recipes[PLAIN], SMITH, "the window gives its skill line")
	end)

	it("gives a rare recipe five times that, in its place", function()
		content()
		learn(RARE)
		local ev = only("ART_RECIPE_RARE")
		eq(ev.c.rs, 275)
		eq(ev.pp, 187)
		eq(count("ART_RECIPE"), 0)
		eq(count(), 1)
	end)

	it("counts a recipe without a required skill as 0: 10 PP, or 50 if rare (Q26)", function()
		NS.Professions.Set{ recipes = { [RARE] = { rare = true } } }
		learn(UNLISTED)
		learn(RARE)
		eq(only("ART_RECIPE").pp, 10)
		eq(only("ART_RECIPE").c.rs, 0)
		eq(only("ART_RECIPE_RARE").pp, 50)
	end)

	it("never gives a recipe twice when its rare flag changes", function()
		learn(RARE)
		content()
		saved().recipes[RARE] = nil
		learn(RARE)
		eq(count(), 1)
		eq(skipped().CONSUMED, 1)
	end)

	it("counts a recipe a later reading finds, when the event did not come", function()
		content()
		open(SMITH, { [PLAIN] = true, [RARE] = false })
		Mock.recipes.list[RARE] = true   -- learned, and the client said nothing
		Mock.CloseTradeSkill()
		open(SMITH)
		eq(only("ART_RECIPE_RARE").k, "rc:97187")
		Mock.Reload()
		content()
		open(SMITH)
		eq(count(), 1)
	end)

	it("gives each profession its own baseline", function()
		open(SMITH, { [PLAIN] = true })
		open(COOK, { [OTHER] = true })
		eq(count(), 0)
		open(COOK, { [OTHER] = true, [UNLISTED] = true })
		eq(only("ART_RECIPE").k, "rc:92400")
		eq(saved().recipes[UNLISTED], COOK)
	end)

	it("counts a recipe the first reading listed just before its event", function()
		Mock.recipes.list[PLAIN] = true
		open(SMITH)
		eq(count(), 0)
		Mock.Fire("NEW_RECIPE_LEARNED", PLAIN)
		eq(count("ART_RECIPE"), 1)
		Mock.Fire("NEW_RECIPE_LEARNED", PLAIN)
		eq(count(), 1)
	end)

	it("gives nothing for the event of a recipe known long before: the profession was dropped and taken again", function()
		open(SMITH, { [PLAIN] = true })
		Mock.StepClock(A().LEARN_WINDOW + 1)
		learn(PLAIN)
		eq(count(), 0)
		eq(skipped().CONSUMED, 1)
		Mock.Reload()
		learn(PLAIN)
		eq(count(), 0)
	end)

	it("never reads a window that is not the player's own", function()
		for _, source in ipairs({ "linked", "guild", "member", "npc", "changing" }) do
			Mock.recipes.source = source
			open(SMITH, { [PLAIN] = true })
		end
		isNil(saved() and saved().recipes)
		eq(count(), 0)
		eq(skipped().FOREIGN, 5)
		Mock.recipes.source = nil
		open(SMITH, { [PLAIN] = true })
		Mock.recipes.source = "linked"
		open(SMITH, { [PLAIN] = true, [OTHER] = true })
		eq(count(), 0)
		isNil(saved().recipes[OTHER])
	end)

	it("waits for a window that is not ready or still empty", function()
		Mock.recipes.ready = false
		open(SMITH, { [PLAIN] = true })
		isNil(saved() and saved().scanned)
		Mock.recipes.ready = nil
		open(SMITH, {})
		isNil(saved() and saved().scanned and saved().scanned[SMITH])
		open(SMITH, { [PLAIN] = true })
		notNil(saved().scanned[SMITH])
		eq(count(), 0)
		Mock.CloseTradeSkill()
		Mock.Fire("TRADE_SKILL_LIST_UPDATE")
		Mock.Advance(2)
		eq(count(), 0)
	end)

	it("records nothing from a reading that does not say its profession, only from the event", function()
		open(0, { [PLAIN] = true })
		open(0, { [PLAIN] = true, [OTHER] = true })
		eq(count(), 0)
		deepEq(saved().recipes, { [PLAIN] = 0, [OTHER] = 0 })
		deepEq(saved().scanned, {})
		learn(UNLISTED)
		eq(count("ART_RECIPE"), 1)
	end)

	it("takes a first reading with hidden entries as an unfinished baseline", function()
		local info = C_TradeSkillUI.GetRecipeInfo
		C_TradeSkillUI.GetRecipeInfo = function(id) if id == OTHER then return Mock.SECRET end return info(id) end
		open(SMITH, { [PLAIN] = true, [OTHER] = true })
		isNil(saved().scanned[SMITH])
		C_TradeSkillUI.GetRecipeInfo = info
		open(SMITH)
		eq(count(), 0, "what was hidden joins the baseline")
		notNil(saved().scanned[SMITH])
	end)

	-- A window with the recipes 200001..200000+n, all learned; what the client is asked for each of them is counted.
	local function bigWindow(n)
		local list = {}
		for i = 1, n do list[200000 + i] = true end
		local real, calls = C_TradeSkillUI.GetRecipeInfo, { n = 0, frames = {} }
		C_TradeSkillUI.GetRecipeInfo = function(id)
			calls.n = calls.n + 1
			local frame = GetTime()
			calls.frames[frame] = (calls.frames[frame] or 0) + 1
			return real(id)
		end
		return list, calls
	end
	-- A craft with the window open: the client sends the list again.
	local function craftWithWindow(id)
		cast(id)
		Mock.Fire("TRADE_SKILL_LIST_UPDATE")
		Mock.Advance(2)
	end

	it("reads 300 recipes once, in slices, and not again at every craft (#78)", function()
		local list, calls = bigWindow(300)
		open(SMITH, list)
		for i = 1, 10 do craftWithWindow(200000 + i) end
		eq(calls.n, 300, "one reading")
		for _, n in pairs(calls.frames) do truthy(n <= A().SLICE_ITEMS, n .. " in a frame") end
		notNil(saved().scanned[SMITH])
		eq(saved().recipes[200300], SMITH)
		eq(count("ART_RECIPE"), 0)
		eq(count("ART_FIRST_CRAFT"), 10)
	end)

	it("still gives the points of a recipe learned with the window open, once (#78)", function()
		open(SMITH, { [PLAIN] = true, [UNLISTED] = false })
		learn(UNLISTED)
		Mock.Fire("TRADE_SKILL_LIST_UPDATE")
		Mock.Advance(2)
		eq(only("ART_RECIPE").k, "rc:92400")
		eq(saved().recipes[UNLISTED], SMITH, "read again: its skill line is known")
	end)

	it("gives the points of a recipe learned while the window is being read (#78)", function()
		local list = bigWindow(300)
		open(SMITH, list)
		list[UNLISTED] = false
		Mock.OpenTradeSkill(SMITH, list)
		Mock.Advance(1.15)
		learn(UNLISTED)
		Mock.Advance(3)
		eq(only("ART_RECIPE").k, "rc:92400")
	end)

	it("reads again when the number of recipes changes, as after a filter (#78)", function()
		open(SMITH, { [PLAIN] = true })
		Mock.recipes.list[UNLISTED] = true
		Mock.Fire("TRADE_SKILL_LIST_UPDATE")
		Mock.Advance(2)
		eq(only("ART_RECIPE").k, "rc:92400")
	end)

	it("reads the list of another profession shown in the same window (#78)", function()
		open(SMITH, { [PLAIN] = true })
		Mock.recipes.line, Mock.recipes.list[PLAIN], Mock.recipes.list[OTHER] = COOK, nil, true
		Mock.Fire("TRADE_SKILL_LIST_UPDATE")
		Mock.Advance(2)
		deepEq(saved().recipes, { [PLAIN] = SMITH, [OTHER] = COOK })
		eq(count(), 0, "its baseline")
	end)

	it("asks again only for the entries that did not answer, and not for ever (#78)", function()
		local list, calls = bigWindow(100)
		local hidden, answer = true, C_TradeSkillUI.GetRecipeInfo
		C_TradeSkillUI.GetRecipeInfo = function(id)
			local info = answer(id)
			if hidden and id > 200098 then return nil end
			return info
		end
		open(SMITH, list)
		eq(calls.n, 100)
		isNil(saved().scanned[SMITH])
		for _ = 1, A().PARTIAL_TRIES + 5 do craftWithWindow(200001) end
		eq(calls.n, 100 + 2 * A().PARTIAL_TRIES)
		hidden = false
		Mock.CloseTradeSkill()
		open(SMITH)
		notNil(saved().scanned[SMITH])
		eq(count("ART_RECIPE"), 0, "what was hidden joins the baseline")
	end)

	it("finishes the baseline when the missing entries answer with the window open (#78)", function()
		local info, hidden = C_TradeSkillUI.GetRecipeInfo, true
		C_TradeSkillUI.GetRecipeInfo = function(id)
			if hidden and id == OTHER then return Mock.SECRET end
			return info(id)
		end
		open(SMITH, { [PLAIN] = true, [OTHER] = true })
		isNil(saved().scanned[SMITH])
		hidden = false
		Mock.Fire("TRADE_SKILL_LIST_UPDATE")
		Mock.Advance(2)
		notNil(saved().scanned[SMITH])
		deepEq(saved().recipes, { [PLAIN] = SMITH, [OTHER] = SMITH })
		eq(count(), 0)
	end)

	it("keeps nothing of a reading whose window closes or changes before its end (#78)", function()
		local list, calls = bigWindow(300)
		Mock.OpenTradeSkill(SMITH, list)
		while calls.n == 0 do Mock.Advance(0.1) end
		truthy(calls.n < 300, "in the middle")
		Mock.CloseTradeSkill()
		Mock.Advance(3)
		isNil(saved() and saved().scanned and saved().scanned[SMITH])
		open(SMITH)
		notNil(saved().scanned[SMITH])
		eq(count(), 0)
	end)

	it("skips a secret recipe id", function()
		Mock.Fire("NEW_RECIPE_LEARNED", Mock.SECRET)
		eq(count(), 0)
		eq(skipped().SECRET, 1)
		eq(tracker().counts.errors, 0)
	end)

	it("a recipe learned while boosted is voided and stays used", function()
		helper(45)
		learn(PLAIN)
		eq(only("ART_RECIPE").why, "BOOST:G")
		alone()
		learn(PLAIN)
		eq(count(), 1)
		eq(points(), 0)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("crafts", function()
	before_boot(on(30))

	it("gives the first craft of a recipe ART_FIRST_CRAFT only, the later ones ART_CRAFT", function()
		learn(PLAIN)
		Mock.StepClock(2)
		cast(PLAIN, "Cast-1")
		local first = only("ART_FIRST_CRAFT")
		eq(first.pp, 20)
		eq(first.k, "rc:92329")
		eq(count("ART_CRAFT"), 0)
		Mock.StepClock(2)
		cast(PLAIN, "Cast-2")
		local ev = only("ART_CRAFT")
		eq(ev.pp, 2)
		eq(ev.k, "rc:92329#" .. NS.Hash.Short("Cast-2", 8))
		notNil(ev.c.dy)
		eq(count("ART_FIRST_CRAFT"), 1)
	end)

	it("recognises a recipe of a window it read, and after a /reload without the window", function()
		open(SMITH, { [PLAIN] = true })
		Mock.CloseTradeSkill()
		cast(PLAIN)
		eq(count("ART_FIRST_CRAFT"), 1)
		Mock.Reload()
		Mock.StepClock(2)
		cast(PLAIN)
		eq(count("ART_CRAFT"), 1)
	end)

	it("ignores every other spell: gathering, fishing, a recipe not learned, another unit", function()
		open(SMITH, { [PLAIN] = true, [OTHER] = false })
		cast(2575)
		cast(OTHER)
		Mock.Cast(PLAIN, "Cast-p", "party1")
		eq(count(), 0)
		deepEq(skipped(), {})
	end)

	it("counts a cast told twice once", function()
		learn(PLAIN)
		cast(PLAIN, "Cast-1")
		cast(PLAIN, "Cast-1")
		eq(count("ART_FIRST_CRAFT"), 1)
		eq(count("ART_CRAFT"), 0)
		cast(PLAIN, "Cast-2")
		cast(PLAIN, "Cast-2")
		eq(count("ART_CRAFT"), 1)
	end)

	it("names the craft by the clock when the castGUID is secret", function()
		crafted(PLAIN)
		local ms = math.floor(GetTime() * 1000)
		cast(PLAIN, Mock.SECRET)
		eq(only("ART_CRAFT").k, "rc:92329#" .. ms)
		Mock.StepClock(3)
		cast(PLAIN, Mock.SECRET)
		eq(count("ART_CRAFT"), 2)
		eq(tracker().counts.errors, 0)
	end)

	it("skips a secret spell id", function()
		learn(PLAIN)
		cast(Mock.SECRET, "Cast-1")
		eq(count("ART_FIRST_CRAFT"), 0)
		eq(skipped().SECRET, 1)
		eq(tracker().counts.errors, 0)
	end)

	it("gives the same recipe less and less in a day: 2, 1, 1, then nothing", function()
		crafted(PLAIN)
		local got = {}
		for i = 1, 6 do
			cast(PLAIN, "Cast-dr-" .. i)
			got[i] = at("rc:92329#" .. NS.Hash.Short("Cast-dr-" .. i, 8)).pp
			Mock.StepClock(2)
		end
		deepEq(got, { 2, 1, 1, 0, 0, 0 })
		eq(sum("ART_CRAFT"), 4)
	end)

	it("counts the diminishing returns per recipe", function()
		crafted(PLAIN)
		crafted(OTHER)
		cast(PLAIN)
		cast(PLAIN)
		cast(OTHER)
		eq(sum("ART_CRAFT"), 2 + 1 + 2)
	end)

	it("stops at 100 PP of repeated crafts in a day, and starts again the next", function()
		for i = 1, 60 do crafted(93000 + i) end
		for i = 1, 60 do
			cast(93000 + i)
			Mock.StepClock(2)
		end
		eq(sum("ART_CRAFT"), 100)
		eq(count("ART_CRAFT"), 60)
		local capped = 0
		for _, ev in ipairs(events("ART_CRAFT")) do
			if ev.why == "CAP" then capped = capped + 1 end
		end
		eq(capped, 10)
		Mock.StepClock(86400)
		cast(93060)
		eq(sum("ART_CRAFT"), 102)
	end)

	it("applies the diminishing returns and the cap only to ART_CRAFT: skill points are counted once", function()
		withProfessions({ SMITH, 100 })
		-- more than 100 PP of every other rule on one day, then the repeated crafts
		for i = 1, 60 do crafted(93000 + i) end
		for rank = 101, 140 do rankTo(1, rank) end
		changed()
		for round = 1, 2 do
			for i = 1, 60 do
				cast(93000 + i, "Cast-" .. round .. "-" .. i)
				Mock.StepClock(2)
			end
		end
		eq(count("ART_RECIPE"), 60)
		eq(sum("ART_RECIPE"), 600)
		eq(count("ART_FIRST_CRAFT"), 60)
		eq(sum("ART_FIRST_CRAFT"), 1200)
		eq(count("ART_SKILL"), 40)
		eq(sum("ART_SKILL"), 200)
		eq(sum("ART_CRAFT"), 100)
		eq(points(), 600 + 1200 + 200 + 100)
		for _, ev in ipairs(ledger()) do
			if ev.r ~= "ART_CRAFT" then isNil(ev.why, ev.r) end
		end
	end)

	it("a craft while boosted gives nothing: the first one stays used, a repeated one takes no turn of the day",
	function()
		learn(PLAIN)
		helper(45)
		cast(PLAIN)
		eq(only("ART_FIRST_CRAFT").why, "BOOST:G")
		Mock.StepClock(2)
		cast(PLAIN)
		eq(only("ART_CRAFT").why, "BOOST:G")
		alone()
		cast(PLAIN, "Cast-free")
		eq(at("rc:92329#" .. NS.Hash.Short("Cast-free", 8)).pp, 2)
		eq(count("ART_FIRST_CRAFT"), 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the switch and the saved data", function()
	local function everything()
		content()
		withProfessions({ SMITH, 299 })
		rankTo(1, 300)
		open(SMITH, { [PLAIN] = true })
		learn(RARE)
		cast(PLAIN)
		cast(PLAIN)
		Mock.Advance(10)
	end

	it("with the switch off registers nothing, starts no timer, writes nothing and records nothing", function()
		T.boot(function(M) M.features = { artisan = false, backfill = false } end)
		falsy(NS.Features.artisan)
		notNil(tracker())
		deepEq(tracker().listening, {})
		falsy(NS.Timers:Waiting("artisan.login"))
		everything()
		eq(count(), 0)
		falsy(NS.Timers:Waiting("artisan.scan"))
		isNil(AzerothPrestigeCharDB.trackers.artisan)
	end)

	it("listens to the profession events and to the player's casts with the switch on", function()
		T.boot(on())
		local listened = {}
		for event in pairs(tracker().listening) do listened[#listened + 1] = event end
		table.sort(listened)
		deepEq(listened, { "NEW_RECIPE_LEARNED", "SKILL_LINES_CHANGED", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_SHOW",
			"UNIT_SPELLCAST_SUCCEEDED" })
		everything()
		eq(count("ART_SKILL"), 1)
		eq(count("ART_SKILL_MAX"), 1)
		eq(count("ART_RECIPE_RARE"), 1)
		eq(count("ART_FIRST_CRAFT"), 1)
		eq(count("ART_CRAFT"), 1)
		eq(tracker().counts.errors, 0)
	end)

	it("does nothing once the switch goes off", function()
		T.boot(on())
		Mock.OpenTradeSkill(SMITH, { [PLAIN] = true })
		NS.Features.artisan = false
		Mock.Advance(10)
		everything()
		eq(count(), 0)
		isNil(saved() and saved().recipes)
	end)

	it("in read-only mode records nothing and changes no saved data", function()
		T.boot(on())
		NS.Config.readOnly.char = "NEWER_SCHEMA"
		everything()
		eq(count(), 0)
		isNil(AzerothPrestigeCharDB.trackers.artisan and AzerothPrestigeCharDB.trackers.artisan.skill)
		eq(tracker().counts.errors, 0)
		NS.Config.readOnly.char = nil
	end)

	it("starts again with parts of the saved state that have the wrong type", function()
		T.boot(function(M)
			on()(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1,
				trackers = { artisan = { skill = "x", recipes = 5, scanned = true } } } }
		end)
		withProfessions({ SMITH, 100 })
		rankTo(1, 101)
		open(SMITH, { [PLAIN] = true })
		cast(PLAIN)
		eq(count("ART_SKILL"), 1)
		eq(count("ART_FIRST_CRAFT"), 1)
		eq(tracker().counts.errors, 0)
	end)

	it("works with a client that has no profession API", function()
		T.boot(function(M)
			on()(M)
			GetProfessions, C_TradeSkillUI = nil, nil
		end)
		Mock.Advance(5)
		Mock.Fire("SKILL_LINES_CHANGED")
		Mock.Fire("TRADE_SKILL_SHOW")
		Mock.Advance(5)
		eq(count(), 0)
		eq(tracker().counts.errors, 0)
	end)
end)
