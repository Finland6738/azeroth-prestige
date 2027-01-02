# Comandi

*English: [[Commands|Commands]]*

> **Stato: `v0.3.0`, una versione di prova.** Questi comandi non sono stati verificati nel gioco vero per questa versione.

I comandi si scrivono in chat. `/azp` e `/prestige` sono lo stesso comando, con una differenza: `/prestige` **da solo** apre e chiude la [[finestra|Interface-Tour-it]], mentre `/azp` da solo elenca i comandi. Con delle parole fanno la stessa cosa.

| Comando | Cosa fa |
|---|---|
| `/azp` | L'elenco dei comandi |
| `/azp help` | L'elenco dei comandi |
| `/prestige` | Apre o chiude la finestra |
| `/azp stats` | I tuoi punti e i tuoi rank |
| `/azp stats <categoria>` | Una categoria con i suoi ultimi eventi, per esempio `/azp stats delver` |
| `/azp debug` | Un rapporto da copiare in una segnalazione |
| `/azp export` | I punti e la storia di questo personaggio come testo, da copiare e conservare (nuovo, non ancora in una versione pubblicata: vedi [[Copia e ripristino|Backup-and-Restore-it]]) |
| `/azp import` | Rimette a posto un testo esportato: lo incolli, vedi che cosa cambierebbe, dici di sì |
| `/azp import undo` | Torna a prima dell'ultimo import, per 7 giorni |
| `/azp celebrate test <livello>` | L'anteprima di una celebrazione |
| `/azp privacy` | Che cosa esce dal tuo computer (**non ancora attivo**: compare con la rete, vedi [[Privacy e dati|Privacy-and-Data-it]]) |

Un comando che non esiste risponde con un breve messaggio che rimanda a `/azp help`. Le maiuscole non contano (`/azp HELP` funziona).

## I tuoi punti: `/azp stats`

Per ognuna delle otto categorie mostra il tuo rank e la divisione, i tuoi Prestige Points (PP) e quanti ne mancano per la divisione successiva. Una categoria che l'addon non conta ancora dice *non ancora contata*. Poi mostra il tuo **Global Prestige**, con il numero di categorie a Silver IV o più (ognuna lo alza), e quanti eventi ha registrato il personaggio, con la dimensione approssimativa dei dati salvati.

I nomi di categorie e rank sono in inglese in tutte le lingue. La scala ha 26 rank di materiale da Wood a Dragonite, ognuno con quattro divisioni (vedi [[Home|Home-it]]); Silver IV parte da 7 270 PP.

`v0.1.0` aveva una scala più vecchia, di 22 tier. I dati salvati da quella versione passano alla nuova scala al primo login: i punti restano gli stessi, il rank più alto salvato per ogni categoria non scende mai e `/azp stats` mostra il rank che i tuoi punti raggiungono sulla nuova scala.

Delver, Pathfinder, Adventurer e Artisan danno punti (vedi [[Categorie|Categories-it]]) e il tuo passato [[si importa una volta|Getting-Started-it]]. Le altre quattro categorie non danno ancora punti.

## Una categoria: `/azp stats <categoria>`

Scrivi il nome della categoria o le sue tre lettere: `/azp stats delver` e `/azp stats DEL` sono la stessa cosa. Le sigle sono VAN, DEL, PAT, ADV, DIP, ART, MER e STE. Mostra:

- il rank, la divisione e i punti della categoria, e quanti punti mancano per la divisione successiva;
- i suoi **ultimi cinque eventi**, dal più recente: quanto tempo fa, il nome dell'attività, lo stesso della [[Cronologia|History-it]] (per esempio *Boss di dungeon sconfitto*), e i punti. Un evento che vale 0 punti dice perché. Un evento arrivato con l'import dice *importato*, e il suo tempo è quello dell'import.

Gli eventi più vecchi di circa un mese si conservano solo come totali, quindi non compaiono. A un nome che l'addon non conosce risponde con l'elenco delle categorie.

## Segnalare un problema: `/azp debug`

Apre una finestra con un rapporto tecnico già selezionato: premi **Ctrl+C** per copiarlo, poi incollalo nella tua segnalazione. **Esc** chiude la finestra. Il rapporto dice le versioni dell'addon e del gioco, gli ultimi errori, la lingua e lo stato dell'addon. **Non contiene nomi di personaggi, nomi di realm né cartelle** del tuo computer: dove ci sarebbe un nome leggi `<name 1>`, `<name 2>`, lo stesso numero per lo stesso nome. È sempre in inglese. Se la finestra non si apre, in chat compaiono le prime 30 righe del rapporto, e un'ultima riga dice quante ne restano fuori: scrivi `/reload` e riprova.

