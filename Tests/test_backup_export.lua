-- /azp export with the switch `backup` on, Domain/Backup/Backup.lua (plan E, SPEC-04 §10.9.10): who may export, the copy box,
-- and what happens when something changes while the text is made in slices. T19 of §10.9.11. New in Azeroth Prestige.
local DAY = 86400
local KEY, GUID = "Testchar-TestRealm", "Player-1-0000A001"
local NO_TRACKERS = { backup = true, adventurer = false, delver = false, pathfinder = false, artisan = false, backfill = false,
	ui = false, celebrations = false }

local EVENTS = 200   -- a text that takes some frames, and is compressed

-- A character with a month of events: the first 50 are old enough to be compacted, the others are not.
local function month(now)
	local char = { schema = 2, id = "3f9a0c51d27be846", charKey = KEY, guid = GUID, played = 5000, createdAt = now - 60 * DAY, rv = 1,
		points = {}, peak = {}, ledger = {}, compact = { ["DEL_BOSS:enc:5"] = { n = 3, pp = 90, pv = 0, t1 = now - 50 * DAY, t2 = now - 45 * DAY } },
		oneTime = {} }
	for i = 1, EVENTS do
		local t = i <= 50 and now - 31 * DAY + i or now - 20 * DAY + i * 3600
		char.ledger[i] = { id = ("%016x"):format(i), t = t, r = "ADV_QUEST", k = "q:" .. i, c = { l = 60, pl = 60, gmx = 60 }, rv = 1, tl = 1 }
		char.oneTime["ADV_QUEST:q:" .. i] = t
	end
	return char
end

-- A computer on which every look at the precise clock takes two milliseconds: two pieces of work in a frame.
local function slow()
	local ms = 0
	debugprofilestop = function()
		ms = ms + 2
		return ms
	end
end

before_boot(function(M)
	slow()
	M.features = NO_TRACKERS
	M.SetSavedVariables{ AzerothPrestigeCharDB = month(M.time and M.time() or GetServerTime()) }
end)

local function char() return NS.Config:Char() end
local function box() return NS.Diagnostics.Box() end
local function shown() return box() ~= nil and box():IsShown() and box().edit:GetText() or nil end
local function printed() return table.concat(Mock.PlainOutput(), "\n") end
local function run(line)
	NS.Log.echo = false
	Mock.ClearOutput()
	Mock.Slash(line)
	return printed()
end
local PREPARING = "Preparing the text…"
local function isMaking() return shown() == PREPARING end
local function frame(n) for _ = 1, n or 1 do Mock.Advance(0.02) end end

-- The frames until the text is in the box, 2000 at most; the text.
local function finish()
	local n = 0
	while isMaking() and n < 2000 do
		frame()
		n = n + 1
	end
	falsy(isMaking(), "it never ended")
	return shown(), n
end

-- The data of a text, which our own reader takes, with its numbers that agree: points, ledger and compact are of one moment.
local function read(text)
	local out, why, where = NS.BackupText.Open(text, { now = GetServerTime(), rv = NS.Ruleset.Current(), unpack = NS.Compat.Encoding.Unpack })
	notNil(out, tostring(why) .. ", " .. tostring(where))
	local data, sums, subjects = out.data, {}, {}
	local function add(rule, pp) sums[rule:sub(1, 3)] = (sums[rule:sub(1, 3)] or 0) + pp end
	for _, ev in ipairs(data.ledger) do
		add(ev.r, ev.pp)
		if NS.Ruleset.Rule(ev.rv, ev.r).once then
			subjects[ev.r .. ":" .. ev.k] = true
			eq(data.oneTime[ev.r .. ":" .. ev.k], ev.t, "its one-time key is there")
		end
	end
	for key, line in pairs(data.compact) do
		add(key, line.pp)
		falsy(subjects[key], key .. " is in the ledger and in compact")
		subjects[key] = true
	end
	for cat, pp in pairs(data.points) do eq(sums[cat] or 0, pp, cat .. ": the points are those of the events") end
	for key in pairs(data.oneTime) do truthy(subjects[key], key .. " is used by an event that is not there") end
	return data
end

