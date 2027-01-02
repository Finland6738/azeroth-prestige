-- Compat, Deflate and Base64 (SPEC-01 §9.7.5), for the long texts of the export (SPEC-04 §10.9.1). A part of the door to the
-- game: see Common.lua. The game's own JSON functions are not used (ADR 0024).
local _, ns = ...
local Compat = ns.Compat
local tools = Compat.tools
local api, call, str = tools.api, tools.call, tools.str

api(360, {
	{ id = "Encoding.Pack", path = "C_EncodingUtil.CompressString", note = "Deflate, when no method is given 🔍" },
	{ id = "Encoding.Pack", path = "C_EncodingUtil.EncodeBase64", note = "the standard alphabet 🔍" },
	{ id = "Encoding.Unpack", path = "C_EncodingUtil.DecodeBase64", note = "raises on a broken text? 🔍" },
	{ id = "Encoding.Unpack", path = "C_EncodingUtil.DecompressString", note = "raises on a broken text? 🔍" },
})

Compat.Encoding = {}

-- The first result of a call when it is a text that is not empty; else nil and why: "MISSING", the client does not have the
-- function or does not let it run, or "BAD", it did not take what it was given.
local function text(path, given)
	local values, state = call(path, given)
	local out = values and str(values[1])
	if out then return out end
	return nil, (state == "missing" or state == "blocked") and "MISSING" or "BAD"
end

-- The text compressed and written in Base64, or nil and why.
function Compat.Encoding.Pack(plain)
	local bytes, why = text("C_EncodingUtil.CompressString", plain)
	if not bytes then return nil, why end
	return text("C_EncodingUtil.EncodeBase64", bytes)
end

-- What Pack was given, or nil and why. A call cannot be stopped half way: who calls has looked at the length.
function Compat.Encoding.Unpack(packed)
	local bytes, why = text("C_EncodingUtil.DecodeBase64", packed)
	if not bytes then return nil, why end
	return text("C_EncodingUtil.DecompressString", bytes)
end
