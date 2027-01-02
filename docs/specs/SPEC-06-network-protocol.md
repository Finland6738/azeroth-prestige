# SPEC-06: Protocollo di rete peer-to-peer

> Parte della [specifica di Azeroth Prestige](README.md). Nata dal documento unico v0.4 del 2026-11-26, diviso in file nel bootstrap: la numerazione delle sezioni (§) è quella del documento originale, così i rimandi restano validi in tutti i file. Legenda: ✅ confermato dal proprietario · 🟡 proposta valida fino a diversa decisione ([SPEC-11](SPEC-11-risks-open-questions.md)) · 🔍 da verificare in gioco. Le parti di M4 sono scritte in dettaglio dallo step M4.1 (2027-01-01); `RLY` e `LBD` li definisce M6.1, `CMD` ed `EVT` M5.1, `CTR` M7.1.

## 12. Protocollo di rete peer-to-peer

In breve: ogni client manda ogni tanto un messaggio corto che basta a mostrare il suo badge (`HEL`); il resto del profilo si chiede solo quando serve (`PRQ`, `PRF`); chi uccide un boss insieme se lo conferma a vicenda (`ATT`). Tutto ciò che arriva è **non attendibile** finché non passa i controlli di §12.6 e di [§11.5](SPEC-05-ledger-trust.md).

### 12.1 Trasporto

