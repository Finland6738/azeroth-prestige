-- Init: the addon object, the Forever check and the slash commands (SPEC-01 §9.7.1). Lua 5.1.
-- Adapted from Azeroth Accord (Core/Init.lua), same owner, GPL-3.0 (ADR 0013).
-- Later modules attach themselves to the private namespace `ns`; the addon creates no global of its own.
local ADDON, ns = ...
ns.modules = ns.modules or {}

local addon = LibStub("AceAddon-3.0"):NewAddon(ADDON, "AceConsole-3.0", "AceEvent-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(ADDON)
local Client = LibStub("AzerothLib-Client-1.0")
ns.addon, ns.L = addon, L
ns.modules.Init = addon

local FOREVER_MIN_INTERFACE, FOREVER_MAX_INTERFACE = 16001, 19999

-- True on WoW Forever: the project id constant when the client has it, else the Interface number (ADR 0002).
function addon:IsForever()
	if WOW_PROJECT_ID ~= nil and WOW_PROJECT_CAMELOT ~= nil then
		return WOW_PROJECT_ID == WOW_PROJECT_CAMELOT
	end
	if type(GetBuildInfo) ~= "function" then return false end
	local interface = select(4, GetBuildInfo())
	return type(interface) == "number" and interface >= FOREVER_MIN_INTERFACE and interface <= FOREVER_MAX_INTERFACE
end

-- The version of the TOC. "dev" in a checkout, where the packager has not replaced the keyword.
function addon:Version()
	local get = C_AddOns and C_AddOns.GetAddOnMetadata
	if type(get) ~= "function" then return "dev" end
	local ok, version = pcall(get, ADDON, "Version")
	if not ok or type(version) ~= "string" or version == "" or version:find("@", 1, true) then return "dev" end
	return version
end

-- One chat line with the addon's name in front. It replaces the Print of AceConsole, which adds colour codes (the
-- colours belong to the theme of M3).
function addon:Print(text)
	local line = L["ADDON_TITLE"] .. ": " .. tostring(text)
	if ns.Compat then
		ns.Compat.Chat.Line(line)   -- Core/Compat/ loads after this file; Print runs only once the addon is loaded
	elseif DEFAULT_CHAT_FRAME then
		DEFAULT_CHAT_FRAME:AddMessage(line)
	else
		print(line)
	end
end

-- Subcommands of /azp and /prestige, in the order of registration (the order of the help).
addon.commands = {}

