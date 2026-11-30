-- CinematicView: level 4, every apex rank and Legend: a full-screen cinematic in the FULLSCREEN_DIALOG strata over a
-- screen dimmed to 0.75 with a vignette, 12 s (Legend 15 s) at the default duration: cosmic light, turning rays and
-- stars, the wings and the crown that open, the name of the apex, its phrase (CEL_APEX_<ID>) and the Hall of Prestige;
-- Legend adds the iridescent aura (docs/specs/ui-style.md §7.2, SPEC-09 §15.4). It takes the mouse (a click does
-- nothing). Lua 5.1. New in Azeroth Prestige. The layers and the sequence are those of Celebrations/Stage.lua.
local _, ns = ...

local CinematicView = { forms = { "L4", "LEGEND" } }
ns.CelebrationCinematic, ns.modules = CinematicView, ns.modules or {}
ns.modules.CelebrationCinematic = CinematicView

local pairs = pairs
local stages = {}

-- The stage of "L4" or "LEGEND" (Legend has a larger emblem and its aura).
function CinematicView.Get(form)
	form = form == "LEGEND" and "LEGEND" or "L4"
	stages[form] = stages[form] or ns.CelebrationStage.Build(form)
	return stages[form]
end

function CinematicView.Play(d, celebration, ctx)
	return CinematicView.Get(ctx.tl.form):Play(d, celebration, ctx)
end

function CinematicView.Hide()
	for _, stage in pairs(stages) do stage:Hide() end
end

function CinematicView.Root(form)
	local stage = stages[form == "LEGEND" and "LEGEND" or "L4"]
	return stage and stage.root
end
