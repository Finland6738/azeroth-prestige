-- /azp import and /azp import undo, as the player uses them (plan E, SPEC-04 §10.9.5-10.9.10): the box, the refusals, the yes, the
-- way back, the mark, and what the saved data is after each of them. I4 and I9 to I24 of §10.9.11; how two histories become one is
-- in Tests/test_backup_join.lua. New in Azeroth Prestige.
local DAY = 86400
local KEY = "Testchar-TestRealm"
local FULL = { l = 30, pl = 30, gmx = 30 }

before_boot(function(M)
	M.features = { adventurer = false, delver = false, pathfinder = false, artisan = false, backfill = false, ui = false }
end)

local function char() return AzerothPrestigeCharDB end
local function copy(value) return NS.Values.Copy(value) end
local function now() return NS.Clock.Epoch() end
local function points() return NS.Ledger:Points() end
local function printed() return table.concat(Mock.PlainOutput(), "\n") end
local function run(line)
	NS.Log.echo = false
	Mock.ClearOutput()
	Mock.Slash(line)
	return printed()
end
local function boss(n) return NS.Ledger:Record("DEL_BOSS", "enc:" .. n, { l = 30, d = 1, g = 5, pl = 30, gmx = 30 }) end
local function quest(id, opts) return NS.Ledger:Record("ADV_QUEST", "q:" .. id, FULL, opts) end
local function bosses(n, from)
	for i = 1, n do
		truthy(boss(from + i))
		Mock.StepClock(61)
	end
end

-- The box -----------------------------------------------------------------------------------------------------------
local function box() return NS.AskBox.Box() end
local function isOpen() return box() ~= nil and box():IsShown() end
local function note() return box().note:GetText() end
local function shown() return box().edit:GetText() end
local function click(index) box().buttons[index]:Click() end
local function button(index) return box().buttons[index]:IsShown() and box().buttons[index]:GetText() or nil end
local CHECKING = "Checking the text…"
local function settle()
	for _ = 1, 400 do
		if not isOpen() or note() ~= CHECKING then return end
		Mock.Advance(0.02)
	end
	error("the check never ended")
end
-- /azp import with this text, up to what the box says of it: a preview, or why not.
local function paste(text)
	eq(run("/azp import"), "")
	truthy(isOpen())
	box().edit:SetText(text)
	click(1)
	settle()
	return note()
