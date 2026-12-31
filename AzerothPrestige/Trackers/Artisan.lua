-- Trackers/Artisan: the player's own profession progress: skill points, learned recipes and crafts (SPEC-03 §7.6,
-- §7.12.5, SPEC-02 §8.2, SPEC-01 §9.12.2, SPEC-11 Q24, Q26, Q27, Q29). Lua 5.1. New in Azeroth Prestige (step M2.6),
-- behind the switch "artisan".
--
-- Every source is still an assumption (🔍 I16-I20, SPEC-03 §7.12.10) until the M0 probe runs: the client is read only
-- through ns.Compat, a secret value is skipped, and only the primary sources are used (the fallbacks, C_SkillInfo and
-- the secondary lines of Data/Professions.lua, wait for M0.9). Crafting for others (ART_CRAFT_FOR_OTHER) needs trades
-- and comes with M5.3.
--
-- Skill points and recipes are compared with a saved baseline: the first reading gives nothing (the backfill imports
-- it), only what changes later counts. Every rule is one-time except ART_CRAFT, the only one with diminishing returns
-- and a daily cap (the ledger applies both, from the ruleset).
--
-- Saved state, CharDB.trackers.artisan (SPEC-04 §10.1):
--   skill   = { [skillLineID] = rank }     the baseline of the ranks: the highest one seen, never lowered
--   read    = true                         the ranks were read once: a profession that shows later at rank 1 is new
--   recipes = { [recipeID] = skillLineID } the learned recipes (0: the line is not known yet), never removed
--   scanned = { [skillLineID] = t }        the professions whose window was read: the baseline of their recipes
local _, ns = ...
local Artisan = {}
ns.Artisan, ns.modules = Artisan, ns.modules or {}
ns.modules.Artisan = Artisan

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, ipairs, next = type, pairs, ipairs, next
local mathFloor, mathMax, huge = math.floor, math.max, math.huge
local tsort = table.sort

Artisan.LOGIN_DELAY = 5       -- seconds after the login before the first reading of the ranks
Artisan.SCAN_DELAY = 1        -- the recipes are listed this long after the last change of the profession window
Artisan.LEARN_WINDOW = 5      -- seconds in which NEW_RECIPE_LEARNED still counts a recipe a first reading just listed
Artisan.PRIMARY_SLOTS = 2     -- the first two slots of GetProfessions are the primary professions (🔍 I16)
Artisan.MAX_RANK = 1000       -- a rank above this is not a rank: nothing is read from it
local LOGIN_TAG, SCAN_TAG = "artisan.login", "artisan.scan"

-- What this session knows and does not save.
local session = {
	baselined = {},   -- recipeID -> when a reading that records nothing listed it
	lastCast = {},    -- recipeID -> the occurrence of its last craft
	settled = false,  -- the reading after the login found no character key: the next one counts as it
	scan = false,     -- so did a reading of the profession window
}

local function finite(v) return type(v) == "number" and v == v and v > -huge and v < huge end

-- A whole number above 0 that the client lets the addon read, else nil (a secret is never compared).
local function positive(v)
	if Safe.IsSecret(v) or not finite(v) or v < 1 or v ~= mathFloor(v) then return nil end
	return v
end

local function serverNow() return ns.Compat.Time.Server() end

local function part(state, name)
	if type(state[name]) ~= "table" then state[name] = {} end
	return state[name]
end

---------------------------------------------------------------------------------------------------------------------
-- Pure
---------------------------------------------------------------------------------------------------------------------
-- The occurrence of a craft in its contextKey (SPEC-04 §10.5): Hash.Short(castGUID, 8), else the milliseconds `ms` of
-- the client's monotonic clock (GetTime, which a /reload does not reset). nil without either.
function Artisan.Occurrence(castGUID, ms)
	if not Safe.IsSecret(castGUID) and type(castGUID) == "string" and castGUID ~= "" then
		local hash = ns.Hash.Short(castGUID, 8)
		if hash then return hash end
	end
	if finite(ms) and ms >= 0 then return ("%d"):format(mathFloor(ms)) end
	return nil
end

