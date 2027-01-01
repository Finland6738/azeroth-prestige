-- Core/Hash.lua (M1.8, SPEC-01 §9.7.12): SHA-256 against the FIPS 180-2 examples and the padding boundaries, the short
-- digest of the eventId and the fast hash of the network digests. Adapted from Azeroth Accord (Tests/test_hash.lua),
-- same owner, GPL-3.0 (ADR 0013); the HMAC cases are left out with HMAC. The expected values come from the standards
-- and were checked with Python's hashlib.
local function H() return NS.Hash end
local function rangeBytes(from, to)
	local out = {}
	for i = from, to do out[#out + 1] = string.char(i) end
	return table.concat(out)
end

describe("SHA-256", function()
	local VECTORS = {
		{ "", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" },
		{ "abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" },
		{ "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1" },
		{ "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu",
			"cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1" },
		{ "The quick brown fox jumps over the lazy dog", "d7a8fbb307d7809469ca9abcb0082e4f8d5651e46d3cdb762d02d0bf37c9e592" },
	}

	it("matches the standard examples", function()
		for _, v in ipairs(VECTORS) do eq(H().SHA256Hex(v[1]), v[2], v[1]) end
	end)

	it("pads correctly around the block boundaries", function()
		local BOUNDARIES = {
			[55] = "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318",
			[56] = "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a",
			[63] = "7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34",
			[64] = "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb",
			[65] = "635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0",
			[119] = "31eba51c313a5c08226adf18d4a359cfdfd8d2e816b13f4af952f7ea6584dcfb",
			[120] = "2f3d335432c70b580af0e8e1b3674a7c020d683aa5f73aaaedfdc55af904c21c",
			[1000] = "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3",
		}
		for n, hex in pairs(BOUNDARIES) do eq(H().SHA256Hex(("a"):rep(n)), hex, n .. " bytes") end
	end)

	it("handles every byte value", function()
		eq(H().SHA256Hex(rangeBytes(0, 255)), "40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880")
	end)

	it("returns 32 raw bytes, and the short digest of the eventId", function()
		local d = H().SHA256("abc")
		eq(#d, 32)
		eq(d:byte(1), 0xba)
		eq(H().Short("abc"), "ba7816bf")
		eq(H().Short("abc", 16), "ba7816bf8f01cfea", "16 hex characters = 64 bits (SPEC-04 §10.5)")
		eq(H().ToHex(string.char(0, 15, 255)), "000fff")
		eq(H().SHA256Hex(12), H().SHA256Hex("12"), "a number is hashed as its text")
	end)

	it("works with the bit library of WoW Forever, which has no ror, and with LuaBitOp, which has one", function()
		isNil(bit.ror, "the mock's bit is the one of WoW Forever")
		local forever = H().SHA256Hex("abc")
		eq(forever, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
		eq(H().SHA256Hex(""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
		Mock.LuaBitOp()
		notNil(bit.ror)
		eq(H().SHA256Hex("abc"), forever, "the same digest with the client's ror")
		eq(H().SHA256Hex(string.rep("a", 1000)), (function() bit.ror = nil; return H().SHA256Hex(string.rep("a", 1000)) end)())
	end)

	it("rotates right with plain arithmetic like bit.ror", function()
		local R = H().RorArith
		eq(R(1, 1), 2147483648)
		eq(R(0x80000000, 31), 1)
		eq(R(0x12345678, 8), 0x78123456)
		eq(R(4294967295, 7), 4294967295)
		eq(R(0, 13), 0)
	end)

	it("an event gets its eventId on WoW Forever (no NO_HASH, seen in game)", function()
		notNil(NS.Ledger.EventId("Testchar-Ashgrove-Forever", "ART_SKILL", "sk:165:48", 1764115200))
	end)

	it("fails one call, never the addon, when the client has no bit library", function()
		bit = nil
		local d, err = H().SHA256("abc")
		isNil(d)
		contains(err, "bit")
		isNil(H().SHA256Hex("abc"))
		isNil(H().Short("abc"))
		eq(H().Fast("abc"), 193485963, "the fast hash needs no bit library")
	end)

	it("keeps only what M1 needs: no HMAC, no random bytes (SPEC-01 §9.7.12)", function()
		isNil(H().HMAC)
		isNil(H().RandomBytes)
		isNil(H().Stir)
	end)
end)

describe("Hash.Fast", function()
	it("is the djb2-style hash modulo the largest prime below 2^32", function()
		eq(H().Fast(""), 5381)
		eq(H().Fast("abc"), 193485963)
		eq(H().Fast("The quick brown fox jumps over the lazy dog"), 1035011994)
		eq(H().Fast(" jumps over the lazy dog", H().Fast("The quick brown fox")), 1035011994, "a text in two parts")
	end)

	it("stays a whole number below 2^32 for long texts, and depends on every byte", function()
		local long = ("xyz"):rep(5000)
		local h = H().Fast(long)
		truthy(h >= 0 and h < 4294967296 and h == math.floor(h))
		ne(H().Fast(long .. "a"), h)
		ne(H().Fast("ab"), H().Fast("ba"))
	end)
end)
