# SPEC-02: Progressione e regole di punteggio

> Parte della [specifica di Azeroth Prestige](README.md). Nata dal documento unico v0.4 del 2026-11-26, diviso in file nel bootstrap: la numerazione delle sezioni (§) è quella del documento originale, così i rimandi restano validi in tutti i file. Legenda: ✅ confermato dal proprietario · 🟡 proposta valida fino a diversa decisione ([SPEC-11](SPEC-11-risks-open-questions.md)) · 🔍 da verificare in M0.

## 6. Modello di progressione

### 6.1 Entità

- ✅ **Per personaggio.** I PP non si sommano tra personaggi dello stesso account.
- ✅ Una vista *Account Summary* mostra i personaggi dell'utente, senza unirne i punti. Di default è **solo locale**.
- ✅ **Collegamento pubblico degli alt, opt-in.** Il giocatore può pubblicare l'elenco dei propri personaggi collegati ("Altri personaggi: X, Y"). È disattivato di default e ogni personaggio va abilitato singolarmente. Il collegamento viaggia nel profilo (`alts`) solo se attivo, e revocarlo pubblica una nuova versione senza l'elenco.
- Identificativo: `Nome-RealmNormalizzato` (`GetNormalizedRealmName()`). Il GUID del giocatore si salva quando disponibile, per gestire rename e transfer 🔍.
- **Su WoW Forever** il client non dà il nome del reame: `GetNormalizedRealmName()` e `GetRealmName()` danno `""` (visto in gioco il 2026-11-29). Il secondo risultato di `UnitFullName` è il **cognome** del personaggio (Azeroth Accord, 2026-11-27). L'identificativo è allora `Nome-Cognome-Forever` (`Nome-Forever` senza cognome), con `Compat.Player.NO_REALM = "Forever"` come in Accord. Il reame è sempre dopo l'ultimo trattino, e `Nome-Cognome` è la forma che il gioco usa nei link e nel mittente dei messaggi. Senza questa regola nessun evento si registrava in gioco (`NO_CHARKEY`). 🟡 [Q32](SPEC-11-risks-open-questions.md)
- **Quando si prende l'identificativo** (L.3b, [ADR 0021](../adr/0021-the-character-key-keeps-its-form-and-waits-for-the-client.md)): solo quando il client ha detto chi è il giocatore (da L.5 lo dice il modulo *Client* di azeroth-lib). Un nome non ancora caricato non è un nome; un realm o un cognome che mancano contano come mancanti solo da `PLAYER_ENTERING_WORLD`. Fino ad allora vale l'identificativo salvato nella sessione precedente; chi non ne ha uno non registra nulla, e nessuna baseline si sposta. Se l'identificativo cambia durante la sessione, il personaggio si registra di nuovo. **Uno più povero non sostituisce mai uno salvato migliore**: se il client dà solo il nome e quello salvato, con lo stesso nome, ha un cognome o un realm, resta quello salvato, salvo che i due GUID si leggano e siano diversi.

### 6.2 Le 8 categorie (✅ tutte dal day-1)

| ID | Nome | Icona | Tema |
| --- | --- | --- | --- |
| `VAN` | Vanguard | ⚔️ | PvP, World PvP, duelli, battleground, obiettivi militari |
| `DEL` | Delver | 🏰 | Dungeon, raid, boss, progress |
| `PAT` | Pathfinder | 🧭 | Zone, flight path, segreti, esplorazione |
| `ADV` | Adventurer | 📜 | Quest, storyline, reputazione |
| `DIP` | Diplomat | 🤝 | Aiuto ai nuovi, mentorship, RP, socialità |
| `ART` | Artisan | ⚒️ | Professioni, ricette, craft |
| `MER` | Merchant | 💰 | Auction House, trading, contratti |
| `STE` | Steward | 🏛️ | Organizzazione eventi, reclutamento, gestione gilda, supporto |

**Confine Diplomat / Steward (🟡):** Diplomat premia la **relazione individuale**: aiutare, insegnare, partecipare. Steward premia l'**organizzazione collettiva**: creare eventi, guidare, gestire, reclutare. Una stessa azione non assegna mai punti a entrambe: un evento dà punti Steward all'organizzatore e punti Diplomat ai partecipanti.

### 6.3 Ladder dei rank (✅)

