-- Mock client, part 7f: what the celebration views use (SPEC-09 §15.4, docs/specs/ui-style.md §7.5). New in Azeroth
-- Prestige (step M3.9).
--
-- Imitates (dump: ../WoW-Addons/docs/api/UI-Widgets-Frames/ and api.json): EnableKeyboard / IsKeyboardEnabled,
-- SetPropagateKeyboardInput / GetPropagateKeyboardInput (refused in combat lockdown, as the client does for an addon:
-- the call raises, which the test library reports as an error), the state of SetDesaturated, SetBlendMode and
-- SetRotation, AnimationGroup:Pause, PlaySoundFile and StopSound.
--
-- Controls:
--   Mock.PressKey(key)   the player presses `key`: OnKeyDown runs on the shown frames that take the keyboard, the
--                        newest first; returns true when the key went on to the game, false when a frame kept it
--   Mock.sounds          { { path, channel }, ... } of every PlaySoundFile; Mock.stoppedSounds the handles stopped
local Mock = ...
local W = Mock.world

local Widget = getmetatable(UIParent).__index

function Widget:EnableKeyboard(v) self._keyboard = v and true or false end
function Widget:IsKeyboardEnabled() return self._keyboard == true end
function Widget:SetPropagateKeyboardInput(v)
	if W.inCombat then error("ADDON_ACTION_BLOCKED: SetPropagateKeyboardInput() in combat", 2) end
	self._propagate = v and true or false
end
function Widget:GetPropagateKeyboardInput() return self._propagate ~= false end
function Widget:SetDesaturated(v) self._desaturated = v and true or false end
function Widget:IsDesaturated() return self._desaturated == true end
function Widget:SetBlendMode(mode) self._blend = mode end
function Widget:GetBlendMode() return self._blend or "BLEND" end
function Widget:SetRotation(r) self._rotation = r end
function Widget:GetRotation() return self._rotation or 0 end

-- The pause of an animation group: it stays "playing" (the client reports IsPlaying true while paused) and resumes
-- with Play.
local probe = UIParent:CreateAnimationGroup()
local group = getmetatable(probe)
UIParent._animGroups[#UIParent._animGroups] = nil
Mock.animGroups[#Mock.animGroups] = nil
function group.Pause(g) g._paused = true end
function group.IsPaused(g) return rawget(g, "_paused") == true end
local play = group.Play
function group.Play(g, ...)
	g._paused = false
	return play(g, ...)
end

function Mock.PressKey(key)
	local frames = Mock.frames
	for i = #frames, 1, -1 do
		local f = frames[i]
		if f._keyboard and f:IsVisible() and (f._scripts.OnKeyDown or f._hooks.OnKeyDown) then
			Mock.RunScript(f, "OnKeyDown", key)
			if f._propagate == false then return false end
		end
	end
	return true
end

Mock.sounds, Mock.stoppedSounds = {}, {}
function PlaySoundFile(path, channel)
	Mock.sounds[#Mock.sounds + 1] = { path, channel }
	return true, #Mock.sounds
end
function StopSound(handle, fade)
	Mock.stoppedSounds[#Mock.stoppedSounds + 1] = { handle, fade }
end
