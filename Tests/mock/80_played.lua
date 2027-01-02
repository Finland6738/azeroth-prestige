-- Mock client, part 7q: the time played. New in Azeroth Prestige (D-66).
--
-- Imitates: RequestTimePlayed, its event TIME_PLAYED_MSG(total, this level) and the line the chat window prints for it
-- (FrameXML, an assumption: the window listens to the event itself). Dump: systems PlayerScript and SystemInfo.
--
--   Mock.played.total    seconds played at the last login; the time in the game is added at the logout
--   Mock.played.delay    seconds before the answer comes (1)
--   Mock.played.answers  false: the server never answers
--   Mock.played.asked    how many times this session asked
-- Kept across Mock.Reload and Mock.Relog, as the game's; a new character sets total = 0.
local Mock = ...
local W, clock = Mock.world, Mock.clock

W.played = W.played or { total = 360000, delay = 1, answers = true }
local played = W.played
Mock.played = played
played.since, played.asked = clock.now, 0

function Mock.PlayedNow() return math.floor(played.total + clock.now - played.since) end

function RequestTimePlayed()
	played.asked = played.asked + 1
	if not played.answers then return end
	C_Timer.After(played.delay, function() Mock.Fire("TIME_PLAYED_MSG", Mock.PlayedNow(), 60) end)
end

ChatFrame1:RegisterEvent("TIME_PLAYED_MSG")
ChatFrame1:HookScript("OnEvent", function(self, event, total)
	if event == "TIME_PLAYED_MSG" then self:AddMessage("Total time played: " .. tostring(total)) end
end)

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function()
	played.total, played.since = Mock.PlayedNow(), clock.now
end)
