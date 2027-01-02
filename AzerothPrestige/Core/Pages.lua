-- Pages: who wants a page opened asks for it by its id, without knowing the window (SPEC-01 §9.7.17, S.3). Lua 5.1. New in
-- Azeroth Prestige.
--
--   Pages.Add(id, can, open)      the window says that it has a page; a second call with the same id replaces the first.
--                                 can(key) -> true while the page can open now; open(key) opens it
--   Pages.Can(id, key) -> bool    asked beforehand, where a page that cannot open must not be offered
--   Pages.Ask(id, key) -> bool    opens it: true, or false when nobody has that page or it cannot open now
--
-- The ids in use, all registered in UI/:
--   "window"    the whole window on the page open last; the same question closes it when it is open
--   "profile"   the Profile tab, as it is
--   "player"    the page of the player `key`: our own profile for the character playing, which takes the place of the page
--               of another player
--
-- It holds no page, no frame and no state of the window. An error of a page is not caught here: it goes where it went.
local _, ns = ...
local Pages = {}
ns.Pages, ns.modules = Pages, ns.modules or {}
ns.modules.Pages = Pages

local type = type
local pages = {}   -- [id] = { can, open }

function Pages.Add(id, can, open)
	if type(id) ~= "string" or type(can) ~= "function" or type(open) ~= "function" then return false, "BAD_PAGE" end
	pages[id] = { can = can, open = open }
	return true
end

function Pages.Can(id, key)
	local page = id ~= nil and pages[id]
	return page and page.can(key) == true or false
end

function Pages.Ask(id, key)
	if not Pages.Can(id, key) then return false end
	pages[id].open(key)
	return true
end
