-- HiddenChannel: the name of our hidden channel, for who has to leave its messages alone (SPEC-01 §9.7.17, S.3). Lua 5.1.
-- New in Azeroth Prestige.
--
--   HiddenChannel.Tell(fn)      who owns the channel (Network/Discovery.lua) says how its name is read
--   HiddenChannel.Name()        the name without the number at its end; false when this build has no channel
local _, ns = ...
local HiddenChannel = {}
ns.HiddenChannel, ns.modules = HiddenChannel, ns.modules or {}
ns.modules.HiddenChannel = HiddenChannel

local read

function HiddenChannel.Tell(fn) read = fn end

function HiddenChannel.Name() return read and read() or false end