describe("export: the text", function()
	it("is in the copy box, with what it names above it, and holds the character", function()
		local before = T.serialize and T.serialize(AzerothPrestigeCharDB) or NS.Config.Copy(AzerothPrestigeCharDB)
		eq(run("/azp export"), "", "the chat says nothing")
		eq(shown(), PREPARING)
		contains(box().note:GetText(), "names the players who confirmed your events")
		contains(box().title:GetText(), "Your data")
		local text = finish()
		eq(text:sub(1, 5), "AZP1:")
		contains(box().note:GetText(), "names the players who confirmed your events")
		truthy(box().edit:HasFocus())
		eq(box().edit._highlighted, true)
		local data = read(text)
		eq(#data.ledger, EVENTS)
		eq(data.charKey, KEY)
		eq(data.level, 60)
		eq(data.played, 5000)
		deepEq(data.points, char().points)
		deepEq(data.peak, char().peak)
		deepEq(data.compact, char().compact)
		deepEq(data.oneTime, char().oneTime)
		deepEq(AzerothPrestigeCharDB, before, "nothing saved has changed")
		eq(#Mock.errors, 0)
		for _, line in ipairs(NS.Log.Lines and NS.Log.Lines() or {}) do falsy(tostring(line):find("Testchar", 1, true)) end
	end)

	it("is plain JSON for a short history, and for a long one without the tools", function()
		C_EncodingUtil = nil
		run("/azp export")
		local text = finish()
		truthy(#text > 30000)
		eq(text:sub(1, 33), '{"format":"AzerothPrestige","v":1')
		eq(#read(text).ledger, EVENTS)
		for i = #char().ledger, 11, -1 do char().ledger[i] = nil end
		NS.Ledger:Start()
		run("/azp export")
		eq(finish():sub(1, 1), "{")
	end)

	it("is the same when asked again, and a report of /azp debug has no line above it", function()
		run("/azp export")
		local one = read((finish()))
		run("/azp debug")
		contains(shown(), "AzerothPrestige dev")
		eq(box().note:GetText(), "")
		run("/azp export")
		deepEq(read((finish())), one)
	end)

	it("says that it names the witnesses in Italian too", function()
		T.boot(function(M) M.player.locale = "itIT" end)
		run("/azp export")
		contains(box().note:GetText(), "Nomina i giocatori che hanno confermato i tuoi eventi")
		eq(shown(), "Preparo il testo…")
	end)
end)

describe("export: who may not", function()
	local WAIT = "The game has not told who you are yet. Try again in a moment."

	it("export: NOT_READY", function()
		local Config, level = NS.Config, UnitLevel
		local cases = {
			key = { function() Config.myKey = nil end, function() Config.myKey = KEY end },
			undecided = { function() Config.undecided = true end, function() Config.undecided = nil end },
			level = { function() UnitLevel = function() return nil end end, function() UnitLevel = level end },
			id = { function() char().id = nil end, function() char().id = "ab" end },
			recount = { function() NS.Ledger.IsRecounted = function() return false end end, function() NS.Ledger.IsRecounted = function() return true end end },
			time = { function() NS.Clock.Epoch = function() return 0 end end, function() NS.Clock.Epoch = function() return GetServerTime() end end },
		}
		for name, case in pairs(cases) do
			case[1]()
			eq(run("/azp export"), "Azeroth Prestige: " .. WAIT, name)
			isNil(shown(), name)
			case[2]()
		end
		run("/azp export")
		notNil(shown(), "and with all of them it starts")
	end)

	it("export: COMBAT", function()
		Mock.SetCombat(true)
		eq(run("/azp export"), "Azeroth Prestige: Not during a fight.")
		isNil(shown())
		Mock.SetCombat(false)
		run("/azp export")
		notNil(shown())
	end)

	it("export: NO_BOX", function()
		CreateFrame = function() error("no frames") end
		eq(run("/azp export"), "Azeroth Prestige: The window cannot be opened.", "and no text in the chat")
		eq(#Mock.errors, 0)
		local ok, why = NS.Backup:Export()
		eq(ok, false)
		eq(why, "NO_BOX")
	end)

	it("export: read-only data can be exported", function()
		AzerothPrestigeCharDB.schema = 9
		Mock.Relog(60)
		truthy(NS.Config:IsReadOnly("char"))
		run("/azp export")
		local out, why = NS.BackupText.Open(finish(), { now = GetServerTime(), rv = 1, unpack = NS.Compat.Encoding.Unpack })
		isNil(out)
		eq(why, "NEWER_TEXT", "whoever has the newer version can read it")
		eq(AzerothPrestigeCharDB.schema, 9)
		NS.Config.SCHEMA = 9
		eq(#read(shown()).ledger, EVENTS)
	end)

	it("says so when the data is of a schema that no text may have, and when the work breaks", function()
		char().schema = 1
		run("/azp export")
		frame(200)
		falsy(box():IsShown())
		eq(printed(), "Azeroth Prestige: Something went wrong. Nothing was changed.")
		char().schema = 2
		local take = NS.BackupText.Take
		NS.BackupText.Take = function() error("broken") end
		run("/azp export")
		frame(200)
		falsy(box():IsShown())
		eq(printed(), "Azeroth Prestige: Something went wrong. Nothing was changed.")
		eq(#Mock.errors, 0)
		NS.BackupText.Take = take
		run("/azp export")
		read((finish()))
	end)
end)

describe("export: in slices", function()
	it("no frame does it all, and the text is the one made in one go", function()
		run("/azp export")
		local text, frames = finish()
		truthy(frames > 5, "only " .. frames .. " frames")
		local data = read(text)
		T.boot()
		local Text = NS.BackupText
		local db = char()
		deepEq(data, Text.Tidy(Text.Take(db, NS.Ledger:Summary(), 60), GetServerTime()))
	end)

	-- What `change` does in a frame of the work, one export for each: the text is always of one moment. Every frame while the
	-- ledger is read and copied, then, with the text on its way, one in six. Returns how many had the change, out of how many.
	local function inEveryFrame(change, hasIt)
		run("/azp export")
		local _, frames = finish()
		local with, tried = 0, 0
		for at = 0, frames - 1 do
			if at <= 6 or at % 6 == 0 then
				tried = tried + 1
				T.boot()
				run("/azp export")
				frame(at)
				truthy(isMaking(), "still at work in frame " .. at)
				change()
				local text = finish()
				if hasIt(read(text)) then with = with + 1 end
			end
		end
		return with, tried
	end

	it("an event that comes between two slices is in all of the text or in none of it", function()
		local with, of = inEveryFrame(function() notNil(NS.Ledger:Record("PAT_FLIGHT", "node:23")) end, function(data)
			eq(#data.ledger, data.points.PAT > 0 and EVENTS + 1 or EVENTS)
			eq(data.oneTime["PAT_FLIGHT:node:23"] ~= nil, data.points.PAT > 0)
			return data.points.PAT > 0
		end)
		truthy(with > 0 and with < of, with .. " of " .. of)
	end)

	it("a compaction that comes between two slices neither loses nor doubles an event", function()
		local with, of = inEveryFrame(function() eq(NS.Ledger:Compact(), 50) end, function(data)
			local lines = NS.Values.Entries(data.compact)
			eq(#data.ledger + lines, EVENTS + 1)
			return lines == 51
		end)
		truthy(with > 0 and with < of, with .. " of " .. of)
	end)

	it("a witness written and a recompute meanwhile do not split it either", function()
		inEveryFrame(function()
			NS.Ledger:Confirm(char().ledger[EVENTS], "Jaina-TestRealm", 3)
			char().ledger[60].pp = 7
			NS.Ledger:Recompute()
		end, function(data) eq(data.ledger[EVENTS].tl == 3, data.ledger[EVENTS].w ~= nil) return false end)
	end)

	it("the data put aside meanwhile: the text is of the character that plays", function()
		local _, frames = (function() run("/azp export") return finish() end)()
		for at = 0, frames - 1, 6 do
			T.boot()
			run("/azp export")
			frame(at)
			Mock.player.guid, Mock.player.level = "Player-1-0000B002", 2
			NS.Config:UpdateCharacter()
			eq(#char().former, 1, "the old data was put aside")
			local data = read((finish()))
			eq(#data.ledger, 0, "frame " .. at)
			eq(data.level, 2)
			eq(data.id, char().id)
		end
	end)

	it("whose data it is not known any more: NOT_READY, and the box closes", function()
		run("/azp export")
		NS.Config.undecided = true
		frame(400)
		falsy(box():IsShown())
		contains(printed(), "The game has not told who you are yet.")
	end)

	it("a fight that begins half way stops the work, which goes on after it", function()
		run("/azp export")
		frame(3)
		Mock.SetCombat(true)
		frame(500)
		eq(shown(), PREPARING)
		eq(run("/azp export"), "Azeroth Prestige: Not during a fight.")
		eq(shown(), PREPARING, "what had begun is still there")
		NS.Ledger:Record("PAT_FLIGHT", "node:23")
		Mock.SetCombat(false)
		read((finish()))
	end)

	it("the box closed half way ends the work, and nothing opens again", function()
		for at = 0, 9, 3 do
			T.boot()
			run("/azp export")
			frame(at)
			Mock.RunScript(box().edit, "OnEscapePressed")
			frame(500)
			falsy(box():IsShown())
			eq(printed(), "")
			run("/azp export")
			read((finish()))
		end
	end)

	it("hidden with the whole interface it goes on", function()
		run("/azp export")
		frame(2)
		UIParent:Hide()
		frame(2)
		UIParent:Show()
		read((finish()))
	end)

	it("another text in the box half way ends the work, and stays there", function()
		run("/azp export")
		frame(3)
		run("/azp debug")
		local report = shown()
		contains(report, "AzerothPrestige dev")
		frame(500)
		eq(shown(), report)
		run("/azp export")
		read((finish()))
	end)

	it("the command given twice makes one text", function()
		local writes, write = 0, NS.BackupText.Write
		NS.BackupText.Write = function(...) writes = writes + 1 return write(...) end
		run("/azp export")
		frame(3)
		eq(run("/azp export"), "")
		eq(shown(), PREPARING)
		read((finish()))
		frame(500)
		eq(writes, 1)
		run("/azp export")
		finish()
		eq(writes, 2, "and after it a new one")
	end)

	it("without frames for the jobs it is made in one go", function()
		local jobs = getmetatable(LibStub("AzerothLib-Jobs-1.0"):New("AzerothPrestige")).__index
		local was = jobs.Run
		jobs.Run = function() return nil end
		run("/azp export")
		jobs.Run = was
		eq(#read(shown()).ledger, EVENTS)
	end)
end)
