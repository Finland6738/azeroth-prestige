# Fiducia e verifica

*English: [[Trust and Verification|Trust-and-Verification]]*

> **Stato: non ancora attiva.** Il codice è nell'addon ma è spento: nessuna versione manda o riceve nulla, nessuno conferma nulla, e la pagina Profilo mostra "—" per la quota verificata. Si accenderà insieme ai badge, in una versione successiva. Nulla di questa pagina è stato provato nel gioco vero.

Azeroth Prestige non ha un server. I file di un addon stanno sul tuo computer, quindi chiunque potrebbe modificarli e darsi dei punti. L'addon non può impedirlo. Può però mostrare **quanto di un profilo è confermato da qualcun altro o dal gioco**: la **quota verificata**.

## Che cosa conta come verificato

| Che cosa hai fatto | Verificato? |
| --- | --- |
| Quest, reputazioni, aree e zone, punti di volo, abilità e ricette | **Sì, sempre**: li conosce il server del gioco. Non cambia nulla se li hai fatti con l'addon o prima |
| Boss e run di dungeon o raid | **Sì, quando qualcuno li conferma**: un altro giocatore con l'addon che era lì |
| Boss senza nessun altro con l'addon, segreti | No |
| Boss confermati prima dell'export, in un profilo [[importato da un testo|Backup-and-Restore-it]] | **Non finché c'è il segno "importato"**: chi scrive un testo può scrivere anche i testimoni |

La quota verificata è la parte dei tuoi punti che è verificata, in percentuale, per ogni categoria e in totale. Giocare da soli non è una colpa: una quota bassa **non toglie né punti né rank**. Solo i rank apex, che non ci sono ancora, chiederanno una quota del 60% nella loro categoria.

## Come si conferma un boss

1. Il tuo gruppo uccide un boss. Ogni giocatore con l'addon registra i propri punti, come sempre.
2. Pochi secondi dopo, o quando il gioco sblocca la chat dopo il combattimento, il tuo addon dice **al gruppo** "ero a questo boss". Tu non devi fare né cliccare nulla.
3. Chi ha registrato lo stesso boss alla stessa ora scrive il tuo nome accanto al suo evento, e tu scrivi il suo.

Una conferma dice che due giocatori erano **lì insieme**. Non dice nulla dei punti, e non li cambia mai. Se il gioco si chiude prima che il messaggio parta, si perde quella conferma e nient'altro.

Non contano mai:

- **i tuoi personaggi**: uno del tuo account non può confermarne un altro, nemmeno con un nome vecchio;
- i messaggi che non arrivano dal tuo gruppo, raid o gruppo di istanza.

**Un testimone copre al massimo un quinto dei tuoi eventi confermati** (i primi 5 contano sempre). Se giochi sempre con lo stesso amico, è verificato circa il 20% dei tuoi boss; con quattro compagni fissi, circa l'80%.

## Chi può controllare

Chi apre il tuo profilo dettagliato vede quanti punti sono verificati e al più 10 eventi confermati, con il nome di un testimone. Il suo addon può chiedere **direttamente al testimone**: la risposta arriva da quel giocatore, quindi non puoi inventarla tu. Conta solo un sì: un testimone che non è in gioco, o che ha reinstallato l'addon, non vale contro di te.

## Che cosa sanno di te gli altri

- Il tuo gruppo: che eri al boss, e lo ha visto.
- Chi apre il tuo profilo dettagliato: al più 10 nomi di giocatori che hanno confermato i tuoi boss, con il boss e l'ora.
- Chi lo chiede con nome, boss e ora giusti: se eravate lì insieme.

Gli ultimi due seguono l'impostazione del **profilo dettagliato**: se è spenta, nessun nome esce dal tuo computer e nessuna domanda riceve risposta. La quota verificata resta visibile insieme ai tuoi rank. L'impostazione è nelle [[Impostazioni|Settings-it]], sezione **Privacy**, che compare quando tutto questo si accende; vedi [[Privacy e dati|Privacy-and-Data-it]].

I nomi degli altri restano nei tuoi dati salvati, e non compaiono mai nel rapporto di `/azp debug`.

## Che cosa non può fare

Due account della stessa persona possono confermarsi a vicenda, e un addon modificato può dichiarare qualsiasi percentuale. Il limite per testimone e le domande ai testimoni lo rendono più difficile, non impossibile. L'addon lo dice, invece di promettere di più.

[[Torna alla pagina iniziale|Home-it]]
