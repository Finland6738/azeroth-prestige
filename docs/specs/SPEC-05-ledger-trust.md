# SPEC-05: Ledger, attestazioni e livelli di fiducia

> Parte della [specifica di Azeroth Prestige](README.md). Nata dal documento unico v0.4 del 2026-11-26, diviso in file nel bootstrap: la numerazione delle sezioni (§) è quella del documento originale, così i rimandi restano validi in tutti i file. Legenda: ✅ confermato dal proprietario · 🟡 proposta valida fino a diversa decisione ([SPEC-11](SPEC-11-risks-open-questions.md)) · 🔍 da verificare in M0.

## 11. Ledger, attestazioni e livelli di fiducia

### 11.1 Modello di minaccia

Senza un server, **chiunque può modificare i propri SavedVariables** e il codice dell'addon è pubblico: checksum o "firme" con chiavi incluse nel codice sono inutili contro chi vuole barare (il codice di controllo dell'export, [SPEC-04 §10.9](SPEC-04-data-model.md), trova solo un testo rovinato o ritoccato a mano). Le uniche garanzie forti sono due:

1. **Il nome del mittente di `CHAT_MSG_ADDON` lo garantisce il server.** Un messaggio arrivato direttamente da "Jaina" è davvero partito dal client di Jaina.
2. **Alcuni dati di gioco sono interrogabili e autorevoli**: livello e classe di un'unità visibile, gilda, a volte statistiche ispezionabili 🔍.

**L'import di un export (piano E) non aggiunge un modo nuovo di barare**: chi sa ricalcolare il codice di controllo sa anche modificare i SavedVariables. Contro di lui ci sono i controlli C1–C3 e C7–C10 (§11.5), fatti sul testo prima di accettarlo; il segno "importato" che gli altri vedono; i testimoni che non contano finché c'è il segno (fatto in E.3, 🟡 [Q51](SPEC-11-risks-open-questions.md)); e le conferme di chi aveva già visto quei punti (E.5). Limite dichiarato: un client modificato può non mettere il segno.

### 11.2 Livelli di fiducia di un evento

| tl | Nome | Condizione |
| --- | --- | --- |
| 3 | **Witnessed** | ≥ 1 attestazione ricevuta **direttamente** da un testimone ≠ proprietario, presente all'evento |
| 2 | **Corroborated** | Dato autorevole lato server, ad esempio delta HK, skill, quest completate o aree esplorate (verificabile dal proprietario, plausibile per gli altri) |
| 1 | **Self-reported** | Nessuna prova esterna (boss da soli, segreti, craft) |
| 0 | **Flagged** | Fallisce un controllo di plausibilità (§11.5) |

**Quali eventi sono `Corroborated`** (✅ [Q41](SPEC-11-risks-open-questions.md)). Il backfill salva `tl = 2` per ciò che il server conferma (§7.9). Lo stesso fatto registrato dal vivo vale uguale: conta come livello 2 ogni evento di una regola con `backfill = true` nel ruleset (quest, reputazioni, aree, zone, flight path, skill, ricette, HK lifetime). Lo decide `Attestation.Level(ev)` dalla **regola**, al momento del calcolo: gli eventi già salvati, che hanno `tl = 1`, non si riscrivono e non serve nessuna migrazione. La regola si legge nel **ruleset più nuovo** anche per un evento di uno più vecchio, perché un aggregato di `compact` non ricorda la sua `rv`: così la compattazione non cambia mai il `vr`. Un evento `SIM` vale sempre 0, uno a `tl = 3` sempre 3.

**Un testimone non cambia né i punti né l'evento.** Il nome in `w` e il `tl` non entrano nell'`id`, nei punti, nei `peak` e nemmeno nel digest (righe `id:pp`, [SPEC-04 §10.8](SPEC-04-data-model.md)). Cambiano solo `vr`, `vrc`, i PP verificati di `S` e la sezione `W`, quindi l'hash e la versione del profilo. Nessuno dei controlli C1–C10 guarda `vr` da solo: un profilo onesto che riceve una conferma più tardi passa, con gli stessi punti e lo stesso digest (provato su un altro client simulato, anche dopo una compattazione).

### 11.3 Attestazioni

Precisate da M4.1; il formato dei messaggi è in [SPEC-06 §12.2.4–§12.2.6](SPEC-06-network-protocol.md).

