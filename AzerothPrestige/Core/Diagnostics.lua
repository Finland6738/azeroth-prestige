-- Diagnostics: the report behind /azp debug and a small buffer of the addon's own Lua errors (SPEC-01 §9.7.15,
-- SPEC-10 §20.2). Lua 5.1. Adapted from Azeroth Accord (Core/Diagnostics.lua), same owner, GPL-3.0 (ADR 0013): the
-- error buffer, CleanError, the wrapped error handler, the section collector and the length limit come from there.
-- Changed: the sections are those of addon:AddDebugSection of Prestige, the names hidden are the account's characters
-- and the witnesses of the ledger, the copy box is a plain one here (the theme arrives in M3; since M2.10 it also shows
-- the content export of development builds) and every client call goes through Core/Compat.lua.
--
-- The report is English and is not translated (ADR 0010 point 7). It never holds a character name, a realm name or a
-- folder of the player's PC: the sections only count and name states, and every line is cleaned of the names this
-- client knows before it is shown.
local ADDON, ns = ...
local Diag = {}
ns.Diagnostics, ns.modules = Diag, ns.modules or {}
ns.modules.Diagnostics = Diag

local type, tostring, pcall, ipairs, pairs = type, tostring, pcall, ipairs, pairs
local concat, tsort, remove = table.concat, table.sort, table.remove

Diag.MAX_ERRORS = 10        -- distinct errors kept (the oldest goes first)
Diag.MAX_LENGTH = 300       -- characters kept of one error
Diag.MAX_COUNT = 9999
Diag.MAX_CHARS = 30000      -- characters of a report: a box with hundreds of KB is slow and no issue needs it
Diag.MIN_NAME = 2           -- a shorter word is never treated as a name

local errors = {}           -- { { text, count, at }, ... } oldest first
local installed, inside = false, false
local box                   -- the copy box, built at the first Show

local function isSecret(v)
	return ns.Compat ~= nil and ns.Compat.IsSecret(v)
end

---------------------------------------------------------------------------------------------------------------------
-- Error ring buffer
---------------------------------------------------------------------------------------------------------------------
-- The error text without the player's folders: `Interface\AddOns\AzerothPrestige\Core\Log.lua:12: boom` becomes
-- `AzerothPrestige/Core/Log.lua:12: boom`; a saved-variables folder loses the account's name, any other drive or home
-- path becomes `<path>`; no newlines, a length limit.
function Diag.CleanError(message)
	if isSecret(message) then return "<secret>" end
	local text = tostring(message == nil and "" or message)
	text = text:gsub("\r", ""):gsub("\n", " | ")
	text = text:gsub("\\", "/")                                  -- one kind of separator from here on
	text = text:gsub("%a:/[^\n]-/AddOns/", "")                   -- C:/Games/WoW/_forever_/Interface/AddOns/
	text = text:gsub("/[^%s:]-/Interface/AddOns/", "")           -- a Unix home folder before Interface/AddOns/
	text = text:gsub("Interface/AddOns/", "")
	text = text:gsub("Account/[^/:\"'|]+", "Account/<account>")  -- WTF/Account/<name>/...
	text = text:gsub("%f[%a]%a:/[^:\"'|]*", "<path>")            -- any other drive path, spaces included
	text = text:gsub("/[Uu]sers/[^:\"'|]*", "<path>")
	text = text:gsub("/[Hh]ome/[^:\"'|]*", "<path>")
	if #text > Diag.MAX_LENGTH then text = text:sub(1, Diag.MAX_LENGTH - 3) .. "..." end
	return text
end

local function now()
	local t = ns.Compat and ns.Compat.Time.Monotonic()
	return type(t) == "number" and t or 0
end

