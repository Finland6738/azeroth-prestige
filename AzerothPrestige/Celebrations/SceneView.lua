-- SceneView: level 3, the first time in a family: a scene of 560 x 440 on a screen dimmed to 0.6, 7.5 s at the
-- default duration, with the whole rite of the new family (hammer, molten metal, crystal, dragonfire), the shock wave
-- and the family ring that closes in, and the eyebrow "New family" (docs/specs/ui-style.md §7.2-§7.3, SPEC-09 §15.4).
-- Lua 5.1. New in Azeroth Prestige. The layers and the sequence are those of Celebrations/Stage.lua, the rites those
-- of Celebrations/Rites.lua.
local _, ns = ...

local SceneView = { form = "L3" }
ns.CelebrationScene, ns.modules = SceneView, ns.modules or {}
ns.modules.CelebrationScene = SceneView

local stage

function SceneView.Get()
	stage = stage or ns.CelebrationStage.Build(SceneView.form)
	return stage
end

function SceneView.Play(d, celebration, ctx)
	return SceneView.Get():Play(d, celebration, ctx)
end

function SceneView.Hide()
	if stage then stage:Hide() end
end

function SceneView.Root()
	return stage and stage.root
end
