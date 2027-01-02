# SPEC-00: Visione, ambito e decisioni

> Parte della [specifica di Azeroth Prestige](README.md). Nata dal documento unico v0.4 del 2026-11-26, diviso in file nel bootstrap: la numerazione delle sezioni (§) è quella del documento originale, così i rimandi restano validi in tutti i file. Legenda: ✅ confermato dal proprietario · 🟡 proposta valida fino a diversa decisione ([SPEC-11](SPEC-11-risks-open-questions.md)) · 🔍 da verificare in M0.

## 1. Executive summary

**Azeroth Prestige** è un sistema di **identità e reputazione del personaggio**, parallelo alla progressione di WoW Forever. I giocatori guadagnano **Prestige Points (PP)** in **8 categorie** di attività. Al crescere dei punti salgono una scala di **35 rank in cinque famiglie**: **26 rank di materiale** (legno, ossa, pietra, metalli, gemme e leghe del mito) con divisioni IV→I, poi **9 rank apex** (da Challenger a Legend), ciascuno con una soglia di punti e **al massimo 100 posti** per categoria. Gli apex si possono perdere se si viene superati, ma ogni titolo ottenuto resta nell'albo del personaggio con date di inizio e fine. Una nona progressione, il **Global Prestige**, somma le otto categorie con un bonus per la varietà.

I punti premiano il **completamento di attività**, non il tempo trascorso. Le attività principali (dungeon, raid, boss, battleground) danno punti pieni **a ogni completamento**, senza riduzioni. I limiti esistono solo per le azioni farmabili in pochi secondi (duelli, craft, trade, encomi). Nessuna interazione tra personaggi dello stesso account genera punti, e chi viene **boostato** da un giocatore di 10+ livelli più alto non guadagna punti.

Il prestigio è **permanente**: non decade, non si resetta e resta visibile anche quando il proprietario disinstalla l'addon. I rank compaiono come **badge** sulle nameplate, nei tooltip, nel menu unità e in chat, e si possono consultare in un **profilo a tre livelli** e in **classifiche per categoria**.

**Scelta architetturale (✅):** l'addon è **solo client, per sempre**: nessun backend, nessuna companion app. I dati circolano tra gli utenti dell'addon con un protocollo **peer-to-peer** sopra il canale messaggi addon di WoW. Da questa scelta derivano tre conseguenze che il documento affronta in modo esplicito:

1. Le classifiche sono **"network-observed"**: mostrano ciò che la rete di utenti conosce, non una verità globale autorevole.
2. L'anti-cheat non può essere crittografico: si basa su **attestazioni dei testimoni**, **ricalcolo deterministico dei punti** e **controlli di plausibilità**.
3. Il badge è visibile **solo a chi usa l'addon**: è un limite tecnico invalicabile, e coincide con la decisione ✅ "profilo pubblico per gli utenti addon".

## 2. Analisi del lavoro precedente

### 2.1 Fonti analizzate

