-- Core/Values.lua and Core/Clock.lua (step S.2, SPEC-01 §9.7): the helpers that were copied from file to file, on the
-- awkward inputs. Where two helpers look alike, the inputs that tell them apart are here.
local function V() return NS.Values end
local function C() return NS.Clock end

local NAN, INF = 0 / 0, 1 / 0

-- The inputs that are not a finite number.
local function junk()
	return { { NAN, "NaN" }, { INF, "inf" }, { -INF, "-inf" }, { "1", "a number as text" }, { true, "true" },
		{ false, "false" }, { {}, "a table" } }
end

describe("finite numbers and whole numbers", function()
	it("Finite takes a negative number and a fraction, and nothing that is not a number", function()
		for _, v in ipairs({ 0, -0, 1, -1, 1.5, -2.5, 2 ^ 60 }) do eq(V().Finite(v), true, tostring(v)) end
		for _, case in ipairs(junk()) do eq(V().Finite(case[1]), false, case[2]) end
		eq(V().Finite(nil), false)
	end)

	it("IsEpoch is a whole number from 0", function()
		for _, v in ipairs({ 0, 1, 1800000000 }) do eq(V().IsEpoch(v), true, tostring(v)) end
		for _, v in ipairs({ -1, 0.5 }) do eq(V().IsEpoch(v), false, tostring(v)) end
		for _, case in ipairs(junk()) do eq(V().IsEpoch(case[1]), false, case[2]) end
		eq(V().IsEpoch(nil), false)
	end)

	it("WholeOrNil gives the number back from 0, PositiveWholeOrNil from 1", function()
		eq(V().WholeOrNil(0), 0)
		eq(V().WholeOrNil(7), 7)
		isNil(V().PositiveWholeOrNil(0))
		eq(V().PositiveWholeOrNil(1), 1)
		for _, fn in ipairs({ V().WholeOrNil, V().PositiveWholeOrNil }) do
			for _, v in ipairs({ -1, 1.5 }) do isNil(fn(v), tostring(v)) end
			for _, case in ipairs(junk()) do isNil(fn(case[1]), case[2]) end
			isNil(fn(nil))
		end
	end)

	it("the two that refuse a secret value say nil, the two that do not look raise", function()
		isNil(V().WholeOrNil(Mock.Secret(5)))
		isNil(V().PositiveWholeOrNil(Mock.Secret(5)))
		isNil(V().WholeOrNil(Mock.Secret("x")))
		raises(function() return V().Finite(Mock.Secret(5)) end)
		raises(function() return V().IsEpoch(Mock.Secret(5)) end)
	end)
end)

describe("copies and keys", function()
	it("Copy is deep in the values and leaves the keys", function()
		local key = { "k" }
		local inner = { n = 1 }
		local from = { a = inner, b = inner, [key] = true }
		local to = V().Copy(from)
		deepEq(to.a, { n = 1 })
		ne(to.a, inner)
		ne(to.a, to.b, "a table met twice is copied twice")
		eq(to[key], true, "the key is the same table")
		eq(V().Copy(nil), nil)
		eq(V().Copy("x"), "x")
		eq(V().Copy(false), false)
	end)

	it("Copy overflows on a table that holds itself, Config.Copy does not", function()
		local loop = {}
		loop.self = loop
		raises(function() return V().Copy(loop) end)
		local to = NS.Config.Copy(loop)
		eq(to.self, to)
		ne(to, loop)
	end)

	it("SortedKeys gives a new list in order and raises on keys that cannot be compared", function()
		deepEq(V().SortedKeys({ b = 1, a = 2, c = 3 }), { "a", "b", "c" })
		deepEq(V().SortedKeys({ [3] = true, [-1] = true, [1.5] = true }), { -1, 1.5, 3 })
		deepEq(V().SortedKeys({}), {})
		raises(function() return V().SortedKeys({ 1, a = 2 }) end)
		raises(function() return V().SortedKeys(nil) end)
	end)
end)

describe("SortedKeysInPieces", function()
	it("gives the keys in order whatever the piece, and pauses after each", function()
		local t = {}
		for i = 1, 257 do t["k" .. i * 7919 % 1000] = true end
		local want = V().SortedKeys(t)
		for _, piece in ipairs({ 1, 2, 10, 256, 257, 1000 }) do
			local pauses = 0
			deepEq(V().SortedKeysInPieces(t, piece, function() pauses = pauses + 1 end), want, "pieces of " .. piece)
			truthy(pauses >= math.ceil(257 / piece), "pieces of " .. piece)
		end
		deepEq(V().SortedKeysInPieces({}, 10, function() end), {})
	end)

	it("stops when the pause says so, whenever that is", function()
		local t = {}
		for i = 1, 50 do t["k" .. i] = true end
		for stop = 1, 20 do
			local pauses = 0
			local keys = V().SortedKeysInPieces(t, 10, function() pauses = pauses + 1 return pauses == stop end)
			eq(keys == nil, pauses >= stop, "stopped at " .. stop)
			truthy(pauses <= stop)
		end
	end)
end)

