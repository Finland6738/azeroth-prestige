# SPEC-08: Interfaccia, badge, ricompense e localizzazione

> Parte della [specifica di Azeroth Prestige](README.md). Nata dal documento unico v0.4 del 2026-11-26, diviso in file nel bootstrap: la numerazione delle sezioni (§) è quella del documento originale, così i rimandi restano validi in tutti i file. Legenda: ✅ confermato dal proprietario · 🟡 proposta valida fino a diversa decisione ([SPEC-11](SPEC-11-risks-open-questions.md)) · 🔍 da verificare in M0.

## 14. UI/UX

### 14.1 Finestra principale (`/prestige`)

Finestra trascinabile (~820×560), stile coerente con la UI Midnight/Forever. Tab:

1. **Profilo**: il proprio, o quello del giocatore selezionato.
2. **Classifiche**
3. **Hall of Prestige**
4. **Cronologia**: ledger leggibile, filtrabile per categoria, con `ruleId` spiegato e PP.
5. **Eventi**: Prestige Events e Commendations (dare e ricevute).
6. **Impostazioni**: anche nel pannello di sistema via `Settings.RegisterCanvasLayoutCategory`.

Accesso anche da pulsante minimappa (LibDBIcon), broker LDB e menu contestuale del giocatore.

**Aspetto e layout (M3.1).** Lo stile, i temi (Prestige predefinito, Nebula, Aurora), la finestra con le schede in alto, le viste di M3 (Profilo, Cronologia, Impostazioni con Info), le misure dei badge e gli strati delle celebrazioni sono in [`ui-style.md`](ui-style.md), che scrive solo le differenze dallo stile di Azeroth Accord. In M3 compaiono le schede Profilo, Cronologia e Impostazioni; Classifiche e Hall of Prestige arrivano con i loro switch in M6, Eventi con il suo.

### 14.2 Profilo a 3 livelli (🟡, proposto in 5.10)

1. **Overview**: nome (con il cognome su WoW Forever), livello, classe, razza, gilda; badge Global grande con rank e PP; griglia 8 categorie (badge, rank, PP, barra verso la divisione successiva); `vr`; apex attuali e sigilli storici.
2. **Category Details** (clic su una categoria): rank, divisione, PP, PP mancanti, data di raggiungimento di ogni tier (timeline), posizione in classifica, PP mancanti per la soglia apex successiva e posizione nella sua fascia.
2b. **Albo dei titoli**: tutti i regni apex del personaggio (titolo, categoria, data di inizio, data di fine o "in corso", durata), ordinati dal titolo più alto.
3. **Statistics**: contatori per regola (boss uccisi, flight path, ricette…), migliori settimane, distribuzione delle attività.

Per gli altri giocatori i livelli 1 e 2 sono disponibili quando si ha la loro testata `PRF` ([SPEC-06 §12.2.3](SPEC-06-network-protocol.md)); con il solo beacon si vedono i rank, senza i PP per categoria. Il livello 3 è disponibile se condividono il dettaglio (Q39): si chiede aprendo il profilo, e fino alla risposta la pagina lo dice. Di un altro giocatore non viaggiano le date dei tier e le ore degli eventi.

### 14.3 Badge: cosa mostrare (✅ 5.22)

- **Default (opzione B):** badge **Global** + badge della **categoria in evidenza** del proprietario. La categoria in evidenza è il rank più alto, oppure quella scelta dal proprietario in `featuredCategory`.
- **Override del viewer:** "Solo Global" · "Global + evidenza" · "Solo una categoria specifica (per tutti)" · "Nessun badge".
- Dimensione, posizione (sinistra o destra del nome, sopra) e opacità sono configurabili.

### 14.4 Superfici dei badge