**35 rank in cinque famiglie** (✅ decisione del proprietario del 2026-11-29, D-47): **26 rank di materiale × 4 divisioni = 104 step**, permanenti, più **9 apex** senza divisioni, a posti limitati. In ogni rank di materiale la divisione IV è l'ingresso e la I il vertice (Q2).

| Famiglia (nome inglese ✅ Q31) | Nome italiano (✅ proprietario) | Pallino | Rank |
| --- | --- | --- | --- |
| `FORGE` Forge Origins | Le Origini della Forgia | bianco | Wood, Bone, Stone, Copper, Tin, Bronze, Iron, Steel |
| `NOBLE` Noble and Arcane Metals | Metalli Nobili e Arcani | verde | Silver, Gold, Platinum, Mithril, Truesilver, Dark Iron, Thorium |
| `CRYSTAL` Crystal Hearts | Cuori Cristallini | blu | Topaz, Amethyst, Sapphire, Emerald, Ruby, Diamond, Obsidian |
| `MYTH` Mythic Alloys | Leghe del Mito | viola | Arcanite, Orichalcum, Elementium, Dragonite |
| `ASCENSION` Eternal Ascension | Ascensione Eterna | arancione | i 9 apex: Challenger, Master, Grandmaster, Ascendant, Aspect, Keeper, Titan, Celestial, Legend |

I nomi dei rank restano in inglese in tutte le lingue, come nomi propri; i nomi delle famiglie si traducono ([ADR 0010](../adr/0010-interface-and-documentation-languages.md) punto 3). Chiavi `RANK_<ID>` e `FAMILY_<ID>` nei file di `Locales/`.

Le soglie crescono con incremento base 100 PP: la **crescita per step è il 4,8%** fino a Bronze I e da lì **sale di 0,04 punti percentuali a ogni step**, fino a circa l'8% dell'ultimo (✅ proprietario, 2026-11-29: Q31 accettata, M2.12; punto unico `Data/Ladder.lua`, `Ladder.GROWTH`, `GROWTH_STEP`, `GROWTH_FROM`):

```
d(1) = 100
d(j) = d(j − 1) × (1.048 + 0.0004 × max(0, j − 24))      j = 2..103
soglia(n) = round10( d(1) + … + d(n) )                     n = 0..103 (n = step − 1)
```

Fino a j = 24 è la somma geometrica di Q31, `100 × (1.048^n − 1) / 0.048`: da Wood a Bronze le soglie sono quelle di Q31 (0, 100, 200, 310 … 4 040 PP), e dopo non sono mai più basse. Nessun incremento è più piccolo del precedente. Il vertice di Dragonite (Dragonite I) è a **571 940 PP**: circa **2 anni** per il giocatore di riferimento (sotto).

| # | Rank | Famiglia | IV | III | II | I |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| 1 | Wood | Forge Origins | 0 | 100 | 200 | 310 |
| 2 | Bone | Forge Origins | 430 | 550 | 680 | 810 |
| 3 | Stone | Forge Origins | 950 | 1 090 | 1 250 | 1 410 |
| 4 | Copper | Forge Origins | 1 570 | 1 750 | 1 930 | 2 130 |
| 5 | Tin | Forge Origins | 2 330 | 2 540 | 2 760 | 2 990 |
| 6 | Bronze | Forge Origins | 3 240 | 3 490 | 3 760 | 4 040 |
| 7 | Iron | Forge Origins | 4 340 | 4 640 | 4 970 | 5 310 |
| 8 | Steel | Forge Origins | 5 660 | 6 040 | 6 430 | 6 840 |
| 9 | Silver | Noble and Arcane Metals | 7 270 | 7 730 | 8 210 | 8 710 |
| 10 | Gold | Noble and Arcane Metals | 9 250 | 9 810 | 10 400 | 11 020 |
| 11 | Platinum | Noble and Arcane Metals | 11 670 | 12 360 | 13 090 | 13 860 |
| 12 | Mithril | Noble and Arcane Metals | 14 680 | 15 540 | 16 450 | 17 410 |
| 13 | Truesilver | Noble and Arcane Metals | 18 420 | 19 490 | 20 630 | 21 830 |
| 14 | Dark Iron | Noble and Arcane Metals | 23 110 | 24 460 | 25 890 | 27 410 |
| 15 | Thorium | Noble and Arcane Metals | 29 020 | 30 730 | 32 550 | 34 470 |
| 16 | Topaz | Crystal Hearts | 36 520 | 38 700 | 41 010 | 43 470 |
| 17 | Amethyst | Crystal Hearts | 46 090 | 48 880 | 51 840 | 55 000 |
| 18 | Sapphire | Crystal Hearts | 58 370 | 61 960 | 65 790 | 69 880 |
| 19 | Emerald | Crystal Hearts | 74 230 | 78 890 | 83 860 | 89 170 |
| 20 | Ruby | Crystal Hearts | 94 840 | 100 910 | 107 400 | 114 350 |
| 21 | Diamond | Crystal Hearts | 121 780 | 129 740 | 138 270 | 147 410 |
| 22 | Obsidian | Crystal Hearts | 157 200 | 167 710 | 178 980 | 191 070 |
| 23 | Arcanite | Mythic Alloys | 204 050 | 218 000 | 232 980 | 249 090 |
| 24 | Orichalcum | Mythic Alloys | 266 400 | 285 020 | 305 060 | 326 630 |
| 25 | Elementium | Mythic Alloys | 349 860 | 374 880 | 401 840 | 430 900 |
| 26 | Dragonite | Mythic Alloys | 462 240 | 496 060 | 532 550 | 571 940 |

