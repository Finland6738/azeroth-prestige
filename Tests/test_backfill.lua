-- Trackers/Backfill.lua (M2.7, SPEC-03 §7.9, §7.12.6, SPEC-01 §9.12.2, §17, SPEC-11 Q26, Q27, R11): the one-time
-- import at the first start, source by source, in slices; the welcome; the late imports; a large character within the
-- frame budget; a /reload in the middle; idempotency against the ledger. The content here is made up (never shipped).
-- New in Azeroth Prestige.
--
-- The clock starts at 2026-01-01 00:00:00 UTC; Mock.StepClock moves it without running the timers, Mock.Advance runs
-- them (frames of 0.1 s).
local SMITH, MINE, COOK = 9171, 9172, 9185
local PLAIN, RARE = 92329, 97187                      -- in the sample content
local QUEST_LOW, QUEST_ELITE, QUEST_DATA, QUEST_REP, QUEST_DAILY, QUEST_NOLEVEL = 90700, 90701, 90812, 90813, 90702,
	90703
local FACTION, OTHER_FACTION = 69, 72
local CONTINENT, NODE_A, NODE_B, NODE_C = 9414, 9501, 9502, 9503

local function B() return NS.Backfill end
local function ledger() return AzerothPrestigeCharDB.ledger end
local function bf() return AzerothPrestigeCharDB.trackers.bf end