| Superficie | Implementazione | Note |
| --- | --- | --- |
| **Nameplate** | `NAME_PLATE_UNIT_ADDED/REMOVED` → `C_NamePlate.GetNamePlateForUnit(unit)`; se `plate:IsForbidden()` si salta; texture figlia ancorata alla plate | Nemici e amici fuori dalle istanze. **In istanza le amiche sono forbidden** 🔍 V3 |
| **Tooltip unità** | `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, fn)` | Riga "Prestige: [badge] Gold II (Global) · Delver Diamond IV" e una riga che spiega cosa misura |
| **Target / Focus frame** | Overlay sul ritratto | Funziona anche in istanza |
| **Frame party/raid** | Overlay sui `CompactUnitFrame` e, da M4.10, sui ritratti del party predefinito, creato e posizionato **fuori dal combattimento** | Fallback principale in istanza |
| **Chat** | Message event filter: `\|T<badge>:14\|t` **all'inizio del testo del messaggio**, subito dopo il nome del mittente (perché non prima del nome: sotto, «Fatto in M4.10») | Disattivato se il mittente è secret o la chat è bloccata (chat lockdown) 🔍 V12 |
| **Menu unità** | `Menu.ModifyMenu("MENU_UNIT_PLAYER", …)` → "Apri profilo Prestige", "Dai una Commendation" | — |
| **Inspect / Who / Friends / Guild** | 🟡 fase 2: badge nelle liste gilda e amici | — |

Lookup: `charKey` → `ProfileStore`. Se il dato è assente non si mostra nulla. Un badge non chiede mai dati a un altro giocatore ([D-61](SPEC-00-vision-scope.md)): gli basta l'ultimo annuncio ricevuto ([SPEC-06 §12.2.1](SPEC-06-network-protocol.md)).

**Fatto in M4.8** (tooltip e menu; switch `badges` e `network` spenti). Dove la specifica taceva:

- **Che rank.** Il rank di materiale è il `peak` (non scende mai, [SPEC-02 §6.6](SPEC-02-progression-scoring.md)): di un altro giocatore quello dell'ultimo `HEL`, del proprio quello del ledger. Un apex richiede un posto, che arriva con M6: fino ad allora un badge è sempre un rank di materiale, anche oltre la soglia di Challenger.
- **La categoria in evidenza** è quella scelta dal proprietario (`fc`), altrimenti quella con lo step più alto; a parità la prima nell'ordine della ladder.
- **Chiave del viewer**: `account.settings.badge.mode` = `both` (predefinito), `global`, `none` o l'id di una categoria. La legge solo `Badges/Viewer.lua`, che userà anche M4.9 e M4.10.
- **Proprio personaggio**: dal ledger. Un altro personaggio del proprio account non è mai nello store, quindi non ha badge.
- **Profilo segnato `flagged`** ([SPEC-05 §11.5](SPEC-05-ledger-trust.md)): il badge si mostra come gli altri; il segno riguarda classifiche e apex.
- **Menu**: "Apri profilo Prestige" c'è nei menu dei giocatori (sé, giocatore, nemico, gruppo, raid, amico, gilda; bersaglio e focus solo con l'unità di un giocatore) **solo se c'è una pagina che si può aprire**. Oggi solo il proprio personaggio ne ha una (la scheda Profilo); la pagina di un altro c'è da M4.11 (sotto). Aprire il profilo di un altro chiede il profilo intero (`Sync:Want(key, 2)`, D-61). "Dai una Commendation" arriva con M5.

**Fatto in M4.9** (nameplate, bersaglio e focus, frame compatti di party e raid; switch `badges` e `network` spenti). Nomi e campi dei frame del gioco sono FrameXML e non sono nel dump: sono assunzioni 🔍.

