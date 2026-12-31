-- The celebration views of M3.9 (SPEC-09 §15.4 and §15.4.1, docs/specs/ui-style.md §7-§8, SPEC-11 Q5 and Q35): the
-- timeline of the approved prototype, the four levels and the demotion, the rite of every family, the skip with ESC
-- that lets every other key through and never runs in combat, "Reduce effects", the sounds, the preview command and
-- the player of the queue. Nothing here is drawn: the tests look at the frames, textures and animations the views ask
-- the (mock) client for.

-- The director of a scene looks at its clock every 0.02 s (Fx.TICK): the frames of the mock client are that short here,
-- or a repetition would run only 10 times a second.
local function on()
	before_boot(function(M) M.features, M.frameStep = { celebrations = true }, 0.02 end)
end

local function P() return NS.CelebrationPlayer end
local function TL() return NS.Timeline end
local function Fx() return NS.CelebrationFx end
local function setting(key, value) truthy(NS.Config:Set("account.settings." .. key, value)) end

-- The loading screen of the login gone and the settle of the queue over.
local function ready()
	Mock.LoadingScreen(false)
	Mock.Advance(2)
end

local function preview(level)
	local ok, why = P().Preview(level)
	truthy(ok, why)
	return P().Current()
end

local function stageOf(form)
	if form == "L2" then return NS.CelebrationPanel.Get() end
	if form == "L3" then return NS.CelebrationScene.Get() end
	if form == "DEMOTION" then return NS.CelebrationDemotion.Get() end
	return NS.CelebrationCinematic.Get(form)
end

-- Runs the clock to `t` seconds of the scene on screen.
local function at(t)
	local now = P().Current().t
	if t > now then Mock.Advance(t - now) end
end

local function phase(form, name, k)
	local p = TL().Get(form, TL().Scale()).phases[name]
	return p[1] + (p[2] - p[1]) * (k or 0.5)
end

local function promote(cat, from, to) NS.Bus:Emit("PROMOTION", cat, from, to, GetServerTime()) end

local function output() return table.concat(Mock.output, " | ") end