| Fonte | Contenuto |
| --- | --- |
| Chat A | Brief iniziale: 8 categorie, 29 rank, badge, architettura con backend, roadmap in 10 fasi, 6 domande (senza risposta nell'export) |
| Chat B | 5.7–5.10: chi compare in classifica, visibilità profilo, persistenza, utenti autorizzati, profilo a 3 livelli |
| Chat C | 5.21–5.22: badge su tutti i registrati con aggiornamento dinamico; quale badge mostrare (senza risposta) |
| Chat D | 5.32–5.33: durata delle celebrazioni, promozioni multiple |
| Chat E | 5.41–5.43: stile visivo delle celebrazioni, skip, suoni |
| Chat F | 5.51–5.60: celebrazioni durante finestre, NPC, viaggi, mappa |
| Wiki *Prestige Ranks* | Proposta di game design originale: tracce, formula punti, group credit, anti-farming, solo ricompense cosmetiche |

Le decisioni 5.1–5.6, 5.11–5.20, 5.23–5.31, 5.34–5.40 e 5.44–5.50 non compaiono negli export. Dove mancano, questo documento propone una scelta (🟡).

### 2.2 Cosa teniamo

| Elemento | Motivo |
| --- | --- |
| Le 8 categorie con identità distinte (✅ confermate tutte dal day-1) | Sono il cuore dell'idea: premiano stili di gioco diversi, non solo il combattimento |
| Rank stile ladder competitivo, con IV come divisione d'ingresso e I come divisione più alta | Convenzione nota e leggibile |
| Global Prestige come nona progressione | Premia i giocatori completi; le categorie premiano gli specialisti |
| Permanenza: nessun decay, nessun reset, profilo conservato dopo la disinstallazione (✅). Gli apex sono l'unica parte competitiva, ma i titoli ottenuti restano nell'albo | Coerente con la wiki: "no rank decay, no compulsory seasonal reset" |
| Classifiche con soli personaggi che usano o hanno usato l'addon (✅) | È anche l'unica opzione tecnicamente possibile |
| Profilo visibile solo agli utenti addon (✅) | Stesso motivo |
| Badge su tutti i registrati, con aggiornamento dinamico e cache locale (✅ 5.21-C) | Giusto, ma la cache passa dal backend alla rete P2P ([§12](SPEC-06-network-protocol.md)) |
| Profilo a 3 livelli: Overview, Category Details, Statistics | Buon equilibrio tra leggibilità e profondità |
| Celebrazioni: 7–8 s configurabili, sistema ibrido pannello/cinematico, skip dopo 2 s, rinvio con finestre o NPC aperti (✅) | Decisioni UX solide; vanno raccolte in un'unica macchina a stati ([§15](SPEC-09-celebrations.md)) |
| Dalla wiki: ricompense **solo cosmetiche**, group credit pieno a tutti i ruoli, provenienza degli incontri e idempotenza, "non è una skill rating" | Sono i principi anti-tossicità più importanti del progetto |

### 2.3 Cosa modifichiamo

| Elemento originale | Problema | Modifica |
| --- | --- | --- |
| Architettura Addon → Backend API → DB → Web Portal (chat A) | **Impossibile**: un addon WoW non può fare HTTP. Il PO ha escluso anche la companion app | Architettura **P2P solo client** ([§9](SPEC-01-platform-architecture.md), [§12](SPEC-06-network-protocol.md)) |
| "Badge visibile anche a chi non ha l'addon" (chat A, opzione 5) | Impossibile: nessun addon può modificare il client di un altro giocatore | Badge solo per gli utenti addon. Già coerente con ✅ 5.7 |
| 29 rank × 4 divisioni = 116 step | Troppi, e poco distinguibili | ✅ 22 tier × 4 divisioni + 7 apex (v0.3); dal 2026-11-29 26 rank di materiale × 4 divisioni in quattro famiglie + 9 apex (D-47) |
| Apex a sola soglia | Una soglia non rende gli apex davvero esclusivi | ✅ Ogni apex = **soglia + max 100 posti**, con albo storico dei titoli (data di inizio e di fine, ripetibili) |
| "Utente autorizzato" verificato dal backend (5.9) | Senza server non esiste un'autenticazione | Un utente è "registrato" quando la rete ha ricevuto almeno un suo beacon di prima mano ([§11](SPEC-05-ledger-trust.md)) |
| Badge in nameplate "ovunque" (5.21) | Le nameplate amiche **nelle istanze sono forbidden** per gli addon | Fallback in istanza: tooltip, frame party/raid, target frame ([§14.4](SPEC-08-ui-badges.md)) |
| Celebrazioni: 6+ decisioni separate (finestre, NPC, mappa, viaggio…) | Rischio di regole incoerenti | Un'unica **Celebration Queue** con *blocking conditions* configurabili ([§15](SPEC-09-celebrations.md)) |
| Delver basato su kill di ogni creatura (formula della wiki) | Il combat log è **bloccato** dalle restrizioni Midnight (`COMBAT_LOG_EVENT_UNFILTERED` va in errore). Il trash è anche la principale fonte di farming | Solo **boss encounter** (`ENCOUNTER_END`) e completamento istanza. Il trash è escluso per scelta |
| Merchant basato su "economia" (volume d'oro) | Premia la ricchezza ed è farmabile con trasferimenti tra alt | Score su **varietà e controparti distinte**, scala logaritmica, cap settimanale ([§7.7](SPEC-03-activity-catalog.md)) |

### 2.4 Cosa scartiamo

- **Web portal pubblico**: escluso con la scelta "solo addon".
- **Ricompense mount, pet e oggetti in-game** (chat A, opzione 6): un addon non può assegnare oggetti. Questo coincide anche con la regola della wiki "nessun vantaggio di gameplay".
- **Badge sul nome 3D sopra la testa** al posto delle nameplate: il testo nativo del nome non si può modificare. Si usano le nameplate.
- **Testo aggiunto ai propri messaggi in chat** (es. `[Gold II] ciao`) per renderlo visibile ai non-utenti: è invasivo, spam-like e probabilmente contrario alla policy.

### 2.5 Cosa aggiungiamo

| Aggiunta | Perché |
| --- | --- |
| **Ledger eventi** per personaggio, append-only e ricalcolabile ([§11](SPEC-05-ledger-trust.md)) | Senza server, i punti devono essere ricalcolabili da regole pubbliche, mai dichiarati |
| **Attestazioni dei testimoni** ([§11.3](SPEC-05-ledger-trust.md)) | Il nome del mittente di un messaggio addon lo fornisce il server, quindi un testimone presente è l'unica prova non falsificabile disponibile |
| **Livelli di fiducia** (Verified / Self-reported / Flagged) | Trasparenza: la classifica mostra quanto è affidabile un punteggio |
| **Ruleset versionato** | Il bilanciamento cambierà; i punti già acquisiti non devono mai diminuire |
| **Commendations** (encomi tra giocatori, [§7.5](SPEC-03-activity-catalog.md)) | Unico modo sensato per misurare mentorship e supporto alla community in Diplomat e Steward |
| **Prestige Events** (eventi registrati con check-in, [§7.8](SPEC-03-activity-catalog.md)) | Rende misurabili "organizzazione eventi" e "interazioni RP" |
| **Hall of Prestige** ([§13.4](SPEC-07-leaderboards-hall.md)) | Rende permanente lo storico di tutti i titoli apex, come chiesto dal PO |
| **Snapshot settimanali al reset** | Stabilizza classifiche e posti apex in un sistema distribuito |
| **Integrazione con il sistema Legacy** di Forever 🔍 | Forever sostituisce gli achievement con i Legacy Points: è una fonte naturale per Pathfinder e Adventurer |
| **Milestone M0 "API spike"** | Molte API Midnight sono ristrette: va verificato tutto sul client live prima di scrivere codice |

### 2.6 Allineamento con la wiki *Prestige Ranks*

| Wiki | Azeroth Prestige |
| --- | --- |
| Tracce: Adventurer, Explorer, Honor, Gladiator, Challenger, City service | 8 categorie del PO. Le tracce della wiki confluiscono in: Adventurer (wiki) → **Delver**; Explorer (wiki) → **Pathfinder** + **Adventurer**; Honor → **Vanguard** |
| "Challenger" riservato ai dungeon a tempo | Nell'addon "Challenger" è un rank apex. Il conflitto di nomi è accettato: l'addon è un progetto indipendente |
| Ladder illustrativa Wood…Legend IV–I | Ladder estesa del PO ([§6.3](SPEC-02-progression-scoring.md)) |
| Per personaggio, cumulativo, senza decay | ✅ Identico |
| Nessun requisito di rank per accedere ad attività | 🟡 L'addon non offrirà filtri LFG per rank (§4) |
| Badge pubblici opzionali e con spiegazione | ✅ Tooltip esplicativo e opzione per nascondere il proprio badge ([§14.6](SPEC-08-ui-badges.md)) |

## 4. Principi di design

1. **Il prestigio è riconoscimento, non potere.** Nessun vantaggio di gameplay, nessun requisito di rank per accedere a gruppi. Non si offrono filtri LFG per rank, per non alimentare il gatekeeping.
2. **Non è una skill rating.** Il tooltip del badge spiega che cosa misura: impegno e varietà, non bravura.
3. **Completamenti, non ore.** ✅ I punti si guadagnano completando attività: un boss ucciso, un dungeon finito, un BG giocato, una quest consegnata. Il tempo trascorso non vale nulla da solo. Le attività principali sono **ripetibili senza limiti**, e la *prima volta* (prima kill, primo full clear) ha un bonus una tantum.
3b. **Limiti solo dove serve.** ✅ Riduzioni e cap valgono solo per le azioni farmabili in pochi secondi con un complice: duelli con lo stesso avversario, craft ripetuti, trade e vendite, Commendations ([§8.2](SPEC-02-progression-scoring.md)).
3c. **Niente punti tra alt.** ✅ Nessuna interazione tra personaggi dello stesso account genera punti ([§8.5](SPEC-02-progression-scoring.md)).
3d. **Niente punti col boost.** ✅ Se un giocatore di 10+ livelli più alto è nel tuo gruppo o ti aiuta da fuori gruppo, i tuoi punti valgono 0 in tutte le categorie ([§8.6](SPEC-02-progression-scoring.md)).
4. **Parità di ruolo.** Tank, healer, DPS e supporto ricevono lo stesso credito per lo stesso obiettivo.
5. **I punti non si dichiarano, si ricalcolano.** Il client trasmette eventi; ogni peer ricalcola i punti con il ruleset pubblico.
6. **Mai togliere.** Il ribilanciamento vale solo in avanti. Punti, tier e titoli già acquisiti non scendono mai. Si può perdere solo il *posto* apex attuale, mai il titolo nell'albo.
7. **Trasparenza sui limiti.** La classifica mostra quanti profili conosce e quanto sono affidabili.
8. **Non disturbare il gioco.** Niente celebrazioni in combattimento o durante dialoghi, niente traffico di rete in lockdown, CPU minima.

## 5. Glossario

| Termine | Definizione |
| --- | --- |
| **PP** | Prestige Points: punti di una categoria |
| **Categoria** | Una delle 8 progressioni tematiche |
| **Global Prestige (GP)** | Somma dei PP delle 8 categorie, con una ladder propria |
| **Tier** | Gradino della ladder (es. Gold) |
| **Divisione** | Sotto-gradino IV, III, II, I (I è la più alta) |
| **Apex** | I 9 rank da Challenger a Legend (famiglia *Eternal Ascension*): senza divisioni, con soglia minima di PP e **max 100 posti** ciascuno per categoria (o per GP), assegnati a ogni reset settimanale |
| **Legend** | L'apex più alto |
| **Spodestamento** | Perdita di un posto apex perché altri hanno più punti |
| **Regno (Reign)** | Periodo continuo in cui un personaggio detiene uno specifico apex: data di inizio e, se spodestato, di fine |
| **Albo dei titoli** | Elenco permanente di tutti i regni apex di un personaggio |
| **Ledger** | Registro append-only degli eventi Prestige di un personaggio |
| **Evento Prestige** | Fatto di gioco tracciato (es. una boss kill) che il ruleset converte in PP |
| **Attestazione** | Conferma firmata dal server (nome del mittente) che un altro utente addon era presente all'evento |
| **Beacon** | Messaggio breve e periodico con cui un utente annuncia il proprio riepilogo |
| **Prima mano / seconda mano** | Dato ricevuto dal proprietario stesso / rilanciato da un terzo |
| **Ruleset** | Tabelle versionate di regole e punti (`Data/Ruleset_vN.lua`) |
| **Registrato** | Personaggio di cui la rete ha ricevuto almeno un beacon di prima mano |

## 22. Registro decisioni

| ID | Decisione | Stato | Fonte |
| --- | --- | --- | --- |
| D-01 | Nome: **Azeroth Prestige** | ✅ | Chat A, repo |
| D-02 | Architettura solo addon, P2P, nessun backend né companion app | ✅ | Revisione 2026-11-26 |
| D-03 | 8 categorie, tutte dal day-1 | ✅ | Revisione |
| D-04 | Global = somma delle categorie × (1 + 5% per categoria ≥ Silver IV, max +40%), soglie × 4 (× 8 dal 2026-11-29, D-48) | ✅ | Revisione v0.2, D-48 |
| D-05 | Progressione per personaggio; riepilogo account locale; alt pubblici solo opt-in | ✅ | Revisione v0.2 |
| D-06 | 22 tier × 4 divisioni (permanenti) + 7 apex, ciascuno con soglia PP e max 100 posti, assegnati a cascata (sostituita da D-47 nei numeri; restano permanenza, soglie, posti e cascata) | ✅ | Revisione v0.3 |
| D-07 | IV = ingresso, I = vertice della divisione | 🟡 | Chat A, wiki |
| D-08 | In classifica solo chi usa o ha usato l'addon | ✅ | Chat B 5.7 |
| D-09 | Profilo pubblico solo per gli utenti addon | ✅ | Chat B 5.7 |
| D-10 | Profili permanenti, nessun decay | ✅ | Chat B 5.8 |
| D-11 | Profilo a 3 livelli | 🟡 | Chat B 5.10 |
| D-12 | Badge su tutti i registrati, aggiornamento dinamico | ✅ | Chat C 5.21 |
| D-13 | Badge: Global + categoria in evidenza, override del viewer | ✅ | Revisione v0.2 (5.22) |
| D-14 | Celebrazioni 7–8 s, configurabili | ✅ | Chat D 5.32 |
| D-15 | Promozioni multiple → celebrazione combinata | 🟡 | Chat D 5.33 |
| D-16 | Ibrido pannello / cinematica (apex) | ✅ | Chat E 5.41 |
| D-17 | Skip dopo 2 s | ✅ | Chat E 5.42 |
| D-18 | Suoni configurabili e differenziati | 🟡 | Chat E 5.43 |
| D-19 | Rinvio con finestre aperte | ✅ | Chat F 5.51 |
| D-20 | Rinvio durante le interazioni con NPC | ✅ | Chat F 5.52 |
| D-21 | Rinvio sui trasporti automatici | 🟡 | Chat F 5.53 |
| D-22 | Mappa aperta → sospensione | 🟡 | Chat F 5.60 |
| D-23 | Ricompense solo cosmetiche, interne all'addon | 🟡 | Wiki, vincolo tecnico |
| D-24 | Niente trash nel Delver, solo boss encounter | 🟡 | Vincolo Midnight + anti-farm |
| D-25 | Tutti gli apex richiedono `vr ≥ 0.6` | 🟡 | Questo documento |
| D-26 | Apex anche per il Global (9 × 100 posti dal 2026-11-29, soglie × 8, D-48); Legend Global = "Legend of Azeroth" | ✅ | Revisione v0.2–v0.3, D-47, D-48 |
| D-34 | Apex spodestabili; ogni titolo ottenuto resta nell'albo con data di inizio e fine, regni ripetibili | ✅ | Revisione v0.3 |
| D-35 | Soglia minima per entrare negli apex = Dragonite I (263 460 PP nella ladder di v0.3; 571 940 PP dal 2026-11-29, D-48) | ✅ | Revisione v0.3 |
| D-36 | Soglia Legend = 1 000 000 PP (2 210 000 dal 2026-11-29, in proporzione al vertice di Dragonite, D-48; Q11) | ✅ | Revisione v0.3, D-48; confermata dal proprietario il 2026-11-29 |
| D-37 | Anti-boost: con un giocatore di 10+ livelli più alto in gruppo o che aiuta da fuori gruppo, i punti valgono 0 in tutte le categorie | ✅ | Revisione v0.4 |
| D-38 | Chi aiuta prende Diplomat + i punti del contenuto depotenziati ([§8.7](SPEC-02-progression-scoring.md)) | ✅ | Revisione v0.4 |
| D-41 | Contenuto 10+ livelli sotto il giocatore: punti / differenza di livello, sempre (anche da soli) | ✅ | Revisione v0.4 |
| D-39 | Finestra BOOSTED di 60 s dopo l'ultimo segnale da fuori gruppo; buff fuori combattimento ignorati | 🟡 | Revisione v0.4 |
| D-40 | Eventi una tantum annullati per boost restano consumati | 🟡 | Revisione v0.4 |
| D-27 | Hardcore: memoriale con sigillo "Caduto", punti congelati, Hall of the Fallen | ✅ | Revisione v0.2 |
| D-28 | Backfill al 100% dei PP per i dati confermati dal server | ✅ | Revisione v0.2 |
| D-29 | Nessun punto per interazioni tra personaggi dello stesso account | ✅ | Revisione v0.2 |
| D-30 | Punti per completamento di attività, non per tempo; attività principali ripetibili senza limiti | ✅ | Revisione v0.2 |
| D-31 | Limiti e DR solo su duelli, craft ripetuti, trade/vendite, Commendations | ✅ | Revisione v0.2 |
| D-32 | Asset: placeholder generati, poi AI + rifinitura secondo l'art bible | ✅ | Revisione v0.2 |
| D-33 | Classifiche miste tra fazioni con filtro; Vanguard filtra la propria fazione di default | ✅ | Revisione v0.2 |
| D-42 | Licenze: codice GPL-3.0-or-later, documentazione CC BY 4.0, arte e suoni riservati ([ADR 0012](../adr/0012-licensing-gpl-code-cc-docs-reserved-art.md)) | ✅ | Proprietario, 2026-11-26 |
| D-43 | Versioni: M1–M6 → `v0.1.0`…`v0.6.0`, `v1.0.0` dopo M7 ([ADR 0015](../adr/0015-one-version-per-milestone.md)); M2 e M3 insieme in `v0.3.0`: D-52 | ✅ | Proprietario, 2026-11-26 |
| D-44 | Integrazioni con altri addon: solo un'API pubblica in sola lettura ([ADR 0019](../adr/0019-integrations-public-api-only.md)) | ✅ | Proprietario, 2026-11-26 |
| D-45 | Interfaccia multilingua: enUS base e fallback, itIT dal primo codice, una lingua = un file ([ADR 0010](../adr/0010-interface-and-documentation-languages.md)) | ✅ | Proprietario, 2026-11-26 |
| D-46 | Stile dell'ecosistema (FDCP, Accord), tema dal logo ([ADR 0016](../adr/0016-interface-follows-the-ecosystem-style.md)) | ✅ | Prompt del proprietario |
| D-47 | Ladder di **35 rank in cinque famiglie**: 26 rank di materiale × 4 divisioni in quattro famiglie (*Le Origini della Forgia*, *Metalli Nobili e Arcani*, *Cuori Cristallini*, *Leghe del Mito*) e 9 apex senza divisioni nella quinta (*Ascensione Eterna*), 100 posti ciascuno, a cascata; badge in stile material design con un pallino del colore della famiglia, emblemi celebrativi in PNG ([§6.3](SPEC-02-progression-scoring.md), [§14.5](SPEC-08-ui-badges.md)). Crescita delle soglie e soglie degli apex: Q31 | ✅ | Proprietario, 2026-11-29 |
| D-48 | Q31 accettata (rank, nomi inglesi delle famiglie, emblemi a strati). **La scalata dura anni**: il giocatore di riferimento (circa 10 h a settimana in una categoria, circa 550 PP l'ora) arriva a Dragonite I in circa **2 anni**; da Wood a Bronze le soglie restano quelle di Q31, poi la crescita sale (Dragonite I 571 940 PP); apex e Legend in proporzione (Legend 2 210 000); **Global = somma × bonus varietà con tutte le soglie × 8** ([§6.3–§6.4](SPEC-02-progression-scoring.md), M2.12) | ✅ | Proprietario, 2026-11-29 |
| D-49 | **Celebrazioni a quattro livelli, ispirate alla struttura delle promozioni ranked di League of Legends** (mai la loro grafica né i loro suoni): divisione → toast di 2 s; nuovo materiale → pannello di 4–5 s; nuova famiglia → scena di 7–8 s con sfondo oscurato; apex e Legend → cinematica di 10–15 s, unica per apex. Il passaggio è una **riforgiatura** con un rito per famiglia; emblemi a strati animati in Lua; suoni originali generati con AI e rifiniti; **prototipo nel browser** approvato prima del Lua; celebrazioni **solo per sé**; apex perso → **animazione di discesa** ([§15](SPEC-09-celebrations.md)) | ✅ | Proprietario, 2026-11-29 |
| D-50 | Q32, Q33 e Q34 approvate come implementate: chiave `Nome-Cognome-Forever`; livello dei boss osservati e kill di boss non ancora censiti come in Q33, con ogni livello ≤ 0 scartato; zone complete solo con le tre prove di Q34, export dell'issue #42 ignorato per le zone ([SPEC-11](SPEC-11-risks-open-questions.md)) | ✅ | Proprietario, 2026-11-30 |
| D-51 | Q36 approvata: i badge, i sigilli, gli emblemi e gli strati delle celebrazioni disegnati da `tools/make_badges.py` (`Media/Badges/`, `Media/Emblem/`) sono **arte riservata**; lo strumento e le forme semplici di `tools/make_media.py` restano codice GPL ([ADR 0012](../adr/0012-licensing-gpl-code-cc-docs-reserved-art.md), [SPEC-11](SPEC-11-risks-open-questions.md)) | ✅ | Proprietario, 2026-11-30 |
| D-52 | **`v0.2.0` non esce**: M2 e M3 escono insieme come **`v0.3.0`**, con note di rilascio che dicono che cosa non dà ancora punti; la preparazione di `v0.2.0` (M2.14), in attesa dell'export dei contenuti dal gioco, è assorbita da M3.12 ([ADR 0015](../adr/0015-one-version-per-milestone.md)) | ✅ | Proprietario, 2026-11-30 |
| D-53 | Q37: la **libreria condivisa** azeroth-lib si adotta **dopo M4**; le tre correzioni che non la usano (chiave del personaggio, valori segreti negli eventi) si fanno prima ([piano](../roadmap/L-azeroth-lib.md), [ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md)) | ❌ sostituita da D-54 | Proprietario, 2026-12-27 |
| D-54 | Il **passaggio alla libreria condivisa** azeroth-lib si fa **subito, prima di M4** (sostituisce D-53), e per ora è **solo il porting**: stesso comportamento e stessi dati salvati; correzioni, issue e novità dopo. *Bus*, *Timers*, *Safe* e *Report* ora; *Client*, che ha bisogno delle correzioni della chiave (L.3, L.3b), con quelle; *Store* e *Jobs* non servono; *Comm* con M4 ([piano](../roadmap/L-azeroth-lib.md)) | ✅ | Proprietario, 2026-12-31 |
| D-55 | **Nomi dei personaggi**, regola per tutti gli addon: a schermo `Nome Cognome`, nei file `Nome-Cognome-Reame` (`Forever` dove il client non dà il reame). La chiave salvata era già così e non cambia | ✅ | Proprietario, 2026-12-31 |
| D-56 | **Prestige si prova in gioco una volta sola, alla fine**: dopo la libreria condivisa, il kit, tutto lo sviluppo, tutte le issue e tutti i bug. Le checklist si continuano a scrivere e si eseguono in quell'unica prova ([M7.9](../roadmap/M7-extensions-release.md)); fino ad allora nessuno step aspetta il gioco, nemmeno M0.9 e M4.1, e le ipotesi restano segnate 🔍 | ✅ | Proprietario, 2027-01-01 |
| D-57 | **La suite completa dei test si esegue una volta sola, a progetto completo** (`v1.0.0`, [M7.11](../roadmap/M7-extensions-release.md)): fino ad allora ogni passo esegue solo i test di ciò che tocca e nessuno chiede più se farla girare ([ADR 0007](../adr/0007-git-flow-and-automated-shipping.md) punto 11) | ✅ | Proprietario, 2027-01-01 |
| D-58 | **Il proprio badge non si può nascondere agli altri**: i ranking sono come una licenza o una patente. Si tolgono l'impostazione "nascondi il mio badge agli altri" e il messaggio "nascosto"; ognuno sceglie solo quali badge vedere sul proprio schermo ([Q40](SPEC-11-risks-open-questions.md)). Il canale del reame si può spegnere: allora il badge si vede solo in gilda e in gruppo ([Q42](SPEC-11-risks-open-questions.md)) | ✅ | Proprietario, 2027-01-01 |
| D-59 | Il **kit dell'interfaccia** della famiglia, azeroth-kit, si adotta **prima di M5** ([piano](../roadmap/K-azeroth-kit.md), [ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md)): M5 non comincia finché il passaggio non è finito | ✅ | Proprietario, 2027-01-01 |
| D-60 | **Addon a moduli, da valutare**: con la libreria e il kit al loro posto si valuta, durante il refactor, se dividere Prestige in moduli come Threatwarden aiuta a contenere la memoria. Idea di partenza del proprietario: i moduli sono le **voci del menu principale**, escluse quelle obbligatorie; se manca un modulo necessario l'addon può non partire. È una valutazione con misure ([K.9](../roadmap/K-azeroth-kit.md)): se e come dividere lo decide il proprietario dopo averla letta | ✅ | Proprietario, 2027-01-01 |
| D-61 | **I dati aggiornati di un altro giocatore si chiedono solo quando servono**: quando si apre la sua pagina Prestige, quando si entra in un gruppo, un'istanza, un campo di battaglia o un raid, e quando si apre una pagina con classifiche, statistiche e simili. Mai da soli perché è arrivato un annuncio in gilda o sul canale. Gli annunci periodici (`HEL`) restano: non chiedono nulla e bastano al badge. Sostituisce la richiesta automatica di M4.5; la applica [M4.7b](../roadmap/M4-network-badges.md), e che cosa comporta per le classifiche è [Q45](SPEC-11-risks-open-questions.md) | ✅ | Proprietario, 2027-01-01 |
| D-62 | **Il kit entra subito in tutti gli addon** (2027-01-01), senza aspettare il turno di ciascuno: in Prestige è il passo [K.0](../roadmap/K-azeroth-kit.md), il kit alla `v1.0.0` in `.pkgmeta` con `tools/kit.py` e `kit.toml`, **non caricato dal gioco** e fuori dal pacchetto ([ADR 0022](../adr/0022-the-kit-enters-fetched-not-loaded-and-not-shipped.md)). Il **refactor** (K.1–K.9) si tiene aggiornato nel piano ma **non si comincia**: il turno di [Q43](SPEC-11-risks-open-questions.md) vale per lui. Lo sviluppo non si ferma | ✅ | Proprietario, 2027-01-01 |
| D-63 | **M4.11 si fa prima del kit** (impostazioni di privacy, rete e badge, profilo di un altro giocatore): il turno di Prestige per il refactor può essere lontano e lo sviluppo non si ferma. I suoi controlli e la sua pagina si ridisegnano con il kit ([K.5 e K.6](../roadmap/K-azeroth-kit.md)). M4.12 e M4.13 restano dopo K.9, M5 dopo di loro (D-59) | ✅ | Proprietario, 2027-01-01 |
| D-64 | **Refactor della struttura del codice**: dopo azeroth-lib e accanto al kit, il codice che resta nostro si riordina usando i design pattern dove risolvono un problema preciso, senza che il giocatore veda differenze. Il piano è [S](../roadmap/S-code-structure.md), in dieci passi; il proprietario lo ha aperto tutto il 2027-01-02 ([Q46](SPEC-11-risks-open-questions.md)) | ✅ | Proprietario, 2027-01-01 e 2027-01-02 |
| D-65 | **Un personaggio cancellato e ricreato con lo stesso nome parte da zero**: i dati del vecchio, che il gioco può ridare al nuovo, si mettono da parte interi e non si cancella nulla. Nel dubbio i dati restano dove sono. Precisata da D-66 ([SPEC-04 §10.2.1](SPEC-04-data-model.md), [Q47](SPEC-11-risks-open-questions.md)) | ✅ | Proprietario, 2027-01-02 |
| D-66 | **Ogni personaggio ha un id suo**, fatto dall'addon, che resta lo stesso per tutta la sua vita. Si riparte da zero **solo se il personaggio è stato cancellato** e uno nuovo ne ha preso nome e cognome; **chi si sposta di reame o di ruleset mantiene i punti**, la cronologia e l'id ([SPEC-04 §10.2.1](SPEC-04-data-model.md), [Q48](SPEC-11-risks-open-questions.md)) | ✅ | Proprietario, 2027-01-02 |
| D-67 | **Il giocatore può esportare i suoi dati in JSON e, se serve, importarli**. Il testo ha un codice di controllo e l'import rifiuta un testo modificato a mano; i punti importati **contano** nel rank, e gli altri li vedono **segnati come importati** finché altri giocatori non confermano di aver già visto gli stessi dati. Niente cifratura: una chiave dentro l'addon sarebbe pubblica come il codice. Il piano è [E](../roadmap/E-export-import.md) ([SPEC-04 §10.9](SPEC-04-data-model.md), [Q51](SPEC-11-risks-open-questions.md)) | ✅ | Proprietario, 2027-01-02 |

## 24. Fonti

- Chat di design A–F: private del proprietario, non pubblicate (le decisioni sono in §22).
- Wiki *Prestige and Competitive Recognition*: https://github.com/Finland6738/wow-forever-game-design-proposal/wiki/Prestige-Ranks
- World of Warcraft: Forever, Warcraft Wiki: https://warcraft.wiki.gg/wiki/WoW_Forever
- TOC format: https://warcraft.wiki.gg/wiki/TOC_format
- `C_ChatInfo.SendAddonMessage`: https://warcraft.wiki.gg/wiki/API_C_ChatInfo.SendAddonMessage
- Secret values: https://warcraft.wiki.gg/wiki/Secret_values
- Patch 12.0.0 API changes: https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes
- WoW Forever loads retail addons: https://www.warcrafttavern.com/forever/news/wow-forever-loads-your-retail-addons-keybinds/
