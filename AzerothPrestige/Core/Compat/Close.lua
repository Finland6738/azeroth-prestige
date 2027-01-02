-- Compat, closed (S.4): every part of Core/Compat/ has its tools by now, so they leave ns.Compat, and no other file can
-- reach the guards.
local _, ns = ...
ns.Compat.tools = nil