-- The skill a recipe requires and whether it is rare, from Data/Professions.lua (no client field is known until V10,
-- 🔍 I18). A recipe without a required skill counts as 0: the minimum of its rule, 10 PP, or 50 if rare (Q26).
function Artisan.RequiredSkill(recipeID)
	local entry = ns.Professions.Recipe(recipeID)
	if type(entry) ~= "table" then return 0, false end
	return positive(entry.rs) or 0, entry.rare == true
end

---------------------------------------------------------------------------------------------------------------------
-- Skill points
---------------------------------------------------------------------------------------------------------------------
-- ART_SKILL for every point of the profession above `from`, and ART_SKILL_MAX when it reaches the absolute maximum.
local function recordPoints(tracker, profession, from, t)
	local Key = ns.Trackers.Key
	local line, rank = profession.skillLine, profession.rank
	local secondary = profession.slot > Artisan.PRIMARY_SLOTS
	for point = from + 1, rank do
		tracker:Record("ART_SKILL", Key("sk", line, point), { sec = secondary and 1 or nil }, { t = t })
	end
	local maximum = ns.Professions.MAX_SKILL
	if from < maximum and rank >= maximum then
		tracker:Record("ART_SKILL_MAX", Key("skm", line), nil, { t = t })
	end
end

-- The ranks against their baseline. `settled` is the reading 5 s after the login, which counts as the first reading
-- even when it lists no profession. A profession seen for the first time only gets its baseline, except one that shows
-- at rank 1 after the first reading: it was just learned, and that point counts. Without a character key nothing moves.
local function checkSkills(tracker, settled)
	if not tracker:HasKey() then
		session.settled = session.settled or settled == true
		return
	end
	local list = ns.Compat.Professions.List()
	if #list == 0 and not settled then return end
	local state = tracker:State()
	local baseline = part(state, "skill")
	local readBefore = state.read == true
	local t = serverNow()
	for _, profession in ipairs(list) do
		local line, rank = profession.skillLine, profession.rank
		-- A rank of 0 is a profession the client has not filled in yet: as a baseline it would make every point new.
		if rank >= 1 and rank <= Artisan.MAX_RANK then
			local before = positive(baseline[line])
			if not before then before = (readBefore and rank == 1) and 0 or rank end
			baseline[line] = mathMax(before, rank)
			if rank > before then recordPoints(tracker, profession, before, t) end
		end
	end
	state.read = true
end

---------------------------------------------------------------------------------------------------------------------
-- Recipes
---------------------------------------------------------------------------------------------------------------------
-- ART_RECIPE, or ART_RECIPE_RARE in its place (Q24): once per recipe.
local function recordRecipe(tracker, recipeID, t)
	local k = ns.Trackers.Key("rc", recipeID)
	-- Both keys of the pair: a rare flag that changed never gives the recipe twice.
	if tracker:Consumed("ART_RECIPE", k) or tracker:Consumed("ART_RECIPE_RARE", k) then
		return tracker:Skip("CONSUMED")
	end
	local rs, rare = Artisan.RequiredSkill(recipeID)
	tracker:Record(rare and "ART_RECIPE_RARE" or "ART_RECIPE", k, { rs = rs }, { t = t })
end

-- NEW_RECIPE_LEARNED(recipeID). A recipe already saved was learned before (a profession dropped and taken again),
-- unless a reading of the window listed it a moment ago, before this event.
local function onLearned(tracker, id)
	local recipeID = positive(id)
	if not recipeID then return tracker:Skip("SECRET") end
	if not tracker:HasKey() then return end   -- left out of the saved recipes: the next reading of the window finds it
	local recipes = part(tracker:State(), "recipes")
	local t = serverNow()
	local listed = session.baselined[recipeID]
	session.baselined[recipeID] = nil
	if recipes[recipeID] ~= nil and not (listed and t - listed <= Artisan.LEARN_WINDOW) then
		return tracker:Skip("CONSUMED")
	end
	recipes[recipeID] = recipes[recipeID] or 0
	recordRecipe(tracker, recipeID, t)
end

