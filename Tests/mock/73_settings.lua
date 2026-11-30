-- Mock client, part 7d: the game's Settings window. New in Azeroth Prestige (step M3.7).
--
-- Imitates the two functions of the FrameXML `Settings` table the addon uses (not in the dump): a canvas category is
-- made around a frame and added to the AddOns list. Mock.settingsCategories is the list of the added ones (empty at
-- every boot, as in the client); showing a category's frame is up to the test (frame:Show()).
local Mock = ...

Mock.settingsCategories = {}
Settings = {}
function Settings.RegisterCanvasLayoutCategory(frame, name)
	return { frame = frame, name = name }
end
function Settings.RegisterAddOnCategory(category)
	Mock.settingsCategories[#Mock.settingsCategories + 1] = category
end