- Prefisso: `AZPRES`.
- **Invio e ricezione: il modulo *Comm* di azeroth-lib** (`AzerothLib-Comm-1.0`, [ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md)). Registra il prefisso, divide i messaggi lunghi e li ricompone, passa da **ChatThrottleLib** con le sue priorità, dice per ogni messaggio com'è finito. AceComm non si carica: di Ace3 serve in più solo `ChatThrottleLib.lua`.
- **Resta nostro**, perché la libreria non lo fa: il formato dei messaggi (`Domain/Codec.lua`), la coda che aspetta la fine del lockdown (`Network/Comm.lua`), i limiti per mittente, lo smistamento per tipo (`Network/Router.lua`), il canale (`Network/Discovery.lua`). La coda segue la pagina *Send-Queue* della libreria; un modulo già pronto è stato chiesto ([L, richiesta 12](../roadmap/L-azeroth-lib.md#what-prestige-asks-of-the-library)).
- Un messaggio fino a **249 byte** parte in un pezzo solo; più lungo, in pezzi da 248 byte di testo.
- Priorità: `ALERT` per `ATT`; `NORMAL` per `HEL`, `PRQ`, `ATQ` e `ATA`; `BULK` per le risposte `PRF` (M4.7b: sono lunghe, e prima facevano aspettare i messaggi corti) e, da M6, per la sincronizzazione (`RLY`, `LBD`). M6.1 decide come le due cose convivono: in una stessa priorità parte un messaggio alla volta.
- **Account trial:** non si invia nulla, si riceve tutto. Conta come trial solo un sì del client; se il client non risponde si prova, e decide il server. Un sì che arriva tardi svuota anche la coda.
- **Prefisso rifiutato:** il client accetta un numero limitato di prefissi. Quando lo rifiuta, `Comm:Register` risponde `false, "refused"` con il codice del client (da `v0.7.1`): la rete resta spenta, canale compreso, e `/azp debug` lo dice con il codice.

#### 12.1.1 Envelope

```
<ver:1><type:3><seq:2><payload>          6 byte + payload
```

| Campo | Byte | Contenuto |
| --- | --- | --- |
| `ver` | 1 | Versione del protocollo: `1`. Una versione più alta si ignora e si conta, mai un errore |
| `type` | 3 | Tre lettere maiuscole. Un tipo sconosciuto si ignora e si conta |
| `seq` | 2 | `N2`. In una domanda (`PRQ`, `ATQ`) è un numero che il mittente fa avanzare, partendo da un valore casuale a ogni sessione. In una risposta (`PRF`, `ATA`) è quello della domanda. Negli altri tipi vale 0 e non si legge |

**Come cresce il formato.** Campi nuovi si aggiungono solo **in coda** a un messaggio; in `PRF`, dove dopo la testata tutto è sezioni, solo in una **sezione nuova**. Chi legge ignora ciò che avanza, senza nemmeno controllarlo, quindi le versioni vecchie e nuove si parlano. `ver` sale solo se cambia un campo che esiste già.

#### 12.1.2 Come si scrivono i valori

Il payload è una riga di testo a **campi fissi, in Lua puro**: niente CBOR, compressione né Base64. I messaggi sono già corti, ogni byte si prova nei test, un testo ostile non può gonfiarsi quando si apre, e non serve sapere se il client ha `C_EncodingUtil` (V14, §12.8).

| Sigla | Byte | Significato |
| --- | --- | --- |
| `N<k>` | k | Intero da 0 a 64^k − 1, cifra più alta prima, alfabeto `0-9 A-Z a-z - _` (`0` = 0, `_` = 63). Massimi: `N1` 63, `N2` 4 095, `N3` 262 143, `N4` 16 777 215, `N5` 1 073 741 823, `N6` 68 719 476 735 |
| `T` | 6 | `N6`: secondi UTC dell'ora del server |
| `D` | 3 | `N3`: giorno UTC (`floor(t / 86400)`) |
| `S(m)` | 2 + n | `N2` con la lunghezza `n` in byte, poi `n` byte UTF-8, `1 ≤ n ≤ m` (0 dove è detto) |
| `X16` | 16 | 16 cifre esadecimali minuscole |
| `F` | 1 | `N1` letto come bit |

- Una **chiave di personaggio** è `S(64)` nella nostra forma, `Nome-Reame` o `Nome-Cognome-Forever` ([ADR 0021](../adr/0021-the-character-key-keeps-its-form-and-waits-for-the-client.md)); un testo che non ha una delle due forme si rifiuta, ovunque arrivi (`key`, `who`, alt, testimoni).
- Un **contextKey** è `S(64)`, la parte prima di `#` ([SPEC-04 §10.5](SPEC-04-data-model.md)): con un `#` si rifiuta.
- Le categorie vanno sempre nell'ordine di `Ladder.CATEGORIES` (VAN, DEL, PAT, ADV, DIP, ART, MER, STE); nei `peak` il nono è il Global.
- Un numero troppo grande per il suo campo è un errore di chi scrive: il messaggio non parte e si conta. Nessuno viene tagliato in silenzio.
- **Nessun testo ricevuto può contenere** `|`, caratteri di controllo (byte sotto 32, 127) o UTF-8 non valido: finirebbe in un tooltip o in chat come colore, immagine o link.

#### 12.1.3 La coda di invio

Ogni messaggio passa dalla coda, che lo consegna a *Comm* solo quando può partire.

1. **Il lockdown si chiede al momento di inviare**: si parte solo se `Client.Restricted("chat") == false`. Un `nil` (il client non risponde) conta come chiuso. Si chiede prima di **ogni** messaggio. Non basta ascoltare gli eventi: un lockdown che comincia senza eventi si vedrebbe tardi ([SPEC-01 §9.7.7](SPEC-01-platform-architecture.md)). Un client senza quella funzione non ha un lockdown da chiedere: lì conta solo l'esito 11.
2. Con qualcosa in coda si riprova a `RESTRICTIONS_CHANGED` e ogni 5 s. Con la coda vuota non gira nessun timer.
3. Se l'invio torna con 3 (throttle), 8 (throttle del canale) o 11 (lockdown) il messaggio rientra in coda, davanti, e si riprova dopo 5 s; il 3 di solito non arriva qui, perché ChatThrottleLib riprova da sé. Dopo un 11 aspettano tutti; dopo un 3 o un 8 solo i messaggi per la stessa destinazione, e gli altri passano. Se intanto ne è arrivato uno più nuovo con la stessa chiave, parte quello. La vita in coda ferma anche i tentativi. Con ogni altro esito (non in gruppo, senza gilda, destinatario offline, errore) si scarta e si conta.
4. Un messaggio alla volta per ogni priorità è in mano a *Comm*: così un `ATT`, un `HEL`, una domanda o un `ATA` non aspettano un profilo lungo (misure in §12.10).
5. Un messaggio nuovo con la stessa **chiave** sostituisce quello che aspetta, e ne prende il posto: due `HEL` per la gilda non si accumulano.
6. Al massimo 100 messaggi; oltre, esce il più vecchio della priorità più bassa: per prime le risposte `PRF`, che chi ha chiesto può richiedere.
7. La coda vive in memoria: un logout o un `/reload` la perde (limite dichiarato).
8. Il **numero del canale** si chiede al momento di inviare, perché cambia; se nel frattempo il canale non c'è più, il messaggio si scarta.

| Messaggio | Vita in coda | Chiave |
| --- | --- | --- |
| `ATT` | 30 minuti | una per evento |
| `HEL` | 5 minuti | una per canale di invio |
| `PRQ`, `PRF`, `ATQ`, `ATA` | 2 minuti | una per destinatario e tipo |

L'evento di un `ATT` è il suo testo (ora e contextKey).

**Le domande** (`PRQ`, `ATQ`): una sola aperta per giocatore e tipo, al più 50 in tutto. Il tempo di §12.2.8 parte quando la domanda è **uscita**, non quando entra in coda: durante un lockdown scadrebbe prima di partire. Chi ha chiesto riceve sempre una risposta, una volta: i dati, oppure il motivo (tempo scaduto, non partita).

### 12.2 Tipi di messaggio

| Tipo | Canale | Contenuto | Dimensione tipica · massima | Frequenza |
| --- | --- | --- | --- | --- |
| `HEL` (beacon) | GUILD, CHANNEL, PARTY/RAID/INSTANCE_CHAT | Versione e riassunto del profilo: basta per il badge | 48 · 48 byte | Login, ogni 15 min ± 20%, promozioni, ingresso in un gruppo |
| `PRQ` | WHISPER | Richiesta del profilo: testata o completo | 7 · 7 | Su richiesta, al più 1 ogni 2 s e 30 al minuto |
| `PRF` | WHISPER | Testata con il digest del ledger; a richiesta le sezioni di dettaglio | testata 182 · 300; completo ~1 800 · 5 520 | Risposta |
| `ATT` | PARTY/RAID/INSTANCE_CHAT | "C'ero anch'io a questo evento" | 32 · 211 | Dopo un evento di gruppo |
| `ATQ` | WHISPER | "Hai confermato X a questo evento?" | 48 · 144 | Quando si apre un profilo completo |
| `ATA` | WHISPER | Sì, o non lo so | 7 · 7 | Risposta |
| `RLY` | CHANNEL, GUILD | Rilancio di riepiloghi di profili **offline** (seconda mano) | M6.1 | Max 20 profili ogni 10 min |
| `LBD` | CHANNEL, GUILD | Digest dei posti apex: un hash per ogni coppia categoria/apex (63 hash). L'elenco completo dei nomi di una fascia si scarica via WHISPER solo se il proprio hash non coincide con quello di maggioranza | M6.1 | Dopo il reset settimanale |
| `CMD` | WHISPER | Commendation | M5.1 | Su azione utente |
| `EVT` | GUILD, CHANNEL, WHISPER | Ciclo di vita di un Prestige Event (create, check-in, close) | M5.1 | Su azione utente |
| `CTR` | CHANNEL, WHISPER | Prestige Contracts (fase 3) | M7.1 | Su azione utente |

Le dimensioni comprendono l'envelope. Chi riceve rifiuta un messaggio più lungo del massimo del suo tipo, con un margine per i campi futuri: 120 byte per `HEL`, 249 per i tipi corti, **6 144** per `PRF` (25 pezzi).

#### 12.2.1 `HEL`

| Campo | Byte | Contenuto | Controllo |
| --- | --- | --- | --- |
| `v` | `N4` | Versione del profilo (§12.2.7) | 1 ≤ `v` ≤ versione massima di adesso + 1 440 |
| `rv` | `N2` | Ruleset con cui sono calcolati i punti | ≥ 1 |
| `gp` | `N5` | Global Prestige | — |
| `peak` | 9 × `N2` | Step più alto per categoria, poi Global | 1…104 |
| `fc` | `N1` | Categoria in evidenza, 1…8; 0 = la più alta | 0…8 |
| `vr` | `N2` | Verified ratio in percento ([§11.4](SPEC-05-ledger-trust.md)) | 0…100 |
| `h` | `N6` | Hash del profilo: `Hash.Fast` della testata da `rv` in poi | ≤ 2³² − 1 |
| `fl` | `F` | 1 = riservato, si scrive 0 e non si legge · 2 = il dettaglio è condiviso · 4 = punti non coperti dal ledger · 8 = ha importato i suoi dati (E.3, `Codec.FLAG_IMPORTED`, [SPEC-04 §10.9.8](SPEC-04-data-model.md); nessun controllo lo usa) · gli altri bit sono riservati | i bit riservati si ignorano, ma restano nel numero letto: `h` li copre |
| `av` | 3 × `N1` | Versione dell'addon (maggiore, minore, correzione); `000` = build di sviluppo | — |

Totale 42 + 6 = **48 byte**. Con `HEL` un client sa già tutto per il badge di §14.3: rank Global e categoria in evidenza. `av` serve alla diagnostica e all'avviso di versione nuova ([#176](https://github.com/Finland6738/azeroth-prestige/issues/176)), che M4 non mostra.

#### 12.2.2 `PRQ`

| Campo | Byte | Contenuto |
| --- | --- | --- |
| `want` | `N1` | 1 = solo la testata · 2 = anche le sezioni. Altri valori si rifiutano |

Totale **7 byte**. La versione già nota non viaggia: chi chiede sa già da `HEL` che c'è qualcosa di nuovo.

#### 12.2.3 `PRF`

```
<envelope 6><testata ≤ 288><sezioni, solo con want = 2 e dettaglio condiviso><somma N6>
```

`somma` è `Hash.Fast` di tutto il messaggio che la precede, envelope compreso: *Comm* non ha un controllo suo, e un pezzo mancante non deve diventare un profilo sbagliato.

**Testata** (128 byte fissi + nome + gilda):

| # | Campo | Byte | Contenuto | Controllo |
| --- | --- | --- | --- | --- |
| 1 | `key` | `S(64)` | Chiave del personaggio | **Uguale alla chiave ricavata dal mittente** (§12.6) |
| 2 | `v` | `N4` | Versione del profilo | come in `HEL` |
| 3 | `rv` | `N2` | Ruleset | ≥ 1 |
| 4 | `cr` | `T` | `createdAt` del personaggio | tra il 2026-11-01 e adesso + 1 ora |
| 5 | `pts` | 8 × `N5` | PP per categoria | — |
| 6 | `peak` | 9 × `N2` | Come in `HEL` | 1…104 |
| 7 | `gp` | `N5` | Global Prestige | uguale alla formula ([§11.5](SPEC-05-ledger-trust.md)) |
| 8 | `fc` | `N1` | Categoria in evidenza | 0…8 |
| 9 | `vr` | `N2` | Verified ratio totale | 0…100 |
| 10 | `vrc` | 8 × `N2` | Verified ratio per categoria (gli apex chiedono quello) | 0…100 |
| 11 | `cls` | `N1` | `classID` del client | 1…63 |
| 12 | `race` | `N2` | `raceID` del client | ≥ 1 |
| 13 | `lvl` | `N2` | Livello | 1…4 095 |
| 14 | `fac` | 1 | `A`, `H` o `N` | uno dei tre |
| 15 | `gld` | `S(96)` | Gilda; lunghezza 0 se non c'è | testo pulito |
| 16 | `fl` | `F` | Come in `HEL` | — |
| 17 | `av` | 3 × `N1` | Come in `HEL` | — |
| 18 | `dn` | `N4` | Digest del ledger: quante voci | — |
| 19 | `dh` | `X16` | Digest del ledger: l'hash ([SPEC-04 §10.8](SPEC-04-data-model.md)) | 16 cifre |

**Sezioni**: `<sigla:1><lunghezza:N3><corpo>`, una volta ciascuna, in qualsiasi ordine, anche senza righe. Una sigla sconosciuta si salta: così M5 e M6 aggiungono Hardcore, regni apex e titolo senza cambiare `ver`. Una sezione conosciuta ma malformata (ripetuta, con troppe righe o con una riga a metà) fa scartare tutto il messaggio.

| Sigla | Contenuto | Una riga | Righe | Corpo massimo |
| --- | --- | --- | --- | --- |
| `S` | Totali per regola, dai PP più alti | `ruleId S(24)`, quante volte `N4`, PP `N5`, PP verificati `N5` | 64 | 2 560 |
| `E` | Ultimi eventi contati, dal più recente | riga di `S` (`N2`, da 1), giorno `D`, PP `N4`, livello `N2`, livello più alto nel gruppo `N2` (0 = non letto, 4 095 = "teschio"), fiducia `N1` (0…3) | 40 | 560 |
| `K` | Settimane migliori | settimana `N3` ([Q23](SPEC-11-risks-open-questions.md)), PP `N5` | 5 | 40 |
| `A` | Alt pubblici | chiave `S(64)` | 10 | 660 |
| `W` | Conferme da verificare | contextKey `S(64)`, ora `T`, testimone `S(64)` | 10 | 1 380 |

- La riga di `S` che `E` nomina deve esserci **nello stesso messaggio**, altrimenti `E` è malformata. Chi scrive lascia fuori gli eventi di una regola che non sta tra le 64.
- `E` porta il **giorno**, non l'ora, e mai il contextKey: dice quanto e che cosa si gioca, non quando si è in linea. Gli eventi importati portano lo stesso livello nei due campi, come nel ledger.
- In `A` va solo un alt con `publicAlt` acceso e **mai una voce con `renamedTo`**: un nome vecchio non si pubblica come attuale. La sezione parte **solo se è pubblico anche il personaggio che gioca** (M4.5): altrimenti il suo profilo direbbe di chi è, cosa che nessuno ha scelto. Al più 10, in ordine alfabetico, e si leggono al momento di rispondere: spegnere l'interruttore vale subito.
- `vr`, `vrc` e i PP verificati di `S` sono quelli di [SPEC-05 §11.4](SPEC-05-ledger-trust.md) (M4.6). La fiducia di una riga di `E` è quella con cui l'evento conta (`Attestation.Level`), non quella salvata: una quest fatta dal vivo vale 2 anche se nel ledger ha 1, altrimenti `E` e `S` si contraddirebbero.
- In `W` vanno gli eventi **saliti a livello 3** più recenti tra gli ultimi 100, uno per testimone finché si può, poi altri dal più recente. Il contextKey è il soggetto, senza `#`. Un nome scritto in un evento che non è salito non parte, e mai il nome di un nostro personaggio (può esserlo diventato dopo). Senza righe la sezione manca.
- Totale: 6 + 288 + 5 × 4 + 5 200 + 6 = **5 520 byte**, 23 pezzi. Il caso tipico (20 regole, 40 eventi, 10 conferme) è di circa 1 800 byte, 8 pezzi.

#### 12.2.4 `ATT`

| Campo | Byte | Contenuto | Controllo |
| --- | --- | --- | --- |
| `t` | `T` | Ora del server dell'evento | tra adesso − 32 min e adesso + 2 min |
| `n` | `N1` | Quanti contextKey | 1…3 |
| `k` | n × `S(64)` | I contextKey, ad esempio `enc:1234` e `inst:36` | testo ASCII pulito |

Totale massimo 6 + 7 + 3 × 66 = **211 byte**: sempre un pezzo. Una kill che dà più eventi manda **un solo** `ATT`. L'hash dell'evento, previsto nella prima stesura, non c'è più: dipende dalla chiave di chi lo manda, e nessuno poteva controllarlo.

#### 12.2.5 `ATQ`

| Campo | Byte | Contenuto |
| --- | --- | --- |
| `who` | `S(64)` | Il personaggio di cui si chiede |
| `t` | `T` | Ora dell'evento |
| `k` | `S(64)` | Il contextKey |

Totale massimo **144 byte**.

#### 12.2.6 `ATA`

| Campo | Byte | Contenuto |
| --- | --- | --- |
| `a` | `N1` | 1 = sì, l'ho confermato · 0 = non lo so. Altri valori si rifiutano |

Totale **7 byte**. Lo 0 non è un'accusa: il registro dura 90 giorni, e chi ha reinstallato non ricorda più nulla.

#### 12.2.7 La versione del profilo

- Il profilo si ricostruisce quando cambia qualcosa (punti, livello, gilda, categoria in evidenza, impostazioni) **e** qualcuno deve leggerlo (un `HEL` o una risposta), al più una volta ogni 60 s.
- Se l'hash `h` è diverso dall'ultimo salvato, la versione sale: `v = max(v salvata + 1, minuti dal 2026-01-01 00:00 UTC)`. Così cresce sempre, anche per chi ha perso i dati salvati: la versione nuova è comunque più alta di quella che gli altri ricordano. `N4` basta per 31 anni.
- Si salvano `profileVersion` e `profileHash` ([SPEC-04 §10.1](SPEC-04-data-model.md)).
- **La versione sale anche al primo profilo di ogni sessione**, con lo stesso hash (M4.5). Dopo un crash, o su un secondo computer, la versione salvata è più vecchia di quella che gli altri ricordano: con lo stesso hash resterebbe indietro, e ogni `HEL` verrebbe scartato come vecchio fino al prossimo cambiamento. Costa nulla: l'hash è uguale, e nessuno chiede di nuovo la testata.
- Una `v` salvata che sta più di 1 440 minuti avanti viene da un orologio sbagliato, e tutti la rifiuterebbero: si riparte dai minuti di adesso.
- **Quando un profilo non c'è**: finché il client non ha detto chi è il giocatore, la sua classe, la sua razza e il suo livello; prima del ricalcolo del login; con i dati del personaggio in sola lettura (sono di una versione più nuova, o la migrazione non è riuscita: i numeri potrebbero voler dire altro); con un account trial. Fino ad allora non parte nulla, e una domanda resta senza risposta.
- **Il ledger si legge a pezzi** in un lavoro di *Jobs*, anche in combattimento (1 ms per fotogramma): così nessun profilo blocca un fotogramma.
- **Punti simulati** (Q22, solo build di sviluppo): si **tolgono** da punti, GP, `peak`, sezioni e digest ([SPEC-04 §10.8](SPEC-04-data-model.md)). Tacere finché ci sono non andrebbe: chi passa poi a una versione di rilascio non può più cancellarli, e tacerebbe per sempre.

#### 12.2.8 Frequenze

Stanno tutte in `Sync.RATES` (`Network/Sync/Common.lua`), tranne quelle di `ATT` e `ATQ`, che decide `Domain/Attestation.lua` (`Attestation.LIMITS`, M4.6).

| Che cosa | Regola |
| --- | --- |
| Primo `HEL` | tra 10 e 40 s dopo il login, a caso |
| `HEL` periodico | ogni 15 min ± 20% su gilda, canale e gruppo, se ci sono |
| `HEL` per una promozione | 5 s dopo l'ultima, mai due entro 60 s, e non prima che il profilo si possa rifare (60 s dal precedente): altrimenti direbbe il rank di prima. Se non è cambiato nulla che gli altri vedano (una promozione simulata) non parte |
| `HEL` che non può partire (canale non ancora unito, lockdown più lungo della vita in coda, rifiuto del client) | si riprova dopo 5 s, poi 10, 20… fino a 300 |
| `HEL` per un gruppo | una volta per gruppo, a caso tra 3 e 10 s dopo l'ingresso, e quando entra qualcuno, mai due entro 60 s |
| `PRQ` | Solo quando i dati servono (§12.3). 1 ogni 2 s, 30 al minuto, una sola in attesa per giocatore e 15 in tutto. Senza risposta in 30 s (testata) o 120 s (completo), o con un rifiuto del client, il giocatore non si richiede per 10 min, e cade anche la domanda che intanto aspettava dietro a quella (§12.3); una domanda rimasta ferma per il nostro lockdown non conta. Dopo una risposta si aspettano i tempi della riga sotto |
| `PRQ` per chi è nel gruppo | una volta per giocatore finché restiamo in un gruppo, con `want = 1`. Se scade il tempo, **una seconda e ultima volta** dopo 30–90 s a caso (`Sync.RATES.SECOND`, M4.7b): il messaggio può essersi perso, o chi risponde era occupato. Se è rimasta ferma per il nostro lockdown, torna in fila |
| `PRF` in risposta | 50 pezzi al minuto in tutto; per lo stesso giocatore una testata ogni 30 s e un completo ogni 2 min. Oltre, la domanda si ignora. Partono con la priorità `BULK`. Il limite totale si guarda per primo: così chi chiede in massa non riempie nemmeno la memoria |
| `ATQ` | al più 3 per profilo aperto, a 3 testimoni diversi, 1 ogni 10 s, con 30 s per rispondere. Mai al proprietario né a un nostro personaggio: se il testimone siamo noi si guarda nel proprio `witnessLog`. Un sì già avuto non si chiede di nuovo nella sessione. In fila al più 30, prima quelle del profilo aperto per ultimo |
| `ATA` in risposta | 6 al minuto per giocatore (le domande oltre le scarta `Router`), 30 in tutto. Con il dettaglio spento nessuna risposta, che per chi chiede vale come un "non lo so" |
| `ATT` | 2 s dopo l'ultimo evento della stessa kill |

La media resta sotto 1 messaggio al secondo ([§17](SPEC-01-platform-architecture.md)); le misure sono in §12.10.

**Traffico "Basso"** (`account.settings.net.traffic`, [§14.6](SPEC-08-ui-badges.md), M4.11). Fa due cose, dentro i limiti della tabella e senza cambiare il protocollo:

- l'intervallo del `HEL` periodico è il doppio (`Sync.RATES.LOW`) su gilda, canale e gruppo: 30 min invece di 15, e il doppio di `Discovery.Interval` sul canale. I `HEL` per una promozione o per l'ingresso in un gruppo restano;
- non parte nessun `PRQ` se non per un profilo aperto: niente testata del gruppo e niente testata per una riga di pagina (`Sync:Want(key, 1)` risponde `LOW`). Le domande già in fila che non sono di un profilo aperto si tolgono. Le `ATQ` di un profilo aperto restano, come le risposte agli altri.

Il cambio vale subito: il prossimo `HEL` di gilda e canale si sposta al nuovo intervallo dall'ultimo mandato. Un effetto da sapere: si scrive solo a chi si è sentito da poco (§12.3, 4/3 dell'intervallo del canale, **senza** il raddoppio del "Basso": chi chiede non sa il livello dell'altro), quindi chi ha il traffico "Basso" può essere interrogato solo per una parte del tempo.

Il **canale del reame** riacceso annuncia entro 5 s, mai a meno di 60 s dal `HEL` precedente sul canale. La scelta della **categoria in evidenza** parte come un `HEL` per una promozione.

### 12.3 Discovery su un mega-realm

- **Canale custom nascosto** `AzPrestige1`: unito con `JoinTemporaryChannel` 10 s dopo il login, fuori dal combattimento, e tolto dai riquadri della chat, al momento e 3 s dopo. Se l'unione non riesce si riprova due volte, ogni 30 s, poi basta fino al login dopo. Chi esce a mano dal canale resta fuori fino al login dopo. Raggiunge chi è fuori da gilda e gruppo. Ci passano solo `HEL` e, da M6, `RLY` e `LBD`. 🔍 V4: limiti del canale, cross-faction e numero di membri.
- **Budget di traffico:** con 10 000 utenti attivi e un `HEL` ogni 15 min arrivano circa 11 messaggi al secondo, 530 byte al secondo.
- **Intervallo adattivo:** ogni client misura i messaggi del canale negli ultimi 5 minuti. Sopra 20 al secondo l'intervallo del canale passa da 15 a 30 min, poi a 60; torna indietro quando, con l'intervallo più corto, starebbe sotto 16. Un passo alla volta, e mai due in 5 minuti: cambiano anche gli altri, e l'effetto si vede solo dopo. Nei primi 5 minuti si divide per il tempo misurato, almeno 60 s. Nessun timer: si guarda quando arriva un messaggio e quando si chiede l'intervallo. Gilda e gruppo restano a 15.
- **Sharding** (`AzPrestige1..4` per hash del nome): resta una **riserva**, con una costante di build (`Discovery.SHARDS = 1`). Aiuta solo se il canale ha un tetto di membri: chi vuole vedere tutti dovrebbe ascoltare tutti i canali, quindi il traffico in arrivo non scende; e se ogni client decidesse da solo, il reame si dividerebbe. La scelta viene dai numeri di M4.7 e da V4.
- **I dati si chiedono solo quando servono** ([D-61](SPEC-00-vision-scope.md), M4.7b). Un `HEL` della gilda o del canale **non fa mai partire una domanda**: aggiorna ciò che si sa di quel giocatore, e al badge basta. Nessun badge chiede nulla. Un `PRQ` parte in tre casi:
  - **Profilo aperto:** `want = 2`, subito. Diventa `want = 1` se il suo `HEL` dice che il dettaglio non è condiviso.
  - **Riga di una pagina** (classifiche e statistiche, M6): `want = 1`, per le righe che la pagina chiede con `Sync:Want`. Oggi nessuna pagina lo fa.
  - **Gruppo, raid, istanza, campo di battaglia:** `want = 1`, quando si sente **nel gruppo** il `HEL` di un membro e la sua testata manca o ha un hash diverso. Una volta per membro, finché **noi** restiamo in un gruppo: una promozione intanto aggiorna il badge, non la testata, e chi esce e torna non si richiede. In un campo di battaglia o in un raid aperto si entra e si esce di continuo, e a ogni ingresso tutti rimandano il `HEL`: altrimenti tutti richiederebbero a tutti. L'elenco si svuota solo quando usciamo dal gruppo. Un party che diventa raid è la stessa permanenza; passando direttamente in un altro gruppo si chiede solo a chi non si era ancora incontrato.
- **Chi passa prima:** il profilo aperto, poi la riga di una pagina, poi i membri del gruppo. A parità, per i primi due chi è arrivato più tardi; tra i membri del gruppo **uno a caso**: chi entra insieme sente gli stessi `HEL`, e nello stesso ordine chiederebbero tutti allo stesso giocatore (§12.10).
- **Una domanda chiesta mentre un'altra allo stesso giocatore è aperta** (un profilo aperto mentre si aspetta la testata del gruppo) aspetta la fine della prima. Dopo una risposta parte, se serve ancora. Se la prima finisce senza risposta o con un rifiuto **non parte**: il giocatore ha i suoi 10 minuti di silenzio (§12.2.8) e le due finiscono insieme, con un solo `PROFILE_QUESTION_ENDED` e lo stesso motivo. Due eccezioni: il primo tempo scaduto di un membro del gruppo non apre il silenzio, quindi un profilo aperto prende il posto della seconda volta e parte subito; e dopo una domanda rimasta ferma per il nostro lockdown quella che aspettava parte, perché non l'ha ignorata nessuno.
- **Uscendo dal gruppo** le domande ancora in fila per i suoi membri si lasciano cadere.
- **Solo chi si è sentito da poco:** negli ultimi 4/3 dell'intervallo del canale (20 minuti con quello normale). Chi tace da più tempo può essere uscito.
- **Mai un whisper a chi non si è mai sentito**, e mai a un nome costruito da noi: il destinatario è il testo del mittente dell'ultimo messaggio ricevuto in questa sessione. Un whisper a chi è uscito può far scrivere al gioco una riga gialla in chat 🔍.

### 12.4 Merge dei profili

**Prima mano** = il mittente è il proprietario. **Seconda mano** = `RLY` (M6). Ogni regola ha il suo caso di prova, con il nome che avrà in `Tests/test_profile_store.lua` (M4.4) o, dove detto, in un altro file.

| # | Regola | Caso di prova |
| --- | --- | --- |
| G1 | Un dato di prima mano con `v` maggiore sostituisce quello in cache | `merge: first hand, higher v, replaces` |
| G2 | Prima mano con la stessa `v` e lo stesso hash: cambia solo "visto l'ultima volta" | `merge: first hand, same v and hash, touches seen only` |
| G3 | Prima mano con la stessa `v` e hash **diverso**: vale l'ultimo arrivato, e si conta | `merge: first hand, same v, other hash, last one wins` |
| G4 | Prima mano con `v` minore di un dato di prima mano: si ignora (è un messaggio arrivato tardi) | `merge: first hand, lower v, ignored` |
| G5 | Un `HEL` più nuovo aggiorna il badge e lascia la testata di prima, che risulta vecchia finché non arriva il `PRF` | `merge: beacon newer than the head` |
| G6 | Prima mano contro seconda mano: la prima mano vince **sempre**, qualunque sia `v` | `merge: first hand beats second hand of any v` |
| G7 | Seconda mano con una prima mano già nota: si ignora, **qualunque sia `v`** | `merge: second hand under a first hand, ignored` |
| G8 | Seconda mano nuova da **un** relay: entra con `src = 3`, mostrata ma esclusa dagli apex | `merge: one relay gives src 3` |
| G9 | Un **secondo relay distinto** con la stessa `v` e lo stesso hash: `src = 2`. Il proprietario, i nostri personaggi e lo stesso relay due volte non contano | `merge: two distinct relays give src 2`, `merge: the same relay twice stays src 3` |
| G10 | Due relay che danno la stessa `v` con hash diversi: resta il primo, `src = 3` (se era già 2, resta 2) | `merge: relays that disagree stay src 3` |
| G11 | La seconda mano non abbassa mai PP, `peak` o GP già noti: si rifiuta tutta | `merge: second hand never lowers` |
| G12 | Prima mano con PP molto più bassi e lo **stesso** `cr`: si accetta ed è `flagged`; un calo che una sessione persa spiega non lo è ([§11.5](SPEC-05-ledger-trust.md), C4) | `merge: lower points, same start, flagged` |
| G13 | Prima mano con PP più bassi e un **altro** `cr`: è un nuovo inizio (reinstallazione, personaggio rifatto) o un secondo computer, si accetta senza flag | `merge: lower points, new start, accepted` |
| G14 | Un nostro personaggio non si scrive mai dalla rete, da nessuna mano | `merge: my own characters are never written` |
| G15 | Tolta il 2027-01-01: era la regola del badge nascosto, che non esiste ([Q40](SPEC-11-risks-open-questions.md)) | — |
| G16 | `rv` più alta della nostra: il profilo si tiene e si mostra, senza i controlli che chiedono il ruleset | `merge: unknown ruleset, stored unchecked` |
| G17 | `key` diversa dalla chiave del mittente: si rifiuta il messaggio | `test_router.lua`: `a profile under another name is refused` |
| G18 | Una sezione che arriva vuota o manca non cancella la testata; il dettaglio vale solo per la sessione | `merge: no sections, the head stays` |

G6 corregge la prima stesura: un relay bugiardo con una `v` enorme non può più bloccare il profilo vero. M4.4 corregge G7 per lo stesso motivo: con una `v` più alta un relay avrebbe portato un profilo di prima mano a `src = 3`, fuori dagli apex. Il prezzo: di chi non si sente più resta l'ultimo dato di prima mano, anche se un relay ne ha uno più nuovo. Lo riesamina M6.1.

**Il confronto è tra dati dello stesso tipo** (M4.4): un beacon con il beacon salvato, una testata con la testata. Una testata con `v` pari o più alta di quella del beacon riscrive anche il beacon. Una testata arrivata tardi, più nuova di quella salvata ma più vecchia del beacon, si prende e lascia il beacon. Quando un beacon di prima mano trova un profilo di seconda mano, la testata del relay si toglie: con un hash costruito apposta passerebbe per quella del proprietario.

G8–G11 si scrivono e si provano già in M4.4, sulla funzione che M6.3 userà; nessun messaggio di M4 le fa girare.

**Ciò che M6 deve decidere prima di assegnare posti apex e di usare `Relay`** (trovato in M4.4; in M4 nessuno di questi casi tocca un altro giocatore):

- Una `rv` inventata salta quasi tutti i controlli (G16), e un `HEL` senza testata non si può controllare a fondo: un profilo con una `rv` sconosciuta o senza testata non dovrebbe avere un posto.
- C8–C10 valgono per la versione che li ha mostrati: una versione nuova senza sezioni toglie il segno.
- Un solo relay con una `v` più alta e punti più alti sostituisce anche un profilo con `src = 2`, e poi i relay onesti risultano più bassi (G11), finché non si sente il proprietario.

### 12.5 Persistenza dei profili di chi non usa più l'addon (✅ 5.8 / 5.21-C)

- Il profilo vive nelle cache degli altri e circola via `RLY`. Ogni client rilancia a rotazione i profili offline di valore: top della classifica, detentori ed ex detentori di apex, membri di gilda.
- Si salva la **testata**, non il dettaglio. Come si salva e chi esce quando lo spazio finisce: [SPEC-04 §10.2 e §10.3](SPEC-04-data-model.md).
- Limite dichiarato: se **nessun** client conserva un profilo, quel profilo si perde. Con la politica di eviction i profili rilevanti, cioè top e albo apex, sono praticamente sempre conservati.

### 12.6 Ricezione: che cosa si controlla

Ogni passo che fallisce scarta il messaggio, lo conta per motivo in `/azp debug` e non solleva mai un errore.

1. **Valori secret**: *Comm* non li consegna. Il resto si legge comunque solo dopo `Safe.IsSecret`.
2. **Chi manda.** La chiave del mittente viene da **una sola funzione**, `Router.KeyOf(sender)`: `Client.SavedName(sender)` della libreria, accettata solo se ha una delle due forme di `Config.CharKey`, è lunga al più 64 byte e non ha `|` né caratteri di controllo. Un nome senza cognome (`"name only"`) o ambiguo non è una chiave: si scarta. Su un client con reami, un nome senza reame è del nostro reame (*Comm* toglie il nostro dal nome, e `SavedName` da sola non lo rimette).
3. **Il nostro eco** (`KeyOf(sender)` = la nostra chiave, oppure `Client.IsPlayer(sender)` dice sì) si ignora, e si conta a parte.
4. **Bilancio per mittente**: 30 messaggi e 16 KB al minuto, in tutto; `ATT` 20 al minuto, `ATQ` 6. Il minuto parte dal primo messaggio; ciò che va oltre si scarta e non prolunga l'attesa. Al più 200 mittenti diversi seguiti, poi esce quello sentito da più tempo: chi inonda resta seguito.
5. **Envelope**: lunghezza, versione, tipo, canale ammesso per quel tipo (§12.2). Un `ATT` che arriva per whisper non prova che si era in gruppo: si scarta. Con il canale del reame spento dal giocatore si scarta anche ciò che arriva da un canale.
6. **Una risposta serve solo se c'è la domanda**: `PRF` e `ATA` devono avere lo stesso giocatore e lo stesso `seq` di una richiesta ancora aperta. Un profilo mandato senza chiederlo si scarta, e senza una domanda aperta per quel giocatore non si legge nemmeno. In un `PRF` la `key` deve essere quella del mittente (G17).
7. **I campi**: ognuno con il controllo della sua tabella; numeri solo nell'alfabeto, lunghezze dentro il messaggio, somma giusta. Lo fa tutto `Codec.Decode(text, now)`, a cui chi riceve dà l'ora del server: senza un'ora i messaggi con un controllo su "adesso" (`v`, `cr`, la `t` di `ATT`) si rifiutano.
8. **La plausibilità** ([§11.5](SPEC-05-ledger-trust.md)): qui non si scarta più, si segna `flagged`.

**A chi si può rispondere.** Il testo del mittente si ricorda, per il whisper, solo dopo un messaggio che ha passato tutti i controlli. Il limite è più largo dei 200 del bilancio, perché sul canale passano migliaia di giocatori e un `PRQ` può partire 20 minuti dopo il loro `HEL`: si ricordano almeno gli ultimi 5 000, al più 10 000, e solo nella sessione.

*Comm* si registra con `maxBytes = 6144`, `timeout = 120`, `maxStreams = 64`: al peggio 384 KB di messaggi a metà.

Ciò che non si può impedire, e si dichiara: un client modificato può mandare dati falsi **su sé stesso**. Non può farlo a nome di altri, perché il nome del mittente lo mette il server.

### 12.7 Privacy: che cosa esce dal computer

| Dato | Esce? | Quando |
| --- | --- | --- |
| Nome, livello, classe, razza, fazione, gilda | sì | testata; sono dati che il gioco mostra già |
| PP, rank, GP, categoria in evidenza, `vr`, data di inizio con l'addon, digest, versione dell'addon | sì | `HEL` e testata |
| Totali per regola, ultimi 40 eventi con il giorno, settimane migliori | sì, **spegnibile** | sezioni, con "Condividi il profilo dettagliato" ([Q39](SPEC-11-risks-open-questions.md)) |
| Nomi di chi ha confermato i miei eventi (al più 10), con evento, data e ora | sì, **spegnibile** | sezione `W`, con la stessa impostazione (✅ [Q39](SPEC-11-risks-open-questions.md)) |
| I miei alt | **no**, salvo scelta | sezione `A`, un personaggio alla volta (`publicAlt`, spento), e solo dal profilo di un personaggio anch'esso pubblico (§12.2.3) |
| "Ero a quel boss" | sì | `ATT`, solo al gruppo |
| Con chi ho fatto un boss | solo a chi lo chiede con nome, boss e ora giusti | `ATA`; spento con il dettaglio |
| GUID, account, BattleTag, gli altri personaggi, i nomi vecchi (`renamedTo`) | **mai** | — |
| Oro, prezzi, controparti di scambi, aste e duelli, posizione | **mai** | — |
| ContextKey degli eventi non confermati, motivi degli eventi a 0 PP, stato anti-boost, eventi `SIM`, `bad` | **mai** | — |
| "Ha importato i suoi dati" | sì (E.3) | un bit di `fl` in `HEL` e testata: né quando, né quanti punti |
| Il testo di `/azp export` (piano E) | **mai** dall'addon | lo copia il giocatore, e lo dà a chi vuole. Contiene storia, punti e nomi di chi ha confermato; non GUID, impostazioni, altri personaggi ([SPEC-04 §10.9.2](SPEC-04-data-model.md)) |
| Impostazioni, rapporto di `/azp debug`, profili di altri (fino a `RLY`, M6) | **mai** | — |

- **Gli alt** si dichiarano un personaggio alla volta in Impostazioni (M4.11): viaggiano solo se sono accesi sia il personaggio in gioco sia l'altro, solo con il dettaglio, e l'elenco si legge quando parte la risposta, quindi un cambio vale subito.
- **`/azp privacy`** (M4.11, solo con `network` acceso) dice che cosa esce, che cosa non esce mai e che cosa resta agli altri, con le scelte del momento: canale, dettaglio, alt.
- **Account di prova**: non possono inviare messaggi degli addon. Lo si dice una volta per sessione, nella card Rete, in `/azp privacy` e nella pagina di un altro.
- **Il badge non si nasconde** (✅ [D-58](SPEC-00-vision-scope.md), Q40): i rank sono come una patente, chi usa l'addon li mostra. Nessuna impostazione ferma l'invio di rank e punti a gilda e gruppo. Ognuno sceglie solo quali badge vedere **sul proprio schermo** ([§14.3](SPEC-08-ui-badges.md)).
- **Il dettaglio spento** vale subito, anche per un profilo costruito un attimo prima. Ciò che è già arrivato ad altri resta nella loro sessione.
- **Canale del reame** (✅ [Q42](SPEC-11-risks-open-questions.md)): si può spegnere (predefinito acceso). Spento, il client esce dal canale e non ci manda né riceve `HEL`: gilda e gruppo vedono ancora il badge, gli altri giocatori no. L'impostazione lo dice.
- **Q21, applicata come proposta**: nessun comando "dimentica il mio profilo". Ciò che è uscito resta nelle cache degli altri; `/azp privacy` lo dice.

### 12.8 Assunzioni 🔍

Il probe di M0 non è stato eseguito e nessuno step lo aspetta: il gioco si prova una volta sola, alla fine ([D-56](SPEC-00-vision-scope.md)). Ogni riga dice su che cosa si conta e che cosa cambia se il gioco dice altro.

| # | Assunzione | Che cosa si sa | Se il gioco dice altro |
| --- | --- | --- | --- |
| V4-a | Il canale si unisce, resta nascosto e accetta messaggi addon | Le funzioni sono nel dump; mai provato | `Discovery.CHANNEL = false`, una costante: restano gilda, gruppo e whisper. Il formato non cambia. Le classifiche diventano più locali (rischio R2) |
| V4-b | Il throttle è di circa 10 messaggi, poi 1 al secondo per prefisso, e i whisper fuori dalle istanze sono a parte | Visto dalla libreria su Forever con un client solo (2026-12-27) | Si cambiano i numeri di §12.2.8, che stanno tutti in un punto |
| V4-c | Il canale e i whisper raggiungono anche l'altra fazione | Non provato | Ogni fazione vede solo la sua; lo si dice nella pagina delle classifiche |
| V4-d | Il canale regge migliaia di membri | Non provato | `Discovery.SHARDS = 4`: si scrive sul canale del proprio hash e si ascoltano tutti |
| V5-a | Il lockdown vale per gli encounter e poco più, e finisce mentre il gruppo c'è ancora | Non provato. La coda non si basa su nessun evento | Se dura **tutta l'istanza**, gli `ATT` partono all'uscita; chi si separa prima li perde. Si alza la vita in coda degli `ATT` (una costante); il badge nel gruppo arriva dal `HEL` mandato all'ingresso, che va anticipato |
| V5-b | Il client dice se c'è il lockdown | Un `nil` conta come chiuso | Se rispondesse **sempre** `nil` non partirebbe nulla: si userebbe solo l'esito 11 dell'invio, una riga della coda |
| V14 | `C_EncodingUtil` esiste | Visto dalla libreria su Forever (2026-12-27) | **Non cambia nulla**: M4 non lo usa. Lo userà solo l'export ([ADR 0024](../adr/0024-the-export-text-is-written-by-our-own-code.md)), che senza mostra il testo non compresso. Se un giorno i messaggi crescessero si aggiunge la compressione con `ver = 2`; LibSerialize e LibDeflate non servono |
| Nome | Il mittente arriva con il cognome, in una forma che `Client.SavedName` riconosce | Mai visto il messaggio di un altro giocatore | Cambia solo `Router.KeyOf`. Se arrivasse **solo il nome**, `HEL` e `ATT` avrebbero la chiave in coda e si controllerebbe solo il nome: due omonimi potrebbero scambiarsi, e andrebbe dichiarato |
| Whisper | Un whisper addon al testo del mittente arriva, anche dopo una schermata di caricamento | Accord ha visto nomi che smettono di funzionare | La risposta manca e si riprova dopo 10 min; il rimedio vero è chiesto alla libreria ([L, richiesta 13](../roadmap/L-azeroth-lib.md#what-prestige-asks-of-the-library)) |

### 12.9 Switch

| Switch | Copre | Spento |
| --- | --- | --- |
| `network` | `Network/*`, `Domain/Profiles/`, `Domain/Attestation.lua` | Il prefisso non si registra, il canale non si unisce, nessun evento si ascolta, nessun timer gira, nulla parte e nulla si salva; `vr` resta "—". Le librerie *Comm* e ChatThrottleLib si caricano comunque, ciascuna con il suo frame: senza un prefisso non mandano e non tengono nulla di nostro |
| `badges` | `Badges/*` (tranne il fornitore di icone di M3) e le impostazioni Badge | Nessun aggancio a tooltip, nameplate, frame, chat e menu |

`badges` accende anche `network` (`Features.IMPLIES`, confermato per M4): un badge altrui esiste solo se qualcuno lo ha mandato. I due switch restano spenti fino a M4.13. Né la rete né i passi da M4.8 a M4.11 aspettano il kit dell'interfaccia ([D-63](SPEC-00-vision-scope.md)); M4.12 e M4.13 sì.

### 12.10 Misure nel simulatore (M4.7, M4.7b)

`Tests/sim/sim.lua`, adattato da quello di Azeroth Accord, fa girare **N client completi** dell'addon, ognuno con il suo ambiente: orologio proprio, semi fissi (ogni esecuzione dà gli stessi numeri), latenza tra 0,05 e 0,4 s, messaggi persi, lockdown della chat, login e logout, account trial, e il limite del gioco assunto in V4-b (§12.8). Gli scenari sono in `Tests/test_sync_sim.lua`; quello con 1 000 client gira solo con `--long`. Lui, l'ora di gioco e il raid da 40 usano client **leggeri** (senza pagine, celebrazioni e badge), che in una prova a parte mandano e ricevono gli stessi pezzi di quelli completi. Un **pezzo** è un messaggio sul filo: un `PRF` lungo ne è più di uno. I byte sono quelli del testo dei messaggi. Nulla di questo è il gioco: throttle del server, canale e nomi restano le assunzioni di §12.8.

**Traffico in uscita per client**, prima (M4.7, quando ogni `HEL` faceva partire una domanda) e con D-61 (M4.7b)

| Scenario | Client | Pezzi al secondo, medio / più attivo: prima → ora | Picco in 1 s / in 10 s: prima → ora |
| --- | --- | --- | --- |
| I primi 20 minuti, tutti entrano insieme | 50 | 0,087 / 0,087 → 0,012 / 0,013 | 23 / 39 → 5 / 11 |
| Un'ora di gioco: un boss ogni 10 min per gruppo, promozioni, ognuno apre 3 profili | 50 | 0,173 / 0,185 → 0,014 / 0,016 | 24 / 57 → 5 / 9 |
| Mega-reame: 15 minuti, ingressi in 10, 16 gilde di 50 e 200 senza, 40 gruppi; al minuto 12 un boss per gruppo, al 13 in 200 aprono due profili | 1 000 | 0,145 / 0,277 → 0,006 / 0,021 | 24 / 57 → 5 / 8 |

- **Media:** sta sotto 1 messaggio al secondo ([§17](SPEC-01-platform-architecture.md)) con largo margine, anche per il client più attivo.
- **Convergenza.** Ora vuol dire due cose: in gilda e sul canale tutti hanno il `HEL` più nuovo di tutti; in un gruppo, e per un profilo aperto, anche la testata più nuova. Con 50 client, 5% dei messaggi persi, un lockdown di 20 minuti e chi esce e rientra: il `HEL` più nuovo per tutte le 2 450 coppie entro 1 800 s dal lockdown (si guarda ogni 5 minuti), e 5 minuti dopo che i gruppi si riformano la testata per 199 coppie su 200. Da soli, senza gruppi né profili aperti, nessun `PRQ`.
- **Traffico "Basso"** (M4.11, `Tests/test_privacy_settings.lua`): in un'ora, 6 client di cui 5 in gruppo, `HEL` 78 → 44 e `PRQ` 20 → 0.
- **Frequenze di §12.2.8:** si contano quando un messaggio passa alla coda; ciò che aspetta dietro ad altri esce insieme, e in un minuto sul filo può uscire qualcosa in più (31 `PRQ` invece di 30 nel raid da 40, 7 `ATQ` invece di 6 nell'ora di gioco).
- **Conferme:** senza perdite ogni evento di un gruppo di cinque ha i 4 testimoni; con il 20% dei messaggi persi ne arriva l'80% (320 su 400), perché si dice una volta sola; con la chat chiusa per 35 minuti non ne arriva nessuna (l'`ATT` vive 30 minuti, V5-a).
- **A7:** un client che non torna più resta per gli altri con gli ultimi dati, anche un mese dopo, e nessuno gli scrive. **Trial:** non mandano nulla, imparano gli altri, nessuno li aspetta.
- **Mega-reame:** 1 040 domande, tutte con risposta (prima il 49% restava senza), e nei 40 gruppi tutte le 800 testate. Chi entra dopo sente gli altri solo al loro prossimo `HEL`, entro 18 minuti: dopo 15, con ingressi sparsi su 10, in una gilda di 50 manca ancora il `HEL` più nuovo in 988 coppie su 2 450.
- **Canale a 1 000 client:** si resta lontani dai 20 messaggi al secondo dell'intervallo adattivo (§12.3), che quindi qui non si allunga mai (lo prova `test_discovery.lua`); nulla chiede lo sharding, `Discovery.SHARDS` resta 1.

**Quaranta giocatori che entrano insieme** (M4.7b): nessuno ha i dati di nessuno, quindi servono 1 560 testate. Quota arrivata, secondi dopo l'ingresso. In un'istanza anche i whisper hanno il limite di 1 al secondo (V4-b): è il caso peggiore.

| Come si chiede | Raid nel mondo, 90 s | Istanza, 90 s | Istanza, 180 s | Domande senza risposta in istanza |
| --- | --- | --- | --- | --- |
| Prima l'ultimo sentito, una domanda sola | 100% | 63,2% | 71,7% | 442 su 1 560 |
| Prima l'ultimo sentito, con la seconda domanda | 100% | 64,7% | 99,3% | 458 su 2 018 |
| A caso, una domanda sola | 100% | 99,0% | 99,0% | 16 su 1 560 |
| **A caso, con la seconda domanda** (scelta) | 100% | 99,6% | 100% | 16 su 1 576 |
| Attesa a caso fino a 30 s, con la seconda domanda | 100% | 86,0% | 99,7% | 51 su 1 611 |

- Con la chat chiusa per 3 minuti all'ingresso, le stesse quote arrivano dopo la fine del lockdown: 99,9% in 2 minuti, tutte in 4.
- Con il 5% dei messaggi persi, in istanza, dopo 5 minuti è arrivato circa il 93% con la scelta fatta e l'82–85% con una domanda sola. Ciò che manca è soprattutto chi non ha sentito il `HEL` del gruppo: lo sente al prossimo, entro 18 minuti.
- L'attesa a caso non si tiene: non migliora nulla. La fila di 200 giocatori, il ritmo più lento per il canale e la sua precedenza non servono più e sono tolti.

**Le risposte in `BULK`** (M4.7b). Mentre escono 47 pezzi di risposte, secondi prima che parta un messaggio corto, prima → ora:

| Messaggio | Da solo | Con un altro addon che riempie la banda | In un'istanza |
| --- | --- | --- | --- |
| `HEL` | 5,0 → 0,3 | 25,6 → 0,8 | 33,0 → 1,6 |
| `PRQ` | 5,1 → 1,4 | 26,4 → 2,8 | 35,0 → 1,7 |
| `ATA` | 5,0 → 1,3 | 26,0 → 2,4 | 34,2 → 1,6 |
| L'ultimo di 4 profili completi | 9,9 → 10,0 | 30,2 → 30,0 | 37,2 → 40,0 |

**Le due cose che M4.7 aveva lasciato aperte sono chiuse.**

1. **Tutti chiedevano allo stesso.** Con 1 000 client che chiedevano da soli, dopo 15 minuti il 49% delle domande restava senza risposta. Con D-61 nessuno chiede più da solo, e la questione non c'è più; nel gruppo la risolve l'ordine a caso. Se M6 dovrà chiedere a molti ([Q45](SPEC-11-risks-open-questions.md)), M4.7b ha misurato che un'attesa a caso di 2 s per ogni giocatore sentito (al più 60 s in gilda, 15 min sul canale), l'ordine a caso e una seconda domanda portano quel 49% al 4%; l'ordine a caso da solo non basta in un reame tranquillo, dove una promozione fa chiedere a tutti la stessa testata insieme.
2. **"Al più 5 in un momento" non si teneva**, e nessuna costante lo può dare: un profilo completo arriva a 23 pezzi. [§17](SPEC-01-platform-architecture.md) dice ora i limiti che ci sono, e con `BULK` le risposte lunghe non fanno più aspettare i messaggi corti.