**Apex: 9 rank a posti limitati (✅).** Ogni apex richiede **una soglia di PP** e ammette **al massimo 100 personaggi** per categoria e realm. In totale ci sono 900 posti apex per ognuna delle 8 categorie e per il Global. Le soglie sono quelle di Q31 (circa +18% da un apex al successivo) moltiplicate per 571 940 / 258 510 come il vertice di Dragonite, e arrotondate a 10 000 (M2.12).

| Rank | Soglia minima PP categoria | Posti | Presentazione |
| --- | ---: | ---: | --- |
| Challenger | 571 940 (= Dragonite I, ✅ minimo unico per entrare negli apex) | 100 | Cinematica |
| Master | 690 000 | 100 | Cinematica |
| Grandmaster | 800 000 | 100 | Cinematica |
| Ascendant | 950 000 | 100 | Cinematica |
| Aspect | 1 130 000 | 100 | Cinematica |
| Keeper | 1 330 000 | 100 | Cinematica |
| Titan | 1 570 000 | 100 | Cinematica |
| Celestial | 1 860 000 | 100 | Cinematica |
| **Legend** | 2 210 000 (✅ Q11) | 100 | Cinematica + Hall of Prestige |

**Assegnazione dei posti "a cascata"**, valutata a ogni reset settimanale ([§13.3](SPEC-07-leaderboards-hall.md)):

```
eleggibili = profili con PP ≥ 571 940, vr ≥ 0.6, src ≤ 2, non flagged, non Caduti
ordina eleggibili per PP decrescente
  (spareggio: chi ha raggiunto prima quel totale → timestamp dell'ultimo evento; poi nome)
per apex da Legend fino a Challenger:
    candidati = eleggibili non ancora assegnati con PP ≥ soglia(apex)
    assegna i primi 100 candidati a quell'apex
chi resta senza posto → il proprio rank di materiale a soglia (es. Dragonite I)
```

Esempi:

- Un personaggio con 1 600 000 PP che arriva 130° tra chi supera la soglia di Titan **non** è Titan: scende a competere per Keeper. Se lì trova posto è Keeper, altrimenti continua a scendere.
- Chi viene superato da altri giocatori può essere **spodestato**: scende all'apex inferiore o torna a Dragonite I.
- Una fascia può restare vuota o parzialmente piena finché nessuno raggiunge la soglia, soprattutto nei primi mesi.

**Ritmo espresso in attività e in tempo (✅ principio e ritmo di riferimento del proprietario, 2026-11-29; 🟡 valori per regola da calibrare in beta, Q16).** Le soglie si leggono in *completamenti*, non in ore: il tempo non dà punti. Esempio Delver: un dungeon di livello 55 con 5 boss, completato per intero, vale 275 (boss) + 110 (clear) + 165 (full clear) = **550 PP**. Il **giocatore di riferimento** gioca circa **10 ore a settimana in una categoria a circa 550 PP l'ora** (un full clear così ogni ora), cioè circa 5 500 PP a settimana.

