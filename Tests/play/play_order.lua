-- The same things done in another order, and the same things with the client's events in another order.
local done = {
	function() play.quest(812) end,
	function() play.quest(90812, { l = 30 }) end,
	function() play.quest(90810, { l = 30 }) end,
	function() play.discover(90362, 9411) end,
	function() play.discover(90363, 9411) end,
	function()
		Mock.taxi.nodes[9414] = { { nodeID = 23, state = 1 } }
		Mock.OpenTaxi(9414)
		Mock.Advance(6)
	end,
	function()
		Mock.SkillUp(1, 50)
		Mock.Advance(2)
	end,
	function()
		Mock.LearnRecipe(92329)
		Mock.Cast(92329, "Cast-3-3782-0-1-92329-0000000001")
		Mock.Advance(2)
	end,
	function()
		Mock.reputation.Gain(69, 300, 5)
		Mock.Advance(5)
	end,
	function()
		play.enter(play.DUNGEON)
		play.pull(90011, true)
		play.pull(90012, true)
		play.leave()
	end,
}

local function setup(M)
	M.player.level = 50
	M.professions[1] = { skillLine = 9171, rank = 1, max = 300 }
	M.reputation.Set({ { factionID = 69, standing = 2900, reaction = 4 } })
end

local orders = { forward = {}, backward = {}, shuffled = { 7, 3, 10, 1, 9, 5, 2, 8, 6, 4 } }
for i = 1, #done do orders.forward[i], orders.backward[i] = i, #done + 1 - i end

for _, name in ipairs({ "forward", "backward", "shuffled" }) do
	play.scene(name, setup, function()
		Mock.Advance(20)
		for _, i in ipairs(orders[name]) do
			play.step("activity " .. i)
			done[i]()
		end
		play.finish()
	end)
end

play.scene("the client's events in another order", setup, function()
	Mock.Advance(20)
	play.step("the quest leaves the log before its turn-in")
	play.accept(812)
	Mock.quests.Remove(812)
	Mock.Fire("QUEST_REMOVED", 812, false)
	Mock.Advance(1)
	Mock.TurnIn(812, 100, 0)
	Mock.Advance(3)
	play.step("a turn-in seen twice")
	Mock.Fire("QUEST_TURNED_IN", 812, 100, 0)
	Mock.Advance(2)
	play.step("the message of an area before the map knows it")
	play.stand(9411, 0.5, 0.5, {})
	Mock.Fire("UI_INFO_MESSAGE", 901, "Discovered: Somewhere")
	Mock.Advance(1)
	Mock.map.explored[9411] = { 90362 }
	Mock.Advance(4)
	play.step("the end of a fight before the login of its instance")
	Mock.StartEncounter(90011)
	play.enter(play.DUNGEON)
	Mock.StepClock(60)
	Mock.EndEncounter(true)
	Mock.Advance(2)
	play.step("the end of a fight with no start")
	Mock.Fire("ENCOUNTER_END", 90012, "Second", 1, 5, 1)
	Mock.Advance(2)
	play.step("two starts and two ends")
	Mock.StartEncounter(90013)
	Mock.StepClock(30)
	Mock.StartEncounter(90013)
	Mock.StepClock(30)
	Mock.Fire("ENCOUNTER_END", 90013, "Third", 1, 5, 1)
	Mock.Fire("ENCOUNTER_END", 90013, "Third", 1, 5, 1)
	Mock.Advance(2)
	play.step("the group arrives after the boss, in a fight")
	Mock.SetCombat(true)
	Mock.StartEncounter(90014)
	Mock.StepClock(60)
	Mock.EndEncounter(true)
	play.party(50, 51)
	Mock.SetCombat(false)
	Mock.Advance(5)
	play.step("a craft of a recipe not known, then learned")
	Mock.Cast(97187, "Cast-3-3782-0-1-97187-0000000001")
	Mock.Advance(1)
	Mock.LearnRecipe(97187)
	Mock.Advance(2)
	play.finish()
end)
