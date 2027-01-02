-- The same events in another order (step S.6, docs/roadmap/S-code-structure.md): what four plays put in the ledger
-- (Tests/fixtures/ledger_sequences.lua) is added again as it came, backwards and shuffled, all at once and with a compaction and
-- a new login on the way. Points, peaks, promotions, every event, compact, digest and summary must be those of the ledger before it
-- was cut in parts: EXPECTED was written by running this file on that code (0c699ec), and a wrong line says the new one.
--
-- A change of the rules, of the ladder or of the digest changes EXPECTED, on purpose: take the new lines from the failures.
local KEY = "Testchar-TestRealm"
local DAY = 86400
local ORDERS = { "played", "backward", "shuffled 1", "shuffled 2", "shuffled 3", "shuffled 4" }

-- "<sequence>, <order>, whole | cut" -> Global Prestige, events of the digest, its hash, and the hash of everything.
local EXPECTED = {
	["limits, played, whole"] = "4194 321 d16124af4e697631 ac2773bc9f990649",
	["limits, played, cut"] = "4013 185 72e0252ba605bd79 ee4cb0764cfff51b",
	["limits, backward, whole"] = "4194 321 d16124af4e697631 ec0748788cf80cfe",
	["limits, backward, cut"] = "3308 97 f85bfe5160d87054 9e5fba1e190218bc",
	["limits, shuffled 1, whole"] = "4194 321 d16124af4e697631 b7a57dfc50843030",
	["limits, shuffled 1, cut"] = "3238 116 269310e2a3715504 209dd10661cea431",
	["limits, shuffled 2, whole"] = "4194 321 d16124af4e697631 0ee87258de18c764",
	["limits, shuffled 2, cut"] = "3246 121 900a84df6e70af62 93988e301cacbd2e",
	["limits, shuffled 3, whole"] = "4194 321 d16124af4e697631 a4c31b00bdbd0b0e",
	["limits, shuffled 3, cut"] = "3433 124 eca5b25c3101d95a 5174495d78a30f27",
	["limits, shuffled 4, whole"] = "4194 321 d16124af4e697631 ed7fbafbad568221",
	["limits, shuffled 4, cut"] = "3552 129 497157c44b005a66 652a6ad47b774ad4",
	["edges, played, whole"] = "87685 132 8591f4972c89f03e f0e804d86f745483",
	["edges, played, cut"] = "87685 132 c2b401528177be38 27f5270dd75b3dd2",
	["edges, backward, whole"] = "87685 132 8591f4972c89f03e fb379b9ec108b89c",
	["edges, backward, cut"] = "87685 132 8591f4972c89f03e fb379b9ec108b89c",
	["edges, shuffled 1, whole"] = "87685 132 8591f4972c89f03e 8872b91fdf6f7fae",
	["edges, shuffled 1, cut"] = "87547 130 b1aed15d6366d4f5 ea01f9f7a718813e",
	["edges, shuffled 2, whole"] = "87685 132 8591f4972c89f03e 20ac4bc6196ee679",
	["edges, shuffled 2, cut"] = "87577 131 64b93a420ff05e06 267e970c982b3530",
	["edges, shuffled 3, whole"] = "87685 132 8591f4972c89f03e 2f4fd31abe9c93ad",
	["edges, shuffled 3, cut"] = "87655 131 5367913f9db3b5c2 92d7ee135ab1fc1e",
	["edges, shuffled 4, whole"] = "87685 132 8591f4972c89f03e bfa0fa27b8f002d5",
	["edges, shuffled 4, cut"] = "87685 132 f99204c842d1721d 2d1b98576eeae826",
	["history, played, whole"] = "33438 306 eb051161adf5ffbf 69861cba3bf5feb2",
	["history, played, cut"] = "33438 288 7ce0055578c72eff ba54826dd08fdb92",
	["history, backward, whole"] = "33438 306 eb051161adf5ffbf e0ef825e9b818cfe",
	["history, backward, cut"] = "33438 306 eb051161adf5ffbf e0ef825e9b818cfe",
	["history, shuffled 1, whole"] = "33438 306 eb051161adf5ffbf 14874829a9aa037e",
	["history, shuffled 1, cut"] = "28612 243 d6c280f33d48a8c0 62fa9fa41a0e7dd3",
	["history, shuffled 2, whole"] = "33438 306 eb051161adf5ffbf 219bf73183a7975b",
	["history, shuffled 2, cut"] = "28941 246 657958cf825cc98c 08a2c83b08bfb130",
	["history, shuffled 3, whole"] = "33438 306 eb051161adf5ffbf 5e3cb46c85715707",
	["history, shuffled 3, cut"] = "28527 251 29e66107518eaa88 f52fb0e9f9aa8372",
	["history, shuffled 4, whole"] = "33438 306 eb051161adf5ffbf 1c0e442f1b1d394b",
	["history, shuffled 4, cut"] = "27403 245 9508a3ea32df922a a658226b9bb0995b",
	["newcomer, played, whole"] = "18325 143 4c6afffcd0b74acb 4ae21f5df6b59b08",
	["newcomer, played, cut"] = "18098 131 6f1c21b326fcf711 984b1af2ef4391b1",
	["newcomer, backward, whole"] = "18325 143 9414ffb9ee222061 3ef332cad1f81d23",
	["newcomer, backward, cut"] = "16101 117 e3459c09734b1848 111206f465af0283",
	["newcomer, shuffled 1, whole"] = "18325 143 4bc1320e1220e9e1 6ae80493dcb0ed19",
	["newcomer, shuffled 1, cut"] = "17340 121 c39f45935f6c38a3 a206f0a902f4766c",
	["newcomer, shuffled 2, whole"] = "18325 143 6b75028533bbe178 59b6eda83aadf0de",
	["newcomer, shuffled 2, cut"] = "15573 116 dcdc124a447eccb4 a9dda38c97448c09",
	["newcomer, shuffled 3, whole"] = "18325 143 03eb3b64e90196fa a826db80dac25f3b",
	["newcomer, shuffled 3, cut"] = "17131 120 ae315063af26db6b 4fe28c8d569af78e",
	["newcomer, shuffled 4, whole"] = "18325 143 808e26c0280691f0 e7d7e1ac62a07f59",
	["newcomer, shuffled 4, cut"] = "15803 118 b0c2ec43d9c3867d 4e0d7c9e5b7a6959",
}