| Traguardo Delver | PP | Full clear equivalenti (dungeon liv. 55) | Tempo del giocatore di riferimento (10 h a settimana) |
| --- | ---: | ---: | --- |
| Wood IV | 0 | 0 | subito |
| Bronze I | 4 040 | ~7 | ~7 h, meno di una settimana |
| Silver IV | 7 270 | ~13 | ~13 h, una settimana e mezza |
| Mithril IV | 14 680 | ~27 | ~27 h, ~3 settimane |
| Topaz IV | 36 520 | ~66 | ~66 h, ~7 settimane |
| Diamond IV | 121 780 | ~221 | ~221 h, ~5 mesi |
| Arcanite IV | 204 050 | ~371 | ~371 h, ~8 mesi e mezzo |
| Dragonite I / soglia Challenger | 571 940 | ~1 040 | ~1 040 h, ~2,0 anni |
| Soglia Keeper | 1 330 000 | ~2 418 | ~2 420 h, ~4,6 anni |
| Soglia Legend | 2 210 000 | ~4 018 | ~4 020 h, ~7,7 anni |

I bonus una tantum (prime kill, primo clear dei raid) e i raid, che valgono di più per boss, accorciano molto il percorso reale. Gli apex restano traguardi da veterani. La beta tarerà i valori per categoria in modo che percorsi di attività equivalenti diano rank equivalenti in tutte le 8 categorie.

**Dalla ladder di v0.1.0 (M2.11, mappa rifatta da M2.12).** `v0.1.0` aveva 22 tier × 4 divisioni (88 step, crescita 6%) e 7 apex. I `peak` salvati sono indici di step, quindi lo schema 2 ([SPEC-04 §10.6](SPEC-04-data-model.md)) porta ogni vecchio step al **primo step nuovo con soglia almeno uguale**, mai a un indice più basso (il vecchio Dragonite I, 263 460 PP, diventa Orichalcum IV, 266 400): nessun `peak` scende, e il vecchio Silver IV resta Silver IV. Il `peak.GP` resta allo stesso step, perché la ladder Global nuova (× 8) chiede a ogni step almeno quanto la vecchia (× 4). I punti non cambiano.

**Dalla ladder di Q31 (M2.12).** Nessuna versione è uscita con la ladder di Q31 (M2.11), ma una build di sviluppo può averne salvato i `peak` (schema 2). Gli step sono gli stessi 104 e M2.12 ha solo alzato le soglie, da Iron I in su: ogni `peak` resta al suo step e chiede almeno quanto prima, quindi non serve un nuovo passo di migrazione.

### 6.4 Global Prestige (✅)

```
GP = Σ PP(categorie) × (1 + 0.05 × N)
N  = numero di categorie con PP ≥ 7 270 (Silver IV, step 33), da 0 a 8  →  bonus massimo +40%
```

- **Somma con bonus varietà**: premia chi gioca più stili senza penalizzare gli specialisti.
- Il bonus è calcolato sui PP attuali, quindi il GP resta monotono: N può solo crescere. Uniche eccezioni, una volta sola: con la ladder di 35 rank (M2.11) Silver IV è passato da 6 850 a 7 260 PP, e con M2.12 a 7 270, quindi una categoria tra i due valori ha smesso di contare per il bonus e il GP di quel personaggio è sceso; `peak.GP` invece non scende (§6.3, *Dalla ladder di v0.1.0*).
- Il calcolo usa numeri interi, `floor(Σ × (20 + N) / 20)`, così l'arrotondamento in virgola mobile di 0.05 non toglie mai un punto (`Domain/Scoring.lua`, M1.6).
- Ladder identica nella forma, con **tutte le soglie × 8** (✅ proprietario, 2026-11-29, M2.12; prima × 4). Il GP si legge così quasi come una media delle 8 categorie, ma premia chi ne gioca più di una: con tutte le 8 categorie allo stesso rank il GP supera del 40% la soglia dello stesso rank Global, mentre lo specialista di una sola categoria resta molti rank sotto.
- ✅ Gli **apex Global** funzionano come quelli di categoria: 9 apex × 100 posti, con soglie × 8 (Challenger ≥ 4 575 520 GP … Legend ≥ 17 680 000 GP). Il Legend Global ha il titolo "Legend of Azeroth", il più prestigioso del sistema.

