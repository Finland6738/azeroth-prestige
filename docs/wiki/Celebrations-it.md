# Celebrazioni

*English: [[Celebrations|Celebrations]]*

![Il pannello di un nuovo materiale: il nuovo emblema, il nastro Gold IV e i punti](../specs/mockups/img/ap-celebration-panel-it.webp)

![La cinematica apex: raggi, ali e corona intorno all'emblema, il nastro Challenger e la Hall of Prestige](../specs/mockups/img/ap-celebration-cinematic-it.webp)

*Anteprima di design disegnata dai testi e dai media dell'addon, non uno screenshot del gioco; i dati sono inventati.*

> **Stato: nuove nella `v0.3.0`.** Nulla è ancora stato verificato nel gioco vero, nemmeno la tastiera o la scena a tutto schermo, e non è incluso nessun file audio, quindi le celebrazioni sono silenziose. I rank apex non si possono ancora ottenere: le loro scene, e la perdita di uno, si vedono solo nell'anteprima.

Quando raggiungi un nuovo rank, Azeroth Prestige lo festeggia **solo sul tuo schermo** (mostrare il tuo badge agli altri giocatori arriva in una versione successiva). La promozione è già salvata prima che la celebrazione cominci, quindi saltarla o perderla non toglie nulla.

## Quattro misure di celebrazione

Più grande è il passo, più grande è la scena. I tempi qui sotto sono quelli del ritmo normale; l'impostazione **Durata** (vedi [[Impostazioni|Settings-it]]) accorcia o allunga in proporzione le più lunghe.

| Raggiungi | Che cosa vedi | Quanto dura | Ti ferma? |
|---|---|---|---|
| Una nuova **divisione** (IV → III → II → I) | un piccolo avviso in alto con il tuo badge, il cui pip nuovo si accende | 2 s | no: mouse e tasti lo attraversano |
| Un nuovo **materiale** nella stessa famiglia (Wood → Bone) | un pannello sopra il centro dello schermo: l'emblema vecchio viene riforgiato nel nuovo con un battito del rito della famiglia | 4,5 s | no, sta sopra il gioco |
| Una nuova **famiglia** per la prima volta (Steel → Silver) | una scena grande sullo schermo oscurato con tutto il rito della famiglia nuova, un lampo, un'onda d'urto e il sopratitolo *Nuova famiglia* | 7,5 s | lo schermo si oscura |
| Un **rank apex**, e Legend | una cinematica a tutto schermo: raggi di luce cosmica, stelle, ali e corona che si aprono, il nome dell'apex, la sua frase e *Il tuo nome entra nella Hall of Prestige*. Legend aggiunge un'aura iridescente | 12 s (Legend 15 s) | sì, finché finisce o la salti |

Ogni scena ha lo stesso ordine: l'emblema vecchio **si carica** (pulsa e si illumina), il **rito** della famiglia lo riforgia, un **lampo**, l'emblema nuovo si **rivela** con un piccolo rimbalzo, si apre un **nastro** con il nome del rank e la divisione, poi la categoria e i tuoi punti, e sfuma.

## I cinque riti

| Famiglia | Il rito |
|---|---|
| Le Origini della Forgia | tre colpi di martello sull'incudine (uno nel pannello): scintille, polvere, una piccola scossa |
| Metalli Nobili e Arcani | si versa metallo fuso: l'emblema nuovo riempie lo stampo dal basso, le rune si accendono attorno all'anello, sale il vapore |
| Cuori Cristallini | il cristallo cresce in sei schegge, con riflessi colorati e schegge di luce |
| Leghe del Mito | il fuoco di drago sale dal basso con le braci, e finisce con un'onda d'urto |
| Ascensione Eterna (i rank apex) | luce cosmica: raggi che ruotano, stelle che brillano, ali e corona che si aprono |

## Perdere un rank apex

Quando il reset settimanale toglie un rank apex, una breve scena lo mostra: l'emblema si spegne, le ali si chiudono, la corona si incrina e cade, e l'emblema si riforma nel rank che hai ora, con *(apex) perso · ora (rank)* e i punti che ti mancano per riprenderlo. Il titolo resta nell'albo.

## Saltare: ESC

Dopo **2 secondi** in basso compare *Salta [ESC]* e **ESC** chiude la scena con una breve dissolvenza. Mentre c'è una celebrazione ogni altro tasto funziona come sempre: solo ESC, e solo dopo 2 secondi. L'avviso di divisione non si salta: dura 2 secondi e non ferma nulla. Lo skip si può spegnere nelle [[Impostazioni|Settings-it]].

Una celebrazione **non parte mai in combattimento**: se inizia uno scontro, la scena si ferma e sparisce subito ed ESC torna al gioco; riprende dal punto in cui si era fermata quando lo scontro è finito.

## Quando una celebrazione aspetta

Una celebrazione aspetta, oppure si ferma e poi riprende, durante il combattimento, una schermata di caricamento, uno scontro con un boss, una finestra di un PNG, una grande finestra del gioco, la mappa del mondo aperta, un volo, una nave o uno zeppelin, un filmato, o mentre sei morto. Combattimento e caricamento si aspettano sempre; gli altri si possono spegnere nelle [[Impostazioni|Settings-it]]. Le promozioni che arrivano insieme diventano **una sola** celebrazione, della misura più grande tra le loro, con le altre come piccoli badge sotto il nastro. Ciò che ha aspettato più di un giorno diventa un solo avviso, *N promozioni mentre eri via*, con il rank più alto raggiunto.

## Riduci effetti e alto contrasto

**Riduci effetti** (Impostazioni → Accessibilità) lascia gli stessi tempi ma toglie particelle, lampi (al loro posto una dissolvenza morbida), scosse, onde d'urto, raggi che ruotano, il riflesso e il rimbalzo; il rito, il nastro e i testi restano. **Alto contrasto** mette i testi su una piastra piena e dà al nastro un bordo più spesso.

## Suoni

Ogni misura ha il suo jingle, in due set, **Discreto** (quello iniziale) ed **Epico**, sul canale audio che scegli (all'inizio SFX); il volume è quello di quel canale nelle opzioni audio del gioco. I suoni definitivi non sono ancora pronti: finché non arrivano, le celebrazioni sono silenziose.

## Provarle: l'anteprima

Impostazioni → Celebrazioni → **Anteprima** mostra qualsiasi misura senza aspettare una promozione, e così il comando in chat:

`/azp celebrate test <livello>`, dove il livello è `division`, `material`, `family`, `apex`, `legend` o `demotion`.

L'anteprima mostra un esempio (un rank di Delver) e non salva nulla. Non parte in combattimento, né mentre è sullo schermo una celebrazione vera.
