# Copia e ripristino

*English: [[Backup and Restore|Backup-and-Restore]]*

> **Stato: nuovo, non ancora in una versione pubblicata.** Nulla di questa pagina è stato provato nel gioco vero.

Il gioco tiene i tuoi punti in un file sul tuo computer. Se quel file si perde (un computer nuovo, un blocco, il gioco reinstallato), i punti si perdono con lui: l'addon non ha un server a cui chiederli. Per questo puoi **copiare la storia di un personaggio come testo**, tenerla dove vuoi e rimetterla a posto più avanti.

## Fare una copia: `/azp export`

1. Fuori dal combattimento, scrivi `/azp export`. Si apre una finestra e compare il testo, già selezionato. Una storia lunga richiede qualche secondo.
2. Premi **Ctrl+C**, incollalo in un file sul tuo computer e salva. Va bene anche il Blocco note.
3. Tieni il file **fuori dalla cartella del gioco**: un altro disco, una chiavetta, il tuo spazio cloud.

Un testo è un personaggio. Rifallo ogni tanto: una copia contiene ciò che avevi quel giorno. Se l'ultima è di un mese fa, perdi quel mese.

**Che cosa c'è dentro:** i tuoi punti, i rank più alti, la storia e il tempo giocato, con il nome del personaggio. Ci sono anche **i nomi dei giocatori che hanno confermato i tuoi boss**, quindi pensaci prima di darlo a qualcuno. Le impostazioni, gli altri tuoi personaggi e i profili degli altri giocatori non ci sono.

## Rimetterla a posto: `/azp import`

1. Entra con **lo stesso personaggio** e scrivi `/azp import`.
2. Incolla tutto il testo con **Ctrl+V** e premi **Controlla**.
3. L'addon dice che cosa cambierebbe: di chi è il testo e di quando, i tuoi punti adesso e dopo, quanti eventi si aggiungono. **Non è ancora cambiato nulla.**
4. Premi **Importa**, oppure **Annulla**.

Con un import i punti non scendono mai. Ciò che hai guadagnato dopo aver perso il file resta e si aggiunge alla storia vecchia. Se hai ancora i tuoi dati, si aggiunge solo ciò che manca. Lo stesso testo due volte non aggiunge nulla. I rank che tornano non si festeggiano di nuovo.

## Ci hai ripensato: `/azp import undo`

Per **7 giorni** dopo un import puoi tornare ai dati di prima. Ciò che hai guadagnato dopo l'import resta; i punti e i rank arrivati con il testo se ne vanno. Si può annullare solo l'ultimo import.

## Quando un testo è rifiutato

Un testo rifiutato non cambia nulla, e la finestra dice perché. I motivi più comuni:

| L'addon dice | Che cosa fare |
|---|---|
| Il testo è incompleto | Copialo di nuovo dal tuo file, dal primo carattere all'ultimo |
| Il testo è stato modificato dopo l'export | Usa l'originale: basta un solo carattere cambiato |
| Questo testo è di un altro personaggio | Entra con il personaggio del testo. **Se hai perso i dati e poi hai cambiato nome o reame, il testo non si può rimettere** |
| Questo testo è di un personaggio cancellato con lo stesso nome | Un personaggio nuovo non prende i punti di uno vecchio |
| Questo personaggio è più giovane di quello del testo | Come sopra: ha un livello più basso o meno tempo giocato |
| Hai già tutto ciò che c'è in questo testo | Non manca nulla |
| Questo testo viene da una versione più nuova | Aggiorna l'addon |

Gli eventi più vecchi di circa un mese restano solo come totali. Se hai ancora i tuoi dati e incolli un testo vecchio della stessa storia, l'addon non può sapere se i suoi eventi vecchi erano già contati: li lascia fuori e dice quanti sono.

## Il segno "importato"

I punti importati **contano** per i tuoi rank. Gli altri giocatori che aprono il tuo profilo leggono *Ha importato i suoi dati da un testo.* (Da quando si accende la [[rete|Privacy-and-Data-it]]: oggi non si manda nulla.) Non è un'accusa: dice da dove vengono i punti. Finché c'è il segno, i boss confermati da altri prima dell'export contano come non [[verificati|Trust-and-Verification-it]].

Annullare l'import toglie il segno. In una versione successiva se ne andrà anche quando altri giocatori confermano che avevano già visto gli stessi punti.

## Quanto vale il codice di controllo

Il testo finisce con un codice di controllo. Trova un testo **tagliato o cambiato per sbaglio**, o a mano senza troppo impegno. **Non è un sigillo**: il codice dell'addon è pubblico, quindi chi sa programmare può cambiare i punti e ricalcolare il codice. Per questo gli altri vedono il segno.

[[Torna alla pagina iniziale|Home-it]]
