# Installazione

*English: [[Installation|Installation]]*

> **Stato: `v0.3.0`, una versione di prova.** Lo zip ha la finestra, le celebrazioni e quattro [[categorie|Categories-it]]; diverse regole non danno ancora punti. Questa versione non è stata verificata nel gioco vero.

Azeroth Prestige è solo per **World of Warcraft: Forever** (Interface 16001).

## Da una versione pubblicata

Dalla prima versione di prova (`v0.1.0`) lo zip è nella [pagina Releases](https://github.com/Finland6738/azeroth-prestige/releases):

1. Chiudi il gioco, oppure preparati a un `/reload`.
2. Estrai lo zip in `<WoW folder>/_forever_/Interface/AddOns`. Devi ottenere una sola cartella, `AzerothPrestige`, con `AzerothPrestige.toc` direttamente dentro.
3. Avvia il gioco e controlla che **Azeroth Prestige** sia abilitato nella lista degli AddOn.
4. Scrivi `/azp help` in chat: compare l'elenco dei [[comandi|Commands-it]]. Scrivi `/prestige` per aprire la [[finestra|Interface-Tour-it]].

Le librerie che servono sono dentro lo zip. Non è richiesto nessun altro addon.

## Dal codice sorgente

È per chi aiuta nello sviluppo. Il download dal pulsante verde **Code** del repository non funziona così com'è, perché le librerie non sono salvate lì. Segui [Installing from a checkout](https://github.com/Finland6738/azeroth-prestige/blob/main/CONTRIBUTING.md#installing-the-addon-from-a-checkout) nella guida per chi contribuisce (in inglese).

## Aggiornare e rimuovere

Per aggiornare, sostituisci la cartella `AzerothPrestige` con quella nuova. Per rimuovere l'addon, cancella quella cartella. I dati salvati stanno a parte, nella cartella `WTF` del gioco: i dati dell'account (i tuoi personaggi, le impostazioni) sono condivisi da tutti i personaggi dell'account, e ogni personaggio ha i suoi punti e la sua cronologia. Un aggiornamento converte da solo i dati salvati quando il loro formato cambia, e lo dice una volta in chat: i tuoi punti restano, ma un rank o il Global Prestige possono apparire diversi. Se la conversione non riesce non perdi nulla: l'addon mostra i tuoi punti ma non salva nulla di nuovo, e ti chiede di segnalarlo con `/azp debug`.

Se torni a una versione più vecchia dopo che una più nuova ha salvato i tuoi dati, la versione vecchia non li capisce e non li tocca: mostra i tuoi punti ma non cambia e non salva nulla, e lo dice una volta in chat ("I tuoi dati salvati vengono da una versione più nuova di Azeroth Prestige…"). Reinstalla la versione più nuova per andare avanti.

## Un personaggio nuovo con un nome vecchio

Il gioco conserva il file salvato di un personaggio in base al **nome**. Se cancelli un personaggio e ne crei uno nuovo con lo stesso nome, il gioco può dare al nuovo il file del vecchio. Quando l'addon se ne accorge, il personaggio nuovo **parte da zero**: punti suoi, cronologia sua, e le attività una tantum di nuovo da guadagnare. Le tue impostazioni restano.

**Non si cancella nulla.** I dati del vecchio personaggio restano da parte nello stesso file, e la chat lo dice una volta ("Questo personaggio ha lo stesso nome di uno che avevi prima…"). Non c'è un comando per riprenderli. Ogni personaggio che ricrei viene conservato, quindi il file cresce un po' ogni volta.

L'addon sta attento a non toglierti i punti per sbaglio: lo fa solo quando il personaggio nuovo ha un **livello più basso** di quello raggiunto dal vecchio. Se muori al livello 1 e ricominci dal livello 1, o giochi il nuovo senza l'addon fino al livello del vecchio, non può distinguerli e i punti vecchi restano. Non è ancora stato provato nel gioco vero.

[[Torna alla pagina iniziale|Home-it]]
