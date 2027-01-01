-- Mock client, part 7l: the guild roster and the list of friends. New in Azeroth Prestige (M4.4).
--
-- Imitates: GetNumGuildMembers, GetGuildRosterInfo (the name only), C_GuildInfo.GuildRoster, C_FriendList.GetNumFriends,
-- C_FriendList.GetFriendInfoByIndex (the name only). Dump: globals and the systems GuildInfo and FriendList.
-- What only the game can say 🔍: the form of the names, and whether the members who are offline are listed.
--
-- Configure (kept across Mock.Reload), with Mock.player.guild set:
--   Mock.social.guild = { "Jaina-Stormrage", ... }      the members
--   Mock.social.late = seconds                          the client has the list only so long after GuildRoster() was called
--   Mock.social.friends = { "Thrall-Stormrage", ... }
--   Mock.social.asked                                   how often GuildRoster() was called
local Mock = ...
local W = Mock.world

W.social = W.social or { guild = {}, friends = {}, asked = 0 }
local social = W.social
Mock.social = social

local function listed()
	return Mock.player.guild ~= nil and (not social.late or social.ready ~= nil and GetTime() >= social.ready)
end

function GetNumGuildMembers()
	local n = listed() and #social.guild or 0
	return n, n, n
end
function GetGuildRosterInfo(i) return listed() and social.guild[i] or nil end

C_GuildInfo = C_GuildInfo or {}
function C_GuildInfo.GuildRoster()
	social.asked = social.asked + 1
	if social.late and not social.ready then social.ready = GetTime() + social.late end
end

C_FriendList = C_FriendList or {}
function C_FriendList.GetNumFriends() return #social.friends end
function C_FriendList.GetFriendInfoByIndex(i)
	return social.friends[i] and { name = social.friends[i], connected = false } or nil
end
