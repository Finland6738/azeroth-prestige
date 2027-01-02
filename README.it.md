# Azeroth Prestige

<img src="assets/logo-source.png" alt="Logo di Azeroth Prestige" width="160" align="right">

**Rank di prestigio, badge e classifiche per World of Warcraft: Forever.** Azeroth Prestige premia ciò che **completi** nel gioco (un boss, un dungeon, una quest, un battleground, una scoperta, una ricetta, un evento che hai organizzato) con i **Prestige Points** in **otto categorie**. I punti ti fanno salire su **26 rank di materiale** in quattro famiglie (da Wood a Dragonite, ognuno con le divisioni da IV a I) e poi verso **nove rank apex** (da Challenger a Legend) con al massimo **100 posti ciascuno**, riassegnati ogni settimana. Il tuo rank appare come **badge** agli altri giocatori che usano l'addon, su nameplate, tooltip, frame delle unità e chat, con un profilo, una cronologia e le classifiche.

> **Stato: `v0.3.0`, una versione di prova: la finestra, le celebrazioni e quattro categorie.** La versione pubblicata contiene le milestone da **M1** a **M3** (M2 e M3 escono insieme; non esiste una `v0.2.0`): la scala dei rank, il registro degli eventi, le regole di punteggio e anti-boost e i comandi; le categorie **Delver, Pathfinder, Adventurer e Artisan**, con l'import una tantum di ciò che un personaggio aveva già fatto; la **finestra** con profilo, cronologia e impostazioni, il pulsante della minimappa e le **celebrazioni**, in inglese e italiano. I dati di gioco inclusi sono **in gran parte vuoti**, quindi i completamenti di dungeon e raid, le zone intere e i continenti, i segreti, le storyline e le ricette rare **non danno ancora punti** (i dettagli sono nel [changelog](CHANGELOG.md), in inglese). Le altre quattro categorie, i badge mostrati agli altri giocatori e le classifiche arrivano più avanti. Le [checklist in gioco](docs/checklists/README.md) di M2 e M3 **non sono state eseguite**: ciò che l'addon legge dal gioco è **ancora un'ipotesi**, e la finestra e le celebrazioni non sono state verificate nel client vero. I download sono nella [pagina Releases](https://github.com/Finland6738/azeroth-prestige/releases); cosa viene dopo è nella [roadmap](ROADMAP.md) (in inglese).

[English](README.md) · [Roadmap](ROADMAP.md) · [Specifica](docs/specs/README.md) · [Decisioni](docs/adr/README.md) · [Manuale](docs/wiki/Home-it.md) ([English](docs/wiki/Home.md))

## Uno sguardo all'interfaccia

La finestra e le celebrazioni sono nuove nella `v0.3.0` (milestone M3). Queste sono **anteprime di design, non screenshot**, disegnate da `tools/make_mockups.py` dai testi, dai colori e dai media dell'addon, con dati inventati ([ADR 0014](docs/adr/0014-design-previews-original-art-invented-data.md)).

|  |  |
|---|---|
| ![La finestra, panoramica del Profilo](docs/specs/mockups/img/ap-window-it.webp) | ![I dettagli di una categoria](docs/specs/mockups/img/ap-profile-it.webp) |
| ![La scheda Cronologia](docs/specs/mockups/img/ap-history-it.webp) | ![Le impostazioni](docs/specs/mockups/img/ap-settings-it.webp) |
| ![Il pannello di un nuovo materiale](docs/specs/mockups/img/ap-celebration-panel-it.webp) | ![La cinematica apex](docs/specs/mockups/img/ap-celebration-cinematic-it.webp) |

## Le otto categorie

| Categoria | Cosa premia |
|---|---|
| **Vanguard** | Battleground, killing blow, honorable kill, PvP nel mondo, duelli |
| **Delver** | Boss di dungeon e raid, clear e full clear, prime kill |
| **Pathfinder** | Sotto-zone, zone intere, flight path, segreti selezionati |
| **Adventurer** | Quest, storyline, livelli di reputazione |
| **Diplomat** | Aiuto ai giocatori di livello basso, mentorship, encomi, eventi sociali e RP |
| **Artisan** | Skill delle professioni, ricette, craft per altri |
| **Merchant** | Vendite all'asta ad acquirenti diversi, scambi, varietà della merce |
| **Steward** | Organizzare eventi, reclutare, gestire una gilda, guidare i gruppi |

Una nona progressione, il **Global Prestige**, somma le otto con un bonus per la varietà (fino a +40%).

## Principi

- **Riconoscimento, non potere.** Solo cosmetico: nessun vantaggio di gioco, nessun requisito di rank per i gruppi, nessun filtro per rank.
- **Completamenti, non ore.** Il tempo da solo non vale nulla; le attività principali contano per intero a ogni ripetizione, e solo le azioni farmabili in pochi secondi (duelli, craft, scambi, encomi) hanno limiti.
- **Mai togliere.** Punti e tier non scendono mai; un posto apex si può perdere, ma ogni titolo resta nel tuo albo con le sue date.
- **Gioco corretto.** Niente punti tra personaggi dello stesso account, e niente punti mentre un giocatore di 10 o più livelli sopra di te ti porta.
- **Onesto sui suoi limiti.** Nessun server: i dati viaggiano **peer to peer** tra i giocatori con l'addon, le classifiche mostrano ciò che la rete conosce, e ogni profilo mostra quanto è verificato dai testimoni.

## Tieni una copia della tua storia

`/azp export` dà i punti e la storia di un personaggio come testo da conservare; `/azp import` li rimette a posto se il gioco perde il file salvato, dopo aver mostrato che cosa cambierebbe, e `/azp import undo` torna indietro per 7 giorni. I punti importati contano e per gli altri sono segnati come importati. Nuovo su `main`, non ancora in una versione pubblicata né provato nel gioco ([manuale](docs/wiki/Backup-and-Restore-it.md)).

## Lingue

L'interfaccia è multilingua: **inglese** di default e **italiano**, un file per lingua, altre si aggiungono senza toccare il codice ([ADR 0010](docs/adr/0010-interface-and-documentation-languages.md)). Il manuale è in inglese e in italiano.

## Per chi sviluppa

- [CONTRIBUTING](CONTRIBUTING.md) spiega controlli, test e flusso git; [CLAUDE.md](CLAUDE.md) contiene le istruzioni per le sessioni di sviluppo (entrambi in inglese).
- L'addon è per **WoW Forever, Interface 16001**, ed è provato offline in Lua 5.1 su un client finto ([ADR 0011](docs/adr/0011-offline-tests-with-lupa-and-a-mock-client.md)).
- Riusa le fondamenta degli altri addon del proprietario, Azeroth Accord e Azeroth Unspoken ([ADR 0013](docs/adr/0013-reuse-azeroth-accord-and-unspoken-foundations.md)), ed espone un'API pubblica in sola lettura per gli altri addon ([ADR 0019](docs/adr/0019-integrations-public-api-only.md)).

## Licenza

Il codice è sotto **GNU GPL v3.0 o successive**; la documentazione sotto **CC BY 4.0**; logo, badge, emblemi e suoni sono **tutti i diritti riservati**, con gli usi permessi. Dettagli: [LICENSING.md](LICENSING.md) (in inglese).

Azeroth Prestige è un progetto amatoriale non ufficiale, non affiliato né approvato da Blizzard Entertainment. World of Warcraft e Azeroth sono marchi di Blizzard Entertainment, Inc.