-- The recipes of the open profession window, only the player's own: a recipe not saved yet is new when the window of
-- its profession was read before. The first reading of a profession is its baseline (its import is the backfill's,
-- Q27), and so is any reading that does not say which profession it shows.
local function scanRecipes(tracker)
	local Professions = ns.Compat.Professions
	if not Professions.OwnWindow() then return tracker:Skip("FOREIGN") end
	local list, partial = Professions.Recipes()
	if not list or next(list) == nil then return end   -- nothing to read: the window is closed or still empty
	if not tracker:HasKey() then
		session.scan = true
		return
	end
	local state = tracker:State()
	local recipes, scanned = part(state, "recipes"), part(state, "scanned")
	local line = Professions.OpenLine()
	local live = line ~= nil and scanned[line] ~= nil
	local ids = {}
	for recipeID, info in pairs(list) do
		if info.learned then ids[#ids + 1] = recipeID end
	end
	tsort(ids)
	local t = serverNow()
	for _, recipeID in ipairs(ids) do
		if recipes[recipeID] == nil then
			recipes[recipeID] = line or 0
			if live then
				recordRecipe(tracker, recipeID, t)
			else
				session.baselined[recipeID] = t
			end
		elseif recipes[recipeID] == 0 and line then
			recipes[recipeID] = line
		end
	end
	-- A first reading with entries the client hides is not a whole baseline: the next one takes the rest.
	if line and not scanned[line] and not partial then scanned[line] = t end
end

-- The list changes many times in a row (opening, filtering, crafting): it is read once, after the last change.
local function scheduleScan(tracker)
	ns.Timers:After(Artisan.SCAN_DELAY, function()
		if tracker:On() then scanRecipes(tracker) end
	end, SCAN_TAG)
end

---------------------------------------------------------------------------------------------------------------------
-- Crafts
---------------------------------------------------------------------------------------------------------------------
-- UNIT_SPELLCAST_SUCCEEDED("player", castGUID, spellID): a craft when the spell is a learned recipe. The first craft of
-- a recipe is ART_FIRST_CRAFT, every later one ART_CRAFT. Any other spell (gathering, fishing, disenchanting) is
-- ignored: its skill points are counted by the ranks.
local function onCast(tracker, castGUID, spellID)
	local recipeID = positive(spellID)
	if not recipeID then
		if Safe.IsSecret(spellID) then tracker:Skip("SECRET") end
		return
	end
	local recipes = tracker:State().recipes
	if type(recipes) ~= "table" or recipes[recipeID] == nil then return end
	local seconds = ns.Compat.Time.Monotonic()
	local occurrence = Artisan.Occurrence(castGUID, seconds and seconds * 1000)
	if not occurrence then return tracker:Skip("NO_DATA") end
	if session.lastCast[recipeID] == occurrence then return end   -- the same cast told twice
	session.lastCast[recipeID] = occurrence
	local t = serverNow()
	local subject = ns.Trackers.Key("rc", recipeID)
	if tracker:Consumed("ART_FIRST_CRAFT", subject) then
		tracker:Record("ART_CRAFT", ns.Trackers.Key("rc", recipeID, occurrence), nil, { t = t })
	else
		tracker:Record("ART_FIRST_CRAFT", subject, nil, { t = t })
	end
end

---------------------------------------------------------------------------------------------------------------------
-- The tracker
---------------------------------------------------------------------------------------------------------------------
local function start(tracker)
	tracker:Listen("SKILL_LINES_CHANGED", function() checkSkills(tracker) end)
	tracker:Listen("NEW_RECIPE_LEARNED", function(id) onLearned(tracker, id) end)
	tracker:Listen("TRADE_SKILL_SHOW", function() scheduleScan(tracker) end)
	tracker:Listen("TRADE_SKILL_LIST_UPDATE", function() scheduleScan(tracker) end)
	tracker:Listen("UNIT_SPELLCAST_SUCCEEDED", function(_, castGUID, spellID)
		onCast(tracker, castGUID, spellID)
	end, "player")
	ns.Timers:After(Artisan.LOGIN_DELAY, function()
		if tracker:On() then checkSkills(tracker, true) end
	end, LOGIN_TAG)
end

-- The character has its key: what was put off is read now.
local function retry(tracker)
	local settled, again = session.settled, session.scan
	session.settled, session.scan = false, false
	checkSkills(tracker, settled)
	if again then scheduleScan(tracker) end
end

Artisan.tracker = ns.Trackers.Register("artisan", { switch = "artisan", cat = "ART", start = start, retry = retry })
