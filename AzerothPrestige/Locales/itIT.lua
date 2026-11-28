-- Italian strings (ADR 0010). The same keys as Locales/enUS.lua, in the same order (SPEC-01 §9.10);
-- tools/check_addon.py checks it.
-- Adapted from Azeroth Accord (Locale/itIT.lua), same owner, GPL-3.0 (ADR 0013).
local ADDON = ...
local L = LibStub("AceLocale-3.0"):NewLocale(ADDON, "itIT")
if not L then return end

-- Addon
L["ADDON_TITLE"] = "Azeroth Prestige"

-- Warnings
L["WARN_NOT_FOREVER"] = "Questo addon è fatto per WoW Forever (Interface 16001); questo client non è stato riconosciuto, quindi alcune funzioni potrebbero non andare."

-- Help
L["HELP_HEADER"] = "Comandi (/azp o /prestige):"
L["HELP_HELP"] = "mostra questo elenco"

-- Commands
L["CMD_UNKNOWN"] = "Comando sconosciuto '%s'. Scrivi /azp help."
L["CMD_DEV_ONLY"] = "Il comando '%s' esiste solo nelle build di sviluppo."