-- Keeps one error. The same text as the latest one only raises its counter.
function Diag.Record(message)
	local text = Diag.CleanError(message)
	local last = errors[#errors]
	if last and last.text == text then
		if last.count < Diag.MAX_COUNT then last.count = last.count + 1 end
		last.at = now()
		return
	end
	errors[#errors + 1] = { text = text, count = 1, at = now() }
	while #errors > Diag.MAX_ERRORS do remove(errors, 1) end
end

-- The kept errors, oldest first: { { text, count, at }, ... }. Not to be changed.
function Diag.Errors() return errors end
function Diag.ClearErrors() for i = #errors, 1, -1 do errors[i] = nil end end

-- Wraps the game's error handler once: an error whose text names this addon is kept, then goes on to the previous
-- handler unchanged. Errors of other addons are not recorded.
function Diag.Install()
	local Errors = ns.Compat and ns.Compat.Errors
	if installed or not Errors then return false end
	local previous = Errors.Handler()
	local function handler(message, ...)
		if not inside then
			inside = true
			pcall(function()
				if not isSecret(message) and tostring(message):find(ADDON, 1, true) then Diag.Record(message) end
			end)
			inside = false
		end
		if previous then return previous(message, ...) end
		return message
	end
	installed = Errors.SetHandler(handler)
	return installed
end

---------------------------------------------------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------------------------------------------------
-- { { name, placeholder }, ... }, longest first: every character key this client knows (the account's characters,
-- the counterparts and witnesses of the ledger), their name and realm parts, the character playing and its realm
-- (display and normalized), as <name> and <realm>.
local function knownNames()
	local out, seen = {}, {}
	local function add(name, placeholder)
		if type(name) == "string" and not isSecret(name) and #name >= Diag.MIN_NAME and not seen[name] then
			seen[name] = true
			out[#out + 1] = { name = name, placeholder = placeholder }
		end
	end
	-- The realm of the keys of WoW Forever ("Forever") is no one's name: hiding it would hide "WoW Forever" too.
	local function addRealm(realm)
		if realm ~= ns.Compat.Player.NO_REALM then add(realm, "<realm>") end
	end
	-- "Name-Realm" or "Name-Surname-Forever": every part before the last hyphen is a name, the last one the realm.
	local function addKey(key)
		if type(key) ~= "string" or isSecret(key) then return end
		local parts = {}
		for part in key:gmatch("[^%-]+") do parts[#parts + 1] = part end
		if #parts < 2 then return add(key, "<name>") end
		add(key, "<name>")
		add((key:gsub("%-[^%-]*$", "")), "<name>")
		for i = 1, #parts - 1 do add(parts[i], "<name>") end
		addRealm(parts[#parts])
	end
	pcall(function()
		local Player = ns.Compat.Player
		addKey(Player.CharKey())
		add(Player.Name(), "<name>")
		add(Player.Surname(), "<name>")
		add(Player.Realm(), "<realm>")
		add(Player.RealmName(), "<realm>")
	end)
	pcall(function()
		local account = ns.Config:Account()
		for key, entry in pairs(account and account.myChars or {}) do
			addKey(key)
			if type(entry) == "table" then addKey(entry.renamedTo) end
		end
	end)
	pcall(function()
		local char = ns.Config:Char()
		if not char then return end
		addKey(char.charKey)
		for _, ev in ipairs(char.ledger) do
			if type(ev.c) == "table" then addKey(ev.c.o) end
			if type(ev.w) == "table" then
				for _, witness in pairs(ev.w) do addKey(witness) end
			end
		end
	end)
	tsort(out, function(a, b)   -- "Name-Realm" before "Name"
		if #a.name ~= #b.name then return #a.name > #b.name end
		return a.name < b.name
	end)
	return out
end

-- true when the byte belongs to a word: an ASCII letter or digit, "_", or a byte of a UTF-8 letter.
local function wordByte(b)
	return b ~= nil and (b >= 128 or b == 95 or (b >= 48 and b <= 57) or (b >= 65 and b <= 90)
		or (b >= 97 and b <= 122))
end

-- Replaces the whole-word occurrences of the plain text `name`.
local function replaceWord(text, name, placeholder)
	local parts, from, search = {}, 1, 1
	while true do
		local first, last = text:find(name, search, true)
		if not first then break end
		local before = first > 1 and text:byte(first - 1) or nil
		if not wordByte(before) and not wordByte(text:byte(last + 1)) then
			parts[#parts + 1] = text:sub(from, first - 1) .. placeholder
			from, search = last + 1, last + 1
		else
			search = first + 1
		end
	end
	if from == 1 then return text end
	parts[#parts + 1] = text:sub(from)
	return concat(parts)
end

local function redact(text, names)
	text = text:gsub("Player%-%d+%-%x+", "<guid>")
	for _, n in ipairs(names) do text = replaceWord(text, n.name, n.placeholder) end
	return text
end

-- `text` with every known character key, name and realm replaced by <name> or <realm> (whole words), and every
-- player GUID by <guid>. Anything that is not a string comes back as it is.
function Diag.Redact(text)
	if type(text) ~= "string" or isSecret(text) then return text end
	return redact(text, knownNames())
end

---------------------------------------------------------------------------------------------------------------------
-- The report
---------------------------------------------------------------------------------------------------------------------
local function errorLines()
	if #errors == 0 then return { "No addon errors recorded this session" } end
	local lines = {}
	for i = #errors, 1, -1 do   -- latest first
		local e = errors[i]
		lines[#lines + 1] = (e.count > 1 and ("x" .. e.count .. " ") or "") .. e.text
	end
	return lines
end

-- The facts of the client and the build, in the order of the bug report form.
local function headerLines()
	local C = ns.Compat
	local version, build = C.Client.Build()
	local on = {}
	for _, name in ipairs(ns.Features.Names()) do
		if ns.Features.On(name) then on[#on + 1] = name end
	end
	return {
		"Azeroth Prestige diagnostics",
		("addon: %s (%s build)"):format(ns.addon:Version(), ns.Config.DEV and "development" or "release"),
		("client: %s (build %s)"):format(tostring(version or "unknown"), tostring(build or "unknown")),
		("interface: %s%s"):format(tostring(C.Client.Interface() or "unknown"),
			ns.addon:IsForever() and " (WoW Forever)" or " (not recognised as WoW Forever)"),
		("locale: %s"):format(tostring(C.Client.Locale() or "unknown")),
		("realm type: %s"):format(C.Client.RealmType() or "unknown (not Hardcore)"),
		("switches on: %s"):format(#on > 0 and concat(on, ", ") or "none"),
	}
end

-- The sections of the report, { { title, lines }, ... }: the last errors first, then every section registered with
-- addon:AddDebugSection. A section that fails says so, it never raises. Every line is cleaned of names.
function Diag.Collect()
	local names = knownNames()
	local sections = {}
	local function add(title, fn)
		local ok, lines = pcall(fn)
		if not ok then lines = { "error: " .. Diag.CleanError(lines) } end
		if type(lines) ~= "table" then lines = {} end
		local clean = {}
		for i, line in ipairs(lines) do
			clean[i] = isSecret(line) and "<secret>" or redact(tostring(line), names)
		end
		sections[#sections + 1] = { title = title, lines = clean }
	end
	add("Last errors", errorLines)
	for _, section in ipairs(ns.addon.debugSections) do add(section.title, section.linesFn) end
	return sections
end

-- The report as text. The cut of a long one falls on the last sections.
function Diag.Report()
	local ok, out = pcall(headerLines)
	if not ok then out = { "Azeroth Prestige diagnostics", "error: " .. Diag.CleanError(out) } end
	for _, section in ipairs(Diag.Collect()) do
		out[#out + 1] = ""
		out[#out + 1] = "== " .. tostring(section.title) .. " =="
		for _, line in ipairs(section.lines) do out[#out + 1] = line end
	end
	local text = concat(out, "\n")
	if #text > Diag.MAX_CHARS then
		text = text:sub(1, Diag.MAX_CHARS):gsub("[^\n]*$", "")
		text = text .. ("... report cut at %d characters"):format(Diag.MAX_CHARS)
	end
	return text
end

---------------------------------------------------------------------------------------------------------------------
-- The copy box
---------------------------------------------------------------------------------------------------------------------
-- A plain window with a scrolling edit box: the player selects nothing, only presses Ctrl+C. Raises when the client
-- lacks a piece (Show then uses the chat). No named frame: the addon creates no global.
local function buildBox()
	local UI = ns.Compat.UI
	local frame = assert(UI.CreateFrame("Frame", UI.Parent()))
	frame:SetSize(620, 420)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:EnableMouse(true)
	local background = frame:CreateTexture(nil, "BACKGROUND")
	background:SetAllPoints(frame)
	background:SetColorTexture(0, 0, 0, 0.9)   -- theme-ok: the plain box works with the interface switched off

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", 12, -10)
	title:SetText(ns.L["CMD_DEBUG_TITLE"])
	frame.title = title

	local close = UI.CreateFrame("Button", frame, "UIPanelCloseButton")
	if close then
		close:SetPoint("TOPRIGHT", 0, 0)
		close:SetScript("OnClick", function() frame:Hide() end)
	end

	local scroll = assert(UI.CreateFrame("ScrollFrame", frame, "UIPanelScrollFrameTemplate")
		or UI.CreateFrame("ScrollFrame", frame))
	scroll:SetPoint("TOPLEFT", 12, -32)
	scroll:SetPoint("BOTTOMRIGHT", -32, 12)

	local edit = assert(UI.CreateFrame("EditBox", scroll))
	edit:SetMultiLine(true)
	edit:SetAutoFocus(false)
	edit:SetFontObject("ChatFontNormal")
	edit:SetWidth(570)
	pcall(edit.SetMaxLetters, edit, 0)   -- no limit: the content export is longer than a report
	edit:SetScript("OnEscapePressed", function() frame:Hide() end)
	-- the box is for copying: what the player types is undone
	edit:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			self:SetText(frame.report or "")
			self:HighlightText()
		end
	end)
	scroll:SetScrollChild(edit)
	frame.edit = edit
	return frame
end

local function openBox(text, title)
	box = box or buildBox()
	box.title:SetText(title or ns.L["CMD_DEBUG_TITLE"])
	box.report = text
	box.edit:SetText(text)
	box:Show()
	box.edit:SetCursorPosition(0)
	box.edit:SetFocus()
	box.edit:HighlightText()
end

-- The copy box, nil before the first Show.
function Diag.Box() return box end

-- /azp debug: the report in the copy box, else line by line in the chat. Returns true when the box took it.
function Diag.Show()
	return Diag.ShowText(Diag.Report())
end

-- Any text in the copy box with its title (the CMD_DEBUG_TITLE one by default), else line by line in the chat: the
-- report, and the content export of development builds (Core/Export.lua). Returns true when the box took it.
function Diag.ShowText(text, title)
	text = tostring(text or "")
	local ok, why = pcall(openBox, text, title)
	if ok then return true end
	if ns.Log then ns.Log.Warn("Diagnostics", "copy box failed: %s", Diag.CleanError(why)) end
	for line in (text .. "\n"):gmatch("(.-)\n") do
		-- A "|" of a report line must not start a chat escape sequence.
		ns.addon:Print((line:gsub("|", "||")))
	end
	return false
end

Diag.Install()