local function L() return NS.Ledger end

-- A value as text, its keys in order.
local function text(v)
	if type(v) ~= "table" then return type(v) == "number" and ("%.17g"):format(v) or tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b)
		if type(a) ~= type(b) then return type(a) == "number" end
		return a < b
	end)
	for i, k in ipairs(keys) do out[i] = tostring(k) .. "=" .. text(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end

-- The numbers of Lehmer's generator: the same on every computer, as math.random is not.
local function shuffled(list, seed)
	local out, x = {}, seed * 7919
	for i, v in ipairs(list) do out[i] = v end
	for i = #out, 2, -1 do
		x = (x * 48271) % 2147483647
		local j = 1 + x % i
		out[i], out[j] = out[j], out[i]
	end
	return out
end

local function inOrder(list, order)
	local seed = order:match("%d+$")
	if seed then return shuffled(list, tonumber(seed)) end
	local out = {}
	for i, v in ipairs(list) do out[order == "played" and i or #list + 1 - i] = v end
	return out
end

-- SHA-256 is slow on the mock client: the ids of a sequence are made once, and everything is hashed by Hash.Fast, twice from
-- different starts.
local ids = {}
local function hash(all) return ("%08x%08x"):format(NS.Hash.Fast(all), NS.Hash.Fast(all, 7919)) end

-- The events of a sequence, complete, and the first and the last time.
local function eventsOf(name)
	local data = T.fixture("ledger_sequences")
	local list, first, last = {}, math.huge, 0
	ids[name] = ids[name] or {}
	for i, row in ipairs(data[name]) do
		local t, r, k, c, more = data.START + row[1], row[2], row[3], row[4], row[5] or {}
		local rule = NS.Ruleset.Rule(1, r)
		ids[name][i] = ids[name][i] or L().EventId(KEY, r, k, t, rule and rule.once)
		list[i] = { id = ids[name][i], t = t, r = r, k = k, c = c, rv = 1,
			tl = more.tl or 1, src = more.src, why = more.why }
		first, last = math.min(first, t), math.max(last, t)
	end
	return list, first, last
end

-- Adds the events to a new character and says all that came of it.
local function outcome(list, empty, first, last, cut)
	local said = {}
	for _, name in ipairs({ "LEDGER_APPENDED", "LEDGER_REJECTED", "POINTS_CHANGED", "PROMOTION", "LEDGER_RECOMPUTED", "LEDGER_COMPACTED" }) do
		NS.Bus:On(name, function(...) if said then said[#said + 1] = name .. text({ ... }) end end)
	end
	local db = NS.Config.Copy(empty)
	NS.Config.db.char = db
	L():Start()
	for i, ev in ipairs(list) do
		L():Append(ev, first + 29 * DAY)
		-- a middle day goes to compact, in the middle of the work: what is older is refused from then on
		if cut and i == math.floor(#list / 2) then L():Compact(math.floor((2 * first + last) / 3) + 30 * DAY) end
		if cut and i == math.floor(#list * 3 / 4) then L():Start() end
	end
	local digest, summary = L():Digest(), L():Summary()
	local all = { table.concat(said, "\n"), text(db), text(digest), text(summary), text(L().lowered), text(L():Aggregates()) }
	L():Start()
	all[#all + 1] = text({ L():Points(), L():Peak(), L():Digest(), L():Summary() })   -- and after a login
	local line = ("%d %d %s %s"):format(L():GP(), digest.n, digest.h, hash(table.concat(all, "\n\n")))
	said = nil
	return line
end

for _, name in ipairs({ "limits", "edges", "history", "newcomer" }) do
	describe("the events of the play " .. name .. " in another order", function()
		for _, order in ipairs(ORDERS) do
			it("give what they gave before S.6: " .. order, function()
				local list, first, last = eventsOf(name)
				list = inOrder(list, order)
				local empty = NS.Config.Copy(NS.Config:Char())
				for _, how in ipairs({ "whole", "cut" }) do
					local label = ("%s, %s, %s"):format(name, order, how)
					eq(outcome(list, empty, first, last, how == "cut"), EXPECTED[label], label)
				end
			end)
		end
	end)
end
