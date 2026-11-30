# Cronologia

*English: [[History|History]]*

![La scheda Cronologia: i filtri e la tabella degli eventi, uno barrato con il suo motivo](../specs/mockups/img/ap-history-it.webp)

*Anteprima di design disegnata dai testi e dai media dell'addon, non uno screenshot del gioco; i dati sono inventati.*

> **Stato: non pubblicata e spenta.** La scheda Cronologia fa parte della finestra in costruzione (traguardo M3): non la vedrai nella `v0.1.0` né nella versione di sviluppo attuale. Nulla è stato provato nel gioco vero.

La scheda **Cronologia** della finestra (vedi [[Giro dell'interfaccia|Interface-Tour-it]]) elenca ciò che **il tuo personaggio** ha registrato, dal più recente.

## L'elenco

Ogni riga mostra:

- **Quando**: data e ora;
- **Categoria**: l'emblema e il nome breve della [[categoria|Categories-it]];
- **Evento**: che cosa hai fatto, con il boss, la quest, la zona o la ricetta quando si conosce. Se il gioco non dà il nome, vedi il numero;
- **PP**: i punti Prestige che ha dato;
- **Stato**: vuoto per un evento normale, *Importato* per un'attività passata importata al primo avvio, oppure il motivo per cui non ha dato nulla.

**Passa il mouse su una riga** per leggere come funziona quell'attività: se vale una volta sola, il suo limite giornaliero o settimanale, e se vale meno quando la ripeti o quando è sotto il tuo livello.

Clicca il titolo di una colonna per ordinare l'elenco; clicca di nuovo per invertire l'ordine. L'elenco ricorda la tua scelta.

## Filtri

In alto, **Tutte** oppure una categoria (hanno un pulsante solo le categorie che si contano). **Mostra annullati** nasconde o mostra gli eventi che non hanno dato nulla. A destra, il numero degli eventi elencati. I filtri sono ricordati per ogni personaggio.

## Eventi senza punti

Il loro testo è **barrato**, i punti sono 0 e **Stato** dice perché:

| Stato | Significato |
|---|---|
| Boost: nel gruppo | un membro del gruppo aveva 10 o più livelli più di te |
| Boost: aiuto in lotta | un giocatore di livello molto più alto combatteva al tuo fianco |
| Boost: tank per te | il tuo bersaglio attaccava un giocatore di livello molto più alto |
| Boost: buff o cura | un giocatore di livello molto più alto ti ha potenziato o curato in combattimento |
| Boost: scambio | un giocatore di livello molto più alto ti ha dato oggetti o oro in uno scambio |
| Tuo personaggio | l'altro giocatore era un tuo personaggio |
| Limite di punti | era stato raggiunto il limite di punti del giorno o della settimana |
| Limite di volte | era stato raggiunto il numero di volte che contano |
| Attività spenta | l'attività era spenta |
| Regola ignota, Nessun punto | la versione dell'addon non sa dare punti all'evento |

Con l'**alto contrasto** acceso (vedi [[Impostazioni|Settings-it]]) la loro riga comincia anche con *ANNULLATO*.

Passa il mouse sulla riga per leggere il motivo completo e il suo codice (per esempio `BOOST:G` o `ALT`). Un'attività una tantum annullata, come una scoperta, **non si può guadagnare di nuovo**: vedi [[Categorie|Categories-it]].

## Eventi vecchi

Per restare leggero, l'addon conserva gli eventi vecchi solo come **totali**. Stanno **in fondo all'elenco**, una riga per attività: quanti eventi, fino a quale data e quanti punti. Il filtro per categoria vale anche per loro.

[[Torna alla pagina iniziale|Home-it]]