1. Si verifica un evento di gruppo, ad esempio `ENCOUNTER_END` con success. Sono di gruppo gli eventi delle regole con `witness = true` nel ruleset: in M4 tutte le `DEL_*`; M5.1 dice quali altre.
2. Ogni client del gruppo crea il proprio evento **in autonomia** (stesso `contextKey`). Chi non ha un evento (era AFK, è entrato a metà) non conferma niente agli altri.
3. Due secondi dopo l'ultimo evento della stessa kill, e finito il lockdown, ogni client manda al gruppo **un** `ATT` con l'ora dell'evento e i suoi contextKey.
4. Chi riceve un `ATT` cerca i propri eventi con lo stesso contextKey (la parte prima di `#`) e un'ora a **120 secondi** o meno. Se l'`ATT` arriva prima dell'evento, aspetta in memoria 5 minuti (al più 50, e **al più 5 per mittente**, altrimenti uno solo occuperebbe tutti i posti).
5. Il mittente diventa un testimone: entra in `w` (al più 5 nomi per evento). Non vale se è un personaggio del proprio account (`Config:IsMyChar`, anche con un nome vecchio), né se l'`ATT` non è arrivato da gruppo, raid o istanza: solo lì il server garantisce che si era insieme.
6. Ogni client scrive nel proprio `witnessLog` l'`ATT` che ha mandato, con i nomi di chi ha mandato il suo per lo stesso evento, prima o dopo. Lo scrive **quando il messaggio è partito**: se il lockdown dura più della sua vita in coda, o il gioco si chiude prima, il gruppo non ha saputo nulla e non c'è nulla da confermare. Si perde quella conferma, e basta. Non legge la lista del gruppo, che in istanza può essere secret.
7. Un terzo che apre un profilo completo può chiedere ai testimoni in `W`, via whisper (`ATQ`), "hai attestato `contextKey` per X?". Risponde sì solo chi ha X nel suo `witnessLog` per quell'evento. La risposta arriva dal testimone in persona, quindi non è falsificabile da X. Si chiede solo a testimoni sentiti in questa sessione, e solo il sì conta: un "non lo so" o un silenzio **non** segnano nulla.

Un `ATT` prova **la presenza e il fatto**, non i punti: chi conferma `inst:36` conferma sia il clear sia il full clear di quella run (limite dichiarato).

**Il peso di un testimone.** Un testimone conta al massimo per il **20%** degli eventi confermati di un profilo. Si decide una volta sola, quando il nome arriva:

- `n` = eventi con almeno un testimone, questo compreso, **anche quelli che non sono saliti** (contando solo i saliti il conto si fermerebbe ai primi), `by[testimone]` = quanti ne ha fatti salire lui (salvati in `witness`, [SPEC-04 §10.1](SPEC-04-data-model.md));
- tra i testimoni dell'evento si prende quello con `by` più basso (a parità, la chiave che viene prima);
- se `by < max(5, floor(0,2 × n))` l'evento sale a `tl = 3` e `by` avanza; altrimenti resta al suo livello, con il nome in `w`. Un nome che arriva dopo riprova.
- **un evento a 0 PP** (boost, limite) riceve il nome e basta: non conta in `n`, non sale e non consuma `by` (M4.6). Non porterebbe nulla al `vr`, e toglierebbe al testimone uno dei suoi posti.

Quindi un compagno fisso da solo copre circa un quinto degli eventi, quattro compagni fissi circa quattro quinti. I primi 5 eventi per testimone passano sempre. Il 60% degli apex chiede, in Delver, almeno 3 compagni diversi con l'addon.

> Limite dichiarato: due account controllati dalla stessa persona possono attestarsi a vicenda, e un client modificato può dichiarare il `vr` che vuole. Mitigazioni: il 20% qui sopra, i controlli di §11.5 e le domande ai testimoni. La seconda mitigazione della prima stesura, pesare meno i testimoni che compaiono con un profilo solo, non la può calcolare il proprietario: la valuta **M6.1** per gli apex, dove chi calcola conosce molti profili.

