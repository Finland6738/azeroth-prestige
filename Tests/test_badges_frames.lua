-- Badges/Overlay, Nameplates, TargetFrames, GroupFrames (M4.9) and PartyFrames (M4.10, SPEC-08 §14.3, §14.4): the badge on
-- plates, on the portraits of target, focus and party and on the compact group frames; who gets one and who does not; that it never stays on
-- the next unit; that no protected frame is touched in combat (Tests/mock/78: such a call fails the test even when the
-- addon swallows it); the work for 50 plates and 40 members; secret values; the settings; and that with the switch
-- "badges" off there is no event, no hook and no frame. The frames of the mock are assumptions (FrameXML).

local NOW = 1798761600   -- 2027-01-01 00:00 UTC
local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
local PARTY, RAID = "CompactPartyFrameMember", "CompactRaidFrame"

local function config(M)
	M.features = { badges = true }
	M.SetServerTime(NOW)
	M.player.realm, M.player.surname = "", "Stormborn"
end
local function on() before_boot(config) end

-- The beacon of "<name> Ashgrove", with the Global, the Delver in evidence and the Adventurer.
local version = 0
local function heard(name, global, delver, adventurer)
	version = version + 1
	local peak = { GP = global }
	for _, cat in ipairs(CATS) do peak[cat] = 1 end
	peak.DEL, peak.ADV = delver or 1, adventurer or 1
	local ok, why = NS.ProfileStore:Beacon(name .. "-Ashgrove-Forever", { v = math.floor((NOW - 1767225600) / 60) + version,
		rv = 1, gp = 0, peak = peak, fc = 2, vr = 0, h = version, fl = 0, av = { 0, 4, 0 } }, NOW)
	truthy(ok, tostring(why))
end

local function person(name, more)
	local p = { name = name, surname = "Ashgrove", player = true }
	for k, v in pairs(more or {}) do p[k] = v end
	return p
end

local function set(key, value) truthy(NS.Config:Set("account.settings.badge." .. key, value), key) end
local function settle() Mock.Advance(1) end

-- The overlay inside a frame of the game, as { frame, global, rank, emblem } with the names of the files; nil when none
-- was made. A file's name: "rank_gold_iii", "cat_del".
local function file(texture)
	local t = texture:GetTexture()
	return t and t:match("([^\\]+)%.tga$") or nil
end
local function badge(owner)
	for _, child in ipairs(rawget(owner, "_children")) do
		if child._type == "Frame" and #child._regions == 3 then
			return { frame = child, global = file(child._regions[1]), rank = file(child._regions[2]),
				emblem = file(child._regions[3]), icons = child._regions }
		end
	end
end
local function shows(owner, global, rank, emblem)
	local b = badge(owner) or fail("no overlay")
	eq(b.global, global, "the Global")
	eq(b.rank, rank, "the rank of the category")
	eq(b.emblem, emblem, "the emblem")
	return b
end
local function empty(owner)
	local b = badge(owner)
	if b then
		isNil(b.global)
		isNil(b.rank)
		isNil(b.emblem)
	end
end
local function plate(i) return Mock.nameplates.Frame(i) end

