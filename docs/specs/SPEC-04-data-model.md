# SPEC-04: Modello dati e SavedVariables

> Parte della [specifica di Azeroth Prestige](README.md). Nata dal documento unico v0.4 del 2026-11-26, diviso in file nel bootstrap: la numerazione delle sezioni (§) è quella del documento originale, così i rimandi restano validi in tutti i file. Legenda: ✅ confermato dal proprietario · 🟡 proposta valida fino a diversa decisione ([SPEC-11](SPEC-11-risks-open-questions.md)) · 🔍 da verificare in M0.

## 10. Modello dati e SavedVariables

Lo **schema 1** è quello che `Core/Config/` scrive da M1.5 ([SPEC-01 §9.7.8](SPEC-01-platform-architecture.md)); lo **schema 2** (M2.11) ha gli stessi campi, con `peak` sulla ladder di 104 step ([SPEC-02 §6.3](SPEC-02-progression-scoring.md)). Contiene solo i campi che M1 usa. I campi delle milestone successive hanno già un nome riservato: arrivano con il loro default, senza migrazione (§10.6), e la loro forma esatta la fissa lo step di specifica della milestone. Le variabili sono tabelle Lua semplici, senza AceDB ([ADR 0006](../adr/0006-embedded-ace3-savedvariables-and-schema-versions.md), aggiornamento M1.1).

### 10.1 `AzerothPrestigeCharDB` (per personaggio)

```lua
AzerothPrestigeCharDB = {
  schema = 2,
  charKey = "Thrall-Forever",               -- Config:MyCharKey() alla registrazione ("Nome-RealmNormalizzato", §6.1;
                                            -- su WoW Forever "Nome-Cognome-Forever", Q32)
  id = "3f9a0c51d27be846",                  -- l'id del personaggio, fatto una volta sola (§10.2.1, D-66)
  guid = "Player-0000-00000000",            -- nil finché il client non lo dà
  played = 183600,                          -- secondi giocati, come li conta il gioco (§10.2.1)
  createdAt = 1764115200,                   -- primo login con l'addon (ora del server, UTC); mai cambiato
  rv = 1,                                   -- ruleset dell'ultimo evento aggiunto
  points = { VAN = 0, DEL = 0, PAT = 0, ADV = 0, DIP = 0, ART = 0, MER = 0, STE = 0 },  -- interi ≥ 0, cache del ricalcolo
  peak   = { VAN = 1, DEL = 1, PAT = 1, ADV = 1, DIP = 1, ART = 1, MER = 1, STE = 1, GP = 1 },  -- step 1..104, mai decrescente
  ledger = {                                -- eventi (§10.4), ordinati per (t, id); i più vecchi vanno in compact (§10.3)
    { id = "9f3a0c1d2b4e5f60", t = 1764200000, r = "DEL_BOSS", k = "enc:1234",
      c = { l = 55, d = 1, g = 5, pl = 52, gmx = 54 }, pp = 55, rv = 1, tl = 1 },
    { id = "a1c07e9b33d21f08", t = 1764203600, r = "ADV_QUEST", k = "q:812",
      c = { l = 30, pl = 28, gmx = 45 }, pp = 0, why = "BOOST:G", rv = 1, tl = 1 },   -- annullato per boost
  },
  compact = {                               -- aggregati degli eventi compattati, per "ruleId:soggetto"
    ["DEL_BOSS:enc:1234"] = { n = 14, pp = 520, pv = 520, t1 = 1761000000, t2 = 1763500000 },
  },
  oneTime = { ["PAT_FLIGHT:node:23"] = 1764190000 },   -- chiavi una tantum consumate → momento del consumo
  boost = {                                 -- stato anti-boost che deve sopravvivere a /reload (§8.6)
    spans  = { { a = 1764199000, b = 1764199240, g = "A1" } },   -- intervalli BOOSTED (a ≤ t < b; b nil se aperto)
    quests = { [812] = { t = 1764199100, g = "A1" } },   -- questID con un obiettivo avanzato mentre eri BOOSTED
    reps   = { [69] = { t = 1764199200, g = "G" } },     -- factionID con reputazione guadagnata mentre eri BOOSTED
  },
  bad = { },                                -- voci del ledger danneggiate, messe da parte (max 100), mai contate né cancellate
  settings = { },                           -- impostazioni del personaggio (M3, M4)
}
```