local function events(rule)
	local out = {}
	for _, ev in ipairs(ledger()) do
		if not rule or ev.r == rule then out[#out + 1] = ev end
	end
	return out
end
local function count(rule) return #events(rule) end
local function at(k, rule)
	for _, ev in ipairs(ledger()) do
		if ev.k == k and (not rule or ev.r == rule) then return ev end
	end
	fail("no event " .. k)
end
local function has(k, rule)
	for _, ev in ipairs(ledger()) do
		if ev.k == k and (not rule or ev.r == rule) then return true end
	end
	return false
end
local function lines(pattern)
	local n = 0
	for _, line in ipairs(Mock.PlainOutput()) do
		if line:find(pattern) then n = n + 1 end
	end
	return n
end
local function welcomes() return lines("Welcome to Azeroth Prestige") end
local function lateLines() return lines("imported %d+ more past activities") end
local HIDDEN = 90704   -- the game uses it as a flag: a level and no title

local ALL = { adventurer = true, pathfinder = true, artisan = true, backfill = true }
local function switches(list)
	return function(M)
		M.features = {}
		for name, v in pairs(list) do M.features[name] = v end
		M.player.level = 60
	end
end

-- The content of the sample, handed to the tables again after every boot (the addon's own tables ship empty).
local function content()
	local sample = T.fixture("content_sample")
	NS.Quests.Set(sample.quests)
	NS.Zones.Set(sample.zones)
	NS.Professions.Set(sample.professions)
end

-- A character that played before the install: quests, standings, professions, a recipe window read, flight paths,
-- explored areas, honorable kills.
local function veteran()
	for _, q in ipairs({ QUEST_LOW, QUEST_ELITE, QUEST_DATA, QUEST_REP, QUEST_DAILY, 90810, 90811 }) do
		Mock.completed[q] = true
	end
	Mock.questData[QUEST_LOW] = { l = 20 }
	Mock.questData[QUEST_ELITE] = { l = 40, elite = true }
	Mock.questData[QUEST_DAILY] = { l = 30, repeatable = true }
	Mock.questData[90810] = { l = 30 }
	Mock.questData[90811] = { l = 30 }
	Mock.reputation.Set({ { factionID = FACTION, standing = 9000, reaction = 6 },
		{ factionID = OTHER_FACTION, standing = 100, reaction = 4 } })
	Mock.professions[1] = { skillLine = SMITH, rank = 3, max = 300 }
	Mock.professions[3] = { skillLine = COOK, rank = 2, max = 300 }
	Mock.taxi.known[CONTINENT] = { NODE_A, NODE_B }
	Mock.map.explored[9411] = { 90362, 90363 }
	Mock.map.explored[9412] = { 90370 }
	Mock.pvp.hk = 1234
end

-- The import 15 s after CORE_READY, and the time to finish it.
local function settle(seconds) Mock.Advance(seconds or 30) end

---------------------------------------------------------------------------------------------------------------------
describe("the constants and the switch", function()
	before_boot(switches({ backfill = false, adventurer = true, pathfinder = true, artisan = true }))

	it("have the values of SPEC-01 §9.12.2 and §17", function()
		eq(B().DELAY, 15)
		eq(B().SLICE_MS, 4)
		eq(B().SLICE_ITEMS, 50)
		eq(B().TL, 2)
		deepEq(B().SOURCES, { "quests", "reputation", "skills", "areas", "taxi", "recipes", "hk" })
	end)

	it("imports nothing and says nothing with the switch off; the trackers still take their baselines", function()
		content()
		veteran()
		settle(60)
		eq(count(), 0)
		isNil(AzerothPrestigeCharDB.trackers.bf)
		eq(welcomes(), 0)
		falsy(B():Run())
		eq(AzerothPrestigeCharDB.trackers.artisan.skill[SMITH], 3, "Artisan took its baseline")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the import of the first start", function()
	before_boot(switches(ALL))

	it("starts 15 s after CORE_READY, not before", function()
		content()
		veteran()
		Mock.Advance(14.9)
		eq(count(), 0)
		settle()
		truthy(count() > 0)
		truthy(bf().started)
	end)

	it("imports every source as BACKFILL events: src BF, tl 2, at the time of the import, no verdict", function()
		content()
		veteran()
		Mock.Advance(15)
		local start = GetServerTime()
		settle()
		for _, ev in ipairs(ledger()) do
			eq(ev.src, "BF", ev.r)
			eq(ev.tl, 2, ev.r)
			isNil(ev.why, ev.r)
			truthy(ev.t >= start - 1 and ev.t <= start + 30, ev.r)
			eq(ev.c.gmx, ev.c.pl, "gmx = pl: no anti-boost context for " .. ev.r)
		end
		for _, source in ipairs(B().SOURCES) do truthy(bf().done[source], source) end
		eq(bf().events, #ledger())
		eq(bf().hk, 1234, "the lifetime HK are only saved, for M5")
		eq(count("VAN_HK"), 0)
	end)

	it("imports the quests at 100%: pl = l, no low-level divisor; elite ones double; repeatable ones never (Q27)", function()
		content()
		veteran()
		settle()
		local low = at("q:" .. QUEST_LOW, "ADV_QUEST")
		eq(low.c.l, 20)
		eq(low.c.pl, 20, "pl = l")
		eq(low.pp, 30, "1.5 x 20, with the player at level 60")
		eq(at("q:" .. QUEST_ELITE, "ADV_QUEST_ELITE").pp, 120)
		local data = at("q:" .. QUEST_DATA, "ADV_QUEST_ELITE")
		eq(data.c.l, 30, "the level and the elite flag of Data/Quests.lua")
		eq(data.pp, 90)
		falsy(has("q:" .. QUEST_REP), "repeatable in Data/Quests.lua")
		falsy(has("q:" .. QUEST_DAILY), "repeatable for the client")
		eq(at("st:c01", "ADV_STORY").pp, 1000, "every quest of the chain is completed")
		falsy(has("st:c02"), "90820 is not completed")
	end)

	it("asks the client for a quest without a level, and leaves it to do when none comes (Q26, #72)", function()
		content()
		Mock.completed[QUEST_NOLEVEL] = true
		Mock.completed[QUEST_LOW] = true
		Mock.questData[QUEST_LOW] = { l = 20 }
		Mock.Advance(15.5)
		truthy(has("q:" .. QUEST_LOW))
		falsy(has("q:" .. QUEST_NOLEVEL), "waiting for its data")
		deepEq(Mock.questLoads, { QUEST_NOLEVEL })
		settle(10)
		falsy(has("q:" .. QUEST_NOLEVEL), "its key is free")
		falsy(NS.Ledger:IsConsumed("ADV_QUEST", "q:" .. QUEST_NOLEVEL))
		isNil(bf().done.quests)
		truthy(bf().done.hk, "the other sources are done")
		falsy(B():Status().running)
		eq(B():Status().noLevel, 1)
		eq(welcomes(), 1)
	end)

	it("uses the level that the loaded quest data gives", function()
		content()
		Mock.completed[QUEST_NOLEVEL] = true
		Mock.Advance(15.5)
		Mock.questData[QUEST_NOLEVEL] = { l = 40 }   -- QUEST_DATA_LOAD_RESULT: the client knows it now
		settle(10)
		eq(at("q:" .. QUEST_NOLEVEL).pp, 60)
	end)

	it("asks for a few quests in a frame, each once (#72)", function()
		for q = 1, 200 do Mock.completed[100000 + q] = true end
		local most, n, real = 0, {}, C_QuestLog.RequestLoadQuestByID
		C_QuestLog.RequestLoadQuestByID = function(questID)
			local frame = GetTime()
			n[frame] = (n[frame] or 0) + 1
			most = math.max(most, n[frame])
			real(questID)
		end
		settle(60)
		eq(#Mock.questLoads, 200)
		eq(most, B().QUEST_REQUESTS)
		local asked = {}
		for _, questID in ipairs(Mock.questLoads) do
			falsy(asked[questID], "asked twice")
			asked[questID] = true
		end
		falsy(B():Status().running)
		eq(B():Status().noLevel, 200)
	end)

	it("takes the level as soon as the client says it is loaded, and then goes on (#72)", function()
		content()
		for q = 1, 20 do Mock.completed[100000 + q] = true end
		Mock.Advance(15.9)
		eq(#Mock.questLoads, 20)
		for q = 1, 19 do Mock.LoadQuest(100000 + q, { l = 20 }) end
		Mock.LoadQuest(100020, nil, false)   -- the client has no such quest: nothing more to wait for
		Mock.Advance(1.5)
		eq(count("ADV_QUEST"), 19)
		eq(at("q:100001").pp, 30)
		eq(at("q:100001").src, "BF")
		eq(welcomes(), 1, "no wait of 5 seconds")
		isNil(bf().done.quests)
		eq(B():Status().noLevel, 1)
	end)

	it("gives the real points to a quest whose level comes after 8 seconds, with a short line (#72)", function()
		content()
		Mock.completed[QUEST_NOLEVEL] = true
		Mock.completed[QUEST_LOW] = true
		Mock.questData[QUEST_LOW] = { l = 20 }
		Mock.Advance(15 + 8)
		eq(welcomes(), 1)
		falsy(has("q:" .. QUEST_NOLEVEL))
		Mock.LoadQuest(QUEST_NOLEVEL, { l = 40 })
		settle(10)
		local ev = at("q:" .. QUEST_NOLEVEL, "ADV_QUEST")
		eq(ev.pp, 60)
		eq(ev.c.pl, 40)
		eq(ev.src, "BF")
		eq(lateLines(), 1)
		eq(bf().late.quests, 1)
		truthy(bf().done.quests, "nothing is left to do")
		eq(bf().events, #ledger())
		Mock.LoadQuest(QUEST_NOLEVEL, { l = 50 })
		settle(10)
		eq(count("ADV_QUEST"), 2, "once")
	end)

	it("tries once in a session, whatever the client keeps saying (#72)", function()
		content()
		Mock.questTitles[QUEST_NOLEVEL] = "A quest"
		Mock.completed[QUEST_NOLEVEL] = true
		settle(40)
		local slices = B():Status().slices
		for _ = 1, 50 do
			Mock.LoadQuest(QUEST_NOLEVEL)
			Mock.LoadQuest(777)
			Mock.Fire("QUEST_DATA_LOAD_RESULT", Mock.SECRET, true)
			Mock.Fire("QUEST_DATA_LOAD_RESULT", QUEST_NOLEVEL, Mock.SECRET)
			Mock.Advance(2)
		end
		eq(#Mock.questLoads, 1)
		truthy(B():Status().slices - slices <= 2, "slices: " .. B():Status().slices - slices)
		eq(count(), 0)
		eq(lateLines(), 0)
		eq(B():Status().noLevel, 1)
	end)

	it("imports the quest at a later start, once the level is known, and only once (#72)", function()
		content()
		Mock.completed[QUEST_NOLEVEL] = true
		settle(40)
		Mock.Relog(3600)
		content()
		settle(40)
		eq(#Mock.questLoads, 1, "asked again in the new session")
		eq(count(), 0)
		Mock.Relog(3600)
		content()
		Mock.Advance(15.5)
		Mock.LoadQuest(QUEST_NOLEVEL, { l = 40 })
		settle(10)
		eq(at("q:" .. QUEST_NOLEVEL).pp, 60)
		truthy(bf().done.quests)
		eq(welcomes(), 1)
		eq(lateLines(), 1)
		NS.Ledger:Compact(GetServerTime() + 90 * 86400)
		eq(count(), 0, "compacted")
		local points = NS.Ledger:Points().ADV
		bf().done.quests = nil                                  -- a second import of everything
		Mock.Reload()
		content()
		settle(40)
		eq(count(), 0)
		eq(NS.Ledger:Points().ADV, points)
	end)

	-- The hidden quests (#124): in the list of the completed ones, and the player never saw them.
	it("never imports a quest that has no title once the client has loaded it (#124)", function()
		Mock.completed[HIDDEN], Mock.completed[QUEST_LOW] = true, true
		Mock.questData[HIDDEN] = { l = 20, title = false }
		Mock.questData[QUEST_LOW] = { l = 20 }
		Mock.Advance(15.5)
		truthy(has("q:" .. QUEST_LOW), "one with a title is imported at once")
		falsy(has("q:" .. HIDDEN))
		deepEq(Mock.questLoads, { HIDDEN })
		Mock.LoadQuest(HIDDEN)
		settle(10)
		eq(count(), 1)
		falsy(NS.Ledger:IsConsumed("ADV_QUEST", "q:" .. HIDDEN), "its key is free")
		truthy(bf().done.quests, "nothing is left to do")
		eq(B():Status().noLevel, 0)
		deepEq(B():Status().noTitle, { HIDDEN })
		contains(table.concat(B():DebugLines(), "\n"), "Completed quests without a title, not imported: 1 (" .. HIDDEN .. ")")
		eq(lines("1 past activities"), 1)
		Mock.Relog(3600)
		settle(40)
		eq(#Mock.questLoads, 0, "not asked again")
		eq(count(), 1)
	end)

	it("imports a quest whose title comes with the answer, also a late one (#124)", function()
		for _, seconds in ipairs({ 15.5, 30 }) do
			T.boot()
			Mock.completed[QUEST_LOW] = true
			Mock.questData[QUEST_LOW] = { l = 20, title = false }   -- the level alone is known
			Mock.Advance(seconds)
			falsy(has("q:" .. QUEST_LOW), "waiting for its title")
			Mock.LoadQuest(QUEST_LOW, { l = 20, title = "A real quest" })
			settle(10)
			eq(at("q:" .. QUEST_LOW).pp, 30)
			truthy(bf().done.quests)
			deepEq(B():Status().noTitle, {})
		end
	end)

	it("loses no quest to a client that is slow: without an answer it tries again at a later login (#124)", function()
		Mock.completed[QUEST_LOW] = true
		Mock.questData[QUEST_LOW] = { l = 20, title = false }
		for _, answer in ipairs({ "none", "no such quest", "secret", "cannot be asked" }) do
			local ask = C_QuestLog.RequestLoadQuestByID
			if answer == "cannot be asked" then C_QuestLog.RequestLoadQuestByID = nil end
			Mock.Advance(16)
			if answer == "no such quest" then Mock.LoadQuest(QUEST_LOW, nil, false) end
			if answer == "secret" then Mock.Fire("QUEST_DATA_LOAD_RESULT", QUEST_LOW, Mock.SECRET) end
			settle(40)
			C_QuestLog.RequestLoadQuestByID = ask
			eq(count(), 0, answer)
			isNil(bf().done.quests, answer)
			eq(B():Status().noLevel, 1, answer)
			deepEq(B():Status().noTitle, {}, answer)
			Mock.Relog(3600)
		end
		Mock.questData[QUEST_LOW] = { l = 20 }
		settle(40)
		eq(at("q:" .. QUEST_LOW).pp, 30)
		truthy(bf().done.quests)
	end)

	it("imports as before when the client cannot say a title at all, or Data/Quests.lua has the quest (#124)", function()
		content()
		Mock.completed[QUEST_LOW], Mock.completed[QUEST_DATA] = true, true
		Mock.questData[QUEST_LOW] = { l = 20 }
		Mock.questData[QUEST_DATA] = { title = false }
		C_QuestLog.GetTitleForQuestID = nil
		Mock.Advance(15.5)
		truthy(has("q:" .. QUEST_LOW))
		truthy(has("q:" .. QUEST_DATA))
		T.boot()
		content()
		Mock.completed[QUEST_DATA] = true
		Mock.questData[QUEST_DATA] = { title = false }
		Mock.Advance(15.5)
		truthy(has("q:" .. QUEST_DATA))
	end)

	it("does not wait when the client cannot be asked (#72)", function()
		content()
		C_QuestLog.RequestLoadQuestByID = nil
		Mock.completed[QUEST_NOLEVEL] = true
		settle(20)
		eq(count(), 0)
		isNil(bf().done.quests)
		falsy(B():Status().running, "no request, no wait")
	end)

	it("does not wait for ever for answers that trickle in (#72)", function()
		content()
		for q = 1, 60 do Mock.completed[100000 + q] = true end
		Mock.Advance(17)
		for q = 1, 60 do
			Mock.LoadQuest(100000 + q, { l = 20 })
			Mock.Advance(4)
			if q == 12 then eq(welcomes(), 1, "the import went on to the other sources") end
		end
		settle(10)
		eq(count("ADV_QUEST"), 60)
		truthy(bf().done.quests)
		eq(welcomes(), 1)
	end)

	it("imports every standing from Friendly to the current one, and nothing below Friendly", function()
		content()
		veteran()
		settle()
		eq(at("rep:69:5").pp, 100)
		eq(at("rep:69:6").pp, 250)
		falsy(has("rep:69:7"))
		falsy(has("rep:72:4"))
		eq(count("ADV_REP_STANDING"), 2)
	end)

	it("imports every skill point, secondary ones at their value, and the maximum", function()
		content()
		veteran()
		Mock.professions[2] = { skillLine = MINE, rank = 300, max = 300 }
		settle()
		eq(count("ART_SKILL"), 3 + 2 + 300)
		eq(at("sk:9171:3").pp, 5)
		eq(at("sk:9185:1").c.sec, 1)
		eq(at("sk:9185:2").pp, 3)
		eq(at("skm:9172", "ART_SKILL_MAX").pp, 1500)
		falsy(has("skm:9171"))
	end)

	it("imports the areas explored at their sample point, then the whole zones and the continent", function()
		content()
		veteran()
		settle()
		eq(count("PAT_AREA"), 3)
		eq(at("zone:9411", "PAT_ZONE_FULL").pp, 300)
		truthy(has("zone:9412", "PAT_ZONE_FULL"))
		eq(at("cont:9414", "PAT_CONTINENT").pp, 2000)
		falsy(has("cont:9424"))
	end)

	it("imports the flight paths known on the continents' maps", function()
		content()
		veteran()
		settle()
		eq(at("node:" .. NODE_A, "PAT_FLIGHT").pp, 60)
		truthy(has("node:" .. NODE_B))
		eq(count("PAT_FLIGHT"), 2)
	end)

	it("never imports boss kills, secrets, crafts, social or trade events", function()
		content()
		veteran()
		settle()
		local allowed = { ADV_QUEST = true, ADV_QUEST_ELITE = true, ADV_STORY = true, ADV_REP_STANDING = true,
			ART_SKILL = true, ART_SKILL_MAX = true, ART_RECIPE = true, ART_RECIPE_RARE = true, PAT_AREA = true,
			PAT_ZONE_FULL = true, PAT_FLIGHT = true, PAT_CONTINENT = true }
		for _, ev in ipairs(ledger()) do truthy(allowed[ev.r], ev.r) end
		for _, cat in ipairs({ "VAN", "DEL", "DIP", "MER", "STE" }) do eq(NS.Ledger:Points()[cat] or 0, 0, cat) end
	end)

	it("shows one combined welcome with the events and the Global rank, and emits BACKFILL_DONE once", function()
		content()
		veteran()
		local done = {}
		NS.Bus:On("BACKFILL_DONE", function(n, points) done[#done + 1] = { n = n, points = points } end)
		settle()
		eq(welcomes(), 1)
		eq(#done, 1)
		eq(done[1].n, #ledger())
		eq(done[1].points.ADV, NS.Ledger:Points().ADV)
		eq(done[1].points.PAT, NS.Ledger:Points().PAT)
		local tier, division = NS.Ladder.StepInfo(NS.Ladder.StepOf(NS.Ledger:GP(), true))
		eq(lines(("%d past activities"):format(#ledger())), 1)
		eq(lines(NS.Ladder.TIERS[tier].name .. " " .. NS.Ladder.DIVISIONS[division]), 1)
		truthy(bf().welcomed)
	end)

	it("welcomes a new character too, with nothing imported", function()
		settle()
		eq(count(), 0)
		eq(welcomes(), 1)
		eq(lines("0 past activities"), 0)
		eq(lines("Nothing to import yet: your activities count from now%."), 1, "the line for who has nothing (#131)")
	end)

	-- What the import says at its end, from the first line of the welcome on.
	local function said()
		settle()
		local out = {}
		for _, line in ipairs(Mock.PlainOutput()) do
			local ours = line:find("^Azeroth Prestige: ") ~= nil   -- not the log lines of a development build
			if ours and (#out > 0 or line:find("Welcome to", 1, true) or line:find("Benvenuto", 1, true)) then
				out[#out + 1] = line
			end
		end
		return table.concat(out, "\n"), #out
	end

	it("says how to open the window, with the button of the minimap only when it is shown (#131)", function()
		for _, case in ipairs({ { true, nil }, { true, true }, { true, false }, { false, nil } }) do
			local ui, hidden = case[1], case[2]
			local label = tostring(ui) .. " " .. tostring(hidden)
			for _, past in ipairs({ true, false }) do
				T.boot(function(M)
					switches(ALL)(M)
					M.features.ui = ui
				end)
				if past then veteran() end
				if hidden ~= nil then NS.Config:Set("account.settings.minimap", { hide = hidden }) end
				local text, n = said()
				eq(n, ui and 2 or 1, "two lines at most: " .. label .. "\n" .. text)
				eq(text:find("/prestige", 1, true) ~= nil, ui, label)
				eq(text:find("minimap", 1, true) ~= nil, ui and not hidden, label)
				if not ui then falsy(text:lower():find("window", 1, true), label) end
			end
		end
	end)

	it("says it in Italian too (#131)", function()
		T.boot(function(M)
			switches(ALL)(M)
			M.features.ui, M.player.locale = true, "itIT"
		end)
		local text, n = said()
		eq(n, 2, text)
		contains(text, "Non c'è ancora nulla da importare")
		contains(text, "/prestige")
		contains(text, "minimappa")
	end)

	it("marks its promotions with src BF, so the celebrations of M3 skip them", function()
		content()
		veteran()
		local promotions = {}
		NS.Bus:On("PROMOTION", function(cat, _, _, _, src) promotions[#promotions + 1] = { cat = cat, src = src } end)
		settle()
		truthy(#promotions > 0)
		for _, p in ipairs(promotions) do eq(p.src, "BF", p.cat) end
	end)

	it("waits out of combat and out of instances", function()
		content()
		veteran()
		Mock.SetCombat(true)
		settle(40)
		eq(count(), 0)
		Mock.SetCombat(false)
		Mock.SetInstance("party")
		settle(20)
		eq(count(), 0)
		Mock.SetInstance(nil)
		settle(20)
		truthy(count() > 0)
		eq(welcomes(), 1)
	end)

	it("adds the events in the same second without running the whole chain again", function()
		content()
		veteran()
		local recomputed = 0
		NS.Bus:On("LEDGER_RECOMPUTED", function() recomputed = recomputed + 1 end)
		settle()
		truthy(count() > 10)
		eq(recomputed, 0)
		local before = NS.Ledger:Points()
		deepEq(NS.Ledger:Recompute(), before, "the points added up are those of the chain")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("a second start and the ledger", function()
	before_boot(switches(ALL))

	it("imports nothing at a second start and shows no second welcome (done-when of M2.7)", function()
		content()
		veteran()
		settle()
		local n, points = #ledger(), NS.Ledger:Points()
		Mock.Relog(3600)
		content()
		settle()
		eq(#ledger(), n)
		deepEq(NS.Ledger:Points(), points)
		eq(welcomes(), 1)
		eq(lateLines(), 0)
		falsy(B():Run(), "every source is done")
	end)

	it("never imports what a tracker already recorded live", function()
		content()
		Mock.Advance(6)                                         -- Artisan's baseline at 5 s: rank 0 professions
		Mock.professions[1] = { skillLine = SMITH, rank = 1, max = 300 }
		Mock.Fire("SKILL_LINES_CHANGED")                        -- just learned: a live point
		Mock.questData[QUEST_LOW] = { l = 20 }
		Mock.TurnIn(QUEST_LOW)                                  -- a live turn-in
		local live = #ledger()
		eq(live, 2)
		settle()
		eq(#ledger(), live, "the quest and the point were consumed")
		isNil(at("q:" .. QUEST_LOW).src)
		isNil(at("sk:9171:1").src)
	end)

	it("a live event after the import is still counted, once", function()
		content()
		veteran()
		settle()
		Mock.SkillUp(1, 4)
		local ev = at("sk:9171:4")
		isNil(ev.src)
		eq(count("ART_SKILL"), 3 + 2 + 1)
	end)

	it("resumes after a /reload in the middle: the unfinished sources again, no duplicate, one welcome", function()
		content()
		veteran()
		Mock.professions[2] = { skillLine = MINE, rank = 300, max = 300 }
		Mock.Advance(15.3)                                      -- a few slices
		local partial = #ledger()
		truthy(partial > 0, "the import started")
		local done = {}
		truthy(bf().done.quests and not bf().done.skills, "in the middle of the skills")
		Mock.Reload()
		content()
		NS.Bus:On("BACKFILL_DONE", function(n, points) done[#done + 1] = { n = n, points = points } end)
		settle()
		local seen = {}
		for _, ev in ipairs(ledger()) do
			falsy(seen[ev.id], "duplicate " .. ev.k)
			seen[ev.id] = true
		end
		eq(count("ART_SKILL"), 3 + 2 + 300)
		eq(count("ADV_REP_STANDING"), 2)
		eq(welcomes(), 1)
		eq(bf().events, #ledger(), "the events of both runs")
		eq(lines(("%d past activities"):format(#ledger())), 1, "the welcome says the whole import (#94)")
		eq(#done, 1)
		eq(done[1].n, #ledger(), "and so does BACKFILL_DONE")
		deepEq(done[1].points, { ADV = NS.Ledger:Points().ADV, ART = NS.Ledger:Points().ART,
			PAT = NS.Ledger:Points().PAT })
		deepEq(AzerothPrestigeCharDB.bad or {}, {}, "nothing set aside by the recompute")
	end)

	it("in read-only mode imports nothing and writes nothing", function()
		content()
		veteran()
		NS.Config.readOnly.char = "NEWER_SCHEMA"
		settle()
		NS.Config.readOnly.char = nil
		eq(count(), 0)
		isNil(AzerothPrestigeCharDB.trackers.bf)
		eq(welcomes(), 0)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("a category switched on later", function()
	before_boot(switches({ backfill = true, adventurer = true, pathfinder = false, artisan = false }))

	it("leaves the sources of a category that is off to do, and imports them when its switch is on", function()
		content()
		veteran()
		settle()
		truthy(bf().done.quests)
		isNil(bf().done.skills)
		isNil(bf().done.areas)
		eq(count("ART_SKILL"), 0)
		eq(welcomes(), 1)
		local before = #ledger()
		Mock.Relog(60, function() Mock.world.features = ALL end)
		content()
		settle()
		truthy(bf().done.skills)
		eq(count("ART_SKILL"), 5)
		truthy(#ledger() > before)
		eq(welcomes(), 1, "still one welcome")
		eq(lateLines(), 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("new content in a later version (SPEC-03 §7.12.6)", function()
	before_boot(switches(ALL))

	it("gives the content key of Data/Quests.lua and Data/Zones.lua, and none to the sources of the server", function()
		eq(NS.Quests.ContentKey(), "1:0:0", "the shipped storylines are empty (Q28)")
		eq(NS.Zones.ContentKey(), "1:0:0", "the shipped zones are empty (Q34)")
		content()
		local sample = T.fixture("content_sample")
		truthy(NS.Quests.ContentKey() ~= "1:0:0")
		truthy(NS.Zones.ContentKey() ~= "1:0:0")
		eq(B().ContentKey("quests"), "Q" .. NS.Quests.ContentKey())
		eq(B().ContentKey("areas"), "Z" .. NS.Zones.ContentKey())
		eq(B().ContentKey("taxi"), B().ContentKey("areas"), "the continents of the flight maps come from Data/Zones.lua")
		for _, source in ipairs({ "reputation", "skills", "recipes", "hk" }) do isNil(B().ContentKey(source), source) end
		local before = B().ContentKey("areas")
		NS.Zones.Set({ version = sample.zones.version + 1, zones = sample.zones.zones })
		truthy(B().ContentKey("areas") ~= before, "a new version is a new key")
		NS.Zones.Set({ version = sample.zones.version, zones = { [1] = { c = 2, areas = { { a = 3, x = 0.5, y = 0.5 } } } } })
		eq(NS.Zones.ContentKey(), sample.zones.version .. ":1:1", "the entries count too, if the version was not raised")
	end)

	it("imports the areas, zones, flight paths and storylines that a later version adds, once, with a short line", function()
		veteran()
		Mock.questData[QUEST_DATA] = { l = 30, elite = true }   -- no table yet: the client says everything (Q26)
		Mock.questData[QUEST_REP] = { l = 30, repeatable = true }
		settle()                                                -- v0.3.0: the tables are empty
		eq(count("PAT_AREA"), 0)
		eq(count("ADV_STORY"), 0)
		eq(count("PAT_FLIGHT"), 0, "no continent known yet")
		truthy(count("ADV_QUEST") > 0)
		eq(welcomes(), 1)
		eq(bf().keys.areas, "Z1:0:0")
		eq(bf().keys.quests, "Q1:0:0")
		isNil(bf().keys.skills, "a source of the server has no key")
		local quests, points = count("ADV_QUEST"), NS.Ledger:Points()
		Mock.Relog(3600)
		content()                                               -- a later version fills the tables
		truthy(B():Status().stale.areas)
		truthy(B():Status().stale.quests)
		isNil(B():Status().stale.skills)
		settle()
		eq(count("PAT_AREA"), 3)
		truthy(has("zone:9411", "PAT_ZONE_FULL"))
		truthy(has("cont:9414", "PAT_CONTINENT"))
		eq(count("PAT_FLIGHT"), 2)
		eq(at("st:c01", "ADV_STORY").src, "BF")
		eq(count("ADV_QUEST"), quests, "the quests already imported are not counted twice")
		for cat, pp in pairs(points) do truthy((NS.Ledger:Points()[cat] or 0) >= pp, cat) end
		eq(welcomes(), 1, "still one welcome")
		eq(lateLines(), 1)
		eq(bf().keys.areas, B().ContentKey("areas"))
		eq(bf().keys.quests, B().ContentKey("quests"))
		eq(bf().events, #ledger())
		deepEq(B():Status().stale, {})
		local seen = {}
		for _, ev in ipairs(ledger()) do
			falsy(seen[ev.r .. ev.k], "twice " .. ev.k)
			seen[ev.r .. ev.k] = true
		end
		deepEq(AzerothPrestigeCharDB.bad or {}, {}, "nothing set aside by the recompute")
	end)

	it("imports with its level a quest the client never gave one, when a later version lists it", function()
		veteran()
		settle()
		falsy(has("q:" .. QUEST_DATA), "no level anywhere: left to do (Q26)")
		isNil(bf().done.quests)
		Mock.Relog(3600)
		content()
		Mock.questData[QUEST_REP] = { l = 30 }
		settle()
		eq(at("q:" .. QUEST_DATA, "ADV_QUEST_ELITE").c.l, 30)
		falsy(has("q:" .. QUEST_REP), "a repeatable one is never imported")
		truthy(bf().done.quests)
		eq(bf().keys.quests, B().ContentKey("quests"))
		eq(welcomes(), 1, "still one welcome")
	end)

	it("imports nothing and says nothing at a start with the same content", function()
		veteran()
		settle()
		Mock.Relog(3600)
		content()
		settle()
		local n, points = #ledger(), NS.Ledger:Points()
		Mock.Relog(3600)
		content()
		falsy(B():Run(), "every source is done with this content")
		settle()
		eq(#ledger(), n)
		deepEq(NS.Ledger:Points(), points)
		eq(lateLines(), 1, "only the line of the first rerun")
		eq(welcomes(), 1)
	end)

	it("runs a source done without a key (saved before the keys) again once, without duplicates", function()
		veteran()
		settle()                                                -- an older build: done = { [source] = t } only
		local done = {}
		for source, t in pairs(bf().done) do done[source] = t end
		bf().keys = nil
		Mock.Relog(3600)
		content()
		settle()
		eq(count("PAT_AREA"), 3, "the areas source ran again")
		truthy(has("st:c01", "ADV_STORY"))
		eq(bf().done.skills, done.skills, "a source of the server stays done")
		truthy(bf().done.areas > done.areas)
		eq(bf().keys.areas, B().ContentKey("areas"))
		eq(lateLines(), 1)
		local n = #ledger()
		bf().keys = nil                                         -- the same content, keys lost again
		Mock.Relog(3600)
		content()
		settle()
		eq(#ledger(), n, "a rerun of the same content imports nothing")
		eq(lateLines(), 1, "and says nothing")
		eq(bf().keys.quests, B().ContentKey("quests"))
		eq(welcomes(), 1)
	end)

	it("waits for the switch of its category before running a source again", function()
		veteran()
		settle()
		Mock.Relog(60, function() Mock.world.features = { backfill = true, adventurer = true, pathfinder = false,
			artisan = true } end)
		content()
		settle()
		eq(count("PAT_AREA"), 0)
		truthy(has("st:c01", "ADV_STORY"))
		eq(bf().keys.areas, "Z1:0:0", "still the key of the empty table")
		Mock.Relog(60, function() Mock.world.features = ALL end)
		content()
		settle()
		eq(count("PAT_AREA"), 3)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("late imports (Q27)", function()
	before_boot(switches(ALL))

	it("imports the recipes of a profession window after its first reading, with a short line", function()
		content()
		veteran()
		settle()
		eq(count("ART_RECIPE"), 0)
		Mock.OpenTradeSkill(SMITH, { [PLAIN] = true, [RARE] = true, [92400] = false })
		Mock.Advance(10)
		eq(at("rc:" .. PLAIN, "ART_RECIPE").pp, 10)
		eq(at("rc:" .. RARE, "ART_RECIPE_RARE").pp, math.floor((10 + 27.5) * 5))
		falsy(has("rc:92400"), "not learned")
		eq(at("rc:" .. PLAIN).src, "BF")
		eq(lateLines(), 1)
		eq(bf().late.recipes, 2)
		Mock.CloseTradeSkill()
		Mock.OpenTradeSkill(SMITH)
		Mock.Advance(10)
		eq(count("ART_RECIPE") + count("ART_RECIPE_RARE"), 2, "a second window imports nothing")
		eq(lateLines(), 1)
	end)

	it("imports the recipes already read before the first start in the main run", function()
		content()
		veteran()
		Mock.Advance(6)
		Mock.OpenTradeSkill(SMITH, { [PLAIN] = true })
		settle()
		truthy(has("rc:" .. PLAIN, "ART_RECIPE"))
		eq(lateLines(), 0)
	end)

	it("imports the nodes of a flight map that the continents' maps did not give", function()
		content()
		veteran()
		Mock.taxi.known[CONTINENT] = nil
		settle()
		eq(count("PAT_FLIGHT"), 0)
		Mock.taxi.nodes[CONTINENT] = { { nodeID = NODE_A, state = 0 }, { nodeID = NODE_C, state = 1 },
			{ nodeID = NODE_B, state = 2 } }
		Mock.OpenTaxi(CONTINENT)
		Mock.Advance(10)
		truthy(has("node:" .. NODE_A))
		truthy(has("node:" .. NODE_C))
		falsy(has("node:" .. NODE_B), "unreachable: not known")
		eq(lateLines(), 1)
	end)

	it("imports the points of a profession that the client lists late, once (#74)", function()
		content()
		settle(40)
		truthy(bf().done.skills, "no profession: done")
		Mock.professions[1] = { skillLine = SMITH, rank = 5, max = 75 }
		Mock.Fire("SKILL_LINES_CHANGED")
		eq(count("ART_SKILL"), 0, "the tracker only takes its baseline")
		Mock.SkillUp(1, 6)
		eq(count("ART_SKILL"), 1)
		isNil(at("sk:9171:6").src, "a live point")
		Mock.Advance(B().LATE_DELAY + 2)
		eq(count("ART_SKILL"), 6)
		for point = 1, 5 do eq(at("sk:9171:" .. point).src, "BF") end
		eq(bf().late.skills, 5)
		eq(lateLines(), 1)
		eq(NS.Ledger:Points().ART, 30)
		Mock.SkillUp(1, 7)
		Mock.Advance(20)
		eq(count("ART_SKILL"), 7)
		eq(lateLines(), 1)
		NS.Ledger:Compact(GetServerTime() + 90 * 86400)
		Mock.Reload()
		content()
		Mock.Fire("SKILL_LINES_CHANGED")
		settle(40)
		eq(count("ART_SKILL"), 0, "all compacted, none again")
		eq(NS.Ledger:Points().ART, 35)
	end)

	it("imports the maximum of a profession listed late", function()
		content()
		settle(40)
		Mock.professions[2] = { skillLine = MINE, rank = 300, max = 300 }
		Mock.Fire("SKILL_LINES_CHANGED")
		settle(30)
		eq(count("ART_SKILL"), 300)
		eq(at("skm:9172", "ART_SKILL_MAX").src, "BF")
	end)

	it("leaves the skills to do while a profession is at rank 0, and imports it at the next start (#74)", function()
		content()
		Mock.professions[1] = { skillLine = SMITH, rank = 0, max = 75 }
		Mock.professions[2] = { skillLine = MINE, rank = 2, max = 75 }
		settle(40)
		eq(count("ART_SKILL"), 2, "the others are imported")
		isNil(bf().done.skills)
		Mock.Relog(3600, function() Mock.world.trackers.professions[1].rank = 4 end)
		content()
		settle(40)
		eq(count("ART_SKILL"), 6)
		truthy(bf().done.skills)
		eq(welcomes(), 1)
		eq(lateLines(), 1)
	end)

	it("leaves a late source to do while the character has no key", function()
		content()
		Mock.professions[1] = { skillLine = SMITH, rank = 0, max = 75 }
		settle(40)
		local real = NS.Config.MyCharKey
		NS.Config.MyCharKey = function() return nil end
		Mock.SkillUp(1, 4)
		Mock.Advance(B().LATE_DELAY + 2)
		NS.Config.MyCharKey = real
		eq(count("ART_SKILL"), 0)
		isNil(bf().done.skills)
	end)

	it("imports it in the same session too, when the client fills the rank in", function()
		content()
		Mock.professions[1] = { skillLine = SMITH, rank = 0, max = 75 }
		settle(40)
		Mock.SkillUp(1, 4)
		Mock.Advance(B().LATE_DELAY + 2)
		eq(count("ART_SKILL"), 4)
		truthy(bf().done.skills)
		eq(lateLines(), 1)
	end)

	it("imports the standings of a faction that shows later", function()
		content()
		veteran()
		settle()
		Mock.reputation.Set({ { factionID = FACTION, standing = 9000, reaction = 6 },
			{ factionID = OTHER_FACTION, standing = 100, reaction = 4 }, { factionID = 81, standing = 1, reaction = 5 } })
		Mock.Advance(10)
		eq(at("rep:81:5").src, "BF")
		eq(bf().late.reputation, 1)
		truthy(bf().done.reputation)
	end)

	-- Counts the late imports by what they read: the calls of a function of the client or of a module.
	local function counted(api, name)
		local real, calls = api[name], { n = 0 }
		api[name] = function(...)
			calls.n = calls.n + 1
			return real(...)
		end
		return calls
	end

	it("queues no import of the standings when no faction is new (#96)", function()
		content()
		veteran()
		settle()
		local slices = B():Status().slices
		local calls = counted(C_Reputation, "GetNumFactions")
		for _ = 1, 10 do Mock.Fire("UPDATE_FACTION") end
		Mock.reputation.Gain(FACTION, 9000, 7)
		Mock.Advance(20)
		eq(calls.n, 1, "the reading of the tracker only")
		eq(B():Status().slices, slices, "no late import")
		isNil(at("rep:69:7").src, "recorded live")
		eq(lateLines(), 0)
	end)

	it("imports a faction that showed just before a /reload at the next start (#96)", function()
		content()
		veteran()
		settle()
		Mock.reputation.list[3] = { factionID = 81, standing = 1, reaction = 6, header = false, name = "Late" }
		Mock.Fire("UPDATE_FACTION")
		Mock.Advance(2)
		eq(AzerothPrestigeCharDB.trackers.adventurer.rep[81], 6, "in the baseline, not imported yet")
		Mock.Reload()
		content()
		settle()
		eq(at("rep:81:5").src, "BF")
		eq(at("rep:81:6").src, "BF")
		eq(count("ADV_REP_STANDING"), 4)
		truthy(bf().done.reputation)
		eq(welcomes(), 1)
	end)

	it("an import does not take a standing gained a moment before, whose reading is still waiting (#96)", function()
		content()
		veteran()
		Mock.player.level = 30
		Mock.Advance(14.5)
		Mock.group.Set{ members = { { level = 45 } } }
		Mock.reputation.Gain(FACTION, 9000, 7)
		Mock.Advance(20)
		local ev = at("rep:69:7")
		isNil(ev.src)
		eq(ev.why, "BOOST:G")
	end)

	it("crafts with the window open do not queue an import of the recipes each time (#78)", function()
		content()
		veteran()
		settle()
		Mock.OpenTradeSkill(SMITH, { [PLAIN] = true, [RARE] = true })
		Mock.Advance(12)
		eq(count("ART_RECIPE") + count("ART_RECIPE_RARE"), 2)
		local slices = B():Status().slices
		for _ = 1, 5 do
			Mock.Cast(PLAIN)
			Mock.Fire("TRADE_SKILL_LIST_UPDATE")
			Mock.Advance(10)
		end
		eq(B():Status().slices, slices)
		eq(lateLines(), 1)
	end)

	it("imports the recipes read just before a /reload, without opening the window again (#78)", function()
		content()
		veteran()
		settle()
		Mock.OpenTradeSkill(SMITH, { [PLAIN] = true })
		Mock.Advance(2)
		falsy(has("rc:" .. PLAIN))
		Mock.CloseTradeSkill()
		Mock.Reload()
		content()
		settle()
		eq(at("rc:" .. PLAIN, "ART_RECIPE").src, "BF")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("a large character and the frame budget (SPEC-01 §17)", function()
	before_boot(switches(ALL))

	-- About 2 000 quests, 5 professions at 300, 400 areas in 20 zones, 60 flight paths (SPEC-03 §7.12.6).
	local function large()
		local zones = {}
		for z = 1, 20 do
			local areas, explored = {}, {}
			for a = 1, 20 do
				local areaID = 80000 + z * 100 + a
				areas[a] = { a = areaID, x = a / 21, y = 0.5 }
				explored[a] = areaID
			end
			zones[9600 + z] = { c = 9700 + (z - 1) % 2, w = 3000, h = 2000, areas = areas, src = "api" }
			Mock.map.explored[9600 + z] = explored
		end
		NS.Zones.Set({ zones = zones })
		for q = 1, 2000 do
			Mock.completed[100000 + q] = true
			Mock.questData[100000 + q] = { l = 1 + q % 60 }
		end
		local nodes = {}
		for n = 1, 60 do nodes[n] = 9800 + n end
		Mock.taxi.known[9700] = nodes
		for i, line in ipairs({ SMITH, MINE, 9173, 9174, COOK }) do
			Mock.professions[i] = { skillLine = line, rank = 300, max = 300 }
		end
	end

	it("imports about 4 000 events within 50 entries and 4 ms a slice, and measures time and size", function()
		large()
		-- A precise clock that moves 0.2 ms each time it is read: the slices end on the time limit, about 20 entries.
		local now = 0
		debugprofilestop = function()
			now = now + 0.2
			return now
		end
		Mock.Advance(15)
		local started, before = GetServerTime(), B():Status().slices
		for _ = 1, 600 do
			Mock.Advance(1)
			if not B():Status().running then break end
		end
		local seconds = GetServerTime() - started
		local status = B():Status()
		for _, source in ipairs(B().SOURCES) do truthy(status.done[source], source) end
		local n = #ledger()
		eq(count("ADV_QUEST"), 2000)
		eq(count("ART_SKILL"), 1500)
		eq(count("ART_SKILL_MAX"), 5)
		eq(count("PAT_AREA"), 400)
		eq(count("PAT_ZONE_FULL"), 20)
		eq(count("PAT_CONTINENT"), 2)
		eq(count("PAT_FLIGHT"), 60)
		eq(n, 2000 + 1500 + 5 + 400 + 20 + 2 + 60)
		truthy(status.slices - before >= n / 25, "a slice ends after 4 ms: " .. (status.slices - before) .. " slices")
		truthy(status.longest <= B().SLICE_MS + 0.5, "the longest slice: " .. status.longest .. " ms")
		eq(welcomes(), 1)
		Mock.Reload()
		local bytes = #(Mock.savedText.AzerothPrestigeCharDB or "")
		T.log(("large character: %d events in %d slices of about 20 entries, %d s of game time at 10 frames a second, "
			.. "saved data %d KB"):format(n, status.slices, seconds, math.ceil(bytes / 1024)))
		truthy(bytes > 0)
	end)

	it("never runs more than 50 entries in one slice, even with a clock that does not move", function()
		large()
		local imported, most = 0, 0
		NS.Bus:On("LEDGER_APPENDED", function() imported = imported + 1 end)
		Mock.Advance(15)
		for _ = 1, 300 do
			local before = imported
			Mock.Advance(Mock.frameStep)
			if imported - before > most then most = imported - before end
		end
		truthy(imported > 0)
		truthy(most <= B().SLICE_ITEMS, "most events in one frame: " .. most)
	end)
end)
