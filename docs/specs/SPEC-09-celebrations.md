# SPEC-09: Sistema di celebrazioni

> Parte della [specifica di Azeroth Prestige](README.md). Nata dal documento unico v0.4 del 2026-11-26, diviso in file nel bootstrap: la numerazione delle sezioni (§) è quella del documento originale, così i rimandi restano validi in tutti i file. Legenda: ✅ confermato dal proprietario · 🟡 proposta valida fino a diversa decisione ([SPEC-11](SPEC-11-risks-open-questions.md)) · 🔍 da verificare in M0.

## 15. Sistema di celebrazioni

### 15.1 Decisioni

| ID | Decisione | Stato |
| --- | --- | --- |
| 5.32 | Durata default **7–8 s** (implementata a 7.5 s), configurabile | ✅ |
| 5.33 | Promozioni multiple → **un'unica celebrazione combinata** | 🟡 (raccomandazione B, risposta non presente) |
| 5.41 | **Ibrido**: pannello centrale per i rank ordinari, cinematica per gli apex e Legend | ✅ |
| 5.42 | **Skip dopo 2 s** (ESC o pulsante Skip). La promozione è già registrata | ✅ |
| 5.43 | Suoni **configurabili**, differenziati per importanza (discreto / epico) | 🟡 (raccomandazione D+C) |
| 5.51 | Finestra di gioco aperta → **rinvio** alla chiusura | ✅ |
| 5.52 | Interazione con NPC → **rinvio** alla fine dell'interazione | ✅ |
| 5.53 | Viaggi → rinvio **solo sui trasporti automatici** (taxi, navi, zeppelin) | 🟡 (raccomandazione B) |
| 5.60 | Apertura della mappa durante una celebrazione → **sospensione** e ripresa | 🟡 (raccomandazione A, risposta "G" non interpretabile) |
| — | Combattimento → rinvio | ✅ (citato in 5.51 come già deciso) |
| D-49 | **Quattro livelli di intensità** (§15.4): divisione, nuovo materiale, nuova famiglia, apex e Legend. Sostituisce la durata unica di 5.32 per i livelli bassi; i 7–8 s restano per la nuova famiglia | ✅ 2026-11-29 |
| D-49 | Passaggio da un emblema all'altro come **riforgiatura**, con un rito per famiglia | ✅ 2026-11-29 |
| D-49 | Celebrazioni **solo per sé**: gli altri giocatori vedono solo il badge aggiornato | ✅ 2026-11-29 |
| D-49 | Apex perso al reset settimanale → **animazione di discesa** | ✅ 2026-11-29 |
| D-49 | **Prototipo nel browser** (scena animata con tempi, luci e particelle) approvato dal proprietario prima dell'implementazione in Lua (M3.1) | ✅ 2026-11-29; prototipo approvato il 2026-11-30 |

### 15.2 Macchina a stati

```
            promotion
   IDLE ───────────────► QUEUED ──(no blockers)──► PLAYING ──(timer end / skip)──► IDLE
     ▲                     │  ▲                       │
     │                     │  └──(blocker cleared)────┤
     │                     └──(blocker active)── WAITING
     │                                                 │
     └──────────── (all done) ◄── SUSPENDED ◄──(map open / blocker appears)
                                      └──(cleared) → PLAYING (ripresa dal punto sospeso)
```

- **Combinazione:** le promozioni arrivate entro 3 s l'una dall'altra, o accumulate mentre la coda è bloccata, si fondono in **una sola celebrazione**, con ordine: Global prima, poi le categorie in ordine di importanza del rank. Se una delle promozioni è l'ingresso o la salita in un apex, la celebrazione è cinematica. Un apex perso ha la sua **animazione di discesa** (D-49, §15.4), che non si fonde con le promozioni.
- **Persistenza:** la coda sta in `CharDB.celebrationQueue` e sopravvive a `/reload` e logout. Le celebrazioni rimaste in coda per più di 24 h vengono riassunte in un toast.

