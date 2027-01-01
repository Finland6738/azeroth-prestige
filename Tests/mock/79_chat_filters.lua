-- Mock client, part 7p: the chat filters of the game. New in Azeroth Prestige (M4.10).
--
-- Imitates: ChatFrameUtil.AddMessageEventFilter and the older ChatFrame_AddMessageEventFilter, and how a chat window
-- asks the filters before it shows a message. Dump: neither is in api.json (FrameXML), so all of it is an assumption to
-- verify in game (probe check V12): a filter gets the chat window, the event and its arguments, and answers true to
-- drop the message, or, with a second result, new arguments, which REPLACE all of them (those left out are lost).
--
--   Mock.chatFilters.list                 { [event] = { fn, ... } } in the order they were added
--   Mock.chatFilters.Add(event, fn)       as the game's
--   Mock.chatFilters.Show(event, ...)     one chat window shows the message: { n, ... } the arguments it would write,
--                                         or nil when a filter drops it. Call it once for each window.
local Mock = ...

local filters = {}
local function add(event, fn)
	filters[event] = filters[event] or {}
	for _, other in ipairs(filters[event]) do
		if other == fn then return end   -- as the game: the same function is added once
	end
	table.insert(filters[event], fn)
end

ChatFrameUtil = { AddMessageEventFilter = add }
ChatFrame_AddMessageEventFilter = add

local function pack(...) return { n = select("#", ...), ... } end

Mock.chatFilters = {
	list = filters,
	Add = add,
	Show = function(event, ...)
		local args = pack(...)
		for _, fn in ipairs(filters[event] or {}) do
			local result = pack(fn(DEFAULT_CHAT_FRAME, event, unpack(args, 1, args.n)))
			if result[1] then return nil end
			if result[2] then args = pack(unpack(result, 2, result.n)) end
		end
		return args
	end,
}
