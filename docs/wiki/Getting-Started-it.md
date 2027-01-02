# Primi passi

*English: [[Getting Started|Getting-Started]]*

> **Stato: nella `v0.3.0`.** L'import è attivo, con le categorie Delver, Pathfinder, Adventurer e Artisan. Ciò che legge dal gioco è **ancora un'ipotesi**: non è stato verificato nel gioco vero. Gli elenchi delle zone e delle storyline sono ancora vuoti, quindi in questa versione **le aree esplorate, le zone intere, i continenti e le storyline non si importano**. L'import li riprende quando una versione successiva riempie gli elenchi, e aggiunge solo ciò che è nuovo, con una breve riga in chat (vedi [[Categorie|Categories-it]]).

## Hai installato l'addon tardi? Il tuo passato conta lo stesso

Al primo accesso con un personaggio dopo l'installazione di Azeroth Prestige, l'addon importa, **una volta sola**, ciò che hai fatto prima e che il server del gioco può confermare:

- le **quest** completate (non le giornaliere, le settimanali o le altre ripetibili), e le storyline di cui hai completato tutte le quest;
- gli standing delle **reputazioni**, da Friendly in su;
- i punti skill delle **professioni**, e una professione al massimo;
- le **ricette** e i **flight path** (vedi sotto);
- le **aree** esplorate, le zone intere e i continenti interi;
- le **uccisioni onorevoli** di sempre, conservate per la categoria Vanguard di una versione successiva.

Tutto ciò che si importa vale il **100% dei suoi punti**: una quest fatta a basso livello dà i punti pieni, anche se ora sei molto più in alto. Nulla di importato fa partire una celebrazione: ricevi **un solo messaggio di benvenuto** in chat, con quante attività passate sono state importate e il rank di Global Prestige da cui parti. Una seconda riga dice come si apre la finestra:

> Benvenuto in Azeroth Prestige! Sono state importate 412 attività passate che il server conferma; il tuo Global Prestige parte da Copper III.
> Scrivi /prestige o fai clic sul pulsante della minimappa per vedere i tuoi rank.

Se hai nascosto il pulsante della minimappa, la riga nomina solo `/prestige`. Un personaggio che non ha ancora nulla da importare legge *Non c'è ancora nulla da importare: le tue attività contano da adesso.*

**Mai importati**: le uccisioni dei boss, i luoghi segreti, i craft, le quest ripetibili e tutto ciò che hai fatto con o per altri giocatori. Il server non li può confermare, quindi contano solo da quando l'addon è installato.

## Quando lavora

- Circa **15 secondi dopo l'accesso**, e solo fuori dal combattimento e fuori da dungeon e raid: in combattimento aspetta e poi prosegue.
- Lavora a piccoli pezzi, un poco per frame, così un personaggio con migliaia di quest non blocca il gioco.
- Se fai `/reload` o esci a metà, l'accesso successivo finisce il lavoro, e nulla si conta due volte.
- Un secondo accesso non importa di nuovo nulla: ciò che è già stato importato è consumato.
- Una quest di cui il gioco non dice ancora il **livello** resta per dopo, così dà i suoi punti pieni e non il minimo: l'addon lo chiede al gioco una volta a ogni accesso e la importa quando il livello arriva, con una riga breve in chat. Lo stesso vale per una **professione** che il gioco mostra tardi.
- L'elenco delle quest completate del gioco può contenere anche **quest nascoste**, che il gioco usa come segnali e che tu non vedi mai. Non hanno un titolo, e l'addon le lascia fuori. Lo fa solo quando il gioco ha caricato la quest e il titolo manca ancora: una quest vera che il gioco carica lentamente si riprova a un accesso successivo.

## Ricette e flight path

Il gioco mostra le tue ricette solo con la **finestra della professione** aperta, e alcuni flight path solo da un **flight master**. Questi si importano la prima volta che apri ogni finestra di professione o ogni mappa di volo, con una riga breve in chat.

## Cosa puoi controllare

`/azp stats` mostra i tuoi punti per categoria dopo l'import, e `/azp stats <categoria>` gli ultimi eventi di una, segnati come importati quando vengono da qui (vedi [[Comandi|Commands-it]]). `/azp debug` ha una sezione *Backfill* con le parti già fatte, il numero di attività importate quante quest aspettano ancora il loro livello o il titolo, e i numeri di quelle lasciate fuori perché non hanno un titolo; non contiene nomi di personaggi o di reami.
