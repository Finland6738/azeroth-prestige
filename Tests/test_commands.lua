-- Commands/Commands.lua (M1.10 and M2.8, SPEC-01 §9.7.15, SPEC-10 §20.2, SPEC-11 Q22): /azp stats [category], /azp debug and /azp sim in
-- English and in Italian, the refusal of sim outside development builds, the simulated events (tl = 0, src = "SIM",
-- kept through /reload without duplicates, left out of the digest, removed by sim clear) and the exit criterion of
-- milestone M1. New in Azeroth Prestige.
local function output() return table.concat(Mock.PlainOutput(), "\n") end

-- Types a command and returns what the addon printed for it.
local function run(line)
	Mock.ClearOutput()
	truthy(Mock.Slash(line), line)
	return output()
end

local function ledger() return AzerothPrestigeCharDB.ledger end

local function lines()
	local out = {}
	for _, line in ipairs(Mock.PlainOutput()) do out[#out + 1] = (line:gsub("^Azeroth Prestige: ", "")) end
	return out
end

describe("/azp help", function()
	it("lists stats, debug and sim in a development build", function()
		local text = run("/azp help")
		contains(text, "/azp stats - your points and ranks")
		contains(text, "/azp debug - a report to copy into a bug report")
		contains(text, "/azp sim - add simulated events: <ruleId> [1-50], or clear")
	end)

	it("leaves sim out of a release build", function()
		NS.Config.DEV = false
		local text = run("/azp help")
		contains(text, "/azp stats")
		contains(text, "/azp debug")
		falsy(text:find("/azp sim", 1, true))
	end)
end)

describe("/azp stats", function()
	it("prints the eight categories, the Global Prestige and the ledger of a new character", function()
		run("/azp stats")
		local got = lines()
		eq(#got, 11)
		eq(got[1], "Your Prestige:")
		eq(got[2], "Vanguard (player versus player): Wood IV, 0 PP; 100 PP to Wood III (not counted yet)")
		eq(got[3], "Delver (dungeons and raids): Wood IV, 0 PP; 100 PP to Wood III")
		eq(got[9], "Steward (leading and organising): Wood IV, 0 PP; 100 PP to Wood III (not counted yet)")
		eq(got[10], "Global Prestige: Wood IV, 0; 800 to Wood III; categories at Silver IV or above: 0")
		contains(got[11], "Ledger: 0 event(s), 0 summary(ies) of old events; saved data about ")
		for i, cat in ipairs(NS.Ladder.CATEGORIES) do contains(got[i + 1], NS.Ladder.CATEGORY_NAMES[cat]) end
	end)

	it("shows the points, the rank and the next division", function()
		AzerothPrestigeCharDB.points.DEL = 150
		run("/azp stats")
		eq(lines()[3], "Delver (dungeons and raids): Wood III, 150 PP; 50 PP to Wood II")
		eq(lines()[10], "Global Prestige: Wood IV, 150; 650 to Wood III; categories at Silver IV or above: 0")
	end)

	it("names the ranks of the ladder of 35 (M2.11): Bone after Wood, Obsidian, Silver IV at 7 270 PP (M2.12)", function()
		AzerothPrestigeCharDB.points.DEL = 430
		AzerothPrestigeCharDB.points.PAT = 7270
		AzerothPrestigeCharDB.points.ADV = 157200
		run("/azp stats")
		eq(lines()[3], "Delver (dungeons and raids): Bone IV, 430 PP; 120 PP to Bone III")
		eq(lines()[4], "Pathfinder (exploration): Silver IV, 7270 PP; 460 PP to Silver III")
		eq(lines()[5], "Adventurer (quests and reputation): Obsidian IV, 157200 PP; 10510 PP to Obsidian III")
		contains(lines()[10], "categories at Silver IV or above: 2")
	end)

	it("names the highest division when there is no next one", function()
		for _, cat in ipairs(NS.Ladder.CATEGORIES) do AzerothPrestigeCharDB.points[cat] = 2000000 end
		run("/azp stats")
		eq(lines()[2], "Vanguard (player versus player): Dragonite I, 2000000 PP; the highest division (not counted yet)")
		contains(lines()[10], "Global Prestige: Dragonite I, 22400000; the highest division")
		contains(lines()[10], "Silver IV or above: 8")
	end)

	it("answers in read-only mode and without errors before any saved data", function()
		T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 99 } } end)
		contains(run("/azp stats"), "Your Prestige:")
		NS.Config.db.char = nil
		contains(run("/azp stats"), "Ledger: 0 event(s)")
		eq(#Mock.errors, 0)
	end)
end)

