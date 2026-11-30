-- Player: what shows the celebrations of the queue (Queue.SetPlayer, SPEC-01 §9.18), the skip with ESC, the sounds,
-- and the preview "/azp celebrate test <level>" (SPEC-09 §15.4, docs/specs/ui-style.md §7.5). Lua 5.1. New in Azeroth
-- Prestige.
--
-- A celebration of the queue picks its form (Timeline.Form) and its view: ToastView (L1), PanelView (L2), SceneView
-- (L3), CinematicView (L4, Legend), DemotionView. One director (Fx.Director) runs the scene; Suspend pauses it and hides
-- it, Resume shows it again where it stopped, Stop ends it without a word to the queue.
--
-- Skip (ui-style §7.5): a frame of its own receives the keyboard while a scene that can be skipped plays, out of combat
-- only. Its OnKeyDown lets every key through to the game (SetPropagateKeyboardInput(true)) except ESC once 2 real
-- seconds have passed: then it keeps ESC and the scene fades out in 0.3 s. SetPropagateKeyboardInput cannot be called
-- in combat: the frame hides at PLAYER_REGEN_DISABLED (hiding an addon's own frame is allowed) and is never shown nor
-- touched again until the fight is over; the queue suspends the scene meanwhile (Celebrations/Conditions.lua).
--
-- With the switch "celebrations" off nothing here runs: no frame, no event, no command (ADR 0017).
local _, ns = ...

local Player = {}
ns.CelebrationPlayer, ns.modules = Player, ns.modules or {}
ns.modules.CelebrationPlayer = Player

local type, tostring, ipairs, pairs, rawget = type, tostring, ipairs, pairs, rawget
local Fx, Timeline, Sounds = ns.CelebrationFx, ns.Timeline, ns.CelebrationSounds
local L, addon = ns.L, ns.addon

-- The levels of the preview, the words of "/azp celebrate test <level>" (the same list as UI/Settings.PREVIEWS), and
-- the promotion each one shows: Delver, from the approved prototype (Gold III -> II, Silver I -> Gold IV, Steel I ->
-- Silver IV, the top of the ladder -> Challenger, Celestial -> Legend, Aspect lost for Ascendant).
Player.PREVIEWS = { "division", "material", "family", "apex", "legend", "demotion" }
Player.EXAMPLES = {
	division = { level = "division", item = { cat = "DEL", from = 38, to = 39 } },
	material = { level = "material", item = { cat = "DEL", from = 36, to = 37 } },
	family = { level = "family", item = { cat = "DEL", from = 32, to = 33 } },
	apex = { level = "apex", item = { cat = "DEL", apex = "CHALLENGER" } },
	legend = { level = "apex", item = { cat = "DEL", apex = "LEGEND" } },
	demotion = { level = "demotion", item = { cat = "DEL", lost = "ASPECT", apex = "ASCENDANT" } },
}

local function views()
	return { L1 = ns.CelebrationToast, L2 = ns.CelebrationPanel, L3 = ns.CelebrationScene,
		L4 = ns.CelebrationCinematic, LEGEND = ns.CelebrationCinematic, DEMOTION = ns.CelebrationDemotion }
end

local director, keys, current

local function on() return ns.Features.On("celebrations") == true end
-- In combat: the event flag of Restrictions (set at PLAYER_REGEN_DISABLED) or the client's lockdown.
local function inCombat() return ns.Restrictions.InCombat() == true or ns.Compat.UI.InLockdown() end

function Player.Director()
	director = director or Fx.Director()
	return director
end

-- The points shown with a promotion: those of the category now (the Global's for "GP").
local function ledgerPoints(item)
	local Ledger = ns.Ledger
	if not Ledger then return 0 end
	if item.cat == "GP" then return (Ledger:GP()) or 0 end
	return (Ledger:Points() or {})[item.cat] or 0
end

-- The points of a preview: the threshold of the rank reached (the demotion: the threshold of the rank held now).
local function previewPoints(item)
	local _, rank = ns.CelebrationStage.Ranks(item)
	if type(rank) == "number" then return ns.Ladder.Threshold(rank) or 0 end
	for _, apex in ipairs(ns.Ladder.APEX) do
		if apex.id == rank then return apex.threshold end
	end
	return 0
end

-- When the jingle starts: the new pip (L1), the flash (L2, L3), the rite of an apex, the start of a demotion.
local function soundAt(tl)
	local P = tl.phases
	if tl.form == "L1" then return P.pip[1] end
	if tl.form == "DEMOTION" then return P.fade[1] end
	if tl.form == "L4" or tl.form == "LEGEND" then return P.rite[1] end
	return P.flash[1]
end

---------------------------------------------------------------------------------------------------------------------
-- The keyboard (skip)
---------------------------------------------------------------------------------------------------------------------
-- True when ESC would skip now: a scene that can be skipped, 2 real seconds in, not fading out already, out of combat.
function Player.CanSkip()
	return current ~= nil and current.skippable and not current.skipping and not current.suspended
		and director.t >= Timeline.SKIP_AFTER and not inCombat()
end

-- The key handler: every key goes on to the game, ESC is kept only when it skips (never in combat: there the
-- propagation cannot be changed, and the frame is hidden anyway).
function Player.OnKeyDown(frame, key)
	if inCombat() then return end
	local skip = key == "ESCAPE" and Player.CanSkip()
	frame:SetPropagateKeyboardInput(not skip)
	if skip then Player.Skip() end
end

local function keyFrame()
	if keys then return keys end
	keys = CreateFrame("Frame", nil, UIParent)
	keys:SetFrameStrata("FULLSCREEN_DIALOG")
	keys:SetSize(1, 1)
	keys:SetPoint("CENTER")
	keys:Hide()
	keys:EnableKeyboard(true)
	keys:SetScript("OnKeyDown", Player.OnKeyDown)
	keys:RegisterEvent("PLAYER_REGEN_DISABLED")
	keys:RegisterEvent("PLAYER_REGEN_ENABLED")
	keys:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			keys:Hide()
			if current and current.preview then Player.Halt() end   -- a preview never plays in combat
		else
			Player.ArmKeys()
		end
	end)
	return keys
end
Player.KeyFrame = keyFrame

-- Shows the key frame while a scene that can be skipped plays (out of combat only).
function Player.ArmKeys()
	if not current or not current.skippable or current.skipping or current.suspended or inCombat() then return false end
	local f = keyFrame()
	f:SetPropagateKeyboardInput(true)
	f:Show()
	return true
end

function Player.DisarmKeys()
	if keys then keys:Hide() end
end

---------------------------------------------------------------------------------------------------------------------
-- Playing
---------------------------------------------------------------------------------------------------------------------
local function root(c)
	if not c then return nil end
	return c.view.Root(c.form)
end

-- Ends the scene that plays: hidden at once, done(how) told once (nothing for a preview or a Stop).
function Player.Finish(how)
	local c = current
	if not c then return end
	current = nil
	Player.DisarmKeys()
	director:Stop()
	c.view.Hide()
	if how ~= "done" then Sounds.Stop() end
	if c.done and how ~= "stop" then c.done(how) end
end

-- Stops what plays without telling the queue (a new scene, a preview cut short, Queue.SetPlayer(nil)).
function Player.Halt()
	Player.Finish("stop")
end

-- Plays a celebration: { level, main, items, ... } as the queue gives it. done(how) at the end ("done" | "skip").
-- Raises when the celebration cannot be shown (the queue then drops it, so it never blocks the others).
function Player.Play(celebration, done, preview)
	if current then Player.Halt() end
	local form = Timeline.Form(celebration)
	local view = form and views()[form]
	if not view then error("no view for the celebration level " .. tostring(celebration and celebration.level), 0) end
	local tl = Timeline.Get(form, Timeline.Scale())
	local d = Player.Director()
	d:Reset()
	local skippable = form ~= "L1" and ns.Config:Setting("cel.skip") == true
	local ctx = { tl = tl, reduce = Fx.Reduced(), hc = ns.Theme.HighContrast() == true, skip = skippable,
		points = preview and previewPoints or ledgerPoints }
	local ok, info, why = pcall(view.Play, d, celebration, ctx)
	if not ok or not info then
		d:Stop()
		view.Hide()
		error("the celebration cannot be shown: " .. tostring(ok and why or info), 0)
	end
	current = { celebration = celebration, done = done, form = form, view = view, tl = tl, preview = preview,
		skippable = skippable, info = info }
	local cue = Sounds.Cue(form, info.family, info.apex and info.rank or nil)
	d:At(soundAt(tl), function() Sounds.Play(cue) end)
	d:At(tl.duration, function() Player.Finish("done") end)
	d:Start()
	Player.ArmKeys()
	ns.Log.Debug("Celebrations", "playing %s (%s)%s", form, tostring(celebration.level), preview and " preview" or "")
	return true
end

-- ESC after 2 s: the scene fades out in 0.3 s and the queue hears "skip" (the promotion is already saved).
function Player.Skip()
	if not Player.CanSkip() then return false end
	local c = current
	c.skipping = true
	Player.DisarmKeys()
	Sounds.Stop()
	director:Clear()
	local r = root(c)
	if r then Fx.Alpha(director, r, r:GetAlpha(), 0, Timeline.SKIP_FADE, "IN") end
	director:At(director.t + Timeline.SKIP_FADE, function() Player.Finish("skip") end)
	return true
end

-- The player of the queue (SPEC-01 §9.18).
function Player:Start(celebration, done)
	return Player.Play(celebration, done, false)
end

function Player:Suspend()
	if not current or current.suspended then return end
	current.suspended = true
	Player.DisarmKeys()
	Sounds.Stop()
	director:Pause()
	local r = root(current)
	if r then r:Hide() end
end

function Player:Resume(position)
	if not current or not current.suspended then return end
	current.suspended = false
	local r = root(current)
	if r then r:Show() end
	director:Resume(position)
	Player.ArmKeys()
end

function Player:Stop()
	Player.Halt()
end

-- The celebration on screen: { form, level, preview, skippable, t } or nil (tests, /azp debug).
function Player.Current()
	if not current then return nil end
	return { form = current.form, level = current.celebration.level, preview = current.preview == true,
		skippable = current.skippable, suspended = current.suspended == true, t = director.t,
		duration = current.tl.duration }
end

---------------------------------------------------------------------------------------------------------------------
-- The preview: /azp celebrate test <level>
---------------------------------------------------------------------------------------------------------------------
-- A celebration of the queue's shape for a level of the preview.
function Player.Example(level)
	local ex = Player.EXAMPLES[level]
	if not ex then return nil end
	local item = {}
	for k, v in pairs(ex.item) do item[k] = v end
	item.at, item.n = 0, 1
	item.level = ex.level
	return { id = 0, level = ex.level, intensity = ns.CelebrationQueue.LEVELS[ex.level], items = { item }, main = item }
end

-- Plays the preview of a level outside the queue. Returns true, or false and "COMBAT" | "BUSY" | "USAGE" | "FAILED".
function Player.Preview(level)
	if not on() then return false, "OFF" end
	local celebration = Player.Example(level)
	if not celebration then return false, "USAGE" end
	if inCombat() then return false, "COMBAT" end
	if current and not current.preview then return false, "BUSY" end
	local ok, err = pcall(Player.Play, celebration, nil, true)
	if not ok then
		ns.Log.Error("Celebrations", "preview %s failed: %s", level, tostring(err):sub(1, 160))
		return false, "FAILED"
	end
	return true
end

local function command(words)
	local sub, level = words[1] and words[1]:lower(), words[2] and words[2]:lower()
	if sub ~= "test" or not Player.EXAMPLES[level or ""] then return addon:Print(L["CMD_CELEBRATE_USAGE"]) end
	local ok, why = Player.Preview(level)
	if not ok then addon:Print(rawget(L, "CMD_CELEBRATE_" .. why) or L["CMD_CELEBRATE_FAILED"]) end
end

function Player:DebugLines()
	local c = Player.Current()
	if not c then return { "Player: nothing on screen" } end
	return { ("Player: %s (%s)%s, %.1f of %.1f s%s"):format(c.form, tostring(c.level), c.preview and " preview" or "",
		c.t, c.duration, c.suspended and ", suspended" or "") }
end

-- At PLAYER_LOGIN, with the switch on: the command exists and the queue gets its player.
function Player.Enable()
	if not on() or Player.started then return false end
	Player.started = true
	addon:RegisterCommand("celebrate", command, "HELP_CELEBRATE")
	ns.CelebrationQueue.SetPlayer(Player)
	if addon.AddDebugSection then
		addon:AddDebugSection("Celebration player", function() return Player:DebugLines() end)
	end
	return true
end

ns.OnEnable(function() Player.Enable() end)
