-- English strings, the base and the fallback locale (ADR 0010). Every visible string goes through L["KEY"].
-- The naming of the keys is in SPEC-01 §9.10; every locale file has the same keys in the same order.
-- Adapted from Azeroth Accord (Locale/enUS.lua), same owner, GPL-3.0 (ADR 0013).
local ADDON = ...
local L = LibStub("AceLocale-3.0"):NewLocale(ADDON, "enUS", true)
if not L then return end

-- Addon
L["ADDON_TITLE"] = "Azeroth Prestige"

-- Warnings
L["WARN_NOT_FOREVER"] = "This addon is built for WoW Forever (Interface 16001); this client was not recognised, so some features may not work."
L["WARN_READ_ONLY"] = "Your saved data comes from a newer version of Azeroth Prestige, or could not be updated: your points are shown but nothing is changed or saved until you update the addon."

-- Help
L["HELP_HEADER"] = "Commands (/azp or /prestige):"
L["HELP_HELP"] = "show this list"

-- Commands
L["CMD_UNKNOWN"] = "Unknown command '%s'. Type /azp help."
L["CMD_DEV_ONLY"] = "The command '%s' exists only in development builds."
