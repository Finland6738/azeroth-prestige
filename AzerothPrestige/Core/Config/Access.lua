-- Config, reading and writing a value (SPEC-01 §9.7.8): the working tables, Get by path, Setting with its default,
-- and Set, which writes only a setting that has a rule. Every call asks Config.db again: its tables can be replaced
-- (Config:SetAsideFormer).
local ADDON, ns = ...
local Config = ns.Config

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, tostring, concat, mathMin = type, tostring, table.concat, math.min
local split, locate, violation, epochNow = ns.Values.PathParts, ns.Values.ParentOf, Config.Violation, ns.Clock.Epoch

-- The working tables (copies when read-only), nil before Load.
function Config:Account() return Config.db.account end
function Config:Char() return Config.db.char end

---------------------------------------------------------------------------------------------------------------------
-- Get / Set by path: "char.settings.featuredCategory"
---------------------------------------------------------------------------------------------------------------------
function Config:Get(path)
	if type(path) ~= "string" then return nil end
	local parts = split(path)
	local node = Config.db[parts[1]]
	for i = 2, #parts do
		if type(node) ~= "table" then return nil end
		node = node[parts[i]]
	end
	return node
end

-- The parts of each short path asked for: a setting is read on surfaces that are built many times a second (M4.8), and
-- reading it must make no table.
local settingParts = {}

-- The value of an account setting by its short path ("cel.duration"): the saved one, else its default.
function Config:Setting(key)
	local parts = settingParts[key]
	if not parts then
		parts = split(tostring(key))
		settingParts[key] = parts
	end
	local node = Config.db.account
	node = node and node.settings
	for i = 1, #parts do
		if type(node) ~= "table" then
			node = nil
			break
		end
		node = node[parts[i]]
	end
	if node == nil then return Config.SETTING_DEFAULTS[key] end
	return node
end

-- Validated write of a setting: only below "account.settings." or "char.settings.", and only a path with a rule in
-- Config.rules (each setting brings its own rule with its milestone). The data fields belong to their
-- modules (Ledger, Boost), which write them directly. Returns true, or false and "BAD_PATH" | "READONLY" | "BAD_VALUE".
function Config:Set(path, value)
	if type(path) ~= "string" then return false, "BAD_PATH" end
	local parts = split(path)
	local scope = parts[1]
	if not Config.db[scope] or #parts < 3 or parts[2] ~= "settings" then return false, "BAD_PATH" end
	local rule = Config.rules[concat(parts, ".")]
	if not rule then return false, "BAD_PATH" end
	if Config.readOnly[scope] then return false, "READONLY" end
	if Safe.IsSecret(value) or violation(rule, value) then return false, "BAD_VALUE" end
	-- the tables above a nested setting ("cel.wait.map") are made when it is first chosen
	if value ~= nil then
		local node = Config.db[scope]
		for i = 2, #parts - 1 do
			if node[parts[i]] == nil then node[parts[i]] = {} end
			node = node[parts[i]]
			if type(node) ~= "table" then break end
		end
	end
	local parent, leaf = locate(Config.db[scope], parts, 2)
	if not parent then
		if value == nil then return true end   -- nothing was chosen there: already the default
		return false, "BAD_PATH"
	end
	if rule.type == "timestamp" and value then value = mathMin(value, epochNow()) end
	parent[leaf] = value
	if ns.Bus then ns.Bus:Emit("CONFIG_CHANGED", concat(parts, ".")) end
	return true
end