describe("/azp stats <category>", function()
	-- An event recorded `ago` seconds before now, through the ledger.
	local function record(rule, key, ago, opts)
		opts = opts or {}
		opts.t = NS.Compat.Time.Server() - (ago or 0)
		local c = {}
		for k, v in pairs(NS.Ruleset.Rule(1, rule).sample or {}) do c[k] = v end
		return truthy(NS.Ledger:Record(rule, key, c, opts))
	end

	it("shows the category's points, rank and next division, then says there are no events", function()
		run("/azp stats delver")
		deepEq(lines(), {
			"Delver (dungeons and raids): Wood IV, 0 PP; 100 PP to Wood III",
			"No recent events in this category.",
		})
	end)

	it("takes the id or the name, whatever the case", function()
		for _, line in ipairs({ "/azp stats DEL", "/azp stats del", "/azp stats Delver", "/azp STATS dElVeR" }) do
			contains(run(line), "Delver (dungeons and raids):", line)
		end
		for _, cat in ipairs(NS.Ladder.CATEGORIES) do
			eq(NS.Commands.FindCategory(cat), cat)
			eq(NS.Commands.FindCategory(NS.Ladder.CATEGORY_NAMES[cat]:lower()), cat)
		end
	end)

	it("lists the newest events of that category only, with their age", function()
		record("DEL_BOSS", "enc:1", 3 * 86400)
		record("DEL_BOSS", "enc:2", 2 * 3600 + 5)
		record("DEL_BOSS", "enc:3", 125)
		record("DEL_BOSS", "enc:4", 0)
		record("PAT_AREA", "area:1", 0)
		run("/azp stats del")
		local got = lines()
		eq(#got, 6)
		contains(got[1], "Delver (dungeons and raids): Wood II, 220 PP;")
		eq(got[2], "Last events, newest first:")
		eq(got[3], "just now: Dungeon boss defeated, 55 PP")
		eq(got[4], "2 min ago: Dungeon boss defeated, 55 PP")
		eq(got[5], "2 h ago: Dungeon boss defeated, 55 PP")
		eq(got[6], "3 d ago: Dungeon boss defeated, 55 PP")
		falsy(output():find("DEL_BOSS", 1, true))
		falsy(output():find(NS.L["RULE_PAT_AREA"], 1, true))
	end)

	it("lists five events at most", function()
		for i = 1, 8 do record("PAT_AREA", "area:" .. i, (8 - i) * 60) end
		run("/azp stats pathfinder")
		local got = lines()
		eq(#got, 2 + NS.Commands.LAST_EVENTS)
		eq(NS.Commands.LAST_EVENTS, 5)
		eq(got[3], "just now: " .. NS.L["RULE_PAT_AREA"] .. ", 25 PP")
		eq(got[7], "4 min ago: " .. NS.L["RULE_PAT_AREA"] .. ", 25 PP")
	end)

	it("says why an event gave 0 points and which events were imported", function()
		record("PAT_AREA", "area:1", 60, { src = "BF", tl = 2 })
		record("PAT_AREA", "area:2", 0, { why = "BOOST:G" })
		run("/azp stats pat")
		eq(lines()[3], "just now: " .. NS.L["RULE_PAT_AREA"] .. ", 0 PP (a group member is 10 or more levels above you)")
		eq(lines()[4], "imported 1 min ago: " .. NS.L["RULE_PAT_AREA"] .. ", 25 PP")
	end)

	it("names a rule this version does not know as the History does, never by its id", function()
		record("DEL_BOSS", "enc:1", 0)
		ledger()[1].r = "DEL_FUTURE"
		run("/azp stats del")
		eq(lines()[3], "just now: Other activity, 55 PP")
	end)

	it("says the same names with the interface switched off", function()
		T.boot(function(M) M.features = { ui = false, celebrations = false } end)
		record("DEL_BOSS", "enc:1", 0)
		run("/azp stats delver")
		eq(lines()[3], "just now: Dungeon boss defeated, 55 PP")
		eq(#Mock.errors, 0)
	end)

	it("marks the categories whose tracker is off as not counted yet, and only those", function()
		local off = { VAN = true, DIP = true, MER = true, STE = true }
		run("/azp stats")
		local all = lines()
		for i, cat in ipairs(NS.Ladder.CATEGORIES) do
			eq(all[i + 1]:find("(not counted yet)", 1, true) ~= nil, off[cat] == true, cat)
			run("/azp stats " .. cat)
			eq(lines()[1], all[i + 1], "the same line for the category alone")
		end
		T.boot(function(M) M.features = { vanguard = true, delver = false } end)
		falsy(run("/azp stats van"):find("not counted yet", 1, true))
		contains(run("/azp stats del"), "(not counted yet)")
	end)

	it("answers an unknown category with the list of the categories, with the pipe doubled", function()
		Mock.ClearOutput()
		Mock.Slash("/azp stats no|pe")
		contains(Mock.output[1], "Unknown category 'no||pe'.")
		eq(#Mock.output, 2)
		run("/azp stats boh")
		eq(lines()[2], "Type /azp stats followed by one of: Vanguard (VAN), Delver (DEL), Pathfinder (PAT), "
			.. "Adventurer (ADV), Diplomat (DIP), Artisan (ART), Merchant (MER), Steward (STE)")
		for _, line in ipairs({ "/azp stats del pat", "/azp stats gp" }) do
			contains(run(line), "Unknown category", line)
		end
	end)

	it("answers in read-only mode and before any saved data", function()
		T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 99 } } end)
		contains(run("/azp stats art"), "Artisan (professions):")
		NS.Config.db.char = nil
		contains(run("/azp stats art"), "No recent events in this category.")
		eq(#Mock.errors, 0)
	end)
end)

describe("/azp sim", function()
	it("adds events through the ledger, never trusted, and says what they gave", function()
		local text = run("/azp sim DEL_BOSS 5")
		eq(#ledger(), 5)
		local seen, total = {}, 0
		for _, ev in ipairs(ledger()) do
			eq(ev.r, "DEL_BOSS")
			eq(ev.src, "SIM")
			eq(ev.tl, 0)
			eq(ev.c.l, 55, "the rule's sample context")
			falsy(seen[ev.id], "distinct ids")
			seen[ev.id] = true
			total = total + ev.pp
		end
		eq(total, 275)
		eq(AzerothPrestigeCharDB.points.DEL, 275)
		contains(text, "Simulated DEL_BOSS: 5 event(s) added, 275 PP.")
		falsy(text:find("0 points", 1, true))
		eq(NS.Ledger:Digest().n, 0, "SIM events never enter the digest (Q22)")
		isNil(NS.Ruleset.Rule(1, "DEL_BOSS").sample.dy, "the rule's sample is not changed")
	end)

	it("keeps the events through /reload without duplicates (M1 exit criterion)", function()
		run("/azp sim DEL_BOSS 5")
		local ids = {}
		for i, ev in ipairs(ledger()) do ids[i] = ev.id end
		Mock.Reload()
		eq(#ledger(), 5)
		for i, ev in ipairs(ledger()) do eq(ev.id, ids[i]) end
		Mock.Reload()
		eq(#ledger(), 5)
		eq(AzerothPrestigeCharDB.points.DEL, 275)
		contains(run("/azp stats"), "Delver (dungeons and raids): Wood II, 275 PP;")
		contains(output(), "Ledger: 5 event(s)")
	end)

	it("adds new events on every run, in the same second too and after a /reload in it", function()
		run("/azp sim DEL_BOSS 3")
		run("/azp sim DEL_BOSS 3")
		eq(#ledger(), 6)
		Mock.Reload()
		contains(run("/azp sim DEL_BOSS 3"), "3 event(s) added")
		eq(#ledger(), 9)
	end)

	it("adds one event by default and reads the rule id whatever its case", function()
		contains(run("/azp SIM del_boss"), "Simulated DEL_BOSS: 1 event(s) added, 55 PP.")
		eq(#ledger(), 1)
	end)

	it("takes 50 events at most", function()
		contains(run("/azp sim PAT_AREA 50"), "50 event(s) added, 1250 PP.")
		eq(#ledger(), 50)
	end)

	it("says the usage for bad arguments and adds nothing", function()
		for _, line in ipairs({ "/azp sim", "/azp sim DEL_BOSS 0", "/azp sim DEL_BOSS 51", "/azp sim DEL_BOSS -1",
			"/azp sim DEL_BOSS 2.5", "/azp sim DEL_BOSS x", "/azp sim DEL_BOSS 1e1", "/azp sim DEL_BOSS 1 2",
			"/azp sim clear 3" }) do
			contains(run(line), "Usage: /azp sim <ruleId> [1-50], or /azp sim clear", line)
		end
		eq(#ledger(), 0)
	end)

	it("refuses an unknown rule, with the pipe doubled", function()
		Mock.ClearOutput()
		Mock.Slash("/azp sim no|pe")
		contains(Mock.output[1], "Unknown rule 'no||pe'.")
		eq(#ledger(), 0)
	end)

	it("says why events give 0 points", function()
		local text = run("/azp sim VAN_MIL_OBJ 2")
		contains(text, "2 event(s) added, 0 PP.")
		contains(text, "2 of them give 0 points: this activity is switched off.")
	end)

	it("is judged by the anti-boost rules like a real event", function()
		Mock.player.level = 30
		Mock.group.Set{ members = { { name = "Far", level = 60 } } }
		local text = run("/azp sim PAT_AREA")
		contains(text, "1 event(s) added, 0 PP.")
		contains(text, "1 of them give 0 points: a group member is 10 or more levels above you.")
	end)

	it("says why it was refused when the saved data is read-only", function()
		T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 99 } } end)
		local text = run("/azp sim DEL_BOSS 2")
		contains(text, "0 event(s) added, 0 PP.")
		contains(text, "Simulation refused: READONLY x2.")
		contains(run("/azp sim clear"), "Simulation refused: READONLY.")
	end)

	it("clear removes the simulated events and recomputes, keeping the others", function()
		truthy(NS.Ledger:Record("PAT_AREA", "area:1", {}))
		run("/azp sim DEL_BOSS 5")
		run("/azp sim PAT_AREA 2")
		contains(run("/azp sim CLEAR"), "Removed 7 simulated event(s).")
		eq(#ledger(), 1)
		eq(AzerothPrestigeCharDB.points.DEL, 0)
		eq(AzerothPrestigeCharDB.points.PAT, 25)
		eq(AzerothPrestigeCharDB.peak.DEL, 1)
		Mock.Reload()
		eq(#ledger(), 1)
		contains(run("/azp sim clear"), "Removed 0 simulated event(s).")
	end)

	it("is refused outside development builds, and does nothing", function()
		run("/azp sim DEL_BOSS 1")
		NS.Config.DEV = false
		for _, line in ipairs({ "/azp sim DEL_BOSS 5", "/azp sim clear", "/azp sim" }) do
			eq(run(line), "Azeroth Prestige: The command 'sim' exists only in development builds.")
		end
		eq(#ledger(), 1)
		-- a direct call is refused too
		Mock.ClearOutput()
		NS.Commands.Sim({ "DEL_BOSS", "5" })
		contains(output(), "exists only in development builds")
		eq(#ledger(), 1)
	end)
end)

describe("commands: export (plan E, SPEC-04 §10.9.10)", function()
	local USAGE = "Usage: /azp export content [encounters, observed, zones or recipes], or /azp export cancel"
	local HELP = "/azp export - this character's points and history as a text"
	local CONTENT = "/azp export - content [encounters, observed"
	local function onlyDev(name) return "Azeroth Prestige: The command '" .. name .. "' exists only in development builds." end
	-- The values of the switch and of the build as the four cases want them; the switch is read when a command runs.
	local function set(on, dev) NS.Features.backup, NS.Config.DEV = on, dev end

	it("with the switch off, in a development build: the content export alone", function()
		set(false, true)
		contains(run("/azp export"), USAGE)
		contains(run("/azp export cancel"), "No export is running.")
		contains(run("/azp export content encounters"), "Reading the content from the game")
		local help = run("/azp help")
		contains(help, CONTENT)
		falsy(help:find(HELP, 1, true))
	end)

	it("with the switch off, in a release: nothing", function()
		set(false, false)
		for _, line in ipairs({ "/azp export", "/azp export content", "/azp export cancel" }) do eq(run(line), onlyDev("export")) end
		falsy(run("/azp help"):find("/azp export", 1, true))
		isNil(NS.Diagnostics.Box())
	end)

	it("with the switch on, in a development build: both", function()
		set(true, true)
		local help = run("/azp help")
		contains(help, HELP)
		contains(help, CONTENT)
		eq(run("/azp export"), "")
		truthy(NS.Diagnostics.Box():IsShown())
		contains(run("/azp export cancel"), "No export is running.")
		contains(run("/azp export zzz"), USAGE)
		contains(run("/azp export content encounters"), "Reading the content from the game")
	end)

	it("with the switch on, in a release: the character's data for everybody, the content for nobody", function()
		set(true, false)
		local help = run("/azp help")
		contains(help, HELP)
		falsy(help:find(CONTENT, 1, true))
		eq(run("/azp export"), "")
		truthy(NS.Diagnostics.Box():IsShown())
		eq(run("/azp export content"), onlyDev("export content"))
		eq(run("/azp export cancel"), onlyDev("export cancel"))
		run("/azp export |cffff0000x")
		contains(table.concat(Mock.output), "'export ||cffff0000x'", "what was typed cannot be a colour")
		eq(run("/azp sim"), onlyDev("sim"), "the other development commands stay closed")
	end)
end)

describe("/azp debug", function()
	it("opens the copy box with the report and says so", function()
		contains(run("/azp debug"), "Diagnostic report opened: press Ctrl+C to copy it. It holds no character or realm names.")
		local box = NS.Diagnostics.Box()
		truthy(box:IsShown())
		contains(box.edit:GetText(), "AzerothPrestige dev")
		eq(#Mock.errors, 0)
	end)

	it("prints the report in the chat when the box cannot be built", function()
		CreateFrame = function() error("no frames") end
		NS.Log.echo = false
		local text = run("/azp debug")
		contains(text, "Azeroth Prestige: AzerothPrestige dev")
		local got = lines()
		eq(#got, NS.Diagnostics.CHAT_LINES + 1, "a long report is cut, with one line after it")
		contains(got[#got], "The copy window could not open: ")
		falsy(text:find("is in the chat above", 1, true), "it is not all there")
		eq(#Mock.errors, 0)
	end)

	it("says the report is in the chat when all of it is", function()
		CreateFrame = function() error("no frames") end
		NS.Log.echo = false
		NS.Report.Text = function() return "one\ntwo" end
		run("/azp debug")
		deepEq(lines(), { "one", "two", "The copy window could not open: the diagnostic report is in the chat above. "
			.. "It holds no character or realm names." })
	end)
end)

describe("an Italian client", function()
	before_boot(function(M) M.player.locale = "itIT" end)

	it("lists the commands in Italian", function()
		local text = run("/azp help")
		contains(text, "/azp stats - i tuoi punti e i tuoi rank; con una categoria, i suoi ultimi eventi")
		contains(text, "/azp debug - un rapporto da copiare in una segnalazione")
		contains(text, "/azp sim - aggiunge eventi simulati: <ruleId> [1-50], oppure clear")
	end)

	it("answers stats in Italian, with the English names of categories and tiers", function()
		run("/azp stats")
		local got = lines()
		eq(got[1], "Il tuo Prestigio:")
		eq(got[3], "Delver (spedizioni e incursioni): Wood IV, 0 PP; mancano 100 PP a Wood III")
		eq(got[10], "Global Prestige: Wood IV, 0; mancano 800 a Wood III; categorie a Silver IV o più: 0")
		contains(got[11], "Registro: eventi 0, riepiloghi di eventi vecchi 0; dati salvati circa ")
		for _, cat in ipairs(NS.Ladder.CATEGORIES) do AzerothPrestigeCharDB.points[cat] = 2000000 end
		contains(run("/azp stats"), "la divisione più alta")
	end)

	it("answers stats of a category in Italian", function()
		run("/azp stats delver")
		deepEq(lines(), {
			"Delver (spedizioni e incursioni): Wood IV, 0 PP; mancano 100 PP a Wood III",
			"Nessun evento recente in questa categoria.",
		})
		run("/azp sim DEL_BOSS 1")
		Mock.Advance(3700)
		run("/azp stats del")
		eq(lines()[2], "Ultimi eventi, dal più recente:")
		eq(lines()[3], "1 h fa: Boss di dungeon sconfitto, 55 PP")
		run("/azp sim VAN_MIL_OBJ")
		run("/azp stats van")
		contains(lines()[1], "(non ancora contata)")
		eq(lines()[3], "proprio ora: " .. NS.L["RULE_VAN_MIL_OBJ"] .. ", 0 PP (questa attività è spenta)")
		truthy(NS.Ledger:Record("PAT_AREA", "area:1", {}, { src = "BF", tl = 2, t = NS.Compat.Time.Server() - 172800 }))
		run("/azp stats pat")
		eq(lines()[3], "importato 2 g fa: " .. NS.L["RULE_PAT_AREA"] .. ", 25 PP")
		run("/azp stats boh")
		eq(lines()[1], "Categoria sconosciuta 'boh'.")
		contains(lines()[2], "Scrivi /azp stats seguito da una di queste: Vanguard (VAN), Delver (DEL),")
	end)

	it("answers sim in Italian", function()
		contains(run("/azp sim DEL_BOSS 5"), "Simulazione di DEL_BOSS: eventi aggiunti 5, PP 275.")
		contains(run("/azp sim clear"), "Eventi simulati rimossi: 5.")
		contains(run("/azp sim"), "Uso: /azp sim <ruleId> [1-50], oppure /azp sim clear")
		contains(run("/azp sim boh"), "Regola sconosciuta 'boh'.")
		contains(run("/azp sim VAN_MIL_OBJ"), "Di questi, 1 danno 0 punti: questa attività è spenta.")
		NS.Config.DEV = false
		contains(run("/azp sim clear"), "Il comando 'sim' esiste solo nelle build di sviluppo.")
	end)

	it("answers debug in Italian, with an English report", function()
		contains(run("/azp debug"), "Rapporto diagnostico aperto: premi Ctrl+C per copiarlo.")
		contains(NS.Diagnostics.Box().edit:GetText(), "AzerothPrestige dev")
		contains(NS.Diagnostics.Box().edit:GetText(), "locale: itIT")
		T.boot()
		CreateFrame = function() error("no frames") end
		NS.Log.echo = false
		contains(run("/azp debug"), "La finestra di copia non si è aperta")
	end)
end)
