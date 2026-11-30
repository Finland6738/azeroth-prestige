-- Timeline: the timing of the celebrations. Lua 5.1. Pure functions: no frame, no event. New in Azeroth Prestige.
--
-- M3.7 brought the factor of the "Duration" setting (SPEC-11 Q35, the single point of that answer; ui-style §7.6); M3.9
-- the table of the phases of SPEC-09 §15.4.1, the same as the constant TL of the approved prototype
-- (docs/prototypes/celebrations.html): if one changes, so does the other.
local _, ns = ...

local Timeline = {}
ns.Timeline, ns.modules = Timeline, ns.modules or {}
ns.modules.Timeline = Timeline

local type, ipairs = type, ipairs

Timeline.BASE_DURATION = 7.5     -- seconds: the duration the times of §15.4.1 are written for

-- f = duration / 7.5, which multiplies every time of levels 2-4 and of the demotion (the division toast of 2 s and the
-- skip at 2 s never scale). Without a duration, the saved setting (account.settings.cel.duration). A value that is not
-- a number or lies outside 3-15 gives the factor 1.
function Timeline.Scale(duration)
	local Config = ns.Config
	if duration == nil then duration = Config:Setting("cel.duration") end
	if type(duration) ~= "number" or duration ~= duration or duration < Config.DURATION_MIN
		or duration > Config.DURATION_MAX then
		return 1
	end
	return duration / Timeline.BASE_DURATION
end

-- The real seconds after which ESC may skip a scene, never scaled (SPEC-09 §15.4.1), and the fade of a skip.
Timeline.SKIP_AFTER = 2
Timeline.SKIP_FADE = 0.3

-- The six forms, in seconds at the default duration: { phase, start, end }. L1 is fixed (2 s whatever the duration).
-- The demotion has the form of level 3 (6 s).
Timeline.FORMS = {
	L1 = { duration = 2.0, fixed = true, phases = { { "in", 0, 0.25 }, { "pip", 0.25, 0.55 }, { "sheen", 0.4, 0.9 },
		{ "hold", 0.9, 1.6 }, { "out", 1.6, 2.0 } } },
	L2 = { duration = 4.5, phases = { { "in", 0, 0.3 }, { "charge", 0.3, 1.0 }, { "rite", 1.0, 2.4 },
		{ "flash", 2.4, 2.65 }, { "reveal", 2.5, 3.0 }, { "ribbon", 2.9, 3.3 }, { "text", 3.3, 3.6 },
		{ "hold", 3.6, 4.0 }, { "out", 4.0, 4.5 } } },
	L3 = { duration = 7.5, phases = { { "in", 0, 0.6 }, { "charge", 0.6, 1.6 }, { "rite", 1.6, 4.4 },
		{ "flash", 4.4, 4.7 }, { "reveal", 4.6, 5.3 }, { "ribbon", 5.2, 5.8 }, { "text", 5.6, 6.2 },
		{ "hold", 6.2, 6.9 }, { "out", 6.9, 7.5 } } },
	L4 = { duration = 12.0, phases = { { "in", 0, 1.0 }, { "charge", 1.0, 2.5 }, { "rite", 2.5, 6.5 },
		{ "flash", 6.5, 6.9 }, { "reveal", 6.9, 8.0 }, { "ribbon", 8.0, 8.8 }, { "phrase", 8.8, 9.6 },
		{ "hall", 9.6, 10.4 }, { "hold", 10.4, 11.2 }, { "out", 11.2, 12.0 } } },
	LEGEND = { duration = 15.0, phases = { { "in", 0, 1.0 }, { "charge", 1.0, 2.5 }, { "rite", 2.5, 9.5 },
		{ "flash", 9.5, 9.9 }, { "reveal", 9.9, 11.0 }, { "ribbon", 11.0, 11.8 }, { "phrase", 11.8, 12.6 },
		{ "hall", 12.6, 13.4 }, { "hold", 13.4, 14.2 }, { "out", 14.2, 15.0 } } },
	DEMOTION = { duration = 6.0, phases = { { "in", 0, 0.5 }, { "fade", 0.5, 2.0 }, { "crack", 2.0, 3.2 },
		{ "reform", 3.2, 4.2 }, { "text", 4.2, 5.4 }, { "out", 5.4, 6.0 } } },
}
-- The most particles a form shows at once (SPEC-09 §15.4.1); none with "Reduce effects".
Timeline.PARTICLES = { L1 = 0, L2 = 24, L3 = 48, L4 = 96, LEGEND = 96, DEMOTION = 30 }

-- The form of a celebration of the queue ({ level, main }): division and summary -> L1, material -> L2, family -> L3,
-- apex -> L4 (LEGEND for Legend), demotion -> DEMOTION. nil for anything else.
local FORM_OF = { division = "L1", summary = "L1", material = "L2", family = "L3", apex = "L4", demotion = "DEMOTION" }
function Timeline.Form(celebration)
	if type(celebration) ~= "table" then return nil end
	local form = FORM_OF[celebration.level]
	if form == "L4" and type(celebration.main) == "table" and celebration.main.apex == "LEGEND" then
		form = "LEGEND"
	end
	return form
end

-- The timeline of a form at a duration factor (Timeline.Scale; L1 never scales): { form, duration, factor,
-- phases = { [name] = { start, finish } }, list = { { name, start, finish }, ... } in the order of the table }.
function Timeline.Get(form, factor)
	local def = Timeline.FORMS[form]
	if not def then return nil end
	if def.fixed or type(factor) ~= "number" or factor ~= factor or factor <= 0 then factor = 1 end
	local out = { form = form, duration = def.duration * factor, factor = factor, phases = {}, list = {} }
	for i, p in ipairs(def.phases) do
		local entry = { p[1], p[2] * factor, p[3] * factor }
		out.list[i] = entry
		out.phases[p[1]] = { entry[2], entry[3] }
	end
	return out
end
