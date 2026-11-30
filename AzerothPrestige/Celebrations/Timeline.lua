-- Timeline: the timing of the celebrations. Lua 5.1. Pure functions: no frame, no event. New in Azeroth Prestige.
--
-- M3.7 brings the one thing the settings need, the factor of the "Duration" setting (SPEC-11 Q35, the single point of
-- that answer; ui-style §7.6). The table of the phases of SPEC-09 §15.4.1 comes with the renderers (M3.9).
local _, ns = ...

local Timeline = {}
ns.Timeline, ns.modules = Timeline, ns.modules or {}
ns.modules.Timeline = Timeline

local type = type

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