#### 15.2.1 Regole della coda (M3.8, `Celebrations/Queue.lua`)

- **Stati.** `IDLE` niente in coda; `QUEUED` c'è qualcosa e niente blocca; `WAITING` c'è qualcosa e un blocco è attivo; `PLAYING` una celebrazione è in scena; `SUSPENDED` è apparso un blocco durante la scena, che riprende dal punto sospeso. Il blocco di [§15.3](#153-blocking-conditions-configurabili-tutte-attive-di-default), qualunque sia, rimanda e sospende.
- **Attese.** La celebrazione parte 3 s dopo l'ultima promozione che vi è entrata (Q4: ogni nuova promozione fa ripartire i 3 s), e comunque non prima di **1 s** dalla fine dell'ultimo blocco (così anche la ripresa, e il passaggio da una finestra di gossip a quella della quest) e dalla fine della celebrazione precedente. Le condizioni si rileggono agli eventi del gioco e ogni 0,25 s, solo finché c'è qualcosa in coda.
- **Cosa si fonde.** Tutte le promozioni in attesa diventano una sola; quelle arrivate mentre una è in scena o sospesa formano la successiva. Due promozioni della stessa categoria diventano una (dal rank più basso al più alto; per gli apex il più alto). Le discese si fondono solo tra loro. Le promozioni del backfill (`src = "BF"`) non si celebrano.
- **Livello.** Per ogni promozione: **famiglia** se gli step di partenza e di arrivo sono in famiglie diverse, **materiale** se cambiano solo i materiali, altrimenti **divisione**; **apex** per l'ingresso o la salita in un apex (Legend compreso); **discesa** per un apex perso. Una celebrazione combinata ha il livello più alto tra le sue.
- **Ordine** nella celebrazione: Global, poi il rank più alto (gli apex sopra ogni step), a parità l'ordine delle categorie. In coda: prima il riassunto, poi le altre nell'ordine di arrivo.
- **Più di 24 h.** Ogni promozione porta l'ora in cui è entrata (una nuova della stessa categoria la rinnova): quelle più vecchie di 24 h passano in un solo toast di riassunto, con il loro numero e il rank più alto raggiunto. Vale anche per le discese e per una celebrazione sospesa da un giorno.
- **Salvataggio.** La celebrazione in scena resta in `celebrationQueue` finché non finisce (o viene saltata): dopo un `/reload` o un logout riparte dall'inizio, insieme a ciò che era in attesa dello stesso tipo. Una voce non valida finisce in `bad`. Un errore del riproduttore scarta quella celebrazione, così non ferma la coda.
- **Apex.** I rank apex arrivano con M6, che passa alla coda l'ingresso o la salita (`AddApex`) e la perdita (`AddDemotion`).

### 15.3 Blocking conditions (configurabili, tutte attive di default)

| Condizione | Rilevamento |
| --- | --- |
| Combattimento | `InCombatLockdown()`, `PLAYER_REGEN_DISABLED/ENABLED` |
| Encounter in corso | `ENCOUNTER_START/END` |
| Interazione con NPC (gossip, quest, vendor, trainer, banca, AH, mail…) | `PLAYER_INTERACTION_MANAGER_FRAME_SHOW/HIDE` 🔍 V15 |
| Finestre di UI bloccanti (Character, Spellbook, Talenti, Quest log, Professioni…) | `GetUIPanel("left"/"center"/"right"/"doublewide")` + whitelist di frame |
| Mappa del mondo aperta | `WorldMapFrame:IsShown()` → SUSPEND |
| Trasporti automatici | `UnitOnTaxi("player")`; navi e zeppelin tramite zone/transport 🔍 |
| Cinematiche o filmati | `CINEMATIC_START/STOP`, `PLAY_MOVIE` |
| Schermata di caricamento | `LOADING_SCREEN_ENABLED/DISABLED` |
| Morto / fantasma | `UnitIsDeadOrGhost("player")` |

**Come le rileva M3.8** (`Celebrations/Conditions.lua`, ogni chiamata in `pcall` tramite `Compat`; una risposta assente, in errore o secret non blocca mai). Tutto è 🔍 finché non è provato nel client (checklist di M3.11). Combattimento e caricamento non si possono spegnere ([ui-style §2](ui-style.md)).

| Condizione (`cel.wait.<id>`) | Rilevamento |
| --- | --- |
| `combat`, `encounter` | `Restrictions` |
| `loading` | `LOADING_SCREEN_ENABLED/DISABLED`, `PLAYER_LEAVING_WORLD`/`ENTERING_WORLD`; al login il caricamento vale fino a `LOADING_SCREEN_DISABLED`, o al più tardi 10 s dopo l'ingresso nel mondo |
| `npc` | `PLAYER_INTERACTION_MANAGER_FRAME_SHOW/HIDE` (V15), le coppie di eventi di gossip, quest, venditore, posta, scambio e mappa di volo, e le finestre relative visibili; un caricamento chiude le interazioni |
| `panels` | `GetUIPanel` nei posti left, center, right, doublewide e fullscreen (esclusi la mappa e le finestre degli NPC, che hanno la loro condizione) e le finestre grandi visibili (personaggio, libro degli incantesimi, talenti, diario, professioni, social, collezioni, impostazioni, menu di gioco) |
| `map` | `WorldMapFrame:IsShown()` (Q7) |
| `transport` | `UnitOnTaxi`; per navi e zeppelin non si conosce un'API: il personaggio è **trasportato** se la sua posizione sulla mappa cambia mentre `GetUnitSpeed` è 0 (vale per altri 3 s dall'ultimo campione) (Q6) |
| `cinematic` | `CINEMATIC_START/STOP`, `PLAY_MOVIE`/`STOP_MOVIE`, `InCinematic`, `IsInCinematicScene`, `CinematicFrame` e `MovieFrame`; una fine persa si riconosce dal frame nascosto |
| `dead` | `UnitIsDeadOrGhost("player")` |

