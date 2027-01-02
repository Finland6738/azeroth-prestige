-- Compat, the sounds (SPEC-01 §9.7.5). A part of the door to the game: see Common.lua.
local _, ns = ...
local Compat = ns.Compat
local tools = Compat.tools
local api, call = tools.api, tools.call

api(130, {
	{ id = "Sound.Play", path = "PlaySoundFile", note = "the jingles of the celebrations (M3.9) 🔍" },
	{ id = "Sound.Stop", path = "StopSound", note = "a skipped or suspended celebration (M3.9) 🔍" },
})

---------------------------------------------------------------------------------------------------------------------
-- Sounds (the celebrations, M3.9 🔍)
---------------------------------------------------------------------------------------------------------------------
Compat.Sound = {}

-- Plays a sound file of the addon on a channel ("Master", "SFX", "Dialog"): true and the handle when the client
-- plays it, false otherwise (never raises).
function Compat.Sound.Play(path, channel)
	local values = call("PlaySoundFile", path, channel)
	if not values or values[1] ~= true then return false end
	return true, values[2]
end

-- Stops a sound of Compat.Sound.Play, fading it out in `fadeMs` milliseconds; false when the client cannot.
function Compat.Sound.Stop(handle, fadeMs)
	if handle == nil then return false end
	return call("StopSound", handle, fadeMs) ~= nil
end