-- Adds the subcommand `name`; fn(args) gets the following words as a list. A second registration of a name replaces
-- the first. opts.dev: only in development builds (Config.DEV, SPEC-11 Q22). opts.switch: a switch of Core/Features.lua,
-- without which there is no such command.
function addon:RegisterCommand(name, fn, helpKey, opts)
	if type(name) ~= "string" or name == "" or type(fn) ~= "function" then return false, "BAD_COMMAND" end
	local command = { name = name:lower(), fn = fn, helpKey = helpKey, dev = (opts and opts.dev) == true,
		switch = opts and opts.switch, open = opts and opts.open, openHelp = opts and opts.openHelp }
	for i, other in ipairs(self.commands) do
		if other.name == command.name then
			self.commands[i] = command
			return true
		end
	end
	self.commands[#self.commands + 1] = command
	return true
end

-- Config.DEV arrives with Core/Config/ (M1.5); without it no build counts as a development one.
local function isDev()
	return ns.Config ~= nil and ns.Config.DEV == true
end

-- A command appears with its switch (ADR 0017), which is read when the command is used and not while the files load.
local function isOn(command) return command.switch == nil or ns.Features.On(command.switch) end
-- A development command that is for everybody too while its switch `open` is on, with the help line `openHelp` for what it does then.
local function isOpen(command) return command.open ~= nil and ns.Features.On(command.open) end

function addon:PrintHelp()
	self:Print(L["HELP_HEADER"])
	local function line(command, helpKey)
		local help = helpKey and L[helpKey]
		self:Print("/azp " .. command.name .. (help and (" - " .. help) or ""))
	end
	for _, command in ipairs(self.commands) do
		if isOpen(command) then line(command, command.openHelp) end
		if isOn(command) and (not command.dev or isDev()) then line(command, command.helpKey) end
	end
end

-- True when the saved data did not load: only /azp debug works then, and no module starts.
local function notLoaded() return ns.Config ~= nil and ns.Config.loadError ~= nil end

function addon:OnSlashCommand(input)
	local words = {}
	for word in tostring(input or ""):gmatch("%S+") do words[#words + 1] = word end
	local name = (table.remove(words, 1) or "help"):lower()
	if name ~= "debug" and notLoaded() then return self:Print(L["WARN_NOT_LOADED"]) end
	for _, command in ipairs(self.commands) do
		if command.name == name and isOn(command) then
			if command.dev and not isDev() and not isOpen(command) then
				return self:Print(L["CMD_DEV_ONLY"]:format(name))
			end
			return command.fn(words)
		end
	end
	-- What the player typed is shown back: a doubled "|" cannot start a chat escape sequence.
	self:Print(L["CMD_UNKNOWN"]:format((name:gsub("|", "||"))))
end

-- /prestige alone opens and closes the window while the switch "ui" is on (ui-style §1); with words, or while the
-- switch is off, it is the same command as /azp.
function addon:OnWindowCommand(input)
	if not tostring(input or ""):find("%S") and ns.Pages and not notLoaded() and ns.Pages.Ask("window") then return end
	return self:OnSlashCommand(input)
end

addon:RegisterCommand("help", function() addon:PrintHelp() end, "HELP_HELP")

-- Sections of the /azp debug report (Core/Diagnostics.lua, M1.10): a module adds a function returning English text
-- lines, never player names. The report is made after some modules have added theirs: the list keeps them until then.
addon.debugSections = {}

function addon:AddDebugSection(title, linesFn)
	if ns.Report then ns.Report:Add(title, linesFn) end
	for _, section in ipairs(self.debugSections) do
		if section.title == title then
			section.linesFn = linesFn
			return
		end
	end
	self.debugSections[#self.debugSections + 1] = { title = title, linesFn = linesFn }
end

-- Modules that start at PLAYER_LOGIN call this at load time; the functions run in that order, which is the TOC order.
function ns.OnEnable(fn)
	ns.onEnable = ns.onEnable or {}
	ns.onEnable[#ns.onEnable + 1] = fn
end

-- The commands come first: when the saved data does not load, /azp debug is what explains the error. Load writes the
-- saved tables only at its end, so an error leaves them as they were; then nothing starts (OnEnable) and nothing is
-- written in this session (SPEC-04 §10.6 point 10).
function addon:OnInitialize()   -- ADDON_LOADED: the SavedVariables are available now
	self:RegisterChatCommand("prestige", "OnWindowCommand")
	self:RegisterChatCommand("azp", "OnSlashCommand")
	if not ns.Config then return end
	local ok, err = pcall(ns.Config.Load, ns.Config)
	if ok then return end
	ns.Config:LoadFailed(err)
	if geterrorhandler then geterrorhandler()(err) end
end

-- Who is playing (ADR 0021): azeroth-lib's Client tells it at once when it is known, and again at each change. It hears
-- the loading screens and the end of a fight by itself, and goes on looking while the client does not say.
-- On a client without a realm (WoW Forever) the key may be the name alone, and the library does not promise to tell a
-- surname that comes later: so after a change and after each loading screen we look once more, LOOK_SOON seconds later.
addon.LOOK_SOON = 1
local LOOK_TAG = "character"

local function look(last)
	local Config, Compat = ns.Config, ns.Compat
	if not (Config and Config.UpdateCharacter and Compat) then return end
	local ok, err = pcall(Config.UpdateCharacter, Config, Compat.Time.Server())
	if not ok and geterrorhandler then geterrorhandler()(err) end
	if not last and ns.Timers and Compat.Player.Identified() and not Compat.Player.Realm() then
		ns.Timers:After(addon.LOOK_SOON, function() look(true) end, LOOK_TAG)
	end
end

local function onClient(what)
	if what == "player" then look() end
end

function addon:OnEnable()   -- PLAYER_LOGIN
	if not self.warnedNotForever and not self:IsForever() then
		self.warnedNotForever = true
		self:Print(L["WARN_NOT_FOREVER"])
	end
	if notLoaded() then
		if not self.warnedNotLoaded then self:Print(L["WARN_NOT_LOADED"]) end
		self.warnedNotLoaded = true
		return
	end
	-- The saved file follows the name: what a deleted character left in it is put aside before anything reads it (D-65, D-66)
	if ns.Config then
		local ok, err = pcall(ns.Config.SetAsideFormer, ns.Config)
		if not ok and geterrorhandler then geterrorhandler()(err) end
	end
	-- The character enters myChars before any module starts (SPEC-01 §9.7, life cycle point 2).
	-- With a realm: without one the client answers only at PLAYER_ENTERING_WORLD, and the saved key serves until then.
	Client.Listen(onClient, true)   -- true: it is told now, before this returns
	self:RegisterEvent("PLAYER_ENTERING_WORLD", function() look() end)
	for _, start in ipairs(ns.onEnable or {}) do
		local ok, err = pcall(start)
		if not ok and geterrorhandler then geterrorhandler()(err) end
	end
	if ns.Bus then ns.Bus:Emit("CORE_READY") end
end