describe("counting", function()
	it("Entries raises on what is not a table, EntriesOrZero says 0", function()
		eq(V().Entries({ 1, 2, a = 3 }), 3)
		eq(V().EntriesOrZero({ 1, 2, a = 3 }), 3)
		eq(V().Entries({}), 0)
		for _, v in ipairs({ 5, "text", true }) do
			raises(function() return V().Entries(v) end)
			eq(V().EntriesOrZero(v), 0, tostring(v))
		end
		raises(function() return V().Entries(nil) end)
		eq(V().EntriesOrZero(nil), 0)
	end)

	it("Tally counts one more, Tallies writes the counters in order", function()
		local list = {}
		V().Tally(list, "b")
		V().Tally(list, "b")
		V().Tally(list, "a")
		deepEq(list, { a = 1, b = 2 })
		raises(function() V().Tally(list, nil) end)
		raises(function() V().Tally(list, NAN) end)
		eq(V().Tallies(list), "a 1, b 2")
		eq(V().Tallies({}), "none")
		eq(V().Tallies({ a = 1.5, b = -2 }), "a 1, b -2", "%d cuts the fraction")
		eq(NS.Net.Counts, V().Tallies)
	end)

	it("Subtable keeps a table and replaces anything else", function()
		local kept = { 1 }
		local t = { kept = kept, text = "x", no = false }
		eq(V().Subtable(t, "kept"), kept)
		for _, name in ipairs({ "text", "no", "missing" }) do
			local made = V().Subtable(t, name)
			eq(made, t[name], name)
			deepEq(made, {}, name)
		end
	end)
end)

describe("paths", function()
	it("PathParts gives the parts in a new list and skips the empty ones", function()
		deepEq(V().PathParts("char.settings.window"), { "char", "settings", "window" })
		deepEq(V().PathParts("one"), { "one" })
		deepEq(V().PathParts(".a..b."), { "a", "b" })
		deepEq(V().PathParts(""), {})
		deepEq(V().PathParts(nil), { "nil" }, "as text")
		ne(V().PathParts("a.b"), V().PathParts("a.b"))
	end)

	it("ParentOf gives the table above and the last part, nil where there is no table, and makes nothing", function()
		local root = { settings = { cel = { skip = true }, theme = "x" } }
		local parts = V().PathParts("account.settings.cel.skip")
		local parent, key = V().ParentOf(root, parts, 2)
		eq(parent, root.settings.cel)
		eq(key, "skip")
		parent, key = V().ParentOf(root, { "account", "settings" }, 2)
		eq(parent, root, "a part below the root")
		eq(key, "settings")
		isNil((V().ParentOf(root, V().PathParts("account.settings.theme.x"), 2)), "a text on the way")
		isNil((V().ParentOf(root, V().PathParts("account.settings.net.channel"), 2)), "a missing table on the way")
		deepEq(root, { settings = { cel = { skip = true }, theme = "x" } })
	end)
end)

describe("the time", function()
	it("is read through Compat at every call", function()
		local Time = NS.Compat.Time
		local server, monotonic, precise = Time.Server, Time.Monotonic, Time.Precise
		Time.Server = function() return 100.5 end
		Time.Monotonic = function() return 7 end
		Time.Precise = function() return 7000 end
		eq(C().Server(), 100.5)
		eq(C().Epoch(), 0, "a fraction is not a date")
		eq(C().Steady(), 7)
		eq(C().Precise(), 7000)
		Time.Server = function() return 100 end
		Time.Monotonic = function() return nil end
		eq(C().Epoch(), 100)
		eq(C().Steady(), 100, "without the monotonic clock, the server's")
		for _, v in ipairs({ -1, INF, NAN }) do
			Time.Server = function() return v end
			eq(C().Epoch(), 0, tostring(v))
		end
		Time.Server = function() return nil end
		eq(C().Epoch(), 0)
		isNil(C().Server())
		Time.Server, Time.Monotonic, Time.Precise = server, monotonic, precise
	end)

	it("Epoch says 0 without Compat", function()
		local Compat = NS.Compat
		NS.Compat = nil
		local t = C().Epoch()
		NS.Compat = Compat
		eq(t, 0)
	end)
end)
