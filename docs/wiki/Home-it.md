# Azeroth Prestige

*English: [[Azeroth Prestige|Home]]*

![Logo di Azeroth Prestige](../../assets/logo-source.png)

![La finestra dell'addon sulla scheda Profilo: il badge Global a sinistra e una card per ognuna delle otto categorie](../specs/mockups/img/ap-window-it.webp)

*Anteprima di design disegnata dai testi e dai media dell'addon, non uno screenshot del gioco; i dati sono inventati.*

**Rank di prestigio, badge e classifiche per World of Warcraft: Forever.** Azeroth Prestige premia ciò che completi nel gioco con i **Prestige Points** in otto categorie, e mostra il tuo rank come badge agli altri giocatori che usano l'addon.

> **Stato: `v0.3.0`, una versione di prova: la finestra, le celebrazioni e quattro categorie.** Conta Delver, Pathfinder, Adventurer e Artisan, importa il tuo passato una volta e ha la finestra (Profilo, Cronologia, Impostazioni), il pulsante della minimappa e le celebrazioni. I dati di gioco inclusi sono in gran parte vuoti, quindi diverse regole non danno ancora punti (vedi [[Categorie|Categories-it]]). Le verifiche in gioco di questa versione non sono state eseguite: ciò che l'addon legge dal gioco è ancora un'ipotesi, e la finestra e le celebrazioni non sono state verificate nel gioco vero. Non esiste una `v0.2.0`. Questo manuale cresce con ogni milestone: ogni pagina arriva insieme alla funzione che descrive. Il piano è nella [roadmap](https://github.com/Finland6738/azeroth-prestige/blob/main/ROADMAP.md) (in inglese).

## Cosa farà

- **Otto categorie**: Vanguard (PvP), Delver (dungeon e raid), Pathfinder (esplorazione), Adventurer (quest e reputazione), Diplomat (aiuto e mentorship), Artisan (professioni), Merchant (commercio), Steward (eventi e gilde). Una nona progressione, il **Global Prestige**, le somma con un bonus per la varietà.
- **Una scala di 35 rank in cinque famiglie.** Le prime quattro famiglie contengono **26 rank di materiale**, ognuno con le divisioni da IV (ingresso) a I (vertice), e sono permanenti: non scendono mai.
  - *Le Origini della Forgia*: Wood, Bone, Stone, Copper, Tin, Bronze, Iron, Steel;
  - *Metalli Nobili e Arcani*: Silver, Gold, Platinum, Mithril, Truesilver, Dark Iron, Thorium;
  - *Cuori Cristallini*: Topaz, Amethyst, Sapphire, Emerald, Ruby, Diamond, Obsidian;
  - *Leghe del Mito*: Arcanite, Orichalcum, Elementium, Dragonite.
- **Nove rank apex** nella quinta famiglia, *Ascensione Eterna*: Challenger, Master, Grandmaster, Ascendant, Aspect, Keeper, Titan, Celestial e **Legend**. Non hanno divisioni; ognuno ha una soglia di punti e **al massimo 100 posti** per categoria, riassegnati a ogni reset settimanale. Un posto si può perdere, ma ogni titolo che hai avuto resta nel tuo albo con le sue date.
- **Badge** su nameplate, tooltip, frame delle unità e chat, un **profilo** a tre livelli, una **cronologia** di ogni punto, le **classifiche** e la **Hall of Prestige**.
- **Celebrazioni** quando sali di rank, mai durante un combattimento, un boss o una conversazione con un PNG.

## Cosa non farà mai

- Dare un vantaggio di gioco, o permettere di filtrare i gruppi per rank: misura impegno e varietà, non bravura.
- Contare il tempo passato: contano solo le attività completate.
- Contare le interazioni tra i tuoi personaggi, o i punti guadagnati mentre un giocatore di 10 o più livelli sopra di te ti porta.
- Mandare qualcosa fuori dal gioco. Non c'è un server: i dati viaggiano tra i giocatori con l'addon, e le classifiche mostrano ciò che quella rete conosce.

## Lingue

L'addon parla **inglese** (di default) e **italiano**, e altre lingue si potranno aggiungere in seguito. Questo manuale è in entrambe: ogni pagina ha la sua gemella italiana.

## Altro

- [[Installazione|Installation-it]]
- [[Primi passi|Getting-Started-it]]
- [[Comandi|Commands-it]]
- [[Categorie|Categories-it]]
- [[Giro dell'interfaccia|Interface-Tour-it]]
- [[Profilo|Profile-it]]
- [[Fiducia e verifica|Trust-and-Verification-it]]
- [[Cronologia|History-it]]
- [[Impostazioni|Settings-it]]
- [[Celebrazioni|Celebrations-it]]
- [[Badge|Badges-it]]
- [[Informazioni e crediti|About-it]]
