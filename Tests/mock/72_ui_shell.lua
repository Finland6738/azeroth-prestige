-- Mock client, part 7c: the pointer and the AddOn Compartment. New in Azeroth Prestige (step M3.4).
--
-- Imitates: GetCursorPosition (api.json global) and AddonCompartmentFrame:RegisterAddon (a FrameXML frame of the
-- minimap, not in the dump). Mock.cursor = { x, y } sets where the pointer is, in screen pixels; Mock.compartment is
-- the list of the entries the addon registered (empty at every boot, as in the client).
local Mock = ...

Mock.cursor = { 0, 0 }
function GetCursorPosition() return Mock.cursor[1], Mock.cursor[2] end

Mock.compartment = {}
AddonCompartmentFrame = {}
function AddonCompartmentFrame:RegisterAddon(info)
	Mock.compartment[#Mock.compartment + 1] = info
end