### 15.4 Presentazione

**Riferimento (D-49, ✅ 2026-11-29).** La struttura viene dalle animazioni di promozione ranked di League of Legends: l'emblema vecchio si carica, si trasforma, il nuovo si rivela con un lampo e un nastro col nome, il suono cambia per tier e più si sale più la scena è lunga e ricca. Si riprende solo la **struttura**: grafica, forme e suoni sono originali (§14.7).

**Quattro livelli di intensità.**

| Livello | Quando | Forma | Durata | Ferma il gioco |
| --- | --- | --- | ---: | --- |
| 1 · Divisione | IV → III → II → I dello stesso materiale | toast in alto, badge e tacca nuova | 2 s | no |
| 2 · Materiale | un nuovo materiale nella stessa famiglia (Wood → Bone) | pannello centrale, riforgiatura breve | 4–5 s | no, sopra il gioco |
| 3 · Famiglia | la prima volta in una famiglia (Steel → Silver) | scena grande con sfondo oscurato, rito della famiglia completo | 7–8 s | sfondo oscurato |
| 4 · Apex | ogni apex e Legend | cinematica a tutto schermo, unica per apex | 10–15 s | sì (skip dopo 2 s) |

**La riforgiatura, un rito per famiglia.** L'emblema vecchio non sparisce: viene rifatto nel materiale nuovo.

| Famiglia | Rito | Effetti |
| --- | --- | --- |
| Le Origini della Forgia | colpi di martello sull'incudine | scintille, polvere, tre colpi a ritmo |
| Metalli Nobili e Arcani | metallo fuso versato nello stampo | colata luminosa, vapore, rune che si accendono |
| Cuori Cristallini | il cristallo cresce e si sfaccetta | rifrazione, schegge di luce, riflessi colorati |
| Leghe del Mito | fuoco di drago ed elementi | fiamme, braci, onda d'urto |
| Ascensione Eterna | luce cosmica | raggi, stelle, ali o corona che si aprono; Legend con aura iridescente |

