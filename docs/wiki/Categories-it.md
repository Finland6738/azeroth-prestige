# Categorie

*English: [[Categories|Categories]]*

> **Stato: nella `v0.3.0`.** Delver, Pathfinder, Adventurer e Artisan sono attive, insieme all'[[import del tuo passato|Getting-Started-it]]. Alcune regole non danno ancora punti, perché gli elenchi di dati di gioco inclusi nell'addon sono in gran parte vuoti (vedi *Non ancora possibile* sotto ogni categoria). Ciò che l'addon legge dal gioco è **ancora un'ipotesi**: non è stato verificato nel gioco vero. Le altre quattro categorie non si contano ancora.

I punti sono i **Prestige Points** (PP). Ogni categoria ha il suo totale e il suo rank. Le frazioni di punto si scartano.

## Regole valide per tutte le categorie

- **Mentre sei boostato non guadagni nulla.** Se un giocatore di 10 o più livelli sopra di te ti sta portando, i punti di quel momento valgono zero. Una ricompensa "prima volta" ottenuta così resta consumata. Dal livello 51 la regola non si applica più.
- **I contenuti molto sotto il tuo livello valgono meno.** Se ciò che hai fatto è di 10 o più livelli sotto di te, i punti basati sul suo livello si dividono per la differenza di livello.
- **Il tempo non si premia.** Conta solo ciò che completi.

## Delver: dungeon e raid

Danno punti solo i **combattimenti con i boss** e il **completamento di un'istanza**: i nemici comuni non danno nulla. Una ricompensa ripetibile vale per intero ogni volta.

`L` è il livello del boss; per un clear è il livello dell'istanza.

| Cosa fai | Punti | Quante volte |
|---|---|---|
| Sconfiggi un boss di dungeon | L | Ogni volta |
| Sconfiggi un boss di raid | L × 2 (10 giocatori), × 2,5 (20), × 3 (40) | Ogni volta (vale il lockout del gioco) |
| Sconfiggi un boss per la prima volta | L × 3 (dungeon), L × 10 (raid) | Una volta per boss |
| Sconfiggi il boss finale (clear) | L × 2 | Ogni volta |
| Sconfiggi **tutti i boss** dell'istanza nella stessa run (full clear) | L × 3 | Ogni volta |
| Primo full clear di un'istanza | L × 6 | Una volta per istanza |
| Primo full clear di un raid | 2.000 (10 giocatori), 3.000 (20), 5.000 (40) | Una volta per raid |
| Sconfiggi un boss dopo almeno 5 tentativi falliti nella stessa run | L | Una volta per boss |

Un raid di taglia intermedia vale come la taglia più piccola (25 giocatori valgono come 20). I boss rari o di evento non servono per il full clear.

**Esempio.** Un dungeon di livello 55 con 5 boss, completato per intero da un personaggio di livello tra 50 e 60: 275 per i boss + 110 per il clear + 165 per il full clear = **550 PP** ogni volta. La prima volta ottieni anche 825 (le cinque prime sconfitte) + 330 (il primo full clear).

### Quando un boss conta per te

Devono valere tutte queste condizioni:

- sei nel dungeon o nel raid, e l'addon ha visto **iniziare** il combattimento (se arrivi mentre è già in corso, quel boss non conta);
- sei stato presente per almeno **metà** del combattimento. Si toglie solo il tempo in cui sei **assente** (AFK): essere morto, rilasciare lo spirito o essere disconnesso conta comunque come presenza;
- **non sei AFK** quando il boss muore;
- l'addon conosce il livello del boss. Se non lo conosce non registra nulla, e la ricompensa "prima volta" resta disponibile.

Non serve un gruppo, e chi soddisfa le condizioni prende i punti pieni: non si dividono.

Se quando il boss muore sei disconnesso, o il tuo spirito è fuori dall'istanza, l'addon può ancora contarlo se rientri entro un'ora dall'inizio del combattimento, ma solo dove il gioco tiene traccia del boss sconfitto (i lockout dei raid). Nella maggior parte dei dungeon quella uccisione è persa.

### Che cos'è una run

Una run è la tua serie di combattimenti con i boss in un'istanza. Continua se ricarichi l'interfaccia, ti disconnetti o esci a riparare. Ne comincia una nuova quando entri in un'altra istanza o difficoltà, quando affronti un boss che vi avevi già sconfitto (l'istanza è stata resettata), quando passano più di 4 ore tra due combattimenti, o quando cambia il lockout di un raid.

Se manchi un boss della run (sei entrato tardi, o eri assente), puoi comunque ottenere il clear sul boss finale, ma non il full clear. Se **un qualsiasi** boss della run è stato affrontato mentre eri boostato, quella run non dà punti per il clear, il full clear e la ricompensa del raid.