- **Regola unica** (`Badges/Overlay.lua`, [SPEC-01 §9.6](SPEC-01-platform-architecture.md)): un overlay è un frame nostro, figlio del frame del gioco, che il gioco nasconde e sposta con il suo. Si crea, si ancora e si misura solo fuori dal combattimento, oppure quando il client dice che quel frame non è protetto. In combattimento si svuotano soltanto le nostre texture. Se il client non dice se c'è un combattimento, si considera che ci sia. Sui frame del gioco non si scrive nessun campo e nessuna loro funzione è sostituita.
- **Nameplate.** Il pool è quello del client: ogni plate tiene il suo overlay, riusato con lei. Si svuota quando l'unità se ne va e di nuovo quando ne arriva un'altra, così nessuno eredita il badge di chi c'era prima, anche se il client non ha annunciato l'uscita. Una plate forbidden non si tocca mai. Una plate che il gioco protegge aspetta la fine del combattimento; le altre no 🔍 V3.
- **Bersaglio e focus.** Il gioco protegge i due frame: il badge di chi si seleziona **in combattimento** compare alla fine, e quello di prima sparisce subito. Il ritratto si cerca in tre posti; se non c'è, non c'è badge.
- **Frame di gruppo.** `CompactPartyFrameMember1`–`5`, `CompactRaidGroup1`–`8` `Member1`–`5` e `CompactRaidFrame1`, `2`…; l'unità è il campo `unit`. Un hook **dopo** `CompactUnitFrame_SetUnit` dice quando un frame cambia persona: in combattimento il badge sparisce subito e quello nuovo arriva alla fine. Il party predefinito **con i ritratti** non è un frame compatto: ha il suo badge da M4.10.
- **Nomi secret.** In istanza i nomi del gruppo possono essere secret ([SPEC-01 §3](SPEC-01-platform-architecture.md)): senza nome non c'è `charKey`, quindi **non c'è badge**, senza errori. In quel caso in istanza resta solo ciò che il client lascia leggere 🔍 V2.
- **Altri addon.** Con nameplate o frame di gruppo di un altro addon il badge può mancare: gli adapter sono di M7.
- **Novità.** Un badge cambia con `PROFILE_CHANGED`, una promozione, un'impostazione e gli eventi delle unità. Nessun timer gira quando non succede nulla.
- **Impostazioni**: superfici, dimensione, posizione (solo della nameplate) e opacità, in [ui-style §2](ui-style.md); misure e composizione in [ui-style §6](ui-style.md).

**Fatto in M4.10** (chat e ritratti del party; switch `badges` e `network` spenti). I filtri di chat e i frame del party sono FrameXML 🔍: il dump ha solo `ChatFrame_AddMessageEventFilter`; `ChatFrameUtil`, `PartyFrame` e `PartyMemberFrame1`…`4` non ci sono.

