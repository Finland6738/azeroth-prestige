# SPEC-01: Piattaforma e architettura

> Parte della [specifica di Azeroth Prestige](README.md). Nata dal documento unico v0.4 del 2026-11-26, diviso in file nel bootstrap: la numerazione delle sezioni (§) è quella del documento originale, così i rimandi restano validi in tutti i file. Legenda: ✅ confermato dal proprietario · 🟡 proposta valida fino a diversa decisione ([SPEC-11](SPEC-11-risks-open-questions.md)) · 🔍 da verificare in M0.

## 3. Vincoli della piattaforma WoW Forever

### 3.1 Fatti accertati

| Aspetto | Valore |
| --- | --- |
| Prodotto | World of Warcraft: Forever (Blizzard), uscito il 4 novembre 2026 |
| Versione client | Patch 1.60.1 (build 69913). Include le modifiche "Modern" fino alla 12.1.5 (UI e API dell'era *Midnight*) |
| TOC | `## Interface: 16001`. Il client accetta `AzerothPrestige_Forever.toc` (alias `_Camelot`), famiglia *mainline*; il progetto usa `AzerothPrestige.toc` come Azeroth Accord ([ADR 0002](../adr/0002-wow-forever-target-and-api-dump.md)), da confermare in M0 |
| Contenuti | Level cap 60, fisso. Dungeon 10–60; raid Barrow Deeps (10), Hyjal Summit (20), Onyxia's Lair (40); BG Darkspear Islands; professioni; **Legacy system** al posto degli achievement |
| Realm | Un **mega-realm** per ruleset e regione: Normal, PvP, RP, RP-PvP, Hardcore |
| Messaggi addon | `C_ChatInfo.SendAddonMessage(prefix, msg, chatType, target)`. Prefisso ≤ 16 caratteri, messaggio ≤ 255 byte, niente `\0`. Throttle per prefisso: 10 messaggi di burst, ricarica 1/s. I whisper fuori dalle istanze ne sono esenti |
| Account trial | **Non possono inviare messaggi addon** (dalla 1.60.1) |
| Restrizioni Midnight | *Secret values*: in combattimento, encounter e mappe ristrette (dungeon, raid) molte API restituiscono valori segreti, su cui gli addon non possono confrontare, fare aritmetica o indicizzare. Esempi: `UnitHealth` su unità altrui, aura, cast, cooldown |
| Combat log | La registrazione di `COMBAT_LOG_EVENT_UNFILTERED` **va in errore** (mainline 12.0) |
| Chat lockdown | `C_ChatInfo.InChatMessagingLockdown()`; `SendAddonMessage` può restituire `Enum.SendAddonMessageResult.AddOnMessageLockdown` (11) |

### 3.2 Implicazioni architetturali

1. **Niente combat log.** Il tracciamento usa solo eventi di alto livello: encounter, quest, skill, PvP stats, mail, trade.
2. **Coda di invio obbligatoria.** In lockdown (encounter, mappe ristrette) i messaggi non partono. Ogni messaggio va in coda e viene ritentato quando `InChatMessagingLockdown()` torna `false`.
3. **Chat in istanza.** Il nome del mittente in chat può risultare *secret* nelle istanze. In quel caso i badge in chat vanno disattivati, invece di generare errori Lua.
4. **Nameplate amiche forbidden nelle istanze.** Va previsto un fallback.
5. **Mega-realm** = popolazione molto alta. Il protocollo deve scalare: beacon rari, profili scaricati solo su richiesta, cache con eviction.
6. **Account trial**: solo modalità locale, senza condivisione (va mostrato un avviso in UI).

### 3.3 Checklist di verifica M0 (🔍)

Ogni voce va testata sul client live con l'addon di prova `AzPr_Probe` (`tools/probe/`, mai distribuito, comandi `/azpp`). La [specifica del probe](../spike/README.md) (in inglese) dà per ogni voce le chiamate e gli eventi esatti (segnalando quelli assenti dal dump delle API), i contesti in cui eseguirla, i criteri go / revise e le spec che cambiano con l'esito, oltre ai comandi e al formato dei record. L'esito va annotato in `docs/spike/M0-results.md` (milestone M0, [roadmap](../roadmap/M0-spike.md)).

| # | Verifica | Impatto se negativa |
| --- | --- | --- |
| V1 | `ENCOUNTER_END` (encounterID, name, difficultyID, groupSize, success) arriva con valori **non secret** | Delver va riprogettato (fallback: `BOSS_KILL`, loot, `CHAT_MSG_SYSTEM`) |
| V2 | `UnitName` / `UnitGUID` dei giocatori su nameplate e tooltip **non secret**, dentro e fuori istanza | Niente lookup dei badge nei contesti ristretti |
| V3 | `C_NamePlate.GetNamePlateForUnit` e `IsForbidden()` sulle nameplate amiche in istanza | Fallback nameplate |
| V4 | `SendAddonMessage` su `CHANNEL` di un canale custom: limiti, throttle, cross-faction | Strategia di discovery ([§12.3](SPEC-06-network-protocol.md)) |
| V5 | Esatte condizioni di `AddOnMessageLockdown` | Logica della coda di invio |
| V6 | `QUEST_TURNED_IN`, `C_QuestLog.IsQuestFlaggedCompleted` | Adventurer |
| V7 | API del **Legacy system** (nome namespace, eventi) | Integrazione Legacy |
| V8 | `GetPVPLifetimeStats`, `PVP_MATCH_COMPLETE`, `C_PvP.GetActiveMatchWinner`, `DUEL_FINISHED` | Vanguard |
| V9 | Esplorazione: `C_MapExplorationInfo`, `UI_INFO_MESSAGE` per "Discovered", `C_TaxiMap.GetAllTaxiNodes` | Pathfinder |
| V10 | Professioni: `GetProfessions`, `GetProfessionInfo`, eventi di skill-up e learn recipe | Artisan |
| V11 | Auction House presente in Forever? `GetInboxInvoiceInfo`, eventi di trade | Merchant |
| V12 | `ChatFrameUtil.AddMessageEventFilter` / `ChatFrame_AddMessageEventFilter` in Forever | Badge in chat |
| V13 | `TooltipDataProcessor.AddTooltipPostCall`, `Menu.ModifyMenu("MENU_UNIT_PLAYER")` | Tooltip e menu |
| V14 | `C_EncodingUtil` (serialize/compress/base64) disponibile | Da M4.1 nessuna: i messaggi di M4 sono testo a campi fissi ([§12.8](SPEC-06-network-protocol.md)) |
| V15 | `PLAYER_INTERACTION_MANAGER_FRAME_SHOW/HIDE`, `UnitOnTaxi`, `C_Calendar` | Celebrazioni, Prestige Events |
| V16 | CVar per forzare le restrizioni in test (`addonCombatRestrictionsForced` o `secretCombatRestrictionsForced`) | QA |
| V17 | Rilevamento realm Hardcore (game rules API) e `PLAYER_DEAD` affidabile per la morte permanente | Memoriale Hardcore |
| V18 | Scoreboard BG di fine match (`C_PvP.GetScoreInfo`, campo `killingBlows`) disponibile e non secret | `VAN_KB` |
| V19 | `UnitLevel` restituisce `-1` per i giocatori ostili molto più alti; `UnitLevel` dei membri del gruppo sempre leggibile | Trigger G e A1 |
| V20 | `sourceUnit` delle aure sul giocatore (`C_UnitAuras`) leggibile fuori dalle istanze, anche in combattimento | Trigger A3 |
| V21 | Token `nameplateNtarget` e `targettarget` con `UnitIsUnit` non secret nel mondo aperto | Trigger A1 e A2 |

## 9. Architettura dell'addon

### 9.1 Vista d'insieme

```
┌──────────────────────────── WoW Forever client ────────────────────────────┐
│                                                                            │
│  Game events ──► Trackers (8) ──► EventBus ──► Ledger ──► Scoring/Ranks    │
│                                     │            │            │            │
│                                     ▼            ▼            ▼            │
│                              Attestation    ProfileStore  Celebrations     │
│                                     │            ▲            │            │
│                                     ▼            │            ▼            │
│                Network (Comm + Throttle + Queue) ┘          UI layer       │
│                     ▲   │                         (Main window, Badges,    │
│   CHAT_MSG_ADDON ───┘   └──► SendAddonMessage      Tooltip, Chat, Menu)    │
│                                                                            │
│  SavedVariables: AzerothPrestigeDB (account) · AzerothPrestigeCharDB (pg)  │
└────────────────────────────────────────────────────────────────────────────┘
          ▲                        ▲                        ▲
          └──── altri client con Azeroth Prestige (GUILD/PARTY/RAID/WHISPER/CHANNEL)
```

### 9.2 Moduli

| Modulo | Responsabilità |
| --- | --- |
| `Core` | Bootstrap, namespace, versioning, EventBus interno (pub/sub), timer (`C_Timer`), logging |
| `Restrictions` | Stato centralizzato: in combattimento, encounter, chat lockdown, mappa ristretta, trial |
| `Boost` | Stato BOOSTED (trigger G, A1–A4), finestre di attività, flag per quest ed encounter ([§8.6](SPEC-02-progression-scoring.md)) |
| `Data` | Ruleset versionati, ladder, encounter/quest/zone tables, segreti, localizzazioni |
| `Trackers/*` | Un tracker per categoria: ascolta gli eventi di gioco, costruisce i `PrestigeEvent` |
| `Ledger` | Append, idempotenza, compattazione, export del digest |
| `Scoring` | Funzioni pure: PP, DR, cap, rank da PP, GP |
| `ProfileStore` | Profili noti di altri giocatori, merge, trust level, eviction |
| `Attestation` | Richiesta e rilascio di attestazioni, verifica, registro dei testimoni |
| `Network` | Codec, chunking, throttle (ChatThrottleLib), coda in lockdown, router dei messaggi |
| `Leaderboard` | Indici ordinati per categoria, snapshot settimanali, Legend |
| `Celebrations` | Coda, blocking conditions, renderer pannello e cinematico, suoni |
| `UI/*` | Finestra principale, profilo, classifiche, impostazioni, minimap/LDB |
| `Badges/*` | Provider di badge: Nameplate, Tooltip, Chat, UnitMenu, Party/Raid frame, Target frame |
| `API` | API pubblica per altri addon (§19.2) |

**Strati** ([ADR 0023](../adr/0023-layers-checked-and-behaviour-compared.md), dal passo S.1). Ogni file ha un posto, che non è sempre quello della sua cartella, e usa solo ciò che sta in uno strato **sotto** il suo o nella sua stessa parte. Ciò che a una parte bassa serve da una alta, lo registra quella alta, oppure lo dice un evento del bus. `tools/check_layers.py` lo controlla a ogni pull request.

| | Strato | Parti |
| --- | --- | --- |
| 6 | In cima | `Commands/`: `/azp` e gli strumenti di sviluppo |
| 5 | Ciò che si vede | la finestra (`UI/`), le celebrazioni, i badge sui frame del gioco: tre parti che non si nominano tra loro |
| 4 | Aspetto | tema, media, movimento, widget e le immagini dei badge (`Badges/Provider.lua`) |
| 3 | Orecchie | `Trackers` e `Network`: due parti che non si nominano tra loro |
| 2 | Dominio | `Domain/`, con la forma scritta di un profilo (`Codec.lua`) |
| 1 | Dati | `Data/` |
| 0 | Nucleo | `Core/` e `Locales/` |

### 9.3 Struttura del repository

```
azeroth-prestige/
├─ AzerothPrestige/                  # cartella distribuita
│  ├─ AzerothPrestige.toc
│  ├─ embeds.xml
│  ├─ Libs/                          # LibStub, CallbackHandler, Ace3 (AceAddon, AceEvent, AceConsole,
│  │                                 # AceLocale), ChatThrottleLib (M4, da Ace3), LibDataBroker, LibDBIcon, AzerothLib
│  ├─ Locales/  Locales.xml enUS.lua itIT.lua ...   # una lingua = un file (ADR 0010)
│  ├─ Core/     Core.xml Init.lua Features.lua Values.lua Pages.lua HiddenChannel.lua Log.lua EventBus.lua
│  │            Compat/ (Common Player Units Instances Quests Maps Professions Time Sound Chat Frames
│  │            Encoding Close)
│  │            Clock.lua Timers.lua Restrictions.lua Hash.lua
│  │            Config/ (Rules Repair Migrations Load Access Character Report)
│  │            Played.lua Diagnostics.lua AskBox.lua            # §9.7
│  ├─ Data/     Ladder.lua Ruleset_v1.lua Encounters.lua Quests.lua Zones.lua Secrets.lua Professions.lua
│  ├─ Domain/   Ruleset.lua Scoring.lua Boost/ (Rule Boost) Ledger/ (Events Windows Compaction Index Digest Ledger)
│  │            Codec.lua Profiles/ (Plausibility Line Eviction ProfileStore) Attestation.lua
│  │            Backup/ (Text Join Backup) Leaderboard.lua
│  ├─ Trackers/ Base.lua Vanguard.lua Delver.lua Pathfinder.lua Adventurer.lua
│  │            Diplomat.lua Artisan.lua Merchant.lua Steward.lua Backfill.lua
│  ├─ Network/  Comm.lua Router.lua Discovery.lua
│  │            Sync/ (Common Profile Beacons Questions Answers Witnesses Sync)
│  ├─ Celebrations/ Queue.lua Conditions.lua Timeline.lua ToastView.lua PanelView.lua SceneView.lua
│  │            CinematicView.lua Sounds.lua                       # ui-style.md §7
│  ├─ Badges/   Provider.lua Viewer.lua Tooltip.lua UnitMenu.lua Overlay.lua Nameplates.lua TargetFrames.lua
│  │            GroupFrames.lua PartyFrames.lua Chat.lua
│  ├─ UI/       Theme.lua Assets.lua Motion.lua Widgets/ MainFrame.lua ProfileView.lua HistoryView.lua
│  │            Settings.lua About.lua Minimap.lua LeaderboardView.lua HallOfPrestige.lua  # ui-style.md
│  ├─ API/      Public.lua
│  ├─ Commands/ Commands.lua Export.lua                             # in cima, per ultimi: /azp e l'export dei contenuti
│  └─ Media/    Badges/*.tga  Categories/*.tga  Frames/*.tga  Sounds/*.ogg  Fonts/
├─ Tests/                            # lupa + client finto (ADR 0011); play/ = i copioni del confronto (ADR 0023)
├─ tools/                            # controlli (anche degli strati), confronto tra due versioni (compare_play.py), spedizione degli step, media, mockup, probe
├─ docs/
│  ├─ specs/  adr/  roadmap/  wiki/  checklists/
│  └─ spike/M0-results.md
└─ .pkgmeta                          # BigWigs packager (CurseForge/Wago)
```

### 9.4 TOC

```toc
## Interface: 16001
## Title: Azeroth Prestige
## Notes: Prestige ranks, badges & leaderboards for WoW Forever
## Notes-itIT: Rank, badge e classifiche di prestigio per WoW Forever
## Author: Finland6738
## Version: @project-version@
## SavedVariables: AzerothPrestigeDB
## SavedVariablesPerCharacter: AzerothPrestigeCharDB
## IconTexture: Interface\AddOns\AzerothPrestige\Media\logo_64
## Category: Achievements
## X-Website: https://github.com/Finland6738/azeroth-prestige
## X-License: GPL-3.0-or-later (code); artwork all rights reserved, see LICENSING.md
# ## X-Curse-Project-ID: 0   (Q15: GitHub only until the owner decides)

embeds.xml
Locales\Locales.xml
Core\Core.xml
Data\Data.xml
Domain\Domain.xml
Network\Network.xml
Trackers\Trackers.xml
Celebrations\Celebrations.xml
Badges\Badges.xml
UI\UI.xml
API\Public.lua
Commands\Commands.xml
```

### 9.5 Librerie

| Libreria | Uso | Nota |
| --- | --- | --- |
| Ace3 (AceAddon, AceEvent, AceConsole, AceLocale) | Struttura, eventi, comandi, localizzazione | Standard de facto. **AceDB non viene caricato**: `Core/Config/` gestisce direttamente le due tabelle salvate, come in Accord ([ADR 0006](../adr/0006-embedded-ace3-savedvariables-and-schema-versions.md), aggiornamento M1.1) |
| ChatThrottleLib | Rispetto del throttle server | Da M4.3, il file che sta dentro Ace3 (`AceComm-3.0/ChatThrottleLib.lua`), senza AceComm: lo usa *Comm* di azeroth-lib |
| LibDataBroker + LibDBIcon | Pulsante minimappa e broker | — |
| [azeroth-lib](https://github.com/Finland6738/azeroth-lib) `v1.0.0` (MIT) | Il bus interno (`AzerothLib-Bus-1.0`, L.1), i timer (`AzerothLib-Timers-1.0`, L.2) e le chiamate protette (`AzerothLib-Safe-1.0`, L.4) e il rapporto diagnostico (`AzerothLib-Report-1.0`, L.7), chi è il giocatore (`AzerothLib-Client-1.0`, L.5), da M4.3 i messaggi (`AzerothLib-Comm-1.0`, [SPEC-06 §12.1](SPEC-06-network-protocol.md)), da M4.4 il lavoro a fette dell'eviction (`AzerothLib-Jobs-1.0`, [SPEC-04 §10.3](SPEC-04-data-model.md)); altri moduli con i passi di [L](../roadmap/L-azeroth-lib.md) | [ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md): `embeds.xml` carica solo i moduli in uso; il pacchetto porta l'intera libreria e la sua `LICENSE` |
| **Nessuna** libreria per le nameplate | Si aggancia alla nameplate di base | Gli adapter per Plater e simili stanno in §19.1 |

Dal passo [K.0](../roadmap/K-azeroth-kit.md) anche **azeroth-kit** (`v1.2.0`, GPL-3.0) è fissato in `.pkgmeta` e scaricato da `tools/kit.py fetch`, che scarica tutte le librerie; per ora il gioco **non lo carica** e non entra nello zip ([ADR 0022](../adr/0022-the-kit-enters-fetched-not-loaded-and-not-shipped.md), `tools/check_package.py` lo controlla).

### 9.6 Regole di codice

- Namespace privato via `local ADDON, ns = ...`. Unica globale: `AzerothPrestige` (API pubblica).
- Niente codice offuscato (policy Blizzard).
- **Taint safety:** non modificare frame protetti in combattimento. Le operazioni sui frame di gruppo vanno rinviate a `PLAYER_REGEN_ENABLED`.
- Ogni accesso a dati potenzialmente secret passa dal modulo *Safe* di azeroth-lib (§9.7.5), che restituisce `nil` invece di un valore secret o di un errore: il client si legge attraverso `Compat`, e un modulo che deve sapere se può leggere un valore chiede `Safe.IsSecret`. Nessun file dell'addon chiama `issecretvalue`, `canaccessvalue` o `canaccesstable`.
- **Chi usa chi** e **dove si chiama il gioco** (ADR 0023): il gioco si chiama in `Core/Compat/` (S.4). Negli altri file i nomi presi da fuori sono solo quelli della libreria di Lua, LibStub e, negli strati che disegnano, `CreateFrame`, `CreateFont` e `UIParent`. Ogni altro nome globale è un errore di `tools/check_layers.py`, e così una chiamata al gioco con `Safe.Call` fuori da `Compat`, o un metodo che un combattimento vieta o che risponde con valori del gioco. Hanno una porta propria `Init`, `Restrictions`, `Config` (le due SavedVariables) e `Hash` (`bit`), ciascuno per i nomi scritti nel controllo. Ciò che oggi non rispetta la regola è in un elenco, con il motivo e il passo che lo toglie, che può solo accorciarsi.
- **Una modifica di struttura non cambia il comportamento**: `tools/compare_play.py` gioca gli stessi copioni sulle due versioni e confronta chat, `/azp`, messaggi, eventi del bus, punti e dati salvati.
- Funzioni di dominio (Scoring, Ledger, Codec, Leaderboard) **pure**, senza API WoW, testabili fuori dal gioco.

### 9.7 Moduli di M1 e interfacce pubbliche

Scritto nello step M1.1, prima del codice: ogni step da M1.2 a M1.10 implementa la sua parte di questa sezione. Uno step che deve cambiare una firma aggiorna questa sezione nella stessa pull request. Le parti che dipendono dai risultati del probe di M0, non ancora arrivati, sono marcate 🔍: lo step M0.9 e quelli successivi le correggono se il probe le smentisce.

**Convenzioni comuni**

- Ogni file inizia con `local ADDON, ns = ...`. Il modulo è una tabella `ns.<Nome>`, registrata anche in `ns.modules.<Nome>` (per i test e per `/azp debug`). In M1 l'addon **non crea globali**: le sole globali sono le due SavedVariables. Da M3.2, con lo switch `ui` o `celebrations` acceso, si aggiungono gli oggetti con nome dell'interfaccia (`AzerothPrestige…`, [ui-style §1](ui-style.md)) e il pulsante della minimappa, che LibDBIcon chiama `LibDBIcon10_AzerothPrestige`. La globale `AzerothPrestige` arriva con l'API pubblica in M7, dietro lo switch `api` (§9.9).
- Le funzioni senza stato si chiamano con il punto (`Scoring.Rank(pp)`), quelle che usano lo stato del modulo con i due punti (`Ledger:Append(ev)`), come in Azeroth Accord.
- **Moduli puri**: `Core/Hash`, `Core/Values`, `Data/*`, `Domain/Ruleset`, `Domain/Scoring`, le parti di `Domain/Ledger/` tranne `Ledger.lua`, `Domain/Boost/Rule` e le parti di `Domain/Profiles/` tranne `ProfileStore.lua` e, in `Domain/Backup/`, `Text` (E.2) e `Join` (E.3) non toccano le API di WoW né `_G`, e ricevono il tempo come argomento (`now`, `t`). Le parti che ascoltano il gioco sono gli adattatori `:Start()`, che leggono il client solo tramite `Compat` e `Restrictions`. Che cosa può nominare un file puro è scritto in `PURE` di `tools/check_layers.py` (oggi `Hash`, `Values`, `Data/*`, `Scoring`, `Codec`, da S.5 `Repair` e `Migrations` di `Core/Config/`, da S.6 le cinque parti del ledger, da S.7 la regola dell'anti-boost, da S.8 le tre parti dei profili, da E.2 il testo dell'export).
- Una funzione pubblica **non solleva mai errori** per un input sbagliato: restituisce `nil` (o `false`) e un motivo, un codice breve in `UPPER_SNAKE` (`"DUP"`, `"READONLY"`).
- Ogni modulo con stato ha `:DebugLines()`, che restituisce righe in inglese senza nomi di giocatori per `/azp debug` ([ADR 0010](../adr/0010-interface-and-documentation-languages.md) punto 7).
- Avvio: ogni adattatore registra la sua funzione con `ns.OnEnable(fn)`. `Core/Init.lua` le chiama al `PLAYER_LOGIN`, nell'ordine del TOC, ciascuna in `pcall`, poi emette `CORE_READY`.

**Ordine di caricamento** (TOC di §9.4; il TOC elenca solo i file XML che esistono, e `tools/check_addon.py` lo controlla):

```
embeds.xml                LibStub, CallbackHandler, AceAddon, AceEvent, AceConsole, AceLocale; da M3.4 LibDataBroker e
                          LibDBIcon; da L.1 AzerothLib-Bus-1.0, da L.2 AzerothLib-Timers-1.0, da L.4
                          AzerothLib-Safe-1.0, da L.5 AzerothLib-Client-1.0, da L.7 AzerothLib-Report-1.0;
                          da M4.3 ChatThrottleLib e AzerothLib-Comm-1.0, da M4.4 AzerothLib-Jobs-1.0
Locales\Locales.xml       enUS.lua, itIT.lua
Core\Core.xml             Init, Features, Values (S.2), Pages, HiddenChannel (S.3), Log, EventBus, Compat/ (S.4: Common, le parti,
                          Close), Clock (S.2), Timers,
                          Restrictions, Hash, Config, Diagnostics, AskBox (E.3)
Data\Data.xml             Ladder, Ruleset_v1
Domain\Domain.xml         Ruleset, Scoring, Boost/ (S.7: Rule, poi Boost), Ledger/ (S.6: le parti, poi Ledger), Codec (M4.2),
                          Profiles/ (M4.4; S.8: le parti, poi ProfileStore), Attestation (M4.6),
                          Backup/ (E.2: Text; E.3: Join; poi Backup)
Network\Network.xml       Comm, Router, Discovery (M4.3), Sync/ (M4.5; S.8: le parti, poi Sync)
Commands\Commands.xml     Export, Commands: dopo tutte le altre (S.3)
```

**Ciclo di vita**

1. `ADDON_LOADED` → `addon:OnInitialize()` → registra `/prestige` e `/azp` → `Config:Load()` (migrazioni, sola lettura) → `CONFIG_LOADED`. Se il caricamento solleva un errore, questo va a `geterrorhandler()` e al punto 2 `OnEnable` dice `WARN_NOT_LOADED` e si ferma: nessuna funzione di avvio, niente `CORE_READY`; risponde solo `/azp debug` ([SPEC-04 §10.6](SPEC-04-data-model.md), punto 10).
2. `PLAYER_LOGIN` → `addon:OnEnable()` → controllo Forever (avviso `WARN_NOT_FOREVER` una volta) → `Config:SetAsideFormer()`, che mette da parte i dati di un personaggio cancellato con lo stesso nome, o aspetta il tempo giocato per saperlo ([SPEC-04 §10.2.1](SPEC-04-data-model.md)) → `Client.Listen(fn, true)` di azeroth-lib, che dice subito chi è il giocatore se il client l'ha già detto → `Config:UpdateCharacter(now)` → le funzioni di avvio (`Restrictions:Start`, `Boost:Start`, `Ledger:Start`, …) → `CORE_READY`. Il personaggio si registra qui solo se il client dà il realm; altrimenti (sempre su WoW Forever) serve la chiave salvata, fino al punto 4.
3. `Ledger:Start` ricostruisce gli indici, ricalcola i punti dal CharDB e rinvia di 10 s la compattazione quando c'è qualcosa da compattare (§17, [SPEC-04 §10.3](SPEC-04-data-model.md)).
4. `PLAYER_ENTERING_WORLD` → `Config:UpdateCharacter(now)`: da qui un realm o un cognome che mancano mancano davvero, e il personaggio si registra (`CHARACTER_REGISTERED`). Quando la chiave arriva o cambia lo dice l'ascolto di *Client* (L.5): sente da sé le schermate di caricamento e la fine di un combattimento, e finché il client non dice chi è il giocatore continua a guardare. Di nostro resta uno sguardo a ogni schermata di caricamento e, se il client non dà il realm, uno **1 s dopo** (`addon.LOOK_SOON`): quando la chiave è il solo nome, la libreria non promette di dire un cognome che arriva tardi. Se la chiave cambia, il personaggio si registra di nuovo (L.3b, [ADR 0021](../adr/0021-the-character-key-keeps-its-form-and-waits-for-the-client.md)).

| Step | Modulo | File | Responsabilità |
| --- | --- | --- | --- |
| M1.2 | `Init` | `Core/Init.lua` | Oggetto addon, controllo Forever, `/prestige` e `/azp` con il registro dei sottocomandi e `help` |
| M1.2 | `Features` | `Core/Features.lua` | Switch delle funzioni non finite (§9.9) |
| M1.2 | Localizzazioni | `Locales/*.lua` | Tabelle AceLocale con le stesse chiavi (§9.10) |
| M1.4 | `Log` | `Core/Log.lua` | Log a livelli in un buffer circolare |
| M1.4 | `Bus` | `Core/EventBus.lua` | Pub/sub interno (§9.8) |
| M1.4 | `Compat` | `Core/Compat/` (un file per argomento da S.4) | Unica porta verso le API del gioco |
| M1.4 | `Timers` | `Core/Timers.lua` | Timer di azeroth-lib (L.2), mai `OnUpdate` permanenti |
| M1.4 | `Restrictions` | `Core/Restrictions.lua` | Stato delle restrizioni |
| M1.5 | `Config` | `Core/Config/` (un file per compito da S.5) | SavedVariables, schema 1, migrazioni, sola lettura, `myChars` ([SPEC-04 §10](SPEC-04-data-model.md)) |
| D-66 | `Played` | `Core/Played.lua` | Il tempo giocato secondo il gioco, senza righe in chat ([SPEC-04 §10.2.1](SPEC-04-data-model.md)) |
| M1.6 | `Ladder` | `Data/Ladder.lua` | Categorie, 26 rank di materiale × 4 divisioni, famiglie, apex (M2.11) |
| M1.6 | `Scoring` | `Domain/Scoring.lua` | Funzioni pure di §6.4 e §8.1 |
| M1.7 | `Ruleset` | `Domain/Ruleset.lua`, `Data/Ruleset_v1.lua` | Ruleset versionati ([SPEC-04 §10.7](SPEC-04-data-model.md)) |
| M1.8 | `Hash` | `Core/Hash.lua` | SHA-256 per l'`eventId` |
| M1.8 | `Ledger` | `Domain/Ledger/` (un file per compito da S.6) | Append idempotente, compattazione, ricalcolo, promozioni |
| M1.9 | `Boost` | `Domain/Boost/` (la regola e i suoi occhi da S.7) | Stato BOOSTED e verdetti di §8.6 |
| M1.10 | `Diagnostics` | `Core/Diagnostics.lua` | Report di `/azp debug`, errori dell'addon |
| M1.10 | `Commands` | `Commands/Commands.lua` | `/azp stats`, `/azp debug`, `/azp sim` |
| S.2 | `Values`, `Clock` | `Core/Values.lua`, `Core/Clock.lua` | Le piccole funzioni su valori e tabelle, e le letture del tempo (§9.7.16) |
| E.2 | `BackupText`, `Backup` | `Domain/Backup/Text.lua`, `Domain/Backup/Backup.lua` | Il testo dell'export, puro; `/azp export` ([SPEC-04 §10.9](SPEC-04-data-model.md)) |
| E.3 | `BackupJoin`, `AskBox` | `Domain/Backup/Join.lua`, `Core/AskBox.lua` (e `Backup.lua`) | Due storie unite in una, puro; il riquadro in cui si incolla e si dice di sì; `/azp import` e `/azp import undo` |
| S.3 | `Pages`, `HiddenChannel` | `Core/Pages.lua`, `Core/HiddenChannel.lua` | Chi vuole una pagina la chiede per id; il nome del nostro canale nascosto (§9.7.17) |

#### 9.7.1 `Core/Init.lua` (M1.2)

```lua
ns.addon                                   -- oggetto AceAddon "AzerothPrestige" (mixin AceConsole-3.0, AceEvent-3.0)
ns.L                                       -- tabella AceLocale della lingua del client (fallback enUS)
ns.OnEnable(fn)                            -- registra la funzione di avvio di un modulo
addon:IsForever() -> bool                  -- WOW_PROJECT_ID == WOW_PROJECT_CAMELOT (costante assente dal dump, ADR 0002) 🔍
addon:Version() -> string                  -- la versione del TOC; "dev" in un checkout
addon:Print(text)                          -- una riga in chat con il prefisso dell'addon
addon:RegisterCommand(name, fn, helpKey, opts)   -- sottocomando di /azp e /prestige; fn(args) con args = elenco di parole;
                                           -- opts.dev = true: solo nelle build di sviluppo (Config.DEV, Q22);
                                           -- opts.switch = nome: c'è solo con quello switch acceso, letto quando serve (S.3);
                                           -- opts.open = nome, con dev: finché quello switch è acceso il comando è di tutti, e
                                           -- l'aiuto ha in più la riga L[opts.openHelp]; che cosa resta di sviluppo lo dice fn (E.2)
addon:OnSlashCommand(input)                -- primo token in minuscolo = sottocomando; vuoto o "help" → PrintHelp
addon:OnWindowCommand(input)               -- /prestige (M3.4): senza parole chiede la pagina "window" (§9.7.17), che apre o
                                           -- chiude la finestra; se la risposta è no, è OnSlashCommand
addon:PrintHelp()                          -- i comandi disponibili, ciascuno con L[helpKey]; quelli dev solo in sviluppo
addon:AddDebugSection(title, linesFn)      -- una sezione del report di /azp debug
```

Un sottocomando sconosciuto risponde `CMD_UNKNOWN`; un comando `dev` fuori dalle build di sviluppo risponde `CMD_DEV_ONLY`.

#### 9.7.2 `Core/Features.lua` (M1.2)

```lua
Features.On(name) -> bool    -- true se lo switch `name` è acceso, o lo è uno switch che lo implica; false per un nome sconosciuto
Features.IMPLIES             -- { [name] = { switch che, accesi, accendono anche `name` } }
Features.Names() -> list     -- tutti gli switch in ordine alfabetico (test, /azp debug)
Features.TRACKERS[cat]       -- lo switch del tracker di ogni categoria; Features.Counts(cat) -> bool: è acceso
```

I valori sono costanti della build: nessun comando li cambia in gioco. I test li cambiano direttamente nella tabella.

#### 9.7.3 `Core/Log.lua` (M1.4)

```lua
Log.Debug(area, fmt, ...)   Log.Info(area, fmt, ...)   Log.Warn(area, fmt, ...)   Log.Error(area, fmt, ...)
Log.Lines(n, minLevel) -> list   -- le ultime n righe (buffer circolare di 200) dal livello minLevel in su
Log.Counts() -> { debug, info, warn, error }   -- righe scritte dal login, anche quelle uscite dal buffer
Log.Clear()                      -- svuota buffer e contatori
Log.echo                         -- true: le righe compaiono anche in chat; false: mai; nil (default): come Config.DEV
Log:DebugLines()
```

Da M3.7 `Log:DebugLines` elenca le righe dal livello scelto nelle Impostazioni (`account.settings.logLevel`, predefinito `warn`): le ultime 5 da `warn` in su, le ultime 40 (`Log.VERBOSE_LINES`) con `info` o `debug`. Il buffer e la chat non cambiano.

`area` è il nome del modulo (`"Ledger"`), `fmt` una stringa inglese per `string.format`. Chi scrive nel log non mette mai nomi di giocatori: solo id, `ruleId`, conteggi. `Log.Error` passa anche il testo a `ns.Report:Error` (§9.7.15). Una riga non solleva mai errori: un formato sbagliato dà il formato seguito dagli argomenti, un argomento secret diventa `<secret>`, una tabella o una funzione il suo tipo.

#### 9.7.4 `Core/EventBus.lua` (M1.4, L.1)

La consegna è del modulo `AzerothLib-Bus-1.0` di azeroth-lib ([ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md); regole nella [sua pagina](https://github.com/Finland6738/azeroth-lib/blob/main/docs/wiki/Bus.md)). Il file tiene l'elenco degli eventi e crea il bus con `New("AzerothPrestige", { events = EVENTS, quietErrors = true, onError = … })`; si chiama direttamente, senza funzioni nostre in mezzo.

```lua
ns.Bus:On(event, fn) -> bool          -- la stessa funzione si registra una volta sola per evento
ns.Bus:Off(event, fn) -> bool         -- senza fn non toglie nulla (false)
ns.Bus:Emit(event, ...) -> n          -- chiama i listener in ordine; n = quelli senza errore
ns.Bus:Count(event) -> n
ns.Bus:DebugLines()
ns.Bus.EVENTS                         -- { [nome] = true }: gli eventi di §9.8
```

Un listener tolto mentre il suo evento viene consegnato non gira più; uno aggiunto gira dall'`Emit` seguente. L'errore di un listener non ferma gli altri e non arriva al gestore d'errori del client (`quietErrors`): va in `Log.Error` una volta per ogni fallimento e nel report di debug (gli ultimi 10 in `Bus.errors`, il totale in `Bus.errorCount`). `On` o `Emit` con un nome fuori da `Bus.EVENTS` funzionano, ma contano come errore in `Bus.errors` (`kind = "unknown"`) e scrivono un `Log.Warn`; `Bus.unknownCount` li conta anche quando dieci errori successivi li hanno spinti fuori. L'harness dei test fa fallire il test che ne lascia uno, così nei test è un errore.

#### 9.7.5 `Core/Compat/` (M1.4, S.4)

L'unica porta verso le API del gioco. Ogni chiamata è protetta: un'API mancante, che va in errore, che il client rifiuta o che restituisce un valore *secret* spegne una funzione, mai l'addon. I test controllano che ogni nome della tabella `Compat.API` sia nel dump, a parte quelli segnati come assenti.

Da S.4 è una cartella con un file per argomento. Il nome resta uno solo, `ns.Compat`, con le stesse funzioni. `Common.lua` si carica per primo e `Close.lua` per ultimo:

| File | Che cosa c'è in `ns.Compat` |
|---|---|
| `Common.lua` | `ns.Compat`, la lista `Compat.API` e gli attrezzi che proteggono ogni chiamata (`call`, `first`, `field`, `str`, `num`, `bool`, `int`, `id`…), più `shownName`, che serve a due parti |
| `Player.lua` | `Player`, `Client`, `Creature` (classe e razza di un altro giocatore), `PvP` |
| `Units.lua` | `Group`, `Unit`, `Auras`, `Guild`, `Friends` |
| `Instances.lua` | `Instance`, `Journal` |
| `Quests.lua` | `Quests`, `Reputation` |
| `Maps.lua` | `Map`, `Taxi` |
| `Professions.lua` | `Professions` |
| `Time.lua` | `Time` |
| `Sound.lua` | `Sound` |
| `Chat.lua` | `Chat`, `Channel`, `Text` (le stringhe del client) |
| `Frames.lua` | `UI`, `NamePlates`, `Tooltip`, `Menu`, `Cinematic`, `Errors` |
| `Close.lua` | toglie `Compat.tools`, gli attrezzi, dopo l'ultima parte |

- Una parte usa gli attrezzi di `Common.lua` e nessun'altra parte: ciò che le serve di un'altra lo chiede a `ns.Compat` **quando viene chiamata**, mai mentre i file si caricano. Oggi sono due casi, tutti in `Units.lua`: `Unit.Name` e `Unit.NameParts` chiedono `Player.Realm`, e `Auras.Watch` chiede `UI.CreateFrame`. `Tests/test_compat_parts.lua` li elenca e carica ogni parte con la sola parte comune.
- `Compat.API` è una lista sola. Ogni parte aggiunge le sue righe a blocchi, e il numero del blocco dice dove stanno: l'ordine è quello di quando la lista era una tabella. Una riga nuova va in un blocco della sua parte; un blocco nuovo prende un numero dopo l'ultimo.
- `Tests/test_compat_parts.lua` tiene scritti le funzioni di ogni gruppo, i loro valori e le righe di `Compat.API` nell'ordine: chi aggiunge una chiamata al gioco aggiorna anche quegli elenchi.

La protezione è del modulo `AzerothLib-Safe-1.0` di azeroth-lib (L.4, [ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md); regole nella [sua pagina](https://github.com/Finland6738/azeroth-lib/blob/main/docs/wiki/Safe.md)), chiamato direttamente, con il punto, senza funzioni nostre in mezzo:

```lua
local Safe = LibStub("AzerothLib-Safe-1.0")
Safe.Find(path) -> value | nil              -- "C_ChatInfo.InChatMessagingLockdown" → la funzione o nil, senza errori
Safe.Call(path o fn, ...) -> state, ...     -- "ok" | "secret" (ogni secret → nil) | "missing" | "error", testo | "blocked", nome
Safe.Get(path o fn, ...) -> ...             -- tutti i risultati di "ok" e "secret"; un nil negli altri stati
Safe.Field(t, key)                          -- il campo di una tabella del client, o nil se non si può leggere
Safe.IsSecret(v) -> bool                    -- true se l'addon non può leggerlo; false per nil
```

- In `Core/Compat/` `first` e `field` sono i nomi brevi di `Safe.Get` e `Safe.Field`, e un `call` di `Common.lua` impacchetta i risultati di `Safe.Call`. Le parti prendono questi dagli attrezzi, e *Safe* da LibStub quando serve. `Safe.Get` dà **tutti** i risultati: dove ne può passare uno solo va tra parentesi.
- Solo `ok` e `secret` danno un risultato. Dopo `error` e `blocked` il secondo valore è un testo, non un dato. `blocked` (durante la chiamata il client annuncia `ADDON_ACTION_BLOCKED` o `FORBIDDEN`, anche per un'azione di un altro addon) vale come `error`, mai come un «no»; unica eccezione `Compat.Chat.Line`: `AddMessage` non è protetta, quindi la riga è già in chat e non si ripete con `print`.
- Un valore è secret se i controlli del client (`issecretvalue`, `canaccessvalue` e, per le tabelle, `canaccesstable`) non dicono chiaramente che si può leggere: un controllo che va in errore, o che risponde altro da sì o no, vale secret. Una tabella secret lungo un percorso fa risultare mancante la funzione.
- I cicli sulle tabelle del client leggono con `Safe.Field`, non con `Safe.Copy`, che si ferma a 20 000 voci: le quest completate arrivano a 50 000.

**Chi è il giocatore** (L.5) lo dice il modulo `AzerothLib-Client-1.0` ([la sua pagina](https://github.com/Finland6738/azeroth-lib/blob/main/docs/wiki/Client.md)); la lettura nostra di nome, cognome, realm e gilda non c'è più. Un realm o un cognome che il client nasconde, o che dà errore, vale «non ancora detto», non «non c'è»: si aspetta e serve la chiave salvata. La gilda si chiede direttamente a `Client.Guild()` (`UI/ProfileView.lua`). La libreria non guarda se durante la sua lettura il client annuncia un'azione rifiutata: lì `blocked` non esiste.

Gli accessori di `Compat`:

```lua
Compat.Player.Name()  .Realm()  .Surname()  -- (L.5) il primo risultato di Client.Name, Realm e Surname di azeroth-lib;
                                            -- nil anche quando il client non l'ha ancora detto
Compat.Player.RealmKey()                    -- Realm(), o Player.NO_REALM ("Forever") su un client senza realm
Compat.Player.Identified() -> bool          -- (L.3b) il client ha detto chi è il giocatore: Client.PlayerKey() non è nil (L.5).
                                            -- Punto unico; quella chiave non si salva: la nostra la fa Config.CharKey
Compat.Player.GUID()  .Level()  .MaxLevel()  .ClassID()  .RaceID() (M4.5)  .Faction()   -- Faction: "A" | "H"; MaxLevel: 60 se il client non lo dice
Compat.Player.AskPlayed() -> bool           -- (D-66) RequestTimePlayed: la risposta è l'evento TIME_PLAYED_MSG 🔍
Compat.Player.IsTrial() -> bool | nil       -- IsTrialAccount() o IsVeteranTrialAccount(); nil se non si sa

Compat.Client.Locale()  .Build()  .Interface()
Compat.Client.RealmType() -> "normal" | "pvp" | "rp" | "rppvp" | "hardcore" | nil     -- 🔍 V17: per ora solo
                                            -- "hardcore" (C_GameRules.IsHardcoreActive) o nil

Compat.Group.InGroup()  .InRaid()
Compat.Group.Units() -> list                -- "party1".."party4" o "raid1".."raid40", senza il giocatore
Compat.Group.Channel() -> "INSTANCE_CHAT" | "RAID" | "PARTY" | nil   -- (M4.3) dove va un messaggio per tutto il gruppo
Compat.Guild.Size() -> numero | nil           -- (M4.4) 0 fuori da una gilda; nil finché il client non ha l'elenco 🔍
Compat.Guild.Ask() -> ok   .Member(i) -> nome | nil   -- chiede l'elenco; un nome alla volta, come lo scrive il client
Compat.Friends.Size() -> numero   .Name(i) -> nome | nil   -- gli amici del personaggio, non quelli di Battle.net
Compat.Group.MemberLevels() -> list         -- un elemento per membro: livello, -1 ("??") o false (secret, ignoto) 🔍 V19

Compat.Unit.Level(unit)  .IsPlayer(unit)  .IsUnit(a, b)  .InMyGroup(unit)  .AffectingCombat(unit)  -- nil se secret 🔍 V21
Compat.NamePlates.Units() -> list           -- i token "nameplateN" attivi (C_NamePlate.GetNamePlates, campo
                                            -- namePlateUnitToken di FrameXML; le nameplate forbidden restano fuori 🔍 V3)
Compat.NamePlates.For(unit) -> plate | nil  -- (M4.9) nil se non c'è o è forbidden 🔍 V3
Compat.Auras.HelpfulOnPlayer() -> list      -- { auraInstanceID, sourceUnit o nil } per aura 🔍 V20
Compat.Instance.Info() -> inInstance, instanceType   -- "none" | "party" | "raid" | "pvp" | "arena" | "scenario"; nil, nil se ignoto
Compat.Quests.Progress() -> { [questID] = n }, { [questID] = true }   -- (M1.9) obiettivi soddisfatti, +1 per obiettivo
                                            -- finito; una quest con id o numeri secret resta fuori (C_QuestLog 🔍 V6).
                                            -- Poi quelle con un obiettivo che il client dice non finito
Compat.Quests.IsOnQuest(questID) -> bool | nil       -- è nel registro, anche sotto un header chiuso 🔍 V6
Compat.Reputation.Standings() -> { [factionID] = standing }   -- (M1.9) le righe che la lista mostra (un header chiuso
                                            -- nasconde le sue 🔍); header senza reputazione e righe secret fuori

Compat.Time.Server() -> secondi UTC         -- GetServerTime()
Compat.Time.Monotonic() -> secondi          -- GetTime()
Compat.Time.RealmDate() -> { year, month, day, hour, minute }   -- calendario e ora del realm
                                            -- (C_DateAndTime.GetCurrentCalendarTime 🔍), altrimenti la data UTC di
                                            -- Time.Server(); hour e minute nil tutti e due se uno non è leggibile
Compat.Chat.Line(text)                      -- una riga nella chat frame di default
Compat.Chat.Mute(evento) -> fn              -- (D-66) le finestre della chat non ascoltano l'evento finché non si chiama fn 🔍
Compat.Channel.Join(name)  .Leave(name) -> bool       -- (M4.3) true se il client ha preso la richiesta 🔍 V4
Compat.Channel.Number(name) -> n | nil      -- (M4.3) il numero del canale in cui siamo; cambia 🔍 V4
Compat.Channel.Hide(name) -> bool           -- (M4.3) lo toglie da tutti i riquadri della chat 🔍 V4
Compat.Encoding.Pack(testo) -> base64 | nil, codice   -- (E.2) Deflate e Base64 del gioco (C_EncodingUtil 🔍); "MISSING" se il
                                            -- client non ha le funzioni o non le lascia usare, "BAD" se non danno un testo
Compat.Encoding.Unpack(base64) -> testo | nil, codice -- (E.2) il contrario; "BAD" anche per un testo rovinato
Compat.Errors.Handler() -> fn | nil   Compat.Errors.SetHandler(fn) -> bool            -- (M1.10) l'error handler Lua
Compat.UI.CreateFrame(kind, parent, template) -> frame | nil   Compat.UI.Parent()     -- (M1.10) frame senza nome
Compat.UI.GameFrame(name)  .Part(frame, key) -> frame | nil   -- (M4.9) un frame del gioco per nome, o una sua parte; nil se
                                            -- manca, è secret o non dice di non essere forbidden 🔍
Compat.UI.UnitOf(frame)  .LevelOf(frame) -> valore | nil      -- (M4.9) il campo `unit` e il livello di un frame del gioco
Compat.UI.MayTouch(frame) -> bool           -- (M4.9) si può creare, ancorare o misurare qualcosa lì adesso: fuori dal
                                            -- combattimento sempre, dentro solo se il client dice che non è protetto
Compat.UI.Anchor(frame, point, to, toPoint, x, y) -> bool     -- (M4.9) ancora un frame nostro a uno del gioco
Compat.UI.AfterGame(name, fn) -> bool       -- (M4.9) fn dopo ogni chiamata di una funzione globale del gioco (hooksecurefunc)
Compat.API                                  -- { { id, path, note, absent } }: le API usate, per il controllo sul dump
                                            -- nei test: /azp debug non legge questa lista;
                                            -- absent = true per quelle che il dump non ha (DEFAULT_CHAT_FRAME). Le righe
                                            -- di C_Timer restano (§9.7.6): dicono che cosa usa l'addon
```

Le tabelle del client (aure, calendario, nameplate) si leggono campo per campo: un campo secret diventa `nil` e il resto resta leggibile. `Tests/test_compat.lua` chiama ogni accessore con ogni API di `Compat.API` che restituisce secret, che va in errore o che manca, e controlla che nessuno sollevi un errore né restituisca un valore secret; la sua tabella dei casi (L.4) fissa la risposta di ogni accessore per ogni API che chiama, e una chiamata rifiutata risponde come una che va in errore (tranne `Compat.Chat.Line`, §9.7.5); controlla anche che i file dell'addon fuori da `Core/Compat/` e `Init.lua` (caricato prima) non nominino funzioni del client presenti nel dump. `addon:Print` scrive con `Compat.Chat.Line`.

#### 9.7.6 `Core/Timers.lua` (M1.4, L.2)

I timer sono del modulo `AzerothLib-Timers-1.0` di azeroth-lib ([ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md); regole nella [sua pagina](https://github.com/Finland6738/azeroth-lib/blob/main/docs/wiki/Timers.md)). Il file crea `ns.Timers` con `New("AzerothPrestige", { quietErrors = true, onError = … })` e la sezione "Timers" di `/azp debug`; si chiama direttamente, con i due punti, senza funzioni nostre in mezzo.

```lua
ns.Timers:After(seconds, fn, key) -> handle | nil    -- una volta; la chiave è facoltativa
ns.Timers:Every(seconds, fn, key) -> handle | nil    -- ripetuto; la chiave è facoltativa
ns.Timers:AfterCombat(fn, key) -> handle | nil       -- subito fuori dal combattimento, altrimenti quando finisce
ns.Timers:Cancel(key) -> bool   ns.Timers:Waiting(key) -> bool   handle:Cancel()
ns.Timers:DebugLines()
```

- Una chiave tiene una sola chiamata in attesa, anche fra timer e `AfterCombat`: una nuova sostituisce la precedente. Una chiamata che può aspettare accanto a un'altra dello stesso tipo non ha chiave (la ricerca dell'area di Pathfinder: due aree scoperte entro 2 secondi danno tutte e due i punti) oppure ha la sua (ogni snackbar è la chiave di sé stessa).
- Solo `C_Timer` (`NewTimer`), e solo tramite la libreria, mai `OnUpdate` permanenti (§17). Una ripetizione è una catena di timer singoli: tiene il passo, un battito perso non si recupera, e non gira più di una volta per frame.
- Un errore di un callback non ferma gli altri né la sua ripetizione (`maxFailures` non è impostato): va in `Log.Error` con la chiave, `-` se non ne ha.
- Argomenti sbagliati sollevano un errore (secondi non finiti, `fn` non funzione, `Every` con 0 o meno); un ritardo negativo gira al frame dopo. I ritardi sono tutti costanti, tranne la scadenza della finestra del boost (sempre oltre 0,5 s) e la durata di una snackbar (nessun chiamante la passa).
- Un client senza timer dà `nil`: il chiamante fa a meno della funzione. L'handle del client (in WoW Forever una userdata, visto in gioco il 2026-11-29) non viene guardato.
- `AfterCombat` esegue al segnale del client, forse prima che `Restrictions` dica che il combattimento è finito: i due chiamanti (`UI/Minimap.lua`, `UI/Settings.lua`) non glielo chiedono. Dopo un `/reload` in combattimento il lavoro aspetta la fine.

#### 9.7.7 `Core/Restrictions.lua` (M1.4)

```lua
Restrictions:Start()
Restrictions.State() -> { combat, encounter, chatLockdown, restrictedMap, instanceType, trial }   -- una copia
Restrictions.InCombat()  .InEncounter()  .ChatLockdown()  .RestrictedMap()  .IsTrial()
Restrictions.AnyActive() -> bool            -- combattimento, encounter, mappa ristretta o lockdown
Restrictions.Refresh()                      -- rilegge tutto dal client (al PLAYER_ENTERING_WORLD e ai cambi di zona)
Restrictions:DebugLines()
```

- **Combattimento e chat lockdown (L.6)** sono di `AzerothLib-Client-1.0`: `Client.Listen(fn, true)` dice `Client.Restricted("combat")` e `("chat")` e `Restrictions` li emette come `combat` e `chatLockdown`. La libreria ascolta da sé `PLAYER_REGEN_DISABLED`/`ENABLED` (durante il primo `InCombatLockdown()` può ancora dire falso: vale l'evento, per un secondo) e, finché qualcosa di quello che conosce è ristretto o non noto, guarda ogni secondo con un suo timer. **L'addon non ha timer suoi per questo.**
- Eventi ascoltati da `Restrictions`: `ENCOUNTER_START`/`END`, `PLAYER_ENTERING_WORLD`, `ZONE_CHANGED_NEW_AREA`, `ADDON_RESTRICTION_STATE_CHANGED` 🔍 V5. A ognuno richiama `Client.Listen(fn, true)`: la libreria guarda subito e continua a guardare se vede qualcosa di ristretto (un lockdown cominciato con l'evento viene seguito fino alla fine).
- `restrictedMap` è vero in dungeon e raid (`instanceType` `party` o `raid`); se valga anche nei battleground lo dice V5 🔍.
- Il chat lockdown non ha un evento affidabile 🔍 V5. Un lockdown che comincia senza nessuno degli eventi qui sopra, mentre la libreria non conosce niente di ristretto (encounter e mappa ristretta li conosce solo l'addon), si vede al primo evento successivo: chi invia (M4) chiede `Client.Restricted("chat")` al momento.
- `Refresh` richiama la libreria e rilegge `C_InstanceEncounter.IsEncounterInProgress()`, l'istanza e il trial, così dopo un `/reload` in un encounter lo stato è giusto. Per encounter e trial una risposta secret, mancante, in errore o rifiutata lascia il valore che c'era.
- **Se il client non dice** se c'è un combattimento o un lockdown (risposta secret o in errore: la libreria dà `nil`), lo stato è vero: chi chiede vede "ristretto" e non parte niente che il client potrebbe vietare. Un'API mancante conta come nessuna restrizione (per il lockdown decideranno i risultati dell'invio, M4) 🔍 V5. La libreria chiede con un `pcall` semplice: una chiamata rifiutata (`ADDON_ACTION_BLOCKED`) qui non si vede e vale quello che la funzione risponde. Con un client che non dice mai se si combatte, le celebrazioni e l'importazione del passato aspettano senza fine, salvo per il secondo in cui vale l'evento di fine combattimento; il boost scansiona fuori dalle istanze e conta subito i buff di un aiutante. `AfterCombat` (§9.7.6) non ne risente.
- Un evento che il client non ha viene saltato con un `Log.Warn` (il client vero solleva un errore alla registrazione).
- Ogni cambio emette `RESTRICTIONS_CHANGED(key, value)`, una volta per cambio; `instanceType` non è una chiave del bus (lo segue `restrictedMap`).
- Il lavoro rimandato alla fine del combattimento è di `ns.Timers:AfterCombat` (§9.7.6).
- La domanda sull'encounter passa da `Safe.Call` (§9.7.5), istanza e trial da `Compat`. Il codice fuori da `Compat` non chiama mai il client direttamente (§9.6). Unica eccezione, da M3.2: i file di `UI/` (e da M3.9 le viste di `Celebrations/`) disegnano con l'API dei widget (`CreateFrame`, `CreateFont`, `UIParent`, `UISpecialFrames`, `GameTooltip`, `GetPhysicalScreenSize`, `Enum`, `RAID_CLASS_COLORS`); i dati di gioco passano sempre da `Compat` e i timer da `ns.Timers` (`Tests/test_compat.lua`, `test_bus.lua`).

#### 9.7.8 `Core/Config/` (M1.5, in parti da S.5)

Da S.5 è una cartella con un file per compito. Il nome resta uno solo, `ns.Config`, con le stesse funzioni. I file si caricano in quest'ordine, e ognuno usa ciò che i precedenti hanno già messo in `ns.Config`; ciò che sta in uno successivo lo chiede quando viene chiamato:

| File | Che cosa fa |
|---|---|
| `Rules.lua` | Che cosa sono i dati: schema, nomi delle variabili, limiti, default, la regola di ogni campo e di ogni impostazione, `Config.DEV`. Solo dati |
| `Repair.lua` | Controlla un valore con la sua regola e riporta una tabella salvata dentro le regole. **Puro** |
| `Migrations.lua` | Una funzione per ogni schema, con il suo numero, e chi fa girare in ordine quelle che servono. **Puro** |
| `Load.lua` | Il caricamento delle due variabili, la sola lettura, l'elenco dei problemi trovati |
| `Access.lua` | Leggere e scrivere un valore: `Account`, `Char`, `Get`, `Setting`, `Set` |
| `Character.lua` | Chi sta giocando: chiave, id, `myChars`, il personaggio ricreato con un nome già usato (SPEC-04 §10.2.1) |
| `Report.lua` | Dimensioni, righe che il giocatore legge al login, sezione "Saved data" di `/azp debug` |

- **Puro** vuol dire che il file tocca solo la tabella che riceve: niente globali, gioco, orologio, log o stato di `ns.Config`. L'ora è un argomento, e ciò che la riparazione trova lo dice a una funzione che le si passa (`tell`). `Load.lua` mette l'una e l'altra: `Config.Sanitize` e `Config.SetAside` sono la porta, `Config.Repair` le funzioni pure. Lo controllano `tools/check_layers.py` (`PURE`) e `Tests/test_config_parts.lua`, che fa girare questi file in un mondo con la sola libreria di Lua.
- Le migrazioni stanno in un file loro e non con il caricamento perché sono pure e il caricamento no, e perché uno schema nuovo cambia così un file che non scrive i dati di nessuno.
- **La tabella del personaggio può cambiare durante la sessione** (`Config:SetAsideFormer`; da E.3 anche `Config:PutHistory` e `PutBack`): nessuna parte, e nessun altro file, tiene `Config.db.char` da un evento all'altro.
- Le due variabili salvate si leggono per nome solo in `Load.lua` e, per il personaggio ricreato, in `Character.lua`.
- `Tests/test_config_parts.lua` tiene scritti le funzioni, i valori fissi, la regola con i limiti di ogni campo e il default di ogni impostazione: chi aggiunge un'impostazione o un campo salvato aggiorna anche quegli elenchi.

```lua
Config.SCHEMA = 2
Config.VARIABLES = { account = "AzerothPrestigeDB", char = "AzerothPrestigeCharDB" }
Config.DEV                                  -- true in un checkout, false nei pacchetti (blocco --@debug@ del packager)
Config.defaults, Config.migrations          -- SPEC-04 §10.1, §10.2, §10.6
Config:Load() -> ok                         -- ADDON_LOADED: entrambe le variabili, scritte solo alla fine; emette CONFIG_LOADED(readOnly)
Config:LoadFailed(err)                      -- Load ha sollevato un errore (Init): Config.loadError = il testo, nessuna tabella di lavoro
Config.Raw(scope)                           -- la variabile salvata così com'è, di qualsiasi tipo
Config:IsReadOnly(scope) -> bool            -- "account", "char", o nil = almeno una delle due
Config.readOnly[scope]                      -- nil, "NEWER_SCHEMA" o "MIGRATION_FAILED"; Config.found[scope] = lo schema trovato
Config:Account()   Config:Char()            -- le tabelle di lavoro (copie, se in sola lettura)
Config:Get(path)                            -- "char.settings.featuredCategory"
Config:Set(path, value) -> ok, reason       -- emette CONFIG_CHANGED(path); "READONLY", "BAD_PATH", "BAD_VALUE"
Config.CharKey(name, realm) -> "Nome-Realm" | nil
Config:MyCharKey()                          -- quella registrata nella sessione; altrimenti quella del client, solo se
                                            -- Compat.Player.Identified() e se la salvata non dice di più (ADR 0021, punto 4);
                                            -- altrimenti quella salvata nel CharDB, altrimenti nil 🔍
Config:UpdateCharacter(now) -> ok, reason   -- (L.3b) registra il personaggio quando il client dice chi è, e di nuovo se la chiave
                                            -- cambia; "WAIT" = non l'ha ancora detto, e non si scrive nulla
Config:RegisterCharacter(now) -> ok, reason -- myChars, guid, firstSeen/lastSeen, charKey e createdAt del CharDB; emette
                                            -- CHARACTER_REGISTERED(charKey, late); "NOT_LOADED", "NO_CHARKEY", "UNDECIDED"
Config:SetAsideFormer(now) -> bool          -- (D-65, D-66) i dati di un personaggio cancellato con lo stesso nome vanno in char.former
                                            -- e Config:Char() è un'altra tabella, da zero (SPEC-04 §10.2.1)
Config:PutHistory(history) -> vecchia       -- (E.3) una tabella nuova con la storia data e tutto il resto di adesso, al suo posto con
                                            -- una sola assegnazione; dà quella di prima, intatta
Config:PutBack(vecchia)                     -- (E.3) rimette quella
Config.MAX_JOINED = 20                      -- (E.3) gli id in char.joined
Config:SayRecreated() -> bool               -- WARN_RECREATED, al login che l'ha fatto
Config.undecided                            -- true mentre si aspetta il tempo giocato per sapere di chi sono i dati: MyCharKey è nil
Config:SetPlayed(seconds|nil, now) -> bool  -- il tempo giocato secondo il gioco, da Core/Played.lua: decide chi aspettava, poi lo salva;
                                            -- nil = il gioco non risponde, e non si aspetta più
Config:IsPlaying(key) -> bool               -- il personaggio che gioca, anche prima che sia in myChars (S.3, era Viewer.IsMine)
Config:IsMyChar(charKeyOrGuid) -> bool      -- regola anti-alt (§8.5)
Config:WarnReadOnly() -> bool               -- WARN_NEWER_SCHEMA e/o WARN_MIGRATION_FAILED, una volta per sessione (al login, con ns.OnEnable)
Config:SayMoved() -> bool                   -- WARN_DATA_MOVED al login che ha portato i dati allo schema nuovo (SPEC-04 §10.6, punto 11)
Config.ValidateEvent(ev) -> ok, reason      -- un evento di SPEC-04 §10.4: "NOT_TABLE", "BAD_ID", "BAD_RULE", "BAD_TIME", …
Config.Sanitize(scope, db, now) -> n        -- riporta `db` dentro le regole; n = i problemi trovati
Config.SetAside(db, from, why, value, now)  -- mette un valore in char.bad (anche `Ledger` e la coda delle celebrazioni)
Config.Repair.Table, Config.Repair.SetAside -- le stesse due, pure: l'ora e `tell(text, soloLog)` come argomenti
Config.issues, Config.issueCount            -- i problemi trovati al caricamento (inglese, senza nomi; i primi 50, e il totale)
Config.EstimateSize(value) -> byte          -- stima delle dimensioni salvate (/azp stats, /azp debug)
Config:DebugLines()
```

`Config:Set` scrive solo le impostazioni (`account.settings.*`, `char.settings.*`) che hanno una regola in `Config.rules`: ogni impostazione porta la sua regola con la sua milestone, e M1 non ne ha. I campi di dati appartengono ai loro moduli (`Ledger`, `Boost`), che li scrivono direttamente. `Init` chiama `Config:UpdateCharacter(Compat.Time.Server())` al `PLAYER_LOGIN`, dopo il controllo Forever e prima delle funzioni di avvio, e poi nei momenti del punto 4 del ciclo di vita (§9.7). Nelle build di sviluppo (`Config.DEV`, anche nei test offline, che caricano il checkout) il log va anche in chat (§9.7.3).

#### 9.7.9 `Data/Ladder.lua` (M1.6)

```lua
Ladder.CATEGORIES = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }   -- ordine fisso, anche di `pts` nei profili
Ladder.CATEGORY_NAMES = { VAN = "Vanguard", DEL = "Delver", ... }   -- nomi propri, non tradotti (ADR 0010 punto 3)
Ladder.FAMILIES = { { id = "FORGE", name = "Forge Origins", dot = "white" }, ...,
                    { id = "ASCENSION", name = "Eternal Ascension", dot = "orange" } }   -- 5, dalla più bassa (M2.11)
Ladder.TIERS = { { id = "WOOD", name = "Wood", family = "FORGE" }, ...,
                 { id = "DRAGONITE", name = "Dragonite", family = "MYTH" } }   -- i 26 rank di materiale
Ladder.DIVISIONS = { "IV", "III", "II", "I" }    -- IV = ingresso, I = vertice (Q2)
Ladder.STEPS = 104   Ladder.GLOBAL_FACTOR = 8   Ladder.SEATS = 100   -- × 8 da M2.12
Ladder.GROWTH = 1.048                         -- Q31, punto unico (con le soglie degli apex)
Ladder.GROWTH_STEP = 0.0004   Ladder.GROWTH_FROM = 24   -- M2.12: la crescita sale dopo Bronze I (§6.3)
Ladder.LEGEND_THRESHOLD = 2210000             -- Q11, punto unico (Global: × 8)
Ladder.APEX = { { id = "CHALLENGER", name = "Challenger", threshold = 571940, family = "ASCENSION" }, ...,
                { id = "LEGEND", name = "Legend", threshold = Ladder.LEGEND_THRESHOLD, family = "ASCENSION" } }   -- 9, dal più basso
Ladder.THRESHOLDS = { 0, 100, 200, ... }      -- le 104 soglie di categoria, calcolate al caricamento
Ladder.Threshold(step, global) -> PP         -- soglia dello step 1..104 con la formula di §6.3 (× 8 se global); nil, "BAD_STEP"
Ladder.StepOf(pp, global) -> 1..104          -- nil, "BAD_PP" se pp non è un numero finito ≥ 0
Ladder.StepInfo(step) -> tierIndex, divisionIndex, tierId, familyId   -- nil, "BAD_STEP"
Ladder.ApexFor(pp, global) -> list           -- gli id apex con soglia ≤ pp (i posti si assegnano in M6); nil, "BAD_PP"
Ladder.SILVER_IV_STEP = 33                   -- per il bonus varietà di §6.4
```

Lo step 1 è Wood IV (soglia 0), lo step 104 è Dragonite I. I nomi mostrati vengono dalle chiavi `RANK_<ID>` e `FAMILY_<ID>` del locale; `name` resta il nome inglese. `peak` salva gli step ([SPEC-04 §10.1](SPEC-04-data-model.md)). Le soglie si arrotondano alla decina più vicina (metà per eccesso) e coincidono con la tabella di §6.3, che `Tests/test_ladder.lua` riporta per intero. Il campo degli apex si chiama `threshold` e non `min`: `test_compat` segnala i nomi delle funzioni del client anche come chiavi. `Config.CATEGORIES` e `Config.MAX_STEP` (caricati prima, in `Core/`) restano uguali a `Ladder.CATEGORIES` e `Ladder.STEPS`, e un test lo controlla.

#### 9.7.10 `Domain/Scoring.lua` (M1.6)

```lua
Scoring.Rank(pp, global) -> { step, tier, tierIndex, family, division, divisionIndex, threshold, nextThreshold, toNext }
                                             -- tier = id del rank di materiale, family = id della famiglia (M2.11), division = "IV" … "I"; nextThreshold nil e toNext 0
                                             -- a Dragonite I; nil, "BAD_PP"
Scoring.GlobalPrestige(points) -> gp, n      -- §6.4: floor(Σ PP × (20 + n) / 20), n = categorie con PP ≥ Silver IV;
                                             -- points per categoria (char.points) o lista nell'ordine di CATEGORIES (pts)
Scoring.LowLevelDivisor(pl, l, gap) -> d     -- pl − l se ≥ gap (default 10), altrimenti 1; 1 se manca un livello (§8.7)
Scoring.DR(occurrence, steps) -> m           -- 1ª = 1, 2ª = 0.75, 3ª = 0.5, 4ª = 0.25, dalla 5ª 0.10 (§8.2)
Scoring.CapRemaining(cap, used) -> pp        -- cap − used, mai sotto 0; math.huge senza cap
Scoring.EventPoints(rule, raw, ctx, s) -> pp, why   -- la catena di §8.1 (SPEC-04 §10.7); raw è un numero, una funzione
                                             -- (ctx) o nil (rule.points); s = { voidWhy, occurrence, counted, capUsed,
                                             -- dr, gap }, why nil se i punti contano
```

`dr` e `gap` sono le costanti `DR` e `LOW_LEVEL_GAP` del ruleset (M1.7); finché mancano valgono `Scoring.DR_STEPS` e `Scoring.LOW_LEVEL_GAP`. Il GP si calcola con numeri interi perché `Σ × 1.15` in virgola mobile può dare 23 666,999… e perdere un punto con `floor`.

#### 9.7.11 `Domain/Ruleset.lua` e `Data/Ruleset_v1.lua` (M1.7)

```lua
ns.Rulesets[rv] = { rv, format, constants, rules }   -- formato in SPEC-04 §10.7
ns.Rulesets[rv] = { rv, base, changes }       -- oppure una versione derivata, risolta al caricamento di Ruleset.lua
Ruleset.Current() -> rv                       -- il più alto caricato: vale per gli eventi nuovi
Ruleset.Get(rv) -> ruleset | nil
Ruleset.Rule(rv, ruleId) -> rule | nil
Ruleset.RuleName(ruleId) -> testo           -- RULE_<ID>; "Altra attività" per una regola che questa versione non conosce
Ruleset.Points(rv, ruleId, ctx) -> raw, reason   -- raw ≥ 0, anche decimale; 0 e "UNKNOWN_RV" | "UNKNOWN_RULE" | "OFF" | "BAD_POINTS";
                                             -- la funzione dei punti riceve una copia di ctx
Ruleset.Constant(rv, name) -> value          -- APEX_MIN_VR (Q10), DR, LOW_LEVEL_GAP (una tabella torna come copia);
                                             -- nil, "UNKNOWN_RV" | "UNKNOWN_CONSTANT"
Ruleset.RuleIds(rv) -> list                   -- in ordine alfabetico; vuota per una rv sconosciuta
Ruleset.Validate(ruleset, catalog) -> problems   -- vuoto = valido; catalog (facoltativo) = gli id di SPEC-03; usato dai test e,
                                             -- nelle sole build di sviluppo, al login sul ruleset più nuovo (#129)
Ruleset.Derive(baseRv, rv, changes) -> ruleset   -- copia profonda della base con le modifiche; la base non cambia;
                                             -- nil, "UNKNOWN_RV" | "BAD_RV" | "BAD_CHANGES"
Ruleset.ResolveDeclarations()                -- le versioni { rv, base, changes } diventano complete, dalla più bassa
Ruleset.FAMILIES   Ruleset.BOOST   Ruleset.WINDOWS   -- gli elenchi di SPEC-04 §10.7 (famiglie di §8.2 con le loro regole)
```

Una regola sconosciuta o una `rv` sconosciuta danno 0 punti e una riga di `Log.Warn`, mai un errore; l'evento resta nel ledger, e uno già salvato tiene i punti che aveva ([SPEC-04 §10.8](SPEC-04-data-model.md)). `Data/` si carica prima di `Domain/`, perciò un file `Data/Ruleset_v<N>.lua` non può chiamare `Ruleset.Derive`: registra la dichiarazione `{ rv = N, base = M, changes = … }` e `Domain/Ruleset.lua` la risolve quando si carica (una dichiarazione che non si risolve viene tolta e finisce nel log). Le regole non dipendono dagli switch di `Core/Features.lua`: gli switch accendono i tracker, e un ricalcolo dà lo stesso risultato in ogni build.

#### 9.7.12 `Core/Hash.lua` (M1.8)

```lua
Hash.SHA256(msg) -> 32 byte | nil, reason    -- FIPS 180-4, con la libreria `bit` del client
Hash.ToHex(bytes)   Hash.SHA256Hex(msg)
Hash.Short(msg, n) -> hex                    -- i primi n caratteri esadecimali (default 8) di SHA-256(msg)
Hash.Fast(s, from) -> intero a 32 bit        -- non crittografico: solo per i digest di rete (M4); from (facoltativo)
                                             -- continua da un hash: Fast(b, Fast(a)) == Fast(a .. b) (M4.5)
```

Modulo puro: la libreria `bit` del client si legge alla chiamata, quindi un client senza di essa fa fallire una chiamata (`nil, "no bit library"`), mai l'addon. `Tests/test_hash.lua` prova i vettori di FIPS 180-2. La libreria `bit` di WoW Forever ha `band`, `bor`, `bxor`, `bnot`, `lshift`, `rshift` e `arshift`, con risultati senza segno, ma **non ha `ror`, `rol` né `tobit`** (visto in gioco il 2026-11-29). Prima `Hash` pretendeva `bit.ror`, così in gioco ogni `eventId` falliva e il registro rifiutava ogni evento (`NO_HASH`). Ora, senza `ror`, la rotazione si fa con l'aritmetica (`Hash.RorArith`, esatta nei double di Lua). Il mock imita la libreria di Forever; `Mock.LuaBitOp()` dà quella completa, e il digest è lo stesso con tutte e due.

#### 9.7.13 `Domain/Ledger/` (M1.8, in parti da S.6)

Da S.6 è una cartella con un file per compito. Chi sta fuori usa un nome solo, `ns.Ledger`, con le stesse funzioni e gli stessi valori di prima. I file si caricano in quest'ordine, e ognuno usa solo quelli che lo precedono:

| File | Nome | Che cosa fa |
|---|---|---|
| `Events.lua` | `ns.LedgerEvents` | Un evento: l'id, le chiavi, la categoria, il giorno e la settimana, l'ordine `(t, id)` del ledger. **Puro** |
| `Windows.lua` | `ns.LedgerWindows` | I punti di un evento, con ciò che la sua finestra ha già contato: ripetizioni, `perKey`, `maxCount`, cap; l'evento che arriva in ritardo. **Puro** |
| `Compaction.lua` | `ns.LedgerCompaction` | Quali eventi diventano righe di `compact`, e che cosa dicono quelle righe: segno d'acqua, totali, elenco. **Puro** |
| `Index.lua` | `ns.LedgerIndex` | Ciò che si sa di tutti gli eventi insieme: chi può entrare (`DUP`, `ONCE`, `STALE`), dove va e quanto dà, il ricalcolo completo. **Puro** |
| `Digest.lua` | `ns.LedgerDigest` | Ciò che la rete dice del ledger: l'impronta per blocchi di giorni, il riassunto, i `peak` senza SIM. **Puro** |
| `Ledger.lua` | `ns.Ledger` | La porta: legge il client, scrive i dati salvati, emette gli eventi del bus, tiene la memoria della sessione e fa le letture |

- **Puro** vuol dire che la parte riceve gli eventi, le regole e il tempo: niente gioco, orologio, impostazioni, log, dati salvati cercati da sé. Le regole sono una porta con `Rule`, `Points` e `Constant`, la stessa di `ns.Ruleset`, che `Ledger.lua` passa. Scrive solo nelle tabelle che riceve, e chi chiama sa che cosa è cambiato da ciò che torna o da una funzione che le passa (`touched`, il giorno di un evento riscritto; `aside`, un evento messo da parte). Lo controllano `tools/check_layers.py` (`PURE`) e `Tests/test_ledger_parts.lua`, che fa girare le cinque parti in un mondo con la sola libreria di Lua.
- **Le promozioni e i `peak` restano nella porta**: scrivono nei dati salvati ed emettono un evento tra una scrittura e l'altra, e quell'ordine è ciò che gli altri vedono.
- **La tabella del personaggio può cambiare durante la sessione** (`Config:SetAsideFormer`): `Ledger.lua` chiede `Config:Char()` a ogni chiamata, e l'indice sa di quale tabella è; con un'altra si rifà.
- Il lavoro lungo della rete (`Digest`, `Summary`) è diviso in pezzi di `Ledger.PIECE` eventi. Le parti chiamano una pausa che ricevono; è la porta che sa se il ledger è cambiato nel frattempo e ricomincia.
- `Tests/test_ledger_parts.lua` tiene scritte le funzioni e i valori fissi di `ns.Ledger`. `Tests/test_ledger_orders.lua` tiene scritti punti, `peak`, promozioni, impronta e riassunto di quattro sequenze di eventi in sei ordini, presi dal codice di prima di S.6: cambiano solo se cambia una regola.

```lua
Ledger.BUCKET = 60   Ledger.HORIZON = 30 giorni   Ledger.MAX_EVENTS = 5000   Ledger.KEEP = 8 giorni
Ledger.COMPACT_DELAY = 10   Ledger.COMPACT_EVERY = 1 giorno            -- SPEC-04 §10.3
Ledger.EventId(charKey, ruleId, k, t, once) -> 16 hex | nil  -- SPEC-04 §10.5; nil se manca una parte o il bit
Ledger.Subject(k) -> string                  -- la parte di k prima di "#" ("" per nil)
Ledger.Key(ruleId, k) -> "ruleId:soggetto"   -- la chiave di oneTime, di compact e del DR (compact
                                             -- senza "@<t>" per un turn-in ripetibile, SPEC-04 §10.1)
Ledger.CategoryOf(ruleId) -> cat | nil       -- il prefisso del ruleId
Ledger.DayIndex(date) -> dy                  -- giorni dal 1970-01-01 della data { year, month, day }; nil se non valida
Ledger.WeekIndex(dy) -> wk                   -- settimana che inizia il lunedì (Q23): floor((dy + 3) / 7)
Ledger:Start()                               -- Recompute, che costruisce anche gli indici in memoria (una volta sola, #127;
                                             -- in sola lettura solo gli indici, dai punti salvati), timer della compattazione
Ledger:Record(ruleId, k, c, opts) -> ev | nil, reason
                                             -- per i tracker: t = Compat.Time.Server(), rv = Ruleset.Current(),
                                             -- c.pl = Compat.Player.Level(), c.gmx = Boost:Context(c.pl).gmx (c.pl per
                                             -- il backfill), c.dy dal calendario del realm se la regola ha una famiglia
                                             -- (i giorni si contano dalla mezzanotte del realm, #101);
                                             -- why: opts.why "BOOST:*" del tracker, altrimenti Boost:Judge (mai per il
                                             -- backfill), altrimenti anti-alt ("ALT" se c.o è in myChars);
                                             -- opts = { t, tl (default 1, §11.2), w, src, why, span } (span: §9.7.14);
                                             -- reason in più: "NO_CHARKEY" | "NO_HASH"
Ledger:Append(ev, now) -> ok, reason         -- un evento completo (test, backfill); now facoltativo (orizzonte);
                                             -- reason: "DUP" | "ONCE" | "READONLY" | "STALE" | "BAD_EVENT" | "NOT_LOADED"
Ledger:Recompute(opts) -> points             -- da compact + ledger; non abbassa mai points né peak (SPEC-04 §10.6, §10.8);
                                             -- opts = { allowLower } (solo per ClearSim); { always } manda
                                             -- LEDGER_RECOMPUTED in ogni caso (E.3: i dati sono altri)
Ledger:Compact(now) -> moved                 -- SPEC-04 §10.3; 0, "READONLY" in sola lettura
Ledger:ScheduleCompaction(now)               -- il timer "ledger" di §10.3
Ledger:ClearSim() -> removed | nil, reason   -- solo build di sviluppo (Q22): toglie gli eventi SIM, libera le loro
                                             -- chiavi una tantum e ricalcola con allowLower; "NOT_DEV" | "READONLY"
Ledger:Points()   Ledger:Peak()              -- copie
Ledger:GP() -> gp, n
Ledger:IsConsumed(ruleId, subject) -> bool   -- già nel set oneTime; un turn-in ripetibile: nel ledger, o
                                             -- non più recente dell'ultimo evento compattato
Ledger:Iterate(filter) -> iteratore          -- eventi dal più recente; filter = { cat, ruleId, why } (why = false: contati)
Ledger:Size() -> { events, compact, oneTime, bad }
Ledger:Digest(yield) -> { n, h } | nil       -- SPEC-04 §10.8, per blocchi di giorni; yield (facoltativo): quello di un
                                             -- lavoro di Jobs, chiamato tra un pezzo e l'altro (M4.5)
Ledger:Summary(yield) -> riassunto | nil     -- SPEC-04 §10.8: ciò che la rete dice del ledger, senza SIM; da non modificare
Ledger:IsRead() -> bool                      -- i due qui sopra non hanno nulla da rileggere
Ledger:IsRecounted() -> bool                 -- il ricalcolo del login è stato fatto
Ledger:DebugLines()
Ledger.rejected   Ledger.lowered   Ledger.lastCompact   -- contatori della sessione per /azp debug
```

Dopo ogni aggiunta accettata in fondo al ledger: `LEDGER_APPENDED`, poi `POINTS_CHANGED` per la categoria (se i punti cambiano), poi `PROMOTION` per la categoria e per il Global se il loro `peak` sale: **un evento per ognuno**, dallo step di prima a quello nuovo, anche quando salta più step. Un evento aggiunto prima di eventi già presenti nella **sua finestra** (una famiglia limitata, ordine `(t, id)`) fa ricalcolare solo quelli, mai tutto il ledger ([SPEC-04 §10.8](SPEC-04-data-model.md)); in ogni altro caso non cambia il DR né i cap di nessun altro, e i punti si sommano come in fondo (M2.7: il backfill aggiunge migliaia di eventi una tantum nello stesso secondo). Il ricalcolo emette `POINTS_CHANGED` e `PROMOTION` per quello che cambia. Ogni rifiuto emette `LEDGER_REJECTED`. In sola lettura `Record` e `Append` rispondono `READONLY` e non contano nulla; il giocatore lo legge una volta per sessione (`WARN_READ_ONLY`).

#### 9.7.14 `Domain/Boost/` (M1.9, la regola e i suoi occhi da S.7)

Da S.7 è una cartella con due file. Chi sta fuori usa un nome solo, `ns.Boost`, con le stesse funzioni e gli stessi valori di prima:

| File | Nome | Che cosa fa |
|---|---|---|
| `Rule.lua` | `ns.BoostRule` | La regola: livelli, trigger, span, flag, il verdetto, le violazioni che cercano gli altri, la pulizia. **Puro** |
| `Boost.lua` | `ns.Boost` | Gli occhi e la porta: legge gruppo, targhette, aure, registro delle quest e standing, tiene i timer e la memoria della sessione, scrive lo stato del personaggio, emette `BOOST_CHANGED` e risponde agli altri |

- **Puro** vuol dire che la regola riceve lo stato, l'evento, i livelli e il tempo: niente gioco, orologio, impostazioni, dati salvati cercati da sé. Nomina solo il modulo *Safe* di azeroth-lib, per rifiutare un valore secret. Gli altri giocatori la ripetono sugli eventi che ricevono (A19), quindi non deve poter leggere questo client. Lo controllano `tools/check_layers.py` (`PURE`) e `Tests/test_boost_parts.lua`, che la fa girare in un mondo con la sola libreria di Lua.
- **Il limite di questo client è un argomento** (`limit`): viene dal level cap del gioco, e lo passa `Boost.lua`. `ViolatesG` e `Violations` non ne prendono uno: usano `MAX_LEVEL`, fisso, uguale per tutti.
- **La tabella del personaggio può cambiare durante la sessione** (`Config:SetAsideFormer`): `Boost.lua` chiede lo stato a ogni chiamata, anche quando scatta un timer, e non lo tiene. Quando succede (`CHARACTER_REGISTERED` con `late`) guarda di nuovo il gruppo: nella tabella nuova nessun boost del gruppo è aperto, e il client può non dire più nulla del roster.
- **Gli occhi sono un file solo**: gruppo, targhette, aure, quest e standing usano lo stesso livello, lo stesso stato e la stessa rilettura (`refresh`), e l'ordine tra un'ultima lettura e il cambio di stato è ciò che decide un verdetto.
- `Tests/test_boost_parts.lua` tiene scritte le funzioni e i valori fissi di `ns.Boost`.

Le funzioni del primo blocco stanno in `Rule.lua` e `ns.Boost` le ripete con lo stesso nome; i valori che riguardano le letture (`SCAN_HZ`, `LEVEL_WAIT`, `LEVEL_TRIES`, `REP_DELAY`, `QUEST_DELAY`) stanno in `Boost.lua`. `Rule.lua` ha in più, per gli occhi: `IsReadable`, `PlayerLevel`, `IsState`, `LastSpan`, `NextExpiry`, `FlagWhy`, `QuestOf`.

```lua
-- la regola, pura (il tempo è un argomento; un valore secret si salta, mai letto)
Boost.LEVEL_GAP = 10   Boost.ASSIST_WINDOW = 60 (Q12)   Boost.SCAN_HZ = 2   Boost.MAX_LEVEL = 50
                                             -- MAX_LEVEL è il limite fisso di ViolatesG; quello di questo client viene
                                             -- dal level cap del gioco (Compat.Player.MaxLevel() - LEVEL_GAP)
Boost.LEVEL_WAIT = 5   Boost.LEVEL_TRIES = 12   Boost.REP_DELAY = 1   Boost.QUEST_DELAY = 1
Boost.HORIZON = 1 giorno   Boost.MAX_SPANS = 200   Boost.MAX_FLAGS = 200
Boost.TRIGGERS = { "G", "A1", "A2", "A3", "A4" }   -- l'ordine di priorità quando ne valgono più d'uno
Boost.New() -> state                         -- { spans, quests, reps }: la forma di CharDB.boost (SPEC-04 §10.1)
Boost.IsFarAbove(pl, level, limit) -> bool   -- level ≥ pl + 10 o -1 (🔍 V19); sempre false con pl ignoto o sopra
                                             -- limit (l'ultimo livello con la regola accesa; senza, MAX_LEVEL)
Boost.GroupTrigger(pl, levels, limit) -> bool   -- G: un membro IsFarAbove; false (secret, ignoto) si salta (Q25)
Boost.ContextFields(pl, levels) -> pl, gmx   -- gmx = il livello più alto del gruppo, giocatore compreso (pl da solo,
                                             -- -1 se c'è un "??")
Boost.Signal(state, trigger, now) -> bool    -- A1, A2, A3: attivo per ASSIST_WINDOW s; dentro la finestra la allunga
Boost.SetGroup(state, on, now)               -- G: apre uno span senza fine, o chiude quello aperto a now
Boost.EndAll(state, now)                     -- chiude tutto (il giocatore arriva al 51)
Boost.IsBoosted(state, now) -> bool, trigger
Boost.WasBoosted(state, from, to) -> bool, trigger   -- uno span ha toccato [from, to] (encounter: da START a END)
Boost.FlagQuest(state, questID, now, trigger)   Boost.FlagRep(state, factionID, now, trigger)   -- il primo resta
Boost.Verdict(state, rule, ev, span, limit) -> why | nil    -- "BOOST:G" … "BOOST:A4" secondo rule.boost (§8.6.2), vedi sotto
Boost.ViolatesG(c) -> bool                   -- il contesto di un evento viola G: ciò che ricalcola un peer (§8.6.3);
                                             -- solo il contesto e MAX_LEVEL: nulla di letto dal client locale
Boost.Violations(events) -> ids              -- gli eventi a punti (pp > 0, senza why, non backfill) che violano G: un
                                             -- profilo con almeno uno è Flagged per i peer (A19; i livelli di fiducia
                                             -- arrivano con SPEC-05 in M4/M5)
Boost.Prune(state, now) -> n                 -- al login: span chiusi da più di HORIZON, voci non valide, oltre i limiti

-- gli occhi e la porta
Boost:Start()                                -- GROUP_ROSTER_UPDATE, UNIT_LEVEL (party/raid), PLAYER_LEVEL_UP,
                                             -- PLAYER_ENTERING_WORLD, ZONE_CHANGED_NEW_AREA,
                                             -- QUEST_LOG_UPDATE, UNIT_QUEST_LOG_CHANGED("player"), UPDATE_FACTION,
                                             -- PLAYER_LOGOUT; UNIT_AURA del solo giocatore (Compat.Auras.Watch), e
                                             -- solo dove la regola è accesa;
                                             -- il combattimento da RESTRICTIONS_CHANGED("combat"); scansione A1/A2 a
                                             -- 2 Hz (ns.Timers, chiave "boost.scan") solo in combattimento, fuori dalle
                                             -- istanze, dove la regola è accesa; timer "boost" alla fine della
                                             -- finestra, "boost.levels" finché il livello di un membro è ignoto
Boost:BeforeChange(fn)                       -- fn() prima che (boosted, trigger) cambi, e al logout: per chi legge dopo
                                             -- ciò che è successo prima (la reputazione di Adventurer); le quest che Boost
                                             -- deve ancora leggere le legge lui, negli stessi momenti
Boost:Now() -> bool, trigger                 -- mai sopra il limite (livello 51 o più con il cap a 60)
Boost:Context(pl) -> { pl, gmx }             -- i campi di contesto di ogni evento (pl facoltativo: quello del tracker)
Boost:Reason() -> { trigger, level, name, helper, remaining } | nil   -- il motivo per l'indicatore (M3.4); il nome
                                             -- dell'aiutante resta solo in memoria
Boost:Span(from, to) -> bool, trigger        -- WasBoosted sullo stato corrente
Boost:Judge(rule, ev, span) -> why | nil     -- Verdict sullo stato corrente (lo chiama Ledger:Record)
Boost:QuestTainted(questID) -> bool          -- un obiettivo è avanzato mentre eri BOOSTED
Boost:RepTainted(factionID) -> bool
Boost:ClearQuest(questID)                    -- dopo il turn-in o l'abbandono (tracker di M2)
Boost:QuestAccepted(questID)                 -- quest presa: se prima era uscita dal registro, non era un turn-in
Boost:ClearRep(factionID)                    -- dopo lo standing successivo registrato (tracker di M2)
Boost:SyncReputation()                       -- confronta subito gli standing, mentre BOOSTED: lo chiama il tracker che
                                             -- giudica a UPDATE_FACTION (M2.4)
Boost:TradeFrom(level) -> why | nil          -- A4
Boost.State() -> state                       -- lo stato vivo (test, /azp debug): non va modificato da fuori
Boost:DebugLines()
```

Uno span copre i secondi `a ≤ t < b`: un segnale a `t` copre da `t` a `t + 59`, e uno span G chiuso a `t` non copre più `t` (un evento dello stesso secondo, dopo l'uscita del membro, conta). `Verdict` (`ev = { t, c, k, src }`, `span` dal tracker, tutto facoltativo):

| Prima di tutto | Risultato |
| --- | --- |
| `src = "BF"` (backfill, §8.6.3) | mai annullato |
| `ViolatesG(c)`, oppure `c.gmx` IsFarAbove `c.pl` con il limite di questo client | `"BOOST:G"`: nessun evento contato viola G, quindi i peer non trovano violazioni nei profili onesti |
| `c.pl` sopra il limite (51 o più con il cap a 60) | mai annullato |
| `span.giver` (il livello di chi ti ha dato oggetti o oro in un trade) IsFarAbove | `"BOOST:A4"` |

| `rule.boost` | Annullato se |
| --- | --- |
| `instant` | BOOSTED a `ev.t` |
| `encounter` | uno span ha toccato `[span.from, span.to]` (`ENCOUNTER_START`…`ENCOUNTER_END`; senza `to` fino a `ev.t`, senza `from` a `ev.t`) |
| `run` | `span.bossVoid` è il `"BOOST:*"` di un boss della run, oppure BOOSTED a `ev.t` |
| `quest` | BOOSTED a `ev.t`, oppure la quest (`span.quest`, o il `k` `q:<id>` / `qr:<id>@…`) ha il flag |
| `rep` | BOOSTED a `ev.t`, oppure la fazione `span.faction` ha il flag |

Gli span e i flag di quest e reputazione sono salvati nel CharDB (`boost`, [SPEC-04 §10.1](SPEC-04-data-model.md)), così sopravvivono a `/reload` e logout; in sola lettura (o prima di Config) lo stato vive solo nella sessione. Al login `Start` pulisce (`Prune`), chiude lo span G lasciato aperto dalla sessione prima e lo riapre se il gruppo lo richiede ancora. I flag si prendono così: quando lo stato diventa BOOSTED `Boost` legge il progresso delle quest e gli standing (`Compat.Quests.Progress`, `Compat.Reputation.Standings`); mentre lo è, una volta per i `QUEST_LOG_UPDATE` e `UNIT_QUEST_LOG_CHANGED` dello stesso secondo (`QUEST_DELAY`) e una per gli `UPDATE_FACTION` (`REP_DELAY`, [#96](https://github.com/Finland6738/azeroth-prestige/issues/96)), ogni quest il cui progresso è salito e ogni fazione il cui standing è salito riceve il flag del trigger attivo; un ultimo confronto quando lo stato finisce, e anche prima che il trigger cambi e al logout. Il registro delle quest si legge subito, senza aspettare, dove una lettura dopo darebbe un altro verdetto: quando il numero di righe o di quest è cambiato (`Compat.Quests.Count`: una chiamata, nessuna tabella), quando lo stato può finire prima della lettura, quando un evento di regola `quest` si giudica (`Judge`), quando si chiede o si toglie un flag (`QuestTainted`, `ClearQuest`; dopo questo anche l'evento successivo legge subito, perché una quest nuova può avere preso il posto di quella tolta). **Un client rimasto fermo**: il progresso tra due letture appartiene allo stato della prima, quindi un turn-in che arriva quando il tempo del boost è finito e nessuno ha ancora riletto legge prima di giudicare. Una quest che aveva un obiettivo da finire, non compare più nella lettura e per `IsOnQuest` non è più nel registro è uscita finita, oppure abbandonata: `Boost` la ricorda solo in memoria, `Judge` le dà il flag al suo turn-in, `ClearQuest` e `QuestAccepted` la dimenticano. Una risposta illeggibile non toglie punti (Q25). L'Adventurer, che chiama abbandono un'uscita dal registro senza turn-in entro 2 s, aspetta ancora una volta quando ne sono passati più di 3. Limiti dichiarati: una quest che si può consegnare con un obiettivo facoltativo da finire, consegnata proprio mentre il client era fermo sulla fine del boost, è annullata; un progresso che sale e torna indietro nello stesso secondo non si vede. Una quest presa mentre eri BOOSTED non riceve il flag per quello che aveva già. Ogni cambio di `(boosted, trigger)` emette `BOOST_CHANGED(boosted, trigger)`. Le aure del giocatore si leggono solo dove la regola è accesa ([#77](https://github.com/Finland6738/azeroth-prestige/issues/77)): sopra il limite l'evento non si chiede al client. A livello 51 (`PLAYER_LEVEL_UP`) tutti gli span ancora aperti si chiudono.

#### 9.7.15 `Core/Diagnostics.lua` e `Commands/Commands.lua` (M1.10, L.7)

```lua
Diagnostics.Install() -> bool                -- avvolge l'error handler (una volta, al caricamento) e passa al
                                             -- rapporto gli errori Lua che nominano l'addon, senza stack; il precedente
                                             -- li riceve comunque
Diagnostics.Show() -> bool                   -- ns.Report:Text() in un riquadro semplice da copiare (il tema arriva in
                                             -- M3); false se il client non lo costruisce e il rapporto va in chat,
                                             -- con ogni "|" raddoppiato
Diagnostics.ShowText(testo, titolo) -> bool, n -- lo stesso per un testo qualsiasi (l'export dei contenuti, M2.10); senza il
                                             -- riquadro al più CHAT_LINES = 30 righe in chat, poi una che dice quante ne restano
                                             -- fuori (n)
Diagnostics.Open(testo, titolo, riga, perso) -> bool -- (E.2) un testo nel riquadro, con una riga sopra; senza riquadro false, e
                                             -- niente in chat. perso() si chiama una volta, quando il riquadro si chiude o
                                             -- prende il testo di un altro; chi riapre con la stessa funzione non l'ha perso
Diagnostics.Box() -> frame | nil             -- il riquadro, dopo il primo Show
Diagnostics.PlainBox(sotto) -> frame | nil   -- (E.3) un riquadro semplice nuovo, con `sotto` pixel per i pulsanti
Diagnostics.SetNote(frame, testo)            -- (E.3) la riga sopra il testo

AskBox.Open(vista) -> bool                   -- (E.3, Core/AskBox.lua) { title, note, text, fixed, buttons = { { text, run } }, lost }:
                                             -- fixed = il testo non si cambia; lost() quando si chiude o passa ad altro
AskBox.Say(riga, occupato)                   -- cambia la riga; occupato = il primo pulsante è spento
AskBox.Text() -> testo   AskBox.Close()   AskBox.Box() -> frame | nil

ns.Report                                    -- AzerothLib-Report-1.0 (L.7), chiamato direttamente:
ns.Report:Error(testo)                       -- un errore (Log.Error e l'error handler); ne tiene 10 diversi
ns.Report:Clean(testo) -> testo              -- senza percorsi né nomi (Export)
ns.Report:Add(titolo, fn)                    -- una sezione; ci passa addon:AddDebugSection
ns.Report:Text() -> testo                    -- il rapporto, al massimo 30 000 byte

Commands.SIM_MAX = 50
Commands.StatsLines() -> list                -- le righe di /azp stats, tradotte
Commands.LAST_EVENTS = 5                     -- eventi elencati da /azp stats <categoria> (M2.8)
Commands.FindCategory(testo) -> cat | nil    -- id o nome inglese della categoria, maiuscole indifferenti (M2.8)
Commands.CategoryLines(cat) -> list          -- le righe di /azp stats <categoria>, tradotte (M2.8)
Commands.Stats(args)   Commands.Debug()   Commands.Sim(args)
```

Il rapporto è del modulo `AzerothLib-Report-1.0` di azeroth-lib (L.7, [ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md); che cosa nasconde e che cosa no è nella [sua pagina](https://github.com/Finland6738/azeroth-lib/blob/main/docs/wiki/Report.md)). `Core/Diagnostics.lua` lo crea una volta con `New("AzerothPrestige", { version, names, keep = { "Forever" }, maxLines = 0, maxBytes = 30000, maxErrors = 10 })`. L'intestazione (nome, versione, build e Interface del client) è della libreria; seguono gli errori, i più recenti in alto, contati anche se ripetuti non di seguito; poi la sezione **Client** (le righe `addon:`, `client:`, `interface:`, `locale:`, `realm type:`, `switches on:`) e le sezioni di `addon:AddDebugSection`, nell'ordine di registrazione. Testo inglese, non tradotto (ADR 0010 punto 7). `maxLines = 0`: il log del rapporto è la nostra sezione *Log*.

`names` è una funzione nostra che dà **una lista** di testi: la chiave di chi gioca e `Client.Names()` di azeroth-lib (L.5: nome, cognome, realm e gilda in ogni forma che scrive il client, anche ciò che non è ancora sicuro), i personaggi dell'account con `renamedTo`, le controparti e i testimoni del ledger, ciascuno una volta. La libreria taglia le chiavi nelle parti, trova ogni nome con qualsiasi maiuscola e scrive `<name 1>`, `<name 2>`; `keep` dice che `Forever` al posto del realm non è il nome di nessuno, così "WoW Forever" si legge. Se una parte della lista non si può leggere (il client, l'account o il ledger), la funzione dà `nil` e **tutto il rapporto è trattenuto** (`<withheld>`): una lista monca sembrerebbe completa. Se i dati salvati non si sono caricati, account e ledger si leggono così come li ha dati il client e una parte di tipo sbagliato si salta: il rapporto serve proprio a spiegare quell'errore. Lo stesso oltre 20 000 nomi diversi; una voce di più di 500 byte non è un nome e non viene cercata. Il rapporto non contiene chiavi del ledger: un testo come `rc:12345#6789abcd` sarebbe preso per un BattleTag.

| Comando | Cosa fa | Chi |
| --- | --- | --- |
| `/azp`, `/azp help` | Elenco dei comandi | tutti (M1.2) |
| `/azp stats` | Per categoria: descrizione breve, rank, PP, PP alla divisione successiva, e *non ancora contata* se il suo tracker è spento (`Features.Counts`); GP e `N`; eventi del ledger, chiavi di `compact` e dimensione stimata dei SavedVariables (§10.3) | tutti |
| `/azp stats <categoria>` | La riga della categoria (rank, PP, divisione successiva) e i suoi ultimi `LAST_EVENTS` eventi del ledger, dal più recente: età relativa, nome della regola (lo stesso della Cronologia, `Ruleset.RuleName`), PP, motivo di quelli a 0 punti; quelli del backfill sono segnati come importati. `<categoria>` è l'id (`DEL`) o il nome (`Delver`). Un nome sconosciuto, o più parole, risponde con l'elenco delle categorie (M2.8) | tutti |
| `/azp debug` | Report: versione, client, Interface, locale, tipo di realm, switch, ultimi errori, restrizioni, schemi e sola lettura, dimensioni, stato BOOSTED, listener del bus, timer, ultimi avvisi. Nessun nome | tutti |
| `/azp sim <ruleId> [n]` | `n` eventi (1–50, default 1) della regola, registrati con `Ledger:Record` (quindi con verdetto anti-boost, DR e limiti veri), ciascuno con un soggetto diverso (`sim:<ora>-<numero>`), il contesto `sample` della regola, `tl = 0`, `src = "SIM"`, mai trasmessi. Risponde con eventi aggiunti e PP, il motivo di quelli a 0 punti (`WHY_<MOTIVO>`) e il codice di quelli rifiutati | solo build di sviluppo (Q22) |
| `/azp export` | Il testo con i punti e la storia del personaggio, da copiare ([SPEC-04 §10.9.10](SPEC-04-data-model.md)); `content` e `cancel` restano delle build di sviluppo | tutti, con lo switch `backup` (E.2) |
| `/azp import` · `/azp import undo` | Rimette un testo esportato, dopo un'anteprima e un sì; torna a prima dell'ultimo import, per 7 giorni ([SPEC-04 §10.9](SPEC-04-data-model.md)) | tutti, con lo switch `backup` (E.3) |
| `/azp sim clear` | Toglie dal ledger gli eventi `SIM` e ricalcola | solo build di sviluppo (Q22) |

#### 9.7.16 `Core/Values.lua` e `Core/Clock.lua` (S.2)

Le piccole funzioni che erano copiate di file in file, scritte una volta. Ogni file che le usa spesso ne tiene un nome locale, catturato al caricamento: per questo `Core.xml` carica `Values` subito dopo `Features` e `Clock` subito dopo `Compat`. `Values` è **puro** (di fuori nomina solo *Safe*); `Clock` legge il tempo attraverso `Compat`, cercato a ogni chiamata, e sta per questo in un file suo.

```lua
Values.Finite(v) -> bool                   -- numero, né NaN né infinito; non guarda se è secret
Values.IsEpoch(v) -> bool                  -- intero >= 0; non guarda se è secret
Values.WholeOrNil(v) -> v | nil            -- intero >= 0 e leggibile: rifiuta i secret
Values.PositiveWholeOrNil(v) -> v | nil    -- intero >= 1 e leggibile: un id; rifiuta i secret
Values.Copy(v) -> copia                    -- copia profonda dei valori, non delle chiavi; una tabella che contiene sé stessa esaurisce lo stack
Values.SortedKeys(t) -> list               -- le chiavi in ordine, in una lista nuova
Values.SortedKeysInPieces(t, piece, pause) -> list | nil -- lo stesso a pezzi di `piece` chiavi, con pause() tra l'uno e l'altro;
                                           -- nil se pause() risponde true (da `Ledger/Digest` in E.2)
Values.Entries(t) -> n                     -- quante voci; ciò che non è una tabella solleva un errore
Values.EntriesOrZero(t) -> n               -- lo stesso, 0 per ciò che non è una tabella (dati salvati)
Values.Tally(list, name)                   -- un contatore in più
Values.Tallies(list) -> testo              -- "A 3, B 1" (anche Net.Counts)
Values.Subtable(t, name) -> table          -- t[name], creata se non è una tabella
Values.PathParts(path) -> list             -- "char.settings.window" nelle sue parti (S.5)
Values.ParentOf(root, parts, from) -> table, key   -- la tabella che contiene l'ultima parte; nil se una in mezzo manca (S.5)

Clock.Server() -> secondi                  -- l'ora del server come la dà Compat
Clock.Epoch() -> secondi                   -- la stessa per una data salvata: intero >= 0, altrimenti 0
Clock.Steady() -> secondi                  -- per misurare un'attesa: l'orologio monotono, altrimenti quello del server
Clock.Precise() -> millisecondi            -- per le fette di un lavoro lungo
```

Le funzioni di significato vicino ma **diverso** restano nel loro file, con un nome loro e la differenza scritta accanto: `Config.Copy` (copia anche le chiavi e regge i cicli); in `Boost`, `readableFinite` (rifiuta prima i secret) e `finiteNow` (l'ora del server, anche frazionaria o negativa); in `Ledger`, `floorOrZero`; in `Attestation`, `isExactCount` (intero sotto 2^53) e `plainTallies` (i numeri come sono, non con `%d`); in `Sync`, `wholeWithin`, e in `Celebrations/Queue`, `finiteWholeWithin` (che a differenza della prima rifiuta l'infinito).

#### 9.7.17 `Core/Pages.lua` e `Core/HiddenChannel.lua` (S.3)

Chi vuole aprire una pagina non conosce la finestra: la chiede per id, e la risposta è sì o no. La finestra registra che cosa ha; se cambia (il kit la ridisegna in K.5), cambiano solo le registrazioni.

```lua
Pages.Add(id, can, open) -> bool           -- la finestra dice che ha una pagina; lo stesso id sostituisce. can(key) -> true se ora si
                                           -- può aprire, open(key) la apre; false, "BAD_PAGE" per un argomento sbagliato
Pages.Can(id, key) -> bool                 -- si chiede prima, dove una pagina che non si apre non va offerta
Pages.Ask(id, key) -> bool                 -- la apre: true; false se nessuno ha quella pagina o se ora non si può
HiddenChannel.Tell(fn)                     -- Discovery dice come si legge il nome del canale
HiddenChannel.Name() -> testo | false      -- il nome senza il numero finale; false se questa build non ha un canale
```

| Id | Che cosa apre | Chi la registra | Chi la chiede |
| --- | --- | --- | --- |
| `"window"` | La finestra sull'ultima pagina; se è aperta, la chiude | `UI/MainFrame.lua` | `/prestige` da solo (`Init`) |
| `"profile"` | La scheda Profilo com'è, anche se mostra un altro giocatore | `UI/MainFrame.lua` | il clic sul riassunto delle celebrazioni (`ToastView`) |
| `"player"` | La pagina del giocatore `key`; per chi sta giocando il proprio profilo, dopo aver chiuso quella di un altro | `UI/OtherProfile.lua` | la voce nel menu di un giocatore (`UnitMenu`) |

Con la finestra assente o con lo switch `ui` spento ogni risposta è no: `/prestige` è l'aiuto, il menu non ha la voce e il riassunto lascia passare il mouse. Un errore di una pagina non viene fermato qui. Non è un sistema di servizi: un'altra domanda tra due parti si registra dove serve, o è un evento del bus.

### 9.8 Eventi del bus interno (M1)

Regole: nome in `UPPER_SNAKE`, nella forma `<AREA>_<FATTO>` al passato; argomenti posizionali, valori semplici o tabelle salvate da **non modificare**; gli eventi di gioco non passano dal bus (gli adattatori li ricevono con AceEvent). Uno step che aggiunge un evento lo aggiunge a questa tabella e a `Bus.EVENTS`.

| Evento | Argomenti | Emesso da | Ascoltato da (M1, poi) |
| --- | --- | --- | --- |
| `CONFIG_LOADED` | `readOnly` (bool) | `Config:Load` | `Ledger` |
| `CONFIG_CHANGED` | `path` | `Config:Set` | UI (M3), `Discovery` (M4.3) e `Sync` (M4.5), solo con `network` acceso; `Overlay` (M4.9, solo con `badges` acceso) |
| `CHARACTER_REGISTERED` | `charKey`, `late` | `Config:RegisterCharacter`: al login o quando il client dice chi è il giocatore, e di nuovo se la chiave cambia (L.3b). `late` è `true` solo se la tabella salvata è diventata un'altra con i moduli già partiti: i dati di un personaggio cancellato messi da parte (D-65, D-66), un import o il suo annullamento (E.3) | `Trackers/Base` e `Backfill`, per ciò che aspettava una chiave; `Boost`, solo con `late`, per guardare di nuovo il gruppo; `Celebrations/Queue`, solo con `late`, per fermare ciò che si mostrava (E.3); `ProfileStore` (M4.4) e `Sync` (M4.5), solo con `network` acceso; `Overlay` (M4.9, solo con `badges` acceso) |
| `CORE_READY` | — | `Init`, dopo le funzioni di avvio | tracker (M2), rete (M4) |
| `RESTRICTIONS_CHANGED` | `key`, `value` (`key`: `combat`, `encounter`, `chatLockdown`, `restrictedMap`, `trial`) | `Restrictions` | `Boost`; `Net`, la coda di invio (M4.3, solo con `network` acceso), celebrazioni (M3) |
| `BOOST_CHANGED` | `boosted`, `trigger` | `Boost` | avviso di [§14.8](SPEC-08-ui-badges.md) (M3) |
| `LEDGER_APPENDED` | `ev` | `Ledger` | cronologia (M3), `Attestation` (M4.6, solo con `network` acceso) |
| `LEDGER_REJECTED` | `reason`, `ruleId` | `Ledger` | nessuno in M1 (i contatori di `/azp debug` sono in `Ledger.rejected`) |
| `POINTS_CHANGED` | `cat`, `old`, `new` | `Ledger` | UI (M3) |
| `PROMOTION` | `cat` (o `"GP"`), `fromStep`, `toStep`, `t`, `src` | `Ledger` | celebrazioni (M3), `Sync` (M4.5, solo con `network` acceso), `Overlay` (M4.9, solo con `badges` acceso, un momento dopo: i `peak` si stanno ancora aggiornando); uno per categoria e uno per il Global, anche per un salto di più step; `src = "BF"` quando la promozione nasce da un evento del backfill (M2.7), che le celebrazioni saltano |
| `LEDGER_RECOMPUTED` | `points` | `Ledger:Recompute`, e un evento aggiunto fuori ordine nella sua finestra | UI (M3), `Overlay` (M4.9, solo con `badges` acceso); solo quando il ricalcolo ha cambiato qualcosa (punti, `peak`, `pp` salvati), e sempre dopo un import o il suo annullamento (E.3) |
| `PROFILE_QUESTION_ENDED` | `charKey`, `why` | `Sync` (M4.11, solo con `network` acceso) | Pagina di un altro (`UI/OtherProfile.lua`): la domanda di un profilo è finita e nulla è in fila per quel giocatore; `why` è `nil` con una risposta, altrimenti il motivo (`TIMEOUT`, `REFUSED`, `UNSENT`, `DROPPED`…) |
| `PROFILE_CHANGED` | `charKey` | `ProfileStore` (M4.4, solo con `network` acceso) | Badge e pagine (M4.8 e dopo): il profilo di un altro giocatore è nuovo o cambiato; al più uno al secondo per profilo. Anche `Attestation` (M4.6), quando un testimone di quel profilo dice sì |
| `LEDGER_WITNESSED` | `id`, `tl` | `Attestation` (M4.6, solo con `network` acceso) | Profilo: un evento è stato confermato ed è salito a questo livello; punti e rank sono gli stessi |
| `LEDGER_COMPACTED` | `moved` | `Ledger:Compact` | nessuno in M1 (`Ledger.lastCompact`) |
| `THEME_CHANGED` | `themeId` | `Theme.Apply`, dopo aver ridipinto (M3.2) | le viste di M3 |
| `SETTINGS_CHANGED` | `key` (`"cel.duration"`, `"minimap"`) | `Settings.Set`, dopo aver salvato (M3.7); chi legge un'impostazione può anche ascoltare `CONFIG_CHANGED` | celebrazioni (M3) |
| `BACKFILL_DONE` | `n`, `points` (`{ [cat] = pp }`): i totali di tutto l'import, anche se un `/reload` l'ha diviso | `Backfill`, alla fine dell'import del primo avvio (M2.7) | benvenuto unico (M3) |
| `CELEBRATION_QUEUED` | `id`, `level` (`division`, `material`, `family`, `apex`, `demotion`, `summary`) | `Celebrations/Queue`, quando una celebrazione entra in coda o ne riceve un'altra promozione (M3.8) | UI delle celebrazioni (M3.9) |
| `CELEBRATION_STARTED` | `id`, `level` | `Celebrations/Queue`, quando chiede al riproduttore di mostrarla (M3.8) | UI delle celebrazioni, suoni (M3.9) |
| `CELEBRATION_ENDED` | `id`, `how` (`done`, `skip`, `expired` = passata nel riassunto, `error`) | `Celebrations/Queue` (M3.8) | UI delle celebrazioni (M3.9) |

Le callback dell'API pubblica di §19.2 (`PROMOTION`, `PROFILE_UPDATED`, `LEGEND_CHANGED`) sono un'altra cosa: arrivano in M7 e si appoggiano a questi eventi.

### 9.9 Feature switch

`AzerothPrestige/Core/Features.lua` ([ADR 0017](../adr/0017-feature-switches.md)) nasce in M1.2 con **tutti gli switch spenti**. M1 non ne ha: comandi, ledger, scoring e anti-boost fanno parte di `v0.1.0` e non hanno nulla di visibile da nascondere. Lo step M2.8 ha acceso `delver`, `adventurer`, `pathfinder`, `artisan` e `backfill`; lo step M3.12 ha acceso `ui` e `celebrations` (`v0.3.0`, che contiene M2 e M3). Ogni milestone accende i suoi switch nel suo ultimo step; lo step di preparazione al rilascio controlla che quelli delle milestone successive siano spenti, e `Tests/test_features.lua` prova i due stati.

| Switch | Milestone | Cosa copre (spento: niente eventi registrati, niente scritto, inviato o mostrato) |
| --- | --- | --- |
| `delver` · `adventurer` · `pathfinder` · `artisan` | M2 | Il tracker della categoria ([SPEC-03 §7.12.9](SPEC-03-activity-catalog.md)) |
| `backfill` | M2 | L'import alla prima installazione (§7.9), solo per le categorie accese ([SPEC-03 §7.12.6](SPEC-03-activity-catalog.md)) |
| `ui` | M3 | Finestra, profilo, cronologia, impostazioni, minimappa |
| `celebrations` | M3 | Coda e presentazione delle promozioni; spento, `Ledger` non scrive `celebrationQueue` |
| `network` | M4 | Codec, invio e ricezione, discovery, attestazioni, `ProfileStore` |
| `badges` | M4 | I provider di badge |
| `vanguard` · `merchant` · `diplomat` · `steward` | M5 | Il tracker della categoria |
| `hardcore` | M5 | Memoriale Hardcore e sigillo "Caduto" |
| `leaderboards` | M6 | Classifiche, `RLY`, `LBD`, snapshot |
| `apex` | M6 | Posti apex, albo dei titoli, Hall of Prestige |
| `backup` | E | `/azp export` (E.2), `/azp import`, `/azp import undo` e il segno "importato" (E.3, [SPEC-04 §10.9](SPEC-04-data-model.md)). **Acceso** da E.3; `/azp export content` delle build di sviluppo non ne dipende |
| `api` · `contracts` · `adapters` · `lists` | M7 | API pubblica, Prestige Contracts, adapter per altri addon, liste gilda e amici |

`Features.IMPLIES`: `network` è acceso anche quando lo sono `badges` (**confermato da M4.1**), `leaderboards`, `apex` o `contracts`; `leaderboards` anche quando lo è `apex` (proposte, confermate dallo step `.1` della loro milestone). `On` non segue le implicazioni a catena (come in Accord), perciò `apex` compare in entrambe le liste.

### 9.10 Localizzazione: chiavi

- Una chiave è ASCII in `UPPER_SNAKE`, nella forma `<AREA>_<NOME>`. Aree di M1: `ADDON_` (titolo), `WARN_` (avvisi), `HELP_<COMANDO>` (una riga di aiuto per comando), `CMD_` (risposte dei comandi), `STATS_` (righe di `/azp stats`), `CAT_<ID>_DESC` (descrizione della categoria), `WHY_<MOTIVO>` (motivo di un evento a 0 punti, ad esempio `WHY_BOOST_G`). Le milestone successive aggiungono le loro aree (`UI_`, `CEL_`, `BADGE_`, `NET_`, …) nello step `.1`.
- `Locales/enUS.lua` crea la tabella con `NewLocale(ADDON, "enUS", true)`: è la base e il fallback. `Locales/itIT.lua` usa `NewLocale(ADDON, "itIT")` e ha **le stesse chiavi nello stesso ordine**, con gli stessi commenti di sezione. Ogni valore è una stringa esplicita, mai `true`.
- Segnaposto: solo `%s` e `%d`, nello stesso numero, tipo e ordine in tutte le lingue. Nessun codice colore nei testi (i colori sono del tema, M3).
- Il codice legge `L["CHIAVE"]` con chiavi letterali. Le sole chiavi composte sono le famiglie `CAT_<ID>_DESC` (le 8 categorie) e `WHY_<MOTIVO>`, elencate in `Tests/test_locales.lua`.
- Nomi di categorie, tier e apex **non** sono chiavi: sono nomi propri inglesi in `Data/Ladder.lua` (ADR 0010 punto 3). Le divisioni restano numeri romani.
- Il report di `/azp debug` e il log non sono tradotti.
- Chiavi di M1 (gli step possono aggiungerne seguendo queste regole): `ADDON_TITLE`, `WARN_NOT_FOREVER`, `WARN_NOT_LOADED`, `WARN_NEWER_SCHEMA`, `WARN_MIGRATION_FAILED`, `WARN_DATA_MOVED`, `WARN_RECREATED`, `HELP_HEADER`, `HELP_HELP`, `HELP_STATS`, `HELP_DEBUG`, `HELP_SIM`, `CMD_UNKNOWN`, `CMD_DEV_ONLY`, `CMD_DEBUG_TITLE`, `CMD_DEBUG_OPENED`, `CMD_DEBUG_CHAT`, `CMD_COPY_LEFT_OUT`, `CMD_SIM_USAGE`, `CMD_SIM_UNKNOWN_RULE`, `CMD_SIM_DONE`, `CMD_SIM_VOID`, `CMD_SIM_FAILED`, `CMD_SIM_CLEARED`, `STATS_HEADER`, `STATS_CATEGORY`, `STATS_CATEGORY_TOP`, `STATS_NOT_COUNTED`, `STATS_GLOBAL`, `STATS_GLOBAL_TOP`, `STATS_LEDGER`, `CAT_VAN_DESC` … `CAT_STE_DESC`, `WHY_BOOST_G` … `WHY_BOOST_A4`, `WHY_ALT`, `WHY_CAP`, `WHY_LIMIT`, `WHY_OFF`, `WHY_UNKNOWN_RULE`.

### 9.11 File presi da Azeroth Accord

Copie indipendenti ([ADR 0013](../adr/0013-reuse-azeroth-accord-and-unspoken-foundations.md)): ogni file copiato dice nell'intestazione da dove viene. Accord si legge e non si modifica mai. Da [ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md) il codice condiviso viene da azeroth-lib, e le copie che la libreria sostituisce si cancellano con i passi di [L](../roadmap/L-azeroth-lib.md).

| File di Accord | File di Prestige | Step | Cosa cambia |
| --- | --- | --- | --- |
| `AzerothAccord/AzerothAccord.toc`, `embeds.xml` | `AzerothPrestige/AzerothPrestige.toc`, `embeds.xml` | M1.2 | Nomi e campi di §9.4; niente `Bindings.xml`, Compartment né `OptionalDeps`; `embeds.xml` carica solo le librerie di §9.7 (niente AceDB) |
| `Core/Init.lua` | `Core/Init.lua` | M1.2 | `/prestige` e `/azp`; registro dei sottocomandi con l'opzione `dev`; niente viste, binding né Compartment |
| `Core/Features.lua` | `Core/Features.lua` | M1.2 | Gli switch di §9.9; `On` e `IMPLIES` invariati, più `Names()` |
| `Locale/enUS.lua`, `itIT.lua` | `Locales/enUS.lua`, `itIT.lua`, `Locales.xml` | M1.2 | Cartella `Locales`; solo le chiavi di §9.10 |
| `tools/fetch_libs.py`, `install_addon.py`, `check_addon.py`, `check_package.py` | stessi nomi | M1.2 | Nomi dell'addon; `check_addon` controlla anche le chiavi delle due lingue e i file XML del TOC |
| `Tests/run_tests.py`, `Tests/lib/assert.lua`, `Tests/lib/harness.lua` | stessi nomi | M1.3 | Nome dell'addon e variabili d'ambiente `AZPRES_*`; niente `csv.lua` finché non serve |
| `Tests/mock/00_core`, `10_clock`, `20_frames`, `25_frames_more`, `30_timers`, `40_chat`, `60_client`, `65_group`, `66_classes`, `70_encoding` | stessi nomi | M1.3 | `40_chat`: messaggi addon con lockdown e throttle; `60_client`: locale, realm normalizzato, tipo di realm, trial; `65_group`: livelli dei membri (anche `-1` e secret); nuovo `90_secrets.lua` (secret values, `issecretvalue`, `canaccessvalue`, restrizioni forzate). Non si copiano gilda, club, calendario, LFG, professioni, banca, oggetti, borse e community: arrivano con i tracker che li usano (M2, M5) |
| `Tests/test_addon.lua`, `test_locales.lua`, `test_features.lua`, `test_mock.lua` | stessi nomi | M1.3 | Le regole di §9.10 e gli switch di §9.9 |
| `Core/Compat.lua` | `Core/Compat/` (un file per argomento da S.4) | M1.4 | Restano `Resolve`, `Call`, i secret values (sostituiti in L.4 da *Safe*, §9.7.5), `Player`, il tempo e i timer (tolti in L.2, §9.7.6); si tolgono gilda, club, LFG, professioni, banca di gilda, calendario, BattleTag e canali; le restrizioni della chat passano a `Restrictions.lua`; si aggiungono `Client`, `Group.MemberLevels`, `Unit`, `NamePlates`, `Auras`, `Instance`, poi `Quests` e `Reputation` in M1.9 (§9.7.5) |
| `Core/Bus.lua` | `Core/EventBus.lua` | M1.4 | Gli eventi di §9.8; la consegna copiata da Accord è sostituita in L.1 da `AzerothLib-Bus-1.0` |
| — (in Accord stanno dentro `Compat`) | `Core/Log.lua`, `Core/Scheduler.lua`, `Core/Restrictions.lua` | M1.4 | Nuovi, costruiti sulle funzioni di Accord per timer, restrizioni della chat e lockdown; `Core/Scheduler.lua` è sostituito in L.2 da `AzerothLib-Timers-1.0` |
| `Core/Config.lua` | `Core/Config/` | M1.5 | Campo `schema` (non `schemaVersion`); le variabili e i default di SPEC-04 §10; niente token, tabelle per gilda né viste; `myChars` e `charKey`; regole di validazione degli eventi del ledger e tabella `bad`; caricamento, migrazioni, sola lettura e `--@debug@` identici |
| `Core/Hash.lua` | `Core/Hash.lua` | M1.8 | Restano `SHA256`, `ToHex`, `SHA256Hex`, `Short`, `Fast`; si tolgono HMAC e i byte casuali (nessun segreto in M1) |
| `Core/Diagnostics.lua` | `Core/Diagnostics.lua` | M1.10 | Da L.7 il rapporto è di azeroth-lib (§9.7.15): restano l'elenco dei nomi da nascondere, la sezione "Client", l'error handler e un riquadro di copia semplice al posto del box del tema; il client si legge tramite `Compat` |

Non si copiano in M1: `Core/Demo.lua`, `Core/Role.lua`, `Data/*` di Accord, `Net/*` (Codec e trasporto arrivano in M4), il kit di interfaccia (M3) e il simulatore di rete `Tests/sim/` (M4).

### 9.12 Moduli di M2 e interfacce (M2.1)

Scritto nello step M2.1, prima del codice di M2. Le sorgenti, l'eleggibilità, le chiavi e le tabelle dei contenuti sono in [SPEC-03 §7.12](SPEC-03-activity-catalog.md); qui ci sono i moduli, le funzioni pubbliche, l'ordine di caricamento, lo stato salvato e gli eventi. Come in §9.7, uno step che deve cambiare una firma aggiorna questa sezione nella stessa pull request, e ciò che dipende dal probe di M0, non ancora eseguito, è 🔍: lo step M0.9 lo conferma o lo corregge.

| Step | Modulo | File | Responsabilità |
| --- | --- | --- | --- |
| M2.2 | `Trackers` | `Trackers/Base.lua`, `Trackers/Trackers.xml` | Registro dei tracker, switch, registrazione nel ledger, chiavi, stato, scarti, debug |
| M2.2 | Tabelle dei contenuti | `Data/Encounters.lua`, `Quests.lua`, `Zones.lua`, `Secrets.lua`, `Professions.lua` | Dati puri e funzioni di lettura (SPEC-03 §7.12.8), con `Tests/test_content.lua` |
| M2.2 | `Compat` | `Core/Compat/` | Gli accessori di sotto, con le voci di `Compat.API` |
| M2.3 | `Delver` | `Trackers/Delver.lua` | Encounter, presenza, run, kill non viste (SPEC-03 §7.12.2) |
| M2.4 | `Adventurer` | `Trackers/Adventurer.lua` | Turn-in, tratti delle quest, standing, storyline (§7.12.3) |
| M2.5 | `Pathfinder` | `Trackers/Pathfinder.lua` | Aree, zone, continenti, nodi di volo, segreti (§7.12.4) |
| M2.6 | `Artisan` | `Trackers/Artisan.lua` | Skill, ricette, craft (§7.12.5) |
| M2.7 | `Backfill` | `Trackers/Backfill.lua` | Import alla prima installazione, a fette (§7.12.6) |
| M2.8 | `Commands` | `Commands/Commands.lua` | `/azp stats <categoria>` con gli ultimi eventi della categoria |
| M2.10 | `Export` | `Commands/Export.lua`, `Commands/Commands.lua`, `tools/gen_content.py` | Solo build di sviluppo (tutto nel blocco di debug): `/azp export content` e `/azp where`, il generatore delle tabelle (SPEC-03 §7.12.8, SPEC-11 Q28, Q29); nuovi `Compat.Journal`, `Map.Info`, `Map.Children`, `Map.AreaName`, `Instance.DungeonInfo`, `Professions.RecipeName`, `Diagnostics.ShowText` |

**Ordine di caricamento** (si aggiunge a quello di §9.7; il TOC elenca `Trackers\Trackers.xml` dopo `Domain\Domain.xml` dal momento in cui il file esiste):

```
Data\Data.xml             Ladder, Ruleset_v1, Encounters, Quests, Zones, Secrets, Professions
Domain\Domain.xml         Ruleset, Scoring, Boost, Ledger
Trackers\Trackers.xml     Base, Delver, Adventurer, Pathfinder, Artisan, Backfill
```

#### 9.12.1 `Trackers/Base.lua` (M2.2)

```lua
Trackers.Register(name, def) -> tracker      -- def = { switch, cat, start = function(self) end }; avvio con ns.OnEnable,
                                             -- dopo Ledger:Start; un nome già registrato → nil, "DUP"; def.retry(self),
                                             -- facoltativa (L.3b): gira a CHARACTER_REGISTERED dopo un HasKey che ha detto no
Trackers.Get(name) -> tracker | nil          Trackers.Names() -> list   -- in ordine di registrazione
Trackers.IsAlt(charKeyOrGuid) -> bool        -- Config:IsMyChar (§8.5): per i tracker con controparti (M5)
Trackers.Key(kind, ...) -> k | nil, reason   -- "enc:1234", "qr:812@1764200000", "rc:2329#a1b2c3d4": costruisce e
                                             -- controlla la forma di SPEC-04 §10.5 (≤ 64 byte, niente "\31", "#" una volta);
                                             -- i tipi e le loro parti sono in Trackers.KINDS; reason "BAD_KIND" | "BAD_PART" | "BAD_KEY"
Trackers.CheckKey(k) -> nil | motivo         -- solo la forma di §10.5 (anche i tipi di M5, come "opp:")
Trackers.CheckContext(c, counterpart) -> nil | campo   -- solo i campi di Trackers.CONTEXT (l, d, g, r, v, s, sec, rs, lp,
                                             -- più pl e gmx), numeri finiti, stringhe o booleani; `o` solo con counterpart
Trackers.StartAll()                          -- ns.OnEnable: avvia i tracker registrati con lo switch acceso

tracker:On() -> bool                         -- Features.On(def.switch), letto a ogni chiamata
tracker:Start() -> bool                      -- def.start una volta, solo con lo switch acceso (un errore va nel log); un
                                             -- tracker registrato dopo il login parte subito
tracker:Listen(event, fn, unit)              -- AceEvent (con unit filtra il primo argomento); fn gira solo con lo switch acceso,
                                             -- in pcall (un errore va in Log.Error, mai fuori); un evento che il
                                             -- client non ha: Log.Warn, come in Restrictions
tracker:Record(ruleId, k, c, opts) -> ev | nil, reason
                                             -- switch acceso, ruleId della categoria del tracker, k valido, contesto
                                             -- valido (CheckContext, `o` solo per le regole con controparte), regola
                                             -- once non già consumata, poi Ledger:Record(ruleId, k, c, opts);
                                             -- reason in più: "OFF_SWITCH" | "NO_RULE" | "WRONG_CAT" | "BAD_KEY" |
                                             -- "BAD_CONTEXT" | "CONSUMED"
tracker:HasKey() -> bool                     -- (L.3b) il personaggio ha una chiave; si chiede prima di spostare una baseline o
                                             -- di consumare uno stato salvato: senza chiave il ledger rifiuta l'evento, e il
                                             -- guadagno sarebbe perso. Se no: scarto NO_CHARKEY e def.retry più tardi
tracker:Consumed(ruleId, subject) -> bool    -- Ledger:IsConsumed
tracker:Skip(reason)                         -- un evento di gioco non eleggibile (SPEC-03 §7.12.1): solo un contatore
tracker:State() -> table                     -- CharDB.trackers[name], creato se manca (di tipo sbagliato: vuoto, con un
                                             -- problema in Config.issues); in sola lettura una copia di sessione, con lo
                                             -- switch spento una tabella di sessione vuota (niente stato scritto)
tracker:DebugLines()                         -- switch, eventi registrati, eventi registrati nel ledger e scarti per motivo
```

`Trackers.Register` aggiunge la sezione di debug del tracker (`addon:AddDebugSection`, titolo `Tracker <nome>`). AceEvent non ha `RegisterUnitEvent`: con `unit`, `Listen` registra l'evento e scarta quelli il cui primo argomento è un'altra unità, o un'unità *secret*: la domanda (`Safe.IsSecret`) viene prima del confronto, che con un secret solleva un errore. Lo stesso fa `Boost` con `UNIT_LEVEL` e `UNIT_QUEST_LOG_CHANGED` (L.3c); per `UNIT_AURA` è il client a confrontare l'unità (`Compat.Auras.Watch(fn) -> stop | nil`, un frame con `RegisterUnitEvent`). La regola anti-alt resta di `Ledger:Record` (`why = "ALT"` per una regola `counterpart` con `c.o` tra i personaggi dell'account); `Trackers.IsAlt` serve ai tracker di M5 che devono lasciar fuori gli alt prima ancora di registrare (`DIP_HELP_LOW`). Un tracker non legge mai il client fuori da `Compat` e `Restrictions` (il controllo di `test_compat` vale anche per `Trackers/`). I test di M2.2 provano il percorso completo con un tracker finto: un evento costruito dal framework arriva nel ledger con il suo contesto (`pl`, `gmx`, `l`) ed è annullato quando lo stato è BOOSTED.

#### 9.12.2 I tracker (M2.3–M2.7)

Ogni tracker è `ns.<Nome>` e registra se stesso con `Trackers.Register`. Le costanti sono il punto unico delle proposte di SPEC-03 §7.12 e di [SPEC-11](SPEC-11-risks-open-questions.md).

```lua
Delver.RUN_TIMEOUT = 4 * 3600                -- Q30
Delver.WIPES_TO_LEARN = 5                    -- DEL_WIPE_LEARN, Q16
Delver.PRESENCE = 0.5                        -- §8.3
Delver.LOST_KILL_MAX_AGE = 3600              -- encounter aperto oltre il quale una kill non vista si scarta
Delver.LOST_CHECK_DELAY = 5                  -- secondo controllo del lockout dopo PLAYER_ENTERING_WORLD
Delver.REPEAT_WINDOW = 30                    -- una fine senza inizio, così presto dopo la kill dello stesso boss, è la stessa kill
Delver.BOSS_UNITS = 5                        -- boss1..boss5, riserva del livello (§7.12.7)
Delver.Eligible(enc, now) -> ok, reason      -- puro: enc = { start, i, at, afk, afkFrom }: i = istanza all'inizio, at =
                                             -- istanza alla fine, afk = secondi AFK chiusi, afkFrom = AFK in corso;
                                             -- reason AFK | PRESENCE | ELSEWHERE, con AFK per ultima
Delver:Run() -> copia della run aperta | nil
Delver.tracker                               -- il tracker "delver" di Trackers.Register

Adventurer.ABANDON_WINDOW = 2                -- secondi tra l'uscita di una quest dal registro e il suo turn-in
Adventurer.SCAN_DELAY = 1                    -- il registro si legge al più una volta in questo tempo (§17)
Adventurer.FIRST_STANDING = 5   .LAST_STANDING = 8   .GROUP_TAGS   .REPEATING   -- SPEC-03 §7.12.3
Adventurer.Repeatable(traits) -> bool        -- puro: rp (la risposta già decisa: Data/Quests o salvata), altrimenti
                                             -- IsRepeatableQuest e frequency
Adventurer.Elite(traits) -> bool             -- puro: e (già decisa), altrimenti isElite e tagID di gruppo/dungeon/raid
Adventurer.Level(questID, traits) -> l | nil -- Data/Quests, poi il client; nil = Q26

Pathfinder.SECRET_RANGE = 500   Pathfinder.SECRET_HZ = 1   Pathfinder.COARSE_EVERY = 10   -- §17
Pathfinder.Distance(x1, y1, x2, y2, w, h) -> yard   -- puro: coordinate normalizzate della stessa mappa
Pathfinder.NEW_TAXI_WINDOW = 5               -- secondi tra ERR_NEWTAXIPATH e la lettura dei nodi
Pathfinder.AREA_RETRIES = { 1, 1 }   .BASELINE_DELAY = 5   -- riletture di una scoperta; attesa della linea di base
Pathfinder.MAX_CLIMB = 3                     -- mappe sopra una mappa piccola in cui si cerca l'area nominata, fino alla zona
Pathfinder.CURRENT_STATE = 0   .KNOWN_STATES = { [0], [1] }   -- Enum.FlightPathState (🔍 I13)
Pathfinder.ZoneComplete(uiMapID) -> bool     -- tutte le aree di Data/Zones consumate da PAT_AREA
Pathfinder.ContinentComplete(uiMapID) -> bool   -- tutte le sue zone consumate da PAT_ZONE_FULL
Pathfinder.tracker                           -- il tracker "pathfinder"; timer: pathfinder.coarse, .secret (1 Hz), .baseline; la ricerca dell'area non ha chiave

Artisan.Occurrence(castGUID, ms) -> string | nil   -- Hash.Short(castGUID, 8), altrimenti i millisecondi di GetTime
Artisan.RequiredSkill(recipeID) -> rs, rare  -- Data/Professions; senza dato rs = 0 (Q26)
Artisan.LOGIN_DELAY = 5   .SCAN_DELAY = 1   .LEARN_WINDOW = 5   .PRIMARY_SLOTS = 2   .MAX_RANK = 1000   -- §7.12.5
Artisan.tracker                              -- il tracker "artisan"; timer: artisan.login, artisan.scan

Backfill.DELAY = 15   Backfill.SLICE_MS = 4   Backfill.SLICE_ITEMS = 50   -- §17
Backfill.SOURCES = { "quests", "reputation", "skills", "areas", "taxi", "recipes", "hk" }   -- "legacy" dopo M0.9
Backfill.RETRY = 5   Backfill.LATE_DELAY = 7   Backfill.TL = 2   -- M2.7
Backfill.QUEST_REQUESTS = 5   .QUEST_WAIT = 5   .QUEST_WAIT_MAX = 30   .QUEST_POLL = 0.5   .QUEST_LATE = 2   -- quest senza
                                             -- livello: richieste per frame, attesa senza risposte e in tutto, controllo, ritardo
Backfill:Status() -> { started, finished, done = { [source] = t }, events, points, welcomed, hk, late = { [source] = n },
                       running, slices, longest, noLevel, noTitle }   -- copia di CharDB.trackers.bf più lo stato della
                                             -- sessione; noLevel = quante quest completate restano da fare perché senza
                                             -- livello o senza titolo (Q26); noTitle = gli id di quelle escluse perché il
                                             -- client le ha caricate e non hanno titolo (#124)
Backfill:Run(now)                            -- avvia o riprende (al CORE_READY + DELAY); idempotente; senza una chiave del
                                             -- personaggio aspetta CHARACTER_REGISTERED (L.3b)
```

#### 9.12.3 `Compat`: accessori nuovi (M2.2, 🔍 secondo SPEC-03 §7.12.10)

Come in §9.7.5: ogni chiamata è protetta, un valore secret diventa `nil`, un'API mancante restituisce `nil` (o una tabella vuota), e ogni nome entra in `Compat.API` per il controllo sul dump.

```lua
Compat.Instance.Details() -> { instanceID, difficultyID, maxPlayers, instanceType, lfgID } | nil   -- GetInstanceInfo
Compat.Instance.EncounterInProgress() -> bool | nil          -- C_InstanceEncounter.IsEncounterInProgress
Compat.Instance.LockoutDone(instanceID, encounterID, difficultyID) -> bool | nil   -- C_RaidLocks.IsEncounterComplete
Compat.Instance.LockoutId(instanceID) -> id | nil            -- GetSavedInstanceInfo (raid, Q30)
Compat.Instance.AskSaved() -> bool                           -- RequestRaidInfo: un elenco fresco, che arriva con
                                                             -- UPDATE_INSTANCE_INFO 🔍 (#122); true se è partita
Compat.Instance.DungeonLevels(lfgID) -> min, max | nil       -- GetLFGDungeonInfo con l'lfgID di Details (riserva di L;
                                                             -- C_LFGInfo.GetDungeonInfo dà solo nome e icona)
Compat.Unit.IsAFK(unit)  .IsDeadOrGhost(unit)  .OnTaxi(unit)  -- nil se secret
Compat.Unit.BossLevel(i) -> level | nil                      -- UnitLevel("boss<i>"), solo un numero > 0 (riserva di L)
Compat.Quests.Traits(questID) -> { l, elite, tag, repeatable, frequency } | nil
Compat.Quests.InLog() -> { questID, ... }, whole             -- le quest del registro, senza le intestazioni (M2.4);
                                                             -- whole: false se una riga o una quest è rimasta fuori
Compat.Quests.Count() -> rows, quests                        -- GetNumQuestLogEntries: una chiamata, nessuna tabella
Compat.Quests.MIN_ROWS = 200                                 -- il minimo del limite di righe lette (il doppio di
                                                             -- GetMaxNumQuestsCanAccept, se è di più); anche per Progress
Compat.Reputation.Reactions() -> { [factionID] = 1..8 }      -- lo standing (`reaction`), non il valore (M2.4)
Compat.Quests.IsCompleted(questID) -> bool | nil  .AllCompleted() -> list | nil  .RequestLoad(questID) -> bool
Compat.Quests.HasTitle(questID) -> bool | nil                -- false: il client risponde e non dà un titolo, perché non ha
                                                             -- caricato la quest o perché è nascosta 🔍 (#124); nil se non
                                                             -- può dirlo (funzione assente, errore, titolo secret)
Compat.Map.Best() -> uiMapID | nil   .Position(mapID) -> x, y | nil   .WorldSize(mapID) -> w, h | nil
Compat.Map.ExploredAreas(mapID, x, y) -> { [areaID] = true } | nil   -- GetExploredAreaIDsAtPosition
Compat.Map.ExploredOverlays(mapID) -> { [fileID] = true } | nil      -- GetExploredMapTextures (riserva)
Compat.Taxi.MapID() -> id | nil   .Nodes(mapID) -> { [nodeID] = state } | nil   .KnownOnMap(mapID) -> set | nil
Compat.Professions.List() -> { { slot, skillLine, rank, max } }     -- rank senza modificatori
Compat.Professions.RecipeCount() -> n | nil                  -- quante ricette elenca la finestra aperta (V10): una sola
                                                             -- chiamata al client
Compat.Professions.RecipeIDs() -> { recipeID, ... } | nil, whole   -- whole = false: una voce illeggibile è rimasta fuori
Compat.Professions.Learned(recipeID) -> bool | nil           -- lo skill richiesto viene da Data/Professions finché V10
                                                             -- non trova un campo
Compat.Professions.OwnWindow() -> bool                       -- false: finestra non pronta, di un link, di un membro di
                                                             -- gilda, di un NPC o con la fonte in cambio (M2.6)
Compat.Professions.OpenLine() -> skillLineID | nil           -- GetBaseProfessionInfo().professionID (M2.6)
Compat.Text.Matches(globalName, text) -> bool | nil          -- il testo segue il formato della stringa globale
                                                             -- (ERR_ZONE_EXPLORED, ERR_ZONE_EXPLORED_XP, ERR_NEWTAXIPATH)
Compat.Text.Pattern(format) -> pattern | nil                 -- il pattern Lua del formato (%s, %d, %1$s catturati; le
                                                             -- sequenze grammaticali |1 |2 |3 |4 valgono ogni testo)
Compat.Text.Captures(globalName, text) -> { ... } | nil      -- ciò che nel testo sta al posto di %s e %d
Compat.Text.MessageName(errorType) -> name | nil             -- GetGameMessageInfo: "ERR_ZONE_EXPLORED", in ogni lingua
Compat.Time.Precise() -> ms                                  -- debugprofilestop: le fette del backfill
Compat.PvP.LifetimeHK() -> n | nil                           -- GetPVPLifetimeStats: salvato dal backfill per M5
```

Fatto in M2.2: tutti questi accessori sono in `Core/Compat/` (da S.4, ciascuno nella parte del suo argomento) con le loro voci in `Compat.API` (tutte nel dump tranne le tre stringhe globali, segnate `absent`), e il client finto li imita in `Tests/mock/69_trackers.lua` come la specifica li suppone, con gli eventi che servono ai tracker (`QUEST_TURNED_IN`, `UI_INFO_MESSAGE`, `TAXIMAP_OPENED`, `SKILL_LINES_CHANGED`, `NEW_RECIPE_LEARNED`, `PLAYER_FLAGS_CHANGED`). Restano 🔍 fino a M0.9.

#### 9.12.4 Stato, eventi, testi

- **Stato salvato**: `CharDB.trackers` ([SPEC-04 §10.1](SPEC-04-data-model.md)), una tabella per tracker più `bf` per il backfill. Arriva con il suo default (tabella vuota) senza migrazione (§10.6 punto 7): lo aggiunge M2.2 a `Config.defaults`.
- **Bus** (§9.8): M2.7 aggiunge `BACKFILL_DONE(n, points)` (eventi importati e punti per categoria, alla fine dell'import del primo avvio) e il quinto argomento `src` di `PROMOTION` (`"BF"` per le promozioni nate dal backfill, nil altrimenti): le celebrazioni di M3 le saltano e mostrano un solo benvenuto. Nessun altro evento nuovo: la cronologia di M3 legge `LEDGER_APPENDED`.
- **Testi** (§9.10): nuova area `BF_` (`BF_WELCOME`, `BF_LATE`) in M2.7, con `BF_WELCOME_NEW`, `BF_OPEN` e `BF_OPEN_MINIMAP` da [#131](https://github.com/Finland6738/azeroth-prestige/issues/131), e le righe di `/azp stats <categoria>` nell'area `STATS_` in M2.8 (`STATS_EVENTS_HEADER`, `STATS_EVENT`, `STATS_EVENT_VOID`, `STATS_NO_EVENTS`, `STATS_IMPORTED`, `STATS_AGE_NOW`, `STATS_AGE_MINUTES`, `STATS_AGE_HOURS`, `STATS_AGE_DAYS`, `STATS_UNKNOWN_CATEGORY`, `STATS_CATEGORIES`; le regole si leggono con il loro nome, `RULE_<ID>`, [#119](https://github.com/Finland6738/azeroth-prestige/issues/119)). Gli scarti dei tracker (`AFK`, `PRESENCE`, …) compaiono solo in `/azp debug`, in inglese, senza chiavi di traduzione.
- **Debug**: una sezione per tracker (§9.12.1) e una per il backfill (fonti fatte, eventi, import ritardati), senza nomi di giocatori.

### 9.13 `Badges/Provider.lua` (M3.3)

Modulo `ns.Badges`, puro (nessun frame, evento o API del gioco), caricato da `Badges\Badges.xml` dopo i tracker. Risponde
solo con lo switch `ui`, `celebrations` o `badges` acceso, altrimenti `nil, "OFF"`. Un rank è uno step 1–104 o l'id di un apex; una
categoria è una di `Ladder.CATEGORIES` o `"GLOBAL"`; `opts = { size = punti a schermo, highContrast = booleano }`.

```lua
Badges.Enabled()                       -- booleano
Badges.Rank(rank, opts)                -- { texture, coords = {0,1,0,1}, pixels, rank, name, label, step, division, pips,
                                       --   numeral, apex, family, familyName, dot (token del tema), highContrast }
Badges.Seal(apexId, opts)              -- sigillo "Ex-<apex>" a 32 px, label BADGE_EX
Badges.Category(category, opts)        -- { texture, coords, pixels, category, label, highContrast }
Badges.Emblem(category, rank, opts)    -- la descrizione del rank più category, categoryName e
                                       --   layers = { { id, order, texture, coords, pixels, tint }, ... } dal basso:
                                       --   ring (4, tint family-*), frame (5), symbol (6), numeral (7; non per gli apex)
Badges.AllTextures()                   -- { { path, pixels }, ... }: ogni texture che il provider può dare
```

Errori: `"BAD_STEP"`, `"BAD_APEX"`, `"BAD_CATEGORY"`. I nomi dei file sono di `tools/make_badges.py`; l'estensione degli
strati è `Badges.LAYER_EXT`, uguale a `LAYER_EXT` dello strumento (`tools/check_badges.py` lo controlla).

**Le superfici (M4.8, switch `badges`).** Tre moduli di `Badges\`, caricati dopo il provider:

```lua
Viewer.Mode()                    -- "both" | "global" | "none" | id di categoria (account.settings.badge.mode)
Viewer.Shown(key)                -- rankGlobal, categoria, rankCategoria; nil per chi non si conosce. Senza tabelle
Viewer.KeyOfUnit(unit)           -- charKey di un giocatore, o nil (creatura, segreto, solo il nome)
Viewer.KeyOfName(name, server)   -- charKey di chi il client nomina senza un'unità
Tooltip.Line(global, categoria, rank, altoContrasto)   -- la riga "Prestige: …" e quella che la spiega
Tooltip.Show(tooltip)            -- la post call di TooltipDataProcessor
UnitMenu.Page(key)               -- fn che apre la pagina di quel giocatore, o nil (la pagina "player", §9.7.17)
UnitMenu.Open(key)               -- la apre; per un altro chiede il profilo intero, una volta
ProfileStore:Shown(key)          -- peak, fc dell'ultimo annuncio, senza copia: da leggere soltanto
```

**I badge sui frame del gioco (M4.9, switch `badges`).** Le regole sono in [SPEC-08 §14.4](SPEC-08-ui-badges.md):

```lua
Overlay.Wanted(setting)          -- la superficie di "badge.show.plates" mostra badge? (switch, impostazione, modalità)
Overlay.New(owner, anchor, place)  -- overlay, o nil e "LOCKED" (combattimento) | "REFUSED" (il client rifiuta)
overlay:Paint(global, categoria, rank)   -- ciò che risponde Viewer.Shown; false se deve aspettare la fine del combattimento
overlay:Blank()                  -- svuota le texture: lecito sempre, anche in combattimento
Overlay.Listen(fn)               -- fn(key): di quel giocatore può cambiare il badge; fn(nil): di tutti
Overlay.WhenCalm(key, fn)        -- una funzione che, chiamata, fa eseguire fn una volta dopo la fine del combattimento
Overlay.Hear({ EVENTO = fn })    -- gli eventi del gioco di una superficie
Nameplates.Added(unit)   Nameplates.Removed(unit)   Nameplates.Refresh()
TargetFrames.Refresh()           -- bersaglio e focus
GroupFrames.Scan()               -- guarda tutti i frame compatti; al più una volta ogni 0,2 s
```

**I badge in chat e sui ritratti del party (M4.10, switch `badges`).** Le regole sono in [SPEC-08 §14.4](SPEC-08-ui-badges.md):

```lua
Chat.Filter(chatFrame, evento, ...)   -- false, o false e tutti gli argomenti con l'icona davanti al testo
Chat.EVENTS                           -- gli eventi a cui è aggiunto
PartyFrames.Refresh()                 -- i quattro ritratti del party predefinito
Compat.Chat.AddFilter(evento, fn)     -- ChatFrameUtil.AddMessageEventFilter, o ChatFrame_AddMessageEventFilter; false se non c'è
```

Il filtro chiede solo a `Viewer` chi è il mittente (`KeyOfName`) e che cosa se ne mostra (`Shown`), senza `Sync:Want`, ed è chiamato sotto `pcall`: in dubbio il messaggio torna com'è.

Chi è un'unità e che cosa se ne mostra lo decide solo `Viewer`. Un'unità nuova su una plate cambia solo texture: nessun frame e nessuna tabella in più, per il budget di §17 (`Tests/test_badges_frames.lua` conta il lavoro per 50 plate).

Tooltip e menu si toccano solo da `Compat` (`Compat.Tooltip`, `Compat.Menu`, `Compat.Unit.NameParts`): post call e `Menu.ModifyMenu`, senza sostituire nulla (🔍 V13, sono FrameXML e non sono nel dump).

### 9.14 Il guscio dell'interfaccia (M3.4)

Moduli di `UI/`, tutti inerti con lo switch `ui` spento ([ui-style §4 e §5.7–§5.9](ui-style.md)): `ns.BoostIndicator`,
`ns.MainFrame`, `ns.About`, `ns.MinimapButton`.

```lua
MainFrame.AddView(id, { label, icon, order, build(holder) })     -- stesso id = sostituisce (M3.5–M3.7)
MainFrame.AddPage(viewId, pageId, { label, order, build(holder) })
MainFrame:Open(viewId?, pageId?)   :Close()   :Toggle()   :IsShown()   :Select(viewId, pageId?)   -- nil / false se `ui` è spento
BoostIndicator.State() -> boosted, trigger   .OnChange(fn)   .ReasonText(reason?)   .TooltipLines()
MinimapButton.Click(button)   .Button()   .Broker()
```

`Compat` ha in più `Unit.Name`, `UI.Cursor` e `UI.AddToCompartment`. **Nomi** (regola del proprietario per tutti gli addon, 2026-12-31): a schermo `Nome Cognome` (`Player.ShownName`, `Unit.Name`), nei file `Nome-Cognome-Reame` (`Config.CharKey`), con `Forever` dove il client non dà il reame. Per gli altri giocatori il cognome come secondo risultato di `UnitName` è da verificare 🔍. Nuove regole di `Config`:
`account.settings.minimap`, `char.settings.window`, `char.settings.lastView`.

### 9.15 Il Profilo (M3.5)

`UI/ProfileView.lua` (`ns.ProfileView`) aggiunge alla vista `profile` le pagine `overview`, `titles` e `stats`
([ui-style §5.1–§5.4](ui-style.md)); i dettagli di una categoria si aprono dentro `overview`. Legge solo il
personaggio locale, o (da M4.11) il giocatore che `ns.OtherProfile` tiene aperto, e si ridisegna quando la pagina si mostra
e, con un `ns.Timers:After` di 0,2 s sotto la chiave `ui.profile`, quando cambiano i punti.

```lua
ProfileView.Character() -> { name, level, race, className, classFile, guild }
ProfileView.Standing(pp, global?) -> { pp, step, label, toNext?, nextLabel?, fraction }
ProfileView.Categories()   .Details(cat)   .Timeline(cat)   .ReachDates(cat)   .Statistics()
ProfileView.RuleName(ruleId)   .Refresh()
ProfileView.StandingAt(step, pp?, global?)   .DetailsOf(entry)   .TimelineAt(current, dates)   -- (M4.11)
Ledger:Aggregates() -> { { ruleId, cat, n, pp, t1, t2 }, ... }
```

`Compat` ha in più `Player.Class`, `Player.Race` e `Time.Date`; la gilda è di `Client.Guild()` (L.5). Testi: le chiavi `UI_PROFILE_`,
`UI_STATS_` e la famiglia `RULE_<ID>`, una per regola del ruleset.

### 9.16 La Cronologia (M3.6)

`UI/HistoryView.lua` (`ns.HistoryView`) sostituisce la vista `history` ([ui-style §5.5](ui-style.md)). Legge il ledger
del personaggio locale quando la vista si mostra e, con un `ns.Timers:After` di 0,2 s (chiave `ui.history`), a `LEDGER_APPENDED`,
`LEDGER_RECOMPUTED` e `LEDGER_COMPACTED`; a finestra chiusa non legge nulla. La tabella è una `DataTable` con un pool di
12 righe (al più 40).

```lua
HistoryView.Rows(filter?) -> rows, { events, compacted }   -- filter = { category = id | "all", voided = bool }
HistoryView.Reason(why) -> short, full   .Subject(k)   .Activity(row)   .Status(row) -> text?, tone?
HistoryView.RuleNotes(ruleId, rv?)   .Explain(row)   .Filter()   .Refresh()
```

`Compat` ha in più `Quests.Title`, `Reputation.Name`, `Instance.Name` e `Time.DateTime`; `Widgets.Badge` il tono
`void`. Testi: le chiavi `UI_HIST_` (famiglie `UI_HIST_WHY_<MOTIVO>` e `UI_HIST_SUBJECT_<TIPO>`) e `WHY_OTHER`.

### 9.17 Le Impostazioni (M3.7)

`UI/Settings.lua` (`ns.SettingsView`) disegna la pagina `settings:general` ([ui-style §5.6](ui-style.md)) e, con lo switch
`ui`, al `PLAYER_LOGIN` (fuori dal combattimento) aggiunge alla finestra delle impostazioni del gioco una categoria
"canvas" (`Compat.UI.RegisterSettingsPanel`), con le pagine Generali e Info.

```lua
Config.SETTING_DEFAULTS            -- [chiave sotto "account.settings."] = predefinito
Config:Setting(key) -> valore      -- salvato, altrimenti il predefinito; lo usano anche celebrazioni e suoni
Settings.Get(key)   .Set(key, value) -> ok, why   -- "minimap" = il pulsante si vede
Settings.Build(holder)   .Refresh()   .CanPreview()   .Preview(livello)
Timeline.Scale(durata?) -> f       -- Celebrations/Timeline.lua: durata / 7,5 (Q35)
Theme.HighContrast()   Theme.HC    -- gli scambi di ui-style §8.1
```

`Config:Set` crea le tabelle intermedie (`cel`, `cel.wait`, `sound`) alla prima scelta. Lo schema resta il 2: sono
chiavi opzionali nuove, senza migrazione, e nessun valore salvato cambia. L'anteprima chiama
`/azp celebrate test <livello>` (`division`, `material`, `family`, `apex`, `legend`, `demotion`) ed è disattivata
finché il comando non esiste (M3.9). Testi: le chiavi `SET_`.

### 9.18 La coda delle celebrazioni (M3.8)

`Celebrations/Conditions.lua` (`ns.CelebrationConditions`) e `Celebrations/Queue.lua` (`ns.CelebrationQueue`), solo con lo
switch `celebrations`: la coda ascolta `PROMOTION` da `CONFIG_LOADED` (così non perde quelle del ricalcolo al login) e al
`PLAYER_LOGIN` avvia le condizioni. Regole e rilevamento in [SPEC-09 §15.2.1 e §15.3](SPEC-09-celebrations.md). Nessun
frame: il disegno è di M3.9.

```lua
Queue.AddPromotion(cat, fromStep, toStep, t, src) -> ok, why   -- gli argomenti di PROMOTION; "BF" non si celebra
Queue.AddApex(cat, apex)   Queue.AddDemotion(cat, lost, rank)  -- M6: rank = id di un apex o step del ladder
Queue.State() -> "IDLE"|"QUEUED"|"WAITING"|"PLAYING"|"SUSPENDED"   Queue.BlockedBy() -> id | nil
Queue.Current() -> celebrazione | nil   Queue.Pending() -> { celebrazione, ... }   Queue.Evaluate()
Queue.ItemLevel(item) -> livello   Queue.LEVELS[livello] -> 1..4
Queue.SetPlayer(player)    -- il riproduttore (M3.9), nei test un finto riproduttore
player:Start(celebration, done)  player:Suspend()  player:Resume(secondiGiàMostrati)  player:Stop()
done("done" | "skip")      -- chiude la celebrazione, una volta sola
Conditions.IDS   .Holds(id)   .Enabled(id)   .Active()   .Blocking()   .Listen(fn)
```

Una `celebration` è una copia: `{ id, level, intensity, items, main }`, con `items` nell'ordine di scena (ognuno con il suo
`level`) e `main` il primo; il riassunto (`level = "summary"`) ha anche `count` (le promozioni riassunte) e `best` (il
rank più alto raggiunto, assente se ci sono solo discese). La forma salvata è in [SPEC-04 §10.1](SPEC-04-data-model.md).
La sezione "Celebrations" di `/azp debug` mostra stato, blocchi e coda.

**Il riproduttore (M3.9).** `Celebrations/Player.lua` (`ns.CelebrationPlayer`) si registra con `Queue.SetPlayer` al `PLAYER_LOGIN`
e registra il comando `celebrate`, solo con lo switch acceso ([SPEC-09 §15.4.2](SPEC-09-celebrations.md)):

```lua
Player.Play(celebration, done, preview) -> true   -- solleva se non si può mostrare (la coda la scarta)
Player.Preview(livello) -> ok, why                -- "COMBAT" | "BUSY" | "USAGE" | "FAILED" | "OFF"
Player.Current() -> { form, level, preview, skippable, suspended, t, duration } | nil
Player.CanSkip()   Player.Skip()   Player.KeyFrame()
Timeline.FORMS   .PARTICLES   .SKIP_AFTER   .Form(celebration)   .Get(forma, fattore)
Sounds.Cue(forma, famiglia, apex)   .Play(cue) -> ok, why   .Stop()   .FILES
Fx.Director()  Fx.Particles(parent, cap)  Fx.NewEmblem(parent, size)   -- d:At(t, fn) d:Every(fn) d:Pause() d:Resume(pos)
```

Il regista di una scena usa una ripetizione di `ns.Timers` (chiave `Celebrations.scene`) solo mentre la scena è in corso. In
`Compat` si aggiungono `Sound.Play(path, canale)`, `Sound.Stop(handle, fadeMs)` e `UI.InLockdown()`. La sezione "Celebration
player" di `/azp debug` dice che cosa è sullo schermo. In `Compat` si aggiungono `Unit.Speed`,
`Cinematic.Playing`, `UI.Panel` e `UI.FrameShown`.

### 9.19 La rete: moduli di M4 (M4.1)

Scritto prima del codice di M4; formati, limiti e controlli sono in [SPEC-06](SPEC-06-network-protocol.md) e [SPEC-05](SPEC-05-ledger-trust.md). Uno step che cambia una firma aggiorna questa sezione.

| Step | Modulo | File | Responsabilità |
| --- | --- | --- | --- |
| M4.2 | `Codec` | `Domain/Codec.lua` (da S.3) | Puro: scrive e legge ogni messaggio, con i controlli dei campi |
| M4.3 | `Net` | `Network/Comm.lua` | Registra il prefisso con *Comm* di azeroth-lib, coda e lockdown, contatori |
| M4.3 | `Router` | `Network/Router.lua` | Chiave del mittente, bilanci, canali ammessi, smistamento |
| M4.3 | `Discovery` | `Network/Discovery.lua` | Canale nascosto, misura del traffico, intervallo |
| M4.4 | `ProfileStore` | `Domain/Profiles/` (un file per compito da S.8) | Righe dei profili, merge, plausibilità, eviction |
| M4.5 | `Sync` | `Network/Sync/` (un file per compito da S.8) | Il proprio profilo e la sua versione, `HEL`, `PRQ`, `PRF` |
| M4.6 | `Attestation` | `Domain/Attestation.lua` | `ATT`, testimoni, `vr`, `ATQ`, `ATA` |

```lua
Codec.Encode(type, seq, data) -> text | nil, reason, field   -- "RANGE" | "TEXT" | "SIZE" | "TYPE"
Codec.Decode(text, now) -> { ver, type, seq, data } | nil, reason, field   -- in più "VERSION" | "SHORT" | "SUM" | "TIME"
Codec.HeadHash(data) -> h | nil, reason, field        -- da rv alla fine della testata
Codec.LIMITS[type]   Codec.MAX_BYTES                  -- il più lungo che si legge; MAX_BYTES per Comm
Net:Send(type, data, dist, target, seq, done) -> ok, reason -- mette in coda; seq solo nelle risposte (PRF, ATA): quello della
                                                      -- domanda; done(how) facoltativo: nil partito, altrimenti perché no (M4.5)
Net:Ask(type, data, sender, timeout, done) -> ok, reason   -- PRQ e ATQ: dà il seq, tiene aperta la domanda
Net:IsOn()   Net.Stats()   Net:Asking(type, key)   Net:Accept(type, key, seq)   -- gli ultimi due solo per Router
Router.Receive(text, dist, sender)                    -- da Comm
Router.KeyOf(sender) -> charKey | nil, reason         -- l'unico posto che traduce un mittente (SPEC-06 §12.6)
Router:On(type, fn) -> ok, reason                     -- fn(data, from, { sender, dist, seq, from }); una per tipo, non le risposte
Router.SenderOf(charKey) -> sender, at | nil          -- il testo a cui mandare un whisper, sentito in questa sessione, e quando
Router.Heard(sender) -> charKey | nil                 -- la chiave, se proprio questo testo è stato sentito
Router.Stats()   Router.CHANNELS[type][dist]   Router.BUDGET
Discovery.Target() -> numero | nil                    -- il canale su cui scrivere; nil se non ci siamo
Discovery.Interval(now) -> 15 | 30 | 60               -- minuti tra due HEL sul canale
Discovery.Wanted()   .Rate(now)   .Count(now)   .Apply()   .CHANNEL   .SHARDS
ProfileStore:Beacon(key, hel, now)   :Head(key, head, now)   :Detail(key, data, now)   -- prima mano: i `data` di HEL e PRF
ProfileStore:Relay(key, head, relay, now)             -- seconda mano: le regole in M4.4, i messaggi in M6.3
                                                      -- tutte -> true | false, reason
ProfileStore:Get(key) -> profilo | nil                -- copia
ProfileStore:State(key) -> stale, shares | nil        -- senza copia: la testata va chiesta, il dettaglio è condiviso (M4.5)
ProfileStore:Count()   :Evict(now)   .Stats()   :DebugLines()   .LIMITS
Codec.WriteFields(type, data) -> text | nil, reason, field   -- i campi senza envelope, sezioni e somma (M4.4)
Codec.ReadFields(type, text, at, last) -> data, dopo | nil, reason, field
Codec.WriteNumber(n, k) -> text | nil   Codec.ReadNumber(text, at, k) -> n | nil
Codec.VersionIsPossible(v, now) -> bool                -- (S.8) una versione che può esistere adesso (SPEC-06 §12.2.7)
Sync:Want(key, level) -> ok, reason                   -- 1 per una riga di una pagina, 2 per il profilo aperto; mai per un badge
Sync:Asking(key) -> bool                              -- (M4.11) una domanda per quel giocatore è in fila o in volo
Sync.RATES   Sync.Stats()   Sync:DebugLines()
Attestation.Level(ev) -> 0..3   Attestation.IsCorroborated(ruleId) -> bool
Attestation.RatioOf(summary) -> { total, [cat] }      -- percentuali intere, da Ledger:Summary()
Attestation:Ratio(done) -> l'ultimo noto | nil        -- done(ratio), facoltativo: appena un lavoro ha letto il ledger;
                                                      -- mai quello di dati messi da parte durante la sessione
Attestation.Rows(events) -> righe di W | nil
Attestation:Heard(from, t, keys)                      -- un ATT; il canale lo ha già controllato Router
Attestation:Confirms(who, t, k) -> bool               -- la risposta a un ATQ
Attestation:Verify(key)   :Verified(key) -> { asked, yes } | nil   -- le domande ai testimoni di un profilo aperto
Attestation:Said(key, row) -> bool                    -- (M4.11) quel testimone ha detto sì a quella riga di W
Attestation:Start(link)   .Stats()   :DebugLines()   .LIMITS
Ledger:Near(t, seconds) -> iteratore di eventi   Ledger:Confirm(ev, witness, tl) -> bool   -- M4.6, solo per Attestation
```

**I profili degli altri, in parti (S.8).** `Domain/Profiles/` ha quattro file, caricati in quest'ordine. Chi sta fuori usa un nome solo, `ns.ProfileStore`, con le stesse funzioni e gli stessi valori di prima:

| File | Nome | Che cosa fa |
| --- | --- | --- |
| `Plausibility.lua` | `ns.Plausibility` | Che cosa si crede: `LIMITS` e l'elenco `CHECKS` dei controlli C1–C10 ([SPEC-05 §11.5](SPEC-05-ledger-trust.md)); `IsUncovered(summary)`, il bit di C7, che usano il profilo e l'import (E.3). **Puro** |
| `Line.lua` | `ns.ProfileLine` | Come si scrive e si legge la riga salvata ([SPEC-04 §10.2](SPEC-04-data-model.md)). **Puro** |
| `Eviction.lua` | `ns.ProfileEviction` | Chi esce quando non c'è posto ([SPEC-04 §10.3](SPEC-04-data-model.md)): non scrive, dice chi togliere. **Puro** |
| `ProfileStore.lua` | `ns.ProfileStore` | La porta: decide quale versione resta (G1–G18), scrive, emette `PROFILE_CHANGED`, risponde, avvia l'eviction |

- **Un controllo è una voce di `CHECKS`**: `{ n, on, ruleset, fails }`. `n` è il numero, che resta nella riga salvata e non si riusa; `on` dice che cosa guarda (`"beacon"`, `"head"`, `"change"` = la testata e quella di prima, `"sections"`); `ruleset = true` se senza un ruleset noto non vuol dire nulla (G16); `fails` risponde `true` se il profilo non può essere vero. Si fanno nell'ordine dell'elenco e si salva il primo che fallisce. Per aggiungerne uno basta una voce: un test lo prova con un C11.
- **Le regole G1–G18 restano nella porta**: usano insieme il conto dei profili, chi ha fatto da relay, le sezioni della sessione e le righe già lette. Divise, quei dati andrebbero passati tutti.
- `Codec.VersionIsPossible(v, now)` è l'unico posto che dice se una versione può esistere adesso: la usano `Decode`, la riga salvata e la porta.

**Le domande, in parti (S.8).** `Network/Sync/` ha sette file, caricati in quest'ordine. Chi sta fuori usa `ns.Sync`, come prima:

| File | Nome | Che cosa fa | Messaggi che manda |
| --- | --- | --- | --- |
| `Common.lua` | `ns.SyncCommon` | Le frequenze (`Sync.RATES`), i numeri della sessione e ciò che serve a più parti | — |
| `Profile.lua` | `ns.SyncProfile` | Il proprio profilo: lo costruisce, gli dà la versione, dice che cosa c'è in un beacon e in una risposta | — |
| `Beacons.lua` | `ns.SyncBeacons` | Quando il profilo si annuncia, e dove | `HEL` |
| `Questions.lua` | `ns.SyncQuestions` | A chi si chiede, quando, e che cosa fa la risposta | `PRQ` |
| `Answers.lua` | `ns.SyncAnswers` | A chi si risponde, e quanto in un minuto | `PRF` |
| `Witnesses.lua` | `ns.SyncWitnesses` | Le conferme che decide `Domain/Attestation.lua` | `ATT`, `ATQ`, `ATA` |
| `Sync.lua` | `ns.Sync` | La porta: avvia le parti, dice loro che cosa è cambiato, fa il rapporto | — |

- **Che cosa esce da questo computer si controlla in un file**, `Profile.lua`: è il solo che legge i dati del giocatore (ledger, personaggio, personaggi dell'account). `Beacons.lua` e `Answers.lua` mandano ciò che ricevono da lì così com'è; un `PRQ` ha solo il numero 1 o 2; le conferme hanno ciò che decide `Attestation`. Lo controlla `Tests/test_sync_parts.lua`, che cerca anche chi altro nell'addon manda un messaggio: nessuno.
- **I 50 pezzi al minuto si contano due volte**, e servono entrambe. Quando arriva una domanda, perché chi chiede oltre il limite non si ricordi e non faccia costruire nulla; quando la risposta parte, perché solo allora si sa quanti pezzi ha.

- **`data` del `Codec`** (M4.2): i campi con le sigle di [SPEC-06 §12.2](SPEC-06-network-protocol.md). `pts`, `peak` e `vrc` sono tabelle per categoria (`peak` anche `GP`), `av` è `{ maggiore, minore, correzione }`, `k` di `ATT` una lista. In `PRF` i campi della testata stanno direttamente in `data`, e `data.sections` tiene le sezioni arrivate (vuota se nessuna): `S` righe `{ r, n, pp, pv }`, `E` `{ s, dy, pp, pl, gmx, tl }` (`s` = riga di `S`), `K` `{ wk, pp }`, `W` `{ k, t, w }`, `A` una lista di chiavi. `seq` è `nil` o 0 per `HEL` e `ATT`.
- **Ragioni**: `RANGE` un numero, `TEXT` un testo, `SIZE` troppo lungo o troppe righe, `TYPE` tipo o sezione che non si scrive, `SHORT` il testo finisce prima, `SUM` la somma, `TIME` un'ora o una versione impossibile adesso (o `now` mancante). `field` è il campo, o la sigla della sezione. `Encode` fa gli stessi controlli di `Decode`, tranne `TIME`.
- **Invio** (M4.3): per `CHANNEL` non si passa un `target`; per `WHISPER` è il testo che dà `Router.SenderOf`. Ragioni: `OFF`, `TRIAL`, `TYPE`, `CHANNEL` (quel tipo non va lì), `NO_TARGET`, `QUESTION` (una domanda passa solo da `Ask`, e solo una domanda), `FULL`, `REFUSED`, `BUSY` (già una domanda aperta), `TIMEOUT` (numero sbagliato), `HANDLER`, e quelle di `Encode`.
- **`done` di `Ask`**: `done(data, { sender, dist, seq, from })` con la risposta, oppure `done(nil, reason)`; una volta, sempre, anche quando la domanda non parte. Può arrivare prima che `Ask` ritorni. `timeout` parte quando la domanda è uscita, al più 600 s.
- **Caricamento**: `Network\Network.xml` dopo `Domain\Domain.xml` (che da S.3 ha anche `Codec`), nell'ordine Comm, Router, Discovery, `Sync/`. In `embeds.xml`, con M4.3, `ChatThrottleLib.lua` di Ace3 prima di `AzerothLib-Comm-1.0`.
- **`ProfileStore`** (M4.4). `Detail` riceve tutto il `data` del `PRF`, subito dopo `Head`: le sezioni valgono solo per la testata salvata, e C8 ha bisogno dei `pts`. Ragioni: `OFF` switch spento, `KEY` chiave sbagliata o diversa da quella nei dati, `MINE` un nostro personaggio, `TIME` un'ora o una versione impossibile, `DATA` un campo che non sta nel formato, `OLD` c'è già di più nuovo, `FULL` niente posto, `HEAD` sezioni di un'altra testata, e per `Relay` anche `RELAY` (chi non può fare da relay), `FIRST`, `LOWER`, `DISAGREE`.
- **Il profilo che dà `Get`**: `key`, `src`, `seen`, i campi dell'ultimo beacon (`v`, `rv`, `gp`, `peak`, `fc`, `vr`, `h`, `fl`, `av`), `head` (i campi della testata, o `nil`), `stale` (la testata manca o non è quella del beacon: è ciò che chiede un `PRQ`), `flagged`, `why` (il numero del controllo), `markedUntil` (fine di un segno di C4–C6), `sections` e `sectionsV` se il dettaglio è arrivato in questa sessione.
- **`Sync`** (M4.5). Il proprio profilo non è pubblico: si costruisce a pezzi, quindi chi lo usa lo aspetta, e solo le parti di `Sync` lo mandano. `Want` risponde `true` se il giocatore è in fila; ciò che arriva lo dice `PROFILE_CHANGED`. Ragioni: `OFF`, `LEVEL`, `KEY`, `MINE`, `UNHEARD` (non sentito da poco), `FRESH` (c'è già), `SILENT` (non ha risposto poco fa); da M4.11 `TRIAL` (il nostro account non può inviare) e `LOW` (traffico "Basso": si chiede solo un profilo aperto).
- **`Attestation`** (M4.6). Non conosce i messaggi: `Sync:Start` le dà una tabella `link` con tre funzioni, `tell(data, dist, done)` per un `ATT`, `reach(key)` (il giocatore è stato sentito da poco) e `ask(key, data, done)` per un `ATQ`; `Sync` registra `ATT` e `ATQ` presso `Router`, passa i dati e decide se e quante volte rispondere. Parte solo con lo switch `network` acceso. I punti di contatto per M4.11: `Verified(key)` per il profilo di un altro, che si aggiorna con `PROFILE_CHANGED`, e `Ratio` per il proprio.
- **Una lettura del riassunto durante un evento** (M4.6): `LEDGER_APPENDED`, `POINTS_CHANGED` e `PROMOTION` partono mentre punti e `peak` si stanno ancora aggiornando, e chi leggeva `Ledger:Summary` in quel momento lo lasciava salvato a metà. Ora `Append` e `Recompute` lo buttano via anche alla fine.
- **La riga salvata ha i campi del `Codec`** (scelta di M4.4): `Codec.lua` è un formato, puro, senza stato né messaggi, e averne un secondo uguale li farebbe divergere. Per questo da S.3 sta in `Domain/`, caricato prima di `Domain/Profiles/`. Un test controlla che non nomini `Net`, `Router`, `Discovery` e `Sync`.
- **La chiave di un nome** si legge in un posto solo, `Config.KeyOfName(nome)`: la usano `Router.KeyOf` per i mittenti e `ProfileStore` per gilda e amici (M4.4). `Config.IsCharKey(testo)` dice se un testo ha la forma di una chiave.
- `Network/` e `Domain/` non si chiamano in cerchio: `Domain` non sa dei messaggi, e `Sync` e `Router` chiamano `Domain`. `Attestation` riceve e manda attraverso funzioni che `Sync` le dà.
- **Nuovi eventi del bus**, che ogni step aggiunge a §9.8: `PROFILE_CHANGED(charKey)`, subito e poi al più uno per profilo al secondo, per badge e pagine (M4.4; non quando cambia solo `seen`, né quando un profilo esce); `LEDGER_WITNESSED(id, tl)` quando un evento sale a livello 3 (M4.6).
- **Nuovi accessori di `Compat`**: `Channel.Join`, `.Leave`, `.Number`, `.Hide` e `Group.Channel` (M4.3, §9.7.5); `Guild.Size`, `.Ask`, `.Member` e `Friends.Size`, `.Name` (M4.4, §9.7.5); `Player.RaceID` (M4.5; `ClassID` c'era già).
- **Testi**: aree `NET_`, `PRIV_` e `BADGE_`, in entrambe le lingue; con M4.11 `SET_BADGE_`, `SET_NET_`, `SET_ALT_`, `PRIVACY_` e `UI_OTHER_`. Comando nuovo: `/azp privacy` (M4.11, solo con `network` acceso).
- **M4.11** (`UI/OtherProfile.lua`, `ns.OtherProfile`, caricato fra `MainFrame` e `ProfileView`; non disegna nulla): `Can(key)`, `Open(key)`, `Close()`, `Read()` (testata e stato della pagina), `Details(cat)`, `Timeline(cat)`, `Statistics()`, `OnChange(fn)`. In più `Config.ShownName(key)`, `Config:OwnCharacters()`, `Config:SetPublicAlt(key, on)`, `Config.TRAFFIC_LEVELS`, `Commands.PrivacyLines()` e `.Privacy()`, `MainFrame.OnClose(fn)`, e `Compat.Creature.Class(id)`, `.Race(id)` 🔍 (`C_CreatureInfo`).
- `/azp debug`: le sezioni "Network" (coda, esiti, scarti per motivo, messaggi al minuto per canale, conferme e testimoni in numeri) e "Profiles" (quanti, per `src`, `flagged` per controllo). Mai un nome.

## 17. Prestazioni e budget

| Metrica | Budget |
| --- | --- |
| CPU media in idle | < 0.1 ms/frame. Nessun `OnUpdate` permanente: solo eventi e `C_Timer` |
| CPU in città affollata (50 nameplate) | < 0.5 ms/frame. Lookup O(1) per `charKey`, badge riusati via pool |
| Memoria | < 8 MB con 10 000 profili, < 15 MB al limite |
| Rete in uscita, in media | ≤ 1 messaggio al secondo, anche per il client più attivo |
| Rete in uscita, in un minuto | ≤ 50 pezzi di risposte (`PRF`) e ≤ 30 domande (`PRQ`); gli altri tipi in [SPEC-06 §12.2.8](SPEC-06-network-protocol.md) |
| Rete in uscita, in un momento | Nessun limite nostro in messaggi: decide ChatThrottleLib, in byte e per tutti gli addon insieme (800 byte al secondo, fino a 4 000 dopo una pausa, 40 in più contati per ogni pezzo). Un profilo completo arriva a 23 pezzi. Le risposte vanno in `BULK` e lasciano passare i messaggi corti |
| Tempo di login | < 150 ms per caricare l'addon. Compattazione e sync differiti di 10 s |
| Polling posizione (segreti) | 1 Hz, solo fuori dalle istanze e solo se un segreto non consumato è entro 500 yard; il controllo largo che lo decide gira ai cambi di zona e ogni 10 s, solo su una mappa con segreti non consumati ([SPEC-03 §7.12.4](SPEC-03-activity-catalog.md)) |
| Scansione anti-boost (A1, A2) | 2 Hz, solo in combattimento, fuori dalle istanze e dove la regola è accesa (livello del giocatore ≤ 50 con il cap a 60) |
| Aure del giocatore (A3) | Nessuna lettura dove la regola è spenta ([#77](https://github.com/Finland6738/azeroth-prestige/issues/77)) |
| Livelli ignoti nel gruppo | Una lettura ogni 5 s, al più 12 per ogni cambio del gruppo, poi nessuna ([#121](https://github.com/Finland6738/azeroth-prestige/issues/121)) |
| Elenco delle reputazioni | Una lettura per gli `UPDATE_FACTION` dello stesso secondo; un import ritardato solo per una fazione mai vista ([#96](https://github.com/Finland6738/azeroth-prestige/issues/96)) |
| Ricette della finestra di una professione | 50 per frame (`Artisan.SLICE_ITEMS`), tutte solo all'apertura, a una ricetta appresa o se cambia il loro numero ([#78](https://github.com/Finland6738/azeroth-prestige/issues/78)) |
| Tracker di M2 | Solo eventi di gioco, nessun timer permanente; i tratti delle quest del log si rileggono al più una volta al secondo (`ns.Timers`, chiave `adventurer.scan`) |
| Backfill | Parte 15 s dopo il login, a fette di al più 4 ms o 50 voci per frame, con al più 5 richieste di dati di quest per frame, fuori dal combattimento e dalle istanze ([SPEC-03 §7.12.6](SPEC-03-activity-catalog.md)) |

## 19. Compatibilità e policy

### 19.1 Altri addon

- **Nameplate addon** (Plater, Platynator, KUI, ElvUI…): un adapter rileva l'addon e ancora il badge al suo frame del nome, se esposto. In alternativa ci si aggancia alla plate di base. Plater ha anche uno *script/mod* consigliato che chiama `AzerothPrestige.GetBadge(unit)`.
- **Unit frame addon** (ElvUI, Cell, VuhDo): esposta l'API pubblica. Adapter dedicati in fase 2.
- **Chat addon** (Prat, Chattynator): usare la catena standard dei message filter.

### 19.2 API pubblica (`AzerothPrestige`)

```lua
AzerothPrestige.GetProfile(charKey)        -- tabella read-only o nil
AzerothPrestige.GetRank(charKey, cat)      -- tierIndex, division, pp
AzerothPrestige.GetBadge(unitOrCharKey, mode) -- texturePath, coords, label
AzerothPrestige.RegisterCallback(event, fn)   -- "PROMOTION", "PROFILE_UPDATED", "LEGEND_CHANGED"
```

### 19.3 Policy Blizzard (UI Add-On Development Policy)

- Gratuito, codice non offuscato, niente pubblicità in gioco, niente raccolta di dati personali reali.
- Niente automazione del gameplay: tutte le azioni sono eventi ascoltati o clic dell'utente.
- Nessun traffico di rete che degradi il servizio: throttle e budget ([§12](SPEC-06-network-protocol.md), §17).
- Distribuzione su CurseForge e Wago con BigWigs packager.