### Non ancora possibile

L'elenco delle istanze e dei boss incluso nell'addon è **ancora vuoto**: sarà riempito a partire dal gioco stesso. Fino ad allora un boss conta solo se il gioco comunica all'addon il suo livello, e i clear non si possono riconoscere.

## Pathfinder: esplorazione

Qui tutto conta **una sola volta** per personaggio: correre avanti e indietro su un confine non dà nulla.

| Cosa fai | Punti | Quante volte |
|---|---|---|
| Scopri una nuova sotto-zona | 25 | Una volta per area |
| Esplori un'intera zona | 300 | Una volta per zona |
| Impari un nuovo flight path | 60 | Una volta per flight path |
| Raggiungi un luogo nascosto scelto per l'addon (un *segreto*) | Da 100 a 500 | Una volta per segreto |
| Esplori un intero continente (tutte le sue zone) | 2.000 | Una volta per continente |

Mentre sei boostato queste cose non danno nulla, e la ricompensa resta consumata.

### Aree e zone

Un'area conta nel momento in cui il gioco ti dice che l'hai scoperta, anche se prosegui di corsa oltre un confine o sei in una grotta con una mappa propria. Passare in un'area che avevi già esplorato non dà nulla (ciò che avevi esplorato prima [[si importa una volta|Getting-Started-it]]). Un'intera zona è completa quando tutte le sue aree sono state contate.

### Flight path

La prima volta che l'addon vede la mappa dei voli di un continente, prende nota dei flight path che conosci già: quelli non sono nuove scoperte (arrivano con l'[[import del tuo passato|Getting-Started-it]]). Da allora in poi ogni nuovo flight path conta quando l'addon lo vede su quella mappa. In quella primissima visita, il flight path appena imparato conta solo se la mappa si apre entro 5 secondi dal messaggio del gioco.

### Segreti

Un segreto conta quando sei a poche iarde da esso: a piedi, vivo e fuori da dungeon e raid. Sorvolarlo su un flight path non conta. L'addon legge la tua posizione una volta al secondo solo mentre un segreto non ancora trovato è entro 500 iarde; più lontano controlla ogni 10 secondi su una mappa che ha segreti, altrimenti mai.

### Non ancora possibile

- L'elenco dei **segreti** incluso nell'addon è **vuoto** finché i luoghi non vengono scelti e misurati in gioco: nessun segreto dà ancora punti.
- L'elenco delle **zone e delle loro aree** è **ancora vuoto**: sarà compilato a partire dal gioco stesso. Fino ad allora contano le singole aree, ma nessuna zona intera e nessun continente si possono riconoscere. Non si importano ancora nemmeno le aree che avevi esplorato prima di installare l'addon: lo saranno, una volta, quando arriverà una versione con l'elenco.
- Le ricompense **Legacy** non si contano: l'addon non sa ancora come leggerle dal gioco.

## Adventurer: quest e reputazione

I punti arrivano solo quando **consegni una quest** e quando **raggiungi un nuovo standing** con una fazione. Accettare o abbandonare una quest non dà nulla.

`L` è il livello della quest, non il tuo.

| Cosa fai | Punti | Quante volte |
|---|---|---|
| Consegni una quest | L × 1,5, almeno 10 | Una volta per quest |
| Consegni una quest elite, di gruppo, di dungeon o di raid | Il doppio (al posto dei punti normali, non in aggiunta) | Una volta per quest |
| Consegni una quest giornaliera, settimanale o ripetibile | Come sopra | Ogni volta |
| Completi una storyline | Da 500 a 2.000 | Una volta per storyline |
| Raggiungi lo standing Friendly con una fazione | 100 | Una volta per fazione |
| Raggiungi Honored | 250 | Una volta per fazione |
| Raggiungi Revered | 600 | Una volta per fazione |
| Raggiungi Exalted | 1.500 | Una volta per fazione |

Se il gioco non comunica all'addon il livello di una quest, la consegna vale il minimo: 10 (20 per una elite). Una quest fatta prima di installare l'addon aspetta invece il suo livello (vedi [[Primi passi|Getting-Started-it]]).

**Esempio.** Una quest di livello 40 vale 60, o 120 se è elite. Per un personaggio di livello 55 è 15 livelli sotto, quindi i 60 diventano 4. Un personaggio di livello 30 che consegna una quest di livello 30 in gruppo con un livello 45 non ottiene nulla; il livello 45, per cui la quest è 15 livelli sotto, ne ottiene 3.

### Boost e quest