| # | Caso di prova (`Tests/test_attestation.lua`, M4.6) |
| --- | --- |
| T1 | A1: boss in gruppo di 5, 3 con l'addon → ciascuno ha 2 testimoni su tutti gli eventi di quella kill |
| T2 | Un alt del proprio account manda un `ATT` → nessun testimone, anche con il nome vecchio |
| T3 | `ATT` prima dell'evento, dopo 30 minuti di lockdown, a 121 secondi, con un contextKey diverso |
| T4 | `ATT` arrivato per whisper, gilda o canale → scartato |
| T5 | Lo stesso testimone 100 volte → circa il 20%; quattro testimoni fissi → circa l'80% |
| T6 | Un evento a 0 PP (boost) riceve il nome ma non cambia `vr` |
| T7 | `ATQ` su un evento confermato, su uno di un altro, su un registro vuoto → 1, 0, 0 |
| T8 | Gli stessi eventi prima e dopo la compattazione danno lo stesso `vr` |

### 11.4 Verified ratio

```
vr = PP(livello ≥ 2) / PP_totali          -- in percento, arrotondato per difetto; 0 senza punti
```

- `PP_totali` sono i punti che il giocatore vede, meno quelli simulati. Se i punti salvati superano ciò che il ledger spiega, la parte in più conta come non verificata.
- Si calcola in totale e per categoria. Negli aggregati di `compact` vale tutto il `pp` se la regola è `Corroborated`, altrimenti `pv`, che la compattazione ha sommato dagli eventi a livello 3.
- **Con il segno "importato"** (E.3, [SPEC-04 §10.9.8](SPEC-04-data-model.md)): un evento a livello 3 con `t ≤ imported.t` conta come se non avesse testimoni, e i `pv` di `compact` non contano. Gli eventi non si toccano: spento il segno, il `vr` torna quello di prima.
- È mostrato nel profilo come percentuale (M4.6, solo con lo switch `network` acceso; spento, resta "—") e icona (🛡️ ≥ 70%, ◐ 40–70%, ○ < 40%: arriva con il profilo degli altri, M4.11). La pagina mostra l'ultimo valore noto e si aggiorna appena un lavoro ha riletto il ledger: non legge mai migliaia di eventi mentre si disegna.
- **Requisito apex** (tutti e 9): `vr ≥ 0.6` nella categoria.
- I rank a soglia **non** richiedono un `vr` minimo, per non penalizzare chi gioca da solo.

### 11.5 Controlli di plausibilità

Ogni peer li esegue alla ricezione di un profilo di prima mano, dopo i controlli di forma di [SPEC-06 §12.6](SPEC-06-network-protocol.md). Da S.8 sono un elenco, `CHECKS` in `Domain/Profiles/Plausibility.lua`: un controllo nuovo è una voce in più, con il suo numero. L'ordine conta: si salva il primo che fallisce. Le costanti stanno in un punto solo (`ProfileStore.LIMITS`, scritto nello stesso file) e sono 🟡: si tarano con [Q16](SPEC-11-risks-open-questions.md).

| # | Controllo | Serve | Caso di prova (`Tests/test_profile_store.lua`, M4.4) |
| --- | --- | --- | --- |
| C1 | `gp` è quello della formula di §6.4 sui `pts` ricevuti | testata | `check: global not from the points` |
| C2 | Ogni `peak` è lo step dei punti di quella categoria, o del Global, o meno. Per chi ha `cr` prima del 2026-12-01 (la scala vecchia di `v0.1.0`) è ammesso 1 step in più, 13 per il Global | testata; per `HEL` solo il Global, sempre con 13 step in più: `cr` non viaggia | `check: a peak above the points`, `check: a character of the old ladder passes` |
| C3 | `pts` di una categoria ≤ **import** della categoria + 20 000 PP per ogni giorno passato da `cr` (il primo giorno conta intero; il tempo si misura con `v`) | testata | `check: too many points for its age` |
| C4 | A parità di `cr` e `rv`, una categoria non perde più di **import** + 20 000 PP, e un `peak` non scende se i suoi punti non scendono | testata e quella di prima | G12 di SPEC-06, `a client that crashed and lost the session` |
| C5 | Tra due versioni con lo stesso `cr` e la stessa `rv`, ogni categoria cresce al più di **import** + 20 000 PP per ogni giorno passato tra le due | testata e quella di prima | `check: a jump between versions` |
| C6 | A parità di `cr` e `rv`, i punti crescono ma il digest (`dn`, `dh`) è lo stesso: eventi corrispondenti non ce ne sono | testata e quella di prima | `check: points grew, same digest` |
| C7 | Il bit "punti non coperti dal ledger" è acceso | `HEL`, testata | `check: points the ledger does not hold` (**A6**) |
| C8 | La somma dei PP di `S` copre i `pts` di ogni categoria, con una tolleranza del maggiore tra 500 PP e l'1%; PP verificati ≤ PP | sezione `S` | `check: counters that do not add up` (**A6**) |
| C9 | Le regole una tantum non superano il totale che esiste | sezione `S` | `check: more flight paths than there are` |
| C10 | Nessun evento di `E` con PP viola il trigger G (`Boost.ViolatesG`, in `Domain/Boost/Rule.lua`, che non legge nulla di questo client) | sezione `E` | `check: a full-point event in a boosted group` (**A19**) |

