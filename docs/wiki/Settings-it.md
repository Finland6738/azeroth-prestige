# Impostazioni

*English: [[Settings|Settings]]*

![Impostazioni, pagina Generali: la card Aspetto e l'inizio della card Celebrazioni](../specs/mockups/img/ap-settings-it.webp)

*Anteprima di design disegnata dai testi e dai media dell'addon, non uno screenshot del gioco; i dati sono inventati.*

> **Stato: non pubblicata e spenta.** Le impostazioni fanno parte della finestra in costruzione (traguardo M3): non le vedrai nella `v0.1.0` né nella versione di sviluppo attuale. Nulla è stato provato nel gioco vero.

## Dove sono

- Nella finestra dell'addon: `/prestige`, scheda **Impostazioni**, pagina **Generali** (un clic destro sul pulsante della minimappa la apre direttamente; vedi [[Giro dell'interfaccia|Interface-Tour-it]]).
- Nella **finestra delle impostazioni del gioco**, nell'elenco degli AddOn, sotto *Azeroth Prestige*, con le pagine **Generali** e **Informazioni**.

Mostrano le stesse impostazioni. Ogni scelta vale **subito**, senza ricaricare l'interfaccia. Le impostazioni sono salvate per tutto il tuo account.

## Aspetto

| Impostazione | Scelte | All'inizio |
|---|---|---|
| Tema | Prestige, Nebula, Aurora | Prestige |
| Font | Font dell'addon, Font del gioco | Font dell'addon |
| Animazioni | accese, spente | accese |
| Effetti di bagliore | accesi, spenti | accesi |
| Pulsante della minimappa | visibile, nascosto | visibile |

Se dopo aver cambiato il font un testo non cambia subito, cambierà al riavvio del gioco.

## Celebrazioni

Queste scelte riguardano le celebrazioni, che sono in costruzione: la scheda compare insieme a loro.

| Impostazione | Che cosa fa | All'inizio |
|---|---|---|
| Durata | da 3 a 15 secondi, a passi di mezzo secondo. Accorcia o allunga **in proporzione** le celebrazioni di materiale, famiglia e apex e la discesa: a 15 secondi durano il doppio che a 7,5. L'avviso di divisione dura sempre 2 secondi | 7,5 s |
| Salta con ESC | dopo 2 secondi ESC chiude una celebrazione | acceso |
| Aspetta la fine di | una celebrazione aspetta finché dura una di queste cose: scontro con un boss, finestre dei PNG, finestre del gioco, mappa del mondo aperta, voli, navi e zeppelin, filmati, morte o forma di spirito | tutte accese |
| Anteprima | scegli un livello e premi **Prova**: come `/azp celebrate test <livello>` (vedi [[Celebrazioni|Celebrations-it]]) | |

**Combattimento** e **schermate di caricamento** si aspettano sempre e non si possono spegnere: ESC non può funzionare in combattimento, e una schermata di caricamento nasconde l'interfaccia.

## Suoni

Come le celebrazioni, questa scheda compare insieme a loro.

| Impostazione | Scelte | All'inizio |
|---|---|---|
| Suoni delle celebrazioni | accesi, spenti | accesi |
| Canale audio | Master, SFX, Dialog (il volume è quello di quel canale nelle opzioni del gioco) | SFX |
| Set di suoni | Discreto, Epico | Discreto |
| Fanfara degli apex | accesa, spenta | accesa |

## Accessibilità

- **Alto contrasto** (spento all'inizio): testi secondari e bordi più marcati, barre di avanzamento più spesse, i badge nella versione ad alto contrasto e *ANNULLATO* scritto sugli eventi senza punti nella [[Cronologia|History-it]].
- **Riduci effetti** (spento all'inizio): celebrazioni senza particelle, lampi, scosse e onde d'urto. I tempi restano gli stessi. Ha effetto quando arrivano le celebrazioni.

## Debug

- **Livello del log** (all'inizio Avvisi): quali righe del log dell'addon elenca il rapporto diagnostico, da quel livello in su. *Informazioni* e *Tutto* ne elencano di più.
- **Statistiche** è come `/azp stats`, **Diagnostica** come `/azp debug` (vedi [[Comandi|Commands-it]]).

## Se i controlli sono bloccati

Se i dati salvati vengono da una versione più nuova dell'addon, vengono solo letti: le impostazioni si vedono ma non si possono cambiare, e una riga lo dice.

[[Torna alla pagina iniziale|Home-it]]
