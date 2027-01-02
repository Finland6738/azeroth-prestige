-- Clock (step S.2, SPEC-01 §9.7): the readings of the time that several files take, each written once, through Compat.
-- Apart from Values, which is pure. Compat is looked up at every call.
local ADDON, ns = ...

local Clock = {}
ns.Clock = Clock
ns.modules = ns.modules or {}
ns.modules.Clock = Clock

local isEpoch = ns.Values.IsEpoch

-- The server's seconds as Compat gives them, unchecked: a fraction or an infinity passes.
function Clock.Server() return ns.Compat.Time.Server() end

-- The server's seconds as a saved date wants them: a whole number >= 0, and 0 when Compat gives anything else or is not
-- there. Boost has a third reading, that keeps a fraction and a negative number.
function Clock.Epoch()
	local t = ns.Compat and ns.Compat.Time.Server()
	return isEpoch(t) and t or 0
end

-- Seconds to measure a wait: the monotonic clock, else the server's.
function Clock.Steady()
	local Time = ns.Compat.Time
	return Time.Monotonic() or Time.Server()
end

-- Milliseconds of the precise clock, for the slices of long work.
function Clock.Precise() return ns.Compat.Time.Precise() end
