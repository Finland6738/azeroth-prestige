-- Mock client, part 7e: what the blocking conditions of the celebrations read (SPEC-09 §15.3). New in Azeroth
-- Prestige (step M3.8).
--
-- Imitates: GetUnitSpeed, InCinematic, IsInCinematicScene, GetUIPanel, the FrameXML frames the conditions look at
-- (WorldMapFrame, CinematicFrame, MovieFrame, GossipFrame, CharacterFrame, ...; made only when a test shows them) and
-- the events of the loading screen, cinematics, movies and the interaction manager.
-- Dump: the four functions and every event are in api.json; the frames are FrameXML. How Forever answers is not
-- confirmed 🔍 (V15 for the interaction manager).
--
-- Controls (the speed, the panels and the cinematic are kept across Mock.Reload; frames are not):
--   Mock.speed                      what GetUnitSpeed("player") answers (0)
--   Mock.ShowFrame(name, on)        makes (once) and shows or hides the global frame of that name
--   Mock.SetPanel(slot, name)       GetUIPanel(slot) answers the shown frame `name`; nil empties the slot
--   Mock.Cinematic(on)              CINEMATIC_START / STOP, InCinematic follows
--   Mock.Interact(kind, on)         PLAYER_INTERACTION_MANAGER_FRAME_SHOW / HIDE(kind)
--   Mock.LoadingScreen(on)          LOADING_SCREEN_ENABLED / DISABLED
--   Mock.SetDead(on)                UnitIsDeadOrGhost (Mock.flags.dead) with PLAYER_DEAD / PLAYER_ALIVE
--   Mock.Sail(seconds)              moves time on while the map position changes and the speed is 0
local Mock = ...
local W = Mock.world

W.celebrations = W.celebrations or { speed = 0, panels = {}, cinematic = false }
local S = W.celebrations

function GetUnitSpeed(unit)
	if unit ~= "player" then return 0 end
	local speed = Mock.speed or S.speed
	return speed, 7, 7, 4.7
end
function InCinematic() return S.cinematic == true end
function IsInCinematicScene() return false end
function GetUIPanel(slot)
	local name = S.panels[slot]
	return name and _G[name] or nil
end

function Mock.ShowFrame(name, on)
	local frame = _G[name] or CreateFrame("Frame", name)
	frame:SetShown(on ~= false)
	return frame
end

function Mock.SetPanel(slot, name)
	S.panels[slot] = name
	if name then Mock.ShowFrame(name, true) end
end

function Mock.Cinematic(on)
	S.cinematic = on and true or false
	Mock.Fire(on and "CINEMATIC_START" or "CINEMATIC_STOP")
end

function Mock.Interact(kind, on)
	Mock.Fire(on and "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", kind)
end

function Mock.LoadingScreen(on)
	Mock.Fire(on and "LOADING_SCREEN_ENABLED" or "LOADING_SCREEN_DISABLED")
end

function Mock.SetDead(on)
	Mock.flags.dead = on and true or false
	Mock.Fire(on and "PLAYER_DEAD" or "PLAYER_ALIVE")
end

function Mock.Sail(seconds)
	local left = seconds
	while left > 1e-9 do
		local dt = math.min(0.1, left)
		Mock.map.x = (Mock.map.x or 0.1) + 0.0005
		Mock.Advance(dt)
		left = left - dt
	end
end