### Quando i dati salvati non si caricano

Se un errore ferma l'addon mentre carica i tuoi dati salvati, una riga in chat lo dice. In quella sessione non viene contato nulla e i tuoi dati salvati non vengono toccati: ciò che avevi è ancora lì. Scrivi `/reload` per riprovare. Se la riga ritorna, `/azp debug` funziona comunque: copia il rapporto in una segnalazione. Ogni altro comando risponde con la stessa riga.

## Provare le celebrazioni: `/azp celebrate test <livello>`

Mostra una celebrazione senza aspettare una promozione: il livello è `division`, `material`, `family`, `apex`, `legend` o `demotion`. Vedi [[Celebrazioni|Celebrations-it]].

## Solo build di sviluppo: `/azp sim`, `/azp export content`, `/azp where`

Questi comandi esistono solo per chi sviluppa l'addon, in una copia installata dal codice sorgente. In una versione pubblicata ognuno risponde che il comando è solo per le build di sviluppo, e il suo codice non è nemmeno nei file pubblicati.

| Comando | Cosa fa |
|---|---|
| `/azp sim <regola> [n]` | Aggiunge `n` eventi finti (da 1 a 50, 1 se non lo scrivi) di una regola, per esempio `/azp sim DEL_BOSS 5` |
| `/azp sim clear` | Toglie tutti gli eventi finti e ricalcola i punti |

Gli eventi finti contano nei tuoi punti, così le schermate si possono provare, ma non sono mai considerati affidabili e non vengono mai inviati ad altri giocatori. Seguono le stesse regole di quelli veri: se risulti potenziato da altri (boost) danno 0 punti, e la risposta dice perché.

| Comando | Cosa fa |
|---|---|
| `/azp export content` | Legge dal gioco i dungeon e i raid con i loro boss e livelli, i boss che hai ucciso con questa copia, le zone con le loro aree, i percorsi di volo che conosci e le tue professioni, e scrive tutto come testo in una finestra come quella di `/azp debug` |
| `/azp export content <parte>` | Solo una parte: `encounters`, `observed` (i boss che hai ucciso), `zones` o `recipes` (le ricette della finestra di professione che hai aperta) |
| `/azp export cancel` | Ferma un export in corso |
| `/azp where` | La tua mappa, la tua posizione su di essa, le aree esplorate lì e una riga pronta per la tabella dei segreti |

Le zone richiedono un minuto o più; il gioco resta fluido e la chat mostra l'avanzamento ogni 10 secondi. Il testo comincia con `AZP-CONTENT` e finisce con `END`: copialo con **Ctrl+C** e incollalo intero, senza cambiarlo, in un issue su GitHub. Il progetto lo trasforma nelle tabelle di dungeon, zone e ricette che danno i punti dei clear, delle zone intere e delle ricette rare; nulla viene preso da siti web. Non contiene nomi di personaggi, gilde o realm.

Ogni parte va fatta con il personaggio giusto:

- `encounters`: con qualsiasi personaggio, perché è uguale per tutti. Su WoW Forever il gioco non dà l'elenco dei boss, quindi questa parte è vuota e i boss vengono da `observed`.
- `observed`: una copia di sviluppo annota ogni boss che finisci in un dungeon o in un raid, con qualsiasi personaggio dell'account, e lo dice in chat a ogni kill. Uccidi **tutti i boss di un dungeon in una sola run**: la run più lunga dà l'elenco dei suoi boss e il boss finale.
- `zones`: elenca solo le aree esplorate dal personaggio che fa l'export. Una zona conta solo quando **due personaggi** ne hanno esplorato tutte le aree, e accanto all'export di un **personaggio nuovo** (livello 1), che mostra ciò che il gioco segna come esplorato fin dall'inizio. Fai l'export di zones con un personaggio nuovo e con almeno due personaggi che hanno esplorato molto. Ogni export porta un numero casuale del suo personaggio e il suo livello, mai un nome. La chat avvisa quando un personaggio ha esplorato troppo poco.
- `recipes`: con ogni personaggio che ha professioni, una volta per professione, con la sua finestra aperta.

Metti tutti i blocchi nello stesso issue: vengono uniti. La [checklist M2](https://github.com/Finland6738/azeroth-prestige/blob/main/docs/checklists/M2.md#the-content-export-once) (in inglese) spiega come incollarlo.

## Lingua

Le risposte sono nella lingua del tuo client di gioco: in **italiano** su un client italiano, in **inglese** su tutti gli altri.

## Vedi anche

- [[Installazione|Installation-it]]

[[Torna alla pagina iniziale|Home-it]]
