-- Sounds: the jingles of the celebrations, in two sets, on the audio channel the player chose (SPEC-09 §15.4 "Suoni",
-- SPEC-11 Q5: Discreet by default, channel SFX). Lua 5.1. New in Azeroth Prestige.
--
-- One jingle per level and family (up to 2 s), one per apex rank (up to 6 s) and the demotion, for each set:
--   Media/Sounds/<set>/division.ogg, material_<family>.ogg, family_<family>.ogg, apex_<rank>.ogg, demotion.ogg
-- (lower-case ids of Data/Ladder.lua). The sounds are original, made with an AI tool and then cut by hand (D-49); until
-- they exist Sounds.FILES is empty and nothing plays: a celebration is never held up by a missing sound. The volume of
-- a single sound cannot be set by an addon, so the choices are the set and the channel (account.settings.sound.*).
local _, ns = ...

local Sounds = {}
ns.CelebrationSounds, ns.modules = Sounds, ns.modules or {}
ns.modules.CelebrationSounds = Sounds

local type = type

Sounds.ROOT = "Interface\\AddOns\\AzerothPrestige\\Media\\Sounds\\"
Sounds.EXT = ".ogg"
Sounds.SETS = { "discreet", "epic" }          -- Config.SOUND_SETS
Sounds.FADE_MS = 300                          -- a skipped or suspended celebration fades its sound out
-- The files that ship, "<set>/<cue>" -> true. Empty until the final sounds arrive (docs/third-party.md "Sounds").
Sounds.FILES = {}

local handle

local function setting(key) return ns.Config:Setting(key) end

-- The cue of a celebration form (Timeline.Form) and its family: "division", "material_noble", "family_crystal",
-- "apex_keeper", "demotion". The apex fanfare off (sound.apex) gives the short jingle of the family Eternal Ascension.
function Sounds.Cue(form, family, apexId)
	if form == "L1" then return "division" end
	if form == "DEMOTION" then return "demotion" end
	family = type(family) == "string" and family:lower() or "forge"
	if form == "L2" then return "material_" .. family end
	if form == "L3" then return "family_" .. family end
	if form == "L4" or form == "LEGEND" then
		if setting("sound.apex") ~= true then return "family_ascension" end
		return "apex_" .. (type(apexId) == "string" and apexId:lower() or "challenger")
	end
	return nil
end

-- The file of a cue in the chosen set (or `set`).
function Sounds.Path(cue, set)
	set = set or setting("sound.set")
	return Sounds.ROOT .. set .. "\\" .. cue .. Sounds.EXT, set .. "/" .. cue
end

-- Plays a cue: true, or false and why ("OFF" sounds off, "NO_FILE" not shipped yet, "FAILED" the game refused).
function Sounds.Play(cue)
	if type(cue) ~= "string" then return false, "NO_CUE" end
	if setting("sound.on") ~= true then return false, "OFF" end
	local path, key = Sounds.Path(cue)
	if not Sounds.FILES[key] then return false, "NO_FILE" end
	Sounds.Stop()
	local ok, h = ns.Compat.Sound.Play(path, setting("sound.channel"))
	if not ok then
		ns.Log.Debug("Celebrations", "sound %s not played", key)
		return false, "FAILED"
	end
	handle = h
	return true
end

-- Stops the sound that plays (skip, suspension), with a short fade.
function Sounds.Stop()
	if handle ~= nil then ns.Compat.Sound.Stop(handle, Sounds.FADE_MS) end
	handle = nil
end