- **Import**: quanto può arrivare in una volta dal backfill o dall'import ritardato ([SPEC-03 §7.12.6](SPEC-03-activity-catalog.md)): ADV 200 000, ART 100 000, PAT 80 000, le altre 0. 20 000 PP al giorno sono circa 36 ore al ritmo di riferimento di 550 PP l'ora: nessuno che gioca li raggiunge in una categoria.
- **Totali di C9**: dalle tabelle di `Data/` quando sono piene; fino ad allora un tetto largo: 300 `PAT_FLIGHT`, 3 000 `PAT_AREA`, 150 `PAT_ZONE_FULL`, 10 `PAT_CONTINENT`, 12 000 quest più 200 per ogni giorno da `cr` (le quest ripetibili non hanno fine), 6 000 ricette, 1 000 `DEL_FIRST_KILL`.
- **Il bit di C7** lo accende il client stesso del proprietario, quando i punti salvati superano quelli che il ledger spiega (`covered` di `Ledger:Summary`, [SPEC-04 §10.8](SPEC-04-data-model.md)) oltre la tolleranza di C8 (`Plausibility.IsUncovered`, usato da E.3 anche sul testo di un import). Sotto la tolleranza il profilo passa: un ricalcolo che trova un po' meno non accusa nessuno. Così A6 si vede anche senza il dettaglio: chi modifica i SavedVariables con un client normale si segnala da solo.
- **C10 usa una soglia fissa** (livello 50, divario 10), la stessa per tutti: se il tetto di livello si leggesse dal client ([#120](https://github.com/Finland6738/azeroth-prestige/issues/120)), due client darebbero verdetti diversi sullo stesso profilo.
- Con una `rv` che non si conosce si fanno solo C4, C6 e C7.
- **Perché 13 step (C2)**: con la scala di `v0.1.0` Silver IV stava a 6 850 PP, oggi a 7 270. Chi ha tutte le categorie tra i due valori ha perso il bonus di varietà ([SPEC-02 §6.4](SPEC-02-progression-scoring.md)), e il suo `peak` Global resta 13 step sopra i punti di oggi. È il caso peggiore, calcolato; la prima stesura diceva 8 e avrebbe segnato un giocatore onesto.
- **Perché C4 tollera un calo**: se il client si chiude male, il gioco non salva la sessione. Chi rientra ha meno punti, e anche meno `peak`, con lo stesso `cr`: al più ciò che C5 ammette in un giorno.
- **Un altro `cr` è un'altra storia** (reinstallazione, secondo computer), anche se è più vecchio: nulla si confronta. Un'altra `rv` conta gli stessi eventi in un altro modo, e anche lì nulla si confronta.
- **Il tempo è quello della versione** (`v`, in minuti), non l'ora di chi riceve: tutti danno lo stesso verdetto sullo stesso profilo, in qualunque momento arrivi.
- C4–C6 confrontano solo due testate di prima mano: ciò che ha detto un relay non accusa nessuno. C1, C2, C3 e C7 si fanno anche su una testata di seconda mano.

Un profilo che fallisce viene marcato `flagged`, con il numero del primo controllo fallito: compare in classifica con un'icona ⚠ ed è escluso dagli apex. Il dato non viene cancellato, e il verdetto si rifà da capo a ogni versione nuova: un errore nostro corretto, o un profilo tornato normale, toglie il segno. Fanno eccezione C4, C5 e C6, che confrontano con la versione di prima: il segno resta 7 giorni, altrimenti basterebbe mandare due volte lo stesso profilo per toglierlo.