- **Dove sta l'icona: all'inizio del testo, non prima del nome.** Un filtro può solo cambiare gli argomenti dell'evento, e il nome mostrato è l'argomento con cui il gioco fa anche il link (rispondi, ignora, invita, copia) e che altri addon leggono. Mettere l'icona lì lo spezzerebbe. L'unico argomento che cambia è il testo, e gli altri 17 tornano come sono arrivati. Il testo originale resta intero dopo l'icona.
- **Quali messaggi**: say, yell, gilda, ufficiali, party, raid (anche l'avviso di raid), istanza, sussurri ricevuti e inviati, canali. I sussurri Battle.net no: il mittente è un account, non un personaggio. Di un sussurro inviato la riga mostra il destinatario, quindi il badge è il suo.
- **Una sola icona**: il Global, o il rank della categoria se il viewer ne ha scelta una; con `none` nessuna. I pip della divisione sono quelli dell'icona da 16 (§14.5), in `_hc` con alto contrasto.
- **Quando il messaggio resta com'è**: mittente o un altro argomento secret; chat bloccata, o il client non lo dice; il nostro canale nascosto (`AzPrestige<n>`), o un canale il cui nome non si legge; mittente sconosciuto o di solo nome (su Forever); superficie spenta; un filtro che va in errore (il messaggio passa intatto, e il log lo dice una volta).
- **Due finestre di chat** chiamano ciascuna il filtro con il testo originale; un testo che ha già la nostra icona non ne riceve una seconda. I filtri di altri addon prima e dopo il nostro continuano a funzionare.
- **Costo**: il testo di ogni icona è tenuto per rank e contrasto, nessuna tabella per messaggio.
- **Party con i ritratti** (`Badges/PartyFrames.lua`): `PartyFrame.MemberFrame1`…`4`, che il gioco può dare di nuovo quando il gruppo cambia, altrimenti `PartyMemberFrame1`…`4`; il posto *i* mostra `party<i>`. Il badge è un'icona sola sul bordo inferiore del ritratto (`.Portrait`, `.portrait` o `PartyMemberFrame<i>Portrait`), con la regola di `Overlay` per i frame protetti e l'impostazione `badge.show.group` dei frame compatti. Senza frame o senza ritratto non c'è badge, senza errori.
- **Impostazione** `badge.show.chat` (predefinita accesa); il controllo è di M4.11.

**Fatto in M4.11** (impostazioni di Badge, Rete e Privacy, pagina di un altro giocatore, `/azp privacy`; switch `badges` e `network` spenti). Dove la specifica taceva:

- **Dove sta la pagina.** Nella scheda **Profilo**, con una riga in testa (*Il mio profilo*, nome, stato della richiesta) e le tre pagine di sempre ([ui-style §5.10](ui-style.md)). Chiudere la finestra torna al proprio profilo. La logica sta in `UI/OtherProfile.lua`, che non disegna nulla: la ridisegna il kit.
- **Quando si può aprire**: `ui` e `network` accesi, la chiave non è un nostro personaggio e di quel giocatore si conserva almeno un `HEL`. Altrimenti la voce di menu non c'è.
- **Una domanda per apertura** ([D-61](SPEC-00-vision-scope.md)): `Sync:Want(key, 2)`. Girare le pagine non chiede; per richiedere si riapre.
- **Che cosa si vede.** Subito ciò che si ha: i rank (`peak`) dal beacon; i PP, `vr` e la distribuzione dalla testata; contatori, settimane, confermati e alt dal dettaglio. Il dettaglio di prima non si mostra se oggi il proprietario non lo condivide. I testimoni si contano in una riga (quanti interpellati hanno detto sì).
- **Confermati** (✅ Q39): boss, data e ora, nome del testimone, e se quel testimone ha detto sì anche a noi. Nessuna altra data: le timeline non ne hanno, e "Ultima" c'è solo per le regole presenti fra gli ultimi eventi inviati.
- **Profilo segnato**: una frase neutra ("Alcuni di questi numeri non corrispondono a quelli che l'addon si aspetta: sono mostrati come ricevuti."), mai un'accusa ([SPEC-05 §11.5](SPEC-05-ledger-trust.md)).
- **Impostazioni**: le card Badge, Rete e Privacy di [ui-style §5.6](ui-style.md). Nessuna voce nasconde il proprio badge agli altri (D-58).

### 14.5 Grafica

- ✅ **Badge piccoli in stile material design** (D-47): ogni rank ha un'**icona originale** disegnata dagli strumenti del progetto (`tools/make_badges.py`, M3.3), mai presa da un set di icone di terzi. Sono **104 icone di materiale** (26 rank × 4 divisioni: l'icona guadagna dettaglio a ogni divisione) e **9 icone apex** senza divisioni. Texture 64×64 (`.tga`, potenza di 2), con una versione da 16 px per la chat. Le emoji del brief sono solo riferimento: i font WoW non le rendono.
- Le divisioni IV–I si rendono anche con **1–4 pip** sotto l'icona (IV = 1 pip, I = 4 pip).
- Ogni icona ha un **pallino del colore della famiglia**: bianco (*Forge Origins*), verde (*Noble and Arcane Metals*), blu (*Crystal Hearts*), viola (*Mythic Alloys*), arancione (*Eternal Ascension*, gli apex).
- I **sigilli storici** "Ex-<apex>" sono 9 piccoli overlay, uno per apex.
- **8 emblemi** di categoria + 1 Global. Il badge composto è l'emblema di categoria accanto all'icona del rank.
- ✅ **Emblemi celebrativi** (D-47): immagini **PNG trasparenti** per le celebrazioni ([§15](SPEC-09-celebrations.md)). Ognuno unisce il **simbolo della categoria** (o del Global) al centro, il **materiale** del rank nella cornice, il **colore della famiglia** nell'anello e la **divisione** in numero romano (gli apex non ne hanno). Si compongono in gioco sovrapponendo strati della stessa dimensione (🟡 Q31 d): così 4 tipi di strato bastano per tutte le 1 017 combinazioni (9 simboli × 113 rank e divisioni).
- Apex: cornice animata con flipbook leggero. Legend: glow pulsante.
- Tutta la grafica deve essere **originale**: niente asset Blizzard ridistribuiti, niente immagini o icone prese dal web.

### 14.7 Pipeline degli asset e art bible (✅, aggiornata il 2026-11-29 con D-47)

Gli asset si producono in due fasi:

