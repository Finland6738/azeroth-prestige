# SPEC-03: Catalogo delle attività per categoria

> Parte della [specifica di Azeroth Prestige](README.md). Nata dal documento unico v0.4 del 2026-11-26, diviso in file nel bootstrap: la numerazione delle sezioni (§) è quella del documento originale, così i rimandi restano validi in tutti i file. Legenda: ✅ confermato dal proprietario · 🟡 proposta valida fino a diversa decisione ([SPEC-11](SPEC-11-risks-open-questions.md)) · 🔍 da verificare in M0.

## 7. Catalogo attività per categoria

**Convenzioni**

- `L` = livello nativo del contenuto: livello del boss o della quest. `UnitLevel` del boss non serve: il valore viene dalle tabelle di `Data/` per `encounterID` o `questID`, con le fonti del client come riserva ([§7.12.7](#7127-livelli-dei-contenuti-rischio-r13)).
- **Sorgenti, eleggibilità e chiavi dei tracker di M2** (Delver, Pathfinder, Adventurer, Artisan, backfill): [§7.12](#712-i-tracker-di-m2-sorgenti-eleggibilità-chiavi-m21).
- **Una tantum** = una sola volta per personaggio. **Ripetibile** = soggetto a diminishing returns ([§8.2](SPEC-02-progression-scoring.md)).
- Ogni regola ha un `ruleId` stabile, usato nel ledger.
- I valori sono **iniziali di calibrazione** (🟡) e stanno in `Data/Ruleset_v1.lua`.
- **Sorgente** indica eventi e API (🔍 secondo la checklist M0).

### 7.1 ⚔️ Vanguard

| ruleId | Attività | Sorgente | Punti | Tipo / anti-abuso |
| --- | --- | --- | --- | --- |
| `VAN_BG_WIN` | Battleground vinto | `PVP_MATCH_COMPLETE` + `C_PvP.GetActiveMatchWinner` | 120 | Ripetibile. Richiede ≥ 70% della durata in BG |
| `VAN_BG_LOSS` | Battleground perso | idem | 40 | Ripetibile. Partecipazione minima come sopra; niente credito se si esce prima |
| `VAN_BG_FIRST` | Primo match in un BG specifico | idem | 200 | Una tantum per BG |
| `VAN_KB` | Killing blow in battleground | scoreboard di fine match (`C_PvP.GetScoreInfo` → `killingBlows`) 🔍 | 8 / KB | Ripetibile, senza limiti |
| `VAN_HK` | Honorable kill (delta del contatore server) | `GetPVPLifetimeStats` (diff alla sessione) | 3 / HK | Ripetibile, senza limiti. Il contatore è autorevole lato server e il gioco non assegna HK su bersagli "grigi" |
| `VAN_WPVP_HK` | HK fuori dal BG (World PvP) | idem + zona non-BG | +2 bonus / HK | Ripetibile, senza limiti |
| `VAN_DUEL_WIN` | Duello vinto | `DUEL_FINISHED` + `CHAT_MSG_SYSTEM` (vincitore) | 15 | ⛔ **Limitato** ([§8.2](SPEC-02-progression-scoring.md)): max 3 conteggiati per avversario al giorno. Avversario di livello ≥ proprio − 5 |
| `VAN_DUEL_LOSS` | Duello perso | idem | 5 | ⛔ Stessi limiti |
| `VAN_DUEL_NEWOPP` | Primo duello contro un avversario mai affrontato | idem | 10 | Una tantum per avversario, ⛔ cap 10 al giorno |
| `VAN_MIL_OBJ` | Obiettivo militare (cattura, difesa, warfare di Forever) | 🔍 eventi warfare/area POI | 50–150 | Da definire dopo la verifica dei contenuti Forever |

### 7.2 🏰 Delver

Sorgente: `ENCOUNTER_END(encounterID, encounterName, difficultyID, groupSize, success == 1)` 🔍 V1. È eleggibile chi è nel gruppo, nell'istanza e **non AFK** (`UnitIsAFK`). Morti e disconnessioni durante il pull **contano** (parità di ruolo e principio della wiki). Le regole esatte (presenza ≥ 50%, run, riserve se V1 fallisce) sono in [§7.12.2](#7122-delver).

| ruleId | Attività | Punti | Tipo |
| --- | --- | --- | --- |
| `DEL_BOSS` | Boss di dungeon sconfitto | `L × 1.0` | Ripetibile, senza limiti |
| `DEL_BOSS_RAID` | Boss di raid | `L × fattore` (10-man 2.0, 20-man 2.5, 40-man 3.0) | Ripetibile, senza limiti (il gioco stesso impone il lockout) |
| `DEL_FIRST_KILL` | Prima kill di quel boss per il personaggio | `L × 3` (dungeon), `L × 10` (raid) | Una tantum |
| `DEL_CLEAR` | Ultimo boss di un'istanza (clear) | `L × 2` | Ripetibile, senza limiti |
| `DEL_FULL_CLEAR` | **Tutti i boss** dell'istanza nella stessa run (completamento del dungeon) | `L × 3` | Ripetibile, senza limiti |
| `DEL_FIRST_FULL_CLEAR` | Primo full clear di quell'istanza per il personaggio | `L × 6` | Una tantum |
| `DEL_PROGRESS` | Primo clear completo di un raid | 2 000 / 3 000 / 5 000 (10/20/40) | Una tantum |
| `DEL_WIPE_LEARN` | 🟡 Kill dopo ≥ 5 wipe sullo stesso boss nella stessa run ("perseveranza") | `L × 1` | Una tantum per boss |

Per contenuti 10+ livelli sotto il giocatore i punti sono depotenziati ([§8.7](SPEC-02-progression-scoring.md)).

Esempio: un dungeon di livello 55 con 5 boss, completato per intero da un personaggio di livello 50–60, dà 275 + clear 110 + full clear 165 = **550 PP** a ogni run. La prima volta si aggiungono 825 (prime kill) + 330 (primo full clear).

### 7.3 🧭 Pathfinder

| ruleId | Attività | Sorgente | Punti | Tipo |
| --- | --- | --- | --- | --- |
| `PAT_AREA` | Nuova sub-zona scoperta | `UI_INFO_MESSAGE` / `C_MapExplorationInfo` (diff dello stato esplorato) 🔍 V9 | 25 | Una tantum per area |
| `PAT_ZONE_FULL` | Zona esplorata al 100% | idem, con le aree della zona in `Data/Zones.lua` | 300 | Una tantum per zona |
| `PAT_FLIGHT` | Nuovo flight path appreso | `TAXIMAP_OPENED` + `C_TaxiMap.GetAllTaxiNodes` (diff) 🔍 V9 | 60 | Una tantum per nodo |
| `PAT_SECRET` | Segreto curato raggiunto (coordinate + raggio, definito nel ruleset) | `C_Map.GetBestMapForUnit` + `C_Map.GetPlayerMapPosition`, polling a 1 Hz solo fuori dalle istanze 🔍 V9 | 100–500 | Una tantum. Lista segreti in `Data/Secrets.lua` ([Q28](SPEC-11-risks-open-questions.md)) |
| `PAT_LEGACY` | Legacy di esplorazione ottenuto | 🔍 API Legacy (V7) | `LegacyPoints × 20` | Una tantum |
| `PAT_CONTINENT` | Continente completato al 100% | derivato dalle zone di `Data/Zones.lua` | 2 000 | Una tantum |

Nota: correre avanti e indietro su un confine non rende nulla, perché tutto è una tantum (principio della wiki).

### 7.4 📜 Adventurer

| ruleId | Attività | Sorgente | Punti | Tipo |
| --- | --- | --- | --- | --- |
| `ADV_QUEST` | Quest completata | `QUEST_TURNED_IN(questID)` 🔍 V6 | `max(10, L × 1.5)` | Una tantum per questID (il gioco non la ripropone). Le daily e le ripetibili sono ripetibili senza limiti |
| `ADV_QUEST_ELITE` | Quest elite o di gruppo | `C_QuestLog.GetQuestTagInfo` 🔍 V6, o il flag di `Data/Quests.lua` per questID | ×2 | Una tantum |
| `ADV_STORY` | Capitolo o storyline completata (catena definita in `Data/Quests.lua`, [Q28](SPEC-11-risks-open-questions.md)) | derivato da questID | 500–2 000 | Una tantum |
| `ADV_REP_STANDING` | Nuovo standing raggiunto con una fazione (Friendly → Exalted) | `UPDATE_FACTION` + standing (`C_Reputation` 🔍 checklist M1) | Friendly 100, Honored 250, Revered 600, Exalted 1 500 | Una tantum per fazione e standing |
| `ADV_LEGACY` | Legacy di quest o storia | 🔍 V7 | `LegacyPoints × 20` | Una tantum |

Anti-abuso: un ciclo accetta/abbandona non rende, perché conta solo il turn-in. Le quest già completate prima dell'installazione si importano con un **backfill una tantum** (§7.9).

### 7.5 🤝 Diplomat

È la categoria più soggettiva. Usa solo **proxy misurabili** e **Commendations**.

| ruleId | Attività | Sorgente | Punti | Tipo / anti-abuso |
| --- | --- | --- | --- | --- |
| `DIP_HELP_LOW` | Completare un contenuto in gruppo (quest, boss) con un membro ≥ 10 livelli sotto di te e sotto il 60 | `UnitLevel` dei membri al momento dell'evento | 30 per membro aiutato, per evento | Ripetibile, senza limiti. Regola anti-alt ([§8.5](SPEC-02-progression-scoring.md)). È il rovescio della regola anti-boost ([§8.6](SPEC-02-progression-scoring.md)): chi aiuta prende questi punti, chi è aiutato non prende punti |
| `DIP_MENTOR` | Il membro aiutato è un utente addon e ti attesta come "mentore" | attestazione dal suo client | 150 | ⛔ È un'attestazione tra due persone, quindi segue le regole delle Commendations: una volta per coppia ogni 7 giorni |
| `DIP_COMMEND` | Commendation ricevuta, di tipo *Gentile*, *Guida* o *Paziente* | messaggio `CMD` ([§12](SPEC-06-network-protocol.md)) | 50 | ⛔ Vedi regole sotto |
| `DIP_EVENT_ATTEND` | Check-in a un Prestige Event (RP, social) | §7.8 | 80 | Ripetibile. Requisiti di eleggibilità dell'evento (durata minima, partecipanti) |
| `DIP_RP_EVENT` | Check-in a un Prestige Event marcato *RP* (solo realm RP/RP-PvP) | §7.8 | +40 bonus | Idem |
| `DIP_GUILD_WELCOME` | 🟡 Primo gruppo con un nuovo membro di gilda entrato da < 7 giorni | roster + gruppo | 40 | Una tantum per membro |

**Regole delle Commendations (🟡):**

- Si possono dare solo a chi ha condiviso con te un gruppo per ≥ 15 minuti **e** almeno un evento completato (quest, boss, BG) nelle ultime 24 h.
- Ogni giocatore ne dà al massimo **5 a settimana**, **1 per destinatario ogni 7 giorni**.
- Chi dà deve essere di livello ≥ 20, con profilo registrato da ≥ 7 giorni.
- Tipi: Diplomat (*Gentile*, *Guida*, *Paziente*) e Steward (*Organizzatore*, *Leader*).
- Chi riceve ottiene PP pieni dalle prime 10 commendations della settimana; oltre, valgono il 25%.
- **Anti-collusione:** dallo stesso donatore, dopo 5 commendations a vita il valore scende al 10%.

### 7.6 ⚒️ Artisan

| ruleId | Attività | Sorgente | Punti | Tipo |
| --- | --- | --- | --- | --- |
| `ART_SKILL` | Punto di skill guadagnato in una professione | `GetProfessions` / `GetProfessionInfo` (diff) 🔍 V10 | 5 (primarie), 3 (secondarie) | Una tantum per punto (lo skill è monotono) |
| `ART_SKILL_MAX` | Professione al massimo | derivato | 1 500 | Una tantum per professione |
| `ART_RECIPE` | Nuova ricetta appresa | `NEW_RECIPE_LEARNED` e scansione all'apertura della trade skill (diff) 🔍 V10 | `10 + reqSkill / 10` | Una tantum per ricetta |
| `ART_RECIPE_RARE` | Ricetta rara (drop, reputazione: flag di `Data/Professions.lua`) | idem | ×5 | Una tantum |
| `ART_FIRST_CRAFT` | Primo craft di una ricetta | `UNIT_SPELLCAST_SUCCEEDED("player")` + mapping spell→recipe 🔍 V10 | 20 | Una tantum per ricetta |
| `ART_CRAFT` | Craft ripetuto | idem | 2 | ⛔ **Limitato**: DR ([§8.2](SPEC-02-progression-scoring.md)), cap 100/giorno |
| `ART_CRAFT_FOR_OTHER` | Oggetto craftato da te consegnato in trade a un altro giocatore | trade + item crafted di recente | 25 | ⛔ Max 1 per partner al giorno, cap 250/giorno. Regola anti-alt ([§8.5](SPEC-02-progression-scoring.md)) |

### 7.7 💰 Merchant

Non si premia il volume d'oro. Si premiano **varietà, controparti distinte e continuità**.

| ruleId | Attività | Sorgente | Punti | Tipo / anti-abuso |
| --- | --- | --- | --- | --- |
| `MER_AH_SALE` | Asta venduta | mail invoice (`GetInboxInvoiceInfo`) 🔍 | `5 + 10 × log10(1 + prezzo_in_oro)` | ⛔ Cap 300/giorno. Valore pieno solo per il primo acquisto di ogni acquirente distinto nel giorno. Niente punti se l'acquirente è un alt ([§8.5](SPEC-02-progression-scoring.md)) |
| `MER_AH_BUYER` | Nuovo acquirente distinto nella settimana | invoice (nome buyer) | 10 | ⛔ Cap 200/settimana |
| `MER_TRADE` | Trade completato con scambio bilaterale (oggetto ↔ oro o oggetto) | `TRADE_*` events | 15 | ⛔ Max 2 per partner al giorno, cap 150/giorno. **Zero punti tra alt** ([§8.5](SPEC-02-progression-scoring.md)) |
| `MER_ITEM_VARIETY` | Primo oggetto *diverso* venduto (itemID mai venduto) | invoice | 8 | Una tantum per itemID |
| `MER_STREAK` | Settimana con ≥ 10 vendite in ≥ 4 giorni diversi | derivato | 200 | Una volta a settimana |
| `MER_CONTRACT` | Prestige Contract completato (§7.10) | protocollo | 100 | Max 3 al giorno |

✅ Il commercio tra personaggi dello stesso account **non dà punti** ([§8.5](SPEC-02-progression-scoring.md)). Scala log, cap e "acquirenti distinti" limitano anche gli scambi tra amici compiacenti.

### 7.8 🏛️ Steward

| ruleId | Attività | Sorgente | Punti | Tipo / anti-abuso |
| --- | --- | --- | --- | --- |
| `STE_EVENT_HOST` | Organizzare un Prestige Event concluso con ≥ 5 partecipanti distinti con check-in | protocollo `EVT` | 20 × partecipanti (max 25 conteggiati) | Ripetibile. Requisiti di eleggibilità (§7.8); i partecipanti alt dell'organizzatore non contano |
| `STE_EVENT_SERIES` | 4 eventi validi in 4 settimane diverse | derivato | 1 000 | Ripetibile, una volta ogni 4 settimane |
| `STE_RECRUIT` | Nuovo membro invitato da te (`GuildInvite` hook) e ancora in gilda dopo 14 giorni | roster | 150 | Ripetibile. Gli alt non contano |
| `STE_GUILD_ROLE` | Essere GM o officer di una gilda con ≥ 20 membri attivi (online almeno una volta in 7 giorni) | `GetGuildInfo`, roster | 100 a settimana | Una volta a settimana |
| `STE_COMMEND` | Commendation ricevuta di tipo *Organizzatore* o *Leader* | protocollo | 50 | Regole come in §7.5 |
| `STE_GROUP_LEAD` | Leader di un gruppo che completa un'istanza o vince un BG | `UnitIsGroupLeader` all'evento | 30 | Ripetibile, senza limiti |

**Prestige Events (🟡):**

1. L'organizzatore crea un evento dal pannello: nome, tipo (Social/RP/PvP/PvE/Guild), luogo e orario. L'evento viene annunciato su `GUILD` e sul canale di discovery.
2. All'avvio, gli utenti entro circa 40 yard dall'organizzatore (stessa sub-zona, conferma reciproca via whisper) fanno **check-in** con un clic.
3. A fine evento (min 20 min, max 4 h) l'organizzatore chiude l'evento. Ogni partecipante conserva l'attestazione `EVT_ATTEND` firmata dal mittente.

### 7.9 Backfill alla prima installazione (✅)

Al primo avvio su un personaggio già avanzato si importa ciò che è **interrogabile dal server**: quest completate, reputazioni, skill e ricette, flight path, esplorazione, HK lifetime e Legacy.

- Gli eventi importati entrano nel ledger come `BACKFILL` al **100% dei PP**: chi installa tardi non è penalizzato su ciò che il server può confermare. Il trust level è `Corroborated` (tl = 2). Non generano celebrazioni individuali: c'è un'unica celebrazione "Benvenuto in Azeroth Prestige" con il rank di partenza.
- Restano esclusi dal backfill boss kill, eventi sociali e commerciali (non interrogabili).
- Fonti, ordine, budget e casi limite del backfill di M2: [§7.12.6](#7126-backfill).

### 7.10 Prestige Contracts (🟡, fase 3)

Una bacheca P2P di richieste di craft:

1. Il buyer pubblica una richiesta (item, materiali forniti sì/no, compenso).
2. Un crafter la accetta.
3. Il contratto è completo quando un trade consegna l'item richiesto e il buyer lo attesta.
4. Punti: Merchant al buyer e al crafter, `ART_CRAFT_FOR_OTHER` al crafter.

### 7.11 Come il ruleset v1 legge il catalogo (M1.7)

`Data/Ruleset_v1.lua` ha tutte le 54 regole di §7.1–§7.8 con i valori delle tabelle; `Tests/test_ruleset.lua` legge gli id da questo file e fallisce se una regola manca o è in più. Dove una cella si poteva leggere in più modi, il ruleset applica la lettura più letterale, qui sotto; le letture che spettano al proprietario sono in [Q24](SPEC-11-risks-open-questions.md).

- **Limiti delle famiglie** ([§8.2](SPEC-02-progression-scoring.md), campi di [SPEC-04 §10.7](SPEC-04-data-model.md)). "Max N per X" è `perKey` (eventi contati per soggetto nella finestra), "cap N/giorno" o "/settimana" sono PP (`cap`), come nell'esempio di `ART_CRAFT`. Fa eccezione `VAN_DUEL_NEWOPP`: "cap 10 al giorno" conta gli avversari nuovi (`maxCount = 10`), come nell'esempio di SPEC-04. `MER_CONTRACT` "max 3 al giorno" è `maxCount = 3`. `MER_AH_SALE` "valore pieno solo per il primo acquisto di ogni acquirente distinto nel giorno": il soggetto è l'acquirente, e il DR riduce gli acquisti successivi dello stesso acquirente.
- **Una volta ogni 7 giorni** (`DIP_MENTOR`, `DIP_COMMEND`, `STE_COMMEND`): nel ledger di chi riceve è `perKey = 1` per soggetto (il donatore) nella finestra `week` della settimana di calendario ([Q23](SPEC-11-risks-open-questions.md)), non 7 giorni scorrevoli (Q24). I 7 giorni scorrevoli li controlla il client di chi dà, prima di inviare (M5).
- **Le regole delle Commendations ricevute** (prime 10 della settimana piene, poi 25%; dopo 5 a vita dallo stesso donatore, 10%) sono salvate nel campo `commend` di `DIP_COMMEND` e `STE_COMMEND` e si applicano con il tracker (M5.1): la catena di M1.6 non le conosce ancora.
- **Una volta a settimana / ogni 4 settimane** (`MER_STREAK`, `STE_GUILD_ROLE`, `STE_EVENT_SERIES`): regole `once` il cui soggetto è la settimana (`wk:<indice>`) o il blocco di 4 settimane (`w4:<indice>`), con la settimana di [Q23](SPEC-11-risks-open-questions.md). Non sono famiglie limitate, quindi niente DR.
- **Moltiplicatori** (`ADV_QUEST_ELITE` ×2, `ART_RECIPE_RARE` ×5): l'evento della quest elite o della ricetta rara si registra **al posto** di `ADV_QUEST` o `ART_RECIPE` e vale il doppio (o cinque volte) del valore base, non si aggiunge a esso (Q24).
- **Quest daily e ripetibili**: `ADV_QUEST` è `once` per questID; per una daily o una ripetibile il tracker (M2) mette il turn-in nel soggetto (`qr:<questID>@<t>`), così si ripete senza limiti. Quel turn-in non lascia una chiave una tantum, e la compattazione li riunisce per quest ([SPEC-04 §10.1, §10.5](SPEC-04-data-model.md)).
- **Raid** (`DEL_BOSS_RAID`, `DEL_PROGRESS`): la taglia è quella nominale dell'istanza (`c.g`, dalla tabella degli encounter di M2); una taglia tra due classi prende la più bassa (es. 25 → 20-man), sotto 10 vale come 10-man (Q24). `DEL_FIRST_KILL` distingue dungeon e raid con `c.r`.
- **Valori da tabelle dati** (`PAT_SECRET` 100–500, `ADV_STORY` 500–2 000): il valore del segreto o della catena arriva nel contesto (`c.v`) dalle tabelle di M2 ed è tenuto nell'intervallo del catalogo.
- **`STE_EVENT_HOST`**: sotto i 5 partecipanti distinti vale 0; oltre i 25 conta 25. `DIP_HELP_LOW` e `STE_EVENT_HOST` contano in `c.n` solo chi non è un alt.
- **`VAN_MIL_OBJ`** esiste ma è spenta (`status = "off"`, 0 punti, [Q17](SPEC-11-risks-open-questions.md)): i 50–150 punti si definiscono in M5.1 con un nuovo ruleset.
- **Anti-boost** ([§8.6.2](SPEC-02-progression-scoring.md)): `encounter` per i boss, `run` per clear, full clear e `DEL_PROGRESS`, `quest` per `ADV_QUEST*` e `ADV_STORY`, `rep` per `ADV_REP_STANDING`, `instant` per tutto il resto (anche `ADV_LEGACY`).
- **Backfill** ([§7.9](#79-backfill-alla-prima-installazione-)): le regole interrogabili dal server e quelle derivate da esse (`PAT_*` tranne `PAT_SECRET`, `ADV_*`, `ART_SKILL*`, `ART_RECIPE*`, `VAN_HK`).
- **Gli switch** di `Core/Features.lua` accendono i tracker, non le regole: ogni regola è nel ruleset anche se il suo tracker è spento.

### 7.12 I tracker di M2: sorgenti, eleggibilità, chiavi (M2.1)

Scritto nello step M2.1, prima del codice di M2: gli step M2.2–M2.8 implementano questa sezione e le interfacce di [SPEC-01 §9.12](SPEC-01-platform-architecture.md). **Il probe di M0 non è ancora stato eseguito nel client** (`docs/spike/M0-results.md` non esiste ancora): ogni sorgente qui sotto è un'**ipotesi marcata 🔍**, con il controllo del probe che la decide ([specifica del probe](../spike/README.md), in inglese) e la riserva prevista se il controllo fallisce. Lo step M0.9 le conferma o le corregge. Un tracker scritto prima di M0.9 usa la sorgente principale e tiene la riserva dietro la stessa funzione di `Compat`, così un esito negativo cambia un solo punto. Il riepilogo delle ipotesi è in §7.12.10, le domande per il proprietario sono [Q26–Q30](SPEC-11-risks-open-questions.md).

#### 7.12.1 Convenzioni comuni dei tracker

- **Un tracker per categoria** in `Trackers/<Nome>.lua`, costruito su `Trackers/Base.lua` ([SPEC-01 §9.12](SPEC-01-platform-architecture.md)). Ascolta gli eventi di gioco con AceEvent e legge il client solo tramite `Compat` e `Restrictions` (§9.6): un valore secret diventa `nil`, e la parte che ne dipende non conta, mai un errore Lua.
- **Switch** (§7.12.9, [ADR 0017](../adr/0017-feature-switches.md)): con lo switch spento il tracker non registra eventi di gioco, non scrive stato e non aggiunge nulla al ledger. Lo switch si legge all'avvio e di nuovo a ogni evento.
- **Registrazione.** Ogni evento passa da `tracker:Record(ruleId, k, c, opts)` e poi da `Ledger:Record`, che aggiunge `pl`, `gmx` e `dy`, dà il verdetto anti-boost e applica la regola anti-alt ([SPEC-01 §9.7.13](SPEC-01-platform-architecture.md)). Il tracker mette nel contesto solo i campi che la regola legge, tra quelli di [SPEC-04 §10.4](SPEC-04-data-model.md) (`l`, `d`, `g`, `r`, `v`, `s`, `sec`, `rs`, `lp`): **M2 non aggiunge campi di contesto**.
- **Tempo.** `t` è l'ora del server dell'evento di gioco, letta nel suo gestore. Le regole ripetibili nascono sempre da un evento di gioco con il suo istante; ciò che si legge di nuovo dopo un `/reload` (skill, standing, aree esplorate, nodi di volo, ricette) produce solo regole una tantum ([SPEC-04 §10.5](SPEC-04-data-model.md)).
- **Eleggibilità non soddisfatta = nessun evento.** Non è un evento a 0 punti: non consuma chiavi una tantum, quindi una kill eleggibile vista più tardi darà ancora la prima kill. Il tracker conta gli scarti per motivo (`AFK`, `PRESENCE`, `ELSEWHERE`, `NO_LEVEL`, `NO_DATA`, `SECRET`) nella sua sezione di `/azp debug`, senza nomi.
- **Una tantum già consumate.** Prima di una regola `once` il tracker chiede `Ledger:IsConsumed` e non registra nulla se la chiave è già usata. Per le coppie che si sostituiscono ([Q24](SPEC-11-risks-open-questions.md): `ADV_QUEST` / `ADV_QUEST_ELITE`, `ART_RECIPE` / `ART_RECIPE_RARE`) controlla tutte e due le chiavi, così un flag elite o raro che cambia non dà due eventi.
- **Linea di base.** Le regole che nascono dal confronto di uno stato (skill, standing, aree, nodi, ricette) partono da una linea di base salvata nel CharDB (`trackers`, [SPEC-04 §10.1](SPEC-04-data-model.md)). La prima lettura dopo l'installazione è la linea di base: con lo switch `backfill` acceso ciò che contiene si importa (§7.12.6), altrimenti non dà punti. È un evento dal vivo solo ciò che cambia **dopo** la linea di base. Una linea di base non scende mai (un rank perso e riguadagnato non conta due volte).
- **Sola lettura** ([SPEC-04 §10.6](SPEC-04-data-model.md)): il tracker non registra e tiene le linee di base solo per la sessione.
- **Anti-boost**: il tracker passa a `Ledger:Record` lo `span` che il tipo di regola chiede (§8.6.2, [SPEC-01 §9.7.14](SPEC-01-platform-architecture.md)); il verdetto resta di `Domain/Boost/`. Nessuna regola dei tracker di M2 ha una controparte (`c.o`): la regola anti-alt di §8.5 entra con `ART_CRAFT_FOR_OTHER` (M5.3). `Trackers/Base.lua` offre comunque `IsAlt` ai tracker di M5.

#### 7.12.2 Delver

**Sorgenti** (🔍 V1, salvo dove indicato).

| Cosa | Sorgente principale | Riserva se il probe la smentisce |
| --- | --- | --- |
| Inizio del pull | `ENCOUNTER_START(encounterID, encounterName, difficultyID, groupSize)` | `C_InstanceEncounter.IsEncounterInProgress()` al `PLAYER_REGEN_DISABLED` (un inizio senza id, che si lega all'id della fine) |
| Fine ed esito | `ENCOUNTER_END(…, success)`: `1` kill, `0` wipe | `BOSS_KILL(encounterID)` per le kill; i wipe non si vedono più e `DEL_WIPE_LEARN` resta senza fonte |
| Istanza | `GetInstanceInfo()`: `instanceType` (`party`, `raid`), `difficultyID`, `maxPlayers`, `instanceID` (id della mappa dell'istanza) | nessuna: senza un'istanza leggibile Delver non registra (rischio R1) |
| AFK | `UnitIsAFK("player")` all'`ENCOUNTER_END`; `PLAYER_FLAGS_CHANGED("player")` durante il pull per i secondi AFK | se è secret il requisito AFK non si applica e conta solo la presenza (limite dichiarato) |
| Kill non vista (disconnessione, spirito fuori dall'istanza, `/reload`) | l'encounter aperto salvato nel CharDB e, al rientro nella stessa istanza, `C_RaidLocks.IsEncounterComplete(instanceID, encounterID, difficultyID)` | nei dungeon senza lockout nessuna: la kill è persa (limite dichiarato) |
| Livello `L`, taglia, boss finale, boss del full clear | `Data/Encounters.lua` (§7.12.8); su WoW Forever, senza diario degli incontri, dai boss osservati in gioco ([Q33](SPEC-11-risks-open-questions.md)) | §7.12.7 (🔍 L) |
| Livelli dei membri (`c.gmx`, trigger G) | `Compat.Group.MemberLevels()` (M1.9, 🔍 V19) | [Q25](SPEC-11-risks-open-questions.md): un livello che non si legge non annulla i punti |

**Eleggibilità di una kill** (§8.3; [Q9](SPEC-11-risks-open-questions.md): nessun punto per il trash). Un `ENCOUNTER_END` con `success = 1` è eleggibile per il giocatore se valgono tutte:

1. **Stessa istanza.** Il giocatore è in un'istanza `party` o `raid`, la stessa (`instanceID`) dell'`ENCOUNTER_START` visto. Un encounter fuori da un'istanza (un world boss) non è di Delver (`ELSEWHERE`).
2. **Inizio visto.** Il client ha visto l'`ENCOUNTER_START` di quell'encounter, o lo aveva salvato prima di un `/reload` o di una disconnessione. Chi entra a pull già iniziato non ha un inizio e non è eleggibile (`PRESENCE`).
3. **Presenza ≥ 50%** della durata: `END − START − secondi AFK ≥ 0.5 × (END − START)`, con l'ora del server. Morte, spirito rilasciato e disconnessione **contano come presenza** (§7.2); toglie tempo solo l'AFK. Un pull di 0 secondi conta come presenza piena.
4. **Non AFK alla fine** (`AFK`).
5. **Encounter con un livello**: l'`encounterID` è in `Data/Encounters.lua`, oppure la riserva di §7.12.7 dà un livello. Altrimenti nessun evento (`NO_LEVEL`): la prima kill resta da prendere quando la tabella lo conoscerà.

Non serve un gruppo: un boss ucciso da soli conta. Il livello del boss rispetto al giocatore lo regola solo il divisore di §8.7.

**Run.** Una run è la serie di encounter del personaggio in un'istanza. È salvata nel CharDB (`trackers.delver.run`), così sopravvive a `/reload`, disconnessione e uscita per riparare. Proposta ([Q30](SPEC-11-risks-open-questions.md)): una run nuova comincia al primo encounter finito (kill o wipe) se non c'è una run aperta, oppure se quella aperta è di un'altra istanza o difficoltà, oppure se il boss era già stato ucciso nella run (l'istanza è stata resettata), oppure se sono passate più di 4 ore dall'ultimo encounter della run (`Delver.RUN_TIMEOUT`), oppure se nei raid l'id del lockout (`GetSavedInstanceInfo`, 🔍 V1) è cambiato. Il client può avere un elenco vecchio delle istanze salvate: l'addon lo chiede (`RequestRaidInfo` 🔍) **una volta quando il giocatore entra in un raid**, e a `UPDATE_INSTANCE_INFO` 🔍 la run aperta prende l'id se non ne aveva, o se l'aveva letto mentre la risposta mancava ([#122](https://github.com/Finland6738/azeroth-prestige/issues/122)). Un id che arrivi tardi per la prima volta quindi non divide la run: solo un id diverso ne comincia una nuova, al primo encounter finito. Una seconda fine della stessa kill non è una kill dopo un reset: la run resta com'è (`REPEAT`, sotto). Si tiene una sola run aperta. La run ricorda, per ogni boss, se la kill era eleggibile e il suo `why` di boost, e conta i wipe per boss.

**Regole.**

| ruleId | Quando | `k` | Contesto | Anti-boost (`span`) |
| --- | --- | --- | --- | --- |
| `DEL_BOSS` | Kill eleggibile in un'istanza `party` | `enc:<encounterID>` | `l` del boss, `d`, `g` (taglia nominale dell'istanza) | `{ from = START, to = END }` |
| `DEL_BOSS_RAID` | Kill eleggibile in un'istanza `raid`, **al posto** di `DEL_BOSS` | `enc:<encounterID>` | `l`, `d`, `g`, `r = 1` | idem |
| `DEL_FIRST_KILL` | Prima kill eleggibile di quel boss, in aggiunta | `enc:<encounterID>` | `l`, `d`, `g`, `r` | idem |
| `DEL_WIPE_LEARN` | Kill eleggibile dopo almeno 5 wipe sullo stesso boss nella stessa run (`Delver.WIPES_TO_LEARN`, 🟡 [Q16](SPEC-11-risks-open-questions.md)), in aggiunta | `enc:<encounterID>` | `l`, `d`, `g`, `r` | idem |
| `DEL_CLEAR` | Kill eleggibile del boss finale dell'istanza (`last`) | `inst:<instanceID>` | `l` dell'istanza, `d`, `g`, `r` | `{ bossVoid }` = il primo `why` `BOOST:*` dei boss della run |
| `DEL_FULL_CLEAR` | La kill che completa, nella stessa run, le kill eleggibili di **tutti** i boss di `bosses` | `inst:<instanceID>` | idem | idem |
| `DEL_FIRST_FULL_CLEAR` | Il primo `DEL_FULL_CLEAR` di quell'istanza, in aggiunta | `inst:<instanceID>` | idem | idem |
| `DEL_PROGRESS` | Il primo `DEL_FULL_CLEAR` di un raid, in aggiunta | `inst:<instanceID>` | `g`, `r = 1` | idem |

- Un wipe conta per `DEL_WIPE_LEARN` se il giocatore soddisfa le condizioni 1–3 a quell'`ENCOUNTER_END`. I wipe si contano solo per la run in corso.
- Un boss ucciso senza eleggibilità resta nella run come "non eleggibile": quella run non dà il full clear al giocatore (chi entra a metà, o era AFK, non lo prende).
- Le regole della run si registrano alla kill che le completa, con il `t` di quella kill: il full clear può completarsi su un boss che non è il finale, se l'ordine cambia.
- Esempio di §7.2: un dungeon di livello 55 con 5 boss di livello 55 dà 5 × `DEL_BOSS` (275) + `DEL_CLEAR` (110) + `DEL_FULL_CLEAR` (165) = 550 PP; la prima volta anche 5 × `DEL_FIRST_KILL` (825) e `DEL_FIRST_FULL_CLEAR` (330). È il caso di prova di M2.3.
- **Kill non vista.** Al `PLAYER_ENTERING_WORLD` (e 5 s dopo) nella stessa istanza, se c'è un encounter aperto salvato che non è più in corso e il lockout lo dà completato, il tracker cancella l'encounter aperto **prima** di registrare (così un secondo `/reload` non lo rifà), poi registra la kill con `t` = ora del controllo e `span = { from = START, to = t }`. Le condizioni 3 e 4 si valutano sull'ultimo stato salvato, e il tempo passato fuori conta come presenza (§7.2). Un encounter aperto da più di un'ora, o di un'altra istanza, si scarta.
- In istanza la scansione A1/A2 non gira (§17) e i livelli dei membri potrebbero non leggersi (🔍 V19): lì l'anti-boost si appoggia al trigger G con il limite di [Q25](SPEC-11-risks-open-questions.md), e ad A3 se V20 lo permette.

**Come il codice legge questa sezione** (M2.3, `Trackers/Delver.lua`):

- Il boost di un boss si ricorda per **ogni** boss ucciso della run, anche se la kill non era eleggibile (AFK, ingresso a pull iniziato): in quel caso il verdetto è quello che `Boost` dà per il tempo dell'encounter (senza un inizio visto, per l'istante della fine). Quel boss annulla clear e full clear della run.
- Se `UnitIsAFK` non si legge alla fine, il tempo AFK ancora aperto non si conta. Dopo un `/reload` o un nuovo accesso a pull ancora in corso, se il personaggio non è più AFK il tempo AFK rimasto aperto non si conta (la disconnessione è presenza).
- Un caricamento in un'altra istanza di dungeon o raid scarta l'encounter aperto (poi la fine di quel pull vale `PRESENCE`); fuori da ogni istanza l'encounter aperto resta, in attesa del rientro. Una fine in un'istanza diversa da quella dell'inizio è `ELSEWHERE`.
- **Fine ripetuta** ([#71](https://github.com/Finland6738/azeroth-prestige/issues/71)). Una fine di cui non si è visto l'inizio, per un boss che la run aperta ha ucciso al più 30 s prima (`Delver.REPEAT_WINDOW`), è la stessa kill detta due volte dal client, o già presa dal lockout: vale `REPEAT`, non registra nulla e non tocca né la run né il pull già aperto di un altro boss. Un boss ucciso di nuovo dopo un vero reset ha il suo inizio, oppure arriva più tardi, e apre una run nuova come sopra.
- Il livello delle unità boss si legge all'inizio, a `INSTANCE_ENCOUNTER_ENGAGE_UNIT` e alla fine, e vale il più alto.
- Un'istanza che `Data/Encounters.lua` non ha dà le regole dei boss ma nessuna regola della run (`NO_DATA`). `DEL_CLEAR`, `DEL_FULL_CLEAR` e `DEL_FIRST_FULL_CLEAR` chiedono il livello dell'istanza (`NO_LEVEL` se manca); `DEL_PROGRESS` no. Dove la tabella dice taglia (`g`) e raid, vale sul client.
- Dopo il full clear, un boss opzionale ucciso nella stessa run non lo ripete.
- Le riserve per il caso in cui V1 fallisca (`BOSS_KILL`, l'inizio da `IsEncounterInProgress`) **non sono ancora nel codice**: le aggiunge M0.9 se il probe smentisce la sorgente principale.

#### 7.12.3 Adventurer

**Sorgenti.**

| Cosa | Sorgente principale | Riserva |
| --- | --- | --- |
| Turn-in | `QUEST_TURNED_IN(questID, xpReward, moneyReward)` 🔍 V6 | `QUEST_REMOVED(questID)` + `C_QuestLog.IsQuestFlaggedCompleted(questID)` letto 1 s dopo |
| Abbandono | `QUEST_REMOVED` senza turn-in nei 2 s prima e con la quest non completata | — |
| Tratti della quest: livello, elite o di gruppo, ripetibile | letti al `QUEST_ACCEPTED` e alle scansioni del log, salvati per questID finché la quest è nel log (`trackers.adventurer.log`): `C_QuestLog.GetQuestDifficultyLevel`, `C_QuestLog.GetQuestTagInfo` (`isElite`, `tagID` di gruppo, dungeon o raid), `C_QuestLog.IsRepeatableQuest`, la `frequency` del log 🔍 V6, L | i valori di `Data/Quests.lua`, che dove ci sono vincono sul client |
| Obiettivi avanzati da BOOSTED | `Domain/Boost/Boost.lua` (M1.9: `QUEST_LOG_UPDATE`, `UNIT_QUEST_LOG_CHANGED`) | — |
| Standing | `UPDATE_FACTION` → `Compat.Reputation.Reactions()` (lo standing 1–8, non il valore di reputazione di `Standings()`), confronto con la linea di base (🔍 checklist M1: righe e `reaction` di `C_Reputation`) | un header chiuso nasconde le sue fazioni: lo standing si registra quando la riga torna visibile (è una tantum, non si perde nulla) |
| Storyline | catene di `Data/Quests.lua`, complete quando tutte le loro quest sono `IsQuestFlaggedCompleted` | — |
| Legacy | 🔍 V7 (il dump non ha un namespace Legacy) | finché M0.9 non trova una fonte, `ADV_LEGACY` non ha codice (rischio R11) |

**Regole.**

| ruleId | Quando | `k` | Contesto | Anti-boost (`span`) |
| --- | --- | --- | --- | --- |
| `ADV_QUEST` | Turn-in di una quest non elite | `q:<questID>`; per una daily o ripetibile `qr:<questID>@<t>` | `l` | `{ quest = questID }`, poi `Boost:ClearQuest(questID)` |
| `ADV_QUEST_ELITE` | Turn-in di una quest elite o di gruppo, **al posto** di `ADV_QUEST` (Q24) | idem | `l` | idem |
| `ADV_STORY` | Il turn-in che completa una catena | `st:<chainId>` | `v` della catena | `{ quest = questID }` della quest appena consegnata (§8.6.2: BOOSTED al turn-in o quella quest con il flag) |
| `ADV_REP_STANDING` | Ogni standing da 5 (Friendly) a 8 (Exalted) superato rispetto alla linea di base, un evento per standing | `rep:<factionID>:<s>` | `s` | `{ faction = factionID }`, poi `Boost:ClearRep(factionID)` |
| `ADV_LEGACY` | 🔍 V7 | `lg:<id>` | `lp` | istante dell'evento |

- Accettare o abbandonare non dà nulla: conta solo il turn-in. L'abbandono toglie il flag di boost della quest (`Boost:ClearQuest`): è un'uscita dal registro senza turn-in entro 2 s, oppure, se il client è rimasto fermo più di 3, entro altri 2 ([SPEC-01 §9.7.14](SPEC-01-platform-architecture.md)).
- **Ripetibile** = `IsRepeatableQuest`, oppure `frequency` daily o weekly, oppure `rp` in `Data/Quests.lua`. Le ripetibili non entrano mai nel backfill. Una quest rigiocata (`wasReplayQuest`, `IsQuestReplayable`) trova la sua chiave `q:` già consumata e non dà nulla.
- **Elite o di gruppo** = `isElite`, oppure un `tagID` di gruppo, dungeon o raid (gli id che V6 registra), oppure `e` in `Data/Quests.lua`.
- Una quest il cui `questID` è secret non dà evento (`SECRET`). Una quest senza livello noto: [Q26](SPEC-11-risks-open-questions.md).
- Il livello `l` è quello della quest (§7.12.7), mai quello del giocatore: il divisore di §8.7 fa il resto.

**Come il codice legge questa sezione** (M2.4, `Trackers/Adventurer.lua`):

- L'ordine tra `QUEST_REMOVED` e `QUEST_TURNED_IN` non è provato (🔍 I6): la rimozione aspetta 2 s (`Adventurer.ABANDON_WINDOW`) il turn-in, in un senso o nell'altro. Solo dopo l'attesa, o se la quest viene ripresa prima, l'abbandono toglie il flag di boost e i tratti salvati; una quest che risulta completata non è un abbandono. Fa eccezione quella che risultava completata **già mentre era nel registro**: è una ripetibile fatta prima, e il client lo dice sempre, quindi il flag non spiega come è uscita. Per quella conta solo il turn-in: se nell'attesa non arriva, è un abbandono come gli altri, a meno che la quest sia di nuovo nel registro. Lo stato di prima si legge all'accettazione e alla prima lettura del registro, e non si salva; se non si è potuto leggere (per esempio la quest è rimasta sotto un header chiuso dal login) il flag di boost resta fino al turn-in. La riserva del turn-in (`QUEST_REMOVED` + `IsQuestFlaggedCompleted`) **non è ancora nel codice**: la aggiunge M0.9 se il probe smentisce `QUEST_TURNED_IN`.
- Il registro si legge al login, a `PLAYER_ENTERING_WORLD` e, dopo `QUEST_LOG_UPDATE`, al più una volta al secondo; ogni quest si rilegge finché il suo livello non si sa. Il livello salvato vince su quello letto al turn-in; elite e ripetibile, una volta visti, restano; alla ripresa di una quest i tratti ripartono da zero. La prima lettura della sessione che trova quest **e legge il registro intero** toglie i tratti di quelle uscite dal registro senza che l'addon le vedesse.
- **Registro intero** ([#87](https://github.com/Finland6738/azeroth-prestige/issues/87)). Il limite delle righe lette serve solo contro una risposta assurda: il doppio delle quest che il client permette (`C_QuestLog.GetMaxNumQuestsCanAccept`, 🔍 V6), mai meno di 200 (`Compat.Quests.MIN_ROWS`). La lettura non è intera se le righe superano il limite, se una riga non si legge o se le quest elencate sono meno di quelle che il client conta (per esempio sotto un'intestazione chiusa): allora i tratti salvati di una quest che non si è vista restano.
- Tag di gruppo, dungeon e raid: gli id di `Enum.QuestTag` 1, 62, 81, 85, 88, 89. `frequency` 1 (daily) e 2 (weekly) sono ripetibili; il 3 (`ResetByScheduler`) no, finché V6 non dice che cosa è.
- **Quando si legge la reputazione** ([#96](https://github.com/Finland6738/azeroth-prestige/issues/96)). Gli `UPDATE_FACTION` arrivano a gruppi e non dicono che cosa è cambiato: l'elenco si legge una volta sola, 1 s dopo il primo (`Adventurer.REP_DELAY`). Un guadagno porta l'ora, il livello e il gruppo del suo evento, e si giudica con lo stato di boost di quel momento: ciò che aspetta si legge subito prima che lo stato cambi (`Boost:BeforeChange`), al logout o `/reload` (`PLAYER_LOGOUT`, 🔍 il client risponde ancora) e prima che il backfill importi le reputazioni.
- Reputazione: la linea di base è **per fazione**, lo standing più alto visto. Una fazione vista per la prima volta (anche perché la sua intestazione era chiusa) prende solo la linea di base; ciò che aveva già lo importa il backfill. Prima di registrare, il tracker chiede a `Boost` di confrontare subito la reputazione (`Boost:SyncReputation`), così il verdetto non dipende dall'ordine dei due gestori di `UPDATE_FACTION`; gli standing passati insieme hanno lo stesso verdetto, e il flag della fazione si toglie dopo di essi (uno standing sotto Friendly non lo toglie).
- Una storyline senza valore (`v`) non si registra (`NO_DATA`) e non consuma la chiave.

#### 7.12.4 Pathfinder

**Sorgenti** (🔍 V9, salvo dove indicato).

| Cosa | Sorgente principale | Riserva |
| --- | --- | --- |
| Segnale di scoperta | `UI_INFO_MESSAGE` con il tipo `ERR_ZONE_EXPLORED` o `ERR_ZONE_EXPLORED_XP` (`GetGameMessageInfo(errorType)`, lo stesso nome in ogni lingua), oppure `MAP_EXPLORATION_UPDATED` | il testo del messaggio confrontato con il formato delle stringhe globali con quei nomi |
| Area scoperta | `C_MapExplorationInfo.GetExploredAreaIDsAtPosition(mapID, posizione)` entro 2 s dal segnale | se V9 non trova un id stabile: le texture esplorate di `C_MapExplorationInfo.GetExploredMapTextures(mapID)`, con l'id del file della prima texture |
| Aree di una zona e zone di un continente | `Data/Zones.lua`: il client non dà il totale delle aree di una zona (V9) | — |
| Nodi di volo | `TAXIMAP_OPENED` e `TAXI_NODE_STATUS_CHANGED` → `C_TaxiMap.GetAllTaxiNodes(GetTaxiMapID())`, i nodi con uno `state` noto; `ERR_NEWTAXIPATH` su `UI_INFO_MESSAGE` per il nodo appena appreso | per il backfill senza visita `C_TaxiMap.GetTaxiNodesForMap(mapID)` (`isUndiscovered`), solo se V9 lo conferma |
| Posizione (segreti) | `C_Map.GetBestMapForUnit("player")` + `C_Map.GetPlayerMapPosition(mapID, "player")`; distanza in yard con `C_Map.GetMapWorldSize(mapID)` (non misurato dal probe: checklist M2) | le dimensioni della zona salvate in `Data/Zones.lua` (`w`, `h`) |
| In volo o morto | `UnitOnTaxi("player")` (🔍 V15), `UnitIsDeadOrGhost("player")` | senza `UnitOnTaxi` un segreto vale anche sorvolato su un taxi (limite dichiarato) |
| Legacy | 🔍 V7 | nessun codice finché manca la fonte (rischio R11) |

**Regole** (tutte una tantum: correre avanti e indietro su un confine non rende nulla).

| ruleId | Quando | `k` | Contesto | Anti-boost |
| --- | --- | --- | --- | --- |
| `PAT_AREA` | Dopo un segnale di scoperta, ogni area esplorata alla posizione che non è consumata e non era esplorata alla lettura precedente di quella mappa | `area:<areaID>` (riserva `ov:<fileID>`) | — | BOOSTED alla scoperta |
| `PAT_ZONE_FULL` | Tutte le aree della zona in `Data/Zones.lua` consumate da `PAT_AREA`, anche da backfill | `zone:<uiMapID>` | — | idem |
| `PAT_FLIGHT` | Un nodo noto al flight master che non era nella linea di base di quella mappa di volo | `node:<nodeID>` | — | idem |
| `PAT_SECRET` | Distanza dal segreto ≤ il suo raggio, fuori dalle istanze, non su un taxi, non morto | `sec:<id>` | `v` del segreto | idem |
| `PAT_LEGACY` | 🔍 V7 | `lg:<id>` | `lp` | idem |
| `PAT_CONTINENT` | Tutte le zone del continente in `Data/Zones.lua` con `PAT_ZONE_FULL` consumato | `cont:<uiMapID>` | — | idem |

- Un'area è premiata solo dopo un segnale di scoperta: passare in un'area già esplorata, anche mai premiata, non dà nulla. La linea di base delle aree è per mappa: l'insieme letto all'ultima lettura di quella mappa (entrata nella zona, ultimo segnale).
- Il primo flight master di ogni mappa di volo fissa la linea di base di quella mappa: i nodi già noti vanno nel backfill (§7.12.6), il nodo appena appreso (`ERR_NEWTAXIPATH` negli ultimi 5 s, nodo con lo stato "corrente") è un evento dal vivo.
- Un'area, una zona o un continente che non sono in `Data/Zones.lua` danno `PAT_AREA`, ma non contano per `PAT_ZONE_FULL` e `PAT_CONTINENT`.
- **Polling dei segreti** ([SPEC-01 §17](SPEC-01-platform-architecture.md)): un controllo largo a ogni cambio di zona o sub-zona (`ZONE_CHANGED`, `ZONE_CHANGED_INDOORS`, `ZONE_CHANGED_NEW_AREA`, `PLAYER_ENTERING_WORLD`) e ogni 10 s, solo fuori dalle istanze e solo su una mappa con segreti non consumati, trova il più vicino; entro 500 yard parte il controllo a 1 Hz (tag `pathfinder.secret`), che si ferma oltre 500 yard, in un'istanza, con lo switch spento o quando la mappa non ha più segreti. Con `Data/Secrets.lua` vuoto non c'è nessun timer.

**Come il codice legge questa sezione** (M2.5, `Trackers/Pathfinder.lua`):

- **Messaggio di scoperta** (`UI_INFO_MESSAGE`): la mappa, la posizione e `t` sono quelli del messaggio; se non c'è ancora un'area nuova, lo stesso punto si rilegge dopo 1 s e 2 s (`Pathfinder.AREA_RETRIES`). Il messaggio si riconosce **prima dal tipo** e solo se il tipo non si conosce dal testo, che in alcune lingue contiene sequenze grammaticali (`|4…;`, `|1…;…;`, `|2 `, `|3-n(…)`): il confronto le accetta risolte ([#95](https://github.com/Finland6738/azeroth-prestige/issues/95)). L'altro segnale, `MAP_EXPLORATION_UPDATED`, legge una sola volta e **vale solo se quella mappa ha già una linea di base** nella sessione: senza, un'area esplorata da tempo non si distinguerebbe da una nuova.
- **Scoperta su un confine** ([#79](https://github.com/Finland6738/azeroth-prestige/issues/79)). Il punto del messaggio può non mostrare mai l'area nuova. Perciò l'area si cerca anche sulle mappe sopra una mappa piccola (una grotta, un piano: fino alla zona, al più `Pathfinder.MAX_CLIMB` = 3) e, a ogni rilettura, nel punto dove il giocatore è **adesso**. Fuori dal punto del messaggio conta **solo l'area che il messaggio nomina** (`C_Map.GetAreaInfo` uguale al nome nel testo), e solo se non era già nota prima del messaggio: un'area non si registra mai solo perché il giocatore è andato avanti in una già esplorata. Se il messaggio non si legge, vale il solo punto del messaggio. L'evento ha il `t`, il livello e il `gmx` del gruppo **del messaggio**, anche quando l'area si trova a una rilettura: l'anti-boost giudica quel momento.
- **Linea di base delle aree**: l'unione, per mappa, di tutto ciò che si è letto nella sessione. A ogni cambio di zona o sub-zona il punto di quel momento entra nella base **5 s dopo** (`Pathfinder.BASELINE_DELAY`), così una scoperta dello stesso istante viene segnalata prima; un altro cambio entro quei 5 s sostituisce la lettura in attesa.
- **Zone e continenti** si controllano quando si registra una loro area. Un'area annullata dal boost è comunque consumata e conta per la zona; zona e continente hanno il verdetto del momento in cui si completano. Chi completa le zone in un altro modo (il backfill) usa `Pathfinder.ZoneComplete` e `ContinentComplete`.
- **Nodi di volo**: noto = stato 0 (corrente) o 1 (raggiungibile); una lettura senza nessun nodo noto non fissa la linea di base. Il messaggio `ERR_NEWTAXIPATH` vale anche se arriva dopo l'apertura della mappa, e per un solo nodo; il `t` di quell'evento è quello del messaggio. Si riconosce come quello di scoperta, prima dal tipo e poi dal testo. Su una mappa con linea di base, un nodo imparato senza aprirla si registra alla visita successiva, con il verdetto di quel momento.
- **Segreti**: mentre il controllo a 1 Hz gira, quello ogni 10 s non legge la posizione. Se il client non dice se il giocatore è in un'istanza, non si controlla; senza la dimensione della mappa (né dal client né da `Data/Zones.lua`) conta `NO_DATA` e non parte il controllo a 1 Hz. Un segreto senza `v`, coordinate o con un id non valido è ignorato.
- **Riserve non ancora nel codice** (le texture esplorate, `C_TaxiMap.GetTaxiNodesForMap`): la prima aspetta M0.9, la seconda è del backfill (M2.7). `PAT_LEGACY` non ha codice.

#### 7.12.5 Artisan

**Sorgenti** (🔍 V10, salvo dove indicato).

| Cosa | Sorgente principale | Riserva |
| --- | --- | --- |
| Rank delle professioni | `GetProfessions()` + `GetProfessionInfo(i)` (rank senza modificatori, massimo, skill line), a finestra chiusa, al `SKILL_LINES_CHANGED` e 5 s dopo il login | `C_SkillInfo.GetSkillLineInfo` |
| Primaria o secondaria | la posizione in `GetProfessions()`: le prime due sono le primarie | `sec` in `Data/Professions.lua` |
| Ricetta appresa | `NEW_RECIPE_LEARNED(recipeID)` e, con la finestra aperta (`TRADE_SKILL_SHOW`, `TRADE_SKILL_LIST_UPDATE`), `C_TradeSkillUI.GetAllRecipeIDs()` + `C_TradeSkillUI.GetRecipeInfo(id)` (`learned`), confronto con la linea di base | se l'evento non arriva, la sola scansione all'apertura (il caso previsto da §7.6) |
| Skill richiesto (`rs`) | un campo di `GetRecipeInfo` o di `C_TradeSkillUI.GetRecipeRequirements`, se V10 lo trova (il probe registra la forma della prima ricetta) | `rs` in `Data/Professions.lua`; altrimenti [Q26](SPEC-11-risks-open-questions.md) |
| Craft | `UNIT_SPELLCAST_SUCCEEDED("player", castGUID, spellID)` con `spellID` uguale a una ricetta appresa (l'id della ricetta è quello del suo spell) | — |
| Occorrenza del craft | `Hash.Short(castGUID, 8)`, l'occorrenza naturale di [SPEC-04 §10.5](SPEC-04-data-model.md) (il probe non legge il `castGUID`: checklist M2) | il tempo monotono `GetTime()` in millisecondi, che un `/reload` non azzera |
| Ricetta rara | `rare` in `Data/Professions.lua` | — |

**Regole.**

| ruleId | Quando | `k` | Contesto | Anti-boost |
| --- | --- | --- | --- | --- |
| `ART_SKILL` | Ogni punto oltre la linea di base, un evento per punto | `sk:<skillLineID>:<rank>` | `sec = 1` per una secondaria | BOOSTED all'evento |
| `ART_SKILL_MAX` | Rank uguale al massimo assoluto della professione (`MAX_SKILL` di `Data/Professions.lua`, 300 🔍 V10), non al massimo del grado di addestramento | `skm:<skillLineID>` | — | idem |
| `ART_RECIPE` | Ricetta appresa non rara | `rc:<recipeID>` | `rs` | idem |
| `ART_RECIPE_RARE` | Ricetta rara, **al posto** di `ART_RECIPE` (Q24) | `rc:<recipeID>` | `rs` | idem |
| `ART_FIRST_CRAFT` | Primo craft di una ricetta | `rc:<recipeID>` | — | idem |
| `ART_CRAFT` | Ogni craft dopo il primo, con DR e cap di 100 PP al giorno dal ruleset | `rc:<recipeID>#<occorrenza>` | `dy` (da `Ledger:Record`) | idem |

- Il rank si legge senza modificatori (bonus di razza, oggetti): un bonus temporaneo non dà punti. Disimparare e reimparare una professione non dà nulla: le chiavi `sk:` sono già consumate.
- Il primo craft dà solo `ART_FIRST_CRAFT`, i successivi `ART_CRAFT`. Raccolta, disincanto, pesca e gli altri spell di professione che non sono ricette danno solo `ART_SKILL`.
- Le ricette apprese si salvano (`trackers.artisan.recipes`: recipeID → skill line), così un craft si riconosce anche senza aprire la finestra nella sessione.
- `ART_CRAFT_FOR_OTHER` non è di M2: serve il trade (M5.3).

**Come il codice legge questa sezione** (M2.6, `Trackers/Artisan.lua`):

- **Rank**: la prima lettura è quella non vuota di `SKILL_LINES_CHANGED` o quella a 5 s dal login (`Artisan.LOGIN_DELAY`), anche se vuota. La linea di base è per professione: una professione vista per la prima volta prende solo la linea di base (poteva essere nascosta), tranne una che compare a rank 1 dopo la prima lettura, cioè appena imparata, e quel punto conta. Un rank 0 non fissa la linea di base (il client non l'ha ancora compilato) e uno sopra `Artisan.MAX_RANK` (1000) si ignora. `ART_SKILL_MAX` si registra quando il rank passa da sotto a pari o sopra `MAX_SKILL`: una professione già al massimo alla linea di base non lo dà dal vivo.
- **Primaria o secondaria**: solo la posizione in `GetProfessions()`; `lines` di `Data/Professions.lua` (la riserva) **non è ancora usata**, come `C_SkillInfo`: aspettano M0.9.
- **Quando si leggono le ricette** ([#78](https://github.com/Finland6738/azeroth-prestige/issues/78)). Il client manda `TRADE_SKILL_LIST_UPDATE` a ogni craft. Le ricette si leggono tutte solo quando la finestra si apre, quando se ne impara una, o quando cambiano il loro numero o la professione mostrata; altrimenti si chiede solo quante sono. La lettura va a fette di 50 per frame (`Artisan.SLICE_ITEMS`) e tiene ciò che ha trovato solo se arriva in fondo con la stessa finestra. Le ricette che non hanno risposto si richiedono da sole, al più `Artisan.PARTIAL_TRIES` (10) volte per apertura. Limite: se `NEW_RECIPE_LEARNED` non arrivasse (🔍 I17), una ricetta imparata a finestra aperta conterebbe alla prossima apertura, non subito.
- **Finestra della professione**: si guarda 1 s dopo l'ultimo `TRADE_SKILL_SHOW` o `TRADE_SKILL_LIST_UPDATE` (`Artisan.SCAN_DELAY`), e **solo se mostra le ricette del personaggio**: non una finestra non pronta, di un link, di un membro di gilda o di un NPC, né una la cui fonte sta cambiando (`Compat.Professions.OwnWindow`, 🔍 I17).
- **Linea di base delle ricette**: la prima lettura di ogni professione (`C_TradeSkillUI.GetBaseProfessionInfo` dice quale). Una lettura che non dice la professione non registra nulla (le ricette si salvano con skill line 0); una prima lettura con voci illeggibili non chiude la linea di base.
- **`NEW_RECIPE_LEARNED`** per una ricetta già salvata non dà nulla (professione abbandonata e ripresa), a meno che una lettura di linea di base l'abbia elencata nei 5 s prima (`Artisan.LEARN_WINDOW`: l'ordine tra lettura ed evento non è noto). Le ricette salvate non si tolgono mai.
- **Skill richiesto**: solo `rs` di `Data/Professions.lua` (`Artisan.RequiredSkill`, il punto unico di [Q26](SPEC-11-risks-open-questions.md)); nessun campo del client finché V10 non lo trova.
- **Craft**: lo stesso `castGUID` ricevuto due volte conta una volta. Un craft di una ricetta non ancora salvata (nota da prima dell'installazione, finestra mai letta) non dà nulla.
- Con il DR di §8.2 e l'arrotondamento per difetto, la stessa ricetta ripetuta nello stesso giorno dà 2, 1, 1 e poi 0 PP.

#### 7.12.6 Backfill

**Quando.** Una volta per personaggio, al primo avvio con lo switch `backfill` acceso: 15 s dopo `CORE_READY`, fuori dal combattimento e dalle istanze (si sospende in combattimento e riprende dopo). Lavora a fette, una per frame, di al più 4 ms o 50 voci (`Backfill.SLICE_MS`, `Backfill.SLICE_ITEMS`), così non tocca il budget del login di [SPEC-01 §17](SPEC-01-platform-architecture.md).

**Fonti.** Ogni fonte segna il suo completamento nel CharDB (`trackers.bf`) quando finisce: un `/reload` a metà riprende dalle fonti non finite, e le chiavi una tantum rendono impossibili i doppioni.

**Contenuto nuovo.** Tre fonti dipendono da tabelle di `Data/` che si riempiono di versione in versione: le quest leggono le catene di `Data/Quests.lua` (`ADV_STORY`, [Q28](SPEC-11-risks-open-questions.md)), l'esplorazione e i flight path le zone e i continenti di `Data/Zones.lua` ([Q34](SPEC-11-risks-open-questions.md)). Con ognuna di queste fonti finite si salva la **chiave del contenuto** che ha letto (`trackers.bf.keys`, `ContentKey()` della tabella: versione e numero di voci, per esempio `"Z1:0:0"` per le zone vuote di `v0.3.0`). A un avvio che trova una chiave diversa la fonte **gira di nuovo**: le chiavi una tantum già consumate si saltano, quindi si importa solo ciò che il contenuto nuovo aggiunge, con la riga breve `BF_LATE` e nessun secondo benvenuto; con la stessa chiave non gira. Una fonte segnata senza chiave (dati salvati prima di questa regola) conta come "chiave sconosciuta" e gira di nuovo una volta. Così un personaggio che installa `v0.3.0` riceve le aree, le zone, i continenti e le storie che una versione successiva aggiunge. Le altre fonti leggono solo il server e le linee di base dei tracker e non hanno chiave; le ricette prendono da `Data/Professions.lua` solo il valore (`rs`, rara), che per una chiave già consumata non cambia più, e le nuove ricette arrivano con l'import ritardato.

| Fonte | Lettura | Regole importate | Ipotesi |
| --- | --- | --- | --- |
| Quest completate | `C_QuestLog.GetAllCompletedQuestIDs()` | `ADV_QUEST` o `ADV_QUEST_ELITE` con `q:<questID>` (mai le ripetibili); `ADV_STORY` per le catene complete | 🔍 V6 (lista in meno di 50 ms). Livello fuori dal log: `Data/Quests.lua`, poi `C_QuestLog.RequestLoadQuestByID` + `QUEST_DATA_LOAD_RESULT` + `GetQuestDifficultyLevel` (🔍 L), altrimenti la quest resta da fare ([Q26](SPEC-11-risks-open-questions.md)). Senza titolo: esclusa solo se il client l'ha caricata 🔍 |
| Reputazioni | `Compat.Reputation.Reactions()` | `ADV_REP_STANDING` per ogni standing da 5 a quello attuale | le righe nascoste da un header chiuso arrivano quando tornano visibili (§7.12.3) |
| Professioni | `GetProfessions` / `GetProfessionInfo` | `ART_SKILL` per ogni punto da 1 al rank, `ART_SKILL_MAX` | 🔍 V10 |
| Ricette | alla prima apertura della finestra di ogni professione: a finestra chiusa non si leggono (V10) | `ART_RECIPE` o `ART_RECIPE_RARE` | import **ritardato** ([Q27](SPEC-11-risks-open-questions.md)) |
| Flight path | `C_TaxiMap.GetTaxiNodesForMap(mapID)` per le mappe dei continenti, se dà i nodi noti; altrimenti alla prima apertura di ogni mappa di volo | `PAT_FLIGHT` | 🔍 V9; import ritardato nella riserva (Q27) |
| Esplorazione | `GetExploredAreaIDsAtPosition` ai punti campione delle aree di `Data/Zones.lua` | `PAT_AREA`, poi `PAT_ZONE_FULL` e `PAT_CONTINENT` | 🔍 V9: la funzione risponde anche per una mappa diversa da quella corrente |
| HK lifetime | `GetPVPLifetimeStats()` | nessuna in M2: il contatore si salva (`trackers.bf.hk`) come base di `VAN_HK` per M5 | 🔍 V8 |
| Legacy | 🔍 V7 | `PAT_LEGACY`, `ADV_LEGACY` | nessuna fonte finché M0.9 non la trova |

**Eventi importati.** `src = "BF"`, `tl = 2`, `t` = l'ora dell'import; nessun verdetto anti-boost e `gmx = pl` (§8.6.3, [SPEC-01 §9.7.13](SPEC-01-platform-architecture.md)). Per le regole basate su `L` (`ADV_QUEST`, `ADV_QUEST_ELITE`) il livello del giocatore di allora non si conosce: proposta ([Q27](SPEC-11-risks-open-questions.md)) `c.pl = c.l`, cioè **senza** il divisore di §8.7, perché §7.9 vuole il 100% dei PP.

- **Per categoria.** Una fonte gira solo se lo switch della sua categoria è acceso. Una fonte di una categoria spenta resta da fare e gira quando lo switch si accende: l'ordine in cui M2.8 accende gli switch non conta.
- **Benvenuto.** Alla fine dell'import del primo avvio c'è **un solo** messaggio combinato: in M2 in chat, al più due righe (`BF_WELCOME`, con gli eventi importati e il rank Global di partenza, e come si apre la finestra), in M3 la celebrazione "Benvenuto in Azeroth Prestige". Le `PROMOTION` nate da eventi `BF` portano `src = "BF"` (quinto argomento), così le celebrazioni di M3 le saltano. Gli import ritardati (ricette, flight path) danno una riga breve (`BF_LATE`) e nessuna celebrazione.
- **Esclusi** (§7.9): boss kill, `PAT_SECRET`, craft, quest ripetibili, eventi sociali e commerciali.
- **Un secondo avvio non importa nulla**: le fonti sono segnate e le chiavi consumate; solo una fonte il cui contenuto di `Data/` è cambiato (sopra), o rimasta da fare (sotto), gira di nuovo, per ciò che manca.
- **Dimensione.** Un personaggio molto avanzato (circa 2 000 quest, 5 professioni a 300, 400 aree, 60 nodi) dà circa 4 000 eventi, tutti negli ultimi 8 giorni che non si compattano ([SPEC-04 §10.3](SPEC-04-data-model.md) lo permette anche oltre 5 000). M2.7 misura tempo e dimensione salvata nel suo test: 3 987 eventi in circa 200 fette, una ventina di secondi di gioco a 10 frame al secondo, circa 780 KB di dati salvati del personaggio.

**Come il codice legge questa sezione** (M2.7, `Trackers/Backfill.lua`):

- **Eventi.** Ogni voce passa dal `Record` del tracker della sua categoria (`Trackers.Get("adventurer")`, `"artisan"`, `"pathfinder"`), che controlla lo switch, la regola e la chiave una tantum; il backfill controlla prima tutte e due le chiavi delle coppie (`ADV_QUEST` / `ADV_QUEST_ELITE`, `ART_RECIPE` / `ART_RECIPE_RARE`). Le fette sono una coroutine ripresa da `ns.Timers:After(0, …)`, che cede il frame dopo `SLICE_ITEMS` voci lette o `SLICE_MS` ms (`Compat.Time.Precise`); in combattimento (`Restrictions.InCombat`) o in un'istanza (`Compat.Instance.Info`) riprova dopo `Backfill.RETRY` (5 s). Il conteggio di `trackers.bf` (`events`, `points`) sale a ogni evento, così un `/reload` a metà non lo perde.
- **Quest.** I tratti vengono da `Compat.Quests.Traits` con i flag di `Data/Quests.lua` sopra; le ripetibili si saltano. Una daily completata di cui il client non dice la frequenza fuori dal log (🔍 I7) si importerebbe una volta come `q:<id>`: le sue consegne dal vivo usano `qr:` e non ne sono toccate. `ADV_STORY` per ogni catena di `Data/Quests.lua` con tutte le quest nella lista dei completati.
- **Quest senza livello** ([#72](https://github.com/Finland6738/azeroth-prestige/issues/72), Q26). Una quest si importa **solo con il suo livello**: senza, non si registra nulla e la sua chiave resta libera. Dopo la lettura della lista il backfill chiede al client i dati di quelle che non lo hanno, al più `Backfill.QUEST_REQUESTS` (5) per frame, **una volta per sessione** ciascuna, e legge il livello quando `QUEST_DATA_LOAD_RESULT` dice che c'è. L'import aspetta finché le risposte arrivano: si ferma dopo `QUEST_WAIT` (5 s) senza una risposta, o dopo `QUEST_WAIT_MAX` (30 s) in tutto. Una risposta che arriva più tardi nella stessa sessione si importa da sola, come import ritardato (`QUEST_LATE`, 2 s dopo). Finché resta una quest senza livello la fonte resta da fare: il login seguente rilegge la lista e riprova solo ciò che manca. Il benvenuto non aspetta. `/azp debug` dice quante sono.
- **Quest senza titolo** ([#124](https://github.com/Finland6738/azeroth-prestige/issues/124)). La lista può contenere quest di servizio, che il gioco usa come segnali e il giocatore non vede mai (🔍: non si sa se su WoW Forever ce ne sono). Il client non dà loro un titolo, ma non lo dà nemmeno a una quest vera che non ha ancora caricato. Quindi una quest senza titolo non si importa subito: si chiede al client come quelle senza livello, e si **esclude solo quando `QUEST_DATA_LOAD_RESULT` dice che i dati ci sono** (`success` vero) e il titolo manca ancora. Senza risposta, con un errore o con una risposta negativa resta da fare, e si riprova a un login seguente: un client lento non fa perdere una quest vera. Una quest di `Data/Quests.lua` è conosciuta e non ha bisogno del titolo; se il client non sa dire i titoli (funzione assente o in errore) si importa come prima. Una quest esclusa non consuma la sua chiave. I punti già dati non si tolgono. `/azp debug` elenca gli id esclusi nella sessione, al più 20.
- **Reputazioni, rank, nodi, ricette.** Ciò che il client dice ora più la linea di base che il tracker ha salvato (`rep`, `skill`, `taxi`, `recipes`): vale il più alto. Primaria o secondaria per la posizione in `GetProfessions`, come in Artisan.
- **Import ritardati.** Dopo che la fonte è finita, `TAXIMAP_OPENED` e `SKILL_LINES_CHANGED` mettono in coda, `Backfill.LATE_DELAY` (7 s) dopo l'ultimo, un nuovo giro della fonte. Per le ricette e le reputazioni gli eventi sono troppo frequenti, e lo chiede il tracker (`Backfill:Late`): Artisan dopo una lettura delle ricette ([#78](https://github.com/Finland6738/azeroth-prestige/issues/78)), Adventurer **solo per una fazione mai vista** ([#96](https://github.com/Finland6738/azeroth-prestige/issues/96)). Da quel momento la fonte torna da fare finché il giro non è finito, così un `/reload` nel mezzo la riprende al login. Il giro importa ciò che il tracker ha aggiunto alla sua linea di base (la prima finestra di una professione, la prima mappa di volo, una fazione o una professione che il client elenca tardi, [#74](https://github.com/Finland6738/azeroth-prestige/issues/74)), con `BF_LATE` se c'è qualcosa. Un punto di skill guadagnato dal vivo ha già consumato la sua chiave: il giro importa solo quelli di prima. Una fonte rimasta da fare dopo il benvenuto gira anche così, ed è finita quando non le manca più nulla. I 7 s sono più di `Artisan.LEARN_WINDOW`, così una ricetta appena appresa resta un evento dal vivo.
- **Benvenuto.** `BACKFILL_DONE` e `BF_WELCOME` alla fine del primo giro; con 0 eventi in tutto (un personaggio nuovo) al posto di `BF_WELCOME` c'è `BF_WELCOME_NEW`, che non parla di zero attività. Una seconda riga dice come si apre la finestra ([#131](https://github.com/Finland6738/azeroth-prestige/issues/131)): `BF_OPEN_MINIMAP`, con `/prestige` e il pulsante della minimappa, o `BF_OPEN`, con il solo `/prestige`, se il giocatore ha nascosto il pulsante (`account.settings.minimap`); nessuna se non c'è una finestra da aprire (`Pages.Can("window")`: switch `ui` spento). Il messaggio porta i totali di tutto l'import (`bf.events`, `bf.points`): un `/reload` a metà non ne toglie nulla ([#94](https://github.com/Finland6738/azeroth-prestige/issues/94)); un giro successivo che importa qualcosa (una categoria accesa più tardi, una fonte che il client non aveva dato) dà `BF_LATE`. Una fonte il cui client non risponde (`AllCompleted` o `LifetimeHK` nil, una professione ancora a rank 0, una quest senza livello) resta da fare e si riprova al login seguente.
- **Ledger.** Gli eventi del backfill hanno tutti lo stesso `t` e si ordinano per id: un evento una tantum fuori da ogni finestra aggiunto prima di altri non fa più girare `Recompute` ([SPEC-01 §9.7.13](SPEC-01-platform-architecture.md)), e le `PROMOTION` nate da un evento `BF` hanno `src = "BF"`.

#### 7.12.7 Livelli dei contenuti (rischio R13)

Proposta valida fino a M0.9 (🔍 L):

- **Boss e istanze: la tabella.** `Data/Encounters.lua` dà `l` per ogni encounter e per ogni istanza; su WoW Forever le voci vengono dai boss osservati in gioco, con il livello di [Q33](SPEC-11-risks-open-questions.md) (§7.12.8). Il client legge male il livello di un boss (`UnitLevel` dà `-1` per un boss 10 o più livelli sopra il giocatore, e in un encounter può essere secret), e una tabella rende `c.l` verificabile: ogni peer ha la stessa tabella e trova lo stesso valore (plausibilità, [SPEC-05 §11.5](SPEC-05-ledger-trust.md)). Riserva per un encounter che la tabella non ha: `UnitLevel("boss1")`…`("boss5")` letto durante l'encounter, se è un numero valido; altrimenti il livello massimo dell'istanza da `GetLFGDungeonInfo` o `C_LFGInfo.GetDungeonInfo`; altrimenti nessun evento (`NO_LEVEL`).
- **Quest: il client.** Le quest sono migliaia e una tabella non può essere completa: vale `C_QuestLog.GetQuestDifficultyLevel(questID)`, letto mentre la quest è nel log e salvato con i suoi tratti; `l` di `Data/Quests.lua`, dove c'è, vince. Per le quest fuori dal log (backfill): la tabella, poi la richiesta dei dati della quest; senza livello la quest aspetta un avvio successivo ([Q26](SPEC-11-risks-open-questions.md)).
- **Zone: nessun livello.** Nessuna regola Pathfinder dipende da `L`, quindi `Data/Zones.lua` non ha livelli e `C_Map.GetMapLevels` non serve.
- **Mai da database di terzi** (rischio R13): i valori vengono dal client stesso, letti con le sue API o osservati in gioco, con il generatore di §7.12.8.

#### 7.12.8 Tabelle dei contenuti

Regole comuni:

- Sono file di dati puri in `Data/`, caricati dopo `Ruleset_v1.lua` ([SPEC-01 §9.12](SPEC-01-platform-architecture.md)): niente API di gioco, chiavi = gli id numerici del gioco. Ogni file registra `ns.<Nome>` con un campo `version` (intero, sale quando cambia il contenuto) e qualche funzione pura di lettura.
- Ogni voce ha `src`: `"api"` (letta dal client con l'esportazione di sviluppo) oppure `"obs"` (osservata in gioco e scritta a mano). Il nome inglese del contenuto può stare in un commento, solo per chi cura la tabella.
- Una tabella **non è il ruleset**: cambiarla non cambia gli eventi già registrati, perché il contesto salva `l`, `v`, `rs`. Un valore corretto vale solo dagli eventi successivi.
- `Tests/test_content.lua` (M2.2) controlla tipi e intervalli (`l` 1–63, `g` 5/10/20/40, `v` negli intervalli del catalogo, coordinate in [0, 1], raggi 5–50 yard, `rs` 1–300), i riferimenti (`last` e ogni boss di `bosses` appartengono alla loro istanza, nessun boss in due istanze, ogni area in una sola zona) e l'unicità degli id dei segreti e delle catene.
- **Da dove vengono** (proposta, [Q29](SPEC-11-risks-open-questions.md)): un comando di sviluppo (`/azp export content`, solo nelle build di sviluppo come `/azp sim`, Q22) legge dal client istanze ed encounter (`EJ_GetInstanceByIndex`, `EJ_GetEncounterInfoByIndex`), livelli LFG, l'albero delle mappe, i punti delle aree esplorate e i nodi di volo, e scrive un testo che il proprietario incolla; `tools/gen_content.py` lo trasforma nelle tabelle Lua. Finché manca, M2.2 consegna il formato, le voci che il client ha già dato nell'export del probe (M0.9) e le fixture dei test.
- **Formato dell'export e generatore (M2.10)**: `/azp export content [encounters|zones|recipes]` scrive un blocco di testo versionato (`AZP-CONTENT 1` … `END <righe> <hash>`, con `Hash.Fast` delle righe interne) nel riquadro di copia di `/azp debug`: righe `I` (istanze del diario con `instanceID`), `E` (encounter nell'ordine del diario), `L` (dungeon LFG con livelli, taglia e istanza), `Z` (zone con continente e dimensioni), `A` (un punto dentro ogni area **esplorata** dal personaggio, da una scansione a griglia 40 × 40 della zona; la griglia intera si legge solo sulle zone dove il personaggio ha esplorato qualcosa, cioè con una texture esplorata della mappa del mondo, oppure con un'area trovata in 100 punti della griglia letti per primi; le altre zone hanno la riga `Z` e nessuna `A`), `T` (nodi di volo noti per continente, informativi: nessuna tabella li usa), `P` e `R` (professioni e ricette della finestra aperta del giocatore), `N` (quanto ha dato ogni fonte; `N skipped` = valori secret o illeggibili lasciati fuori). Il formato è descritto in testa a `Commands/Export.lua`; il codice sta tutto nel blocco di debug, quindi un pacchetto di rilascio non lo contiene (`tools/check_package.py`). `tools/gen_content.py` legge uno o più blocchi incollati (anche dentro il testo di un issue) e riscrive solo il blocco `@content-begin` … `@content-end` in fondo a ogni file di `Data/`: istanza con `l` = il livello massimo LFG più alto (al massimo 63), `g` = la taglia LFG (5 per un dungeon che non la dice), `bosses` = gli encounter del diario, `last` = l'ultimo, `optional` vuoto; zona con `c`, `w`, `h` e le sue aree (un'area vista in più zone va a quella con più punti); ricette aggiunte a quelle già presenti, senza `rs` né `rare` (il client non li dà, 🔍 I18). Un'istanza senza livello, un raid senza taglia o una zona senza continente, dimensioni o aree restano fuori e il generatore li elenca: li completa una voce a mano. Le voci con `src = "obs"` già nel file si tengono così come sono; `version` sale quando il contenuto cambia; il risultato deve passare le regole di `Tests/test_content.lua`; un blocco malformato, tagliato, modificato a mano o di un formato più nuovo si rifiuta e non si scrive nulla. `/azp where` dà mappa, posizione, aree esplorate e una riga pronta per `Data/Secrets.lua` (Q28). **Dopo la prima prova in gioco** (2026-11-29) l'export lavora fino a 8 ms per frame. In chat dice quando comincia ogni parte e, ogni 10 secondi, quante zone ha controllato e quante hanno aree esplorate; alla fine dà il conto di zone e aree. Se le zone con aree esplorate sono meno di 20, chiede di rifare `zones` con il personaggio che ha esplorato di più; dopo `recipes` chiede di ripetere l'export per ogni professione di ogni personaggio. `/azp export cancel` lo ferma. La parte `encounters` è uguale per tutti i personaggi; `zones` e `recipes` danno solo ciò che il personaggio ha esplorato o imparato. I blocchi vanno tutti nello stesso issue e il generatore li unisce. L'hash di `END` si scrive con `tostring`, perché il `%d` del client si ferma a 2^31.
- **Stato dopo M2.2**: il probe non è ancora stato eseguito, quindi le cinque tabelle sono **vuote** (solo formato, `version = 1`, funzioni di lettura e note di curatela nell'intestazione di ogni file); i dati d'esempio inventati stanno solo in `Tests/fixtures/content_sample.lua`, mai nell'addon, perché un id inventato potrebbe coincidere con uno vero e dare punti. Ogni tabella ha `Set(data)` per sostituire il contenuto (l'uscita del generatore, o una fixture nei test). Il comando `/azp export content` e `tools/gen_content.py` sono arrivati con lo step M2.10 (sopra); le API che leggono restano 🔍 finché il probe o l'export del proprietario non dicono quali rispondono, e le tabelle restano vuote fino alla pull request di dati che segue l'export (Q29).
- **Primi dati** (2026-11-29, export dell'issue #42, client 1.60.1 build 71139): `Data/Professions.lua` ha le 5 skill line e le 593 ricette della finestra di Conciatura, senza `rs` né `rare`. `Data/Zones.lua` **resta vuota** anche se l'export ha un blocco `zones`: solo 18 zone su 50 hanno aree esplorate, molte in parte (Tanaris ne ha 1), alcune aree (per esempio in Elwynn Forest e Moonglade) risultano esplorate anche su un personaggio nuovo, e i continenti non vuoti avviano l'import dei nodi di volo, la cui fonte è dubbia. Darebbe `PAT_ZONE_FULL`, `PAT_CONTINENT` e `PAT_FLIGHT` non guadagnati, che non si tolgono più. Encounter, quest e segreti restano vuoti, come le ricette delle professioni non esportate.
- **Boss osservati e zone complete (M2.13).** Su WoW Forever il diario degli incontri è vuoto (`EJ_GetNumTiers()` = 0) e i dungeon LFG non danno l'id dell'istanza, quindi la parte `encounters` non trova nessun boss. Una build di sviluppo **registra** allora ogni encounter che il giocatore finisce in un dungeon o in un raid: all'`ENCOUNTER_END` id, nome, kill o wipe e il livello più alto delle unità boss letto dall'`ENCOUNTER_START` alla fine; da `GetInstanceInfo` id, nome, tipo, taglia (`maxPlayers`) e, se c'è l'id LFG, i livelli del dungeon LFG; per ogni istanza la run più lunga, con la regola di run di Q30. I dati stanno nel salvataggio dell'account (`AzerothPrestigeDB.dev.observed`, [SPEC-04 §10.2](SPEC-04-data-model.md)), uguali per tutti i personaggi; un valore secret o illeggibile si salta e si conta; una riga in chat conferma ogni boss registrato. Il **formato 2** dell'export aggiunge la parte `observed` (`/azp export content observed`: righe `V` istanza, `O` boss, `S` ordine delle kill della run più lunga) e la riga `C` del personaggio (un id casuale salvato nei suoi dati, mai il nome, e il livello); il generatore legge ancora i blocchi di formato 1. `tools/gen_content.py` mette in `Data/Encounters.lua`, con `src = "obs"`, ogni istanza osservata che la tabella non ha, con il livello e la forma di [Q33](SPEC-11-risks-open-questions.md); di un'istanza già presente aggiunge solo i boss nuovi a `encounters`, e li elenca. Per le **zone** il generatore unisce più export e tiene solo le zone che prova complete con la regola di [Q34](SPEC-11-risks-open-questions.md) (due personaggi con tutte le aree, un personaggio nuovo come confronto, nessuna zona provata solo da aree esplorate per default); ogni zona lasciata fuori è nel report con il motivo, e il report controlla i nodi di volo (mappe che non sono continenti della tabella, nodi "noti" a un personaggio nuovo). L'export dell'issue #42 non dà nessuna zona: il suo blocco è di formato 1, senza personaggio. Le tabelle restano quelle di main finché il proprietario non fa l'export nuovo.

Forme (gli id e i valori sono d'esempio, inventati):

```lua
-- Data/Encounters.lua: istanze e boss (Delver, §7.12.2)
ns.Encounters = {
  version = 1,
  instances = {                         -- per instanceID (GetInstanceInfo)
    [9001] = { l = 55, g = 5, raid = false, last = 90015,
               bosses = { 90011, 90012, 90013, 90014, 90015 },   -- servono al full clear
               optional = { 90016 },    -- boss rari o di evento: non servono al full clear
               src = "api" },
  },
  encounters = {                        -- per encounterID (ENCOUNTER_END)
    [90011] = { i = 9001, l = 54, src = "obs" },
  },
}
-- Data/Quests.lua: solo le eccezioni al client e le storyline (Adventurer, §7.12.3)
ns.Quests = {
  version = 1,
  quests = {
    [90812] = { l = 30, e = true, src = "obs" },   -- e: elite o di gruppo
    [90813] = { rp = true, src = "obs" },          -- rp: ripetibile, se il client non lo dice
  },
  chains = {                                       -- ADV_STORY (Q28): completa quando tutte sono completate
    c01 = { v = 1000, q = { 90810, 90811, 90812 }, src = "obs" },
  },
}
-- Data/Zones.lua: aree delle zone, zone dei continenti (Pathfinder, §7.12.4)
ns.Zones = {
  version = 1,
  zones = {                             -- per uiMapID della zona
    [9411] = { c = 9414, w = 3200, h = 2133, src = "api",          -- c: uiMapID del continente; w, h: yard
               areas = { { a = 90362, x = 0.52, y = 0.44 },        -- a: areaID; x, y: un punto dentro l'area
                         { a = 90363, x = 0.31, y = 0.70 } } },
  },
}                                       -- i continenti si ricavano da `c` al caricamento
-- Data/Secrets.lua: i segreti curati (PAT_SECRET, Q28)
ns.Secrets = {
  version = 1,
  list = {
    { id = "s01", m = 9411, x = 0.4512, y = 0.3301, r = 15, v = 250, src = "obs" },   -- r: raggio in yard
  },
}
-- Data/Professions.lua: professioni e ricette (Artisan, §7.12.5)
ns.Professions = {
  version = 1,
  MAX_SKILL = 300,                      -- 🔍 V10
  lines = { [9171] = { sec = false }, [9185] = { sec = true } },   -- riserva della posizione in GetProfessions
  recipes = { [92329] = { rs = 1 }, [97187] = { rs = 275, rare = true, src = "obs" } },
}
```

| Tabella | Campi | Regola |
| --- | --- | --- |
| `Encounters.instances` | `l`, `g`, `raid`, `last`, `bosses`, `optional`, `src` | `l` dell'istanza = quello di clear e full clear (di solito il livello del boss finale); `g` = taglia nominale (`c.g`); `raid` dà `c.r = 1` |
| `Encounters.encounters` | `i`, `l`, `src` | Ogni encounter in una sola istanza |
| `Quests.quests` | `l`, `e`, `rp`, `src` | Solo eccezioni: il client dà il resto |
| `Quests.chains` | `v` (500–2 000), `q`, `src` | Chiave = id della catena (lettere, cifre, `_`, al massimo 16 caratteri), mai riusata |
| `Zones.zones` | `c`, `w`, `h`, `areas` (`a`, `x`, `y`), `src` | `PAT_ZONE_FULL` = tutte le `areas`; `PAT_CONTINENT` = tutte le zone con quel `c` |
| `Secrets.list` | `id`, `m`, `x`, `y`, `r` (5–50 yard), `v` (100–500), `src` | `id` unico e mai riusato: è il soggetto di `PAT_SECRET` |
| `Professions` | `MAX_SKILL`, `lines` (`sec`), `recipes` (`rs` 1–300, `rare`, `src`) | Una ricetta senza `rs`: Q26 |

`Data/Professions.lua` si aggiunge alle quattro tabelle elencate da M2.2: serve ad Artisan per le ricette rare (§7.6), lo skill richiesto e il massimo assoluto.

#### 7.12.9 Switch

| Switch | Cosa accende | Spento |
| --- | --- | --- |
| `delver` | `Trackers/Delver.lua`: encounter, run, kill non viste | nessun evento di gioco registrato, nessuno stato `trackers.delver` scritto |
| `adventurer` | `Trackers/Adventurer.lua`: turn-in, tratti delle quest, standing, storyline | idem; i flag di boost di quest e fazioni restano di `Domain/Boost/` (M1.9), che non dipende dagli switch |
| `pathfinder` | `Trackers/Pathfinder.lua`: aree, zone, continenti, nodi, segreti | idem, e nessun timer di polling |
| `artisan` | `Trackers/Artisan.lua`: skill, ricette, craft | idem |
| `backfill` | `Trackers/Backfill.lua`: l'import di §7.12.6, fonte per fonte, per le categorie accese | nessun import e nessun benvenuto; i tracker accesi fissano comunque le loro linee di base, e quando `backfill` si accende importa anche ciò che vi era già |

Lo step M2.8 li ha accesi insieme; le sorgenti restano 🔍 fino a M0.9. Il Legacy non ha uno switch suo: finché M0.9 non trova una fonte (V7) non c'è codice, e la categoria non registra nulla per esso (rischio R11).

#### 7.12.10 Ipotesi da confermare con il probe (M0.9)

| # | Ipotesi | Controllo | Se è smentita |
| --- | --- | --- | --- |
| I1 | `ENCOUNTER_START` ed `ENCOUNTER_END` arrivano una volta per pull in dungeon e raid, con `encounterID`, `difficultyID` e `success` leggibili | V1 | `BOSS_KILL` più il lockout; wipe invisibili e `DEL_WIPE_LEARN` senza fonte; un nuovo ADR (R1) |
| I2 | `UnitIsAFK("player")` è leggibile all'`ENCOUNTER_END` | V1 | il requisito AFK non si applica |
| I3 | `GetInstanceInfo()` dà `instanceID` e `difficultyID` non secret in istanza | V1 | Delver non registra (R1) |
| I4 | L'`encounterID` di `ENCOUNTER_END` è quello di `BOSS_KILL` e resta uguale tra le run; un encounter sopravvive a un caricamento e una kill non vista si ritrova con `C_RaidLocks` | V1 | chiavi `enc:` da rivedere; kill non viste perse |
| I5 | Il livello dei boss si prende dalla tabella; le riserve (`UnitLevel` dei boss, livelli LFG) danno numeri validi | L | solo la tabella; `NO_LEVEL` per gli encounter che non ha |
| I6 | `QUEST_TURNED_IN` arriva una volta per turn-in con `questID` leggibile, e la quest risulta completata subito dopo | V6 | `QUEST_REMOVED` + `IsQuestFlaggedCompleted` |
| I7 | `GetQuestTagInfo` dice elite e gruppo; `IsRepeatableQuest` o la `frequency` dicono le ripetibili | V6 | `e` e `rp` in `Data/Quests.lua` |
| I8 | `GetQuestDifficultyLevel` è stabile per le quest nel log e, dopo `RequestLoadQuestByID` e `QUEST_DATA_LOAD_RESULT`, anche per quelle completate | L | `Data/Quests.lua`, poi Q26 (la quest importata aspetta) |
| I9 | `GetAllCompletedQuestIDs()` risponde in meno di 50 ms | V6 | backfill delle quest a fette più piccole, o senza quest |
| I10 | Le righe di `C_Reputation` si leggono con `factionID` e `reaction` (5–8) | checklist M1 | `ADV_REP_STANDING` senza fonte |
| I11 | Esiste una fonte leggibile del Legacy | V7 | `PAT_LEGACY` e `ADV_LEGACY` senza codice (R11) |
| I12 | Una scoperta dà un segnale e un `areaID` stabile; `GetExploredAreaIDsAtPosition` risponde anche per mappe non correnti | V9 | texture esplorate; backfill dell'esplorazione solo dove il giocatore passa |
| I13 | `GetAllTaxiNodes` elenca i nodi al flight master; `GetTaxiNodesForMap` dà i nodi noti ovunque | V9 | backfill dei nodi alla prima visita di ogni mappa di volo |
| I14 | La posizione si legge fuori dalle istanze a costo trascurabile; `C_Map.GetMapWorldSize` dà le dimensioni | V9, checklist M2 | `w`, `h` di `Data/Zones.lua`; polling più lento |
| I15 | `UnitOnTaxi("player")` è affidabile | V15 | segreti premiati anche in volo |
| I16 | Rank e massimo delle professioni si leggono a finestra chiusa; `SKILL_LINES_CHANGED` arriva a ogni skill-up | V10 | `C_SkillInfo`; senza fonte Artisan resta spento |
| I17 | `NEW_RECIPE_LEARNED` arriva; le ricette apprese si elencano almeno a finestra aperta | V10 | sola scansione all'apertura |
| I18 | Un'API dà lo skill richiesto di una ricetta | V10 (forma della ricetta) | `rs` di `Data/Professions.lua`, poi Q26 |
| I19 | Un craft si riconosce dallo `spellID` di `UNIT_SPELLCAST_SUCCEEDED`, e il `castGUID` è leggibile | V10, checklist M2 | occorrenza dal tempo monotono |
| I20 | Il massimo assoluto delle professioni è 300 | V10 | `MAX_SKILL` di `Data/Professions.lua` |
| I21 | I livelli dei membri del gruppo si leggono anche in istanza (`c.gmx`, trigger G) | V19 | il trigger G non si attiva in istanza ([Q25](SPEC-11-risks-open-questions.md)) |
| I22 | `GetPVPLifetimeStats()` dà il contatore HK lifetime | V8 | nessuna base di `VAN_HK` dal backfill (M5) |