describe("a nameplate", function()
	on()

	it("carries the Global, the emblem and the rank of the category in evidence", function()
		heard("Jaina", 38, 81)
		Mock.nameplates.Set{ person("Jaina") }
		local b = shows(plate(1), "rank_gold_iii", "rank_diamond_iv", "cat_del_16")
		eq(b.frame:GetParent(), plate(1))
		falsy(b.frame:IsMouseEnabled(), "the plate stays clickable")
		deepEq({ b.frame:GetPoint(1) }, { "BOTTOM", plate(1), "TOP", 0, 2 })
		eq(b.icons[1]:GetWidth(), 24)
		eq(b.frame:GetWidth(), 24 + 4 + 12 + 1 + 24)
	end)

	it("has no badge for a creature, an unknown player, a first name alone, nor a secret one; nothing is even made", function()
		heard("Jaina", 38)
		Mock.nameplates.Set{ person("Jaina", { player = false }), person("Thrall"), { name = "Jaina", player = true } }
		Mock.HideReturns("UnitName", true)
		Mock.nameplates.Add(1, person("Jaina"))
		Mock.HideReturns("UnitName", false)
		Mock.HideReturns("UnitIsPlayer", true)
		Mock.nameplates.Add(1, person("Jaina"))
		Mock.HideReturns("UnitIsPlayer", false)
		eq(NS.Overlay.stats.made, 0)
		for i = 1, 3 do isNil(badge(plate(i))) end
	end)

	it("loses the badge with its unit, and never shows it on the next one", function()
		heard("Jaina", 38)
		heard("Arthas", 3)
		Mock.nameplates.Set{ person("Jaina"), person("Thrall") }
		local first = badge(plate(1)).frame
		Mock.nameplates.Remove(1)
		empty(plate(1))
		Mock.nameplates.Add(1, person("Wolf", { player = false }))
		empty(plate(1))
		Mock.nameplates.Remove(1)
		Mock.nameplates.Add(1, person("Arthas"))
		shows(plate(1), "rank_wood_ii", "rank_wood_iv", "cat_del_16")
		eq(badge(plate(1)).frame, first, "the same overlay")
		eq(NS.Overlay.stats.made, 1)
	end)

	it("is emptied for the next unit even when the client did not say that the last one left", function()
		heard("Jaina", 38)
		Mock.nameplates.Set{ person("Jaina"), person("Thrall") }
		Mock.nameplates.Remove(1, true)
		-- the frame of nameplate1 comes back as nameplate2, for a creature
		Mock.nameplates.Add(2, person("Wolf", { player = false }), 1)
		empty(plate(1))
		empty(plate(2))
		heard("Jaina", 39)   -- news about who left reach nobody
		empty(plate(1))
		empty(plate(2))
	end)

	it("follows the news about who is there, and appears with the first beacon", function()
		Mock.nameplates.Set{ person("Jaina"), person("Thrall") }
		isNil(badge(plate(1)))
		heard("Jaina", 38, 81)
		Mock.Advance(2)
		shows(plate(1), "rank_gold_iii", "rank_diamond_iv", "cat_del_16")
		isNil(badge(plate(2)))
		heard("Jaina", 39, 81)
		Mock.Advance(2)
		shows(plate(1), "rank_gold_ii", "rank_diamond_iv", "cat_del_16")
	end)

	it("waits for a name that was not loaded", function()
		heard("Jaina", 38)
		Mock.nameplates.Set{ { name = "Unknown", player = true } }
		isNil(badge(plate(1)))
		Mock.nameplates.plates[1].name, Mock.nameplates.plates[1].surname = "Jaina", "Ashgrove"
		Mock.Fire("UNIT_NAME_UPDATE", "nameplate1")
		truthy(badge(plate(1)))
	end)

	it("that is forbidden is never touched, even if the client hands it out", function()
		heard("Jaina", 38)
		Mock.nameplates.Set{ person("Jaina", { forbidden = true }), person("Jaina", { forbidden = true, handed = true }) }
		settle()
		heard("Jaina", 39)
		settle()
		eq(NS.Overlay.stats.made, 0)
		-- a plate that had a badge and becomes the forbidden plate of a friend
		Mock.nameplates.Set{ person("Jaina") }
		eq(NS.Overlay.stats.made, 1)
		Mock.nameplates.Remove(1)
		Mock.nameplates.Add(1, person("Jaina", { forbidden = true, handed = true }))
		empty(plate(1))
	end)

	it("with a secret token empties them all: nobody knows which one it is", function()
		heard("Jaina", 38)
		Mock.nameplates.Set{ person("Jaina") }
		Mock.Fire("NAME_PLATE_UNIT_REMOVED", Mock.SECRET)
		empty(plate(1))
		Mock.Fire("NAME_PLATE_UNIT_ADDED", Mock.SECRET)
		Mock.Fire("UNIT_NAME_UPDATE", Mock.SECRET)
		empty(plate(1))
	end)

	it("gets its badge in combat when the game does not protect it", function()
		heard("Jaina", 38)
		Mock.nameplates.Set{ person("Thrall") }
		Mock.SetCombat(true)
		Mock.nameplates.Add(1, person("Jaina"))
		shows(plate(1), "rank_gold_iii", "rank_wood_iv", "cat_del_16")
	end)

	it("waits for the end of the fight when the game protects it", function()
		heard("Jaina", 38)
		heard("Arthas", 3)
		Mock.nameplates.Set{ person("Jaina"), person("Thrall") }
		Mock.protected.Protect(plate(1))
		Mock.protected.Protect(plate(2))
		Mock.SetCombat(true)
		Mock.nameplates.Remove(1)
		empty(plate(1))
		Mock.nameplates.Add(1, person("Arthas"))
		Mock.nameplates.Add(2, person("Jaina"))
		settle()
		empty(plate(1))
		isNil(badge(plate(2)))
		Mock.SetCombat(false)
		settle()
		shows(plate(1), "rank_wood_ii", "rank_wood_iv", "cat_del_16")
		shows(plate(2), "rank_gold_iii", "rank_wood_iv", "cat_del_16")
		deepEq(Mock.protected.violations, {})
	end)
end)