Una quest non dà punti se sei boostato quando la consegni, **oppure** se uno dei suoi obiettivi è avanzato mentre eri boostato, anche molto tempo prima. La quest resta consumata: consegnarla di nuovo, dove il gioco lo permette, non dà nulla (una quest giornaliera o ripetibile si giudica di nuovo ogni volta). Se abbandoni la quest e la riprendi, i suoi progressi ripartono da zero, e così il controllo.

Allo stesso modo, uno standing non dà punti se sei boostato quando lo raggiungi, o se parte della reputazione per arrivarci è stata guadagnata mentre eri boostato.

### Reputazione

L'addon prende nota dei tuoi standing la prima volta che vede ogni fazione, e conta ciò che raggiungi **dopo**; gli standing che avevi già [[si importano una volta|Getting-Started-it]]. Uno standing perso e riguadagnato non conta due volte. Il gioco nasconde le fazioni sotto un'intestazione chiusa della lista della reputazione: ciò che raggiungi con una di queste si conta quando torna visibile, se l'addon l'aveva già vista.

### Non ancora possibile

- L'elenco delle **storyline** incluso nell'addon è **vuoto** finché non vengono scelte: nessuna storyline dà ancora punti. Quando una versione le aggiungerà, quelle che avevi già finito si importeranno allora.
- Le ricompense **Legacy** non si contano: l'addon non sa ancora come leggerle dal gioco.

## Artisan: professioni

Questa categoria riguarda i **tuoi** progressi nelle professioni: punti di skill, ricette che impari e oggetti che crei. Tutto conta una sola volta, tranne il rifare una ricetta.

| Cosa fai | Punti | Quante volte |
|---|---|---|
| Guadagni un punto di skill in una professione primaria | 5 | Una volta per punto |
| Guadagni un punto di skill in una professione secondaria | 3 | Una volta per punto |
| Porti una professione al massimo (300) | 1.500 | Una volta per professione |
| Impari una ricetta | 10 + lo skill richiesto / 10 | Una volta per ricetta |
| Impari una ricetta rara (da un drop o dalla reputazione) | Cinque volte tanto (al posto dei punti normali, non in aggiunta) | Una volta per ricetta |
| Crei una ricetta per la prima volta | 20 | Una volta per ricetta |
| La crei di nuovo | 2, sempre meno ogni volta | Limitato, vedi sotto |

Mentre sei boostato queste cose non danno nulla, e una ricompensa che conta una volta sola resta consumata.

### Craft ripetuti

Rifare un craft è l'unica cosa di questa categoria con un limite:

- la **stessa ricetta** dà ogni volta di meno nello stesso giorno: 2, poi 1, poi 1, e nulla dalla quarta ripetizione in poi;
- tutti i craft ripetuti insieme danno al massimo **100 punti al giorno**.

Il giorno è quello del calendario del realm. Punti di skill, ricette e primi craft non hanno limiti giornalieri.

**Esempio.** Crei una ricetta nuova sei volte in un giorno: 20 per la prima, poi 2 + 1 + 1, poi nulla: **24 PP**.

### Punti di skill

L'addon prende nota del tuo skill la prima volta che vede ogni professione, e conta ciò che guadagni **dopo**; i punti che avevi già [[si importano una volta|Getting-Started-it]]. I bonus temporanei o di razza non contano. Ogni punto conta una volta sola: se abbandoni una professione e la reimpari, i punti che avevi già non danno nulla. Una professione imparata più avanti conta dal primo punto, se l'addon la vede quando è ancora a 1.

Raccolta, pesca e disincanto danno punti solo attraverso i punti di skill.

### Ricette e craft

La prima volta che apri la finestra di ogni professione, l'addon prende nota delle ricette che conosci già: quelle non sono ricette nuove (arrivano con l'[[import del tuo passato|Getting-Started-it]]). Da allora in poi una ricetta nuova conta quando la impari, oppure la volta successiva che apri la finestra. Le finestre che mostrano le ricette di un altro giocatore (un link, un membro di gilda) vengono ignorate.

Un craft conta solo per una ricetta che l'addon conosce: una imparata mentre era attivo, o una vista nella finestra della tua professione.

### Non ancora possibile

- L'elenco delle ricette incluso nell'addon contiene per ora quelle di **Conciatura**, lette dal gioco stesso; le altre professioni seguiranno. Il gioco non comunica all'addon lo **skill richiesto** da una ricetta né se è **rara**, quindi per ora ogni ricetta conta come se non richiedesse skill: 10 punti, e nessuna è trattata come rara. Una ricetta contata così non viene ricontata in seguito.
- Il craft **per altri giocatori** arriva in una versione successiva.

## Altre categorie

Vanguard, Diplomat, Merchant e Steward non danno ancora punti; si aggiungono qui man mano che vengono scritte.
