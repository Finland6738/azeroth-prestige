-- Config, the character playing (SPEC-02 §8.5, SPEC-04 §10.2, §10.2.1, ADR 0021): its key, its own id, the account's own
-- characters (myChars), and the data of a deleted character of the same name, which is put aside.
--
-- UpdateCharacter() registers the character once the client has said who it is, and again when its key changes (Init asks
-- when azeroth-lib's Client tells it, at PLAYER_ENTERING_WORLD and a second later, ADR 0021). Game data is read through
-- ns.Compat only; the issues and the debug lines never hold a character name.
local ADDON, ns = ...
local Config = ns.Config

local Safe = LibStub("AzerothLib-Safe-1.0")
local Client = LibStub("AzerothLib-Client-1.0")
local type, pairs, ipairs, tostring, select = type, pairs, ipairs, tostring, select
local mathFloor, huge, tsort, concat = math.floor, math.huge, table.sort, table.concat
local violation, mergeDefaults, issue = Config.Violation, Config.MergeDefaults, Config.Issue
local isEpoch, epochNow = ns.Values.IsEpoch, ns.Clock.Epoch

---------------------------------------------------------------------------------------------------------------------
-- The character key and the account's own characters (SPEC-02 §8.5, SPEC-04 §10.2)
---------------------------------------------------------------------------------------------------------------------
-- "Name-NormalizedRealm" (SPEC-02 §6.1), or "Name-Surname-Forever" with a surname (a WoW Forever character, whose
-- realm is Compat.Player.NO_REALM, SPEC-11 Q32): the realm is always after the last hyphen. nil when a part is missing
-- or cannot be a part of a key. The realm loses its spaces, hyphens and apostrophes, as GetNormalizedRealmName does;
-- the name and the surname are taken as they are.
function Config.CharKey(name, realm, surname)
	if type(name) ~= "string" or type(realm) ~= "string" then return nil end
	if surname == "" then surname = nil end
	if surname ~= nil and type(surname) ~= "string" then return nil end
	if Safe.IsSecret(name) or Safe.IsSecret(realm) or (surname and Safe.IsSecret(surname)) then return nil end
	realm = realm:gsub("[%s%-']", "")
	if name == "" or realm == "" or name:find("[%s%-]") then return nil end
	if surname and surname:find("[%s%-]") then return nil end
	local key = name .. (surname and ("-" .. surname) or "") .. "-" .. realm
	if #key > 64 then return nil end
	return key
end

-- The key of another player, from their name as the client or a message writes it: nil and "SECRET", or "NAME" for a first
-- name alone and for a text that can be read in two ways. The only place that turns such a name into a key: if the client
-- writes the names in another way 🔍 (SPEC-06 §12.8), this function changes alone. Router.KeyOf is its name for the senders.
function Config.KeyOfName(name)
	if Safe.IsSecret(name) then return nil, "SECRET" end
	local form = Config.rules["char.charKey"]
	if type(name) ~= "string" or name == "" or #name > 2 * form.maxLen then return nil, "NAME" end
	local key, why = Client.SavedName(name)
	if not key and why == "name only" and not name:find("[ %-]") then
		local realm = Client.Realm()   -- on a client with realms a name of ours comes without it
		if realm then key, why = Client.SavedName(name .. "-" .. realm) end
	end
	if why ~= nil or not Config.IsCharKey(key) then return nil, "NAME" end
	return key
end

-- A key as a screen shows it: "Name-Surname-Forever" is "Name Surname" and "Name-Forever" is "Name"; a key with a realm
-- stays as it is, and so does anything that is not a key.
function Config.ShownName(key)
	if type(key) ~= "string" then return "" end
	local name, surname = key:match("^([^%-]+)%-([^%-]+)%-Forever$")
	if name then return name .. " " .. surname end
	return (key:gsub("%-Forever$", ""))
end

-- Whether a text has one of the two forms of a character key, and nothing that could be a colour or a link.
function Config.IsCharKey(key)
	if type(key) ~= "string" or Safe.IsSecret(key) or key:find("[%z\1-\31\127|]") then return false end
	return violation(Config.rules["char.charKey"], key) == nil
end

-- Whether the saved key says more than what the client gives now (ADR 0021, point 4): the client has no realm and no
-- surname, and the saved key has the same first name with one of them. A surname that is the saved realm says nothing
-- new: a client whose realm is late may give it there. Not when both GUIDs can be read and differ: another character.
local function savedIsBetter(char, name, realm, surname, guid)
	if realm or type(char.charKey) ~= "string" then return false end
	local savedName, rest = char.charKey:match("^([^%-]+)%-(.+)$")
	if savedName ~= name or rest == ns.Compat.Player.NO_REALM then return false end
	if surname and surname ~= rest then return false end
	return not (guid and char.guid and guid ~= char.guid)
end

-- The key of the character playing: the one registered in this session; else what the client says, once it has said who
-- the player is (Compat.Player.Identified; on WoW Forever, which gives no realm name, with the surname and
-- Compat.Player.NO_REALM) and the saved key does not say more; else the one saved in the CharDB, else nil. nil too while
-- the saved data may be of a deleted character (Config.undecided, D-66): who needs a key waits for CHARACTER_REGISTERED, so
-- nothing is scored on the wrong side.
function Config:MyCharKey()
	if Config.myKey then return Config.myKey end
	if Config.undecided then return nil end
	local char = Config.db.char
	local saved = char and char.charKey or nil
	local Player = ns.Compat and ns.Compat.Player
	if not Player or not Player.Identified() then return saved end
	local name, realm, surname = Player.Name(), Player.Realm(), Player.Surname()
	if char and savedIsBetter(char, name, realm, surname, Player.GUID()) then return saved end
	return Config.CharKey(name, Player.RealmKey(), surname) or saved
end

-- Whether `key` is the character playing, also while myChars does not have it yet (IsMyChar, below, knows only who was
-- registered: renamed ones and the other characters of the account too).
function Config:IsPlaying(key)
	return key ~= nil and key == Config:MyCharKey()
end

-- The GUID of the character playing, nil when the client does not give one that can be read.
local function clientGUID()
	local Player = ns.Compat and ns.Compat.Player
	local guid = Player and Player.GUID() or nil
	if type(guid) ~= "string" or #guid > 64 then return nil end
	return guid
end

-- The highest level at which the character of this data is known to have been, and the time of its last event; nil without
-- any. Only what the addon recorded while it was played says it: an import has the level of its quest in `pl`.
local function highestLevel(char)
	local highest, last
	for _, ev in ipairs(char.ledger) do
		local pl = ev.src == nil and type(ev.c) == "table" and ev.c.pl
		if isEpoch(pl) and pl >= 1 and (not highest or pl > highest) then highest = pl end
		if not last or ev.t > last then last = ev.t end
	end
	return highest, last
end

-- Seconds by which the time played may be lower than the saved one and still be of the same character: between two answers
-- of the game the saved one is counted here (Core/Played.lua), and may run a little ahead.
Config.PLAYED_MARGIN = 120

-- Whether the saved data is of another character, which had this name and was deleted (D-66, SPEC-04 §10.2.1). The client
-- does not say that a character was deleted, and the GUID alone does not either: it may change when a character moves to
-- another realm or ruleset. What tells is what never goes down in the life of a character, the level and the time played:
--   "SAME"    the GUIDs are equal, or one of them cannot be read: nothing to decide
--   "OTHER"   another GUID, and a level lower than one the data has seen or less time played: a new character. The second
--             result is why, "LEVEL" or "PLAYED"; then the highest level and the time of the last event
--   "MOVED"   another GUID and no less time played: the same character, elsewhere
--   "DOUBT"   another GUID, and data with no time played, of before Config.played was kept: it stays
--   "WAIT"    the game has not said the time played yet, and it will decide
--   "LATER"   the level cannot be read yet, or the game gave no answer: decided when it can be
local function whoseData(char)
	local guid = clientGUID()
	if Config.readOnly.char or not guid or not char.guid or char.guid == guid then return "SAME" end
	local level, played = ns.Compat.Player.Level(), Config.played
	local highest, last = highestLevel(char)
	if level and highest and level < highest then return "OTHER", "LEVEL", highest, last end
	if char.played then
		if not played then return Config.noAnswer and "LATER" or "WAIT" end
		if played + Config.PLAYED_MARGIN < char.played then return "OTHER", "PLAYED", highest, last end
		return "MOVED"
	end
	return level and "DOUBT" or "LATER"
end

-- A new id for a character: 16 hexadecimal digits, made once and saved with its data. It names the character when its
-- GUID, realm and name cannot: it stays for its whole life, and a new character of the same name has another one (D-66).
-- nil when the client cannot hash: the next login tries again.
local made = 0
local function newId(...)
	made = made + 1
	local Time, parts = ns.Compat.Time, { "character", epochNow(), made }
	parts[#parts + 1] = Time.Precise()
	for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
	return ns.Hash and ns.Hash.Short(concat(parts, "\31"), 16) or nil
end

-- What an import puts in the place of the same fields (SPEC-04 §10.9.6). Everything else stays: it is of the player, of the
-- client or of this session, not of the history.
local HISTORY = { "id", "joined", "createdAt", "rv", "points", "peak", "ledger", "compact", "oneTime", "imported", "before",
	"celebrationQueue" }

local function putInPlace(new) _G[Config.VARIABLES.char], Config.db.char = new, new end

-- What stays with the name when a new character takes it: the player's settings, the version of the profile (the others
-- know it by the name, and refuse a lower one) and the list itself. Every other field goes, also one this version does
-- not know. A new field of the character's data belongs here only if it is the player's.
local STAYS = { schema = true, settings = true, profileVersion = true, former = true }

-- Puts the data of a deleted character aside, whole, in char.former and starts the new one from zero, with an id of its
-- own (D-65, D-66). Called at PLAYER_LOGIN before any module starts, and by RegisterCharacter for what the client says later.
-- The new table is made first and takes the place of the old one in one assignment, so an error on the way changes nothing;
-- the GUID is in it, so the next login finds nothing to do. Ledger, Boost and the queue see another table and read it; who
-- keeps more is told by CHARACTER_REGISTERED when they were running already. Returns true when it did.
function Config:SetAsideFormer(now)
	local old = Config.db.char
	if not old then return false end
	local whose, why, highest, last = whoseData(old)
	Config.undecided = whose == "WAIT"
	if whose ~= "OTHER" then return false end
	local data, new = {}, {}
	for key, value in pairs(old) do
		-- what an import can go back to is of the character that plays: nobody can ask for it any more
		if STAYS[key] then new[key] = value elseif key ~= "before" then data[key] = value end
	end
	data.schema, data.profileVersion = old.schema, old.profileVersion
	local account = Config.db.account
	local entry = old.charKey and account and account.myChars[old.charKey]
	new.guid = clientGUID()
	new.id = newId(new.guid, old.id)
	new.former = {}
	for i, former in ipairs(old.former or {}) do new.former[i] = former end
	new.former[#new.former + 1] = { why = why, at = isEpoch(now) and now or epochNow(), guid = old.guid,
		id = old.id or newId(old.guid, old.charKey), charKey = old.charKey, level = highest, last = last,
		seen = entry and entry.guid == old.guid and entry.lastSeen or nil, data = data }
	mergeDefaults(new, Config.defaults.char)
	putInPlace(new)

	issue(("char: another character had this name (another GUID, and %s): its %d event(s) put aside in char.former")
		:format(why == "LEVEL" and "a lower level" or "less time played", #data.ledger))
	Config.recreated = true
	if Config.enabled then
		Config.late = true
		Config:SayRecreated()
	end
	return true
end

-- Puts another history in the place of the saved one: an import, or the way back (Domain/Backup/Backup.lua). `history` has the
-- fields of HISTORY, one that is missing goes; `trackers` only when it has it. The new table is made first and takes the place of
-- the old one in one assignment, as above, and the old one is not touched: it is returned, for Config:PutBack. Who keeps a
-- table of the character is told by who calls (CHARACTER_REGISTERED).
function Config:PutHistory(history)
	local old, new = Config.db.char, {}
	for key, value in pairs(old) do new[key] = value end
	for _, key in ipairs(HISTORY) do new[key] = history[key] end
	if history.trackers then new.trackers = history.trackers end
	putInPlace(new)
	return old
end

function Config:PutBack(old) putInPlace(old) end

-- Writes the character's entry in myChars (guid, firstSeen once, lastSeen) and the CharDB's charKey, guid and createdAt
-- (once), then emits CHARACTER_REGISTERED(charKey[, true]), true when SetAsideFormer ran with the modules running. An older
-- character's data is put aside first. A rename keeps the old entry, marked renamedTo: found by the GUID, or
-- by the charKey the CharDB had. When this session had registered another key, that one was wrong: its entry is marked
-- too, and an entry that pointed to it points to the new one. A character without an id gets one; one that moved (another
-- GUID) keeps its own. Returns true, or false and "NOT_LOADED" | "NO_CHARKEY" | "UNDECIDED" (Config.undecided). In
-- read-only mode it writes the working copies only, so the anti-alt rule still knows this character during the session.
function Config:RegisterCharacter(now)
	if not Config.db.account or not Config.db.char then return false, "NOT_LOADED" end
	now = isEpoch(now) and now or epochNow()
	Config:SetAsideFormer(now)
	local account, char = Config.db.account, Config.db.char
	if Config.undecided then
		Config.myKey = nil
		return false, "UNDECIDED"
	end
	local wrong = Config.myKey   -- of this session; wrong only if the key below is another one
	Config.myKey = nil
	local key = Config:MyCharKey()
	if not key then
		if not Config.keyIssue then issue("character key unknown at login: myChars not updated") end
		Config.keyIssue = true   -- once: UpdateCharacter asks again and again
		return false, "NO_CHARKEY"
	end
	local guid, whose = clientGUID(), whoseData(char)
	if ns.Log and whose == "DOUBT" then
		ns.Log.Warn("Config", "another GUID, and nothing that says another character: the data stays, with the new GUID")
	elseif ns.Log and whose == "MOVED" then
		ns.Log.Info("Config", "another GUID and no less time played: the same character, moved; it keeps its data and its id")
	end
	if guid and whose ~= "LATER" then char.guid = guid end   -- later: the saved one is what will tell
	guid = guid or char.guid
	if not char.id and not Config.readOnly.char then char.id = newId(guid, key) end

	local myChars = account.myChars
	local function renamed(oldKey)
		local old = myChars[oldKey]
		if oldKey ~= key and type(old) == "table" and old.renamedTo == nil then old.renamedTo = key end
	end
	if wrong and wrong ~= key then
		for _, entry in pairs(myChars) do
			if type(entry) == "table" and entry.renamedTo == wrong then entry.renamedTo = key end
		end
	end
	if char.charKey and char.charKey ~= key then renamed(char.charKey) end
	if guid then
		for otherKey, entry in pairs(myChars) do
			if type(entry) == "table" and entry.guid == guid then renamed(otherKey) end
		end
	end

	local entry = myChars[key]
	if type(entry) ~= "table" then
		entry = { firstSeen = now, publicAlt = false }
		myChars[key] = entry
	end
	-- The character playing is not renamed: after a wrong key, a rename and back, or a new character that took an old name
	entry.renamedTo = nil
	if guid then entry.guid = guid end
	if not isEpoch(entry.firstSeen) or entry.firstSeen == 0 then entry.firstSeen = now end
	entry.lastSeen = now
	if type(entry.publicAlt) ~= "boolean" then entry.publicAlt = false end

	char.charKey = key
	if not isEpoch(char.createdAt) then char.createdAt = now end
	Config.myKey = key
	local late = Config.late
	Config.late = nil
	if not ns.Bus then return true end
	if late then ns.Bus:Emit("CHARACTER_REGISTERED", key, true) else ns.Bus:Emit("CHARACTER_REGISTERED", key) end
	return true
end

-- Registers the character when the client has said who it is, and again when the key is no longer the one registered: a
-- realm or a surname that came late (ADR 0021, points 2 and 5). Returns true when the character is registered with its
-- key, or false and "WAIT" (the client has not said it: nothing is written) or a reason of RegisterCharacter.
function Config:UpdateCharacter(now)
	local Player = ns.Compat and ns.Compat.Player
	if not Player or not Player.Identified() then return false, "WAIT" end
	local registered = Config.myKey
	Config.myKey = nil
	local key = Config:MyCharKey()
	Config.myKey = registered
	local char = Config.db.char
	local whose = char and whoseData(char)
	if registered and key == registered and (whose == "SAME" or whose == "LATER") then return true end
	return Config:RegisterCharacter(now)
end

-- The seconds the character was played, as the game says them now (Core/Played.lua), or nil: the game gives no answer, and
-- nobody waits for it any longer. Decides what waited for it, then saves it with the data it belongs to. The GUID must be
-- readable: without it the saved one, which may be of a deleted character, stays to tell.
function Config:SetPlayed(seconds, now)
	local char = Config.db.char
	if not char then return false end
	local whole = type(seconds) == "number" and seconds >= 0 and seconds < huge and mathFloor(seconds) or nil
	if whole then Config.played = whole else Config.noAnswer = true end
	if whoseData(char) ~= "SAME" or Config.undecided then
		Config:UpdateCharacter(now)
		char = Config.db.char
	end
	local guid = clientGUID()
	if not whole or not guid or char.guid ~= guid or Config.readOnly.char then return false end
	char.played = whole
	return true
end

-- The anti-alt rule (SPEC-02 §8.5): true when `x`, a charKey or a GUID, is one of this account's characters, renamed
-- ones included.
function Config:IsMyChar(x)
	if type(x) ~= "string" or x == "" then return false end
	if Safe.IsSecret(x) then return false end
	local account = Config.db.account
	local myChars = account and account.myChars
	if type(myChars) ~= "table" then return false end
	if type(myChars[x]) == "table" then return true end
	for _, entry in pairs(myChars) do
		if type(entry) == "table" and entry.guid == x then return true end
	end
	return false
end

-- This account's characters as the settings list them (M4.11): { { key, current, publicAlt } }, the one playing first,
-- then by name. A name of before a rename is not a character any more.
function Config:OwnCharacters()
	local account = Config.db.account
	local list = {}
	for key, entry in pairs(account and type(account.myChars) == "table" and account.myChars or {}) do
		if type(entry) == "table" and entry.renamedTo == nil and Config.IsCharKey(key) then
			list[#list + 1] = { key = key, current = key == Config.myKey, publicAlt = entry.publicAlt == true }
		end
	end
	tsort(list, function(a, b)
		if a.current ~= b.current then return a.current end
		return a.key < b.key
	end)
	return list
end

-- Whether one of this account's characters is shown publicly as an alt (SPEC-06 §12.7), chosen one by one. Emits
-- CONFIG_CHANGED("account.myChars"). Returns true, or false and "NOT_LOADED" | "READONLY" | "BAD_KEY" | "BAD_VALUE".
function Config:SetPublicAlt(key, on)
	local account = Config.db.account
	if not account or type(account.myChars) ~= "table" then return false, "NOT_LOADED" end
	if Config.readOnly.account then return false, "READONLY" end
	local entry = Config.IsCharKey(key) and account.myChars[key]
	if type(entry) ~= "table" or entry.renamedTo ~= nil then return false, "BAD_KEY" end
	if type(on) ~= "boolean" then return false, "BAD_VALUE" end
	entry.publicAlt = on
	if ns.Bus then ns.Bus:Emit("CONFIG_CHANGED", "account.myChars") end
	return true
end