end
local ASK = "This is what would change. Import it?"
local function import(text)
	eq(paste(text), ASK, "the preview")
	Mock.ClearOutput()
	click(1)
	contains(printed(), "Your data was imported")
	falsy(isOpen())
	eq(#Mock.errors, 0)
end
local function undo()
	eq(run("/azp import undo"), "")
	contains(note(), "Your points go back")
	click(1)
	contains(printed(), "The import was undone")
	falsy(isOpen())
end

-- The texts ---------------------------------------------------------------------------------------------------------
-- The data of now in the form of a text; `change`, of the data before it is written, whose check code is right all the same.
local function export(change)
	local Text = NS.BackupText
	local data = Text.Tidy(Text.Take(char(), NS.Ledger:Summary(), NS.Compat.Player.Level()), now())
	local at = now()
	if change then at = change(data) or at end
	return Text.Write("0.4.0", at, data)
end
-- The saved file is gone: out of the game, and in again.
local function lose(change)
	local text = export()
	Mock.Relog(3600, function()
		Mock.world.disk.chars = {}
		if change then change() end
	end)
	Mock.Advance(5)
	eq(#char().ledger, 0)
	return text
end
local function story()
	bosses(6, 0)
	quest(1)
	quest(2)
	Mock.Advance(5)
end

-- Everything that is saved, but what the game counts by itself.
local function saved()
	local out = NS.Config.Copy(char())
	out.played = nil
	return out
end
local HISTORY = { "id", "joined", "createdAt", "rv", "points", "peak", "ledger", "compact", "oneTime", "imported" }

describe("import", function()
	it("the preview says whose text it is and what changes, and nothing is written before the yes", function()
		story()
		local before = saved()
		local id = char().id
		local text = lose()
		boss(50)
		local here = saved()
		eq(run("/azp import"), "")
		contains(box().title:GetText(), "Import your data")
		contains(note(), "Nothing changes until you say yes")
		eq(button(1), "Check")
		eq(button(2), "Cancel")
		eq(shown(), "")
		box().edit:SetText(text)
		click(1)
		settle()
		eq(note(), ASK)
		local preview = shown()
		contains(preview, "Text of Testchar-TestRealm, made on ")
		contains(preview, "Delver: 30, then 210")
		contains(preview, "Adventurer: 0, then " .. before.points.ADV)
		contains(preview, "Vanguard: 0, the same")
		contains(preview, "Global Prestige: ")
		contains(preview, "Events that are added: 8.")
		contains(preview, "Other players will see that you imported your data.")
		contains(preview, "You can go back for 7 days, with /azp import undo.")
		falsy(preview:find("too old", 1, true))
		falsy(preview:find("no longer go back", 1, true))
		eq(button(1), "Import")
		eq(button(2), "Cancel")
		deepEq(saved(), here, "nothing is written before the yes")
		-- what is typed in the preview does not stay
		Mock.TypeInto(box().edit, "x")
		eq(shown(), preview)

		click(1)
		falsy(isOpen())
		contains(printed(), "Your data was imported. To go back: /azp import undo.")
		eq(char().id, id)
		eq(points().DEL, 210)
		eq(points().ADV, before.points.ADV)
		eq(NS.Config:Char(), char(), "the addon works on what the game saves")
		deepEq(NS.Ledger:Summary().covered, points())
		falsy(NS.Plausibility.IsUncovered(NS.Ledger:Summary()))
		Mock.Reload()
		eq(points().DEL, 210, "and after a /reload")
		eq(Mock.errors[1], nil)
	end)

	it("the same text twice: NOTHING", function()
		story()
		local text = lose()
		import(text)
		local after = saved()
		eq(paste(text), "You already have everything in this text.")
		truthy(isOpen())
		eq(shown(), text, "the text is still there")
		Mock.Advance(1)
		deepEq(saved(), after, "neither the mark nor what one can go back to")
	end)

	it("restore: nothing is celebrated, and what waited does not come again", function()
		bosses(30, 0)
		Mock.Advance(60)
		local text = lose()
		local peak = NS.BackupText.Open(text, { now = now(), rv = 1 }).data.peak.DEL
		Mock.SetCombat(true)                    -- nothing is shown in a fight: the promotions wait
		bosses(20, 100)
		local waiting = char().celebrationQueue
		truthy(waiting and waiting[1].items[1].to <= peak)
		Mock.SetCombat(false)
		local heard = {}
		NS.Bus:On("PROMOTION", function(cat) heard[#heard + 1] = cat end)
		NS.Bus:On("CELEBRATION_STARTED", function() heard[#heard + 1] = "shown" end)
		eq(paste(text), ASK)
		heard = {}
		click(1)
		deepEq(heard, {})
		isNil(char().celebrationQueue)
		truthy(char().peak.DEL > peak, "the two together reach a new rank, which is not celebrated either")
		Mock.Advance(60)
		deepEq(heard, {})
	end)

	it("restore: the highest ranks that come back are not celebrated, neither then nor with the next event", function()
		T.boot(function(M)
			M.SetServerTime(1767225600 + 500 * DAY)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 2, charKey = KEY, createdAt = 1767225600 } }
		end)
		local n = math.ceil(NS.Ladder.LEGEND_THRESHOLD / NS.Ruleset.Points(1, "DEL_PROGRESS", { g = 40 }))
		for i = 1, n do
			local ev = { id = ("%016x"):format(i), t = now() - 9 * DAY + i, r = "DEL_PROGRESS", k = "raid:" .. i, c = { g = 40 }, rv = 1, tl = 1 }
			char().ledger[i], char().oneTime["DEL_PROGRESS:raid:" .. i] = ev, ev.t
			ev.pp = NS.Ruleset.Points(1, ev.r, ev.c)
			char().points.DEL = char().points.DEL + ev.pp
		end
		char().peak.DEL = NS.Ladder.StepOf(char().points.DEL)
		char().peak.GP = NS.Ladder.StepOf(NS.Scoring.GlobalPrestige(char().points), true)
		NS.Ledger:Recompute({ always = true })
		local peak = copy(char().peak)
		eq(peak.DEL, NS.Ladder.STEPS)
		notNil(NS.Ladder.ApexFor(char().points.DEL))
		local text = lose()
		local heard = {}
		NS.Bus:On("PROMOTION", function(cat) heard[#heard + 1] = cat end)
		NS.Bus:On("CELEBRATION_STARTED", function() heard[#heard + 1] = "shown" end)
		import(text)
		deepEq(char().peak, peak)
		truthy(boss(5))
		Mock.Advance(60)
		deepEq(heard, {})
		undo()
		Mock.Advance(60)
		deepEq(heard, {}, "nor with the way back")
	end)

	it("a celebration that plays when the data changes ends there, and does not come again", function()
		bosses(30, 0)
		Mock.Advance(60)
		local text = lose()
		bosses(8, 100)
		for _ = 1, 200 do
			if NS.CelebrationQueue.State() == "PLAYING" then break end
			Mock.Advance(0.1)
		end
		eq(NS.CelebrationQueue.State(), "PLAYING")
		import(text)
		eq(NS.CelebrationQueue.State(), "IDLE")
		local heard = NS.Bus:Count("CHARACTER_REGISTERED")
		NS.CelebrationQueue.Attach()
		eq(NS.Bus:Count("CHARACTER_REGISTERED"), heard, "it listens once")
		isNil(NS.CelebrationQueue.Current())
		isNil(char().celebrationQueue)
	end)

	it("merge: a promotion is celebrated", function()
		local text = export(function(data)
			for i = 1, 8 do data.ledger[i] = { id = ("%016x"):format(i), t = now() - 100 + i, r = "DEL_BOSS", k = "enc:" .. i,
				c = { l = 30, d = 1, g = 5, pl = 30, gmx = 30 }, pp = 30, rv = 1, tl = 1 } end
			data.points.DEL = 240
			data.peak.DEL = NS.Ladder.StepOf(240)
			data.peak.GP = NS.Ladder.StepOf(NS.Scoring.GlobalPrestige(data.points), true)
		end)
		bosses(8, 100)
		local had = char().peak.DEL
		local heard = {}
		NS.Bus:On("PROMOTION", function(cat, from, to) if cat == "DEL" then heard[#heard + 1] = { from, to } end end)
		import(text)
		local to = NS.Ladder.StepOf(480)
		truthy(to > had)
		deepEq(heard, { { had, to } })
		eq(char().peak.DEL, to)
	end)

	it("same id, another key: accepted", function()
		story()
		local text = export(function(data) data.charKey = "Othername-OtherRealm" end)
		boss(70)
		eq(paste(text), "You already have everything in this text.", "the same history under an older name")
		local new = export(function(data)
			data.charKey = "Othername-OtherRealm"
			data.ledger[#data.ledger + 1] = { id = "abc", t = now(), r = "DEL_BOSS", k = "enc:99", c = { l = 30, pl = 30, gmx = 30 },
				pp = 30, rv = 1, tl = 1 }
			data.points.DEL = data.points.DEL + 30
		end)
		import(new)
		eq(char().charKey, KEY)
	end)

	it("an event between the preview and the yes is kept", function()
		story()
		local text = lose()
		eq(paste(text), ASK)
		boss(60)
		click(1)
		eq(points().DEL, 210)
		eq(#char().ledger, 9)
	end)

	it("a text with more than one line, and spaces a mail has added, is read", function()
		story()
		local text = lose()
		local broken = text:gsub("(" .. ("."):rep(70) .. ")", "%1\r\n ")
		truthy(broken:find("\n", 1, true))
		import(broken)
	end)

	it("the box without the focus, and a very long text: nothing is done until Check is pressed", function()
		run("/azp import")
		local reads, get = 0, box().edit.GetText
		box().edit.GetText = function(...)
			reads = reads + 1
			return get(...)
		end
		box().edit:ClearFocus()
		for i = 1, 200 do Mock.TypeInto(box().edit, ("x"):rep(i * 5000)) end
		Mock.Advance(1)
		eq(reads, 0, "nobody looks at the text while it is pasted")
		truthy(isOpen())
		box().edit.GetText = nil
		box().edit:SetText(("x"):rep(1048577))
		click(1)
		settle()
		eq(note(), "This text is too long to be an export.")
	end)

	it("closed while it checks, or with Cancel: nothing happens, and nothing is left behind", function()
		story()
		local text = lose()
		local here = saved()
		run("/azp import")
		box().edit:SetText(text)
		click(1)
		box():Hide()
		Mock.Advance(5)
		falsy(isOpen(), "it does not open again")
		eq(paste(text), ASK)
		click(2)
		falsy(isOpen())
		eq(shown(), "", "a long text is not kept")
		deepEq(saved(), here)
		run("/azp import")
		eq(shown(), "")
		eq(button(1), "Check")
	end)

	it("a /reload or a logout between the preview and the yes leaves nothing behind", function()
		for _, leave in ipairs({ function() Mock.Reload() end, function() Mock.Relog(60) end }) do
			T.boot()
			story()
			local text = lose()
			local here = saved()
			eq(paste(text), ASK)
			leave()
			Mock.Advance(5)
			deepEq(saved(), here)
			falsy(isOpen())
		end
	end)

	it("the text is neither saved nor logged", function()
		story()
		local text = lose()
		quest(77, { src = "BF" })
		import(text)
		paste((text:gsub("Testchar", "Testchaz")))
		local lines = NS.Log.Lines and NS.Log.Lines() or {}
		for _, line in ipairs(lines) do
			for _, secret in ipairs({ "Testcha", "AzerothPrestige\",", "enc:1" }) do falsy(tostring(line):find(secret, 1, true), line) end
		end
		local function look(value)
			if type(value) == "string" then falsy(value:find('"format"', 1, true)) end
			if type(value) == "table" then for k, v in pairs(value) do look(k) look(v) end end
		end
		look(AzerothPrestigeCharDB)
		look(AzerothPrestigeDB)
	end)

	it("in slices: one check at a time, a fight stops it, and what is earned meanwhile is in the preview", function()
		-- a computer on which every look at the precise clock takes two milliseconds: two pieces of work in a frame
		local ms = 0
		local function slow()
			debugprofilestop = function()
				ms = ms + 2
				return ms
			end
		end
		T.boot(slow)
		for i = 1, 150 do quest(i) end
		local text = lose()
		slow()
		run("/azp import")
		box().edit:SetText(text)
		click(1)
		eq(note(), CHECKING)
		eq(box().buttons[1]:IsEnabled(), false)
		Mock.Advance(0.02)
		Mock.SetCombat(true)
		for _ = 1, 100 do Mock.Advance(0.02) end
		eq(note(), CHECKING, "it waits for the end of the fight")
		boss(50)
		Mock.SetCombat(false)
		Mock.Advance(1)
		settle()
		eq(note(), ASK)
		eq(box().buttons[1]:IsEnabled(), true)
		contains(shown(), "Delver: 30, the same")
		contains(shown(), "Events that are added: 150.")
		-- pressed again and closed half way
		run("/azp import")
		box().edit:SetText(text)
		click(1)
		Mock.Advance(0.02)
		eq(note(), CHECKING, "still at work")
		run("/azp import")
		eq(box().buttons[1]:IsEnabled(), true, "the command starts again")
		for _ = 1, 400 do Mock.Advance(0.02) end        -- more frames than the whole check takes
		contains(note(), "Nothing changes until you say yes")
	end)

	it("without frames for the jobs it is checked in one go", function()
		story()
		local text = lose()
		local lib = LibStub("AzerothLib-Jobs-1.0")
		run("/azp import")
		box().edit:SetText(text)
		local meta = getmetatable(lib:New("x")) or {}
		local jobs = type(meta.__index) == "table" and meta.__index or lib
		local real = jobs.Run
		jobs.Run = function() return nil end
		click(1)
		jobs.Run = real
		eq(note(), ASK)
	end)

	it("in Italian, and under the command's usage", function()
		contains(run("/azp import foo"), "Usage: /azp import, or /azp import undo")
		contains(run("/azp import undo now"), "Usage: /azp import, or /azp import undo")
		T.boot(function(M) M.player.locale = "itIT" end)
		run("/azp import")
		contains(note(), "Incolla qui il testo di un export")
		eq(button(1), "Controlla")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The refusals
---------------------------------------------------------------------------------------------------------------------
describe("refused", function()
	-- Every refusal leaves the saved data as it was, field by field.
	local function refusal(text, words, label)
		local here = saved()
		contains(paste(text), words, label)
		truthy(isOpen(), label)
		eq(shown(), text, "the text is still there")
		Mock.Advance(1)
		deepEq(saved(), here, label)
		eq(#Mock.errors, 0, label)
	end

	it("READONLY, NOT_READY, COMBAT, SIMULATED: the command says so, and so do the check and the yes", function()
		story()
		local text = lose()
		local Config = NS.Config
		local level = UnitLevel
		local cases = {
			{ "Your saved data comes from a newer version", function() Config.readOnly.char = "NEWER" end, function() Config.readOnly.char = nil end },
			{ "The game has not told who you are yet", function() Config.myKey = nil end, function() Config.myKey = KEY end },
			{ "The game has not told who you are yet", function() Config.undecided = true end, function() Config.undecided = nil end },
			{ "The game has not told who you are yet", function() UnitLevel = function() end end, function() UnitLevel = level end },
			{ "Not during a fight.", function() Mock.SetCombat(true) end, function() Mock.SetCombat(false) end },
			{ "Remove the simulated events first.", function() truthy(NS.Ledger:Record("DEL_BOSS", "enc:1", FULL, { src = "SIM" })) end,
				function() NS.Ledger:ClearSim() end },
		}
		for _, case in ipairs(cases) do
			if box() then box():Hide() end
			local words, on, off = case[1], case[2], case[3]
			local here = saved()
			on()
			contains(run("/azp import"), words)
			falsy(isOpen(), words)
			off()
			run("/azp import")
			box().edit:SetText(text)
			on()
			click(1)
			contains(note(), words)
			off()
			eq(paste(text), ASK)
			on()
			click(1)
			contains(note(), words)
			truthy(isOpen())
			off()
			char().dev = nil
			deepEq(saved(), here, words)
		end
		click(1)
		eq(points().DEL, 180, "with none of them the same yes works")
	end)

	it("what the text itself says", function()
		story()
		local text = export()
		refusal(" \n ", "Paste the text of an export first.")
		refusal("hello", "This is not an export of Azeroth Prestige.")
		refusal(text:sub(1, -2), "The text is incomplete")
		refusal((text:gsub('"pp":30', '"pp":31', 1)), "The text was changed after the export.")
		refusal(export(function(data) data.ledger[1].tl = 9 end), "The text does not hold valid data.")
		refusal(export(function(data) data.rv = 99 end), "This text comes from a newer version")
	end)

	it("OTHER_CHAR", function()
		story()
		local text = export(function(data) data.charKey = "Jaina-TestRealm" end)
		lose()
		refusal(text, "This text belongs to another character.")
		-- a character that lost its data and has another name or realm now is not told from another one (a declared limit)
	end)

	it("FORMER by id, and by time", function()
		story()
		local id, text = char().id, export()
		local older = export(function(data)
			data.id = "0123456789abcdef"
			return now() - 5
		end)
		Mock.Relog(3600, function()
			Mock.player.guid, Mock.player.level = "Player-1-0000B002", 1
		end)
		Mock.Advance(5)
		eq(char().former[1].id, id)
		Mock.player.level = 60
		refusal(text, "This text belongs to a deleted character with the same name.")
		refusal(older, "This text belongs to a deleted character with the same name.")
		-- a text made by the character that plays is not
		story()
		local own = lose()
		eq(paste(own), ASK)
	end)

	it("NEW_CHAR by level and by time played; 120 seconds are forgiven; without the time played the level decides", function()
		story()
		lose()
		local played = NS.Config.played
		notNil(played)
		-- another history, of the same name
		local function with(change)
			return export(function(data)
				data.id, data.createdAt = "0123456789abcdef", data.createdAt - 100
				data.points.DEL = 30
				data.ledger = { { id = "a", t = now() - 50, r = "DEL_BOSS", k = "enc:1", c = { l = 30, pl = 30, gmx = 30 }, pp = 30, rv = 1, tl = 1 } }
				change(data)
			end)
		end
		refusal(with(function(data) data.level = 61 end), "This character is younger than the one of the text.")
		refusal(with(function(data) data.played = played + 121 end), "This character is younger than the one of the text.")
		eq(paste(with(function(data) data.played = played + 120 end)), ASK)
		NS.Config.played, char().played = nil, nil
		refusal(with(function(data) data.played = 5 end), "The game has not told who you are yet.")
		refusal(with(function(data) data.level, data.played = 61, nil end), "This character is younger than the one of the text.")
		eq(paste(with(function(data) data.level, data.played = 60, nil end)), ASK)
	end)

	it("IMPLAUSIBLE, one for each check", function()
		story()
		local cases = {
			C2 = function(data) data.peak.DEL = 40 end,
			C3 = function(data) data.ledger[#data.ledger + 1] = { id = "f", t = now(), r = "STE_COMMENDX", pp = 30000, rv = 1 }
				data.points.STE = 30000 end,
			C7 = function(data) data.points.VAN = 5000 end,
			C9 = function(data) data.compact["PAT_FLIGHT:node:1"] = { n = 400, pp = 60, t1 = 1, t2 = 2 }
				data.points.PAT = 60 end,
			C10 = function(data)
				data.ledger[#data.ledger + 1] = { id = "f", t = now(), r = "VAN_UNKNOWN", c = { pl = 30, gmx = 60 }, pp = 10, rv = 1 }
				data.points.VAN = 10 end,
		}
		for name, change in pairs(cases) do
			refusal(export(change), "The numbers of this text cannot be true.", name)
			local last = NS.Log.Lines and table.concat(NS.Log.Lines(), "\n") or name
			contains(last, name)
		end
		-- points written by hand in an event are counted again, so they are not explained by it
		refusal(export(function(data)
			data.ledger[1].pp = 9000
			data.points.DEL = data.points.DEL + 8970
		end), "The numbers of this text cannot be true.")
	end)

	it("FAILED changes nothing: an error in every step before the data is in its place", function()
		story()
		local text = lose()
		boss(50)
		local here, was = saved(), char()
		local steps = {
			{ NS.BackupJoin, "Whose" }, { NS.BackupJoin, "Of" }, { NS.LedgerIndex, "Recount" }, { NS.LedgerEvents, "Sort" },
			{ NS.LedgerCompaction, "Totals" }, { NS.LedgerCompaction, "Watermark" }, { NS.Ladder, "StepOf" },
			{ NS.Scoring, "GlobalPrestige" }, { NS.Config, "PutHistory" },
		}
		for _, step in ipairs(steps) do
			local owner, name = step[1], step[2]
			eq(paste(text), ASK, name)
			local real = owner[name]
			owner[name] = function() error("broken") end
			click(1)
			owner[name] = real
			eq(note(), "Something went wrong. Nothing was changed.", name)
			truthy(isOpen(), name)
			eq(char(), was, name .. ": not even another table")
			deepEq(saved(), here, name)
		end
		for _, name in ipairs({ "Open", "Read" }) do      -- and while the text is read
			local real = NS.BackupText[name]
			NS.BackupText[name] = function() error("broken") end
			eq(paste(text), "Something went wrong. Nothing was changed.")
			NS.BackupText[name] = real
			deepEq(saved(), here, name)
		end
	end)

	it("an error in the recount after the data is in its place puts the old data back", function()
		story()
		local text = lose()
		boss(50)
		local here, was = saved(), char()
		eq(paste(text), ASK)
		local real, calls = NS.LedgerIndex.Recount, 0
		-- the join counts with it twice at least; the last call is that of Ledger:Recompute
		local put = NS.Config.PutHistory
		NS.Config.PutHistory = function(...)
			local old = put(...)
			NS.LedgerIndex.Recount = function(...)
				calls = calls + 1
				if calls == 1 then error("broken") end
				return real(...)
			end
			return old
		end
		click(1)
		NS.Config.PutHistory, NS.LedgerIndex.Recount = put, real
		eq(note(), "Something went wrong. Nothing was changed.")
		eq(char(), was)
		eq(NS.Config:Char(), was)
		deepEq(saved(), here)
		truthy(boss(51), "and the ledger goes on with it")
		eq(points().DEL, 60)
		click(1)
		eq(points().DEL, 240, "the same yes works now")
	end)

	it("a listener that breaks, or the compaction, leaves the new data whole", function()
		story()
		local text = lose()
		for _, event in ipairs({ "LEDGER_RECOMPUTED", "CHARACTER_REGISTERED", "POINTS_CHANGED" }) do
			NS.Bus:On(event, function() error("a broken listener") end)
		end
		NS.Ledger.ScheduleCompaction = function() error("broken") end
		eq(paste(text), ASK)
		click(1)
		falsy(isOpen())
		eq(points().DEL, 180)
		eq(#char().ledger, 8)
		notNil(char().before)
		notNil(char().imported)
	end)

	it("NO_BOX", function()
		story()
		local here = saved()
		NS.Compat.UI.CreateFrame = function() end
		contains(run("/azp import"), "The window cannot be opened.")
		deepEq(saved(), here)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- What stays, and who keeps a table of the character
---------------------------------------------------------------------------------------------------------------------
describe("the rest of the character", function()
	it("trackers, settings, boost, former and bad are those of now", function()
		story()
		char().trackers.pathfinder = { old = true }
		local text = lose()
		char().trackers.pathfinder = { areas = { 1, 2 } }
		char().boost.quests[5] = { t = 1, g = "A1" }
		char().settings.featuredCategory = "PAT"
		char().former = { { why = "LEVEL", at = 1, id = "ff", data = {} } }
		char().bad[1] = { why = "DUP", at = 5, from = "ledger", e = {} }
		char().witness, char().profileVersion, char().unknownField = { n = 1, by = {} }, 7, "of a later version"
		local here = saved()
		import(text)
		for key, value in pairs(here) do
			local isHistory = false
			for _, field in ipairs(HISTORY) do isHistory = isHistory or field == key end
			if not isHistory and key ~= "celebrationQueue" then deepEq(char()[key], value, key) end
		end
	end)

	it("no tracker counts again after an import, nor after the way back, and all of them go on with the new data", function()
		local function world(M)
			M.features = { adventurer = true, pathfinder = true, backfill = true, network = true, ui = true }
			M.player.level = 30
			for _, id in ipairs({ 701, 702, 703 }) do M.completed[id], M.questData[id] = true, { l = 20 } end
			M.questData[704], M.questData[705] = { l = 30 }, { l = 30 }
			M.reputation.Set({ { factionID = 69, standing = 9000, reaction = 6 } })
		end
		T.boot(world)
		Mock.Advance(60)
		bosses(3, 0)
		quest(900)
		local before = points()
		local text = lose(function() Mock.completed[702] = true end)
		Mock.Advance(60)
		NS.MainFrame:Open("profile", "overview")
		Mock.Advance(2)
		local function shownPoints()
			local found = {}
			local function look(frame)
				for _, region in ipairs({ frame:GetRegions() }) do
					if region.GetText and region:GetText() then found[#found + 1] = region:GetText() end
				end
				for _, child in ipairs({ frame:GetChildren() }) do look(child) end
			end
			look(NS.MainFrame.frame.holders["profile:overview"])
			return table.concat(found, "\n")
		end
		local function checks(label)
			local had, events = points(), #char().ledger
			Mock.Advance(2)
			contains(shownPoints(), tostring((NS.Ledger:GP())), label .. ": the open page shows the new points")
			Mock.Advance(120)
			deepEq(points(), had, label .. ": nothing is counted again")
			eq(#char().ledger, events, label)
			eq(NS.Config:Char(), char())
			eq(#Mock.errors, 0, label)
		end
		import(text)
		checks("import")
		for cat, pp in pairs(before) do truthy(points()[cat] >= pp) end
		-- a quest turned in now is recorded in the new data
		local adv = points().ADV
		Mock.TurnIn(704, 1000, 0)
		Mock.Advance(5)
		truthy(points().ADV > adv)
		notNil(char().oneTime["ADV_QUEST:q:704"])
		-- what the network says is of it
		local profile
		NS.SyncProfile.With(function(p) profile = p end)
		Mock.Advance(5)
		deepEq(profile.head.pts, points())
		undo()
		checks("undo")
		notNil(char().oneTime["ADV_QUEST:q:704"])
		isNil(char().oneTime["ADV_QUEST:q:900"])
		Mock.TurnIn(705, 1000, 0)
		Mock.Advance(5)
		notNil(char().oneTime["ADV_QUEST:q:705"])
		deepEq(NS.Ledger:Summary().covered, points())
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The way back
---------------------------------------------------------------------------------------------------------------------
describe("undo", function()
	it("the data of before, field by field", function()
		story()
		local text = lose()
		boss(50)
		local here = saved()
		import(text)
		eq(run("/azp import undo"), "")
		contains(box().title:GetText(), "Undo the import")
		contains(shown(), "Delver: 210, then 30")
		contains(shown(), "Nothing was earned since the import.")
		contains(shown(), "To have them again you need the text.")
		eq(button(1), "Undo")
		notNil(char().before, "nothing changes before the yes")
		eq(points().DEL, 210)
		local heard = 0
		NS.Bus:On("LEDGER_RECOMPUTED", function() heard = heard + 1 end)
		NS.Bus:On("PROMOTION", function() error("nothing is celebrated") end)
		click(1)
		eq(heard, 1, "who shows the points is told")
		deepEq(saved(), here)
		eq(#Mock.errors, 0)
		contains(run("/azp import undo"), "There is no import to undo.")
		-- and the text can come again
		import(text)
		eq(points().DEL, 210)
	end)

	it("what was earned since is kept", function()
		story()
		local text = lose()
		import(text)
		Mock.StepClock(DAY)
		bosses(2, 80)
		run("/azp import undo")
		contains(shown(), "Events since the import, which stay: 2.")
		click(1)
		eq(points().DEL, 60)
		eq(#char().ledger, 2)
	end)

	it("the import of the past looks again at what it left because the text had it", function()
		local function world(M)
			M.features = { adventurer = true, backfill = true, ui = false }
			M.player.level = 30
			for _, id in ipairs({ 701, 702, 703 }) do M.completed[id], M.questData[id] = true, { l = 20 } end
		end
		T.boot(world)
		Mock.Advance(60)
		local past = points().ADV
		truthy(past > 0)
		local text = export()
		Mock.Relog(3600, function() Mock.world.disk.chars = {} end)
		for _ = 1, 100 do if not NS.Config.played then Mock.Advance(0.1) end end
		eq(#char().ledger, 0, "the import of the past has not begun")
		import(text)
		Mock.Advance(60)
		notNil(char().trackers.bf.finished)
		eq(points().ADV, past, "nothing is counted twice")
		undo()
		eq(points().ADV, 0, "the data of before had none of it")
		Mock.Advance(60)
		eq(points().ADV, past, "and now it is found again")
	end)

	it("one copy: of two imports only the last one goes back", function()
		story()
		local text = lose()
		import(text)
		local first = saved()
		bosses(1, 200)
		local other = export(function(data)
			data.ledger[#data.ledger + 1] = { id = "abc", t = now(), r = "DEL_BOSS", k = "enc:99", c = copy(FULL), pp = 30, rv = 1, tl = 1 }
			data.points.DEL = data.points.DEL + 30
		end)
		local second = saved()
		Mock.StepClock(1)
		eq(paste(other), ASK)
		contains(shown(), "After this you can no longer go back to before your last import.")
		click(1)
		isNil(char().before.before)
		undo()
		second.before, second.celebrationQueue = nil, nil
		deepEq(saved(), second, "with the mark of the first import")
		notNil(char().imported)
		notNil(first.before)
		contains(run("/azp import undo"), "There is no import to undo.")
	end)

	it("after a compaction, and after the mark was taken off", function()
		story()
		Mock.StepClock(40 * DAY)
		local text = lose()
		boss(50)
		import(text)
		truthy(NS.Ledger:Compact(now()) > 0)
		Mock.StepClock(3 * DAY)
		bosses(2, 80)
		char().imported = nil
		undo()
		eq(points().DEL, 90)
		isNil(char().imported)
		deepEq(NS.Ledger:Summary().covered, points())
	end)

	it("gone after 7 days: at once for the command, at the next login from the saved data", function()
		story()
		local text = lose()
		import(text)
		Mock.Relog(6 * DAY)
		notNil(char().before)
		Mock.StepClock(DAY)
		notNil(char().before)
		contains(run("/azp import undo"), "There is no import to undo.")
		Mock.Relog(60)
		isNil(char().before)
		notNil(char().imported, "the mark stays")
	end)

	it("is refused as an import is, and an error puts nothing out of its place", function()
		contains(run("/azp import undo"), "There is no import to undo.")
		story()
		import(lose())
		Mock.SetCombat(true)
		contains(run("/azp import undo"), "Not during a fight.")
		Mock.SetCombat(false)
		local real = NS.BackupJoin.Back
		NS.BackupJoin.Back = function() error("broken") end
		contains(run("/azp import undo"), "Something went wrong. Nothing was changed.")
		NS.BackupJoin.Back = real
		run("/azp import undo")
		NS.BackupJoin.Back = function() error("broken") end
		local here = saved()
		click(1)
		eq(note(), "Something went wrong. Nothing was changed.")
		deepEq(saved(), here)
		NS.BackupJoin.Back = real
		click(1)
		eq(points().DEL, 0)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The mark and the saved fields
---------------------------------------------------------------------------------------------------------------------
describe("mark", function()
	it("on after an import that changed something, and undo takes it off", function()
		story()
		isNil(char().imported)
		local theirs = points()
		local text = lose()
		local at = now()
		import(text)
		eq(char().imported.at, now())
		truthy(char().imported.t < at)
		deepEq(char().imported.points, theirs)
		undo()
		isNil(char().imported)
	end)

	it("two imports keep the higher points", function()
		story()
		local text = lose()
		import(text)
		local t = char().imported.t
		local lower = export(function(data)
			data.ledger = { { id = "abc", t = now(), r = "DEL_BOSS", k = "enc:99", c = copy(FULL), pp = 30, rv = 1, tl = 1 } }
			data.oneTime = {}
			for cat in pairs(data.points) do data.points[cat] = 0 end
			data.points.DEL = 30
			for cat in pairs(data.peak) do data.peak[cat] = 1 end
			return now() + 7
		end)
		import(lower)
		eq(char().imported.points.DEL, 180)
		eq(char().imported.t, now() + 7)
		truthy(char().imported.t > t)
	end)

	it("witnessed events do not count while it is on", function()
		truthy(boss(1))
		local ev = char().ledger[1]
		ev.tl, ev.w = 3, { "Jaina-TestRealm" }
		NS.Ledger:Recompute({ always = true })
		char().compact["DEL_BOSS:enc:5"] = { n = 1, pp = 30, pv = 30, t1 = 5, t2 = 6 }
		NS.Ledger:Recompute({ always = true })
		eq(NS.Ledger:Summary().verified.DEL, 60)
		local text = lose()
		import(text)
		eq(NS.Ledger:Summary().verified.DEL, 0)
		eq(#NS.Ledger:Summary().confirmed, 0)
		eq(char().ledger[1].tl, 3, "the event is not touched")
		Mock.StepClock(61)
		truthy(boss(2))
		char().ledger[2].tl = 3
		NS.Ledger:Recompute({ always = true })
		eq(NS.Ledger:Summary().verified.DEL, 30, "a new one counts")
		char().imported = nil
		NS.Ledger:Recompute({ always = true })
		eq(NS.Ledger:Summary().verified.DEL, 90, "and all of them without the mark")
	end)
end)

describe("the saved fields", function()
	local function load(field, value)
		T.boot(function(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 2, charKey = KEY, [field] = value } }
		end)
	end
	local function whole()
		local zero, one = {}, { GP = 1 }
		for _, cat in ipairs(NS.Ladder.CATEGORIES) do zero[cat], one[cat] = 0, 1 end
		return { at = now(), id = "ab", createdAt = 5, rv = 1, points = zero, peak = one, oneTime = { ["ADV_QUEST:q:1"] = 5 },
			ledger = { { id = "a", t = 5, r = "ADV_QUEST" } }, compact = { ["DEL_BOSS:enc:1"] = { n = 1, pp = 3 } },
			joined = { "cd" }, imported = { at = 5, t = 4, points = copy(zero) } }
	end
	it("damaged before, imported or joined: set aside in bad", function()
		local good = whole()
		local function with(change)
			local value = copy(good)
			change(value)
			return value
		end
		local cases = {
			joined = { "x", { 5 }, { "xyz" }, { [2] = "ab" }, { a = "ab" } },
			imported = { 5, {}, { at = 1, t = 1 }, { at = 1, t = 1, points = {} }, { at = -1, t = 1, points = good.points } },
			before = { "x", {}, with(function(b) b.at = nil end), with(function(b) b.points.DEL = nil end),
				with(function(b) b.peak.GP = 999 end), with(function(b) b.ledger[1].t = "x" end), with(function(b) b.ledger = { [2] = b.ledger[1] } end),
				with(function(b) b.compact["DEL_BOSS:enc:1"].pp = -1 end), with(function(b) b.oneTime[1] = 5 end),
				with(function(b) b.joined = { 5 } end), with(function(b) b.imported.t = nil end), with(function(b) b.rv = 0 end) },
		}
		local long = {}
		for i = 1, 21 do long[i] = ("%x"):format(i) end
		table.insert(cases.joined, long)
		for field, values in pairs(cases) do
			for i, value in ipairs(values) do
				local label = field .. " " .. i
				load(field, value)
				isNil(char()[field], label)
				eq(#char().bad, 1, label)
				eq(char().bad[1].from, "char." .. field, label)
				eq(#Mock.errors, 0, label)
			end
		end
		load("before", good)
		deepEq(char().before, good)
		load("imported", { at = now() + 9 * DAY, t = 4, points = good.points })
		eq(char().imported.at, GetServerTime(), "a time in the future would never pass")
		load("joined", { "ab", "cd" })
		deepEq(char().joined, { "ab", "cd" })
	end)

	it("a character put in former goes without before", function()
		story()
		import(lose())
		notNil(char().before)
		Mock.Relog(3600, function() Mock.player.guid, Mock.player.level = "Player-1-0000B002", 1 end)
		Mock.Advance(5)
		local data = char().former[1].data
		isNil(data.before)
		notNil(data.imported)
		notNil(data.joined)
		isNil(char().before)
		isNil(char().imported)
		isNil(char().joined)
		contains(run("/azp import undo"), "There is no import to undo.")
	end)
end)