1. **Disegnati dal codice (da M3).** `tools/make_badges.py` (step M3.3) disegna con forme vettoriali semplici, senza immagini esterne: le 104 icone di materiale e le 9 apex con pip e pallino della famiglia (sono già quelle definitive, D-47), i sigilli, gli emblemi di categoria e gli strati degli emblemi celebrativi in una prima versione. Bastano per sviluppare e testare tutta la UI.
2. **Rifinitura (da M4, finale in M7.6).** Gli emblemi celebrativi, le cornici del profilo e le particelle si possono rifinire a mano o con strumenti AI seguendo questa art bible (D-32): pulizia dei bordi, palette fissata, leggibilità, esportazione nei formati richiesti. Le icone piccole restano quelle disegnate dal codice.

**Fatto in M3.3** (prima fase, switch `ui` spento). `tools/make_badges.py` disegna 559 file solo da forme scritte nel suo
codice (con Pillow, senza immagini, icone o font esterni), e due esecuzioni danno file identici (`--check`):

- `Media/Badges/`: 506 `.tga` (le icone di rank, apex ed emblemi a 64 × 64, Legend a 128 × 128, e a 16 × 16, ognuna
  anche ad alto contrasto `_hc`; i 9 sigilli a 32 × 32, anche `_hc`), 4,4 MB non compressi;
- `Media/Emblem/`: 53 `.png` 256 × 256 (35 cornici, 9 simboli, 5 anelli bianchi e grigi che il gioco tinge, 4 numeri
  romani: `numeral_4` è IV), 1,2 MB. Se il client non carica i PNG, `LAYER_EXT` in `tools/make_badges.py` e in
  `Badges/Provider.lua` passa a `.tga`.