| Campo | Tipo | Regola |
| --- | --- | --- |
| `schema` | intero | `Config.SCHEMA` (§10.6) |
| `charKey` | stringa | Al caricamento sono ammesse solo le due forme di `Config.CharKey`, fino a 64 byte: `Nome-Realm` (due parti) e `Nome-Cognome-Forever` (tre parti, l'ultima è `Forever`), nessuna vuota; ogni altro valore torna a nil, con un problema in `Config.issues`. Si scrive quando il client ha detto chi è il giocatore, su WoW Forever da `PLAYER_ENTERING_WORLD`; fino ad allora serve il valore salvato, e uno più povero non lo sostituisce mai ([SPEC-02 §6.1](SPEC-02-progression-scoring.md), [ADR 0021](../adr/0021-the-character-key-keeps-its-form-and-waits-for-the-client.md)). Se cambia (rename 🔍, o una risposta arrivata tardi), il nuovo valore sostituisce il vecchio e `myChars` tiene entrambi (§10.2). Se il client non dà il realm (WoW Forever), la chiave è `Nome-Cognome-Forever` ([SPEC-02 §6.1](SPEC-02-progression-scoring.md), Q32). Se il client non dà nemmeno il nome, `Config:MyCharKey()` usa quello salvato qui; senza nessuno dei due `RegisterCharacter` non registra nulla (`"NO_CHARKEY"`, un problema in `Config.issues`) |
| `guid` | stringa o nil | Aggiornato a ogni login in cui è leggibile. Prima di scriverlo si confronta con quello salvato: se sono diversi, §10.2.1 dice di chi sono i dati |
| `id` | 16 cifre esadecimali, assente fino alla prima registrazione | L'id del personaggio (§10.2.1, D-66). Opzionale: nessun nuovo schema. Uno rovinato si rifà |
| `played` | intero ≥ 0, assente fino alla prima risposta del gioco | Secondi giocati. Opzionale: nessun nuovo schema. Si scrive solo se il GUID si legge ed è quello salvato |
| `createdAt` | intero | Scritto una volta sola; serve ai controlli di plausibilità (§11.5) |
| `rv` | intero | `Ruleset.Current()` al momento dell'ultimo evento |
| `points` | 8 interi | Ricalcolati dal ledger e da `compact` a ogni login (`Ledger:Start`, §10.8): un ricalcolo non li abbassa mai. Un numero con decimali o negativo si arrotonda per difetto e si porta a ≥ 0; un valore non numerico torna a 0 |
| `peak` | 9 step | Lo step più alto mai raggiunto per categoria e per il Global (§6.5). Lo stato apex è a parte (M6). Un numero fuori da 1..104 si riporta nell'intervallo, un valore non numerico torna a 1 |
| `ledger` | lista di eventi | §10.4. `Ledger` la tiene ordinata per `(t, id)`; un `id` ripetuto o un secondo evento della stessa chiave una tantum (dati modificati a mano) va in `bad` con `"DUP"` o `"ONCE"` al ricalcolo. Un evento più di un giorno nel futuro (un orologio sbagliato, un file modificato) resta com'è, con il suo `t` e i suoi punti, e lo dice un problema in `Config.issues`: il `t` fa parte dell'`id` e a volte di `k`, quindi non si corregge ([#99](https://github.com/Finland6738/azeroth-prestige/issues/99)) |
| `compact` | mappa | `n` eventi, `pp` totali, `pv` = PP con `tl ≥ 2` (per il `vr`, §11.4), `t1`/`t2` = primo e ultimo evento. I turn-in di una quest ripetibile stanno tutti nell'aggregato della quest, `ADV_QUEST:qr:812` ([#97](https://github.com/Finland6738/azeroth-prestige/issues/97)); quelli salvati prima, uno per turn-in, restano come sono. Un aggregato con chiave non stringa o campi non numerici va in `bad` (`"BAD_AGGREGATE"`) |
| `oneTime` | mappa | Chiave `ruleId:soggetto` (§10.5) → `t`. Una chiave consumata non si libera mai (anche se annullata per boost, Q13). Un turn-in di una quest ripetibile (soggetto `qr:<questID>@<t>`) non scrive una chiave ([#97](https://github.com/Finland6738/azeroth-prestige/issues/97), §10.5); quelle già salvate restano. Un `t` non valido diventa `0` e la chiave resta consumata; una chiave non stringa va in `bad` |
| `boost` | tabella | `spans` chiusi da più di 24 h si tolgono al login, e ne restano al massimo 200; `quests` si tolgono al turn-in o all'abbandono, `reps` allo standing successivo, al massimo 200 per tabella (si tolgono le più vecchie); ogni flag tiene `t` e il trigger `g`. Config controlla solo che le tre tabelle esistano; le voci le controlla `Boost.Prune` al login (M1.9): una voce non valida si toglie |
| `bad` | lista | Voce `{ why, at, from, e }`: il motivo (`"BAD_ID"`, `"BAD_RULE"`, `"BAD_TIME"`, … di `Config.ValidateEvent`, `"BAD_INDEX"` per una voce fuori dalla lista, `"NOT_TABLE"` per una tabella di dati di tipo sbagliato), il momento, da dove viene (`"ledger"`, `"oneTime"`, `"compact"`, `"char.ledger"`, …) e il valore com'era. Resta per il debug; oltre 100 voci si scarta la più vecchia |
| `settings` | tabella | Vuota in M1 |
| `former` | lista, assente finché non serve | I personaggi cancellati che avevano lo stesso nome, interi (§10.2.1, D-65). Opzionale e senza default: nessun nuovo schema. Se non è una tabella va in `bad` (`"char.former"`) |
| `joined`, `imported`, `before` | assenti finché non serve (E.3) | Le storie già unite, il segno "importato" e i dati di prima di un import (§10.9.6–10.9.8). Opzionali e senza default: nessun nuovo schema. Con una forma sbagliata vanno in `bad` (`"char.joined"`, `"char.imported"`, `"char.before"`) |

Da M3.2 `settings` accetta le chiavi dell'aspetto (`account.settings.theme`, `font`, `animations`, `effects`) e `char.settings.tableSort`, tutte opzionali e senza migrazione ([ui-style §2](ui-style.md)). M3.7 aggiunge allo stesso modo `highContrast`, `reduceEffects`, `logLevel` e le tabelle `cel` (con `wait`) e `sound`, che nascono solo alla prima scelta: una che non è una tabella torna assente. M4.3 aggiunge la tabella `net`, con `channel` (booleano, predefinito `true`): il canale del reame ([Q42](SPEC-11-risks-open-questions.md)). M4.5 vi aggiunge `detail` (booleano, predefinito `true`): il profilo dettagliato va a chi apre il mio profilo ([Q39](SPEC-11-risks-open-questions.md)). M4.11 vi aggiunge `traffic` (`low` o `normal`, predefinito `normal`, [SPEC-06 §12.2.8](SPEC-06-network-protocol.md)).

Nomi riservati (aggiunti dalla loro milestone con un default): `apexReigns` (M6, la forma di §6.5), `hc` (M5, §13.5) e i campi della rete, definiti da M4.1. `settings.featuredCategory` (l'id di una categoria) ha da M4.11 la sua regola e il suo controllo: **senza un default**, assente vuol dire il rank più alto. `profileVersion` e `profileHash` ci sono da M4.5, `witness` e `witnessLog` da M4.6, tutti opzionali e **senza un default** (la prima stesura ne dava uno agli ultimi due): con lo switch `network` spento i dati salvati non cambiano ([ADR 0017](../adr/0017-feature-switches.md)).

| Campo | Default | Contenuto |
| --- | --- | --- |
| `profileVersion` | assente | Versione del proprio profilo, intero che cresce sempre, da 1 a 64⁴ − 1 ([SPEC-06 §12.2.7](SPEC-06-network-protocol.md)) |
| `profileHash` | assente | L'hash del profilo a quella versione |
| `witness` | assente | `{ n, by = { [charKey] = quanti } }`: eventi con almeno un testimone e con PP, e quanti ne ha fatti salire a livello 3 ciascuno, per il limite del 20% ([SPEC-05 §11.3](SPEC-05-ledger-trust.md)); al più 500 nomi, oltre escono i conti più bassi |
| `witnessLog` | assente | Gli `ATT` partiti: una voce `{ t, k, { testimoni } }` per evento, in ordine di `t`. Sta qui e non nell'account perché risponde il personaggio, non il giocatore |

`celebrationQueue` (M3.8, [§15.2.1](SPEC-09-celebrations.md)): la coda delle celebrazioni, opzionale e **senza default**, assente quando è vuota e con lo switch `celebrations` spento; nessuna migrazione. Una lista di `{ id, kind = "promo" | "demotion" | "summary", items }`; ogni elemento è `{ cat, from, to, at, n }` (promozione, `cat` anche `"GP"`), `{ cat, apex, at, n }` (apex) o `{ cat, lost, apex | to, at, n }` (discesa), con `at` l'ora in cui è entrato in coda e `n` quante promozioni raccoglie. Se non è una tabella va in `bad` (`"char.celebrationQueue"`); una voce non valida va in `bad` (`"celebrationQueue"`, `"BAD_CELEBRATION"`).

`trackers` (M2, forma fissata da M2.1, [SPEC-03 §7.12](SPEC-03-activity-catalog.md)): lo stato dei tracker che deve sopravvivere a `/reload` e logout. Arriva con il default `{}` senza migrazione (§10.6 punto 7); ogni tracker crea la sua parte quando gli serve, e una parte di tipo sbagliato torna vuota con un problema in `Config.issues` (la linea di base si rifà, le chiavi una tantum restano in `oneTime`).

```lua
  trackers = {
    delver = {
      enc = { e = 90011, i = 9001, d = 1, a = 1764200000, afk = 0, af = nil,   -- encounter aperto: id, istanza,
              g = 5, raid = false, lfg = nil, bl = nil },   -- difficoltà, inizio, secondi AFK, inizio dell'AFK in
                                            -- corso; taglia, raid, id LFG e livello letto dalle unità boss
      run = { i = 9001, d = 1, a = 1764199000, b = 1764200400, lock = nil,      -- run aperta (Q30): istanza,
              full = nil,                   -- difficoltà, primo e ultimo encounter, lockout dei raid, full clear fatto
              bosses = { [90011] = { t = 1764200400, ok = true, why = nil } },  -- boss uccisi: ora, kill eleggibile,
              wipes = { [90012] = 2 } },    -- "BOOST:*"; wipe contati per boss
    },
    adventurer = {
      log = { [90812] = { l = 30, e = true, rp = false } },   -- tratti delle quest nel log, tolti al turn-in o all'abbandono
      rep = { [69] = 6 },                                      -- linea di base degli standing
    },
    pathfinder = { taxi = { [9414] = { [23] = true } } },      -- linea di base dei nodi per mappa di volo
    artisan = {
      skill = { [9171] = 225 },                                -- linea di base dei rank (non scende mai)
      read = true,                                             -- i rank sono stati letti almeno una volta
      recipes = { [92329] = 9171 },                            -- ricette apprese → skill line (0: non ancora nota)
      scanned = { [9171] = 1764200000 },                       -- professioni con la finestra già letta
    },
    bf = {                                                     -- backfill (SPEC-03 §7.12.6, M2.7)
      started = 1764200000, finished = 1764200030,             -- primo avvio dell'import, fine dell'ultimo
      done = { quests = 1764200012 },                          -- fonti finite; una torna da fare quando il suo
                                                                -- tracker trova altro (Backfill:Late)
      keys = { quests = "Q1:0:0" },                            -- chiave del contenuto di Data/ letto (quests, areas, taxi)
      events = 812, points = { ADV = 9000 },                   -- eventi importati e loro punti, tutti gli import
      welcomed = 1764200030, hk = 0,                           -- benvenuto mostrato; HK lifetime per M5
      late = { recipes = 12 },                                 -- eventi degli import ritardati, per fonte
    },
  },
```

`bf.keys` (correzione prima di `v0.3.0`) è un campo nuovo, opzionale e senza migrazione (§10.6 punto 7): `done` non cambia forma. Una fonte con chiave di contenuto ([SPEC-03 §7.12.6](SPEC-03-activity-catalog.md)) è finita solo se `keys[fonte]` è uguale alla chiave attuale; una chiave assente (dati di build precedenti) fa girare la fonte di nuovo una volta, senza doppioni perché le chiavi una tantum restano in `oneTime`. Se `keys` non è una tabella torna vuota.

La linea di base delle aree esplorate (Pathfinder) è solo di sessione. Le tabelle restano piccole: i tratti delle sole quest nel log, al più qualche centinaio di fazioni, nodi e ricette.

### 10.2 `AzerothPrestigeDB` (account)

```lua
AzerothPrestigeDB = {
  schema = 2,
  myChars = {                               -- i personaggi di questo account WoW su questo PC: regola anti-alt (§8.5)
    ["Thrall-Forever"] = { guid = "Player-0000-00000000", firstSeen = 1764115200, lastSeen = 1764200000,
                           publicAlt = false },
    ["Garrosh-Forever"] = { guid = "Player-0000-00000001", firstSeen = 1764000000, lastSeen = 1764100000,
                            publicAlt = false, renamedTo = "Grom-Forever" },   -- rename: la voce vecchia resta
  },
  settings = { },                           -- impostazioni dell'account (M3: UI, badge, celebrazioni, suoni)
}
```

- `Config:RegisterCharacter(now)` aggiorna la voce del personaggio una volta per sessione, quando il client ha detto chi è (L.3b), e di nuovo se la chiave cambia (`firstSeen` una volta sola, `lastSeen` ogni volta). Una chiave sbagliata registrata nella stessa sessione resta, con `renamedTo`, e le voci che puntavano a lei puntano a quella giusta. Se il GUID è già registrato con un'altra chiave, o il `charKey` del CharDB era un altro, la voce vecchia riceve `renamedTo` e resta: un rename non apre un buco nella regola anti-alt. Le SavedVariables per personaggio seguono il nome, quindi dopo un rename il CharDB è nuovo e il collegamento lo dà il GUID 🔍. La voce della chiave con cui si sta giocando non è mai rinominata: a ogni registrazione perde `renamedTo`, dopo una chiave sbagliata, un rename e ritorno, o quando un nuovo personaggio prende un nome già usato dall'account (in quel caso riceve anche il nuovo `guid`).
- Una voce di `myChars` con chiave stringa non si cancella mai: i campi di tipo sbagliato tornano al default (`firstSeen`/`lastSeen` a `0` se non validi, `publicAlt` a falso). Una chiave che non è una stringa non può essere un personaggio e si toglie, con un problema.
- `Config:IsMyChar(x)` accetta un `charKey` o un GUID e controlla tutte le voci, anche quelle rinominate.
- **Solo nelle build di sviluppo** (M2.13, [SPEC-11 Q33, Q34](SPEC-11-risks-open-questions.md)): `AzerothPrestigeDB.dev.observed` tiene i boss osservati per l'export dei contenuti (istanze, encounter, run più lunga; formato in testa a `Commands/Export.lua`) e `AzerothPrestigeCharDB.dev.exportID` l'id casuale del personaggio nella riga `C` dell'export. Da M4.5 `AzerothPrestigeCharDB.dev.peak` tiene i `peak` di prima del primo evento `SIM`, finché ce ne sono (§10.8). Nessuna regola di `Config` li tocca, nessun pacchetto di rilascio li scrive, e non contengono nomi di personaggi.
- `publicAlt` è falso di default; lo usa il collegamento pubblico degli alt (§6.1, M4). Dalle Impostazioni (M4.11) lo cambia `Config:SetPublicAlt`, un personaggio alla volta; un altro viaggia come alt solo se sono `true` sia il suo sia quello del personaggio in gioco.

#### 10.2.1 L'id del personaggio, e chi prende un nome già usato

Il file salvato per personaggio segue il **nome** 🔍: chi cancella un personaggio e ne crea un altro con lo stesso nome può ritrovare i dati del vecchio, soprattutto in Hardcore ([#70](https://github.com/Finland6738/azeroth-prestige/issues/70)). Regola del proprietario, 2027-01-02 ([D-65, D-66](SPEC-00-vision-scope.md), [Q47, Q48](SPEC-11-risks-open-questions.md)):

- **ogni personaggio ha un id suo**, fatto dall'addon e salvato con i suoi dati, che resta lo stesso per tutta la sua vita;
- **si riparte da zero solo se il personaggio è stato cancellato** e uno nuovo ne ha preso nome e cognome: il nuovo ha un altro id, e i dati del vecchio si mettono da parte interi, senza cancellare nulla;
- **chi si sposta di reame o di ruleset** (normale, PvP, Hardcore…) **tiene punti, cronologia e id**.

**L'id** (`id`) sono 16 cifre esadecimali: l'inizio dello SHA-256 di GUID, chiave, ora e un contatore, presi una volta sola. Non si può risalire al GUID. Nasce alla prima registrazione; chi ha dati di prima lo riceve al primo login. Non entra nel profilo, nei messaggi né nel rapporto di `/azp debug` ([Q50](SPEC-11-risks-open-questions.md)).

**Di chi sono i dati.** Il client non dice che un personaggio è stato cancellato. Il GUID è solo un indizio, perché può cambiare anche per chi si sposta. Decide ciò che **nella vita di un personaggio non scende mai**: il livello e il tempo giocato.

| GUID | Livello e tempo giocato | Che cosa succede |
| --- | --- | --- |
| uguale, o uno dei due manca, è secret o non si legge | qualsiasi | Nulla: non è mai una differenza |
| diverso | livello **più basso** del più alto visto nel ledger | **Un personaggio nuovo** (`why = "LEVEL"`), subito |
| diverso | tempo giocato **più basso** di quello salvato, di più di 2 minuti | **Un personaggio nuovo** (`why = "PLAYED"`) |
| diverso | tempo giocato uguale o più alto | **Lo stesso, spostato**: tiene tutto, si salva il GUID nuovo, una riga nel log |
| diverso | dati senza tempo giocato (salvati prima di questa versione), livello non più basso | **Dubbio**: i dati restano, si salva il GUID nuovo, una riga nel log. Non si decide più |
| diverso | il gioco non risponde, o non dà ancora il livello | I dati restano **e resta anche il GUID salvato**: si guarda di nuovo appena si può, o al login dopo |

- Il livello più alto è il `c.pl` degli eventi registrati dal vivo. Quelli con `src` (`"BF"`, `"SIM"`) non contano: un import mette in `pl` il livello della quest (Q27).
- **Il tempo giocato** (`played`, secondi) lo chiede `Core/Played.lua` con `RequestTimePlayed()`, una volta per login; la risposta è l'evento `TIME_PLAYED_MSG`. Tutti e due sono nel dump 🔍. Nell'attesa, al massimo 10 s, le finestre della chat non ascoltano quell'evento, quindi non stampano nulla; un `/played` del giocatore si vede come sempre. Tra una risposta e l'altra l'addon conta da sé, un minuto alla volta: un minuto più lungo (il computer in sospensione) vale uno, così il valore salvato non corre avanti. I 2 minuti di margine coprono il resto.
- **Nell'attesa non si segna nulla.** Solo se il GUID è diverso e serve il tempo giocato, `Config.undecided` è vero: `MyCharKey()` è nil e il personaggio non è registrato, come quando il client non ha ancora detto chi è ([ADR 0021](../adr/0021-the-character-key-keeps-its-form-and-waits-for-the-client.md)). Il ledger rifiuta (`NO_CHARKEY`), i tracker, l'import e la rete aspettano `CHARACTER_REGISTERED`, le celebrazioni salvate non partono. Di solito dura un secondo. Senza risposta si richiede ogni 10 s, e dopo 30 s si va avanti con i dati che ci sono. Ciò che accade in quei secondi non dà punti a nessuno; le quest e le altre attività una tantum che il server conferma le può riprendere l'import, un boss no.

**Che cosa non si usa.** Le uccisioni onorevoli a vita: il client può dire 0 finché non le ha caricate, e un sì sbagliato è il caso peggiore. Le quest completate: possono arrivare dopo il login, e il silenzio sembrerebbe un personaggio nuovo. I mestieri: si possono disimparare.

**Che cosa sbaglia.**

- *Non riconosce un personaggio nuovo*, che eredita: se è stato giocato **senza l'addon** più a lungo del vecchio e fino al suo livello; se i dati del vecchio non hanno il tempo giocato e il livello non basta; se il vecchio è stato giocato meno di 2 minuti; se è stato ricreato prima di questa regola, perché ha già il GUID nuovo.
- *Toglie i dati a chi si è spostato* solo se, insieme al GUID, il gioco gli desse un livello più basso o **azzerasse il tempo giocato** 🔍 (passo 25g di `docs/checklists/M1.md`). I dati sarebbero comunque interi in `former`.
- *Senza risposta per tutta una sessione* gli eventi di quella sessione vanno con i dati salvati: se poi si scopre che era un personaggio nuovo, vanno da parte con quelli del vecchio.

**Dopo uno spostamento il file potrebbe non seguire il personaggio** 🔍: il gioco tiene i dati per personaggio in una cartella per reame e nome (`WTF/Account/<account>/<reame>/<nome>/SavedVariables`), e né il dump né il codice dicono se la sposta. Se il file arriva vuoto, l'addon non ha nulla da riconoscere: punti e id sembrano persi, anche se restano nella cartella vecchia. I dati dell'account hanno solo `myChars` (GUID, date), non il ledger. La proposta è in [Q49](SPEC-11-risks-open-questions.md).

**Da che parte sta ogni campo:**

| Va in `former`, con il vecchio | Resta |
| --- | --- |
| `charKey`, `guid`, `createdAt`, `rv`, `points`, `peak`, `ledger`, `compact`, `oneTime`, `boost`, `bad`, `id`, `played` | `schema` |
| `trackers` (linee di base, run aperta, stato dell'import) | `settings`: le scelte del giocatore, categoria in evidenza compresa |
| `celebrationQueue`, `witness`, `witnessLog`, `profileHash`, `dev` | `profileVersion`: gli altri conoscono la chiave, e rifiutano una versione più bassa (una copia va anche in `former`) |
| ogni campo che questa versione non conosce | `former`, con i personaggi di prima |

L'account non cambia: la voce di `myChars` è del nome e riceve il GUID nuovo, come prima (§10.2); `publicAlt` e `firstSeen` restano.

```lua
  former = {                                -- dal più vecchio
    { why = "PLAYED", at = 1767232800,      -- il motivo ("LEVEL" o "PLAYED") e quando è stato messo da parte
      id = "3f9a0c51d27be846", guid = "Player-0000-00000000", charKey = "Thrall-Forever",
      level = 30,                           -- il più alto visto
      last = 1767225600, seen = 1767225700, -- il suo ultimo evento e il suo ultimo login
      data = { schema = 2, ... } },         -- i suoi dati, com'erano: le migrazioni non li toccano, lo `schema` dice la forma
  },
```

- **Quando**: se basta il livello, al `PLAYER_LOGIN`, prima che parta qualsiasi modulo. Altrimenti quando arriva la risposta del gioco, o il GUID (su WoW Forever può arrivare al `PLAYER_ENTERING_WORLD`; ciò che si registra prima che il GUID arrivi resta con il vecchio): `CHARACTER_REGISTERED` porta `true`, i tracker rifanno le linee di base, l'import ricomincia e l'anti-boost guarda di nuovo il gruppo.
- **In una volta sola**: si costruisce una tabella nuova, che prende il posto della vecchia con una sola assegnazione. Un errore a metà lascia tutto com'era, e il login dopo ci riprova. Il GUID nuovo è già dentro, quindi un secondo login non rifà nulla.
- **Dopo**: il personaggio è come uno nuovo. Le una tantum si guadagnano di nuovo, l'import del passato gira e prende solo ciò che il client dice di lui.
- **Il giocatore** legge una riga sola in chat (`WARN_RECREATED`); `/azp debug` dice quanti personaggi sono da parte, con quanti eventi e quanto spazio. Non c'è un comando per riprenderli.
- **In sola lettura** (§10.6) non si sposta mai nulla.
- **Quanto cresce il file**: quanto il vecchio personaggio occupava già, circa 180 byte per evento con la sua chiave una tantum; un ledger pieno (5 000 eventi) è meno di 1 MB. Nessun limite: nulla si butta da solo.
- **Gli altri giocatori** hanno sotto la stessa chiave il profilo del vecchio, con più punti. Lo sostituiscono da soli: la versione è più alta e `cr` è un altro, quindi C4–C6 non confrontano ([SPEC-05 §11.5](SPEC-05-ledger-trust.md)). Chi si è spostato per loro non cambia: stessa chiave, stesso `cr`. Provato nel simulatore (`Tests/test_sync_sim.lua`). Un segno di C4–C6 preso dal vecchio resta i suoi 7 giorni.

Nomi riservati: `profiles` (M4, forma definita da M4.1), `snapshots` (M6, §13.3) e `hallOfPrestige` (M6, §13.4), con la forma indicativa sotto fino a M6.1.

```lua
  profiles = {                              -- profili noti degli altri, M4: una riga di testo ciascuno
    ["Jaina-Proudmoore-Forever"] = "1…",    -- il formato è qui sotto
  },
  snapshots = {                              -- snapshot settimanali dei posti apex (§13.3), M6
    ["2026-W48"] = {
      VAN = { LEGEND = { "Jaina-Forever", ... }, ASPECT = { ... }, ..., MASTER = { ... } },
      GP  = { ... },
    },
  },
  hallOfPrestige = {                         -- albo osservato di tutti i regni apex del realm (§13.4), M6
    ["Jaina-Forever"] = { { cat = "VAN", rank = "LEGEND", start = ..., finish = nil }, ... },
  },
```

**Una riga di `profiles`** (M4.1, corretta in M4.4). Una tabella Lua per profilo, con 20 000 profili, supererebbe da sola il budget di memoria di [§17](SPEC-01-platform-architecture.md); una riga di testo di circa 230 byte (al massimo 348) ci sta. Si scrive con le sigle di [SPEC-06 §12.1.2](SPEC-06-network-protocol.md) e si legge solo quando serve, con una piccola cache dei profili aperti (`Domain/Profiles/`: la riga è in `Line.lua`, da S.8).

| Campo | Byte | Contenuto |
| --- | --- | --- |
| formato | 1 | `1`. Un formato sconosciuto si scarta: il profilo torna con il prossimo `HEL` |
| `seen` | `T` | Ultimo dato di prima mano; si aggiorna al più una volta ogni ora. 0 per la seconda mano: il proprietario non l'abbiamo sentito |
| `src` | `N1` | 1 = prima mano, 2 = seconda mano corroborata, 3 = seconda mano singola |
| `chk` | `N1` | Il primo controllo che **questa** versione non passa (C1…C10 di [SPEC-05 §11.5](SPEC-05-ledger-trust.md)), 0 se nessuno. Uno delle sezioni (C8–C10) passa davanti e resta finché la testata non cambia: gli altri si possono rifare in ogni momento, le sezioni no |
| `old` | `N1` | Il controllo C4, C5 o C6 che una versione di prima non ha passato, 0 se nessuno |
| `until` | `T` | Fino a quando `old` vale, 0 altrimenti |
| beacon | 42 | I campi dell'ultimo `HEL`, così come sono arrivati |
| lunghezza | `N2` | I byte della testata, 0 se non c'è |
| testata | 0…288 | La testata dell'ultimo `PRF`, se c'è |
| coda | … | Ciò che aggiungerà una versione futura: si conserva com'è |

- `flagged` non è un campo: è vero se `chk` non è 0, o se `old` non è 0 e `until` non è passato. Il numero mostrato è il più basso dei due.
- **Due correzioni di M4.4** alla prima stesura: senza la lunghezza, una riga senza testata non si distingueva da una con qualcosa in coda; con un numero solo per il controllo, il segno di 7 giorni (C4–C6) e quello della versione attuale si cancellavano a vicenda.
- Il badge legge il beacon, il profilo e le classifiche la testata. La testata è vecchia quando il suo hash non è `h` del beacon.
- Le **sezioni** di dettaglio non si salvano: restano in memoria per la sessione, per gli ultimi 20 profili aperti. I controlli su di esse lasciano il loro segno in `chk`.
- **Una riga che non si legge si toglie senza un errore**: il giocatore può modificare il file a mano. Oltre ai campi, la `key` della testata deve essere la chiave della riga, e la `v` non può stare nel futuro (più di un giorno), altrimenti nessun dato vero la supererebbe.
- M5 e M6 aggiungono ciò che deve restare anche di chi non gioca più (Hardcore, regni apex) **in coda** alla riga: chi legge ignora ciò che avanza, e chi riscrive lo tiene.
- I nostri personaggi non stanno in `profiles`: una riga con il loro nome si toglie all'avvio e quando un personaggio si registra. I relay di un profilo di seconda mano si ricordano per la sessione; M6.3 li salverà in una tabella sua.
- `profiles` **non ha un default**: nasce con il primo profilo. Con un default, lo switch `network` spento cambierebbe comunque i dati salvati ([ADR 0017](../adr/0017-feature-switches.md)). I campi del personaggio per la rete (`profileVersion`, `profileHash`, `witness`, `witnessLog`) li hanno aggiunti gli step che li usano, M4.5 e M4.6. I dati di prima restano validi.

### 10.3 Limiti di dimensione (🟡)

| Elemento | Limite | Politica |
| --- | --- | --- |
| Ledger dettagliato | 30 giorni o 5 000 eventi | Oltre, compattazione in `compact`. Gli eventi degli **ultimi 8 giorni non si compattano mai**, anche oltre 5 000: servono al DR e ai cap delle finestre giornaliere e settimanali |
| `boost.spans` | 24 ore | Pulizia al login |
| `former` | nessuno | Un personaggio di prima per voce, intero (§10.2.1) |
| `bad` | 100 voci | Oltre, si scarta la più vecchia (con una riga di log) |
| Profili noti | 20 000 | Eviction con priorità, sotto: si tengono sempre i top 1 000 per categoria (tutti i candidati apex), chi compare nell'albo apex, gilda, amici e ultimi 7 giorni |
| `witnessLog` | 90 giorni e 3 000 voci, 39 nomi per voce | Pulizia al login, escono le più vecchie; una voce modificata a mano che non si legge si toglie |
| SavedVariables totali | < 15 MB | Monitorato con `/azp stats` |

**Eviction dei profili** (`ProfileStore:Evict(now)`, M4.1, M4.4). Gira 30 s dopo il login se i profili sono più di 19 000, e quando superano 20 200; toglie fino a 19 000, a fette di al più 4 ms per frame, fuori dal combattimento (*Jobs* di azeroth-lib). Le righe che non si leggono escono per prime. Poi si tolgono in questo ordine, e in ogni gruppo prima chi non si sente da più tempo (`seen`; un `seen` oltre un giorno nel futuro vale 0):

1. chi ha solo il beacon, senza testata, e non è protetto;
2. i profili di seconda mano singola (`src = 3`) o `flagged`, non protetti;
3. gli altri non protetti;
4. i protetti solo perché sentiti negli ultimi 7 giorni.

Non si tolgono mai: i primi 1 000 per PP di ogni categoria e per GP (calcolati in quel momento, senza i `flagged`), l'albo apex (M6), i membri della propria gilda e gli amici. Insieme non arrivano a 20 000, quindi lo spazio si trova sempre.

- Nei primi 1 000 entra solo chi ha punti in quella categoria, e mai un profilo `flagged` o con `src = 3`.
- Chi viene sentito mentre l'eviction gira non esce.
- **Se il gioco non ha ancora l'elenco della gilda**, glielo si chiede e si riprova tre volte, ogni 10 s. Se non arriva si procede senza: un compagno di gilda può uscire, e torna con il suo prossimo `HEL`. 🔍 Se l'elenco contiene chi è offline, e con il cognome; e se quello degli amici c'è già 30 s dopo il login: un elenco non ancora arrivato sembra vuoto.
- **Tetto di 22 000**: un combattimento lungo ferma l'eviction. Da lì in poi un profilo nuovo si rifiuta (`FULL`), quelli noti si aggiornano.
- **Memoria misurata** (M4.4, fuori dal gioco): 20 200 righe della lunghezza massima occupano **10,9 MB**, e l'eviction ne usa 0,2 in più mentre gira. Una copia delle chiavi (circa 2 ms) è l'unico passo che non si divide.

| # | Caso di prova (`Tests/test_profile_store.lua`, M4.4) |
| --- | --- |
| E1 | 20 201 profili → 19 000, usciti nell'ordine dei quattro gruppi |
| E2 | Il primo di una categoria, sentito un anno fa, resta |
| E3 | Un membro di gilda e un amico con solo il beacon restano |
| E4 | 20 000 profili tutti degli ultimi 7 giorni: escono i più vecchi non protetti da altro |
| E5 | Un profilo `flagged` con punti enormi non occupa un posto dei primi 1 000 |
| E6 | 20 000 profili pieni stanno nel budget di memoria di §17 |

**Compattazione** (`Ledger:Compact(now)`): sposta in `compact` gli eventi con `t < now − 30 giorni` e, se ne restano più di 5 000, i più vecchi fino a tornare a 5 000, senza toccare quelli degli ultimi 8 giorni. Ogni evento spostato aggiunge `n = 1`, il suo `pp`, il suo `pp` a `pv` se `tl ≥ 2`, e allarga `t1`/`t2` della chiave `ruleId:soggetto` (senza `@<t>` per un turn-in ripetibile). I `pp` si conservano come sono stati calcolati (§10.7): compattare non cambia i totali, e i test lo provano (anche con 6 000 eventi). Gli eventi `SIM` non si compattano mai: `/azp sim clear` deve poterli togliere (Q22).

**Quando gira**: un solo timer (`"ledger"`, `Ledger:ScheduleCompaction`). Al login parte dopo 10 s se c'è già qualcosa da compattare (l'evento più vecchio ha più di 30 giorni, o ci sono più di 5 000 eventi e il più vecchio ha più di 8 giorni), altrimenti dopo un giorno di gioco; dopo ogni giro si riarma. Con il ledger vuoto non c'è nessun timer: lo arma il primo evento.

**Il segno d'acqua** (`watermark`) è il `t2` più recente di `compact`, cioè l'ultimo evento compattato. Un evento con `t ≤ watermark` potrebbe essere un doppione di un evento compattato, di cui l'`id` non c'è più: `Append` lo rifiuta come `"STALE"`, come gli eventi oltre l'orizzonte di 30 giorni. Le finestre di DR e cap che contengono eventi compattati hanno perso eventi: il ricalcolo tiene i `pp` salvati degli eventi fino a `watermark + 8 giorni` (§10.8).

### 10.4 Evento del ledger

```lua
{ id  = "9f3a0c1d2b4e5f60",   -- §10.5
  t   = 1764200000,           -- ora del server (UTC) dell'evento di gioco, non del momento in cui il tracker lo vede
  r   = "DEL_BOSS",           -- ruleId (SPEC-03)
  k   = "enc:1234",           -- contextKey: "soggetto" oppure "soggetto#occorrenza" (§10.5)
  c   = { l = 55, d = 1, g = 5, pl = 52, gmx = 54 },   -- contesto (tabella sotto)
  pp  = 55,                   -- punti calcolati all'aggiunta con la catena di §10.7
  rv  = 1,                    -- ruleset in vigore (§8.1)
  tl  = 1,                    -- livello di fiducia 0..3 (§11.2)
  w   = nil,                  -- testimoni { charKey, ... }, al più 5 (M4.6, §11.3); fuori da `id`, `pp` e digest
  why = nil,                  -- perché pp è 0: "BOOST:G" | "BOOST:A1" … "BOOST:A4" | "ALT" | "CAP" | "LIMIT" | "OFF" | "UNKNOWN_RULE"
  src = nil,                  -- origine diversa dal gioco dal vivo: "BF" (backfill, §7.9) | "SIM" (/azp sim, Q22)
}
```

Campi di contesto `c` (chiavi di 1–3 lettere minuscole, perché viaggiano in rete). Gli step `.1` di M2 e M5 aggiungono qui quelli dei loro tracker.

| Campo | Quando | Significato |
| --- | --- | --- |
| `pl` | sempre | Livello del giocatore all'evento (§8.6.3, §8.7) |
| `gmx` | sempre | Livello più alto del gruppo, giocatore compreso; `pl` da solo; `-1` se un membro è "??" (🔍 V19) |
| `l` | regole `lowLevel` | Livello nativo del contenuto `L` (§7) |
| `dy` | regole con `window` | Indice del giorno del realm (`Ledger.DayIndex`): rende DR e cap ricalcolabili da chiunque (§10.7). Il giorno di `t` si conta dalla mezzanotte del realm (adesso meno la sua ora del giorno), non da quella UTC ([#101](https://github.com/Finland6738/azeroth-prestige/issues/101)); se l'ora non è leggibile, dai giorni UTC. Un evento già salvato tiene il giorno che ha |
| `d`, `g` | Delver (M2) | `difficultyID`, dimensione del gruppo |
| `o` | regole `counterpart` | `charKey` della controparte (anti-alt, M5) |
| `r` | Delver (M2) | `1` in un'istanza raid (`DEL_FIRST_KILL`: `L × 10` invece di `L × 3`) |
| `n` | `VAN_KB`, `VAN_HK`, `VAN_WPVP_HK`, `DIP_HELP_LOW`, `STE_EVENT_HOST` | Quanti: killing blow, HK, membri aiutati, partecipanti (senza gli alt) |
| `v` | `PAT_SECRET`, `ADV_STORY` | Il valore del segreto o della storyline, dalle tabelle dati di M2 (`Data/Secrets.lua`, `Data/Quests.lua`) |
| `lp` | `PAT_LEGACY`, `ADV_LEGACY` | `LegacyPoints` (🔍 V7) |
| `s` | `ADV_REP_STANDING` | Lo standing raggiunto: 5 Friendly, 6 Honored, 7 Revered, 8 Exalted |
| `sec` | `ART_SKILL` | `1` per una professione secondaria |
| `rs` | `ART_RECIPE`, `ART_RECIPE_RARE` | Lo skill richiesto dalla ricetta |
| `gd` | `MER_AH_SALE` | Il prezzo di vendita in oro (decimale) |

I campi da `r` a `gd` sono quelli che leggono le funzioni dei punti del ruleset v1 (M1.7): gli step `.1` di M2 e M5 li confermano o li correggono con i loro tracker. Un campo mancante, negativo o non numerico vale 0 per la regola. **M2.1 li conferma** per Delver, Pathfinder, Adventurer e Artisan senza aggiungerne ([SPEC-03 §7.12](SPEC-03-activity-catalog.md)): `l` viene dalle tabelle di `Data/` o dal client (§7.12.7); `d`, `g`, `r` da `GetInstanceInfo` e `Data/Encounters.lua`; `v` da `Data/Secrets.lua` e dalle catene di `Data/Quests.lua`; `rs` dal client o da `Data/Professions.lua`. Per gli eventi del backfill delle quest `pl` vale `l` (proposta [Q27](SPEC-11-risks-open-questions.md)).

Un evento a 0 punti **resta nel ledger** con il suo `why`: serve alla cronologia e al debug (casi A11, A15), e un evento una tantum annullato consuma comunque la sua chiave (Q13). Un evento `SIM` ha `tl = 0`, non viene mai trasmesso e non entra nel digest (Q22).

### 10.5 `eventId` e bucket temporale

```
bucket = once and "*" or floor(t / 60)
id     = Hash.Short(charKey .. "\31" .. ruleId .. "\31" .. k .. "\31" .. bucket, 16)
```

- `charKey` è quello del proprietario del ledger: due personaggi non producono mai lo stesso id, nemmeno per lo stesso boss.
- `Hash.Short(…, 16)` = i primi 16 caratteri esadecimali di SHA-256, 64 bit: con 100 000 eventi la probabilità di una collisione è circa 3 × 10⁻¹⁰.
- Il bucket è di 60 s (§8.4). Le regole `once` non hanno bucket (`"*"`): l'id dipende solo da regola e contesto.
- `"\31"` (unit separator) non può comparire in nessun campo, quindi l'unione non è ambigua.

**Il `contextKey` `k`**: `"<tipo>:<id>"` (`enc:1234`, `q:812`, `node:23`, `opp:Jaina-Forever`), al massimo 64 byte, UTF-8 senza caratteri di controllo e senza `"\31"`; `#` solo come separatore dell'occorrenza.

- Il **soggetto** (la parte prima di `#`, `Ledger.Subject(k)`) dice *che cosa*: è la chiave del set `oneTime` (`ruleId:soggetto`), del DR e dei limiti per soggetto (§10.7).
- L'**occorrenza** (`#…`) distingue due eventi reali dello stesso soggetto nello stesso minuto, solo quando il gioco dà un identificativo naturale (il contatore HK lifetime, il `castGUID` di un craft). Un tracker non usa mai un contatore locale che ripartirebbe da capo dopo un `/reload`.
- Un soggetto `once` che finisce con **`@<t>`** può tornare in un altro momento: è il turn-in di una quest ripetibile. Non sta in `oneTime` ([#97](https://github.com/Finland6738/azeroth-prestige/issues/97)): finché è nel ledger lo riconoscono l'`id` e un indice in memoria rifatto dal ledger, e dopo la compattazione il suo `t`, che non supera il `watermark` (`"STALE"`). `Ledger:IsConsumed` risponde allo stesso modo.
- Il tracker usa come `t` l'ora dell'evento di gioco. Se non può (uno stato letto di nuovo dopo un `/reload`), la regola deve essere `once` o avere un'occorrenza naturale.

**Duplicati**: `Ledger:Append` scarta un evento il cui `id` è già nel ledger (`"DUP"`) o la cui chiave una tantum è già in `oneTime` (`"ONCE"`): copre `/reload`, reconnect e doppia ricezione, anche dopo la compattazione. Lo stesso evento una tantum ripetuto ha lo stesso `id` e dà `"DUP"`; un'altra occorrenza dello stesso soggetto, o lo stesso evento dopo la compattazione, dà `"ONCE"` (`"STALE"` per un turn-in ripetibile compattato). Rifiuta anche gli eventi più vecchi dell'orizzonte di compattazione (`"STALE"`: `t < now − 30 giorni` o `t ≤ watermark`, §10.3), salvo il backfill delle regole una tantum (`src = "BF"` di una regola `once` e `backfill`).

**Che cosa calcola `Append`**: valida l'evento con `Config.ValidateEvent` (`"BAD_EVENT"` altrimenti) e ne salva una copia. Mette i default `rv = Ruleset.Current()`, `tl = 1`, `c = {}`; un evento `SIM` ha sempre `tl = 0`. Una regola con famiglia senza `c.dy` valido riceve il giorno UTC `floor(t / 86400)` (`Record` usa invece il calendario del realm). `pp` e `why` arrivati con l'evento **non** contano: `pp` si calcola con la catena di §10.7 e resta solo un `why` deciso all'aggiunta (`"BOOST:*"`, `"ALT"`). Un evento una tantum consuma la sua chiave anche se annullato (Q13).

### 10.6 Contratto delle migrazioni

1. Ogni variabile ha `schema` (intero ≥ 0). `Config.SCHEMA` è lo schema che il codice scrive: 1 in M1, 2 da M2.11. Le due variabili hanno sempre lo stesso schema; un passo che non riguarda una variabile è vuoto per quella.
2. `Config.migrations[scope][n]` (`scope` = `"account"` o `"char"`) porta una tabella dallo schema `n − 1` allo schema `n` (`Core/Config/Migrations.lua`; il caricamento fa girare in ordine quelle che servono). È una funzione **pura** (niente API di WoW, niente altri moduli, il tempo solo come argomento) e **idempotente**. Il terzo argomento `damaged` è vero quando lo `schema` salvato non si legge: i dati possono essere già nuovi, quindi il passo non cambia ciò che potrebbe esserlo ([#92](https://github.com/Finland6738/azeroth-prestige/issues/92)).
3. `Config:Load()` carica prima l'account e poi il personaggio. Per ciascuno:
   - variabile assente o tabella vuota → installazione nuova: i default dello schema corrente, senza problemi registrati;
   - variabile che non è una tabella → sostituita dai default, con un problema (non c'è nulla da leggere);
   - `schema` assente in una tabella non vuota → schema 0, con un problema in `Config.issues`;
   - `schema` danneggiato (non intero, negativo) → schema 0 con `damaged`, con un problema: i `peak` restano come sono (punto 9);
   - `schema` < `Config.SCHEMA` → i passi `schema + 1 … SCHEMA` girano su una **copia**; se tutti riescono, il contenuto della copia sostituisce quello originale **nella stessa tabella** (le SavedVariables tengono la loro identità); se un passo manca, solleva un errore o abbassa `points`, `peak` o `oneTime` (punto 6, controllato da `Config.Lowered`), l'originale resta intatto e l'addon va in **sola lettura** su quella variabile (`Config.readOnly[scope] = "MIGRATION_FAILED"`);
   - `schema` > `Config.SCHEMA` (dati scritti da una versione più nuova) → **sola lettura** (`"NEWER_SCHEMA"`): si lavora su una copia, l'originale non viene mai riscritto. Le due variabili sono indipendenti: un CharDB più nuovo lascia scrivibile l'account, e viceversa.
4. Dopo le migrazioni: i default mancanti si aggiungono senza sovrascrivere nulla; i valori di tipo sbagliato tornano al default e finiscono in `Config.issues`; gli eventi del ledger non validi vanno in `bad` (§10.1). Nulla viene cancellato. Lo fa `Core/Config/Repair.lua`, che tocca solo la tabella che riceve ([SPEC-01 §9.7.8](SPEC-01-platform-architecture.md)).
5. In sola lettura `Config:Set`, `Ledger:Record` e `Ledger:Append` rispondono `"READONLY"`; i punti si mostrano ma non cambiano; un avviso lo dice al giocatore una volta per sessione, al login (`Config:WarnReadOnly`): `WARN_NEWER_SCHEMA` (aggiorna l'addon) per `"NEWER_SCHEMA"`, `WARN_MIGRATION_FAILED` (segnalalo con `/azp debug`) per `"MIGRATION_FAILED"`, tutti e due se le due variabili hanno motivi diversi ([#117](https://github.com/Finland6738/azeroth-prestige/issues/117)), e `/azp debug` dice quale variabile e perché. `RegisterCharacter` scrive solo nella copia: per la sessione la regola anti-alt conosce comunque il personaggio.
6. Una migrazione **non abbassa mai** `points`, `peak`, `oneTime`, `apexReigns` né i regni dell'albo ([ADR 0003](../adr/0003-points-recomputed-from-events.md), [ADR 0006](../adr/0006-embedded-ace3-savedvariables-and-schema-versions.md)). Dopo il caricamento `Ledger:Recompute()` ricalcola i punti (§10.8); se una categoria risultasse più bassa del valore salvato, il valore salvato resta, il fatto va nel log e in `/azp debug` (è un difetto da correggere con un nuovo ruleset, mai togliendo punti). L'unica eccezione è `/azp sim clear` nelle build di sviluppo (Q22).
7. **Quando serve un nuovo schema**: aggiungere un campo con un default **non** richiede una migrazione; cambiare il significato o la forma di un campo esistente, spostare o rinominare dati sì. Ogni nuovo schema aggiunge il suo passo, una fixture `Tests/fixtures/<scope>_schema_<n−1>.lua` (una tabella dopo `return`, letta dai test con `T.fixture(nome)`) e un caso in `Tests/test_config.lua`, e aggiorna questa sezione e il CHANGELOG. Lo schema 1 ha le fixture `account_schema_0.lua` e `char_schema_0.lua`; lo schema 2 la fixture `char_schema_1.lua` (un personaggio salvato da `v0.1.0`, con i `peak` della vecchia ladder).
8. Il passo `0 → 1` non trasforma nulla: i dati senza schema passano dalla validazione del punto 4.
9. Il passo `1 → 2` (M2.11) porta i `peak` dalla ladder di `v0.1.0` (88 step, crescita 6%) a quella di 104 step: ogni vecchio step diventa il **primo step nuovo con soglia almeno uguale**, mai un indice più basso (`Config.PEAK_MAP_2`, una tabella fissata nel codice perché una migrazione non legge altri moduli; M2.12 l'ha rifatta sulla ladder in anni, e il vecchio Dragonite I, 263 460 PP, diventa Orichalcum IV, 266 400). Una frazione si arrotonda per eccesso prima, un valore sopra 88 resta com'è e la validazione lo riporta a 104. `peak.GP` resta al suo step: la ladder Global nuova (× 8) chiede a ogni step almeno quanto la vecchia (× 4). Punti, ledger e chiavi una tantum non cambiano, e il ricalcolo al login dà gli stessi punti. Il passo segna da sé `schema = 2`, così una seconda esecuzione non cambia nulla. Con uno `schema` danneggiato i `peak` non si spostano: se fossero già sulla ladder nuova diventerebbero rank mai raggiunti, e non scenderebbero più; il ricalcolo al login li porta comunque allo step dei punti ([#92](https://github.com/Finland6738/azeroth-prestige/issues/92)). Il GP può scendere una volta, perché Silver IV passa da 6 850 a 7 260 PP ([SPEC-02 §6.4](SPEC-02-progression-scoring.md)); `peak.GP` no. I dati salvati con la ladder di Q31 (M2.11, schema 2, solo build di sviluppo) non hanno bisogno di un passo: M2.12 tiene gli stessi 104 step e ne alza soltanto le soglie (Global compreso, da × 4 a × 8), quindi ogni `peak` resta al suo step e non chiede meno di prima. Una crescita che abbassasse una soglia dopo il rilascio richiederà invece un nuovo passo come questo.
10. **Un errore durante il caricamento** non cambia nulla: `Config:Load` lavora sempre su copie e rimette il risultato nelle due variabili solo alla fine, insieme. `Init` passa l'errore all'error handler del client e lo tiene in `Config.loadError`; per quella sessione non c'è nessuna tabella di lavoro, nessun modulo parte, quindi nulla viene contato né scritto, e al logout il client risalva ciò che aveva letto. Il giocatore legge `WARN_NOT_LOADED` al login e come risposta a ogni comando tranne `/azp debug`, che dà il rapporto con l'errore ([#116](https://github.com/Finland6738/azeroth-prestige/issues/116)).
11. **Dopo una migrazione riuscita** una riga sola, al login che l'ha fatta (`WARN_DATA_MOVED`, `Config:SayMoved`): i punti restano, un rank o il GP possono apparire diversi. Non serve un campo salvato, perché al login dopo lo schema è già quello nuovo. Non compare se una delle due variabili è in sola lettura (parla l'avviso del punto 5), né per dati senza schema o con uno schema danneggiato: nessuna versione li ha mai scritti, quindi non è un aggiornamento. Un altro personaggio dell'account la legge al suo primo login, quando si spostano i suoi dati ([#118](https://github.com/Finland6738/azeroth-prestige/issues/118)).

| Schema | Step | Account | Personaggio |
| --- | --- | --- | --- |
| 1 | M1.5 | `myChars`, `settings` | `charKey`, `guid`, `createdAt`, `rv`, `points`, `peak`, `ledger`, `compact`, `oneTime`, `boost`, `bad`, `settings` |
| 2 | M2.11 | nessun cambio | `peak` sulla ladder di 104 step (punto 9) |

### 10.7 Formato del ruleset

Ogni versione è un file `Data/Ruleset_v<N>.lua` che registra una tabella in `ns.Rulesets[N]` ([ADR 0003](../adr/0003-points-recomputed-from-events.md)). Una versione pubblicata in un rilascio **non cambia più**: un valore nuovo, o un difetto corretto, è una nuova versione, che vale solo per gli eventi successivi. Una versione può nascere da un'altra con `Ruleset.Derive`, senza toccarla.

```lua
local _, ns = ...
ns.Rulesets = ns.Rulesets or {}
local R = {}
ns.Rulesets[1] = {
  rv = 1,
  format = 1,                                  -- versione di questo formato
  constants = {
    DR = { 1, 0.75, 0.5, 0.25, 0.10 },         -- §8.2: 1ª, 2ª, 3ª, 4ª, dalla 5ª
    LOW_LEVEL_GAP = 10,                        -- §8.7
    APEX_MIN_VR = 0.6,                         -- §11.4, Q10
  },
  rules = R,
}

R.DEL_BOSS = { cat = "DEL", boost = "encounter", lowLevel = true,
  points = function(c) return c.l * 1.0 end, sample = { l = 55, d = 1, g = 5 } }
R.PAT_FLIGHT = { cat = "PAT", boost = "instant", once = true, backfill = true,
  points = function() return 60 end }
R.VAN_DUEL_WIN = { cat = "VAN", boost = "instant", counterpart = true,
  family = "DUEL", window = "day", perKey = 3,
  points = function() return 15 end }
R.ART_CRAFT = { cat = "ART", boost = "instant", family = "CRAFT", window = "day", cap = 100,
  points = function() return 2 end }
R.VAN_MIL_OBJ = { cat = "VAN", boost = "instant", status = "off",   -- Q17
  points = function() return 0 end }
```

| Campo | Tipo | Obbligatorio | Significato |
| --- | --- | --- | --- |
| `cat` | `"VAN"` … `"STE"` | sì | Categoria (`Ladder.CATEGORIES`) |
| `points` | `function(c) → number` | sì | **Pura**: legge solo il contesto `c` (una copia) e `math`; restituisce un numero ≥ 0, anche decimale. Un campo mancante vale come 0 per la regola, non come errore |
| `boost` | `"instant"` \| `"encounter"` \| `"run"` \| `"quest"` \| `"rep"` | sì | Quando l'anti-boost annulla l'evento (§8.6.2): al momento dell'evento; tra `ENCOUNTER_START` ed `ENCOUNTER_END`; se un boss della run è stato annullato; al turn-in o con un obiettivo avanzato da BOOSTED; con reputazione guadagnata da BOOSTED |
| `once` | boolean | no | Una tantum: chiave `ruleId:soggetto` in `oneTime`, `eventId` senza bucket |
| `lowLevel` | boolean | no | Si applica il divisore di §8.7 (le regole il cui valore dipende da `L`) |
| `family` | `"DUEL"` \| `"CRAFT"` \| `"TRADE"` \| `"COMMEND"` | no | Famiglia limitata di §8.2: attiva il DR sulla chiave `ruleId:soggetto` nella finestra |
| `window` | `"day"` \| `"week"` | con `family` | Finestra di DR e limiti; l'evento salva `c.dy`. Il giorno inizia alle 00:00 del calendario del realm, la settimana il lunedì (Q23) |
| `cap` | intero | no, solo con `family` | PP massimi della regola per finestra |
| `perKey` | intero | no, solo con `family` | Eventi contati per soggetto per finestra (es. 3 duelli per avversario al giorno) |
| `maxCount` | intero | no, solo con `family` | Eventi contati per regola per finestra (es. 10 avversari nuovi al giorno) |
| `counterpart` | boolean | no | L'evento ha una controparte `c.o`: se è in `myChars`, `why = "ALT"` (§8.5) |
| `status` | `"off"` | no | Regola presente ma spenta: 0 punti, `why = "OFF"` |
| `backfill` | boolean | no | Importabile dal backfill (§7.9); i suoi eventi valgono `Corroborated` (§11.2) |
| `witness` | boolean | no | Evento di gruppo, che gli altri possono confermare (§11.3): le 8 `DEL_*`. Aggiunto alla v1 da M4.6 senza cambiare `rv`: non tocca i punti |
| `sample` | tabella | no | Contesto d'esempio per `/azp sim` e per i test (il ruleset v1 ne ha uno per ogni regola) |
| `commend` | tabella | no, solo con `family = "COMMEND"` | Le regole delle Commendations ricevute di [SPEC-03 §7.5](SPEC-03-activity-catalog.md): `weekFull` (PP pieni per le prime N della settimana), `weekRate` (oltre), `donorFull` (a vita dallo stesso donatore), `donorRate` (oltre). Salvate nel ruleset v1, applicate dal tracker Diplomat/Steward (M5.1) |

**Versioni derivate.** Una versione nuova di solito nasce dalla precedente: `ns.Rulesets[2] = { rv = 2, base = 1, changes = { constants = { … }, rules = { DEL_BOSS = { points = … }, VAN_MIL_OBJ = { status = false }, X = false } } }`. In `changes.rules` una tabella si fonde sulla regola della base (un id nuovo è una regola nuova), `false` come valore di un campo non booleano lo toglie, `false` al posto della regola la toglie. `Domain/Ruleset.lua` la risolve al caricamento con `Ruleset.Derive` (SPEC-01 §9.7.11).

Le milestone successive possono aggiungere campi facoltativi (ad esempio i tassi massimi per categoria di §11.5 in `constants`, le regole speciali delle Commendations di §7.5) alzando `format` solo se un campo esistente cambia significato.

**Catena di calcolo** (`Scoring.EventPoints`, la forma esatta di §8.1). Per un evento `ev` con la sua regola:

1. Regola assente → 0, `why = "UNKNOWN_RULE"`; regola `off` → 0, `why = "OFF"`.
2. `raw = points(c)` in `pcall`; un errore o un risultato non numerico, negativo, infinito o `NaN` vale 0, `why = "BAD_POINTS"` (con un `Log.Warn`).
3. `ev.why` già deciso all'aggiunta (`BOOST:*`, `ALT`) → 0. Vince anche sui motivi dei passi 1 e 2: è una decisione che non si può riprendere, e un motivo scritto al suo posto la cancellerebbe ([#76](https://github.com/Finland6738/azeroth-prestige/issues/76)).
4. `lowLevel` e `c.pl − c.l ≥ LOW_LEVEL_GAP` → `raw / (c.pl − c.l)`.
5. Con `family`: `occorrenza` = 1 + gli eventi **contati** (`why` nil) della stessa chiave `ruleId:soggetto` con lo stesso indice di finestra (`c.dy`, o `WeekIndex(c.dy)`) e prima di `ev` in ordine `(t, id)`. Oltre `perKey`, o con `maxCount` eventi contati della regola nella finestra → 0, `why = "LIMIT"`. Altrimenti `× DR[min(occorrenza, 5)]`.
6. Con `cap`: `min(pp, cap − PP già contati della regola nella finestra)`; se il risultato è 0, `why = "CAP"`.
7. `pp = floor(pp)`.

Gli eventi annullati (`BOOST`, `ALT`, `OFF`, `BAD_POINTS`, `LIMIT`, `CAP`) non consumano DR né cap. La catena dipende solo dall'evento, dalla sua `rv` e dagli eventi precedenti della stessa finestra, tutti salvati: il ricalcolo dà sempre lo stesso risultato, in locale e nei peer.

`Ruleset.Validate` è usato da `Tests/test_ruleset.lua` e, nelle sole build di sviluppo (`Config.DEV`), al login sul ruleset registrato più nuovo, anche se è troppo rotto per essere usato: ogni problema è una riga di `Log.Warn` e nulla si ferma ([#129](https://github.com/Finland6738/azeroth-prestige/issues/129)). Rifiuta: `cat` o `boost` sconosciuti, o un `ruleId` che non inizia con la sua categoria; un campo sconosciuto o del tipo sbagliato; `points` che non è una funzione, o che non dà un numero ≥ 0 per il `sample`; `window`, `cap`, `perKey`, `maxCount` o `commend` senza `family`; `family` senza `window`; una famiglia fuori dall'elenco di §8.2, o una regola in una famiglia che §8.2 non le assegna (`Ruleset.FAMILIES`: `DUEL` = `VAN_DUEL_*`, `CRAFT` = `ART_CRAFT` e `ART_CRAFT_FOR_OTHER`, `TRADE` = `MER_*`, `COMMEND` = `DIP_COMMEND`, `DIP_MENTOR`, `STE_COMMEND`); `cap`, `perKey`, `maxCount` che non sono interi ≥ 1; costanti mancanti o fuori misura. Con il catalogo (gli id letti da [SPEC-03](SPEC-03-activity-catalog.md) dal test), anche un `ruleId` che non è nel catalogo e un id del catalogo che manca dal ruleset.

### 10.8 Ricalcolo, promozioni e digest (M1.8)

Chi fa che cosa, da S.6 ([SPEC-01 §9.7.13](SPEC-01-platform-architecture.md)): il ricalcolo è in `Domain/Ledger/Index.lua`, la catena e le finestre in `Windows.lua`, la compattazione di §10.3 in `Compaction.lua`, digest e riassunto in `Digest.lua`; `Ledger.lua` li chiama, salva ed emette gli eventi.

**Ricalcolo** (`Ledger:Recompute`, a ogni login dopo il caricamento e dopo `/azp sim clear`). Parte dai `pp` di `compact` (la categoria è il prefisso del `ruleId`) e percorre il ledger in ordine `(t, id)` con la catena di §10.7, ciascun evento con la sua `rv`:

1. un `id` già visto o una chiave una tantum già vista → l'evento va in `bad` (`"DUP"`, `"ONCE"`);
2. gli eventi con `t ≤ watermark + 8 giorni` (§10.3) tengono il `pp` e il `why` salvati: le loro finestre possono aver perso eventi nella compattazione, e ricalcolarli darebbe di più. **Anche un evento di cui questa versione non conosce il ruleset o la regola resta com'è** ([#76](https://github.com/Finland6738/azeroth-prestige/issues/76)): i suoi punti li ha dati una versione che la conosceva, e contano. Gli altri ricevono di nuovo `pp` e `why` dalla catena (un `pp` modificato a mano torna quello giusto);
3. ogni evento contato (`why` nil) entra nei contatori della sua finestra (occorrenze per soggetto, eventi e PP della regola);
4. una chiave una tantum che manca in `oneTime` si aggiunge (non se ne toglie mai una), salvo quella di un turn-in ripetibile (§10.5).

Per ogni categoria: se il totale è **più basso** del valore salvato, il valore salvato resta, con una riga di `Log.Warn` e la categoria in `Ledger.lowered` (`/azp debug`); altrimenti `points` prende il totale, con `POINTS_CHANGED`. Poi i `peak` salgono agli step dei punti, con `PROMOTION`. `LEDGER_RECOMPUTED` arriva solo se qualcosa è cambiato. In sola lettura il ricalcolo restituisce i totali e non scrive nulla. L'unica eccezione al "mai più bassi" è `Ledger:ClearSim` (Q22): toglie gli eventi `SIM`, libera le chiavi una tantum che avevano consumato e ricalcola con `allowLower`, così punti e `peak` tornano quelli di senza la simulazione. I `peak` veri non si ricavano dai soli punti: un personaggio della vecchia scala li ha più alti (§10.6). Per questo il primo evento `SIM` li mette da parte in `dev.peak`, e `ClearSim` rimette il più alto tra quelli e gli step dei punti veri (M4.5; prima li abbassava, e per gli altri giocatori quel calo sarebbe stato sospetto: C4 di [SPEC-05 §11.5](SPEC-05-ledger-trust.md)).

**Contatori in memoria**: gli `id` del ledger e i contatori delle finestre si costruiscono una volta al login, dal ricalcolo di `Ledger:Start`; in sola lettura, dove nulla si ricalcola, dai `pp` e `why` salvati, e il ledger è messo in ordine `(t, id)` solo nella copia in memoria ([#127](https://github.com/Finland6738/azeroth-prestige/issues/127)). Così dopo un `/reload` i doppioni restano scartati e DR e cap continuano dal punto in cui erano. Ogni contatore tiene anche gli eventi della sua finestra, in ordine. Un evento che viene dopo tutti quelli della sua finestra usa i contatori, **in qualunque punto del ledger finisca**: un evento nel futuro, che resta sempre l'ultimo, non rallenta nessuno ([#99](https://github.com/Finland6738/azeroth-prestige/issues/99)).

**Evento fuori ordine in una finestra** ([#84](https://github.com/Finland6738/azeroth-prestige/issues/84)): se nella sua finestra ci sono già eventi con `(t, id)` successivo, cambiano il loro DR, i limiti e il cap, e nient'altro nel ledger. Si ricalcolano solo loro, con lo stesso risultato di un ricalcolo completo (lo provano 300 eventi a caso, confrontati uno per uno); i totali per categoria stanno in memoria. `POINTS_CHANGED`, `PROMOTION` e `LEDGER_RECOMPUTED` arrivano come dopo un ricalcolo.

**Un evento fuori ordine può non dare punti: accettato** ([#98](https://github.com/Finland6738/azeroth-prestige/issues/98)). Nella finestra il primo in ordine `(t, id)` prende il valore pieno: una vendita precedente e più economica allo stesso compratore lo toglie a quella più cara, e il totale può scendere (55 PP; poi 5 + 41 = 46). I punti già guadagnati restano (55), quindi l'evento nuovo non aggiunge nulla, e la categoria compare in `Ledger.lowered` a ogni login. Non è un difetto del ledger: dare comunque i suoi punti all'evento renderebbe il totale diverso da quello che chiunque ricava dagli stessi eventi, e cambiare l'ordine del DR è una regola di §8.2. Oggi non succede: l'unica regola con finestra accesa è `ART_CRAFT`, registrata al momento del craft. Riguarda le vendite lette dalla posta (M5.3).

**Promozioni**: `PROMOTION(cat, fromStep, toStep, t)` una volta per la categoria che sale e una per il Global (`cat = "GP"`, soglie × 8), anche quando un evento fa saltare più step; `fromStep` è il `peak` di prima. La coda e la combinazione delle celebrazioni sono di M3 (Q4).

**Digest** (`Ledger:Digest()`, per la rete di M4; formato di M4.1, per blocchi di giorni, [#128](https://github.com/Finland6738/azeroth-prestige/issues/128)): dice se due profili vengono dallo stesso ledger, senza mandarlo.

- `n` = gli eventi del ledger (senza i `SIM`) più le chiavi di `compact`.
- **Un blocco per giorno UTC** degli eventi non `SIM`: `b = Hash.Fast` delle righe `"id:pp"` in ordine `(t, id)`, separate da `"\n"`. **Un blocco per `compact`**: lo stesso delle righe `"chiave:n:pp"` in ordine di chiave.
- `h = Hash.Short(…, 16)` delle righe `"giorno:quanti:b"` in ordine di giorno, con `b` in 8 cifre esadecimali, e per ultima `"c:quanti:b"` se `compact` non è vuoto.
- Un giorno che ha solo eventi `SIM` non compare.
- Il formato è quello di M4.1, ma da [#97](https://github.com/Finland6738/azeroth-prestige/issues/97) `compact` ha una sola riga per quest ripetibile, e da [#76](https://github.com/Finland6738/azeroth-prestige/issues/76) un evento di un ruleset sconosciuto entra con i suoi `pp` invece che con 0.
- Un evento nuovo rifà solo il blocco del suo giorno e la riga finale. La compattazione rifà `compact` e i giorni toccati, un ricalcolo i giorni in cui ha cambiato un `pp` o tolto un evento. I blocchi stanno in memoria: il primo digest dopo un login o un `/reload` li rifà tutti.
- **A pezzi** (M4.5): con la funzione `yield` di un lavoro di *Jobs* il digest si ferma ogni 100 righe, anche mentre ordina le chiavi di `compact`. Se intanto il ledger cambia ricomincia, e i blocchi già finiti restano. Il caso peggiore provato, 8 000 eventi e 10 000 chiavi, è di circa 0,2 s in 1 150 pezzi, fuori dal gioco.
- **Se i dati del personaggio vengono messi da parte mentre si legge** (§10.2.1), digest e riassunto ricominciano sulla tabella nuova: non rispondono mai con il ledger di prima.

**Riassunto** (`Ledger:Summary()`, M4.5, letto a pezzi allo stesso modo): ciò che il profilo di rete dice del ledger, **sempre senza gli eventi `SIM`**.

- `points`, `gp`: i punti salvati meno i PP degli eventi `SIM` (che stanno sempre nel ledger, mai in `compact`).
- `peak`: quelli salvati; se ci sono eventi `SIM`, il più alto tra `dev.peak` e lo step dei punti senza di loro, mai sopra quelli salvati.
- `covered`: i PP per categoria che eventi e `compact` spiegano. Se i punti li superano oltre la tolleranza di C8 si accende il bit di C7.
- `verified`: la parte di `covered` con fiducia 2 o più (M4.6, [SPEC-05 §11.4](SPEC-05-ledger-trust.md)). `confirmed`: gli ultimi 100 eventi con PP a livello 3, da cui nasce la sezione `W`.
- **Quando arriva un testimone** si rifà solo il riassunto (`Ledger:Confirm`): il digest non ne sa nulla e resta.
- `rules`: quante volte, quanti PP e quanti verificati (`pv`) per regola, con `compact`. `weeks`: PP per settimana degli eventi ancora nel ledger, senza gli importati, come nel Profilo. `recent`: gli ultimi 40 eventi con PP.

### 10.9 Export e import dei dati (piano E)

Deciso dal proprietario il 2027-01-02 ([D-67](SPEC-00-vision-scope.md)); **E.2 ed E.3 sono fatti**: il testo, `/azp export`, `/azp import`, `/azp import undo` e il segno; lo switch `backup` è acceso. Questa sezione è esatta dal passo E.1 ([piano](../roadmap/E-export-import.md)); dove E.2 o E.3 l'hanno corretta, lo dice. E.2 scrive il testo (§10.9.1–10.9.4), E.3 l'import (§10.9.5–10.9.9). I punti 🟡 sono in [Q51](SPEC-11-risks-open-questions.md); ognuno si cambia in un posto solo, detto accanto.

**In breve.** `/azp export` apre un riquadro con un testo JSON da copiare; `/azp import` ne apre uno in cui incollarlo, dice che cosa cambierebbe e aspetta un sì. Un addon non può scrivere né leggere file, e una riga di chat è troppo corta: per questo servono due riquadri.

| Pezzo | File | Passo |
| --- | --- | --- |
| Scrivere, controllare e leggere il testo; la forma dei campi | `Domain/Backup/Text.lua` (puro) | E.2 |
| Deflate e Base64 del gioco | `Core/Compat/Encoding.lua` | E.2 |
| Unire due storie | `Domain/Backup/Join.lua` (puro) | E.3 |
| Lo stato dell'addon, i rifiuti, il sì, il ritorno | `Domain/Backup/Backup.lua` | E.2 l'export, E.3 l'import |
| Mettere al loro posto i dati nuovi | `Core/Config/Character.lua` (`PutHistory`, `PutBack`), accanto a `SetAsideFormer` | E.3 |
| Il riquadro in cui si incolla e si risponde | `Core/AskBox.lua` | E.3 |

Tutto sta dietro lo switch `backup` ([SPEC-01 §9.9](SPEC-01-platform-architecture.md)).

#### 10.9.1 La forma del testo

Il testo è JSON valido, **scritto e letto da codice nostro**, non da `C_EncodingUtil.SerializeJSON` e `DeserializeJSON` ([ADR 0024](../adr/0024-the-export-text-is-written-by-our-own-code.md)). Del gioco si usano solo Deflate e Base64, e solo per i testi lunghi.

```text
{"format":"AzerothPrestige","v":1,"addon":"0.3.1","at":1798803600,"data":{…},"check":"a0cca449"}
```

| Campo | Tipo | Regola |
| --- | --- | --- |
| `format` | testo | Sempre `AzerothPrestige` |
| `v` | intero | Versione del formato, oggi 1. `format` e `v` restano i primi due in ogni formato futuro |
| `addon` | testo, ≤ 32 byte | Versione di chi ha scritto; solo per il log e l'anteprima |
| `at` | intero | Ora del server al momento dell'export, in secondi. In lettura: ≥ 0 e ≤ adesso + 86 400 |
| `data` | oggetto | §10.9.2 |
| `check` | 8 cifre esadecimali minuscole | §10.9.3. Sempre l'ultimo |

**Come si scrive**, perché gli stessi dati diano sempre lo stesso testo:

- Nessuno spazio, nessun a capo, nessun `null`. I campi della busta nell'ordine della tabella; dentro `data` le chiavi in ordine di byte, a ogni livello. In lettura l'ordine non conta.
- **Tabelle**: chiavi esattamente 1…n con n ≥ 1 → `[…]`; ogni altra, e ogni tabella **vuota**, → `{}`. In Lua una lista vuota e una mappa vuota sono la stessa cosa: si rileggono entrambe come tabella vuota.
- **Chiavi numeriche**: le loro cifre come testo (`"69":6`). In lettura una chiave fatta di sole cifre torna un numero. Oggi nessun campo esportato ne ha; la regola vale per quelli che verranno, e nessuna chiave di testo salvata è fatta di sole cifre.
- **Numeri**: interi sotto 2⁵³ con `%.0f` (`%d` in alcuni client si ferma a 32 bit); gli altri, e gli interi più grandi, con `%.17g` (**corretto in E.2**: un intero enorme scritto per esteso supererebbe i 32 caratteri che la lettura accetta), che si rilegge identico, togliendo all'esponente il `+` e gli zeri iniziali. NaN e infinito non si scrivono.
- **Testi**: i byte 0–32 e 127, `"`, `\` e `|` diventano `\u00xx`, con cifre minuscole; ogni altro byte resta com'è, quindi le lettere accentate restano leggibili. Lo spazio è scritto `\u0020` perché la lettura toglie tutti gli spazi; `|` perché il gioco lo usa per i colori.

**Come si legge**: prima si tolgono spazi, tabulazioni e a capo (`[ \t\r\n]`, non `%s`, che in alcuni client mangia byte delle lettere accentate), che un programma di posta può aggiungere. Poi la lettura è stretta: solo ciò che noi scriviamo. Si rifiutano `null`, ogni sequenza con `\` che noi non scriviamo, le chiavi ripetute, più di **8** livelli (tabelle una dentro l'altra, busta compresa), un numero oltre 32 caratteri o infinito, qualunque cosa dopo la fine. Un testo ostile dà un rifiuto, mai un errore: chi legge risponde `nil` e non solleva niente. **Non gira in `pcall`** (corretto in E.2): in Lua 5.1 un lavoro a fette non può cedere il passo da dentro un `pcall`. Un errore nostro lo prende il lavoro (`onError` di *Jobs*) e diventa `FAILED`.

**La forma compressa.** Se il JSON supera **30 000 byte** 🟡 (`Text.PLAIN_MAX`), nel riquadro va `AZP1:` seguito dal Base64 del Deflate dello stesso JSON. 1 è la versione del formato, `v`. Dentro la forma compressa non ci sono spazi da togliere: se ce ne sono, il codice di controllo non torna. 30 000 byte è il limite che il riquadro di `/azp debug` ha già; sono circa 180 eventi. Sotto, il testo si legge a occhio.

**Limiti in ingresso**: testo incollato ≤ 1 048 576 byte; JSON dopo l'apertura ≤ 4 194 304 byte. Il ledger più grande che l'addon può fare sta a metà di entrambi (§10.9.9). Limite dichiarato: `DecompressString` non si può fermare a metà, quindi un testo compresso fatto apposta può occupare per un momento fino a circa 100 MB nel client di chi lo incolla. Nessuno può mandarlo: lo si deve incollare da soli.

#### 10.9.2 I campi di `data`

Un campo sconosciuto si ignora e non si salva. Un campo noto con il tipo sbagliato, o uno obbligatorio che manca, rifiuta il testo (`DAMAGED`): mai un import a metà.

| Campo | Tipo e limiti | Obbl. | Da dove |
| --- | --- | --- | --- |
| `id` | 1–32 cifre esadecimali | sì | `id` del personaggio |
| `joined` | lista di al più 20 `id` | no | §10.9.6. Gli id delle altre storie già unite a questa |
| `charKey` | una delle forme di `Config.IsCharKey` | sì | `charKey` |
| `level` | intero ≥ 1 | sì | Il livello al momento dell'export (`Compat`) |
| `played` | intero ≥ 0, secondi | no | `played`; manca se il gioco non l'ha ancora dato |
| `createdAt` | intero, 0 ≤ x ≤ `at` | sì | `createdAt` |
| `rv` | intero ≥ 1 | sì | `rv` |
| `schema` | intero ≥ 2 | sì | `schema` |
| `points` | le 8 categorie, interi ≥ 0 | sì | `Ledger:Summary()`, quindi **senza** gli eventi `SIM` |
| `peak` | le 8 categorie e `GP`, interi 1…104 | sì | Come `points` |
| `ledger` | lista di eventi | sì | Il ledger senza gli eventi `SIM` |
| `compact` | mappa `ruleId:soggetto` → `n`, `pp`, `pv`, `t1`, `t2` | sì | `compact`. Interi ≥ 0, `t1 ≤ t2`; `pv` può mancare |
| `oneTime` | mappa `ruleId:soggetto` → momento | sì | `oneTime`, senza le chiavi che ha consumato un evento `SIM` |

**I dati nostri si mettono a posto prima di scriverli** (aggiunto in E.2). La riparazione al login accetta nei dati salvati qualcosa in più di ciò che il testo ammette; senza questo passo l'addon potrebbe scrivere un testo che poi rifiuta. Vale solo per i dati nostri: in lettura un campo sbagliato rifiuta il testo. Che cosa si fa: un evento che non passa `Config.ValidateEvent` resta fuori; un `src` sconosciuto si toglie; di `c` restano solo i valori piatti con una chiave di testo non fatta di sole cifre; di `w` le prime 5 chiavi valide; di `joined` gli ultimi 20 id validi; una riga di `compact` senza momenti o con frazioni prende interi con `t1 ≤ t2`; un momento sbagliato di `oneTime` diventa 0; una chiave di `compact` o `oneTime` senza `:` o oltre 129 byte resta fuori; `createdAt` non supera `at`. Se manca un campo obbligatorio che non si può mettere a posto l'export risponde `FAILED`.

**Un evento** ha i campi di §10.4 (`id`, `t`, `r`, `k`, `c`, `pp`, `rv`, `tl`, `w`, `why`, `src`) e passa `Config.ValidateEvent`. In più: `c` è piatto (numeri finiti, testi, booleani), `w` ha al più 5 chiavi di personaggio, `src` è assente o `"BF"`.

**Che cosa resta fuori** 🟡, campo per campo (il posto unico è l'elenco dei campi in `Text.lua`: ciò che non è nell'elenco non esce):

| Resta fuori | Perché |
| --- | --- |
| `guid` | Identifica il personaggio, non serve a ridare punti, e dopo uno spostamento è un altro |
| `settings`, tutto `AzerothPrestigeDB` (profili degli altri, altri personaggi) | Non sono storia di questo personaggio |
| `former`, `bad`, `dev`, eventi `SIM` | Altri personaggi, voci rovinate, prove |
| `boost` | Dura al più 24 ore |
| `trackers` (**corregge il quadro**, che li metteva dentro) | Le linee di base servono a regole una tantum, e `oneTime` basta a non contare due volte. Rimettere una linea di base vecchia sopra una nuova farebbe invece ricontare. Valgono quelle di adesso |
| `celebrationQueue`, `witness`, `witnessLog`, `profileVersion`, `profileHash` | Code e stato della rete; `witnessLog` dice con chi hanno giocato gli altri |
| `imported`, `before` | Il segno e il ritorno sono di questa copia dei dati, non del testo |

I nomi dei testimoni (`w`) **ci sono**: il riquadro dice, sopra il testo, che nomina chi ha confermato i tuoi eventi.

Chi aggiunge un campo salvato decide se entra in questo elenco. Un campo nuovo e facoltativo non cambia `v`: chi è più vecchio lo ignora.

#### 10.9.3 Il codice di controllo

`Hash.Fast` (`h = 5381`; per ogni byte `h = (h × 33 + byte) mod 4294967291`) di **tutto il testo che sta prima di** `,"check":"`, dopo aver tolto gli spazi. Si scrive in 8 cifre esadecimali, a due metà di 16 bit (`%04x%04x`).

Si calcola sul testo, non sui dati rimessi in ordine: l'ordine delle chiavi è nostro, quindi il motivo per riordinarli non c'è più (**corregge il quadro**). Così si controlla **prima** di leggere il JSON, e un testo rovinato non arriva alla lettura. Nella forma compressa si controlla il JSON aperto.

Trova un testo tagliato o modificato a mano. **Non è una prova**: il codice dell'addon è pubblico e chi lo legge può ricalcolarlo ([SPEC-05 §11.1](SPEC-05-ledger-trust.md)).

**Esempi, da usare come valori di prova.** A, un personaggio appena nato:

```text
{"format":"AzerothPrestige","v":1,"addon":"0.3.1","at":1798803600,"data":{"charKey":"Thrall-Stone-Forever","compact":{},"createdAt":1798800000,"id":"3f9a0c51d27be846","ledger":{},"level":1,"oneTime":{},"peak":{"ADV":1,"ART":1,"DEL":1,"DIP":1,"GP":1,"MER":1,"PAT":1,"STE":1,"VAN":1},"points":{"ADV":0,"ART":0,"DEL":0,"DIP":0,"MER":0,"PAT":0,"STE":0,"VAN":0},"rv":1,"schema":2},"check":"a0cca449"}
```

B, un nome accentato, una quest e un boss con un testimone. Con `"pp":45` cambiato in `"pp":46` il rifiuto è `CHANGED`; senza l'ultimo carattere è `CUT`:

```text
{"format":"AzerothPrestige","v":1,"addon":"0.3.1","at":1798803600,"data":{"charKey":"Niccolò-Stone-Forever","compact":{},"createdAt":1798800000,"id":"3f9a0c51d27be846","ledger":[{"c":{"gmx":30,"l":30,"pl":30},"id":"97c2094f691329c1","k":"q:812","pp":45,"r":"ADV_QUEST","rv":1,"t":1798801000,"tl":1},{"c":{"d":1,"g":5,"gmx":30,"l":30,"pl":30},"id":"52ee908649f32f40","k":"enc:1234","pp":30,"r":"DEL_BOSS","rv":1,"t":1798802000,"tl":3,"w":["Jaina-Mare-Forever"]}],"level":30,"oneTime":{"ADV_QUEST:q:812":1798801000},"peak":{"ADV":1,"ART":1,"DEL":1,"DIP":1,"GP":1,"MER":1,"PAT":1,"STE":1,"VAN":1},"played":183600,"points":{"ADV":45,"ART":0,"DEL":30,"DIP":0,"MER":0,"PAT":0,"STE":0,"VAN":0},"rv":1,"schema":2},"check":"e41d5ed9"}
```

C, solo per chi scrive e legge il JSON (non è un personaggio): da `{ s = 'a b|"\\è', list = {1, 2}, sparse = {[1] = true, [3] = false}, empty = {}, f = 12.34, neg = -0.5 }`, con `addon` = `dev` e `at` = 1:

```text
{"format":"AzerothPrestige","v":1,"addon":"dev","at":1,"data":{"empty":{},"f":12.34,"list":[1,2],"neg":-0.5,"s":"a\u0020b\u007c\u0022\u005cè","sparse":{"1":true,"3":false}},"check":"8734e4b1"}
```

Numeri: 0,5 → `0.5`; 0,1 → `0.10000000000000001`; 10⁻⁷ → `9.9999999999999995e-8`; 2⁴⁰ → `1099511627776`.

#### 10.9.4 Versioni

| Il testo ha | Che cosa succede |
| --- | --- |
| `v` (o il numero di `AZP<n>:`) più alto di quello che conosco | `NEWER_TEXT`. Si guarda **prima** del codice di controllo: un formato nuovo può calcolarlo in un altro modo |
| `v` più basso | Un formato nuovo tiene il lettore di quello vecchio. Oggi non ce n'è |
| `schema` più alto, o `rv` oltre `Ruleset.Current()` | `NEWER_TEXT`. Si guardano dopo il JSON e la busta e **prima** degli altri campi (chiarito in E.2): un testo più nuovo può avere campi che qui sembrano sbagliati |
| `schema` più basso | Le migrazioni di §10.6 (`Config.Migrate("char", …)`) sulla **copia**, prima del controllo dei campi. Chi scrive una migrazione la prova anche su un testo esportato |
| `schema` < 2 | `DAMAGED`: l'export nasce dopo lo schema 2 |
| `rv` più bassa | Va bene: ogni evento si conta con la sua `rv` (§10.7) |

#### 10.9.5 I rifiuti, nell'ordine dei controlli

Vale il primo che fallisce. Un rifiuto **non cambia nulla**, lascia il testo nel riquadro e non solleva mai un errore. Le chiavi dei messaggi sono `IMPORT_<CODICE>`; qui c'è il senso, le parole esatte si rifiniscono con la localizzazione. Ci sono tutte da E.3.

| # | Codice | Quando | enUS | itIT |
| --- | --- | --- | --- | --- |
| 1 | `READONLY` | Dati salvati da una versione più nuova (`Config`, sola lettura) | Your saved data comes from a newer version: update the addon first. | I dati salvati vengono da una versione più nuova: aggiorna prima l'addon. |
| 2 | `NOT_READY` | Chiave non nota, `Config.undecided`, ledger non ancora ricalcolato, livello non noto | The game has not told who you are yet. Try again in a moment. | Il gioco non ha ancora detto chi sei. Riprova tra un momento. |
| 3 | `COMBAT` | In combattimento | Not during a fight. | Non durante un combattimento. |
| 4 | `SIMULATED` | Ci sono eventi `SIM` (solo build di sviluppo) | Remove the simulated events first. | Togli prima gli eventi simulati. |
| 5 | `EMPTY` | Nulla, o solo spazi | Paste the text of an export first. | Incolla prima il testo di un export. |
| 6 | `TOO_LONG` | Oltre i limiti di §10.9.1, prima o dopo l'apertura | This text is too long to be an export. | Questo testo è troppo lungo per essere un export. |
| 7 | `NOT_OURS` | Non comincia con `{"format":"AzerothPrestige","v":` e un numero, né con `AZP<n>:`; oppure `v` è 0, o il testo compresso si apre e dentro c'è altro | This is not an export of Azeroth Prestige. | Questo non è un export di Azeroth Prestige. |
| 8 | `NEWER_TEXT` | §10.9.4 | This text comes from a newer version: update the addon. | Questo testo viene da una versione più nuova: aggiorna l'addon. |
| 9 | `NO_TOOLS` | Testo compresso, e il client non ha le funzioni per aprirlo | This game client cannot open a compressed text. | Questo client non può aprire un testo compresso. |
| 10 | `CUT` | Base64 o Deflate non si aprono, o in fondo non c'è `,"check":"xxxxxxxx"}` | The text is incomplete: copy it again, whole. | Il testo è incompleto: copialo di nuovo, tutto. |
| 11 | `CHANGED` | Il codice di controllo non torna | The text was changed after the export. | Il testo è stato modificato dopo l'export. |
| 12 | `DAMAGED` | Codice giusto, ma JSON o campi sbagliati. Il log dice quale campo, mai il valore | The text does not hold valid data. | Il testo non contiene dati validi. |
| 13 | `NEWER_TEXT` | `schema` o `rv` (§10.9.4) | come 8 | come 8 |
| 14 | `OTHER_CHAR` | Un'altra storia (§10.9.6) e un'altra chiave | This text belongs to another character. | Questo testo è di un altro personaggio. |
| 15 | `FORMER` | Un'altra storia, e il testo è di un personaggio in `former` | This text belongs to a deleted character with the same name. | Questo testo è di un personaggio cancellato con lo stesso nome. |
| 16 | `NOT_READY` | Un'altra storia, il testo ha `played` e quello di adesso non è ancora noto | come 2 | come 2 |
| 17 | `NEW_CHAR` | Un'altra storia, e il personaggio ha meno livello o meno tempo giocato del testo | This character is younger than the one of the text. | Questo personaggio è più giovane di quello del testo. |
| 18 | `IMPLAUSIBLE` | I controlli C1–C3 e C7–C10 di [SPEC-05 §11.5](SPEC-05-ledger-trust.md) sui dati del testo | The numbers of this text cannot be true. | I numeri di questo testo non possono essere veri. |
| 19 | `NOTHING` | Non c'è nulla da aggiungere (§10.9.6) | You already have everything in this text. | Hai già tutto ciò che c'è in questo testo. |
| 20 | `FAILED` | Un errore nostro, preso da `onError` del lavoro a fette, o da `pcall` al momento del sì | Something went wrong. Nothing was changed. | Qualcosa è andato storto. Non è cambiato nulla. |

- Fuori dall'elenco: `NOTHING_TO_UNDO` (§10.9.7: "There is no import to undo." / "Non c'è un import da annullare.") e `NO_BOX`, se il gioco non dà il riquadro ("The window cannot be opened." / "Non si può aprire la finestra.").
- L'**export** può rispondere solo `NOT_READY`, `COMBAT`, `NO_BOX` e, **corretto in E.2**, `FAILED`: un errore nostro, o dati in sola lettura rimasti a uno `schema` < 2 dopo una migrazione non riuscita, che nessun testo può avere. Se il testo è lungo e il client non ha le funzioni per comprimerlo, mostra il JSON intero. In sola lettura l'export è permesso; senza un `id` resta `NOT_READY`.
- **`IMPLAUSIBLE`**: i controlli sono quelli di un profilo da solo, sugli stessi numeri che il personaggio manderebbe (`Digest.Summary` dei dati del testo, `Plausibility.OfHead` e `OfSections`). Il calcolo del bit "punti non coperti", oggi dentro `Network/Sync/Profile.lua`, passa in `Plausibility` perché lo usino entrambi. C4–C6 confrontano due versioni e qui non servono.
- **Aggiunto in E.3.** Prima dei controlli il ledger del testo si **ricalcola** (`Join.Recount`): i `pp` scritti a mano in un evento non spiegano punti. Per questo C1 non può fallire su un testo (il Global lo calcoliamo noi), e C8 lo ferma sempre prima C7. `IMPLAUSIBLE` dipende dal solo testo, quindi non si rifà al momento del sì.
- **Aggiunto in E.3.** Se il testo non aggiunge nulla ma ha eventi troppo vecchi per entrare, il messaggio di `NOTHING` dice anche quanti sono.

#### 10.9.6 Di chi è il testo, e come si uniscono due storie

**Un `id` è una storia.** Chi perde i dati riceve un id nuovo al login seguente (§10.2.1), quindi ha due storie: quella del testo e quella cominciata dopo. Unite, resta l'id del testo e quello perso va in `joined`, perché la stessa storia non si aggiunga due volte.

| Il testo è | Quando | Chi fa da base |
| --- | --- | --- |
| **la stessa storia** | `text.id` è il mio `id`, oppure il mio `id` è in `text.joined`, oppure chiave e `createdAt` sono uguali (**E.3**: un file di prima degli id ne ha ricevuto un altro quando è tornato) | Quella con l'evento compattato più recente (*watermark*, §10.3; nessuno = −1). A parità il testo, se contiene una storia che io non ho; altrimenti i dati di adesso. Il testo fa da base **solo se** non si perde nulla, qui sotto |
| **una storia già unita** | `text.id` è nel mio `joined`, oppure i due `joined` hanno un id in comune (**E.3**) | Sempre i dati di adesso |
| **un'altra storia** | negli altri casi | Il testo, dopo i controlli qui sotto |

**Quando il testo della stessa storia può fare da base (corretto in E.3).** Con due computer ognuno può avere compattato eventi che l'altro non ha mai visto, e quelli di chi non fa da base si perdono. La regola del solo *watermark* poteva quindi lasciare punti che nessun evento spiega, e C7 avrebbe segnato un giocatore onesto. Ora si provano le due unioni, e il testo fa da base solo se spiega tutti i punti di adesso e non meno di quanto spieghi l'altra; altrimenti la base sono i dati di adesso.

La stessa storia si accetta anche con un'altra chiave: il personaggio si è spostato o ha cambiato nome (D-66). Un'altra storia passa solo se, in ordine:

1. la chiave è la stessa (`OTHER_CHAR`);
2. `text.id` non è l'id di una voce di `former`, e il testo non è più vecchio di quando una voce è stata messa da parte, `text.at > former[i].at` (`FORMER`, D-65);
3. il livello non è più basso di quello del testo, e il tempo giocato più 120 secondi non è più basso (`NEW_CHAR`). Senza `played` nel testo decide il solo livello.

Non si chiede che i dati di adesso siano vuoti: chi se ne accorge dopo due mesi riprende lo stesso la storia vecchia, e tiene quella nuova. Limite dichiarato: un personaggio ricreato, senza più i dati del vecchio, che supera livello e tempo giocato del testo non si distingue da uno che li ha persi.

**L'unione** è una funzione pura, `Join(adesso, testo)`, che lavora su copie. Ha due esiti: **ripristino** se la base è il testo, **aggiunta** se la base sono i dati di adesso. L'*altra* è la storia che non fa da base. *Chiave una tantum* = `ruleId:soggetto` di una regola `once`. **Aggiunto in E.3**: `ADV_QUEST` e `ADV_QUEST_ELITE`, `ART_RECIPE` e `ART_RECIPE_RARE` sono la stessa cosa sotto due nomi (chi registra l'una non registra mai l'altra, §7), e due storie possono avere scelto diversamente: qui hanno **una chiave sola** (`Join.TWINS`).

1. Si parte da una copia di `ledger`, `compact` e `oneTime` della base.
2. Ogni evento dell'altra, in ordine `(t, id)`:
   - **c'è già** se la base ha lo stesso `id`, o se la sua chiave una tantum è nel `ledger` o in `oneTime` della base: non si aggiunge. Solo in un ripristino, se vale **più PP** di quello della base, la base prende il valore più alto: l'evento si sostituisce tenendo l'`id` della base, oppure sale il `pp` della riga di `compact`. **Aggiunto in E.3**: una chiave consumata di cui la base non ha né l'evento né la riga vale 0, quindi in un ripristino l'evento dell'altra entra;
   - **è troppo vecchio** se non è un'altra storia e `t ≤` watermark della base: di solito è già dentro `compact`, e aggiungerlo lo conterebbe due volte. Si conta come "vecchio" e non si aggiunge. Fa eccezione un evento una tantum del backfill (`src = "BF"`, regola con `backfill`), che la sua chiave protegge già;
   - altrimenti **si aggiunge**.
3. Solo con un'altra storia, anche le righe di `compact` dell'altra: quelle ripetibili si sommano (`n`, `pp`, `pv`; `t1` il minore, `t2` il maggiore); di quelle una tantum resta la più alta in `pp`, e se vince su un evento del `ledger` lo sostituisce.
4. `oneTime`: in un ripristino l'unione, con il momento più vecchio; in un'aggiunta quelle di adesso più quelle degli eventi aggiunti.
5. Si ordina e si ricalcola con `Index.Recount` (§10.8), sempre sulle copie: danno i punti dell'anteprima.

*Perché il valore più alto*: dopo una perdita l'import della prima installazione rifà le quest del passato a punti pieni, anche quelle che la storia vera aveva diviso o annullato per boost. Senza questa regola i punti di adesso, che non possono scendere, supererebbero quelli che il ledger spiega, e C7 segnerebbe un giocatore onesto.

**Che cosa si scrive dopo il sì.** Una tabella nuova, messa al posto della vecchia con **una sola assegnazione** (come `SetAsideFormer`): o c'è tutto, o nulla è cambiato.

| Campo | Ripristino | Aggiunta |
| --- | --- | --- |
| `id` | del testo | di adesso |
| `createdAt` | il più vecchio dei due (**corretto in E.3**: la storia unita comincia dove comincia la prima) | uguale |
| `joined` | i due elenchi più l'id che si perde, senza l'id che resta e senza doppioni; gli ultimi 20 | uguale |
| `rv` | la più alta | la più alta |
| `ledger`, `compact`, `oneTime` | dall'unione | dall'unione |
| `points` | per categoria il più alto tra adesso e testo; poi il ricalcolo, che può solo alzarli | di adesso; poi il ricalcolo |
| `peak` (con `GP`) | per voce il più alto tra adesso, testo e lo step dei punti nuovi: ciò che torna **non si festeggia**, e nemmeno ciò che le due storie raggiungono insieme (**corretto in E.3**) | di adesso, alzato in silenzio fino a dove era già il testo: là si era già festeggiato. Una promozione sopra i due si festeggia |
| `celebrationQueue` | le promozioni in attesa si tagliano: resta solo ciò che è sopra i picchi del testo (**aggiunto in E.3**) | uguale |
| `imported` | §10.9.8 | §10.9.8 |
| `before` | §10.9.7 | §10.9.7 |
| ogni altro (`charKey`, `guid`, `played`, `settings`, `boost`, `trackers`, `bad`, `former`, `witness`, `witnessLog`, `profileVersion`, …) | di adesso | di adesso |

L'ordine, al sì:

1. si rifanno i controlli 1–4, 14–17 e 19 e l'unione **sui dati di quel momento**: tra l'anteprima e il sì può essere arrivato un evento;
2. si prepara la tabella nuova e la si mette al suo posto (`Config:PutHistory`);
3. `Ledger:Recompute{ always = true }`, che manda sempre `LEDGER_RECOMPUTED`;
4. `CHARACTER_REGISTERED(chiave, true)`: tracker, rete e coda delle celebrazioni riguardano i dati, come dopo `SetAsideFormer`. Una celebrazione che si sta mostrando finisce lì.

**Se qualcosa va storto (aggiunto in E.3).** Un errore prima del passo 2 non cambia nulla. Uno nel ricalcolo del passo 3 rimette al suo posto la **tabella vecchia**, la stessa, e la ricalcola: si risponde `FAILED`, ed è vero che non è cambiato nulla. Uno dopo (chi ascolta, la compattazione) va nel log e lascia i dati nuovi, che sono già completi. Un `/reload`, un logout o il riquadro chiuso tra l'anteprima e il sì non lasciano niente: il testo letto sta solo in memoria.

I passi 1–4 stanno in un solo frame. L'**anteprima** dice: di chi è il testo e di quando; i punti di adesso e quelli dopo, per categoria e Global; quanti eventi si aggiungono; quanti sono troppo vecchi e non entrano, se ce ne sono; che gli altri vedranno i punti come importati; che si può annullare per 7 giorni.

**Garanzie.** I punti non scendono mai. Lo stesso testo due volte dà `NOTHING`: la base sono i dati di adesso e non c'è nulla da aggiungere. In quel caso non si scrive niente, nemmeno il segno.

**Limiti dichiarati.**

- Chi ha ancora i dati e importa un testo della stessa storia più vecchio dell'ultima compattazione non riceve gli eventi vecchi. È ciò che serve nel caso normale; ma se un mese fa si è rimesso a posto un file vecchio, gli eventi persi si recuperano solo finché non si compatta (circa 30 giorni). L'anteprima dice quanti sono.
- Due computer usati a turno con lo stesso personaggio si uniscono con un export e un import, nei due versi, entro lo stesso tempo. Se tutti e due hanno già compattato eventi diversi, quelli compattati dal lato che non fa da base non entrano.
- **Chi ha perso i dati e nel frattempo ha cambiato nome o reame** riceve `OTHER_CHAR` (E.3): l'id della storia persa non c'è più, la chiave è un'altra, e nulla dice che è lo stesso giocatore. Accettarlo vorrebbe dire accettare il testo di chiunque.

#### 10.9.7 Tornare indietro

`/azp import undo` rimette i dati di prima, dopo un'anteprima e un sì.

- **Dove**: `before = { at, id, createdAt, joined, rv, points, peak, ledger, compact, oneTime, imported }` in `AzerothPrestigeCharDB`. `at` è il momento dell'import. Opzionale, senza default: nessun nuovo schema.
- **Una copia sola**: un altro import la sostituisce. `NOTHING` e i rifiuti non la toccano.
- **Per 7 giorni** 🟡 (`Backup.KEEP_BEFORE`), poi si toglie al primo login. Sette perché gli eventi degli ultimi 8 giorni non si compattano mai (§10.3): quelli fatti dopo l'import sono ancora tutti nel `ledger`.
- **Peso**: quanto i dati di prima, quindi per una settimana il file del personaggio può raddoppiare. Dopo una perdita di dati è quasi niente.
- **Come**: la base è `before`, l'altra sono gli eventi di adesso con `t ≥ before.at`, **oppure** più recenti del testo, `t > imported.t` (**corretto in E.3**: un evento si può scrivere poco dopo il suo `t`); si uniscono con i passi 1, 2, 4 e 5 come un'aggiunta. `id`, `createdAt`, `joined`, `imported` tornano quelli di prima e `before` si toglie. Se dopo l'import non è successo nulla, i campi di `before` tornano **identici**. È l'unico caso in cui i punti scendono, e l'anteprima lo dice.
- Si rifiuta con `READONLY`, `NOT_READY`, `COMBAT`, `SIMULATED`, `NOTHING_TO_UNDO`, `FAILED`.
- **Aggiunto in E.3.** Dopo un altro import si torna solo a prima dell'ultimo, e l'anteprima di quell'import lo dice. Una compattazione o il segno già spento non cambiano nulla. Non si festeggia niente, e la coda delle celebrazioni si taglia ai picchi di prima. `trackers.bf.done` si toglie, così l'import del passato riguarda ciò che nel frattempo non aveva contato perché c'era già nel testo; ciò che c'è non si conta due volte. Limite dichiarato: una cosa una tantum **dal vivo**, rifiutata dopo l'import perché c'era nel testo, dopo il ritorno non c'è più.
- Un personaggio messo in `former` ci va senza `before`. Una migrazione futura di `ledger` o `compact` migra anche `before`.

#### 10.9.8 Il segno "importato"

I punti importati **contano** nel rank. Il personaggio ricorda che ha importato, e gli altri lo vedono.

- **Che cosa si salva**: `imported = { at, t, points }`. `at` = quando si è importato, `t` = `at` del testo, `points` = gli 8 punti del testo. Opzionale. Un altro import tiene, per categoria, i punti più alti, e il `t` e l'`at` più recenti.
- **Quando si accende**: a ogni import che cambia qualcosa, cioè mai con `NOTHING`.
- **Quando si spegne**: con le conferme del passo E.5, o tornando a dati di prima che non l'avevano. Non scade da solo.
- **Come viaggia**: il bit **8** di `fl` in `HEL` e `PRF` ([SPEC-06 §12.2.1](SPEC-06-network-protocol.md)), `Codec.FLAG_IMPORTED`. I client più vecchi lo ignorano, lo tengono nel numero e `h` lo copre: il protocollo non cambia versione. Nessun controllo di §11.5 lo usa. Un import o un ritorno non mandano un annuncio in più: gli altri li vedono con quello periodico, entro circa 15 minuti. Nel profilo di un altro giocatore si legge una frase, "They imported their data from a text." / "Ha importato i suoi dati da un testo." (E.4 la disegna).
- **I testimoni** 🟡: finché c'è il segno, un evento `tl = 3` con `t ≤ imported.t` vale come senza testimoni e i `pv` di `compact` non contano, perché chiunque potrebbe scriverli. Sono `Attestation.Level` e, per `compact`, `Attestation.CountsCompacted` (E.3); gli eventi non si toccano, e spento il segno tutto torna come prima.
- **Che cosa basta a E.5**: chi riceve la domanda confronta `cr` (`createdAt`) e i punti per categoria con ciò che aveva salvato **prima** dell'import (`imported.at`). Ci sono tutti. Il messaggio e il numero di conferme 🟡 li scrive E.5.

Chi non è mai stato visto da nessuno tiene il segno, e i suoi punti contano lo stesso. Limiti dichiarati: un client modificato può non mettere il segno, come può dichiarare punti falsi; un'aggiunta molto grande, o un ritorno indietro, a parità di `cr` può far scattare C4 o C5 per 7 giorni da chi aveva visto il profilo di prima. **Provato in E.3** con l'archivio vero di un altro giocatore: chi perde i dati, gioca ancora un po', li riprende, torna indietro e li riprende di nuovo non è mai segnato, sia che l'altro lo avesse visto prima della perdita, dopo, tutte e due le volte o mai. Dopo la perdita `cr` è un altro, e con un altro `cr` non si confronta nulla; l'eccezione è un testo molto più vecchio della perdita, con lo stesso `cr` e oltre la tolleranza di C4 in meno.

#### 10.9.9 Misure

Fuori dal gioco (Lua 5.1, ledger inventati, 2027-01-02). Byte del testo e millisecondi; "aprire" comprende Base64.

| Ledger (eventi / righe di `compact` / `oneTime`) | JSON | Compresso in Base64 | Scrivere | Comprimere | Aprire e controllare | Leggere |
| --- | --- | --- | --- | --- | --- | --- |
| piccolo, 60 / 0 / 50 | 9 687 | 3 284 | 4 | < 1 | < 1 | 2 |
| un mese, 400 / 100 / 500 | 77 597 | 21 304 | 37 | 2 | 1 | 17 |
| normale, 1 500 / 855 / 1 800 | 323 447 | 81 228 | 112 | 9 | 5 | 72 |
| pieno, 5 000 / 3 452 / 7 000 | 1 154 342 | 278 400 | 488 | 31 | 17 | 359 |
| estremo, 8 000 / 8 100 / 12 000 | 2 071 884 | 464 968 | 960 | 78 | 48 | 505 |

- Scrivere, calcolare il codice e leggere girano a fette (*Jobs* di azeroth-lib, al più 4 ms per frame): un ledger pieno prende un paio di secondi, con una riga "Preparing the text…" nel riquadro. Comprimere e aprire sono una chiamata sola del gioco.
- Il sì, con un ledger pieno, prende circa 120 ms in un frame (copia 45, ricalcolo 32, riepilogo 42): era la stima di E.1. **Misurato in E.3** sul codice vero, nel client finto dei test, dove ricalcolo e riepilogo da soli costano 320 ms, cioè circa 4 volte quella stima: l'unione aggiunge 450 ms in un ripristino, 570 in un'aggiunta, 1 150 nel caso raro in cui si provano le due basi. In proporzione il sì costa quindi da 2,5 a 4,5 volte un ricalcolo. L'anteprima fa la stessa unione, in un altro frame. Quanto si ferma il gioco vero lo dice la [checklist](../checklists/E.md), passo 11.
- Il file salvato di un ledger pieno è circa 1,6 MB; con `before` fino al doppio.

**Solo il client può dire** 🔍: se un testo di 280 000 caratteri si copia e si incolla intero, e quanto ci mette; se `CompressString` e `EncodeBase64` danno Deflate e Base64 normali (azeroth-lib li ha visti funzionare con un client, 2026-12-27); quanto durano davvero scrittura e sì. Se l'incolla taglia, il rifiuto è `CUT` e non si perde nulla.

#### 10.9.10 I riquadri e i comandi

| Comando | Che cosa fa |
| --- | --- |
| `/azp export` | Il riquadro da copiare che c'è già (`Diag.Open`, che a differenza di `ShowText` non passa alla chat), con sopra la riga sui nomi dei testimoni. Dietro `backup` |
| `/azp export content` · `cancel` | Restano come oggi: solo nelle build di sviluppo, anche con `backup` spento |
| `/azp import` | Un riquadro uguale, in cui si può scrivere, con **Controlla** e **Annulla**; poi l'anteprima con **Importa** e **Annulla**. Ripetuto, ricomincia da un riquadro vuoto. Dietro `backup` |
| `/azp import undo` | §10.9.7: l'anteprima con **Togli l'import** e **Annulla**. Ogni altra parola dopo `import` risponde con l'uso |

**Che cosa succede se qualcosa cambia mentre il testo si prepara** (aggiunto in E.2). Un ledger pieno chiede un paio di secondi, e intanto si gioca. Il testo è sempre la fotografia di **un solo momento**:

| Mentre si prepara | Che cosa succede |
| --- | --- |
| arriva un evento, un testimone, un ricalcolo, una compattazione | Ciò che esce si copia in **un solo frame**, subito dopo `Ledger:Summary`, che riparte da sé se il ledger cambia: punti, picchi, `ledger`, `compact` e `oneTime` sono dello stesso momento, che è anche `at`. Ciò che arriva prima della copia c'è tutto, ciò che arriva dopo non c'è. La copia di un ledger pieno costa circa 45 ms, una volta |
| i dati passano in `former` (`SetAsideFormer`) | Il testo sarebbe del personaggio cancellato: si ricomincia con quello di adesso. Se non si sa più di chi sono i dati, il riquadro si chiude e la risposta è `NOT_READY` |
| comincia un combattimento | Il lavoro si ferma e riprende da solo alla fine; il riquadro resta aperto. Un altro `/azp export` intanto risponde `COMBAT` e non tocca quello cominciato |
| il giocatore chiude il riquadro, o lo prende un altro testo (`/azp debug`) | Il lavoro si annulla, niente si riapre e la chat non dice nulla. Nascondere tutta l'interfaccia (Alt+Z) non è chiudere |
| si ripete `/azp export` | Non cambia niente: il riquadro è già lì, e il testo è uno solo. Quando è pronto, un altro comando ne prepara uno nuovo |

**Il riquadro dell'import** (`Core/AskBox.lua`, aggiunto in E.3). Il testo si legge solo quando si preme **Controlla**: nessun lavoro a ogni carattere, nemmeno con un incolla lunghissimo, e se il riquadro perde il fuoco non succede nulla. Più righe e spazi aggiunti da una mail si accettano (§10.9.3). Il controllo gira a fette; un combattimento lo ferma fino alla fine, chiudere il riquadro lo annulla e toglie il testo dalla memoria. L'anteprima è testo che non si può cambiare.

I riquadri sono semplici come quello di `/azp debug`: le pagine con il kit sono del passo E.4. Il testo incollato non si salva e non va nel log.

#### 10.9.11 Casi di prova

**E.2**, `Tests/test_backup_text.lua`, salvo dove detto:

| # | Caso |
| --- | --- |
| T1 | `text: example A`, `text: example B`, `text: example C`: testo e codice identici a §10.9.3 |
| T2 | `text: numbers`: i valori di §10.9.3, e ogni numero scritto si rilegge uguale |
| T3 | `text: round trip`: un ledger con eventi annullati, divisi, `BF`, testimoni, nomi accentati, `compact` e `oneTime` torna uguale |
| T4 | `text: empty, sparse and number-keyed tables` |
| T5 | `text: the same data give the same text`, con le tabelle riempite in un altro ordine |
| T6 | `text: keys in another order are read`, con il codice ricalcolato |
| T7 | `text: spaces and new lines added by mail`, anche accanto a una lettera accentata |
| T8 | `text: simulated events, their points and their keys stay out` |
| T9 | `text: nothing that is left out is in the text`: un personaggio con **ogni** campo salvato pieno di un valore riconoscibile; nel testo ci sono solo quelli di §10.9.2 |
| T10 | `text: plain up to 30,000 bytes, compressed above`, sui due lati del limite; le due forme danno gli stessi dati |
| T11 | `refused: EMPTY`, `refused: TOO_LONG` (incollato, e dopo l'apertura), `refused: NOT_OURS` (un altro JSON, una frase, un testo di un altro addon) |
| T12 | `refused: NEWER_TEXT by format`, `… by prefix`, `… by schema`, `… by ruleset`, `newer format wins over a wrong check code` |
| T13 | `refused: NO_TOOLS`; `export: without the tools the plain text is shown` |
| T14 | `refused: CUT at every length`: B tagliato a ogni carattere non passa mai, e non solleva errori; `refused: CUT, compressed` |
| T15 | `refused: CHANGED`, una cifra, un nome, due cifre scambiate |
| T16 | `refused: DAMAGED`, con il codice ricalcolato: ogni campo obbligatorio tolto, ogni campo di un altro tipo, oltre i limiti, chiave ripetuta, `null`, 9 livelli, 200 000 `[`, `1e999`, testo dopo la fine, `createdAt` dopo `at`, `at` nel futuro, `src` sconosciuto |
| T17 | `unknown fields are dropped` |
| T18 | `an older schema is migrated on the copy`, con una migrazione finta |
| T19 | `export: NOT_READY`, `COMBAT`, `NO_BOX`; `export: read-only data can be exported`; `export: in slices` (`Tests/test_backup_export.lua`) |
| T20 | `commands: export with the switch off, on, and in a development build`; `features: backup`; `compat: encoding functions missing or raising` (nei file che ci sono già) |

**E.3**. L'unione da sola è in `Tests/test_backup_join.lua` (*join*), i comandi veri in `Tests/test_backup_import.lua` (*import*):

| # | Caso | File |
| --- | --- | --- |
| I1 | `lost data: points, peaks, history and id come back`, e C7 non scatta | join |
| I2 | `lost data: what was earned since is kept`, con il backfill rifatto sopra quest divise e annullate | join |
| I3 | `lost data, seen after two months`: anche le righe di `compact` nuove restano | join |
| I4 | `the same text twice: NOTHING`, e né segno né `before` cambiano; ogni import di *join* riprova lo stesso testo | import, join |
| I5 | `two joined histories are never added twice`, in ogni ordine dei testi; `two histories that share a third one do not add it twice` | join |
| I6 | `merge: only the missing recent events`; `merge: a promotion is celebrated` | join, import |
| I7 | `merge: old events are counted and left out`; `merge: an old backfill event is taken` | join |
| I8 | `an old file put back: the text is the base`; `two computers that compacted different events` | join |
| I9 | `restore: nothing is celebrated, and what waited does not come again`; `… the highest ranks that come back …`; `a celebration that plays when the data changes ends there` | import |
| I10 | `same id, another key: accepted` | import |
| I11 | `refused: READONLY, NOT_READY, COMBAT, SIMULATED`, al comando, al controllo e al sì | import |
| I12 | `refused: OTHER_CHAR`; `FORMER by id, and by time`; `NEW_CHAR by level and by time played`, con i 120 secondi e senza il tempo giocato | import |
| I13 | `refused: IMPLAUSIBLE, one for each check`: C2, C3, C7, C9, C10 e i `pp` scritti a mano, con il codice ricalcolato (C1 e C8: §10.9.5) | import |
| I14 | `refused: FAILED changes nothing`: un errore in ogni passo prima dell'assegnazione; `an error in the recount … puts the old data back`; `a listener that breaks … leaves the new data whole` | import |
| I15 | Ogni rifiuto lascia i dati come erano: la funzione `refusal` li confronta campo per campo | import |
| I16 | `points never go down`, su 200 coppie di storie a caso con seme fisso | join |
| I17 | `an event between the preview and the yes is kept` | import |
| I18 | `trackers, settings, boost, former and bad are those of now`; `no tracker counts again after an import, nor after the way back`, con la finestra aperta e la rete accesa | import |
| I19 | `undo`: `the data of before, field by field`, `what was earned since is kept`, `one copy`, `the import of the past looks again at what it left because the text had it`, `after a compaction, and after the mark was taken off`, `gone after 7 days`, `is refused as an import is` | import, join |
| I20 | `mark`: `on after an import that changed something, and undo takes it off`; `two imports keep the higher points` | import |
| I21 | `mark: witnessed events do not count while it is on`, e tornano quando si spegne | import |
| I22 | `the mark "imported"`: il bit 8 in `HEL` e `PRF`, un client più vecchio; `one who lost the data and puts it back is not flagged`, con due client; la frase nel profilo | `test_codec.lua`, `test_sync.lua`, `test_privacy_settings.lua` |
| I23 | `damaged before, imported or joined: set aside in bad`; `a character put in former goes without before` | import |
| I24 | `NO_BOX`; `the text is neither saved nor logged`; il riquadro: più righe, senza fuoco, testo lunghissimo, chiuso a metà, `/reload` e logout prima del sì | import |

**Nella prova unica in gioco, alla fine** ([checklist](../checklists/E.md)): esportare un personaggio vero e copiare tutto in un file; uscire, spostare il file salvato a gioco chiuso, rientrare, importare: `/azp stats` uguale a prima. Importare di nuovo: "hai già tutto". Togliere un carattere: rifiutato. Annullare. Lo stesso con il ledger più lungo che c'è, guardando se il gioco si ferma.
