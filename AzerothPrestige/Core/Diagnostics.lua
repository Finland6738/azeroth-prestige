-- Diagnostics: the report behind /azp debug (SPEC-01 §9.7.15, SPEC-10 §20.2). Lua 5.1. AzerothLib-Report-1.0 (MIT,
-- ADR 0020) keeps the errors, hides paths and names and makes the text; here are what is ours: the names to hide, the
-- "Client" section, the wrapped error handler and the copy box (plain, the theme arrives in M3; since M2.10 it also
-- shows the content export of development builds, and since E.2 the character's data). The handler and the box are adapted from Azeroth Accord
-- (Core/Diagnostics.lua), same owner, GPL-3.0 (ADR 0013). Every client call goes through Core/Compat/.
--
-- The report is English and is not translated (ADR 0010 point 7). ns.Report is the library's object, called directly:
-- Error(text), Clean(text), Add(title, fn) and Text().
local ADDON, ns = ...
local Diag = {}
ns.Diagnostics, ns.modules = Diag, ns.modules or {}
ns.modules.Diagnostics = Diag

local Safe, Client = LibStub("AzerothLib-Safe-1.0"), LibStub("AzerothLib-Client-1.0")
local type, tostring, pcall, ipairs, pairs = type, tostring, pcall, ipairs, pairs
local concat = table.concat

local installed, inside = false, false
local box                   -- the copy box, built at the first Show
local holder                -- called once when the text of the box is no longer there (Diag.Open)

Diag.CHAT_LINES = 30        -- lines of a text the chat gets when the copy box cannot be built

---------------------------------------------------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------------------------------------------------
-- Every character this client knows, as a list of plain texts for the report to hide: the character playing with its
-- surname, realm and guild in each form the client writes (Client.Names of azeroth-lib: also what is not sure yet), the
-- account's characters with their renamedTo, the counterparts and witnesses of the ledger. The library cuts a key into
-- its parts. Each text comes once: past 20000 different ones the library withholds the whole report.
--
-- nil, so that the report is withheld too, when a part cannot be read: without the other characters of the account and
-- of the ledger the list would look complete and not be. Saved data that did not load is read as the client gave it: a
-- part of it that has another type holds no name we know, and does not withhold the report, which explains the error.
local function knownNames()
	local list, seen = {}, {}
	local function add(name)
		if type(name) == "string" and not Safe.IsSecret(name) and not seen[name] then
			seen[name] = true
			list[#list + 1] = name
		end
	end
	local player = pcall(function()
		add(ns.Config:MyCharKey())
		for _, name in ipairs(Client.Names()) do add(name) end
	end)
	if player and ns.Config.loadError then
		local function part(t, key) return type(t) == "table" and type(t[key]) == "table" and t[key] or {} end
		local account, char = ns.Config.Raw("account"), ns.Config.Raw("char")
		for key, entry in pairs(part(account, "myChars")) do
			add(key)
			if type(entry) == "table" then add(entry.renamedTo) end
		end
		if type(char) == "table" then add(char.charKey) end
		for _, ev in pairs(part(char, "ledger")) do
			add(part(ev, "c").o)
			for _, witness in pairs(part(ev, "w")) do add(witness) end
		end
		return list
	end
	local account = pcall(function()
		for key, entry in pairs(ns.Config:Account().myChars) do
			add(key)
			if type(entry) == "table" then add(entry.renamedTo) end
		end
	end)
	local ledger = pcall(function()
		local char = ns.Config:Char()
		add(char.charKey)
		for _, ev in ipairs(char.ledger) do
			if type(ev.c) == "table" then add(ev.c.o) end
			if type(ev.w) == "table" then
				for _, witness in pairs(ev.w) do add(witness) end
			end
		end
	end)
	if player and account and ledger then return list end
	return nil
end

---------------------------------------------------------------------------------------------------------------------
-- The report
---------------------------------------------------------------------------------------------------------------------
-- The facts of the client and the build that the library's header does not have, in the order of the bug report form.
local function clientLines()
	local C = ns.Compat
	local version, build = C.Client.Build()
	local on = {}
	for _, name in ipairs(ns.Features.Names()) do
		if ns.Features.On(name) then on[#on + 1] = name end
	end
	return {
		("addon: %s (%s build)"):format(ns.addon:Version(), ns.Config.DEV and "development" or "release"),
		("client: %s (build %s)"):format(tostring(version or "unknown"), tostring(build or "unknown")),
		("interface: %s%s"):format(tostring(C.Client.Interface() or "unknown"),
			ns.addon:IsForever() and " (WoW Forever)" or " (not recognised as WoW Forever)"),
		("locale: %s"):format(tostring(C.Client.Locale() or "unknown")),
		("realm type: %s"):format(C.Client.RealmType() or "unknown (not Hardcore)"),
		("switches on: %s"):format(#on > 0 and concat(on, ", ") or "none"),
	}
end

ns.Report = LibStub("AzerothLib-Report-1.0"):New(ADDON, {
	version = ns.addon:Version(),
	names = knownNames,
	keep = { ns.Compat.Player.NO_REALM },   -- "Forever" is no one's name: "WoW Forever" stays readable
	maxLines = 0,                           -- the log of the report is the "Log" section of Core/Log.lua
	maxBytes = 30000,                       -- a box with hundreds of KB is slow and no issue needs it
	maxErrors = 10,
})

-- "Client" first, then the sections registered before this file; addon:AddDebugSection adds the later ones.
ns.Report:Add("Client", clientLines)
for _, section in ipairs(ns.addon.debugSections) do ns.Report:Add(section.title, section.linesFn) end

---------------------------------------------------------------------------------------------------------------------
-- The game's error handler
---------------------------------------------------------------------------------------------------------------------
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
				if Safe.IsSecret(message) then return end
				local text = tostring(message)
				if text:find(ADDON, 1, true) then ns.Report:Error(text) end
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
-- The copy box
---------------------------------------------------------------------------------------------------------------------
-- Who had the box loses it: it was closed, or it takes another text.
local function release()
	local fn = holder
	holder = nil
	if fn then fn() end
end

-- The place of the text in a box: down to `frame.bottom` above its lower side, from `top`.
local function placeText(frame, top)
	frame.scroll:ClearAllPoints()
	frame.scroll:SetPoint("TOPLEFT", 12, top)
	frame.scroll:SetPoint("BOTTOMRIGHT", -32, frame.bottom)
end

-- A plain window with a title and a scrolling edit box, for the copy box here and the one that asks (Core/AskBox.lua), which
-- leaves `bottom` free for its buttons. Raises when the client lacks a piece. No named frame: the addon creates no global.
function Diag.PlainBox(bottom)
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
	frame.title = title

	local close = UI.CreateFrame("Button", frame, "UIPanelCloseButton")
	if close then
		close:SetPoint("TOPRIGHT", 0, 0)
		close:SetScript("OnClick", function() frame:Hide() end)
	end

	local scroll = assert(UI.CreateFrame("ScrollFrame", frame, "UIPanelScrollFrameTemplate")
		or UI.CreateFrame("ScrollFrame", frame))
	frame.scroll, frame.bottom = scroll, bottom
	placeText(frame, -32)

	local edit = assert(UI.CreateFrame("EditBox", scroll))
	edit:SetMultiLine(true)
	edit:SetAutoFocus(false)
	edit:SetFontObject("ChatFontNormal")
	edit:SetWidth(570)
	pcall(edit.SetMaxLetters, edit, 0)   -- no limit: the content export is longer than a report
	edit:SetScript("OnEscapePressed", function() frame:Hide() end)
	scroll:SetScrollChild(edit)
	frame.edit = edit
	return frame
end

-- The player selects nothing, only presses Ctrl+C. Raises as PlainBox does (Show then uses the chat).
local function buildBox()
	local frame = Diag.PlainBox(12)
	-- the box is for copying: what the player types is undone
	frame.edit:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			self:SetText(frame.report or "")
			self:HighlightText()
		end
	end)
	-- hidden with the whole interface (Alt+Z) the box is still there, and so is its text
	frame:SetScript("OnHide", function(self) if not self:IsShown() then release() end end)
	return frame
end

-- The line between the title and the text of a plain box, nil for none. It is made for the first text that has one.
local NOTE_HEIGHT = 30
function Diag.SetNote(frame, text)
	if not frame.note then
		if not text then return end
		frame.note = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		frame.note:SetPoint("TOPLEFT", 12, -30)
		frame.note:SetSize(576, NOTE_HEIGHT)
		frame.note:SetJustifyH("LEFT")
	end
	frame.note:SetText(text or "")
	placeText(frame, text and -34 - NOTE_HEIGHT or -32)
end

local function openBox(text, title, note, lost)
	box = box or buildBox()
	if holder ~= lost then release() end
	holder = lost
	Diag.SetNote(box, note)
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

-- A text in the copy box, with its title and a line above it, and nothing in the chat when the box cannot be made: then false.
-- `lost` is called once, when the box is closed or takes the text of somebody else; who opens it again with the same function
-- has never lost it. For the export of the character's data (Domain/Backup/Backup.lua).
function Diag.Open(text, title, note, lost)
	local ok, why = pcall(openBox, text, title, note, lost)
	if not ok then ns.Log.Warn("Diagnostics", "copy box failed: %s", ns.Report:Clean(why)) end
	return ok
end

-- /azp debug: the report in the copy box, else in the chat. Returns what ShowText returns.
function Diag.Show()
	return Diag.ShowText(ns.Report:Text())
end

-- Any text in the copy box with its title (the CMD_DEBUG_TITLE one by default), else line by line in the chat, CHAT_LINES
-- at most and then how many were left out: the report, and the content export of development builds (Commands/Export.lua).
-- Returns true when the box took it, else false and the number of lines left out.
function Diag.ShowText(text, title)
	text = tostring(text or "")
	local ok, why = pcall(openBox, text, title)
	if ok then return true end
	if ns.Log then ns.Log.Warn("Diagnostics", "copy box failed: %s", ns.Report:Clean(why)) end
	local lines = 0
	for line in (text:gsub("\n$", "") .. "\n"):gmatch("(.-)\n") do
		lines = lines + 1
		-- A "|" of a report line must not start a chat escape sequence.
		if lines <= Diag.CHAT_LINES then ns.addon:Print((line:gsub("|", "||"))) end
	end
	local leftOut = math.max(lines - Diag.CHAT_LINES, 0)
	if leftOut > 0 then ns.addon:Print(ns.L["CMD_COPY_LEFT_OUT"]:format(leftOut)) end
	return false, leftOut
end

Diag.Install()
