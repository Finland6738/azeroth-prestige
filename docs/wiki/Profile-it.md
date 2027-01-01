# Profilo

*English: [[Profile|Profile]]*

![La finestra dell'addon sulla scheda Profilo: il badge Global a sinistra e una card per ognuna delle otto categorie](../specs/mockups/img/ap-window-it.webp)

*Anteprima di design disegnata dai testi e dai media dell'addon, non uno screenshot del gioco; i dati sono inventati.*

> **Stato: nuovo nella `v0.3.0`.** La scheda Profilo non è ancora stata verificata nel gioco vero.

La scheda **Profilo** della finestra (vedi [[Giro dell'interfaccia|Interface-Tour-it]]) mostra **il tuo personaggio**. I profili degli altri giocatori arrivano più avanti. Ha tre pagine: **Panoramica**, **Titoli** e **Statistiche**.

## Panoramica

A sinistra:

- il tuo nome (con il cognome su WoW Forever), livello, razza, classe e gilda;
- il tuo badge **Global** con rank e divisione, i punti di Global Prestige (**GP**) e la barra verso la divisione successiva;
- la **quota verificata** (vr, vedi [[Fiducia e verifica|Trust-and-Verification-it]]) e i tuoi **rank apex e sigilli**: mostrano "—" finché non sono attive le funzioni che li riempiono.

A destra, una scheda per ognuna delle 8 [[categorie|Categories-it]]: il suo badge, il tuo rank e divisione con il pallino della famiglia del rank, i tuoi punti (**PP**), la barra e i punti che mancano alla divisione successiva. Passa il mouse su una scheda per leggere che cosa misura la categoria. Le categorie che non si contano ancora (Vanguard, Diplomat, Merchant e Steward) sono attenuate e non si aprono.

## I dettagli di una categoria

![I dettagli di una categoria: rank, punti, la timeline delle divisioni e la card degli apex](../specs/mockups/img/ap-profile-it.webp)

*Anteprima di design disegnata dai testi e dai media dell'addon, non uno screenshot del gioco; i dati sono inventati.*

**Clicca una categoria** per aprirne i dettagli al posto della panoramica; **Panoramica**, in alto a sinistra, ti riporta indietro. Vedi:

- il tuo rank, la sua famiglia, i punti totali e quanto manca alla **divisione successiva** e al **rank successivo**;
- la **cronologia dei rank**: le due divisioni successive con i punti che chiedono, quella attuale e tutte quelle sotto con la **data** in cui le hai raggiunte. Una data scritta *entro il 2026-10-01* vuol dire che hai raggiunto quella divisione quel giorno o prima: delle attività vecchie si tengono solo i totali. Un "—" vuol dire che la data non si conosce;
- **classifica e apex**: i punti che mancano alla soglia apex successiva. La posizione in classifica, la posizione nella fascia apex e l'albo dei titoli per ora restano vuoti.

Raggiungere una soglia apex non ti dà il rank apex: i rank apex hanno posti limitati e arrivano con un prossimo aggiornamento.

## Titoli

L'albo di tutti i titoli apex che hai avuto, con le loro date. È **vuoto** finché i rank apex non esistono.

## Statistiche

- **Da dove vengono i tuoi punti**: come i tuoi punti si dividono tra le categorie.
- **Una tabella** delle attività contate: quante volte, quanti punti e l'ultima volta. Clicca il titolo di una colonna per ordinarla. Le attività che non hanno dato punti, per esempio durante un boost, non si contano. Nei totali delle attività vecchie, le poche che non hanno dato nulla possono risultare contate con le altre.
- **Settimane migliori**: le 5 settimane con più punti, con la categoria principale di ognuna. La settimana comincia il lunedì. Sono escluse le attività importate dal tuo passato e quelle tanto vecchie da essere tenute solo come totali (circa 30 giorni).

[[Torna alla pagina iniziale|Home-it]]
