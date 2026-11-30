-- Log: leveled log lines in a ring buffer (SPEC-01 §9.7.3). Lua 5.1. New in Azeroth Prestige (SPEC-01 §9.11); in Azeroth
-- Accord the log lives inside other modules.
--
-- Whoever writes a line never puts a player name in it: only ids, rule ids and counts. The text is English and is not
-- translated (ADR 0010 point 7). A line never raises: a bad format string or a secret argument still gives a line.
local ADDON, ns = ...
local Log = {}
ns.Log, ns.modules = Log, ns.modules or {}
ns.modules.Log = Log

local type, pcall, select, tostring = type, pcall, select, tostring
local format, concat = string.format, table.concat

Log.SIZE = 200
Log.LEVELS = { "debug", "info", "warn", "error" }
Log.VERBOSE_LINES = 40
local RANK = { debug = 1, info = 2, warn = 3, error = 4 }
local TAG = { "DEBUG", "INFO", "WARN", "ERROR" }

-- true: the lines also go to the chat; false: never; nil: as Config.DEV (Core/Config.lua, M1.5).
Log.echo = nil

local ring, head, size = {}, 0, 0   -- ring[1..SIZE], head = index of the newest line
local counts = { 0, 0, 0, 0 }

local function isSecret(v)
	local Compat = ns.Compat
	return Compat ~= nil and Compat.IsSecret(v)
end

-- The arguments as safe text: a secret becomes "<secret>", tables and functions their type.
local function safeArgs(...)
	local n, out = select("#", ...), {}
	for i = 1, n do
		local v = (select(i, ...))
		if isSecret(v) then
			out[i] = "<secret>"
		elseif type(v) == "number" or type(v) == "string" or type(v) == "boolean" or v == nil then
			out[i] = v
		else
			out[i] = type(v)
		end
	end
	return n, out
end

local function text(fmt, ...)
	if isSecret(fmt) or type(fmt) ~= "string" then fmt = "<bad format>" end
	local n, args = safeArgs(...)
	if n == 0 then return fmt end
	local ok, line = pcall(format, fmt, unpack(args, 1, n))
	if ok then return line end
	local parts = { fmt }
	for i = 1, n do parts[#parts + 1] = tostring(args[i]) end
	return concat(parts, " ")
end

local function now()
	local Compat = ns.Compat
	local t = Compat and Compat.Time.Monotonic() or nil
	return type(t) == "number" and t or 0
end

local function echoOn()
	if Log.echo ~= nil then return Log.echo == true end
	return ns.Config ~= nil and ns.Config.DEV == true
end

local function write(level, area, fmt, ...)
	if isSecret(area) or type(area) ~= "string" then area = "?" end
	local line = format("%.1f %s %s: %s", now(), TAG[level], area, text(fmt, ...))
	head = head % Log.SIZE + 1
	ring[head] = { level = level, line = line }
	if size < Log.SIZE then size = size + 1 end
	counts[level] = counts[level] + 1
	if echoOn() and ns.Compat then ns.Compat.Chat.Line(line) end
	if level == 4 and ns.Diagnostics and type(ns.Diagnostics.Record) == "function" then
		pcall(ns.Diagnostics.Record, area .. ": " .. text(fmt, ...))
	end
	return line
end

function Log.Debug(area, fmt, ...) return write(1, area, fmt, ...) end
function Log.Info(area, fmt, ...) return write(2, area, fmt, ...) end
function Log.Warn(area, fmt, ...) return write(3, area, fmt, ...) end
function Log.Error(area, fmt, ...) return write(4, area, fmt, ...) end

-- The last `n` lines (all of the buffer when n is nil), oldest first, from level `minLevel` up ("warn" or 1-4).
function Log.Lines(n, minLevel)
	local lowest = RANK[minLevel] or (type(minLevel) == "number" and minLevel) or 1
	local limit = type(n) == "number" and n >= 0 and n or Log.SIZE
	local picked = {}
	for i = 0, size - 1 do
		if #picked >= limit then break end
		local entry = ring[(head - 1 - i) % Log.SIZE + 1]
		if entry.level >= lowest then picked[#picked + 1] = entry.line end
	end
	local out = {}
	for i = #picked, 1, -1 do out[#out + 1] = picked[i] end
	return out
end

-- Lines written since login, per level (the ring keeps only the last Log.SIZE).
function Log.Counts()
	return { debug = counts[1], info = counts[2], warn = counts[3], error = counts[4] }
end

-- Empties the buffer and the counters (tests, /azp debug clear in a later step).
function Log.Clear()
	ring, head, size = {}, 0, 0
	counts = { 0, 0, 0, 0 }
end

function Log:DebugLines()
	local c = Log.Counts()
	local lines = { ("Lines: %d debug, %d info, %d warn, %d error"):format(c.debug, c.info, c.warn, c.error) }
	-- from the level chosen in Settings (M3.7): from "warn" up the last 5 lines, below it more of them
	local level = ns.Config and ns.Config.Setting and ns.Config:Setting("logLevel") or "warn"
	local count = (RANK[level] or RANK.warn) >= RANK.warn and 5 or Log.VERBOSE_LINES
	for _, line in ipairs(Log.Lines(count, level)) do lines[#lines + 1] = "  " .. line end
	return lines
end

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Log", function() return Log:DebugLines() end)
end
