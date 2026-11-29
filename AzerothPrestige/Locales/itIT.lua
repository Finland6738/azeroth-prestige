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
L["WARN_READ_ONLY"] = "I tuoi dati salvati vengono da una versione più nuova di Azeroth Prestige, o non è stato possibile aggiornarli: i punti si vedono ma nulla viene cambiato né salvato finché non aggiorni l'addon."

-- Help
L["HELP_HEADER"] = "Comandi (/azp o /prestige):"
L["HELP_HELP"] = "mostra questo elenco"
L["HELP_STATS"] = "i tuoi punti e i tuoi rank; con una categoria, i suoi ultimi eventi"
L["HELP_DEBUG"] = "un rapporto da copiare in una segnalazione"
L["HELP_SIM"] = "aggiunge eventi simulati: <ruleId> [1-50], oppure clear"

-- Commands
L["CMD_UNKNOWN"] = "Comando sconosciuto '%s'. Scrivi /azp help."
L["CMD_DEV_ONLY"] = "Il comando '%s' esiste solo nelle build di sviluppo."
L["CMD_DEBUG_TITLE"] = "Rapporto diagnostico (Ctrl+C per copiare, Esc per chiudere)"
L["CMD_DEBUG_OPENED"] = "Rapporto diagnostico aperto: premi Ctrl+C per copiarlo. Non contiene nomi di personaggi o di realm."
L["CMD_DEBUG_CHAT"] = "La finestra di copia non si è aperta: il rapporto diagnostico è nella chat qui sopra. Non contiene nomi di personaggi o di realm."
L["CMD_SIM_USAGE"] = "Uso: /azp sim <ruleId> [1-50], oppure /azp sim clear"
L["CMD_SIM_UNKNOWN_RULE"] = "Regola sconosciuta '%s'."
L["CMD_SIM_DONE"] = "Simulazione di %s: eventi aggiunti %d, PP %d."
L["CMD_SIM_VOID"] = "Di questi, %d danno 0 punti: %s."
L["CMD_SIM_FAILED"] = "Simulazione rifiutata: %s."
L["CMD_SIM_CLEARED"] = "Eventi simulati rimossi: %d."

-- /azp stats
L["STATS_HEADER"] = "Il tuo Prestigio:"
L["STATS_CATEGORY"] = "%s (%s): %s %s, %d PP; mancano %d PP a %s %s"
L["STATS_CATEGORY_TOP"] = "%s (%s): %s %s, %d PP; la divisione più alta"
L["STATS_GLOBAL"] = "Global Prestige: %s %s, %d; mancano %d a %s %s; categorie a Silver IV o più: %d"
L["STATS_GLOBAL_TOP"] = "Global Prestige: %s %s, %d; la divisione più alta; categorie a Silver IV o più: %d"
L["STATS_LEDGER"] = "Registro: eventi %d, riepiloghi di eventi vecchi %d; dati salvati circa %d KB"
L["STATS_EVENTS_HEADER"] = "Ultimi eventi, dal più recente:"
L["STATS_EVENT"] = "%s: %s, %d PP"
L["STATS_EVENT_VOID"] = "%s: %s, %d PP (%s)"
L["STATS_NO_EVENTS"] = "Nessun evento recente in questa categoria."
L["STATS_IMPORTED"] = "importato %s"
L["STATS_AGE_NOW"] = "proprio ora"
L["STATS_AGE_MINUTES"] = "%d min fa"
L["STATS_AGE_HOURS"] = "%d h fa"
L["STATS_AGE_DAYS"] = "%d g fa"
L["STATS_UNKNOWN_CATEGORY"] = "Categoria sconosciuta '%s'."
L["STATS_CATEGORIES"] = "Scrivi /azp stats seguito da una di queste: %s"

-- Categories
L["CAT_VAN_DESC"] = "giocatore contro giocatore"
L["CAT_DEL_DESC"] = "spedizioni e incursioni"
L["CAT_PAT_DESC"] = "esplorazione"
L["CAT_ADV_DESC"] = "missioni e reputazione"
L["CAT_DIP_DESC"] = "aiuto agli altri giocatori"
L["CAT_ART_DESC"] = "professioni"
L["CAT_MER_DESC"] = "commercio"
L["CAT_STE_DESC"] = "guida e organizzazione"

-- Why an event gives 0 points
L["WHY_BOOST_G"] = "un membro del gruppo ha 10 o più livelli più di te"
L["WHY_BOOST_A1"] = "un giocatore di livello molto più alto combatteva al tuo fianco"
L["WHY_BOOST_A2"] = "il tuo bersaglio attaccava un giocatore di livello molto più alto"
L["WHY_BOOST_A3"] = "un giocatore di livello molto più alto ti ha potenziato o curato in combattimento"
L["WHY_BOOST_A4"] = "un giocatore di livello molto più alto ti ha dato oggetti o oro in uno scambio"
L["WHY_ALT"] = "l'altro giocatore è un tuo personaggio"
L["WHY_CAP"] = "è stato raggiunto il limite di punti del periodo"
L["WHY_LIMIT"] = "è stato raggiunto il limite di volte del periodo"
L["WHY_OFF"] = "questa attività è spenta"
L["WHY_UNKNOWN_RULE"] = "questa versione non conosce la regola"

-- Backfill (the import at the first start)
L["BF_WELCOME"] = "Benvenuto in Azeroth Prestige! Sono state importate %d attività passate che il server conferma; il tuo Global Prestige parte da %s %s."
L["BF_LATE"] = "Azeroth Prestige ha importato altre %d attività passate."
