-- PanelView: level 2, a new material in the same family: a panel of 420 x 260 above the centre of the screen, clear of
-- the combat frames, 4.5 s at the default duration, over the game without stopping it (docs/specs/ui-style.md §7.2,
-- SPEC-09 §15.4.1). One beat of the family rite. Lua 5.1. New in Azeroth Prestige. The layers and the sequence are
-- those of Celebrations/Stage.lua.
local _, ns = ...

local PanelView = { form = "L2" }
ns.CelebrationPanel, ns.modules = PanelView, ns.modules or {}
ns.modules.CelebrationPanel = PanelView

local stage

function PanelView.Get()
	stage = stage or ns.CelebrationStage.Build(PanelView.form)
	return stage
end

function PanelView.Play(d, celebration, ctx)
	return PanelView.Get():Play(d, celebration, ctx)
end

function PanelView.Hide()
	if stage then stage:Hide() end
end

function PanelView.Root()
	return stage and stage.root
end
