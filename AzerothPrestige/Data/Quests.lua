-- Quests: only the exceptions to what the client says about quests, and the storylines of Adventurer
-- (SPEC-03 §7.12.3, §7.12.7, §7.12.8, SPEC-01 §9.12). Lua 5.1. Pure data and pure functions: no game API, no _G.
-- New in Azeroth Prestige.
--
-- Curation notes (SPEC-11 Q28, Q29, risk R13): nothing here is copied from a third-party database. The client gives
-- the level, the elite flag and the repeatable flag of a quest (C_QuestLog, 🔍 I7, I8); an entry here is only an
-- exception observed in the game (src = "obs") or read by the development export (src = "api"), and its l wins.
-- The storylines (`chains`, ADV_STORY) are chosen and valued by the owner (Q28): until then the list is empty and the
-- rule gives no points. A chain id is letters, digits and "_", at most 16 characters, and is never reused. Made-up
-- sample data for the tests is in Tests/fixtures/content_sample.lua (never shipped). Raise `version` whenever the
-- content changes.
--
--   quests[questID] = { l, e = elite or group, rp = repeatable, src }
--   chains[chainId] = { v = 500..2000, q = { questID, ... }, src }   -- complete when every quest is completed
local _, ns = ...
local Quests = { version = 1, quests = {}, chains = {} }
ns.Quests, ns.modules = Quests, ns.modules or {}
ns.modules.Quests = Quests

local type, pairs, ipairs = type, pairs, ipairs
local tsort = table.sort

local byQuest = {}   -- questID -> the chain ids that contain it (sorted), rebuilt by Set

local function index()
	byQuest = {}
	for chainId, chain in pairs(Quests.chains) do
		if type(chain) == "table" and type(chain.q) == "table" then
			for _, questID in ipairs(chain.q) do
				byQuest[questID] = byQuest[questID] or {}
				byQuest[questID][#byQuest[questID] + 1] = chainId
			end
		end
	end
	for _, list in pairs(byQuest) do tsort(list) end
end

function Quests.Quest(questID) return Quests.quests[questID] end
function Quests.Chain(chainId) return Quests.chains[chainId] end

-- The ids of the chains that contain the quest, sorted; an empty list when none.
function Quests.ChainsOf(questID)
	local out = {}
	for i, chainId in ipairs(byQuest[questID] or {}) do out[i] = chainId end
	return out
end

-- The key of the content: the version and the number of quests and chains, "1:0:0". The backfill keeps it with the
-- quests source and runs the source again when it changes (SPEC-03 §7.12.6), so a storyline added by a later version
-- is still imported for a character that installed an earlier one.
function Quests.ContentKey()
	local quests, chains = 0, 0
	for _ in pairs(Quests.quests) do quests = quests + 1 end
	for _ in pairs(Quests.chains) do chains = chains + 1 end
	return ("%s:%d:%d"):format(tostring(Quests.version), quests, chains)
end

-- Replaces the content (the content block below, written by tools/gen_content.py, or a fixture in the tests).
function Quests.Set(data)
	data = type(data) == "table" and data or {}
	Quests.version = data.version or Quests.version
	Quests.quests = type(data.quests) == "table" and data.quests or {}
	Quests.chains = type(data.chains) == "table" and data.chains or {}
	index()
end

-- @content-begin: tools/gen_content.py rewrites the lines up to @content-end from a content export (entries with
-- src = "obs" are hand corrections and are kept). Edit an entry by hand only with src = "obs".
Quests.Set({
	version = 1,
	quests = {},
	chains = {},
})
-- @content-end