`tools/check_badges.py` (solo libreria standard, lanciato da `tools/check_docs.py`) controlla i file e le dimensioni e misura le regole di
leggibilità: il nucleo di ogni pallino a 16 px ha esattamente il colore della famiglia, dentro un anello pieno del
contorno, con contrasto di almeno 3:1 (il minimo è 4,0:1, viola) e colori di famiglia distanti almeno 25 (CIE76; il
minimo è 45, blu e viola); i pip sono contati; in scala di grigi, su fondo scuro e chiaro, senza pallino e pip, ogni
coppia di un insieme differisce in almeno la quota di pixel scritta nel controllo (`--measure` stampa i minimi trovati).
Gli strati degli effetti (raggi, ali, corona, riflesso, onda d'urto, strumenti dei riti, particelle) **non** sono in
M3.3: li disegna M3.9, che li anima.

**Specifiche tecniche**

| Asset | Quantità | Formato | Dimensioni |
| --- | --- | --- | --- |
| Icone dei rank di materiale | 104 (26 × 4 divisioni) | `.tga` 32-bit con alpha | 64×64 (+ 16×16 per la chat) |
| Icone apex | 8 | idem | 64×64 + flipbook 4×4 frame (256×256) |
| Icona Legend | 1 | idem | 128×128 + flipbook |
| Sigilli storici "Ex-apex" | 9 | idem | 32×32 overlay |
| Emblemi categoria + Global | 9 | idem | 64×64 (+ 16×16) |
| Varianti ad alto contrasto (`_hc`) | una per ogni file sopra | idem | come il file |
| Strati degli emblemi celebrativi | 35 cornici di materiale (26 + 9 apex), 9 simboli di categoria e Global, 5 anelli di famiglia, 4 numeri romani | `.png` trasparente (🔍 che il client carichi i PNG va provato in gioco nello step degli asset; in caso contrario la pipeline esporta gli stessi strati in `.tga`) | 256×256 |
| Cornici del profilo | 6 | `.tga` 32-bit con alpha | 256×128 |
| Particelle | ~6 | idem | 64×64 flipbook |
| Suoni | ~6 | `.ogg` 44.1 kHz | ordinari ≤ 2 s, apex ≤ 6 s |

**Linee guida di stile**

- **Icone piccole, stile material design**: forme piatte e geometriche, angoli arrotondati, due o tre toni del colore del materiale e un'ombra morbida in basso. Vista frontale, sfondo trasparente, nessun testo e nessuna lettera.
- **Il soggetto è il materiale**, con una sagoma propria: legno grezzo (un ceppo con le venature), osso, pietra squadrata, metalli in lingotti sempre più lavorati, gemme con tagli diversi, ossidiana scheggiata, leghe del mito con rune e riflessi.
- **Dettaglio per divisione**: IV la forma base, III aggiunge un bordo, II un intarsio o un taglio in più, I un ornamento sul vertice e un riflesso. Sotto l'icona i pip (1–4).
- **Pallino della famiglia** in alto a destra, con un contorno scuro che lo rende leggibile su ogni sfondo.
- **Apex**: forma araldica (corona, ali, raggi) in oro sul colore della famiglia, senza pip; Legend con aura iridescente e glow.
- **Emblemi celebrativi**: lo stesso linguaggio a 256 px, con più dettaglio. Il simbolo della categoria al centro, la cornice nel materiale del rank, l'anello nel colore della famiglia, il numero romano della divisione in basso.
- Leggibili a 16 px e con silhouette distinguibili anche in scala di grigi (accessibilità).

**Palette per materiale (colore dominante)**

| Materiale | Colore | Materiale | Colore |
| --- | --- | --- | --- |
| Wood | `#8B5A2B` | Thorium | `#7A3FB0` |
| Bone | `#E3D9C6` | Topaz | `#FFC87C` |
| Stone | `#8A8A8A` | Amethyst | `#9966CC` |
| Copper | `#B87333` | Sapphire | `#0F52BA` |
| Tin | `#A9ACB6` | Emerald | `#2E8B57` |
| Bronze | `#CD7F32` | Ruby | `#C41E3A` |
| Iron | `#5A5F66` | Diamond | `#E8F4F8` |
| Steel | `#7B8FA1` | Obsidian | `#2A1E3A` |
| Silver | `#C0C0C0` | Arcanite | `#E0457B` |
| Gold | `#D4AF37` | Orichalcum | `#D4823A` |
| Platinum | `#A7B4BE` | Elementium | `#FF6A1A` |
| Mithril | `#5FB3C9` | Dragonite | `#1FA37A` |
| Truesilver | `#DDE6EA` | Apex | oro + colore della famiglia |
| Dark Iron | `#2B2B30` | Legend | bianco + aura iridescente |

**Colori dei pallini di famiglia**

| Famiglia | Pallino | Colore |
| --- | --- | --- |
| Forge Origins (*Le Origini della Forgia*) | bianco | `#F4F4F4` |
| Noble and Arcane Metals (*Metalli Nobili e Arcani*) | verde | `#3DBE4E` |
| Crystal Hearts (*Cuori Cristallini*) | blu | `#2F7BE0` |
| Mythic Alloys (*Leghe del Mito*) | viola | `#9B4FE0` |
| Eternal Ascension (*Ascensione Eterna*) | arancione | `#F58A1F` |

**Template di prompt per la rifinitura (solo emblemi celebrativi e cornici, da adattare)**

```
Flat material design game emblem layer, <MATERIALE> frame, <DETTAGLI DEL RANK>,
dominant color <HEX>, simple geometric shapes, soft drop shadow, front view, centered,
transparent background, no text, no letters, clean silhouette readable at small size
```

Esempio Mithril: `MATERIALE = "polished blue-silver mithril"`, `DETTAGLI = "thin engraved border, small inset crystal at the top"`.

### 14.8 Avviso di boost (✅)

La regola anti-boost deve essere sempre evidente, perché può annullare per sempre eventi una tantum:

- **Indicatore permanente** sul pulsante minimappa, sul broker LDB e nella finestra principale mentre lo stato BOOSTED è attivo: icona ⚠ arancione e testo "Boost attivo: i punti sono sospesi".
- Il **tooltip** dell'indicatore spiega il motivo: "Nel gruppo: Thrall (60), tu sei 32" oppure "Aiuto da fuori gruppo: Jaina (58), 45 s rimanenti".
- **Avviso all'ingresso nel gruppo**: se entri in un gruppo con un membro di livello +10, compare un toast con il motivo e il suggerimento "Scoperte e quest completate ora non daranno punti, e quelle una tantum non si potranno recuperare".
- Nella **Cronologia**, gli eventi annullati compaiono barrati con il motivo (`BOOST:G`, `BOOST:A1`…).

Ogni asset generato va controllato prima dell'uso: originalità (nessuna somiglianza con loghi o asset esistenti), termini d'uso dello strumento AI per la distribuzione, leggibilità a 16 px.

### 14.6 Impostazioni principali

| Sezione | Opzioni |
| --- | --- |
| Badge | Modalità (§14.3), superfici attive, dimensione, posizione, opacità. Il proprio badge **non si può nascondere** agli altri (✅ D-58) |
| Celebrazioni | Durata (3–15 s, default 7.5), skip abilitato, condizioni di rinvio ([§15.3](SPEC-09-celebrations.md)), anteprima |
| Suoni | On/off, canale audio (Master/SFX/Dialog), set suoni (Discreto/Epico), suono per apex on/off |
| Rete | Partecipa al canale realm on/off (`account.settings.net.channel`, default on, ✅ Q42), rilancio profili on/off, livello traffico (Basso/Normale, `account.settings.net.traffic`, default Normale) |
| Privacy | Condividi il profilo dettagliato (livello 3) on/off (`account.settings.net.detail`, default on, ✅ Q39), accetta Commendations on/off, accetta inviti a eventi, **mostra pubblicamente i miei alt** (opt-in per personaggio, default off) |
| Debug | Log level, `/azp stats`, export diagnostico |

M3 consegna Celebrazioni, Suoni, Debug e in più le sezioni **Aspetto** (tema, font, animazioni, effetti, pulsante della minimappa) e **Accessibilità** (alto contrasto, riduci effetti); chiavi, predefiniti e controlli sono in [ui-style.md §2 e §5.6](ui-style.md). Le condizioni di rinvio del combattimento e della schermata di caricamento restano sempre accese (il frame dello skip non può lavorare in combattimento). Badge, Rete e Privacy ci sono da M4.11, con la categoria in evidenza di §14.3 e gli alt; il rilancio dei profili, le Commendations e gli inviti arrivano con i loro passi. Che cosa cambia in rete con ogni interruttore è in [SPEC-06 §12.2.8 e §12.7](SPEC-06-network-protocol.md) (Q39); il rilancio dei profili arriva con M6. Con il canale del reame spento il badge si vede solo in gilda e in gruppo, e la voce lo dice. La Durata, con i quattro livelli di D-49, diventa un fattore sui tempi di [§15.4.1](SPEC-09-celebrations.md) (🟡 Q35).

## 16. Ricompense

Sono solo cosmetiche e solo all'interno dell'addon. L'addon non può assegnare nulla nel gioco, e la wiki lo esclude comunque.

| Traguardo | Ricompensa |
| --- | --- |
| Ogni rank di materiale e divisione | Nuova icona del badge e cornice |
| Gold, Diamond, Dragonite | Bordo del profilo dedicato |
| Apex (detenuto) | Cornice animata, titolo Prestige nel tooltip (es. "Delver Grandmaster") |
| Legend (detenuto) | Glow, titolo "Legend of the Vanguard" |
| Qualsiasi apex ottenuto in passato | Voce permanente nell'albo e nella Hall of Prestige, sigillo storico sul badge, titolo selezionabile in forma storica (es. "Ex-Legend of the Vanguard") |
| Varietà: 4 categorie ≥ Gold | Titolo "Hero of Azeroth" e badge Global speciale |
| Tutte le 8 categorie ≥ Silver | Titolo "Renaissance" |

🟡 Il **titolo Prestige** scelto dal giocatore compare nel suo tooltip e nel profilo, per gli altri utenti addon.

## 18. Localizzazione e accessibilità

- Lingue: **enUS** (base, fallback) e **itIT** al lancio. Struttura pronta per deDE, frFR, esES. Le stringhe stanno in `Locales/*.lua` (pattern AceLocale).
- Nomi di rank e categorie restano in inglese in tutte le lingue (sono nomi propri), con descrizione localizzata.
- Accessibilità:
  - le divisioni sono comunicate da pip **e** numeri romani, non solo dal colore;
  - modalità "alto contrasto" per i badge (e per i testi della finestra e delle celebrazioni, [ui-style.md §8.1](ui-style.md));
  - opzione "riduci effetti" per disattivare particelle e flash nelle cinematiche ([ui-style.md §8.2](ui-style.md)).
- Il tooltip del badge spiega sempre cosa misura (principio della wiki).
