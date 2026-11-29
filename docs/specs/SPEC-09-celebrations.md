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
| D-49 | **Prototipo nel browser** (scena animata con tempi, luci e particelle) approvato dal proprietario prima dell'implementazione in Lua (M3.1) | ✅ 2026-11-29 |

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

- **Combinazione:** le promozioni arrivate entro 3 s l'una dall'altra, o accumulate mentre la coda è bloccata, si fondono in **una sola celebrazione**, con ordine: Global prima, poi le categorie in ordine di importanza del rank. Se una delle promozioni è l'ingresso o la salita in un apex, la celebrazione è cinematica. Gli spodestamenti non generano celebrazioni, solo un toast ([§13.3](SPEC-07-leaderboards-hall.md)).
- **Persistenza:** la coda sta in `CharDB.celebrationQueue` e sopravvive a `/reload` e logout. Le celebrazioni rimaste in coda per più di 24 h vengono riassunte in un toast.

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

**Prototipo prima del Lua.** Lo step M3.1 consegna un prototipo nel browser con una scena per livello e una discesa; il proprietario lo approva prima di M3.9.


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