### 6.5 Permanenza, apex e albo dei titoli

**Rank di materiale 1–26 (Wood → Dragonite): permanenti (✅).** PP e rank di materiale non scendono mai. Lo stato salvato è `peak`, lo step più alto raggiunto (1..104, [SPEC-04 §10.1](SPEC-04-data-model.md)).

**Apex: competitivi (✅).** Un posto apex si può perdere se altri giocatori ti superano. **Ogni titolo apex ottenuto però resta per sempre nell'albo** del personaggio, come un achievement, con data di inizio e data di fine:

```lua
apexReigns = {
  { cat = "VAN", rank = "KEEPER", start = 1767052800, finish = 1769472000 },  -- spodestato
  { cat = "VAN", rank = "ASPECT", start = 1769472000, finish = 1770681600 },  -- sceso di fascia, poi uscito
  { cat = "VAN", rank = "LEGEND", start = 1772064000, finish = nil },         -- regno in corso
}
```

- Ogni cambio di fascia **chiude** il regno corrente (`finish` = data del reset) e, se il personaggio ottiene un altro apex, ne **apre** uno nuovo (`start` = stessa data).
- Riconquistare un titolo già avuto apre un **nuovo regno** con nuove date. I regni precedenti restano.
- Il **badge** mostra il rank **attuale**: l'apex in corso, oppure il rank di materiale a soglia se non si ha un posto. Se il personaggio ha avuto un apex più alto in passato, il badge aggiunge un piccolo **sigillo storico** con il titolo migliore mai ottenuto (es. sigillo "Ex-Legend" su un badge Keeper).
- Il profilo ([§14.2](SPEC-08-ui-badges.md)) mostra l'**albo dei titoli** completo: ogni apex, con date e durata.

## 8. Regole di scoring trasversali

### 8.1 Calcolo deterministico

```lua
pp = Ruleset[rv].rules[ruleId].points(ctx)      -- funzione pura
if Boost.voids(event) then pp = 0 end            -- anti-boost (§8.6)
pp = pp / LowLevelDivisor(ctx.pl, ctx.l)          -- contenuto 10+ livelli sotto (§8.7)
pp = pp * DR(ruleKey, window)                    -- diminishing returns
pp = min(pp, CapRemaining(ruleId, day/week))     -- cap
pp = floor(pp)
```

- `rv` è la versione del ruleset **in vigore al momento dell'evento**, salvata nell'evento. Ricalcolare con lo stesso `rv` dà sempre lo stesso risultato.
- Un nuovo ruleset vale solo per gli eventi successivi.
- Il formato del ruleset e la catena esatta, passo per passo (limiti `perKey` e `maxCount`, eventi annullati che non consumano DR né cap), sono in [SPEC-04 §10.7](SPEC-04-data-model.md).

### 8.2 Limiti e diminishing returns (DR) — solo per le azioni farmabili (✅)

**Regola generale:** dungeon, raid, boss, battleground, killing blow, HK, quest daily e attività di gruppo sono **ripetibili senza limiti**, a punti pieni ogni volta.

DR e cap (segnati ⛔ nel catalogo) valgono **solo** per queste famiglie:

| Famiglia | Regole |
| --- | --- |
| Duelli | `VAN_DUEL_*` |
| Craft ripetuti | `ART_CRAFT`, `ART_CRAFT_FOR_OTHER` |
| Trade e vendite | `MER_*` |
| Commendations e attestazioni personali | `DIP_COMMEND`, `DIP_MENTOR`, `STE_COMMEND` |

Restano invece sempre attivi i **requisiti di eleggibilità**: non AFK, presenza minima all'encounter, durata minima degli eventi, regola anti-alt. Non sono limiti alla ripetizione, ma condizioni perché l'attività sia reale.

Per le famiglie limitate, ripetere la **stessa chiave** (es. `VAN_DUEL_WIN:avversario`) nella stessa finestra:

| Occorrenza nella finestra | Moltiplicatore |
| --- | --- |
| 1ª | 100% |
| 2ª | 75% |
| 3ª | 50% |
| 4ª | 25% |
| 5ª e oltre | 10% (floor) |

