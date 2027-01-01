-- A character that played before the addon, on an Italian client: the import of the past, a /reload in the middle of it, and
-- what the client answers only later.
play.scene("a veteran", function(M)
	M.player.locale, M.player.level = "itIT", 60
	for _, q in ipairs({ 90700, 90701, 90812, 90813, 90702, 90810, 90811 }) do M.completed[q] = true end
	for q = 91000, 91150 do
		M.completed[q] = true
		if q % 3 > 0 then M.questData[q] = { l = 10 + q % 50, elite = q % 7 == 0 } end
	end
	M.questData[90700] = { l = 20 }
	M.questData[90701] = { l = 40, elite = true }
	M.questData[90702] = { l = 30, repeatable = true }
	M.reputation.Set({ { factionID = 69, standing = 9000, reaction = 6 }, { factionID = 72, standing = 100, reaction = 4 },
		{ factionID = 73, standing = 42000, reaction = 8 } })
	M.professions[1] = { skillLine = 9171, rank = 225, max = 300 }
	M.professions[3] = { skillLine = 9185, rank = 60, max = 300 }
	M.taxi.known[9414] = { 9501, 9502 }
	M.map.explored[9411] = { 90362, 90363 }
	M.map.explored[9412] = { 90370 }
	M.pvp.hk = 1234
end, function()
	play.step("the import starts")
	Mock.Advance(15.2)
	play.reload()
	Mock.Advance(40)
	play.state()
	play.step("answers that come late")
	for _, q in ipairs({ unpack(Mock.questLoads or {}) }) do Mock.LoadQuest(q, { l = 33 }) end
	Mock.OpenTradeSkill(9171, { [92329] = true, [97187] = true })
	Mock.Advance(10)
	Mock.CloseTradeSkill()
	Mock.taxi.nodes[9414] = { { nodeID = 9501, state = 1 }, { nodeID = 9503, state = 1 } }
	Mock.OpenTaxi(9414)
	Mock.Advance(60)
	play.commands({ "/azp stats", "/azp stats adventurer", "/azp debug" })
	play.relog(86400)
	Mock.Advance(40)
	play.quest(90702)
	play.finish()
end)
