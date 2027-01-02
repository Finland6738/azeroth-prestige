-- Compat, the professions and their recipes (SPEC-01 §9.7.5). A part of the door to the game: see Common.lua.
local _, ns = ...
local Compat = ns.Compat
local tools = Compat.tools
local api, first, field, index, call = tools.api, tools.first, tools.field, tools.index, tools.call
local str, num, bool, int, id = tools.str, tools.num, tools.bool, tools.int, tools.id
local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pcall, ipairs = type, pcall, ipairs

api(190, {
	{ id = "Professions.List", path = "GetProfessions", note = "🔍 I16" },
	{ id = "Professions.List", path = "GetProfessionInfo", note = "🔍 I16" },
	{ id = "Professions.RecipeCount", path = "C_TradeSkillUI.GetAllRecipeIDs", note = "with the window open 🔍 I17" },
	{ id = "Professions.RecipeIDs", path = "C_TradeSkillUI.GetAllRecipeIDs", note = "with the window open 🔍 I17" },
	{ id = "Professions.Learned", path = "C_TradeSkillUI.GetRecipeInfo", note = "with the window open 🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsTradeSkillReady", note = "🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsTradeSkillLinked", note = "🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsTradeSkillGuild", note = "🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsTradeSkillGuildMember", note = "🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsNPCCrafting", note = "🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsDataSourceChanging", note = "🔍 I17" },
	{ id = "Professions.OpenLine", path = "C_TradeSkillUI.GetBaseProfessionInfo", note = "with the window open 🔍 I17" },
})
api(250, {
	{ id = "Professions.RecipeName", path = "C_TradeSkillUI.GetRecipeInfo", note = "with the window open 🔍 Q29" },
})

local Professions = {}
Compat.Professions = Professions
Professions.MAX_RECIPES = 2000

-- The professions of the player: { { slot, skillLine, rank, max } } in the order of GetProfessions (prof1, prof2,
-- archaeology, fishing, cooking), rank without modifiers (🔍 I16). Unreadable ones are left out.
function Professions.List()
	local out = {}
	local slots = call("GetProfessions")
	if not slots then return out end
	for slot = 1, 5 do
		local index = id(slots[slot])
		local v = index and call("GetProfessionInfo", index)
		local skillLine, rank, max = v and id(v[7]), v and int(v[3]), v and int(v[4])
		if skillLine and rank and max then
			out[#out + 1] = { slot = slot, skillLine = skillLine, rank = rank, max = max }
		end
	end
	return out
end

-- The list of the recipes of the open profession window, nil when no window is open or the client does not answer.
local function recipeList()
	local list = first("C_TradeSkillUI.GetAllRecipeIDs")
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	return list
end

local function length(list) return #list end

-- How many recipes the open profession window lists, learned or not; nil like recipeList (🔍 I17). One call of the
-- client, whatever the number: what a change of the list is judged by before its recipes are read one by one.
function Professions.RecipeCount()
	local list = recipeList()
	local ok, n = pcall(length, list)
	return list and ok and num(n) or nil
end

-- Their ids, in the client's order; nil like recipeList (🔍 I17). The second result is false when an entry could not be
-- read and was left out.
function Professions.RecipeIDs()
	local list = recipeList()
	if not list then return nil end
	local out, whole = {}, true
	for i = 1, Professions.MAX_RECIPES do
		local ok, entry = pcall(index, list, i)
		local secret = ok and Safe.IsSecret(entry)
		if ok and not secret and entry == nil then break end
		local recipeID = ok and not secret and id(entry) or nil
		if recipeID then out[#out + 1] = recipeID else whole = false end
	end
	return out, whole
end

-- Whether the character has learned a recipe of the open window, nil when the client does not answer (🔍 I17). The skill
-- it requires comes from Data/Professions.lua until V10 names a field of the client (🔍 I18).
function Professions.Learned(recipeID)
	if not id(recipeID) then return nil end
	return bool(field(first("C_TradeSkillUI.GetRecipeInfo", recipeID), "learned"))
end

-- The name of a recipe of the open profession window, nil when unknown (the development export, 🔍 Q29).
function Professions.RecipeName(recipeID)
	if not id(recipeID) then return nil end
	return str(field(first("C_TradeSkillUI.GetRecipeInfo", recipeID), "name"))
end

-- What makes the profession window show something else than the player's own recipes.
local NOT_OWN = { "C_TradeSkillUI.IsTradeSkillLinked", "C_TradeSkillUI.IsTradeSkillGuild",
	"C_TradeSkillUI.IsTradeSkillGuildMember", "C_TradeSkillUI.IsNPCCrafting", "C_TradeSkillUI.IsDataSourceChanging" }

-- A state that answers nothing about the window. After "error" and "blocked" the second result of Safe.Call is a text,
-- not an answer.
local UNKNOWN = { error = true, blocked = true, secret = true }

-- true when the profession window can be read as the player's own: the client does not say it is not ready, nor that
-- it shows a linked or guild member's profession, an NPC's, or that its source is changing (🔍 I17). A check the
-- client does not have is passed; one that raises, is refused or answers with a secret is not.
function Professions.OwnWindow()
	local state, ready = Safe.Call("C_TradeSkillUI.IsTradeSkillReady")
	if UNKNOWN[state] or ready == false then return false end
	for _, path in ipairs(NOT_OWN) do
		local answered, yes = Safe.Call(path)
		if UNKNOWN[answered] or yes then return false end
	end
	return true
end

-- The skill line of the profession the window shows, nil when unknown (🔍 I17).
function Professions.OpenLine()
	return id(field(first("C_TradeSkillUI.GetBaseProfessionInfo"), "professionID"))
end