La finestra di default è il giorno (reset alle 00:00 server time). Le finestre sono definite per regola nel ruleset: `day` o `week` (la settimana inizia il lunedì, proposta [Q23](SPEC-11-risks-open-questions.md)); l'evento salva l'indice del giorno `c.dy`, così DR e cap sono ricalcolabili ([SPEC-04 §10.7](SPEC-04-data-model.md)).

### 8.3 Group credit (dalla wiki)

- Ogni partecipante eleggibile riceve **i punti pieni**: non si dividono, non vanno al killer o al top DPS.
- Eleggibilità: nel gruppo, nella stessa istanza o area, non AFK, presente per ≥ 50% della durata dell'encounter (`ENCOUNTER_START` → `ENCOUNTER_END`).
- Si accetta il limite dichiarato dalla wiki: gruppi più grandi o contenuti più facili possono rendere più velocemente.

### 8.4 Idempotenza

- `eventId = hash(charKey, ruleId, contextKey, serverTimeBucket)`.
- Il bucket è di 60 s. Per le una tantum il `contextKey` basta da solo, senza componente temporale.
- La formula esatta (SHA-256 troncato a 64 bit), la forma del `contextKey` (soggetto e occorrenza) e i motivi di scarto sono in [SPEC-04 §10.5](SPEC-04-data-model.md).
- Un evento con `eventId` già presente viene scartato: questo copre reconnect, `/reload` e doppia ricezione.

### 8.5 Regola anti-alt (✅)

**Nessuna interazione tra personaggi dello stesso account genera punti**: trade, vendite AH, duelli, aiuto ai nuovi, mentorship, Commendations, attestazioni, check-in a eventi, reclutamento.

**Rilevamento:**

1. **Locale (principale).** I SavedVariables di account (`AzerothPrestigeDB`) sono condivisi da tutti i personaggi dello stesso account WoW sullo stesso PC. L'addon registra ogni proprio personaggio in `myChars` al login. Ogni regola con una controparte scarta l'evento se la controparte è in `myChars`.
2. **Alt collegati pubblicamente (opt-in, §6.1).** Se un profilo pubblica `alts`, tutti i peer applicano la regola anche ai suoi eventi ricalcolati, e un'eventuale violazione rende l'evento `Flagged`.
3. **Testimoni.** Un alt non può attestare eventi del proprio account: anche le attestazioni tra personaggi in `myChars` vengono scartate.

> Limite dichiarato (anti-alt): senza server non si può riconoscere un secondo account WoW (o un altro PC) della stessa persona. Un client modificato può anche ignorare la regola. In questi casi restano a difendere il sistema i limiti delle famiglie farmabili (§8.2), il peso ridotto dei testimoni ricorrenti ([§11.3](SPEC-05-ledger-trust.md)) e i controlli di plausibilità ([§11.5](SPEC-05-ledger-trust.md)).

### 8.6 Regola anti-boost (✅)

**Principio:** chi viene "portato" da un giocatore molto più forte non guadagna punti. Se un giocatore di **almeno 10 livelli più alto** è nel tuo gruppo, oppure ti aiuta da fuori gruppo, **tutti i punti che guadagni in quel momento valgono 0**, in **tutte le 8 categorie**.

**Chi aiuta (✅):** la regola anti-boost colpisce solo chi riceve l'aiuto. Il giocatore più alto prende i punti Diplomat di `DIP_HELP_LOW` e i punti del contenuto **depotenziati** secondo §8.7, perché quel contenuto è molto sotto il suo livello.

#### 8.6.1 Stato BOOSTED

Il modulo `Domain/Boost/` (la regola in `Rule.lua`, chi legge il gioco in `Boost.lua`, [SPEC-01 §9.7.14](SPEC-01-platform-architecture.md)) mantiene uno stato `BOOSTED` per il giocatore. Ogni evento creato mentre lo stato è attivo, o il cui intervallo di attività lo ha attraversato, è registrato con `pp = 0` e motivo `BOOST`.

