# Categorie

*English: [[Categories|Categories]]*

> **Stato: non ancora attive.** Nella `v0.1.0` e nella versione di sviluppo attuale nulla di ciò che fai nel gioco dà punti: ogni tracker di categoria resta spento fino a una versione di prova successiva, e nessuno è stato provato nel gioco vero. Questa pagina descrive come conterà ogni categoria, e cresce man mano che i tracker vengono scritti.

I punti sono i **Prestige Points** (PP). Ogni categoria ha il suo totale e il suo rank. Le frazioni di punto si scartano.

## Regole valide per tutte le categorie

- **Mentre sei boostato non guadagni nulla.** Se un giocatore di 10 o più livelli sopra di te ti sta portando, i punti di quel momento valgono zero. Una ricompensa "prima volta" ottenuta così resta consumata. Dal livello 51 la regola non si applica più.
- **I contenuti molto sotto il tuo livello valgono meno.** Se ciò che hai fatto è di 10 o più livelli sotto di te, i punti basati sul suo livello si dividono per la differenza di livello.
- **Il tempo non si premia.** Conta solo ciò che completi.

## Delver: dungeon e raid

**Non ancora attiva.**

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

## Altre categorie

Vanguard, Pathfinder, Adventurer, Diplomat, Artisan, Merchant e Steward si aggiungono qui man mano che vengono scritte.
