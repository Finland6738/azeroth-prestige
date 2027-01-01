-- A character from nothing, with an activity of every tracker that is on and with the switches of the package: quests,
-- standings, discoveries, flight paths, a secret, professions, a dungeon with a /reload in the middle, a raid, a second
-- character of the account, a logout.
local function setup(M)
	M.player.level = 30
	M.professions[1] = { skillLine = 9171, rank = 1, max = 300 }
	M.reputation.Set({ { factionID = 69, standing = 2900, reaction = 4 } })
end

play.scene("a newcomer", setup, function()
	play.step("the first minute: the welcome")
	Mock.Advance(40)

	play.step("quests")
	play.quest(812)
	play.quest(90812, { l = 45 })
	play.quest(814, { l = 32, elite = true })
	for _ = 1, 3 do
		play.quest(90813, { l = 30, frequency = 1 })
		Mock.Advance(30)
	end
	play.quest(90810, { l = 28 })
	play.quest(90811, { l = 29 })
	play.accept(815)
	play.abandon(815)
	Mock.Advance(5)

	play.step("standings")
	Mock.reputation.Gain(69, 300, 5)
	Mock.Advance(5)
	Mock.reputation.Gain(69, 6000, 6)
	Mock.Advance(5)

	play.step("discoveries")
	play.discover(90362, 9411)
	play.discover(90363, 9411)
	play.discover(90370, 9412)
	play.discover(90401, 9421)

	play.step("flight paths")
	Mock.taxi.nodes[9414] = { { nodeID = 23, state = 1 }, { nodeID = 24, state = 2 } }
	Mock.OpenTaxi(9414)
	Mock.Advance(6)
	Mock.LearnTaxi(9414, 24)
	Mock.taxi.nodes[9414] = { { nodeID = 23, state = 1 }, { nodeID = 24, state = 1 } }
	Mock.OpenTaxi(9414)
	Mock.Advance(6)

	play.step("a secret")
	play.stand(9411, 0.4512 + 100 / 3200, 0.3301)
	Mock.Fire("ZONE_CHANGED")
	Mock.Advance(12)
	play.stand(9411, 0.4512 + 5 / 3200, 0.3301)
	Mock.Advance(12)

	play.step("professions")
	Mock.SkillUp(1, 2)
	Mock.Advance(3)
	Mock.SkillUp(1, 75)
	Mock.Advance(3)
	Mock.OpenTradeSkill(9171, { [92329] = true, [97187] = false })
	Mock.Advance(3)
	Mock.CloseTradeSkill()
	Mock.LearnRecipe(97187)
	Mock.Advance(1)
	for i = 1, 12 do
		Mock.Cast(i % 3 == 0 and 97187 or 92329, ("Cast-3-3782-0-1-92329-%010d"):format(i))
		Mock.Advance(2)
	end
	play.saved()

	play.step("a dungeon")
	play.enter(play.DUNGEON)
	play.party(30, 31, 29, 30)
	play.pull(90011, true)
	for _ = 1, 5 do play.pull(90012, false) end
	play.pull(90012, true)
	play.reload()
	Mock.Advance(5)
	play.pull(90013, true)
	play.pull(90016, true)
	play.pull(90014, true)
	Mock.SetAFK(true)
	play.pull(90015, true)
	Mock.SetAFK(false)
	play.pull(90015, true)
	play.leave()
	Mock.group.Leave()
	Mock.Advance(10)
	play.state()

	play.relog(20 * 3600)
	Mock.Advance(30)
	play.step("the dungeon again, and a raid at level 60")
	play.enter(play.DUNGEON)
	for _, id in ipairs({ 90011, 90012, 90013, 90014, 90015 }) do play.pull(id, true) end
	play.leave()
	Mock.player.level = 60
	Mock.Fire("PLAYER_LEVEL_UP", 60)
	play.enter(play.RAID)
	play.pull(90021, true)
	play.pull(90022, true)
	Mock.lockouts[1] = { instanceID = play.RAID, lockoutID = 777, difficultyID = 9, done = { [90021] = true, [90022] = true } }
	Mock.Fire("UPDATE_INSTANCE_INFO")
	play.leave()
	play.commands({ "/azp stats", "/azp stats delver", "/azp debug" })
	play.state()

	play.step("another character of the account")
	Mock.Relog(3600, function()
		Mock.player.name, Mock.player.guid, Mock.player.level = "Second", "Player-1-0000A002", 12
		for id in pairs(Mock.completed) do Mock.completed[id] = nil end
	end)
	Mock.Advance(40)
	play.quest(816, { l = 12 })
	play.finish()
end)