local function groupsOf(region)
	local out = {}
	for _, g in ipairs(region._animGroups or {}) do
		if g:IsPlaying() then out[#out + 1] = g end
	end
	return out
end

describe("with the switch off", function()
	before_boot(function(M) M.features = { celebrations = false } end)

	it("has no command, no frame and no player", function()
		eq(NS.Features.celebrations, false)
		for _, command in ipairs(NS.addon.commands) do ne(command.name, "celebrate") end
		local before = #Mock.frames
		Mock.Slash("/azp celebrate test apex")
		eq(#Mock.frames, before)
		eq(P().Current(), nil)
		local ok, why = P().Preview("apex")
		eq(ok, false)
		eq(why, "OFF")
		contains(output(), "Unknown command")
	end)
end)

describe("the timeline (SPEC-09 §15.4.1)", function()
	it("has the lengths of D-49 and phases inside them", function()
		local lengths = { L1 = 2, L2 = 4.5, L3 = 7.5, L4 = 12, LEGEND = 15, DEMOTION = 6 }
		for form, length in pairs(lengths) do
			local def = TL().FORMS[form]
			eq(def.duration, length, form)
			for _, p in ipairs(def.phases) do
				truthy(p[2] >= 0 and p[3] > p[2] and p[3] <= length + 1e-9, form .. " " .. p[1])
			end
			eq(def.phases[#def.phases][1], "out", form)
			eq(def.phases[#def.phases][3], length, form)
		end
		eq(TL().SKIP_AFTER, 2)
		eq(TL().PARTICLES.L4, 96)
		eq(TL().PARTICLES.DEMOTION, 30)
	end)

	it("matches the constant TL of the approved prototype", function()
		local html = T.doc("prototypes/celebrations.html")
		local names = { L1 = "L1", L2 = "L2", L3 = "L3", L4 = "L4", LEGEND = "LEG", DEMOTION = "DEM" }
		for form, key in pairs(names) do
			local block = html:match("%s" .. key .. ":%s*{ dur:([^}]+})")
			notNil(block, key)
			eq(tonumber(block:match("^([%d.]+)")), TL().FORMS[form].duration, key)
			local phases = {}
			for name, a, b in block:gmatch('%["(%w+)",([%d.]+),([%d.]+)%]') do
				phases[#phases + 1] = { name, tonumber(a), tonumber(b) }
			end
			deepEq(phases, TL().FORMS[form].phases, key)
		end
	end)

	it("scales every level but the division toast (Q35)", function()
		local l2 = TL().Get("L2", 2)
		eq(l2.duration, 9)
		eq(l2.phases.flash[1], 4.8)
		eq(TL().Get("L1", 2).duration, 2)
		near(TL().Get("DEMOTION", 0.4).duration, 2.4)
		eq(TL().Get("L3", -1).duration, 7.5)
		eq(TL().Get("nope"), nil)
	end)

	it("gives each celebration its form", function()
		eq(TL().Form({ level = "division" }), "L1")
		eq(TL().Form({ level = "summary" }), "L1")
		eq(TL().Form({ level = "material" }), "L2")
		eq(TL().Form({ level = "family" }), "L3")
		eq(TL().Form({ level = "apex", main = { apex = "KEEPER" } }), "L4")
		eq(TL().Form({ level = "apex", main = { apex = "LEGEND" } }), "LEGEND")
		eq(TL().Form({ level = "demotion" }), "DEMOTION")
		eq(TL().Form({ level = "other" }), nil)
		eq(TL().Form(nil), nil)
	end)
end)

describe("the effect textures (ui-style §7.1, §7.3)", function()
	on()

	it("are every file of Media/Effects, in their sizes", function()
		local n = 0
		for name, def in pairs(Fx().TEXTURES) do
			local data = T.media(Fx().Path(name))
			notNil(data, name)
			local function number(i)
				local a, b, c, d = data:byte(i, i + 3)
				return ((a * 256 + b) * 256 + c) * 256 + d
			end
			eq(number(17), def[1], name)
			eq(number(21), def[2], name)
			n = n + 1
		end
		eq(n, 18)
	end)
end)

describe("each level", function()
	on()

	it("division: a toast at the top that lets the mouse and the keys through, 2 s", function()
		ready()
		local c = preview("division")
		eq(c.form, "L1")
		falsy(c.skippable)
		local t = NS.CelebrationToast.Get()
		truthy(t.frame:IsShown())
		eq(t.frame:GetFrameStrata(), "HIGH")
		falsy(t.frame:IsMouseEnabled())
		contains(t.badge:GetTexture(), "rank_gold_ii")
		eq(t.title:GetText(), "Gold II")
		contains(t.eyebrow:GetText(), "DELVER")
		eq(t.points:GetText(), NS.CelebrationFx.Points(NS.Ladder.Threshold(39)) .. " PP")
		falsy(P().KeyFrame():IsShown(), "no skip on a toast")
		at(phase("L1", "pip"))
		truthy(t.pip:IsShown(), "the new pip pops")
		Mock.Advance(2)
		eq(P().Current(), nil)
		falsy(t.frame:IsShown())
	end)

	local cases = {
		{ "material", "L2", "DIALOG", false, "frame_gold" },
		{ "family", "L3", "DIALOG", false, "frame_silver" },
		{ "apex", "L4", "FULLSCREEN_DIALOG", true, "frame_challenger" },
		{ "legend", "LEGEND", "FULLSCREEN_DIALOG", true, "frame_legend" },
	}
	for _, case in ipairs(cases) do
		local level, form, strata, mouse, frame = unpack(case)
		it(level .. ": builds its layers and plays to the end", function()
			ready()
			local c = preview(level)
			eq(c.form, form)
			truthy(c.skippable)
			local s = stageOf(form)
			truthy(s.root:IsShown())
			eq(s.root:GetFrameStrata(), strata)
			eq(s.root:IsMouseEnabled(), mouse)
			eq(s.size, NS.CelebrationStage.FORMS[form].emblem)
			-- the emblem: ring, frame, symbol (and the numeral below the apex)
			local layers = s.new:Layers()
			eq(#layers, (form == "L4" or form == "LEGEND") and 3 or 4)
			contains(layers[1]:GetTexture(), "ring_")
			contains(layers[2]:GetTexture(), frame)
			contains(layers[3]:GetTexture(), "symbol_del")
			truthy(s.old.frame:IsShown(), "the old emblem charges first")
			falsy(s.new.frame:IsShown())
			at(phase(form, "reveal", 0.9))
			truthy(s.new.frame:IsShown(), "the new emblem is revealed")
			falsy(s.old.frame:IsShown())
			at(phase(form, "ribbon", 0.9))
			truthy(s.ribbon:IsShown())
			eq(s.ribbon.text:GetText(), s.new.info.label:upper())
			at(phase(form, form:find("L%d") == 1 and (form == "L2" or form == "L3") and "text" or "phrase", 0.9))
			truthy(s.line:IsShown())
			if form == "L4" or form == "LEGEND" then
				contains(s.line.fs:GetText(), form == "LEGEND" and "stone" or "summit")
				truthy(s.new.wingR:IsShown())
				truthy(s.new.crown:IsShown())
				at(phase(form, "hall", 0.9))
				eq(s.hall.fs:GetText(), "Your name enters the Hall of Prestige")
			elseif form == "L3" then
				eq(s.eyebrow.fs:GetText(), "NEW FAMILY · NOBLE AND ARCANE METALS")
				truthy(s.ring:IsShown(), "the family ring closes in")
			else
				eq(s.eyebrow.fs:GetText(), "DELVER")
			end
			if form == "LEGEND" then truthy(s.aura:IsShown()) end
			Mock.Advance(TL().FORMS[form].duration)
			eq(P().Current(), nil)
			falsy(s.root:IsShown())
		end)
	end

	it("the apex: rays turn, the wings open, the cinematic dims the screen with a vignette", function()
		ready()
		preview("apex")
		local s = stageOf("L4")
		eq(s.scrim:IsShown(), true)
		notNil(s.vignette)
		at(phase("L4", "rite"))
		truthy(s.tools.rays:IsShown())
		local turning = false
		for _, g in ipairs(groupsOf(s.tools.rays)) do
			if g:GetLooping() == "REPEAT" then turning = true end
		end
		truthy(turning, "the rays turn")
		truthy(s.particles.emitted > 0)
		truthy(s.particles.peak <= 96)
	end)
end)

describe("the rites (SPEC-09 §15.4, ui-style §7.3)", function()
	on()

	-- a scene of each family: the first time in it (level 3), the forge only as a material (it is the first family)
	local cases = {
		{ "FORGE", "material", 4, 5, "L2" },
		{ "NOBLE", "family", 32, 33, "L3" },
		{ "CRYSTAL", "family", 60, 61, "L3" },
		{ "MYTH", "family", 88, 89, "L3" },
	}
	for _, case in ipairs(cases) do
		local family, level, from, to, form = unpack(case)
		it(family .. " builds its tools and plays them during the rite", function()
			ready()
			local item = { cat = "VAN", from = from, to = to, at = 0, n = 1, level = level }
			truthy(P().Play({ id = 1, level = level, items = { item }, main = item }, nil, true))
			local s = stageOf(form)
			eq(s.new.info.family, family)
			at(phase(form, "rite", 0.6))
			local shown = 0
			for _, tool in ipairs(NS.CelebrationRites.Tools(s, family)) do
				if tool:IsShown() then shown = shown + 1 end
			end
			truthy(shown > 0, family .. ": a tool of the rite is on screen")
			if family == "NOBLE" then
				truthy(s.new.frame:IsShown(), "the mould fills")
				truthy(s.new.fill > 0 and s.new.fill < 1, "from the bottom")
			end
			if family == "FORGE" then eq(#s.beats, 1, "one blow in a panel") end
			truthy(s.particles.emitted > 0)
			truthy(s.particles.peak <= TL().PARTICLES[form])
			Mock.Advance(10)
			eq(P().Current(), nil)
			eq(s.new.fill, 1, "the layers are whole again")
		end)
	end

	it("the forge strikes three times in a family scene", function()
		ready()
		local item = { cat = "VAN", from = 1, to = 2, at = 0, n = 1, level = "family" }
		-- a forge family scene does not happen in the game; the rite is the same one the prototype shows for reference
		truthy(P().Play({ id = 1, level = "family", items = { item }, main = item }, nil, true))
		eq(#stageOf("L3").beats, 3)
	end)
end)

describe("skip (ui-style §7.5)", function()
	on()

	it("lets every key through; ESC only after 2 s, then fades out in 0.3 s", function()
		ready()
		preview("family")
		local keys = P().KeyFrame()
		truthy(keys:IsShown())
		truthy(keys:IsKeyboardEnabled())
		for _, key in ipairs({ "ESCAPE", "W", "SPACE", "ENTER", "1", "F1" }) do
			truthy(Mock.PressKey(key), key .. " goes on to the game before 2 s")
		end
		truthy(P().Current() ~= nil, "ESC before 2 s does not skip")
		at(2.05)
		for _, key in ipairs({ "W", "A", "SPACE", "ENTER", "TAB", "M", "1" }) do
			truthy(Mock.PressKey(key), key .. " goes on to the game")
		end
		eq(Mock.PressKey("ESCAPE"), false, "ESC is kept")
		falsy(keys:IsShown(), "the key frame goes away at once")
		truthy(P().Current() ~= nil, "the fade takes 0.3 s")
		Mock.Advance(0.35)
		eq(P().Current(), nil)
		truthy(Mock.PressKey("ESCAPE"), "afterwards ESC is the game's again")
	end)

	it("tells the queue 'skip'", function()
		ready()
		local ended
		NS.Bus:On("CELEBRATION_ENDED", function(id, how) ended = how end)
		promote("DEL", 4, 5)
		Mock.Advance(3.5)
		eq(P().Current().form, "L2")
		Mock.Advance(2.1)
		eq(Mock.PressKey("ESCAPE"), false)
		Mock.Advance(0.4)
		eq(ended, "skip")
		eq(NS.CelebrationQueue.State(), "IDLE")
	end)

	it("never runs in combat: the key frame hides and no key is kept", function()
		ready()
		promote("DEL", 32, 33)
		Mock.Advance(3.5)
		eq(P().Current().form, "L3")
		Mock.Advance(2.5)
		Mock.SetCombat(true)
		falsy(P().KeyFrame():IsShown())
		truthy(Mock.PressKey("ESCAPE"), "ESC belongs to the game in combat")
		Mock.Advance(1)
		truthy(P().Current().suspended, "the queue suspends the scene")
		falsy(stageOf("L3").root:IsShown())
		truthy(Mock.PressKey("ESCAPE"))
		eq(#Mock.errors, 0, "SetPropagateKeyboardInput was never called in combat")
		Mock.SetCombat(false)
		Mock.Advance(1.5)
		falsy(P().Current().suspended)
		truthy(stageOf("L3").root:IsShown())
		truthy(P().KeyFrame():IsShown())
		eq(Mock.PressKey("ESCAPE"), false, "out of combat ESC skips again")
	end)

	it("refuses a preview in combat and stops one when a fight starts", function()
		ready()
		Mock.SetCombat(true)
		local ok, why = P().Preview("apex")
		eq(ok, false)
		eq(why, "COMBAT")
		Mock.Slash("/azp celebrate test apex")
		contains(output(), "No celebration during combat")
		Mock.SetCombat(false)
		preview("apex")
		Mock.SetCombat(true)
		eq(P().Current(), nil)
		falsy(stageOf("L4").root:IsShown())
		eq(#Mock.errors, 0)
	end)

	it("is off with the setting off: ESC is always the game's", function()
		ready()
		setting("cel.skip", false)
		local c = preview("apex")
		falsy(c.skippable)
		falsy(P().KeyFrame():IsShown())
		at(5)
		truthy(Mock.PressKey("ESCAPE"))
		truthy(P().Current() ~= nil)
		falsy(stageOf("L4").skip:IsShown(), "no hint")
	end)

	it("shows the hint 'Skip [ESC]' after 2 s", function()
		ready()
		preview("material")
		local s = stageOf("L2")
		falsy(s.skip:IsShown())
		at(2.5)
		truthy(s.skip:IsShown())
		eq(s.skip.fs:GetText(), "Skip [ESC]")
	end)
end)

describe("reduce effects (ui-style §8.2)", function()
	on()

	local function sample(level, form)
		ready()
		preview(level)
		local s = stageOf(form)
		local seen = { flash = false, shock = false, sheen = false }
		local t, particles = 0, 0
		while P().Current() do
			for name in pairs(seen) do
				if s[name]:IsShown() then seen[name] = true end
			end
			particles = math.max(particles, s.particles.emitted)
			Mock.Advance(0.05, 0.05)
			t = t + 0.05
			if t > 20 then break end
		end
		seen.particles = particles
		return seen
	end

	it("normally: flashes, a shock wave, a sheen and particles", function()
		local seen = sample("family", "L3")
		truthy(seen.flash)
		truthy(seen.shock)
		truthy(seen.sheen)
		truthy(seen.particles > 0)
	end)

	it("removes particles and flashes, shock waves and the sheen, and keeps the times", function()
		setting("reduceEffects", true)
		local seen = sample("family", "L3")
		falsy(seen.flash)
		falsy(seen.shock)
		falsy(seen.sheen)
		eq(seen.particles, 0)
	end)

	it("keeps the rays of an apex still and the emblem without a bounce", function()
		ready()
		setting("reduceEffects", true)
		preview("legend")
		local s = stageOf("LEGEND")
		at(phase("LEGEND", "rite"))
		truthy(s.tools.rays:IsShown())
		for _, g in ipairs(groupsOf(s.tools.rays)) do ne(g:GetLooping(), "REPEAT", "the rays do not turn") end
		at(phase("LEGEND", "flash", 0.1))
		for _, g in ipairs(groupsOf(s.new.frame)) do
			for _, anim in ipairs({ g:GetAnimations() }) do
				if anim._kind == "Scale" then
					local x = anim:GetScaleTo()
					truthy(x <= 1, "no scale above 1")
				end
			end
		end
		eq(s.particles.emitted, 0)
		eq(P().Current().duration, 15, "the same time")
	end)

	it("the toast keeps its badge and loses the pop and the sheen", function()
		ready()
		setting("reduceEffects", true)
		preview("division")
		local t = NS.CelebrationToast.Get()
		for _ = 1, 40 do
			falsy(t.pip:IsShown())
			falsy(t.sheen:IsShown())
			Mock.Advance(0.05, 0.05)
		end
	end)
end)

describe("the demotion (D-49)", function()
	on()

	it("dims the apex, breaks the crown and re-forms the rank below with the points to win it back", function()
		ready()
		local c = preview("demotion")
		eq(c.form, "DEMOTION")
		truthy(c.skippable)
		local s = stageOf("DEMOTION")
		eq(s.root:GetFrameStrata(), "DIALOG")
		contains(s.old.layers[2]:GetTexture(), "frame_aspect")
		truthy(s.old.crown:IsShown())
		at(phase("DEMOTION", "fade", 0.9))
		truthy(s.old.layers[1]:IsDesaturated(), "the colours go out")
		at(phase("DEMOTION", "crack", 0.9))
		Mock.FinishAnimations()   -- the mock plays no animation to its end by itself
		falsy(s.old.crown:IsShown(), "the crown breaks")
		truthy(s.particles.emitted > 0, "its fragments fall")
		at(phase("DEMOTION", "reform", 0.9))
		truthy(s.new.frame:IsShown())
		contains(s.new.layers[2]:GetTexture(), "frame_ascendant")
		at(phase("DEMOTION", "text", 0.9))
		eq(s.ribbon.text:GetText(), "ASPECT LOST · NOW ASCENDANT")
		eq(s.line.fs:GetText(), NS.CelebrationFx.Points(1130000 - 950000) .. " PP to win it back")
		Mock.Advance(6)
		eq(P().Current(), nil)
	end)

	it("plays a demotion of the queue (M6)", function()
		ready()
		truthy(NS.CelebrationQueue.AddDemotion("DEL", "KEEPER", 104))
		Mock.Advance(3.5)
		eq(P().Current().form, "DEMOTION")
		local s = stageOf("DEMOTION")
		contains(s.new.layers[2]:GetTexture(), "frame_dragonite")
	end)
end)

describe("the player of the queue", function()
	on()

	it("is registered at login and plays a promotion of the ladder", function()
		ready()
		local seen = {}
		NS.Bus:On("CELEBRATION_ENDED", function(id, how) seen[#seen + 1] = how end)
		promote("DEL", 1, 2)
		Mock.Advance(3.5)
		eq(P().Current().form, "L1")
		eq(P().Current().preview, false)
		Mock.Advance(2.1)
		eq(P().Current(), nil)
		deepEq(seen, { "done" })
	end)

	it("hides a scene while the map is open and resumes it where it was", function()
		ready()
		promote("DEL", 4, 5)
		Mock.Advance(3.5)
		local s = stageOf("L2")
		Mock.Advance(1)
		local t = P().Current().t
		Mock.ShowFrame("WorldMapFrame", true)
		Mock.Advance(0.5)
		truthy(P().Current().suspended)
		falsy(s.root:IsShown())
		local paused = P().Current().t
		Mock.Advance(5)
		eq(P().Current().t, paused, "the clock stands still")
		truthy(paused >= t)
		Mock.ShowFrame("WorldMapFrame", false)
		Mock.Advance(1.5)
		falsy(P().Current().suspended)
		truthy(s.root:IsShown())
		Mock.Advance(5)
		eq(P().Current(), nil)
	end)

	it("plays a combined celebration with the other promotions under the ribbon", function()
		ready()
		promote("DEL", 4, 5)
		promote("PAT", 4, 5)
		promote("ADV", 1, 2)
		Mock.Advance(3.5)
		local s = stageOf("L2")
		at(phase("L2", "text", 0.9))
		eq(s.more.fs:GetText(), "+2")
		truthy(s.extras[1]:IsShown())
		truthy(s.extras[2]:IsShown())
		falsy(s.extras[3]:IsShown())
	end)

	it("shows the summary of what waited a day as a toast", function()
		ready()
		NS.CelebrationQueue.SetPlayer(nil)
		promote("DEL", 1, 9)
		promote("PAT", 1, 2)
		Mock.Advance(25 * 3600, 60)
		NS.CelebrationQueue.SetPlayer(P())
		Mock.Advance(1.5)
		local c = P().Current()
		eq(c.level, "summary")
		local t = NS.CelebrationToast.Get()
		eq(t.eyebrow:GetText(), "2 PROMOTIONS WHILE YOU WERE AWAY")
		eq(t.title:GetText(), "Highest: Stone IV")
	end)

	it("stops the scene when the queue takes the player away", function()
		ready()
		promote("DEL", 32, 33)
		Mock.Advance(3.5)
		truthy(P().Current())
		NS.CelebrationQueue.SetPlayer(nil)
		eq(P().Current(), nil)
		falsy(stageOf("L3").root:IsShown())
		falsy(P().KeyFrame():IsShown())
	end)

	it("follows the duration setting (Q35) for every level but the toast", function()
		ready()
		setting("cel.duration", 15)
		eq(preview("material").duration, 9)
		eq(preview("demotion").duration, 12)
		eq(preview("division").duration, 2)
	end)

	it("drops what cannot be shown instead of holding the queue", function()
		ready()
		local ok = pcall(P().Play, { id = 1, level = "nonsense", items = {}, main = {} })
		falsy(ok)
		eq(P().Current(), nil)
		local bad = { cat = "DEL", from = 500, to = 501, at = 0, n = 1, level = "material" }
		ok = pcall(P().Play, { id = 2, level = "material", items = { bad }, main = bad })
		falsy(ok)
		eq(P().Current(), nil)
		falsy(stageOf("L2").root:IsShown())
	end)

	it("shows the plates of high contrast", function()
		ready()
		setting("highContrast", true)
		NS.Theme.Load()
		preview("material")
		local s = stageOf("L2")
		truthy(s.line.plate[1]:IsShown())
		truthy(s.ribbon.thick:IsShown())
		falsy(s.ribbon.ring:IsShown())
	end)
end)

describe("the preview command", function()
	on()

	it("plays every level and answers the usage otherwise", function()
		ready()
		for _, level in ipairs(P().PREVIEWS) do
			Mock.Slash("/azp celebrate test " .. level)
			truthy(P().Current(), level)
			truthy(P().Current().preview)
		end
		Mock.Slash("/azp celebrate test nope")
		contains(output(), "Usage: /azp celebrate test")
		Mock.Slash("/azp celebrate")
		contains(output(), "Usage: /azp celebrate test")
		deepEq(P().PREVIEWS, { "division", "material", "family", "apex", "legend", "demotion" }, "UI/Settings.PREVIEWS")
	end)

	it("waits for a celebration of the queue to end", function()
		ready()
		promote("DEL", 32, 33)
		Mock.Advance(3.5)
		local ok, why = P().Preview("apex")
		eq(ok, false)
		eq(why, "BUSY")
		eq(P().Current().preview, false)
	end)

	it("is listed in the help", function()
		ready()
		Mock.Slash("/azp help")
		contains(output(), "/azp celebrate")
	end)
end)

describe("sounds (Q5)", function()
	on()

	local function S() return NS.CelebrationSounds end

	it("name a cue per level, family and apex", function()
		eq(S().Cue("L1"), "division")
		eq(S().Cue("L2", "NOBLE"), "material_noble")
		eq(S().Cue("L3", "MYTH"), "family_myth")
		eq(S().Cue("L4", "ASCENSION", "KEEPER"), "apex_keeper")
		eq(S().Cue("LEGEND", "ASCENSION", "LEGEND"), "apex_legend")
		eq(S().Cue("DEMOTION"), "demotion")
		setting("sound.apex", false)
		eq(S().Cue("L4", "ASCENSION", "KEEPER"), "family_ascension")
	end)

	it("play nothing while no file ships, and never hold a celebration", function()
		ready()
		eq(next(S().FILES), nil)
		local ok, why = S().Play("division")
		eq(ok, false)
		eq(why, "NO_FILE")
		preview("division")
		Mock.Advance(2.5)
		eq(#Mock.sounds, 0)
		eq(P().Current(), nil)
	end)

	it("play the chosen set on the chosen channel, Discreet and SFX by default", function()
		ready()
		S().FILES["discreet/division"] = true
		S().FILES["epic/division"] = true
		truthy(S().Play("division"))
		eq(Mock.sounds[1][1], "Interface\\AddOns\\AzerothPrestige\\Media\\Sounds\\discreet\\division.ogg")
		eq(Mock.sounds[1][2], "SFX")
		setting("sound.set", "epic")
		setting("sound.channel", "Dialog")
		truthy(S().Play("division"))
		eq(Mock.sounds[2][1], "Interface\\AddOns\\AzerothPrestige\\Media\\Sounds\\epic\\division.ogg")
		eq(Mock.sounds[2][2], "Dialog")
		setting("sound.on", false)
		local ok, why = S().Play("division")
		eq(ok, false)
		eq(why, "OFF")
		S().FILES["discreet/division"], S().FILES["epic/division"] = nil, nil
	end)

	it("start with the new pip and stop when a scene is skipped", function()
		ready()
		S().FILES["discreet/division"] = true
		S().FILES["discreet/family_noble"] = true
		preview("division")
		Mock.Advance(0.2)
		eq(#Mock.sounds, 0)
		Mock.Advance(0.1)
		eq(#Mock.sounds, 1)
		Mock.Advance(2)
		preview("family")
		at(phase("L3", "flash", 0.5))
		eq(#Mock.sounds, 2)
		Mock.PressKey("ESCAPE")
		truthy(#Mock.stoppedSounds >= 1, "the skip stops the jingle")
		S().FILES["discreet/division"], S().FILES["discreet/family_noble"] = nil, nil
	end)
end)
