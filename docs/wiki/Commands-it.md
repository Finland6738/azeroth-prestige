# Comandi

*English: [[Commands|Commands]]*

> **Stato: `v0.1.0`, una prima versione di prova: solo comandi, ancora nessuna finestra.** Questa pagina elenca ciò che l'addon fa oggi; non è ancora stato provato nel gioco vero.

I comandi si scrivono in chat. `/azp` e `/prestige` sono lo stesso comando: usa quello che preferisci.

| Comando | Cosa fa |
|---|---|
| `/azp` | L'elenco dei comandi |
| `/azp help` | L'elenco dei comandi |
| `/azp stats` | I tuoi punti e i tuoi rank |
| `/azp debug` | Un rapporto da copiare in una segnalazione |

Un comando che non esiste risponde con un breve messaggio che rimanda a `/azp help`. Le maiuscole non contano (`/azp HELP` funziona).

## I tuoi punti: `/azp stats`

Per ognuna delle otto categorie mostra il tuo tier e la divisione, i tuoi Prestige Points (PP) e quanti ne mancano per la divisione successiva. Poi mostra il tuo **Global Prestige**, con il numero di categorie a Silver IV o più (ognuna lo alza), e quanti eventi ha registrato il personaggio, con la dimensione approssimativa dei dati salvati.

I nomi di categorie e tier sono in inglese in tutte le lingue.

In questa versione l'addon non guarda ancora ciò che fai nel gioco, quindi un personaggio parte e resta a Wood IV con 0 PP. Le prime attività che danno punti arrivano con le prossime versioni di prova.

## Segnalare un problema: `/azp debug`

Apre una finestra con un rapporto tecnico già selezionato: premi **Ctrl+C** per copiarlo, poi incollalo nella tua segnalazione. **Esc** chiude la finestra. Il rapporto dice le versioni dell'addon e del gioco, la lingua, lo stato dell'addon e i suoi ultimi errori. **Non contiene nomi di personaggi, nomi di realm né cartelle** del tuo computer. È sempre in inglese. Se la finestra non si apre, il rapporto viene scritto in chat.

## Solo build di sviluppo: `/azp sim`

`/azp sim` esiste solo per chi sviluppa l'addon, in una copia installata dal codice sorgente. In una versione pubblicata risponde che il comando è solo per le build di sviluppo.

| Comando | Cosa fa |
|---|---|
| `/azp sim <regola> [n]` | Aggiunge `n` eventi finti (da 1 a 50, 1 se non lo scrivi) di una regola, per esempio `/azp sim DEL_BOSS 5` |
| `/azp sim clear` | Toglie tutti gli eventi finti e ricalcola i punti |

Gli eventi finti contano nei tuoi punti, così le schermate si possono provare, ma non sono mai considerati affidabili e non vengono mai inviati ad altri giocatori. Seguono le stesse regole di quelli veri: se risulti potenziato da altri (boost) danno 0 punti, e la risposta dice perché.

## Lingua

Le risposte sono nella lingua del tuo client di gioco: in **italiano** su un client italiano, in **inglese** su tutti gli altri.

## Vedi anche

- [[Installazione|Installation-it]]

[[Torna alla pagina iniziale|Home-it]]