describe("the work for 50 plates", function()
	on()

	it("is one overlay a plate, made once, and no table when units come and go", function()
		local list = {}
		for i = 1, 50 do
			heard("P" .. i, i, 104 - i)
			list[i] = person("P" .. i)
		end
		Mock.nameplates.Set(list)
		eq(NS.Overlay.stats.made, 50)
		local frames = #Mock.frames
		local N = NS.Nameplates
		local function round()
			for i = 1, 50 do N.Removed("nameplate" .. i) end
			for i = 1, 50 do N.Added("nameplate" .. i) end
		end
		-- count the writes on our textures in a round: 3 to empty, 3 to draw, for each plate
		local writes, Widget = 0, getmetatable(UIParent).__index
		local real = Widget.SetTexture
		Widget.SetTexture = function(self, t) writes = writes + 1 return real(self, t) end
		round()
		Widget.SetTexture = real
		eq(writes, 50 * 6)
		-- the mock's texture coordinates are tables of its own: taken out of the measure
		local coords = Widget.SetTexCoord
		Widget.SetTexCoord = function() end
		round()
		collectgarbage("collect")
		collectgarbage("stop")
		local before, start = collectgarbage("count"), Mock.RealClock()
		for _ = 1, 20 do round() end
		local used, seconds = collectgarbage("count") - before, Mock.RealClock() - start
		collectgarbage("restart")
		Widget.SetTexCoord = coords
		eq(#Mock.frames, frames, "no new frame")
		eq(NS.Overlay.stats.made, 50)
		log(("50 plates out and in: %.0f bytes and %.3f ms each"):format(used * 1024 / 1000, seconds * 1000 / 1000))
		truthy(used * 1024 / 1000 < 40, ("%.1f bytes for each plate"):format(used * 1024 / 1000))
		truthy(seconds / 1000 < 0.001, "under a millisecond each")
	end)

	it("is nothing for a badge that is already right", function()
		heard("Jaina", 38, 81)
		Mock.nameplates.Set{ person("Jaina") }
		local Widget, writes = getmetatable(UIParent).__index, 0
		local real = Widget.SetTexture
		Widget.SetTexture = function(self, t) writes = writes + 1 return real(self, t) end
		NS.Bus:Emit("PROFILE_CHANGED", "Jaina-Ashgrove-Forever")
		NS.Bus:Emit("PROFILE_CHANGED", "Thrall-Ashgrove-Forever")
		Widget.SetTexture = real
		eq(writes, 0)
	end)

	it("never asks for data (D-61), and no timer runs when nothing happens", function()
		local calls, real = 0, NS.Sync.Want
		NS.Sync.Want = function(...) calls = calls + 1 return real(...) end
		heard("Jaina", 38)
		Mock.gameFrames.Portraits()
		Mock.gameFrames.Group{ party = 5 }
		Mock.nameplates.Set{ person("Jaina"), person("Thrall") }
		Mock.units.Set("target", person("Jaina"))
		Mock.Fire("PLAYER_TARGET_CHANGED")
		settle()
		eq(calls, 0)
		local scans, scan = 0, NS.GroupFrames.Scan
		NS.GroupFrames.Scan = function() scans = scans + 1 return scan() end
		Mock.Advance(60)
		eq(scans, 0)
	end)
end)

describe("the portraits of target and focus", function()
	on()

	local function aim(token, who)
		Mock.units.Set(token, who)
		Mock.Fire(token == "target" and "PLAYER_TARGET_CHANGED" or "PLAYER_FOCUS_CHANGED")
	end

	it("carry the badge of who is there, each its own", function()
		Mock.gameFrames.Portraits()
		heard("Jaina", 38, 81)
		heard("Arthas", 3)
		aim("target", person("Jaina"))
		aim("focus", person("Arthas"))
		local b = shows(TargetFrame, "rank_gold_iii", "rank_diamond_iv", "cat_del_16")
		eq(select(2, b.frame:GetPoint(1)), TargetFrame.portrait)
		eq(b.icons[1]:GetWidth(), 20)
		shows(FocusFrame, "rank_wood_ii", "rank_wood_iv", "cat_del_16")
		aim("target", person("Thrall"))
		empty(TargetFrame)
		aim("target", person("Jaina", { player = false }))
		empty(TargetFrame)
		aim("target", nil)
		empty(TargetFrame)
		truthy(badge(FocusFrame).global)
	end)

	for _, style in ipairs({ "container", "global" }) do
		it("are found where the client may keep them: " .. style, function()
			Mock.gameFrames.Portraits(style)
			heard("Jaina", 38)
			aim("target", person("Jaina"))
			local at = style == "global" and TargetFramePortrait or TargetFrame.TargetFrameContainer.Portrait
			eq(select(2, badge(TargetFrame).frame:GetPoint(1)), at)
		end)
	end

	it("that are missing have no badge, and no error", function()
		heard("Jaina", 38)
		aim("target", person("Jaina"))
		aim("focus", person("Jaina"))
		Mock.gameFrames.Portraits("none")
		aim("target", person("Jaina"))
		NS.TargetFrames.Refresh()
		eq(NS.Overlay.stats.made, 0)
	end)

	it("wait for the end of the fight, and lose at once the badge of who was there", function()
		Mock.gameFrames.Portraits()
		heard("Jaina", 38)
		heard("Arthas", 3)
		aim("target", person("Jaina"))
		Mock.SetCombat(true)
		aim("target", person("Arthas"))
		empty(TargetFrame)
		aim("focus", person("Jaina"))
		isNil(badge(FocusFrame))
		settle()
		empty(TargetFrame)
		Mock.SetCombat(false)
		settle()
		truthy(badge(TargetFrame).global:find("rank_wood_ii", 1, true))
		truthy(badge(FocusFrame).global:find("rank_gold_iii", 1, true))
		deepEq(Mock.protected.violations, {})
	end)

	it("show one's own rank, and follow a promotion and the category chosen", function()
		Mock.gameFrames.Portraits()
		local char = NS.Config:Char()
		char.peak.GP, char.peak.DEL, char.peak.ADV = 21, 9, 30
		aim("target", { name = "Testchar", player = true, isPlayerSelf = true })
		local before = badge(TargetFrame)
		eq(before.emblem, "cat_adv_16")
		char.peak.GP = 38
		NS.Bus:Emit("PROMOTION", {})
		settle()
		eq(badge(TargetFrame).global, "rank_gold_iii")
		char.settings.featuredCategory = "DEL"   -- its rule and its control come with M4.11
		NS.Bus:Emit("CONFIG_CHANGED", "char.settings.featuredCategory")
		settle()
		eq(badge(TargetFrame).emblem, "cat_del_16")
	end)

	it("with a secret name or unit have no badge", function()
		Mock.gameFrames.Portraits()
		heard("Jaina", 38)
		aim("target", person("Jaina"))
		Mock.HideReturns("UnitName", true)
		aim("target", person("Jaina"))
		empty(TargetFrame)
		Mock.HideReturns("UnitName", false)
		Mock.Fire("UNIT_NAME_UPDATE", Mock.SECRET)
		empty(TargetFrame)
		Mock.Fire("UNIT_NAME_UPDATE", "target")
		truthy(badge(TargetFrame).global)
	end)
end)

-- A group of these first names; the player is the last of a raid.
local function group(raid, names)
	local members = {}
	for i, name in ipairs(names) do members[i] = { name = name, realm = "Ashgrove" } end
	Mock.group.Set{ raid = raid, members = members }
end
local function tokens(raid, n)
	local out = {}
	for i = 1, n do out[i] = (raid and "raid" or "party") .. i end
	return out
end

describe("the compact group frames", function()
	on()

	it("carry one small icon, the Global, in the party", function()
		Mock.gameFrames.Group{ party = 5 }
		heard("Jaina", 38, 81)
		group(false, { "Jaina", "Thrall" })
		Mock.gameFrames.Give({ "player", "party1", "party2" }, PARTY)
		settle()
		local b = shows(CompactPartyFrameMember2, "rank_gold_iii_16", nil, nil)
		eq(b.frame:GetWidth(), 16)
		deepEq({ b.frame:GetPoint(1) }, { "RIGHT", CompactPartyFrameMember2, "RIGHT", -2, 0 })
		truthy(badge(CompactPartyFrameMember1).global, "one's own")
		isNil(badge(CompactPartyFrameMember3))
		isNil(badge(CompactPartyFrameMember4))
	end)

	it("show the category when the viewer chose a single one", function()
		Mock.gameFrames.Group{ party = 2 }
		heard("Jaina", 38, 81)
		group(false, { "Jaina" })
		Mock.gameFrames.Give({ "party1" }, PARTY)
		set("mode", "DEL")
		settle()
		shows(CompactPartyFrameMember1, nil, "rank_diamond_iv_16", nil)
	end)

	for _, groups in ipairs({ false, true }) do
		it("carry it in a raid of 40, " .. (groups and "by group" or "in one block") .. ", each made once", function()
			Mock.gameFrames.Group{ raid = 40, groups = groups }
			local names = {}
			for i = 1, 39 do
				names[i] = "P" .. i
				heard(names[i], i)
			end
			group(true, names)
			local function at(i)
				return groups and _G[("CompactRaidGroup%dMember%d"):format(math.ceil(i / 5), (i - 1) % 5 + 1)] or _G[RAID .. i]
			end
			for i = 1, 40 do CompactUnitFrame_SetUnit(at(i), "raid" .. i) end
			local scans, scan = 0, NS.GroupFrames.Scan
			NS.GroupFrames.Scan = function() scans = scans + 1 return scan() end
			settle()
			eq(scans, 1, "40 frames, one look")
			eq(NS.Overlay.stats.made, 40)
			for i = 1, 39 do truthy(badge(at(i)).global, "raid" .. i) end
			local frames = #Mock.frames
			for _ = 1, 10 do
				Mock.Fire("GROUP_ROSTER_UPDATE")
				settle()
			end
			eq(#Mock.frames, frames)
			eq(NS.Overlay.stats.made, 40)
		end)
	end

	it("find the frames that the game makes later", function()
		heard("Jaina", 38)
		group(true, { "Jaina" })
		settle()
		Mock.gameFrames.Group{ raid = 2 }
		Mock.gameFrames.Give({ "raid1", "raid2" }, RAID)
		settle()
		truthy(badge(CompactRaidFrame1).global)
	end)

	it("given to others in combat lose the badge at once, and get the new one at the end", function()
		Mock.gameFrames.Group{ raid = 4 }
		heard("Jaina", 38)
		heard("Arthas", 3)
		group(true, { "Jaina", "Thrall", "Arthas" })
		Mock.gameFrames.Give(tokens(true, 4), RAID)
		settle()
		Mock.SetCombat(true)
		-- Jaina leaves: raid1 is Thrall and raid2 Arthas, and the frames keep their tokens
		group(true, { "Thrall", "Arthas" })
		empty(CompactRaidFrame1)
		empty(CompactRaidFrame3)
		Mock.gameFrames.Give({ "raid2", "raid1", "raid3" }, RAID)
		empty(CompactRaidFrame1)
		settle()
		empty(CompactRaidFrame1)
		isNil(badge(CompactRaidFrame2))
		Mock.SetCombat(false)
		settle()
		shows(CompactRaidFrame1, "rank_wood_ii_16", nil, nil)
		empty(CompactRaidFrame2)
		deepEq(Mock.protected.violations, {})
	end)

	it("keep through a fight the badge of who stays, and take their promotion at the end", function()
		Mock.gameFrames.Group{ party = 2 }
		heard("Jaina", 38)
		group(false, { "Jaina" })
		Mock.gameFrames.Give({ "party1" }, PARTY)
		settle()
		Mock.SetCombat(true)
		heard("Jaina", 41)
		Mock.Advance(3)
		eq(badge(CompactPartyFrameMember1).global, "rank_gold_iii_16")
		Mock.SetCombat(false)
		settle()
		eq(badge(CompactPartyFrameMember1).global, "rank_platinum_iv_16")
		deepEq(Mock.protected.violations, {})
	end)

	it("have no badge while the names of the group are secret", function()
		Mock.gameFrames.Group{ party = 2 }
		heard("Jaina", 38)
		group(false, { "Jaina" })
		Mock.gameFrames.Give({ "party1" }, PARTY)
		settle()
		truthy(badge(CompactPartyFrameMember1).global)
		Mock.group.secretGUIDs = true
		Mock.Fire("GROUP_ROSTER_UPDATE")
		empty(CompactPartyFrameMember1)
		settle()
		empty(CompactPartyFrameMember1)
		CompactUnitFrame_SetUnit(CompactPartyFrameMember2, Mock.SECRET)
		CompactUnitFrame_SetUnit(CompactPartyFrameMember1, Mock.SECRET)
		settle()
		empty(CompactPartyFrameMember1)
	end)

	it("are told from the nameplates that go through the same function, forbidden ones too", function()
		Mock.gameFrames.Group{ party = 1 }
		settle()
		Mock.nameplates.Set{ person("Jaina", { forbidden = true }) }
		local scans, scan = 0, NS.GroupFrames.Scan
		NS.GroupFrames.Scan = function() scans = scans + 1 return scan() end
		CompactUnitFrame_SetUnit(Mock.nameplates.Frame(1), "nameplate1")
		settle()
		eq(scans, 0)
	end)

	it("keep the functions of the game: only a hook after one of them", function()
		settle()
		truthy(Mock.secureHooks[CompactUnitFrame_SetUnit])
		Mock.gameFrames.Group{ party = 1 }
		heard("Jaina", 38)
		group(false, { "Jaina" })
		Mock.gameFrames.Give({ "party1" }, PARTY)
		settle()
		for _, name in ipairs({ "Show", "Hide", "SetPoint" }) do isNil(rawget(CompactPartyFrameMember1, name)) end
		for key in pairs(CompactPartyFrameMember1) do truthy(key == "unit" or key:sub(1, 1) == "_", key) end
	end)
end)

describe("the default party frames with portraits", function()
	on()

	local function member(i) return PartyFrame["MemberFrame" .. i] end
	local function party(names, style)
		Mock.gameFrames.Party(style)
		group(false, names)
		Mock.Fire("GROUP_ROSTER_UPDATE")
		settle()
	end

	it("carry one small icon, the Global, on the lower edge of each portrait", function()
		heard("Jaina", 38, 81)
		heard("Arthas", 3)
		party({ "Jaina", "Thrall", "Arthas" })
		local b = shows(member(1), "rank_gold_iii_16", nil, nil)
		eq(b.frame:GetWidth(), 16)
		deepEq({ b.frame:GetPoint(1) }, { "BOTTOM", member(1).Portrait, "BOTTOM", 0, -5 })
		falsy(b.frame:IsMouseEnabled())
		isNil(badge(member(2)))
		shows(member(3), "rank_wood_ii_16", nil, nil)
		isNil(badge(member(4)))
		eq(NS.Overlay.stats.made, 2)
	end)

	it("are found by their older names too", function()
		heard("Jaina", 38)
		party({ "Jaina" }, "global")
		local b = shows(PartyMemberFrame1, "rank_gold_iii_16", nil, nil)
		eq(select(2, b.frame:GetPoint(1)), PartyMemberFrame1Portrait)
	end)

	it("that are missing, or have no portrait, have no badge and no error", function()
		heard("Jaina", 38)
		group(false, { "Jaina" })
		Mock.Fire("GROUP_ROSTER_UPDATE")
		settle()
		party({ "Jaina" }, "none")
		eq(NS.Overlay.stats.made, 0)
		NS.PartyFrames.Refresh()
		eq(#Mock.errors, 0)
	end)

	it("follow the news about who is there, and one's own setting and mode", function()
		party({ "Jaina" })
		isNil(badge(member(1)))
		heard("Jaina", 38, 81)
		Mock.Advance(2)
		shows(member(1), "rank_gold_iii_16", nil, nil)
		set("mode", "DEL")
		settle()
		shows(member(1), nil, "rank_diamond_iv_16", nil)
		set("mode", "both")
		set("show.group", false)
		settle()
		empty(member(1))
		Mock.Fire("GROUP_ROSTER_UPDATE")
		settle()
		empty(member(1))
		set("show.group", true)
		settle()
		truthy(badge(member(1)).global)
		set("show.chat", false)
		settle()
		truthy(badge(member(1)).global, "the chat setting is not theirs")
	end)

	it("keep no badge of who left, and follow who takes the place", function()
		heard("Jaina", 38)
		heard("Arthas", 3)
		party({ "Jaina", "Arthas" })
		group(false, { "Arthas" })
		Mock.Fire("GROUP_ROSTER_UPDATE")
		empty(member(1))
		empty(member(2))
		settle()
		shows(member(1), "rank_wood_ii_16", nil, nil)
		empty(member(2))
	end)

	it("lose the badge of a frame that the game gives to another place", function()
		heard("Jaina", 38)
		heard("Arthas", 3)
		party({ "Jaina", "Arthas" })
		local first, second = member(1), member(2)
		rawset(PartyFrame, "MemberFrame1", second)
		rawset(PartyFrame, "MemberFrame2", first)
		NS.PartyFrames.Refresh()
		shows(second, "rank_gold_iii_16", nil, nil)
		shows(first, "rank_wood_ii_16", nil, nil)
		rawset(PartyFrame, "MemberFrame1", nil)
		NS.PartyFrames.Refresh()
		empty(second)
		eq(NS.Overlay.stats.made, 2)
	end)

	it("have no badge while the names of the group are secret", function()
		heard("Jaina", 38)
		party({ "Jaina" })
		truthy(badge(member(1)).global)
		Mock.group.secretGUIDs = true
		Mock.Fire("GROUP_ROSTER_UPDATE")
		empty(member(1))
		settle()
		empty(member(1))
		Mock.Fire("UNIT_NAME_UPDATE", Mock.SECRET)
		empty(member(1))
	end)

	it("wait for the end of the fight, and lose at once the badge of who was there", function()
		heard("Jaina", 38)
		heard("Arthas", 3)
		party({ "Jaina" })
		Mock.SetCombat(true)
		group(false, { "Arthas", "Jaina" })
		Mock.Fire("GROUP_ROSTER_UPDATE")
		empty(member(1))
		settle()
		empty(member(1))
		isNil(badge(member(2)))
		Mock.SetCombat(false)
		settle()
		shows(member(1), "rank_wood_ii_16", nil, nil)
		shows(member(2), "rank_gold_iii_16", nil, nil)
		deepEq(Mock.protected.violations, {})
	end)

	it("are made once each, and are not written on nor asked for data", function()
		heard("Jaina", 38)
		local calls, real = 0, NS.Sync.Want
		NS.Sync.Want = function(...) calls = calls + 1 return real(...) end
		party({ "Jaina" })
		for _ = 1, 10 do
			Mock.Fire("GROUP_ROSTER_UPDATE")
			settle()
		end
		NS.Sync.Want = real
		eq(calls, 0)
		eq(NS.Overlay.stats.made, 1)
		for key in pairs(member(1)) do truthy(key == "Portrait" or key:sub(1, 1) == "_", key) end
	end)
end)

describe("the viewer's settings (§14.6)", function()
	on()

	local function scene()
		Mock.gameFrames.Portraits()
		Mock.gameFrames.Group{ party = 1 }
		heard("Jaina", 38, 81, 12)
		Mock.nameplates.Set{ person("Jaina") }
		Mock.units.Set("target", person("Jaina"))
		Mock.Fire("PLAYER_TARGET_CHANGED")
		group(false, { "Jaina" })
		Mock.gameFrames.Give({ "party1" }, PARTY)
		settle()
	end

	it("each mode on plates and portraits", function()
		scene()
		for _, owner in ipairs({ plate(1), TargetFrame }) do
			for _, case in ipairs({ { "global", "rank_gold_iii" }, { "ADV", nil, "rank_stone_i", "cat_adv_16" },
				{ "none" }, { "both", "rank_gold_iii", "rank_diamond_iv", "cat_del_16" } }) do
				set("mode", case[1])
				settle()
				shows(owner, case[2], case[3], case[4])
			end
		end
		set("mode", "global")
		settle()
		eq(badge(plate(1)).frame:GetWidth(), 24)
		set("mode", "none")
		settle()
		empty(CompactPartyFrameMember1)
		Mock.nameplates.Add(1, person("Jaina"))
		empty(plate(1))
	end)

	it("each surface off, and on again", function()
		scene()
		for surface, owner in pairs({ plates = plate(1), target = TargetFrame, group = CompactPartyFrameMember1 }) do
			truthy(badge(owner).global, surface)
			set("show." .. surface, false)
			settle()
			empty(owner)
			Mock.Fire("PLAYER_TARGET_CHANGED")
			Mock.Fire("GROUP_ROSTER_UPDATE")
			Mock.nameplates.Add(1, person("Jaina"))
			settle()
			empty(owner)
			for _, other in ipairs({ plate(1), TargetFrame, CompactPartyFrameMember1 }) do
				if other ~= owner then truthy(badge(other).global, "the others stay") end
			end
			set("show." .. surface, true)
			settle()
			truthy(badge(owner).global, surface)
		end
	end)

	it("size, position and opacity", function()
		scene()
		set("size", 1.5)
		set("position", "left")
		set("opacity", 0.5)
		settle()
		local b = badge(plate(1))
		eq(b.icons[1]:GetWidth(), 36)
		deepEq({ b.frame:GetPoint(1) }, { "RIGHT", plate(1), "LEFT", -2, 0 })
		eq(b.frame:GetNumPoints(), 1)
		eq(b.frame:GetAlpha(), 0.5)
		eq(badge(TargetFrame).icons[1]:GetWidth(), 30)
		eq(badge(CompactPartyFrameMember1).global, "rank_gold_iii", "24 points take the large picture")
		set("position", "right")
		settle()
		eq(badge(plate(1)).frame:GetPoint(1), "LEFT")
	end)

	it("a change in combat waits where the game protects", function()
		scene()
		Mock.SetCombat(true)
		set("size", 1.5)
		settle()
		eq(badge(plate(1)).icons[1]:GetWidth(), 36)
		eq(badge(TargetFrame).icons[1]:GetWidth(), 20)
		set("show.target", false)
		settle()
		empty(TargetFrame)
		Mock.SetCombat(false)
		set("show.target", true)
		settle()
		eq(badge(TargetFrame).icons[1]:GetWidth(), 30)
		deepEq(Mock.protected.violations, {})
	end)

	it("high contrast changes the pictures", function()
		scene()
		truthy(NS.Config:Set("account.settings.highContrast", true))
		settle()
		shows(plate(1), "rank_gold_iii_hc", "rank_diamond_iv_hc", "cat_del_16_hc")
		eq(badge(CompactPartyFrameMember1).global, "rank_gold_iii_16_hc")
	end)

	it("the debug report counts the work", function()
		scene()
		eq(NS.Overlay.stats.made, 3)
		eq(NS.Overlay.stats.refused, 0)
	end)
end)

describe("a client that says less", function()
	on()

	it("without an answer about the fight, or about the frames, has no badge on them", function()
		Mock.gameFrames.Portraits()
		heard("Jaina", 38)
		InCombatLockdown = nil
		Mock.units.Set("target", person("Jaina"))
		Mock.Fire("PLAYER_TARGET_CHANGED")
		settle()
		eq(NS.Overlay.stats.made, 0)
	end)

	it("that makes no frame is asked once for each", function()
		heard("Jaina", 38)
		local real = CreateFrame
		CreateFrame = function(kind, name, parent, ...)
			if parent == Mock.nameplates.Frame(1) and parent then error("no") end
			return real(kind, name, parent, ...)
		end
		Mock.nameplates.Set{ person("Jaina") }
		Mock.nameplates.Add(1, person("Jaina"))
		CreateFrame = real
		eq(NS.Overlay.stats.refused, 1)
		eq(NS.Overlay.stats.made, 0)
	end)
end)

describe("with the switch badges off", function()
	before_boot(function(M)
		config(M)
		M.features = { badges = false, network = false }
	end)

	it("there is no event, no hook and no frame", function()
		for _, event in ipairs({ "NAME_PLATE_UNIT_REMOVED", "PLAYER_FOCUS_CHANGED", "UNIT_NAME_UPDATE" }) do
			for _, frame in ipairs(Mock.frames) do falsy(frame._events[event], event) end
		end
		Mock.gameFrames.Portraits()
		Mock.gameFrames.Group{ party = 5 }
		Mock.nameplates.Set{ person("Jaina") }
		Mock.units.Set("target", person("Jaina"))
		Mock.Fire("PLAYER_TARGET_CHANGED")
		group(false, { "Jaina" })
		settle()
		falsy(Mock.secureHooks[CompactUnitFrame_SetUnit])
		eq(NS.Overlay.stats.made, 0)
		Mock.gameFrames.Party()
		group(false, { "Jaina" })
		Mock.Fire("GROUP_ROSTER_UPDATE")
		settle()
		eq(NS.Overlay.stats.made, 0)
		isNil(AzerothPrestigeDB.settings.badge)
	end)
end)