| Trigger | Rilevamento | Durata dello stato |
| --- | --- | --- |
| **G — In gruppo** | Un membro del gruppo o raid ha `UnitLevel ≥ livello_giocatore + 10`. Vale ovunque si trovi il membro, anche lontano o offline. Controllo a `GROUP_ROSTER_UPDATE`, `UNIT_LEVEL`, `PLAYER_LEVEL_UP` | Finché quel membro resta nel gruppo |
| **A1 — Assist in combattimento** | Giocatore **fuori gruppo** di livello +10, in combattimento, che bersaglia il tuo bersaglio o te: scansione dei token `nameplateN` con `UnitIsUnit("nameplateNtarget", "target")` o `"player"` | Fino a 60 s dopo l'ultimo segnale (🟡) |
| **A2 — Tanking per te** | Il tuo bersaglio (mob o nemico) sta attaccando un giocatore fuori gruppo di livello +10: `UnitIsUnit("targettarget", unit)` | Fino a 60 s dopo l'ultimo segnale |
| **A3 — Buff e cure in azione** | Un'aura su di te applicata **mentre sei in combattimento** (o nei 60 s prima) da un giocatore fuori gruppo di livello +10: `UNIT_AURA` + `sourceUnit` dell'aura 🔍. Un'aura dei 60 s prima conta quando inizia il combattimento | Fino a 60 s dopo l'applicazione (o dopo l'inizio del combattimento) |
| **A4 — Trade** | Trade completato in cui ricevi oggetti o oro da un giocatore di livello +10 | Solo l'evento di quel trade (es. `MER_TRADE`) |

Note sul rilevamento del livello:

- Per un'unità ostile molto più alta, `UnitLevel` restituisce `-1` (livello "??"). `-1` viene trattato come "+10" 🔍 V19.
- Con il level cap a 60, un giocatore di livello ≥ 51 non può avere nessuno 10 livelli sopra: per lui la regola è spenta, anche con un `-1`. Quando arriva al 51 le finestre ancora aperte si chiudono. Il client ricava questo limite dal level cap del gioco (`GetMaxPlayerLevel` meno 10, 50 se il gioco non risponde, [#120](https://github.com/Finland6738/azeroth-prestige/issues/120)); il controllo che ripetono i peer (§8.6.3) resta invece fisso a 50, perché lo stesso evento abbia lo stesso verdetto su ogni client.
- Un membro il cui livello è secret o ignoto non attiva G: senza una prova i punti non si annullano ([Q25](SPEC-11-risks-open-questions.md)). Il contesto dell'evento (`c.gmx`) dice comunque il livello più alto letto. Finché il livello di un membro è ignoto il gruppo si riguarda ogni 5 s, al più 12 volte per ogni cambio del gruppo, così G si attiva anche quando il livello arriva tardi e senza un evento ([#121](https://github.com/Finland6738/azeroth-prestige/issues/121)).
- Una finestra di 60 s copre i secondi da `t` a `t + 59`; uno stato G finisce nel secondo in cui il membro esce (o il suo livello scende), e un evento di quel secondo, dopo il cambio, conta.

Un buff ricevuto **fuori dal combattimento** (es. un buff di passaggio in città) **non** attiva lo stato. Questo evita di bloccare i punti per la lunga durata del buff.

#### 8.6.2 Applicazione per tipo di evento

| Tipo di evento | Quando è annullato |
| --- | --- |
| Boss encounter (`DEL_BOSS*`, `DEL_FIRST_KILL`) | BOOSTED in un qualsiasi momento tra `ENCOUNTER_START` ed `ENCOUNTER_END` |
| Clear e full clear di un'istanza | Almeno un boss della run è stato annullato per boost |
| Quest (`ADV_QUEST*`, `ADV_STORY`) | BOOSTED al turn-in, **oppure** un obiettivo della quest è avanzato mentre eri BOOSTED. Gli avanzamenti si tracciano con `QUEST_LOG_UPDATE` / `UNIT_QUEST_LOG_CHANGED`, confrontando il progresso degli obiettivi con quello letto quando lo stato è iniziato, e un flag per questID (tolto al turn-in o all'abbandono, anche di una ripetibile già fatta prima: [SPEC-03 §7.12.3](SPEC-03-activity-catalog.md)). Gli eventi dello stesso secondo fanno una lettura sola; il progresso è giudicato comunque con lo stato del momento in cui è avvenuto: ciò che aspetta si legge prima che lo stato cambi, al turn-in e al logout ([SPEC-01 §9.7.14](SPEC-01-platform-architecture.md)). Il progresso trovato tra due letture vale con lo stato della **prima**: se il client resta fermo a cavallo della fine del boost non si può sapere da che parte è avvenuto, e la quest è annullata. Così anche quella che nell'ultima lettura aveva un obiettivo da finire e al turn-in non è più nel registro; non quella che era già completa, né quella che il registro nasconde soltanto |
| Reputazione (`ADV_REP_STANDING`) | Lo standing è stato raggiunto con guadagni di reputazione avvenuti mentre eri BOOSTED (`UPDATE_FACTION`, un flag per fazione tolto allo standing successivo) |
| PvP (`VAN_*`) | BOOSTED alla fine del match, all'HK o alla fine del duello |
| Esplorazione (`PAT_*`) | BOOSTED al momento della scoperta, del flight path o del segreto |
| Artisan, Merchant, Diplomat, Steward | BOOSTED al momento dell'evento (craft, vendita, check-in, Commendation ricevuta, ecc.) |

Il tracker passa a `Ledger:Record` quello che il tipo richiede (inizio e fine dell'encounter, il boss annullato della run, la quest, la fazione, il livello di chi ti ha dato qualcosa nel trade): il verdetto lo dà `Domain/Boost/Rule.lua` ([SPEC-01 §9.7.14](SPEC-01-platform-architecture.md)).

**Eventi una tantum annullati:** restano **consumati**. Il gioco non permette di riscoprire una zona o di riconsegnare una quest, quindi la prima volta fatta con un boost non si recupera. Per questo la UI avvisa in modo molto visibile ([§14.8](SPEC-08-ui-badges.md)).

#### 8.6.3 Verificabilità

- Il trigger **G** è **ricalcolabile dai peer**: ogni evento salva nel contesto il livello del giocatore e il livello massimo del gruppo, giocatore compreso (`c.pl`, `c.gmx`; `c.gmx = -1` se c'era un "??"). Un evento viola G se `c.pl ≤ 50` (un numero fisso, mai letto dal client che controlla) e `c.gmx ≥ c.pl + 10` o `c.gmx = -1`. Un profilo con eventi a punti pieni che violano G viene marcato `Flagged` (`Boost.Violations`). Il client stesso annulla con `BOOST:G` ogni evento il cui contesto viola G, quindi un profilo onesto non ne ha mai.
- I trigger **A1–A4** sono euristici e locali: il client registra l'esito, i peer non possono verificarlo.

> Limite dichiarato: senza combat log (bloccato dalle restrizioni Midnight) non si vedono le cure dirette senza aura e gli aiuti da giocatori fuori dal raggio delle nameplate. La regola blocca in modo affidabile il boost in gruppo, che è il caso più comune, e la maggior parte degli aiuti visibili da fuori gruppo.
> Il backfill ([§7.9](SPEC-03-activity-catalog.md)) importa dati di prima dell'installazione: lì non si può sapere se ci sia stato boost. Si accetta il limite.

### 8.7 Contenuto di livello molto inferiore (✅)

Se il contenuto è **10 o più livelli sotto** il giocatore, i punti delle regole basate sul livello del contenuto `L` si dividono per la differenza di livello:

```
diff = livello_giocatore − L
se diff ≥ 10:  pp = pp_normali / diff
altrimenti:    pp = pp_normali
```

- Vale per tutte le regole il cui valore dipende da `L`: boss, clear e first kill di Delver; quest e quest elite di Adventurer.
- Vale **sempre**, non solo quando si aiuta qualcuno: anche chi rifà da solo contenuti molto bassi prende punti ridotti.
- Il livello del giocatore è quello al momento dell'evento (`c.pl`). È salvato nel contesto, quindi la regola è ricalcolabile dai peer.

| Esempio | Calcolo | PP |
| --- | --- | ---: |
| Livello 60 uccide un boss di livello 58 | diff 2 < 10 → pieni: 58 × 1 | 58 |
| Livello 60 uccide un boss di livello 45 | 45 × 1 / 15 | 3 |
| Livello 60 consegna una quest di livello 30 | max(10, 30 × 1.5) / 30 = 45 / 30 | 1 |
| Livello 60 fa il primo kill di un boss di livello 40 | 40 × 3 / 20 | 6 |

I punti si arrotondano per difetto (§8.1). Il valore minimo può quindi essere 0.
