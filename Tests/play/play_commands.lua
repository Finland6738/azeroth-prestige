-- Every /azp command, with its right and wrong arguments, in English and in Italian, in a development build and in a
-- release, and with the switch of the network on.
local ALL = { "/azp", "/azp help", "/azp stats", "/azp stats delver", "/azp stats PAT", "/azp stats nothing", "/azp stats del x",
	"/azp debug", "/azp sim", "/azp sim ADV_QUEST 3", "/azp sim del_boss", "/azp sim VAN_DUEL_WIN 2", "/azp sim NO_RULE", "/azp sim ADV_QUEST 51",
	"/azp stats adventurer", "/azp where", "/azp where x", "/azp export", "/azp export cancel", "/azp export content nothing",
	"/azp privacy", "/azp settings", "/azp about", "/azp nothing", "/azp |cffff0000x", "/prestige", "/prestige stats", "/azp sim clear",
	"/azp sim clear x" }

local function all()
	Mock.Advance(20)
	play.stand(9411, 0.25, 0.75, { 90362 })
	play.quest(812)
	play.commands(ALL)
	play.step("the export of the content")
	for _, part in ipairs({ "encounters", "zones", "recipes", "observed" }) do
		Mock.Slash("/azp export content " .. part)
		Mock.Advance(5)
	end
	play.commands({ "/azp debug" })
	play.finish()
end

play.scene("English, a development build", function() end, all)
play.scene("Italian, with the network", function(M)
	M.player.locale = "itIT"
	M.features = { network = true }
	M.player.realm, M.player.surname = "", "Ashgrove"
end, all)
play.scene("a release", function() end, function()
	NS.Config.DEV = false
	all()
end)
