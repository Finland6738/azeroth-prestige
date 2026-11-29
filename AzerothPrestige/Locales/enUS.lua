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
L["HELP_STATS"] = "your points and ranks; add a category for its last events"
L["HELP_DEBUG"] = "a report to copy into a bug report"
L["HELP_SIM"] = "add simulated events: <ruleId> [1-50], or clear"
L["HELP_EXPORT"] = "content [encounters, zones or recipes]: what the game gives for the content tables, to paste into an issue"
L["HELP_WHERE"] = "your map and position, for measuring a secret"

-- Commands
L["CMD_UNKNOWN"] = "Unknown command '%s'. Type /azp help."
L["CMD_DEV_ONLY"] = "The command '%s' exists only in development builds."
L["CMD_DEBUG_TITLE"] = "Diagnostic report (Ctrl+C to copy, Esc to close)"
L["CMD_DEBUG_OPENED"] = "Diagnostic report opened: press Ctrl+C to copy it. It holds no character or realm names."
L["CMD_DEBUG_CHAT"] = "The copy window could not open: the diagnostic report is in the chat above. It holds no character or realm names."
L["CMD_SIM_USAGE"] = "Usage: /azp sim <ruleId> [1-50], or /azp sim clear"
L["CMD_SIM_UNKNOWN_RULE"] = "Unknown rule '%s'."
L["CMD_SIM_DONE"] = "Simulated %s: %d event(s) added, %d PP."
L["CMD_SIM_VOID"] = "%d of them give 0 points: %s."
L["CMD_SIM_FAILED"] = "Simulation refused: %s."
L["CMD_SIM_CLEARED"] = "Removed %d simulated event(s)."
L["CMD_EXPORT_USAGE"] = "Usage: /azp export content [encounters, zones or recipes]"
L["CMD_EXPORT_STARTED"] = "Reading the content from the game: this takes some seconds."
L["CMD_EXPORT_BUSY"] = "An export is already running: wait for it to finish."
L["CMD_EXPORT_TITLE"] = "Content export (Ctrl+C to copy, Esc to close)"
L["CMD_EXPORT_DONE"] = "Content export ready: %d lines, %d entries left out. Press Ctrl+C and paste it into an issue, from AZP-CONTENT to END."
L["CMD_EXPORT_NO_RECIPES"] = "No recipes: open the window of one of your professions and type /azp export content recipes."
L["CMD_EXPORT_FAILED"] = "The export stopped: %s."
L["CMD_WHERE_USAGE"] = "Usage: /azp where"
L["CMD_WHERE_NO_MAP"] = "The game gives no map here."
L["CMD_WHERE_MAP"] = "Map %d (%s)."
L["CMD_WHERE_NO_POSITION"] = "The game gives no position here (there is none inside an instance)."
L["CMD_WHERE_POSITION"] = "Position: x = %s, y = %s."
L["CMD_WHERE_AREAS"] = "Explored areas here: %s."
L["CMD_WHERE_LINE"] = "For Data/Secrets.lua (choose id, r and v): %s"

-- /azp stats
L["STATS_HEADER"] = "Your Prestige:"
L["STATS_CATEGORY"] = "%s (%s): %s %s, %d PP; %d PP to %s %s"
L["STATS_CATEGORY_TOP"] = "%s (%s): %s %s, %d PP; the highest division"
L["STATS_GLOBAL"] = "Global Prestige: %s %s, %d; %d to %s %s; categories at Silver IV or above: %d"
L["STATS_GLOBAL_TOP"] = "Global Prestige: %s %s, %d; the highest division; categories at Silver IV or above: %d"
L["STATS_LEDGER"] = "Ledger: %d event(s), %d summary(ies) of old events; saved data about %d KB"
L["STATS_EVENTS_HEADER"] = "Last events, newest first:"
L["STATS_EVENT"] = "%s: %s, %d PP"
L["STATS_EVENT_VOID"] = "%s: %s, %d PP (%s)"
L["STATS_NO_EVENTS"] = "No recent events in this category."
L["STATS_IMPORTED"] = "imported %s"
L["STATS_AGE_NOW"] = "just now"
L["STATS_AGE_MINUTES"] = "%d min ago"
L["STATS_AGE_HOURS"] = "%d h ago"
L["STATS_AGE_DAYS"] = "%d d ago"
L["STATS_UNKNOWN_CATEGORY"] = "Unknown category '%s'."
L["STATS_CATEGORIES"] = "Type /azp stats followed by one of: %s"

-- Categories
L["CAT_VAN_DESC"] = "player versus player"
L["CAT_DEL_DESC"] = "dungeons and raids"
L["CAT_PAT_DESC"] = "exploration"
L["CAT_ADV_DESC"] = "quests and reputation"
L["CAT_DIP_DESC"] = "helping other players"
L["CAT_ART_DESC"] = "professions"
L["CAT_MER_DESC"] = "trade"
L["CAT_STE_DESC"] = "leading and organising"

-- Why an event gives 0 points
L["WHY_BOOST_G"] = "a group member is 10 or more levels above you"
L["WHY_BOOST_A1"] = "a much higher level player was fighting at your side"
L["WHY_BOOST_A2"] = "your target was attacking a much higher level player"
L["WHY_BOOST_A3"] = "a much higher level player buffed or healed you in combat"
L["WHY_BOOST_A4"] = "a much higher level player gave you items or gold in a trade"
L["WHY_ALT"] = "the other player is one of your own characters"
L["WHY_CAP"] = "the points limit of the period is reached"
L["WHY_LIMIT"] = "the count limit of the period is reached"
L["WHY_OFF"] = "this activity is switched off"
L["WHY_UNKNOWN_RULE"] = "the rule is not known to this version"

-- Backfill (the import at the first start)
L["BF_WELCOME"] = "Welcome to Azeroth Prestige! %d past activities the server confirms were imported; your Global Prestige starts at %s %s."
L["BF_LATE"] = "Azeroth Prestige imported %d more past activities."