**Sequenza tipo (livelli 2–4).** Carica (l'emblema vecchio pulsa) → rito della famiglia → lampo → rivelazione dell'emblema nuovo (scale 0.6 → 1.0 con lieve rimbalzo) → nastro con il nome del rank e la divisione → testo con la categoria e i PP → uscita. Il livello 1 mostra solo badge, tacca e nome.

**Discesa di un apex.** Quando il reset settimanale toglie un apex (§13.3), parte un'animazione di discesa: l'emblema si spegne, perde il bagliore e si riforma nel rank inferiore, con un suono in tono minore e il testo "<apex> perso · ora <rank>" e i PP che mancano per riprenderlo. Il titolo resta nell'albo (§6.5).

**Solo per sé.** Le celebrazioni non vengono trasmesse: gli altri vedono soltanto il badge aggiornato.

**Tecnica.** Gli addon non possono riprodurre video: ogni scena è fatta di **strati** (cornice, materiale, simbolo di categoria, anello della famiglia, numero, bagliori, particelle) animati con `AnimationGroup` (alpha, scale, rotazione, traslazione, flipbook leggeri) e blend additivo per le luci. Un'animazione disegnata fotogramma per fotogramma non è ammessa: per 35 rank peserebbe centinaia di MB. "Riduci effetti" (§18) toglie particelle, lampi e scuotimenti.

**Prototipo prima del Lua.** Lo step M3.1 ha consegnato il prototipo nel browser, [`docs/prototypes/celebrations.html`](../prototypes/celebrations.html): una pagina sola senza indirizzi esterni (si apre con un doppio clic), con i quattro livelli, i cinque riti, Legend e la discesa, forme segnaposto nei colori delle famiglie, "Riduci effetti", "Alto contrasto", la Durata e la linea del tempo di §15.4.1 ([ui-style.md §12](ui-style.md)). ✅ **Approvato dal proprietario il 2026-11-30**: è il riferimento di M3.9 per tempi, fasi (carica, rito, lampo, rivelazione, nastro, uscita), riti e discesa; `Tests/test_celebration_views.lua` confronta la sua costante `TL` con `Celebrations/Timeline.lua`.

#### 15.4.1 Linea del tempo (M3.1)

Secondi dall'inizio della scena con la Durata predefinita (7,5 s). Le fasi si sovrappongono dove indicato: il lampo copre l'inizio della rivelazione, il nastro la fine. Il prototipo usa questa tabella (costante `TL`); M3.9 la porta in `Celebrations/Timeline.lua`. Strati, misure e colori sono in [ui-style.md §7](ui-style.md).

| Fase | L1 · Divisione (2 s) | L2 · Materiale (4,5 s) | L3 · Famiglia (7,5 s) | L4 · Apex (12 s) | Legend (15 s) | Cosa succede |
| --- | --- | --- | --- | --- | --- | --- |
| Entrata | 0–0,25 | 0–0,3 | 0–0,6 | 0–1,0 | 0–1,0 | dissolvenza; L1 scende di 24 punti; L3 e L4 oscurano lo schermo (0,6 e 0,75) |
| Pip nuovo | 0,25–0,55 | — | — | — | — | il pip della divisione nuova compare (scale 0 → 1,3 → 1) |
| Riflesso | 0,4–0,9 | dopo la rivelazione | dopo la rivelazione | dopo la rivelazione | dopo la rivelazione | banda di luce che attraversa il badge o l'emblema |
| Carica | — | 0,3–1,0 | 0,6–1,6 | 1,0–2,5 | 1,0–2,5 | l'emblema vecchio pulsa due volte e si illumina; L4 sale di 18 punti e i raggi si accendono |
| Rito | — | 1,0–2,4 (un battito) | 1,6–4,4 | 2,5–6,5 | 2,5–9,5 | il rito della famiglia nuova (tabella sopra); L2 ne mostra un battito (un colpo di martello, una colata breve…) |
| Lampo | — | 2,4–2,65 | 4,4–4,7 | 6,5–6,9 | 9,5–9,9 | lampo bianco `ADD`; da L3 anche l'onda d'urto e la raffica di particelle |
| Rivelazione | — | 2,5–3,0 | 4,6–5,3 | 6,9–8,0 | 9,9–11,0 | l'emblema nuovo: scale 0,6 → 1,06 → 1,0; L3 l'anello della famiglia si stringe; L4 ali e corona si aprono; Legend l'aura iridescente |
| Nastro | — | 2,9–3,3 | 5,2–5,8 | 8,0–8,8 | 11,0–11,8 | il nastro si apre e mostra il rank e la divisione |
| Testo / frase | — | 3,3–3,6 | 5,6–6,2 | 8,8–9,6 | 11,8–12,6 | categoria e PP; L3 il sopratitolo "Nuova famiglia"; L4 la frase dell'apex |
| Hall of Prestige | — | — | — | 9,6–10,4 | 12,6–13,4 | "Il tuo nome entra nella Hall of Prestige" e la posizione nella fascia |
| Fermo | 0,9–1,6 | 3,6–4,0 | 6,2–6,9 | 10,4–11,2 | 13,4–14,2 | — |
| Uscita | 1,6–2,0 | 4,0–4,5 | 6,9–7,5 | 11,2–12,0 | 14,2–15,0 | dissolvenza |

**Discesa di un apex (6 s, forma del livello 3):** entrata 0–0,5 (schermo a 0,6) · si spegne 0,5–2,0 (il bagliore cala, i colori si spengono, le ali si chiudono) · si incrina 2,0–3,2 (la corona si crepa e cade in frammenti lenti) · si riforma 3,2–4,2 (l'emblema del rank inferiore, scale 1 → 0,94 → 1 senza rimbalzo) · testo 4,2–5,4 (nastro "<apex> perso · ora <rank>" e i PP per riprenderlo) · uscita 5,4–6,0.

**Skip** a 2 s reali dall'inizio, per L2, L3, L4 e la discesa; ESC chiude con una dissolvenza di 0,3 s. **Durata** (🟡 [Q35](SPEC-11-risks-open-questions.md)): l'impostazione di §14.6 (3–15 s, predefinita 7,5) moltiplica tutti questi tempi per `durata / 7,5`, tranne L1 (2 s fissi) e lo skip (2 s). **Riduci effetti** non cambia i tempi: toglie particelle, lampi (al loro posto una dissolvenza incrociata di 0,2 s), scosse, onde, la rotazione dei raggi, i riflessi e il rimbalzo ([ui-style.md §8.2](ui-style.md)).

**Particelle al massimo:** L2 24, L3 48, L4 e Legend 96, la discesa 30; nessuna con "Riduci effetti". **Combinata** (Q4): il livello più alto tra le promozioni, con le altre come badge sotto il nastro ([ui-style.md §7.4](ui-style.md)).


#### 15.4.2 Come lo disegna M3.9

`Celebrations/Player.lua` è il riproduttore della coda (`Queue.SetPlayer`, registrato al `PLAYER_LOGIN` con lo switch acceso): sceglie la forma con `Timeline.Form` (divisione e riassunto → L1, materiale → L2, famiglia → L3, apex → L4 o Legend, discesa) e la vista: `ToastView` (L1, strata `HIGH`, il mouse lo attraversa), `PanelView` (L2), `SceneView` (L3), `CinematicView` (L4 e Legend, strata `FULLSCREEN_DIALOG`, schermo a 0,75 con vignetta, prende il mouse) e `DemotionView`. Strati e sequenza comuni sono in `Celebrations/Stage.lua`, i cinque riti in `Celebrations/Rites.lua`, gli strumenti (regista della scena, animazioni, particelle, emblema) in `Celebrations/Fx.lua`. Ogni parte che si muove è una texture animata da `AnimationGroup` (alfa, scala, rotazione, traslazione, flipbook); il riempimento del rito nobile e il ciclo di tinta di Legend avanzano con il regista. Il regista guarda l'orologio con una ripetizione di `ns.Timers` solo mentre una scena è in corso (nessun `OnUpdate`, SPEC-01 §17); `Suspend` mette in pausa i gruppi e nasconde la scena, `Resume` la riprende dal punto.

- **Skip:** un frame proprio prende la tastiera solo mentre è in scena un livello 2–4 o la discesa con `cel.skip` acceso, fuori dal combattimento. `OnKeyDown` lascia passare ogni tasto (`SetPropagateKeyboardInput(true)`) tranne ESC dopo 2 s reali: allora lo trattiene e la scena sfuma in 0,3 s, e la coda riceve `skip`. Al `PLAYER_REGEN_DISABLED` il frame si nasconde (nascondere un proprio frame è permesso) e nessuno chiama `SetPropagateKeyboardInput` finché il combattimento non finisce.
- **Anteprima:** `/azp celebrate test <livello>` (`division`, `material`, `family`, `apex`, `legend`, `demotion`) esiste in ogni build con lo switch acceso, perché la usa l'anteprima delle Impostazioni; mostra una promozione di Delver come nel prototipo, fuori dalla coda; rifiuta in combattimento e mentre è in scena una celebrazione vera, e si ferma se inizia un combattimento.
- **Suoni:** `Celebrations/Sounds.lua`, due set (`discreet` predefinito, `epic`) e il canale (Q5), file `Media/Sounds/<set>/<cue>.ogg` con `<cue>` = `division`, `material_<famiglia>`, `family_<famiglia>`, `apex_<rank>` (con "Fanfara degli apex" spenta: `family_ascension`), `demotion`; suona il pip nuovo (L1), il lampo (L2, L3), l'inizio del rito (apex) o l'inizio della discesa, tramite `Compat.Sound`. Nessun file è ancora nel pacchetto (`Sounds.FILES` vuota): finché non arrivano i suoni definitivi non suona nulla, e una celebrazione non aspetta mai un suono.
- **Texture degli effetti:** `tools/make_effects.py` disegna `Media/Effects/` (arte riservata, D-51; [ui-style.md §7.1, §7.3](ui-style.md)).

Le note seguenti vengono dal documento v0.4, prima di D-49; dove dicono altro valgono §15.4.1 e [ui-style.md §7](ui-style.md) (misure, strati, tempi).

**Pannello (rank ordinari):** frame centrale ~420×260, fuori dalla zona dei frame di combattimento.

- 0–0.4 s: fade-in.
- 0.4 s: badge con scale 0.6→1.0.
- Testo: "DELVER · Gold II" e sotto "Delver ha raggiunto Gold II" più i PP.
- Particelle con texture flipbook.
- Fade-out negli ultimi 0.6 s.

**Cinematica (apex e Legend):** overlay a tutto schermo, `FULLSCREEN_DIALOG` strata.

- Sfondo che oscura gradualmente (alpha 0.75).
- Badge grande al centro, raggi e particelle, nome del rank in font decorativo.
- Sottotitolo con la frase del rank.
- Si aggiunge "Il tuo nome entra nella Hall of Prestige" e la posizione nella fascia (es. "Aspect · 12° di 100").

**Skip:** dopo 2 s appare "Skip [ESC]" in basso, discreto. ESC viene intercettato da un frame `OnKeyDown`, attivo solo durante la celebrazione, che **propaga** gli altri tasti. Tutto questo avviene sempre fuori dal combattimento, quindi `SetPropagateKeyboardInput` è utilizzabile.

**Suoni:** `PlaySoundFile` con file `.ogg` originali in `Media/Sounds`: un jingle per livello e per famiglia (≤ 2 s) e uno per apex (≤ 6 s), più la discesa. Sono **generati con uno strumento AI** di cui si controllano i termini d'uso, poi tagliati e normalizzati a mano (D-49); tutti i diritti riservati. Il volume per singolo suono non è controllabile, quindi l'opzione equivalente è la scelta del canale audio e del set di suoni.
