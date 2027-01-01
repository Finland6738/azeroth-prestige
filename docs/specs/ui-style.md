# Stile dell'interfaccia: Azeroth Prestige nella famiglia di Accord

> Specifica del passo **M3.1**. Vale per M3.2 (tema, media, widget), M3.3 (badge e strati degli emblemi), M3.4
> (finestra, minimappa, avviso di boost, Info), M3.5 (Profilo), M3.6 (Cronologia), M3.7 (Impostazioni), M3.8 e M3.9
> (celebrazioni), M3.10 (anteprime). Decisione in [ADR 0016](../adr/0016-interface-follows-the-ecosystem-style.md);
> badge e art bible in [SPEC-08 §14](SPEC-08-ui-badges.md), celebrazioni in [SPEC-09 §15](SPEC-09-celebrations.md).
> Legenda come nelle altre specifiche: ✅ confermato dal proprietario · 🟡 proposta ([SPEC-11](SPEC-11-risks-open-questions.md)) ·
> 🔍 da provare nel client.

## 0. Base e come si legge

La **base** è `docs/specs/ui-style.md` di **Azeroth Accord**, nel repository fratello `../azeroth-accord` (stesso
proprietario, GPL-3.0, [ADR 0013](../adr/0013-reuse-azeroth-accord-and-unspoken-foundations.md)), che a sua volta
scrive le differenze da Finland Dragon Credit Points (FDCP). Questo documento **non la ripete**: scrive solo le
**differenze**. Dove qui non si dice nulla vale Accord così com'è, in particolare:

- le **regole di Material 3** di Accord §9: ruoli di colore (§9.1), strati di stato (§9.2), scala delle forme (§9.3),
  ruoli tipografici (§9.4), spaziatura e densità (§9.5), misure dei componenti (§9.6), tabelle ordinabili (§9.9),
  icone Material Symbols Rounded in un solo atlante (§9.10), avvisi sullo schermo in basso a sinistra (§9.12);
- i font (Orbitron, Outfit, JetBrains Mono, SIL OFL 1.1), le texture bianche tinte a run time, il `Px()`, il
  movimento di `Motion` (100–250 ms), il controllo "nessun colore fuori da `UI/Theme.lua`" e "nessun testo fuori dai
  file di lingua".

Accord si **legge soltanto**: da qui non si modifica mai. I suoi file sono stati **copiati e adattati** ai nomi di Prestige
(M3.2) e ogni file copiato dice nell'intestazione da dove viene; la parte comune passa al kit condiviso quando il kit la
contiene ([ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md)). Nessuna arte di Blizzard
né di terzi nel repository: badge, emblemi, strati e particelle sono disegnati dagli strumenti del progetto
([SPEC-08 §14.7](SPEC-08-ui-badges.md)).

**Cosa non si prende da Accord.** La navigazione a due livelli con la barra verticale (Accord §9.11): Prestige ha al
massimo sei viste, che stanno in una riga di schede in alto (§4). La veste della finestra Gilda (Accord §3, M6.18): Prestige
non ha una linguetta nella finestra Gilda. I token dei livelli delle missioni e delle professioni (`quest-*`, `prof-*`):
Prestige non li usa. I loghi NEBULA e la gilda nei crediti (Q14, §10).

## 1. Nomi e prefissi

| Cosa | Azeroth Accord | Azeroth Prestige |
|---|---|---|
| Cartella dell'addon e percorso dei media | `AzerothAccord/Media/` | `AzerothPrestige/Media/` (`Interface\AddOns\AzerothPrestige\Media\`) |
| Dati salvati | `AzerothAccordDB`, `AzerothAccordCharDB` | `AzerothPrestigeDB` (account), `AzerothPrestigeCharDB` (personaggio), [SPEC-04 §10](SPEC-04-data-model.md) |
| Oggetti font (`CreateFont`) | `AzerothAccordFont<Id>` | `AzerothPrestigeFont<Id>`, con gli stessi `<Id>` (`Display`, `DisplaySmall`, `H1`, `H2`, `TitleLarge`, `Body`, `BodyLarge`, `BodyMedium`, `Small`, `Eyebrow`, `Th`, `Tab`, `Button`, `Mono`, `MonoMedium`, `MonoSmall`) |
| Spazio dei nomi | `ns.Theme`, `ns.Assets`, `ns.Motion`, `ns.Widgets` | gli stessi (`ns.modules.Theme`… per i test, [SPEC-01 §9.7](SPEC-01-platform-architecture.md)) |
| Frame globali | `AzerothAccord…` | `AzerothPrestige…` (finestra `AzerothPrestigeFrame`, tooltip `AzerothPrestigeTooltip`, celebrazioni `AzerothPrestigeCelebration`); nessun'altra globale ([SPEC-01 §9.7](SPEC-01-platform-architecture.md)) |
| Chiavi di locale | `Locale/*.lua` | `Locales/*.lua`, con le aree nuove di §11 |
| Comandi | `/accord`, `/acc` | `/prestige` apre e chiude la finestra; `/azp` resta il comando dei sottocomandi ([SPEC-01 §9.7.15](SPEC-01-platform-architecture.md)); nuovo `/azp celebrate test <livello>` (M3.9) |
| Tema del logo | `accord` | `prestige` |
| Media | `rr_fill_8`, `shadow`, `glow_s`, `logo_256`, `symbols`… | gli stessi nomi più quelli di Prestige: `Media/Badges/` (icone dei rank, sigilli, emblemi di categoria), `Media/Emblem/` (strati delle celebrazioni), `Media/Particles/`, `Media/Sounds/` (§6, §7) |

`UI/Assets.lua` resta la tabella unica di texture e font; `tools/check_addon.py` controlla che ogni file di `Media/`
sia in tabella e in [`docs/third-party.md`](../third-party.md) (M3.2), e da M3.3 che ogni rank abbia la sua texture.

## 2. Impostazioni dell'interfaccia e dove si salvano

Come in Accord, i gusti della persona stanno nell'**account**; la finestra e la scheda aperta per ultima nel
**personaggio**. Tutte le chiavi entrano in `Config.rules` con tipo, intervallo o enumerazione: un valore sbagliato torna
al predefinito. `account.settings` e `char.settings` esistono già (schema 2): le chiavi nuove non chiedono una migrazione,
perché un valore assente vale il predefinito ([SPEC-04 §10.6](SPEC-04-data-model.md)). Ogni modifica passa da `Config:Set`
(che emette `CONFIG_CHANGED`) e si vede **subito**, senza `/reload`, tranne il font (Accord §2).

| Chiave | Valori | Predefinito | Scheda di Impostazioni (§5.6) | Switch |
|---|---|---|---|---|
| `account.settings.theme` | `prestige`, `nebula`, `aurora` | `prestige` (🟡 Q14) | Aspetto | `ui` |
| `account.settings.font` | `addon`, `game` | `addon` | Aspetto | `ui` |
| `account.settings.animations` | booleano: il movimento della finestra (`Motion`) | `true` | Aspetto | `ui` |
| `account.settings.effects` | booleano: bagliori e testo neon della finestra | `true` | Aspetto | `ui` |
| `account.settings.highContrast` | booleano (§8.1) | `false` | Accessibilità | `ui` |
| `account.settings.reduceEffects` | booleano (§8.2) | `false` | Accessibilità | `ui` o `celebrations` |
| `account.settings.cel.duration` | numero 3–15, passo 0,5 (§7.6, 🟡 Q35) | `7.5` | Celebrazioni | `celebrations` |
| `account.settings.cel.skip` | booleano: "Skip [ESC]" dopo 2 s | `true` | Celebrazioni | `celebrations` |
| `account.settings.cel.wait.<condizione>` | booleano per `encounter`, `npc`, `panels`, `map`, `transport`, `cinematic`, `dead` ([SPEC-09 §15.3](SPEC-09-celebrations.md)) | `true` | Celebrazioni | `celebrations` |
| `account.settings.sound.on` | booleano | `true` | Suoni | `celebrations` |
| `account.settings.sound.channel` | `Master`, `SFX`, `Dialog` | `SFX` (🟡 Q5) | Suoni | `celebrations` |
| `account.settings.sound.set` | `discreet`, `epic` | `discreet` (🟡 Q5) | Suoni | `celebrations` |
| `account.settings.sound.apex` | booleano: il suono lungo degli apex | `true` | Suoni | `celebrations` |
| `account.settings.net.channel` | booleano: il canale del reame (✅ Q42, [SPEC-06 §12.3](SPEC-06-network-protocol.md)); chiave di M4.3, controllo di M4.11 | `true` | Rete (M4.11) | `network` |
| `account.settings.net.detail` | booleano: il profilo dettagliato va a chi apre il mio profilo (✅ Q39, [SPEC-06 §12.7](SPEC-06-network-protocol.md)); chiave di M4.5, controllo di M4.11 | `true` | Privacy (M4.11) | `network` |
| `account.settings.net.traffic` | `low`, `normal`: con `low` i `HEL` partono la metà delle volte e si chiede solo un profilo aperto ([SPEC-06 §12.2.8](SPEC-06-network-protocol.md)); M4.11 | `normal` | Rete (M4.11) | `network` |
| `account.settings.badge.mode` | `both`, `global`, `none` o una categoria (`VAN` … `STE`): quali badge altrui si vedono ([SPEC-08 §14.3](SPEC-08-ui-badges.md)); chiave di M4.8, controllo di M4.11 | `both` | Badge (M4.11) | `badges` |
| `account.settings.badge.show.plates`, `account.settings.badge.show.target`, `account.settings.badge.show.group`, `account.settings.badge.show.chat` | booleani: i badge sulle nameplate, sui ritratti di bersaglio e focus, sui frame del gruppo (compatti e, da M4.10, con i ritratti), nei messaggi di chat (M4.10); chiavi di M4.9 e M4.10, controlli di M4.11 | `true` | Badge (M4.11) | `badges` |
| `account.settings.badge.size` | 0.75–1.75: moltiplica la misura di ogni superficie di M4.9 (§6); chiave di M4.9, controllo di M4.11 | 1 | Badge (M4.11) | `badges` |
| `account.settings.badge.position` | `above`, `left`, `right`: dove sta il badge rispetto alla nameplate; chiave di M4.9, controllo di M4.11 | `above` | Badge (M4.11) | `badges` |
| `account.settings.badge.opacity` | 0.3–1: l'opacità dei badge di M4.9 (per non vederne c'è la modalità `none`); chiave di M4.9, controllo di M4.11 | 1 | Badge (M4.11) | `badges` |
| `account.settings.minimap` | tabella di LibDBIcon (`hide`, `minimapPos`) | visibile | Generali | `ui` |
| `account.settings.logLevel` | `debug`, `info`, `warn`, `error` | `warn` | Debug | `ui` |
| `char.settings.featuredCategory` | una categoria (`VAN` … `STE`): quella che il proprio badge mostra accanto al Global; assente = il rank più alto. Nel controllo "Il rank più alto" è il valore `top`, che non si salva; M4.11 | assente | Badge (M4.11) | `badges` |
| `char.settings.window` | `{ x, y, w, h }` dal centro, come Accord | 820 × 560 al centro | — | `ui` |
| `char.settings.lastView` | `profile`, `history`, `settings`, o `vista:pagina` (`profile:titles`, `settings:about`) | `profile` | — | `ui` |
| `char.settings.tableSort` | tabella `[chiave] = { id, desc }`: l'ordine scelto nelle tabelle (Accord §9.9) | vuota | — | `ui` |
| `char.settings.historyFilter` | categoria o `all`, e `voided` (booleano) | `all`, `true` | — | `ui` |

**Combattimento e schermata di caricamento non si possono spegnere**: il frame dello skip chiama
`SetPropagateKeyboardInput`, che fuori dal codice protetto si può usare solo fuori dal combattimento, e una schermata di
caricamento nasconde l'interfaccia ([SPEC-09 §15.3](SPEC-09-celebrations.md)). Nelle Impostazioni compaiono accese e
disattivate, con il motivo nel tooltip.

Le impostazioni di §14.6 che **non** arrivano in M3: Badge (M4, switch `badges`), Rete e Privacy (M4, `network`), la
scelta di mostrare gli alt (M4). La loro card non compare finché lo switch è spento. Le porta M4.11 (§5.6); la scelta
degli alt non è una chiave di impostazione ma il campo `publicAlt` di ogni personaggio in `account.myChars`
([SPEC-04 §10.3](SPEC-04-data-model.md)).

**Fatto in M3.2** (switch ancora spento). Sono in `Config.rules`, tutte opzionali (assente = predefinito), le chiavi
`theme`, `font`, `animations`, `effects` e `char.settings.tableSort`; le altre arrivano con i loro passi. `UI/Theme.lua`,
`UI/Assets.lua`, `UI/Motion.lua` e `UI/Widgets/` (Core, Controls, DataTable, ThinBar, Tooltip, Sheet) sono le copie di
Accord; `Widgets/Provenance.lua` non serve a Prestige ed è lasciato fuori. Con `ui` e `celebrations` spenti il tema non
legge le impostazioni, non crea oggetti font né frame e non si iscrive a nessun evento (`Theme.Start`, al
`PLAYER_LOGIN`). L'atlante `Media/symbols.tga` contiene solo le icone di Prestige (elenco in `tools/make_icons.py`).
`tools/check_addon.py` controlla i media, i colori (solo in `UI/Theme.lua`; una riga che il motore richiede è marcata
`theme-ok`) e i testi di `UI/`.

## 3. I tre temi

- **Nebula** (scuro) e **Aurora** (chiaro): **i token di Accord, invariati** (Accord §4 e §9.1, compresi
  `secondary-container`, `inverse-surface`, `on-error` e i quattro `toast-*`). La famiglia deve sembrare una sola.
- **Prestige** (scuro, **predefinito**, 🟡 Q14): il terzo tema, dalla palette del logo (`assets/logo-source.png`), come
  il tema "Accord" nasce dal logo di Accord. Prende il posto del tema "Accord": Prestige non lo ha. I **nomi dei token**
  sono quelli di Accord; cambia solo la colonna dei valori.
- `Theme.ORDER = { "prestige", "nebula", "aurora" }`, `Theme.DEFAULT_THEME = "prestige"`.

### 3.1 Token del tema Prestige

Il logo è un calice d'oro antico su un fondo verde-petrolio profondo, con un nastro di luce menta, rune menta, scintille
ambra e medaglie di bronzo. I colori dominanti, misurati sull'immagine ridotta, sono il fondo `#0E1D20`, il petrolio medio
`#213E3C`, l'oro chiaro `#BEA161`, il bronzo `#765F38`, il menta `#75B48F` e l'ambra delle scintille `#D8AE5F`. Rispetto
al tema Accord (anch'esso verde-oro), Prestige ha il testo **avorio caldo** invece che verde chiaro, l'oro più **antico**
(più rosso), il **bronzo** come secondo colore e un contenitore tonale bruno invece che oliva.

| Token | Prestige | Uso (come in Accord) |
|---|---|---|
| `bg` | `#081619` | fondo della finestra |
| `surface-1` | `#0F2226` | card, barra del titolo, schede |
| `surface-2` | `#152D31` | intestazioni di tabella, campi, menu |
| `surface-3` | `#1C383B` | contenitori annidati, tooltip ricchi |
| `raised` | `#244446` | card in evidenza, binario dell'interruttore spento |
| `border-subtle` / `border` / `border-strong` | `rgba(239,233,218,.08)` / `.14` / `.26` | divisori, bordi, card al passaggio |
| `text-1` / `text-2` / `text-3` | `#EFE9DA` / `#CFC6AE` / `#A39A82` | testo principale (avorio), secondario, attenuato |
| `accent` | `#D4A94F` | l'oro antico del calice: pulsante pieno, indicatore della scheda, interruttore acceso |
| `accent-hover` | `#E6C374` | passaggio del mouse sull'accento |
| `accent-text` | `#DDB461` | numeri dei PP, sopratitoli, scheda attiva, colonna ordinata |
| `on-accent` | `#241900` | testo e icone sull'accento |
| `accent-2` | `#B07A3E` | il bronzo delle medaglie: accento di complemento |
| `neon` / `neon-core` | `#7FE3B4` / `#3FA97C` | un solo elemento neon per vista: il nastro di luce menta del logo |
| `ok` / `warn` / `err` | `#62C98F` / `#F2B33D` / `#FF7366` | stati, eventi annullati |
| `highlight` | `rgba(255,248,230,.06)` | riga di luce di 1 px in cima alla card |
| `scrim` | `rgba(2,10,12,.72)` | velo dei dialog |
| `grad-1` … `grad-4` | `#7FE3B4 → #B9D98C → #D4A94F → #B07A3E` | barre di avanzamento verso la divisione (menta → oro → bronzo) |
| `secondary-container` / `on-secondary-container` | `#46371F` / `#F4E6C4` | bronzo scuro: chip scelti, segmento scelto, riga scelta |
| `inverse-surface` / `inverse-on-surface` | `#EDE6D3` / `#14262A` | tooltip semplici, snackbar |
| `on-error` | `#3D0702` | testo sul badge `err` |
| `toast-surface` / `toast-text` | `#163A3E` / `#F4F1E6` | avvisi in basso a sinistra (Accord §9.12), anche quello del boost (§5.9) |
| `toast-accent` / `toast-on-accent` | `#FF9A3D` / `#231000` | anello, cerchio dell'icona, ⚠ del boost |

### 3.2 Contrasto del tema Prestige

Formula WCAG 2.x e regole di Accord §4.2, §9.1 e §9.12; `Tests/test_theme.lua` (M3.2) le ripete per i tre temi. Il valore
è il **peggiore** tra le superfici indicate.

| Regola | Minimo | Peggiore caso (Prestige) |
|---|---|---|
| `text-1` e `text-2` su `bg`, `surface-1/2/3`, `raised` | 4,5:1 | `text-2` su `raised`: **6,20** (`text-1`: 8,71) |
| `text-3` su `bg`, `surface-1`, `surface-2` | 3:1 | **5,17** |
| `accent-text` su `bg`, `surface-1`, `surface-2` | 4,5:1 | **7,42** |
| `on-accent` su `accent` | 4,5:1 | **7,90** |
| `ok`, `warn`, `err` su `surface-1` | 4,5:1 | `err`: **6,18** (`ok` 8,04, `warn` 8,84) |
| `ok`, `warn`, `err` su `surface-3` e `raised` | 3:1 | `err` su `raised`: **3,97** |
| `accent` su `bg` (elementi non testuali) | 3:1 | **8,42** |
| `on-secondary-container` su `secondary-container` | 4,5:1 | **9,29** |
| `secondary-container` su `surface-1` (è un riempimento) | 1,3:1 | **1,43** |
| `inverse-on-surface` su `inverse-surface` | 4,5:1 | **12,58** |
| `inverse-surface` su `bg` | 3:1 | **14,80** |
| `on-error` su `err` | 4,5:1 | **6,42** |
| `toast-text` / `toast-accent` su `toast-surface` | 4,5:1 | **10,87** / **5,82** |
| `toast-on-accent` su `toast-accent` | 4,5:1 | **8,68** |

### 3.3 Token comuni: famiglie e celebrazioni

Due gruppi di token hanno **lo stesso valore nei tre temi**, perché sono colori dell'identità dei rank o stanno sopra il
gioco, non dentro la finestra. `UI/Theme.lua` li scrive una volta e li copia in ogni tema; `Tests/test_theme.lua`
controlla che siano uguali ovunque.

| Token | Valore | Uso |
|---|---|---|
| `family-forge` | `#F4F4F4` | pallino e anello di *Forge Origins* (bianco) |
| `family-noble` | `#3DBE4E` | *Noble and Arcane Metals* (verde) |
| `family-crystal` | `#2F7BE0` | *Crystal Hearts* (blu) |
| `family-myth` | `#9B4FE0` | *Mythic Alloys* (viola) |
| `family-ascension` | `#F58A1F` | *Eternal Ascension* (arancione, gli apex) |
| `family-outline` | `#101418` | contorno scuro del pallino ([SPEC-08 §14.7](SPEC-08-ui-badges.md)) |
| `cel-scrim` | `rgba(2,6,10,1)` | velo delle scene, con l'alfa del livello (0,6 o 0,75) |
| `cel-surface` | `#0B1518` | fondo del toast di divisione e del pannello, nastro |
| `cel-text` / `cel-text-2` | `#F6F1E4` / `#CFC6AE` | testi delle celebrazioni (16,41 e 10,88 su `cel-surface`) |
| `cel-gold` | `#E8C46A` | raggi, corona e ali degli apex, cornice del nastro apex |
| `cel-flash` | `#FFFFFF` | lampo (fusione `ADD`) |
| `cel-legend-1` … `cel-legend-4` | `#FF7AD9`, `#7AD7FF`, `#9BFFB0`, `#FFE27A` | aura iridescente di Legend (ciclo di tinta) |
| `cel-demote` | `#7D8A90` | tinta spenta della discesa |
| `cel-spark`, `cel-ember`, `cel-heat` | `#FFD27A`, `#FF6A1A`, `#FF8A2A` | scintille, braci e calore dei riti della forgia e del mito (M3.9, dal prototipo) |
| `cel-steam`, `cel-rune` | `#E8EEF0`, `#7FE3B4` | vapore e rune del rito nobile |
| `cel-shard`, `cel-refract-1` … `cel-refract-3` | `#BFE3FF`, `#FF6B9A`, `#7CFFB2`, `#7AB8FF` | schegge e riflessi del rito del cristallo |
| `cel-star`, `cel-dust` | `#FFF6D8`, `#C9C2B0` | stelle dell'ascensione, polvere della forgia |

I colori delle famiglie **non sono mai l'unico segno**: l'anello e il pallino stanno con il nome della famiglia
(nell'eyebrow e nel tooltip), i pip con il numero romano. Contrasto dei pallini sul loro contorno (elementi non
testuali, minimo 3:1): bianco 16,8, verde 7,6, arancione 7,5, blu 4,4, viola 4,0.

## 4. La finestra e le schede

Finestra autonoma come Accord §3 (cornice `Theme.Panel` raggio 12, ombra, linea di luce, mobile, Esc chiude), con
**schede primarie in alto** (Accord §9.6) e nessuna barra a sinistra.

```
┌──────────────────────────────────────────────────────────────────────────────── 820 ─┐
│ [logo 32] AZEROTH PRESTIGE     Global · Silver II · 66 120 GP   [⚠ Boost] [×]        │ 52  barra del titolo
├──────────────────────────────────────────────────────────────────────────────────────┤
│  Profilo   Cronologia   Impostazioni                                                 │ 48  schede primarie
│  ▔▔▔▔▔▔▔                                                                             │
├──────────────────────────────────────────────────────────────────────────────────────┤
│  Overview   Titoli   Statistiche                                                     │ 36  sotto-schede (se la vista ne ha)
│                                                                                      │
│                     corpo della vista: 788 × 392 (margine 16)                        │ 460
│                                                                                      │
└──────────────────────────────────────────────────────────────────────────────────────┘ 560
```

- **Dimensione**: 820 × 560 predefinita ([SPEC-08 §14.1](SPEC-08-ui-badges.md)), minimo 720 × 480, mai più grande dello
  schermo e sempre tutta dentro (la regola di Accord del 2026-11-29); ridimensionabile dall'angolo (icona `south_east`).
  Posizione e dimensione per personaggio, dal centro (`char.settings.window`).
- **Barra del titolo** (52): logo `logo_64` a 32 punti, "AZEROTH PRESTIGE" in `Display` (Orbitron 22) con il bagliore
  del kit se gli effetti sono accesi, sotto il titolo il **riassunto** in `MonoSmall` (Global, rank, GP), a destra
  l'**indicatore di boost** (§5.9) quando BOOSTED e la croce. Il riassunto sta sotto il titolo, e non a destra come nel
  disegno, perché a 720 punti titolo, riassunto e indicatore non stanno sulla stessa riga (M3.4).
- **Schede primarie** (48): icona Material Symbols da 20 e nome; indicatore `accent` di 3 sotto la scheda attiva. In M3:
  **Profilo** (`person`), **Cronologia** (`history`), **Impostazioni** (`settings`). Le altre di §14.1 compaiono con il
  loro switch, nell'ordine di SPEC-08: **Classifiche** (`leaderboard`) e **Hall of Prestige** (`military_tech`) con
  `leaderboards` e `apex` (M6), **Eventi** (`event`) con il suo switch (M5 o M7, deciso dallo step `.1`). Sei schede
  stanno in 788 punti anche in italiano.
- **Sotto-schede** (36, schede secondarie di M3: indicatore di 2 a tutta larghezza, testo `Tab`): solo nelle viste che
  hanno pagine (Profilo, Impostazioni). **Nessun terzo livello**: i dettagli di una categoria si aprono **al posto**
  dell'Overview con un pulsante ← (§5.2), i filtri della Cronologia sono chip.
- Una vista che solleva un errore mostra il suo testo d'errore e non toglie le altre (Accord §3). La vista e la pagina
  scelte per ultime si ricordano (`char.settings.lastView`).
- **Accesso**: `/prestige`, il pulsante della minimappa e il broker LDB (§5.8), la voce nell'AddOn Compartment. Il
  menu contestuale del giocatore ("Apri profilo Prestige") arriva con i profili degli altri (M4).

## 5. Le viste di M3

Dati inventati negli esempi (ADR 0014). Ogni testo è una chiave di locale (§11); nessuna vista mostra dati di altri
giocatori in M3: il Profilo è quello del personaggio locale. Da M4.11 la stessa scheda mostra anche il profilo di un
altro giocatore (§5.10).

### 5.1 Profilo · Overview (M3.5, Q3)

```
┌─ 260 ───────────────────┐ ┌─ 252 ─────────────────┐ ┌─ 252 ─────────────────┐
│ [emblema Global + badge │ │ [48] DELVER       ●   │ │ [48] ADVENTURER   ●   │  96
│  rank, 96]              │ │ Gold II · 10 400 PP   │ │ Silver IV · 7 270 PP  │
│ Kaelith · 60            │ │ ▰▰▱▱▱▱▱ +620 a Gold I │ │ ▰▱▱▱▱▱▱ +460 a III   │
│ Night Elf Druid         │ └───────────────────────┘ └───────────────────────┘
│ <Gilda inventata>       │   … 4 righe × 2 colonne = le 8 categorie, spazio 12
│ GLOBAL · Silver II      │
│ 66 120 GP  ▰▱▱▱▱▱      │
│ vr —  (M4)              │
│ Apex e sigilli: —  (M6) │
└─────────────────────────┘
```

- **Colonna sinistra** (260, card `surface-1`): emblema Global con il badge del rank a 96 (§6), nome, livello, razza e
  classe (colore di classe del gioco), gilda, poi `GLOBAL` (Eyebrow), rank e divisione, GP (`Mono`, `accent-text`),
  barra verso la divisione successiva (`ThinBar`, `grad-*`), `vr` con il segnaposto "—" finché non arriva M4, apex
  attuali e sigilli storici "—" finché non arriva M6.
- **Griglia** di 8 card (252 × 96, 2 colonne × 4 righe, spazio 12): badge composto a 48 (emblema di categoria e icona
  del rank, §6), nome della categoria (`Title small`), rank e divisione con il pallino della famiglia, PP (`Mono`),
  barra e "+N PP a <divisione successiva>" (`Small`, `text-3`). Una categoria il cui tracker è spento (in M3 Vanguard,
  Merchant, Diplomat, Steward) è **attenuata** (contenuto al 38 %) con "Arriva con M5" e non si apre. Un clic su una card
  attiva apre i dettagli (§5.2).
- Al passaggio del mouse, tooltip ricco con cosa misura la categoria (`CAT_<ID>_DESC`, principio della wiki).

**Fatto in M3.5** (§5.1–§5.4, `UI/ProfileView.lua`, switch ancora spento). Rispetto ai disegni:

- Nel corpo di 392 punti quattro righe da 96 con spazio 12 non entrano: le card sono alte **92** con spazio **8**, e
  scendono fino a 72 con la finestra minima, dove le due icone del badge composto passano da 48 a 32.
- Le categorie non contate dicono "Non ancora contata (M5)"; quella riga non è attenuata, per restare leggibile.
- Nei dettagli la timeline ha una riga per **ogni divisione** raggiunta, dall'alto: le due successive con la soglia,
  l'attuale, le precedenti. La data è la prima volta che gli eventi salvati superano la soglia; se il passo cade nel
  riepilogo di eventi vecchi si legge "entro il <data>", se gli eventi non lo spiegano "—". La card a destra ha
  classifica, soglia apex successiva, posizione nella fascia e il richiamo all'albo (vuoto fino a M6).
- Statistiche: la distribuzione sta in alto, sotto la tabella dei contatori e a destra le settimane migliori, che
  contano i soli eventi recenti, senza quelli importati. Un riepilogo di eventi vecchi conta tutti i suoi eventi se ha
  dei punti.

### 5.2 Profilo · dettagli di una categoria (M3.5)

Si apre al posto dell'Overview, con **← Overview** (pulsante di testo) e il nome della categoria come titolo.

- **Intestazione** (card, alta 128): badge a 96, rank e divisione in `H1`, famiglia (pallino e nome), PP totali,
  PP mancanti alla divisione successiva e al rank successivo, barra.
- **Timeline dei tier** (lista verticale a sinistra, 360 larga, righe da 32): ogni rank raggiunto con la sua icona a 24,
  il pallino della famiglia, la divisione e la **data** (dal ledger ricalcolato: la prima volta che i PP hanno passato la
  soglia); il rank attuale evidenziato in `secondary-container`; i prossimi due in `text-3` con la soglia. Larghezze:
  icona 52, rank il resto (140), data 168. La data tiene intero `entro il 2026-10-30` (`Mono` 13, 7,8 punti a carattere:
  19 caratteri = 148,2, e la cella ne lascia 160).
- **Classifica e apex** (card a destra): posizione in classifica, PP mancanti alla soglia apex e posizione nella fascia,
  con "—" e "Arriva con M6" finché `leaderboards` e `apex` sono spenti.

### 5.3 Profilo · Titoli (albo, M3.5)

La pagina esiste da M3 ma è **vuota** finché `apex` è spento: stato vuoto con l'icona `military_tech` (48, `text-3`) e il
testo "Nessun titolo apex. L'albo si riempie quando conquisti un apex (M6)". Da M6: `DataTable` (titolo, categoria,
inizio, fine o "in corso", durata), ordinata dal titolo più alto ([SPEC-08 §14.2](SPEC-08-ui-badges.md)).

### 5.4 Profilo · Statistiche (M3.5)

- **Contatori per regola**: `DataTable` (Regola, Categoria, Volte, PP, Ultima), ordinabile (Accord §9.9). Il nome della
  regola è la sua chiave `RULE_<ID>` (§11), mai il `ruleId` nudo.
- **Migliori settimane**: le 5 settimane con più PP (settimana, PP, categoria principale).
- **Distribuzione**: barra orizzontale a segmenti, una tinta per categoria da `Theme.SERIES` (8 token, come la mappa dei
  gruppi di Accord), con la legenda a parole e le percentuali; il colore non è mai l'unico segno.

### 5.5 Cronologia (M3.6)

- **Barra degli strumenti** (36): chip filtro per categoria (Tutte + le categorie con il tracker acceso), interruttore
  "Mostra annullati", a destra il conteggio ("1 284 eventi").
- **Tabella** (`DataTable`, pool di righe, righe da 32): **Quando** (data e ora, `Mono`), **Categoria** (emblema a 16 e
  id), **Attività** (`RULE_<ID>` spiegata, con il soggetto se noto: boss, quest, zona), **PP** (`Mono`, a destra,
  `accent-text`), **Stato**. Ordinata per data decrescente.
- **Eventi annullati**: testo barrato (una linea di 1 punto `text-3` sopra il testo, perché i font del gioco non hanno il
  barrato), PP "0", e nello Stato un'etichetta di stato `err` al 16 % con il motivo **a parole**
  (`UI_HIST_WHY_<MOTIVO>`, per esempio "Boost: nel gruppo", [SPEC-08 §14.8](SPEC-08-ui-badges.md)); il tooltip della riga
  dà la frase intera `WHY_<MOTIVO>` e il codice (`BOOST:G`, `ALT`, `CAP`…). Gli eventi importati hanno l'etichetta
  "Importato", quelli di prova "Simulato".
- **Totali compattati**: l'ultima riga, in `surface-2`, "Eventi compattati: N, PP" per regola ([SPEC-04 §10.3](SPEC-04-data-model.md)).
- **Larghezze** (punti): Quando 156, Categoria 76, Evento il resto (316 nella finestra predefinita), PP 64, Stato 160.
  Quando tiene interi `2026-11-30 21:05` e `fino al 2026-11-30` nelle due lingue: `Mono` 13 avanza di 0,6 em, cioè 7,8
  punti a carattere (18 caratteri = 140,4), e la cella ne lascia 148. Un testo di Evento troppo lungo resta su una riga,
  il client lo taglia con i puntini e il tooltip della riga dice la regola e il soggetto per intero.
- 5 000 eventi scorrono senza scatti: nessuna regione creata durante lo scorrimento (Accord §3, DataTable).

**Fatto in M3.6** (switch ancora spento). `UI/HistoryView.lua`. La colonna si chiama "Evento" in italiano (i titoli sono
in maiuscolo e una lettera accentata finale non lo diventa). Il tooltip di una riga dice la regola, la categoria, il
soggetto, data e PP e come funziona la regola (letto dal ruleset dell'evento). Il nome del soggetto lo chiede al client
solo per le righe a schermo; senza nome si vede il numero. I filtri restano in `char.settings.historyFilter`, l'ordine in
`char.settings.tableSort["history.table"]`; i totali restano in fondo con qualunque ordine. Se i chip, l'interruttore e
il conteggio non stanno su una riga, la barra va a capo. L'etichetta "ANNULLATO" dell'alto contrasto (§8.1) arriva con
l'impostazione (M3.7). Nulla è stato provato nel client.

### 5.6 Impostazioni (M3.7)

Sotto-schede **Generali** e **Info** (§5.7). Generali è una colonna di card larga 520 al centro, che scorre (Accord §3,
`stackCard`), con le sezioni di [SPEC-08 §14.6](SPEC-08-ui-badges.md) che M3 consegna, nell'ordine:

| Card | Controlli (widget di Accord §9.6) |
|---|---|
| **Aspetto** | Tema: segmentato Prestige / Nebula / Aurora · Font: segmentato Font dell'addon / Font del gioco · Animazioni: interruttore · Effetti: interruttore · Pulsante della minimappa: interruttore |
| **Celebrazioni** | Durata: slider 3–15 s, passo 0,5, con il valore in `Mono` (§7.6) · Skip: interruttore · "Aspetta la fine di…": un interruttore per condizione (combattimento e caricamento accesi e disattivati, §2) · **Anteprima**: menu del livello (Divisione, Materiale, Famiglia, Apex, Legend, Discesa) e pulsante tonale *Prova*, che chiama `/azp celebrate test <livello>` |
| **Suoni** | Suoni: interruttore · Canale: segmentato Master / SFX / Dialog · Set: segmentato Discreto / Epico · Suono degli apex: interruttore |
| **Accessibilità** | Alto contrasto: interruttore (§8.1) · Riduci effetti: interruttore (§8.2) |
| **Debug** | Livello del log: menu · *Statistiche* (`/azp stats`) e *Diagnostica* (`/azp debug`): pulsanti contornati |

Nessun pulsante pieno (la pagina non ha un'azione principale, Accord §9.6). Le card Celebrazioni e Suoni compaiono solo con
`celebrations` acceso.

Da M4.11 si aggiungono tre card, ognuna con il suo switch: **Badge** (`badges`) dopo Aspetto, **Rete** e **Privacy**
(`network`) dopo Suoni.

| Card | Controlli |
|---|---|
| **Badge** | *Quello che vedi*: modalità (menu, 11 voci) · quattro interruttori per le superfici · Dimensione: slider 75–175%, passo 25 · Posto sulle nameplate: segmentato Sopra / A sinistra / A destra · Opacità: slider 30–100%, passo 10. *Il tuo badge*: categoria mostrata (menu: Il rank più alto e le 8) e una riga che dice che gli altri lo vedono sempre ([D-58](SPEC-00-vision-scope.md)) |
| **Rete** | Canale del reame: interruttore, con sotto scritto chi non vede più il badge se è spento · Traffico: segmentato Normale / Basso, con che cosa cambia · per un account di prova, l'avviso in `warn` |
| **Privacy** | Profilo dettagliato: interruttore, con che cosa vede chi apre il profilo · *Alt*: un interruttore per ogni personaggio dell'account (quello in gioco per primo), spenti · pulsante contornato *Cosa esce dal mio computer* (`/azp privacy`) | La stessa pagina sta nella finestra delle impostazioni del gioco
(`Settings.RegisterCanvasLayoutCategory`), senza la barra del titolo e con il suo selettore delle due pagine.

**Fatto in M3.7** (switch ancora spenti). `UI/Settings.lua`. Rispetto alla tabella:

- La card Celebrazioni ha sotto la Durata una riga che dice cosa scala; l'anteprima è disattivata, con il motivo, finché
  il comando `/azp celebrate` non esiste (M3.9). `Celebrations/Timeline.lua` ha per ora solo `Timeline.Scale` (§7.6).
- **Livello del log**: decide quali righe elenca il rapporto di `/azp debug` (predefinito `warn`, come prima).
- Con i dati in sola lettura i controlli sono disattivati e una riga dice perché.
- **Alto contrasto**: `Theme.HC`, le barre sottili a 6, i badge `*_hc` (`Badges/Provider.lua` legge l'impostazione se chi
  chiama non dice altro) e "ANNULLATO ·" davanti all'attività nella Cronologia. Le celebrazioni lo leggono da M3.8–M3.9,
  come **Riduci effetti**, la Durata, lo skip, le condizioni e i suoni: per ora sono solo salvati.
- Nulla è stato provato nel client.

### 5.7 Info (M3.4, Q14)

Colonna di card larga 520: logo `logo_256` a 128, nome e versione, "Created and designed by Finland", la **famiglia di
addon** (Azeroth Accord, Azeroth Unspoken, Finland Dragon Credit Points: nomi, senza loghi), repository e segnalazioni
(caselle di sola lettura da copiare), licenze (GPL-3.0 per il codice, CC BY 4.0 per i documenti, arte riservata,
[ADR 0012](../adr/0012-licensing-gpl-code-cc-docs-reserved-art.md)), il rimando a `docs/third-party.md`, l'avviso di
addon fan-made non affiliato a Blizzard. **NEBULA non è citata** (Q14). Nessun nome reale.

### 5.8 Minimappa, broker LDB e AddOn Compartment (M3.4)

- **Pulsante della minimappa** (LibDBIcon) e **broker LDB** con l'icona del logo. Clic: apre o chiude la finestra; clic
  destro: Impostazioni. Tooltip (dell'addon): "Azeroth Prestige", Global con rank e GP, la categoria in evidenza, le due
  righe dei clic.
- **AddOn Compartment**: la stessa voce, con il logo.
- Si nasconde dalla card Aspetto (`account.settings.minimap.hide`).

### 5.9 Avviso di boost (M3.4, [SPEC-08 §14.8](SPEC-08-ui-badges.md))

- **Indicatore** mentre BOOSTED: sul pulsante della minimappa un cerchio di 14 in `toast-accent` con l'icona `warning`
  (10, `toast-on-accent`) in basso a destra; nel broker il testo "⚠" in testa; nella barra del titolo un'etichetta di
  stato (alta 24, `toast-accent` al 16 %, anello `toast-accent`, icona `warning` e "Boost attivo: i punti sono sospesi").
  Il colore non è l'unico segno: c'è sempre l'icona e il testo.
- **Tooltip** dell'indicatore con il motivo ("Nel gruppo: <nome> (60), tu sei 32" o "Aiuto da fuori gruppo: <nome> (58),
  45 s rimanenti"), aggiornato ogni secondo mentre è aperto.
- **Avviso all'ingresso nel gruppo**: il toast di Accord §9.12 (in basso a sinistra, anello arancione, icona `warning`)
  con il motivo e il consiglio di §14.8; 10 s invece di 6, perché il testo è lungo.

### 5.10 La pagina di un altro giocatore (M4.11)

Si apre dal menu dell'unità ([SPEC-08 §14.4](SPEC-08-ui-badges.md)) e usa la scheda **Profilo** con le sue tre pagine.
Con i widget di oggi: nessun widget nuovo e nessuno stile nuovo, perché K.5 e K.6 la ridisegnano con il kit.

- **Riga in testa** (Overview e Statistiche): pulsante tonale *Il mio profilo*, poi nome e stato della richiesta (in corso,
  mostrato, non condiviso, non sentito da poco, nessuna risposta, account di prova, non si conserva più nulla). Per un
  profilo che non passa un controllo la riga aggiunge una frase neutra. Chiudere la finestra torna al proprio profilo.
- **Overview**: colonna sinistra e otto card come per sé. Il rank è il `peak` (quello del badge). Con il solo beacon ci
  sono i rank senza PP, senza barra, e le card non si aprono. Al posto di "Apex e sigilli": quanti testimoni interpellati
  hanno detto sì. Le card scendono fino a 60 (sotto 70 senza barra), per far posto alla riga in testa.
- **Dettagli di una categoria**: la timeline non ha date, e una riga lo dice.
- **Statistiche**: distribuzione e, con il dettaglio, contatori per regola (ultima data solo se fra gli ultimi eventi),
  settimane migliori senza categoria principale, e una scelta segmentata *Attività / Confermati*: boss, data e ora,
  chi ha confermato, e se quel testimone ha detto sì anche a noi. I suoi alt, se li pubblica, accanto al titolo.

## 6. Badge: misure, pallini e pip

Le texture sono quelle di [SPEC-08 §14.7](SPEC-08-ui-badges.md) (M3.3): icona del rank 64 × 64 e 16 × 16, Legend 128, emblemi
di categoria 64, sigilli 32. Queste sono le **misure a schermo** e la geometria dentro la texture.

| Dove | Misura a schermo | Composizione |
|---|---|---|
| Chat ([SPEC-08 §14.4](SPEC-08-ui-badges.md), M4.10) | 14 (`\|T…:14\|t`) | una sola icona da 16, all'inizio del testo del messaggio: il Global, o la categoria se il viewer ne ha scelta una |
| Tooltip dell'unità, Cronologia, timeline | 16 | icona da 16 (Cronologia: emblema di categoria) |
| Barra del titolo, toast di divisione | 24 e 40 | icona da 64 |
| Card di categoria dell'Overview | 48 | emblema di categoria e icona del rank affiancati (badge composto, §14.5) |
| Overview (Global), dettagli di una categoria | 96 | icona da 64 ingrandita (Legend: la sua da 128) con l'emblema a 48 sovrapposto in basso a sinistra |
| Nameplate (M4.9) | 24 | icone da 64; con due badge: Global, spazio 4, emblema di categoria a 12, spazio 1, rank della categoria |
| Ritratto di bersaglio e focus (M4.9) | 20 | come la nameplate, in una riga di 57 centrata sul bordo inferiore del ritratto, 7 punti più in basso |
| Frame compatti di party e raid (M4.9) | 16 | una sola icona da 16: il Global, o la categoria se il viewer ne ha scelta una; al centro del bordo destro, 2 punti dentro |
| Ritratti del party predefinito (M4.10) | 16 | una sola icona da 16, come sopra; sul bordo inferiore del ritratto, 5 punti più in basso |

**Due badge in poco spazio** (M4.9, [SPEC-08 §14.3](SPEC-08-ui-badges.md)). La riga segue l'ordine del tooltip: prima il
Global, poi la categoria preceduta dal suo emblema, che dice quale rank è quale senza usare il colore. L'emblema è metà del
rank, mai meno di 12. Nessuna icona copre un'altra, così pip e pallino restano visibili. Con un solo badge la riga si
accorcia e resta centrata. Nei frame di gruppo due icone coprirebbero il nome, quindi c'è solo il Global. L'impostazione
`badge.size` moltiplica le misure; una misura fino a 16 usa l'icona da 16. Le misure e i posti sono scelte da provare 🔍.
Nulla si muove, quindi "riduci effetti" non toglie nulla; l'alto contrasto usa le icone `_hc`.

**Geometria nella texture da 64** (M3.3, `tools/make_badges.py`):

- **Area dell'icona**: il soggetto sta nel quadrato 8–56 (48 px), con l'ombra morbida sotto.
- **Pallino della famiglia**: cerchio di diametro 14 con centro in (53, 11), contorno `family-outline` di 2 px; il colore
  è il token della famiglia (§3.3). Nella texture da 16: diametro 5, contorno 1, centro in (13, 3).
- **Pip delle divisioni** (IV = 1 … I = 4): cerchi di diametro 6, spazio 4, centrati in orizzontale con il centro a
  y = 58, riempiti `#F4F4F4` con contorno `family-outline` di 1 px. Nella texture da 16: quadrati di 2 px con 1 px di
  spazio, sull'ultima riga. Gli apex non hanno pip.
- **Variante ad alto contrasto** (`*_hc`, §8.1): lo stesso soggetto su un disco `#000000` all'85 % con un contorno bianco
  di 2 px intorno alla sagoma, pallino di diametro 18 con contorno di 3 px, pip bianchi con contorno nero di 2 px.
- **Sigilli "Ex-apex"** (32): in basso a sinistra del badge, sovrapposti al 25 % dell'icona.

**Fatto in M3.3.** I nomi dei file in `Media/Badges/` sono `rank_<rank>_<divisione>` (`rank_dark_iron_iii`),
`apex_<rank>`, `seal_<rank>` e `cat_<categoria>` (con `global`), con `_16` per i 16 px e `_hc` per l'alto contrasto
(`rank_gold_iii_16_hc.tga`); i sigilli esistono solo a 32. Il pallino a 16 px è su pixel interi: quadrato di 5 con gli
angoli sfumati e nucleo 3 × 3 (7 e 5 in alto contrasto). `Badges/Provider.lua` dà texture, coordinate ed etichetta di un
rank, di un sigillo e di un emblema, e la pila degli strati; sotto i 17 punti usa il file da 16
([SPEC-01 §9.13](SPEC-01-platform-architecture.md)).

## 7. Le celebrazioni: strati e misure

Tempi, riti e sequenze sono in [SPEC-09 §15.4](SPEC-09-celebrations.md), con la **tabella dei tempi** del prototipo (§12).
Qui: gli strati, le misure e i colori che M3.3 disegna e M3.9 anima.

### 7.1 La pila degli strati

Dal basso verso l'alto. Ogni strato è una texture bianca o disegnata, tinta da un token di §3.3; le luci usano la fusione
`ADD`. Un livello usa solo gli strati della sua colonna.

In M3.3 sono disegnati gli strati dell'emblema (4–7); le texture degli strati 1 (vignetta), 3 e 8–12 le disegna M3.9 con
`tools/make_effects.py` in `Media/Effects/` (nello stesso formato degli strati, `Badges/Provider.LAYER_EXT`). I file sono
`Emblem/frame_<rank>`, `symbol_<categoria>`, `ring_<famiglia>` (`forge`, `noble`, `crystal`, `myth`, `ascension`) e
`numeral_<valore>` (`numeral_4` è IV), tutti `.png`.

| # | Strato | Texture | L1 | L2 | L3 | L4 |
|---|---|---|:-:|:-:|:-:|:-:|
| 1 | Velo | colore `cel-scrim` | — | — | 0,6 | 0,75 + vignetta (`Effects/vignette`) |
| 2 | Bagliore di fondo | `blob_radial` (rotondo) tinto del colore della famiglia | — | ✓ | ✓ | ✓ |
| 3 | Raggi | `Effects/rays` (256, 16 raggi), rotazione lenta | — | — | — | ✓ |
| 4 | Anello della famiglia | `Emblem/ring_<famiglia>` (5) | ✓ (nel badge) | ✓ | ✓ | ✓ |
| 5 | Cornice del materiale | `Emblem/frame_<rank>` (35) | — | ✓ | ✓ | ✓ |
| 6 | Simbolo della categoria | `Emblem/symbol_<cat>` (9, con il Global) | — | ✓ | ✓ | ✓ |
| 7 | Numero romano | `Emblem/numeral_<1-4>` (4; nessuno per gli apex) | — | ✓ | ✓ | — |
| 8 | Ali o corona degli apex | `Effects/wing` (la sinistra è la stessa specchiata con `SetTexCoord`), `crown` tinti `cel-gold` | — | — | — | ✓ |
| 9 | Strumento del rito | `Effects/hammer`, `stream`, `shard`, `flame` (§7.3) | — | un battito | ✓ | ✓ |
| 10 | Riflesso | `Effects/sheen`, banda diagonale che attraversa l'emblema (in un frame che la ritaglia) | ✓ | ✓ | ✓ | ✓ |
| 11 | Particelle | `Effects/p_spark`, `p_ember`, `p_shard`, `p_star`, `p_dust`, `p_steam` (64, flipbook 4 × 4) da un pool | — | ≤ 24 | ≤ 48 | ≤ 96 |
| 12 | Onda d'urto | `Effects/shock` (anello sottile), scale 0,3 → 2 | — | — | ✓ | ✓ |
| 13 | Lampo | `blob_radial` tinto `cel-flash`, `ADD` | — | ✓ | ✓ | ✓ |
| 14 | Nastro | 9-slice `rr_fill_8` `cel-surface` con anello del colore della famiglia (apex: `cel-gold`), nome del rank in `Display` | — | ✓ | ✓ | ✓ |
| 15 | Testi | eyebrow (categoria o "NUOVA FAMIGLIA"), riga dei PP, frase dell'apex, Hall of Prestige | ✓ | ✓ | ✓ | ✓ |
| 16 | "Skip [ESC]" | `Small` `cel-text-2`, in basso al centro, dopo 2 s | — | ✓ | ✓ | ✓ |

L'emblema (strati 4–7) si costruisce dagli strati di [SPEC-08 §14.5](SPEC-08-ui-badges.md) (Q31 d); `Badges/Provider.lua` dà la
pila per un rank, una divisione e una categoria (M3.3). Gli strati sono creati **una volta** per livello e riusati.

### 7.2 Misure e posto di ogni livello

| Livello | Frame | Posto | Emblema | Nastro | Strato (`strata`) | Mouse e tastiera |
|---|---|---|---|---|---|---|
| L1 · Divisione | toast 320 × 64, `cel-surface` al 92 %, raggio 16, anello del colore della famiglia | in alto al centro, 96 sotto il bordo | badge a 40 a sinistra | — | `HIGH` | nessuno: il mouse lo attraversa |
| L2 · Materiale | pannello 420 × 260 senza fondo pieno (velo radiale `cel-surface` al 70 %) | centro, 120 sopra il centro dello schermo (fuori dai frame di combattimento) | 128 | 300 × 44, `Display` 18 | `DIALOG` | nessuno; ESC con lo skip |
| L3 · Famiglia | scena 560 × 440 su velo a tutto schermo | centro | 192 | 360 × 52, `Display` 22 | `DIALOG` | il velo non prende il mouse; ESC con lo skip |
| L4 · Apex | cinematica a tutto schermo | centro | 256 (Legend 288) | 440 × 64, `Display` 28 | `FULLSCREEN_DIALOG` | prende il mouse (clic = nulla); ESC con lo skip |
| Discesa | come L3 | centro | 192 | 420 × 52 con anello `cel-demote` (il testo è più lungo) | `DIALOG` | come L3 |

I testi usano `cel-text` e `cel-text-2`, mai il colore della famiglia (il bianco di *Forge Origins* e il blu non
reggerebbero come testo). Il frame segue la scala dell'interfaccia (`Px`), mai più largo dell'85 % dello schermo.

### 7.3 Strumenti dei riti

| Famiglia | Strumento (strato 9) | Particelle | Movimento |
|---|---|---|---|
| Forge Origins | martello (`Effects/hammer`, alzato: il perno è al centro del bordo in basso) | `spark` arancio-oro con gravità, `dust` | tre colpi: rotazione −35° → 0° in 0,18 s, ad ogni colpo scintille, polvere, scossa di 3 px e lampo al 30 % |
| Noble and Arcane Metals | colata (`Effects/stream`, barra verticale oro → bianco) e rune (`Effects/rune`) | `steam` che sale | la colata scende, l'emblema si **riempie dal basso** (texture ritagliata con `SetTexCoord` che cresce), le rune intorno all'anello si accendono in sequenza |
| Crystal Hearts | schegge (`Effects/shard`, 6 copie) | `shard` di luce | le schegge crescono dal centro (scale 0 → 1, rotazioni diverse), riflessi in tre colori (`ADD`), riflesso sulle facce |
| Mythic Alloys | fiamma (`Effects/flame`, flipbook 4 × 4, 5 copie) | `ember` che salgono | vampata dal basso, braci, onda d'urto, scossa di 4 px |
| Eternal Ascension | raggi e stelle (strati 3 e 8) | `star` che brillano | raggi che ruotano, ali o corona che si aprono (rotazione 0 → ±25°, alfa); Legend con l'aura `cel-legend-*` che cambia tinta |

### 7.4 Celebrazione combinata e riassunto (Q4, M3.8–M3.9)

- Più promozioni insieme ([SPEC-09 §15.2](SPEC-09-celebrations.md)) danno **una** celebrazione al livello più alto tra
  loro. L'emblema principale è quello del **Global** se c'è, altrimenti quello del rank più importante; le altre
  promozioni sono una fila di badge a 48 sotto il nastro, con "+N promozioni" e i loro nomi nel testo.
- Le celebrazioni rimaste in coda oltre 24 h diventano **un toast L1** con "N promozioni mentre eri via" e il rank più
  alto raggiunto; un clic sul testo dell'avviso apre il Profilo.

### 7.5 Skip

"Skip [ESC]" compare dopo **2 s** (alfa 0 → 0,7 in 0,3 s) se `cel.skip` è acceso. ESC chiude la scena con una dissolvenza di
0,3 s; il frame di `OnKeyDown` **propaga ogni altro tasto** (`SetPropagateKeyboardInput(true)` tranne per ESC) ed esiste
solo durante la scena, sempre fuori dal combattimento ([SPEC-09 §15.4](SPEC-09-celebrations.md)). Il toast L1 non ha skip:
dura 2 s e non ferma nulla.

### 7.6 Durata (🟡 Q35)

L'impostazione **Durata** di §14.6 (3–15 s, predefinita 7,5) resta e diventa un **fattore**: `f = durata / 7,5`
moltiplica i tempi di L2, L3, L4 e della discesa ([SPEC-09 §15.4.1](SPEC-09-celebrations.md)); il toast L1 resta di 2 s e
lo skip sempre a 2 s. Con il predefinito valgono i tempi di D-49 (4,5 s, 7,5 s, 12 s, Legend 15 s). Il punto unico è
`Celebrations/Timeline.lua` (M3.9), `Timeline.Scale(durata)`.

## 8. Accessibilità

### 8.1 Alto contrasto (`account.settings.highContrast`)

- **Badge**: la variante `*_hc` (§6) su ogni superficie, anche in chat e nei tooltip (M4).
- **Finestra**: `text-3` diventa `text-2`, `border-subtle` diventa `border` e `border` diventa `border-strong`; le barre
  sottili passano da 4 a 6 punti; gli eventi annullati hanno anche l'etichetta "ANNULLATO" oltre al barrato.
  `Theme.HC` è la tabella di questi scambi, applicata sopra il tema scelto senza `/reload`.
- **Celebrazioni**: i testi stanno su una piastra piena `cel-surface` con anello `cel-text-2`, senza bagliore dietro; il
  nastro ha l'anello di 3 punti.

### 8.2 Riduci effetti (`account.settings.reduceEffects`)

Toglie dalle celebrazioni ([SPEC-08 §18](SPEC-08-ui-badges.md), [SPEC-09 §15.4](SPEC-09-celebrations.md)):

- particelle (strato 11), lampi (strato 13, sostituiti da una dissolvenza incrociata di 0,2 s), scosse, onde d'urto (12);
- la rotazione dei raggi (fermi al 30 %), il bagliore che pulsa (fermo), il ciclo di tinta di Legend (un'aura ferma con
  il primo colore), il riflesso (10);
- il rimbalzo della rivelazione (scale 0,9 → 1,0 senza superare 1).

Restano: le dissolvenze, il cambio dell'emblema, lo strumento del rito senza particelle, il nastro, i testi, i suoni, i
tempi. "Animazioni: spente" (Aspetto) vale solo per la finestra; le celebrazioni hanno il loro interruttore, perché la
celebrazione **è** un'animazione.

## 9. Switch, viste e passi

| Switch | Spento ([ADR 0017](../adr/0017-feature-switches.md)) | Acceso |
|---|---|---|
| `ui` | nessun frame creato, nessun comando `/prestige` che apre la finestra (si comporta come `/azp`: mostra l'elenco dei comandi), nessun pulsante della minimappa, broker, voce del Compartment né pagina nelle impostazioni del gioco; il boost resta solo nella chat | finestra (§4), Profilo, Cronologia, Impostazioni, Info (§5), minimappa, broker e Compartment (§5.8), avviso di boost (§5.9) |
| `celebrations` | `Ledger` non scrive `celebrationQueue`, nessun frame di celebrazione, `/azp celebrate` non esiste, le card Celebrazioni e Suoni non compaiono | coda e condizioni (M3.8), i quattro livelli e la discesa (§7, M3.9), suoni, anteprima |

I due switch sono indipendenti: con `celebrations` acceso e `ui` spento le celebrazioni partono con le impostazioni
predefinite. Entrambi si accendono in M3.12.

Con `network` e `badges` (M4, spenti fino a M4.13) compaiono in più le card Badge, Rete e Privacy (§5.6), la pagina di un
altro giocatore (§5.10) e il comando `/azp privacy`; `badges` accende anche `network`.

| Passo | Sezioni di questo documento | Sezioni di Accord |
|---|---|---|
| **M3.2** tema, media, movimento, widget | §1, §2 (Aspetto), §3 | §2, §4, §9.1–§9.6, §9.10, §9.12 |
| **M3.3** badge e strati | §3.3, §6, §7.1 (strati 4–7) | — |
| **M3.4** finestra, minimappa, boost, Info | §4, §5.7–§5.9 | §3 (finestra), §9.6 (schede), §9.12 |
| **M3.5** Profilo | §5.1–§5.4, §6 | §9.6 (card, ThinBar), §9.9 |
| **M3.6** Cronologia | §5.5 | §3 (DataTable), §9.9 |
| **M3.7** Impostazioni | §2, §5.6, §8 | §3 (Settings), §9.6 |
| **M3.8** coda e condizioni | §2 (`cel.wait`), §7.4 | — |
| **M3.9** riproduzione, skip, suoni, texture degli effetti | §7, §8, §12 e [SPEC-09 §15.4](SPEC-09-celebrations.md) | §2 (`Motion`) |
| **M3.10** anteprime | tutto | §8 |

**Fatto in M3.10.** Le anteprime di design (§5, §7; [ADR 0014](../adr/0014-design-previews-original-art-invented-data.md))
sono `docs/specs/mockups/img/ap-<scena>-<lingua>.webp`: `window`, `profile`, `history`, `settings`, `celebration-panel` e
`celebration-cinematic`, in inglese e italiano, tema Prestige, dati inventati. Le disegna `tools/make_mockups.py` con
Chrome o Edge senza finestra; `tools/check_docs.py` ne controlla l'aggiornamento senza browser. Sono disegni, non il
client: la posizione dei pezzi è riscritta nelle scene, quindi chi cambia il layout di una vista aggiorna anche la sua
scena. Nelle celebrazioni mostrano un fotogramma della scena.

**Fatto in M3.9** (switch ancora spenti). Le texture degli effetti (`tools/make_effects.py`, 18 file in `Media/Effects/`,
126 KB), i token dei riti (§3.3) e due misure del font `Display` per i nastri (18 e 28 punti); `Celebrations/Timeline.lua`
con le fasi del prototipo approvato, `Fx.lua`, `Rites.lua`, `Stage.lua`, le viste `ToastView`, `PanelView`, `SceneView`,
`CinematicView`, `DemotionView`, `Sounds.lua` e `Player.lua` ([SPEC-09 §15.4.2](SPEC-09-celebrations.md)): i livelli di §7.2,
lo skip di §7.5, "Riduci effetti" di §8.2 e l'alto contrasto di §8.1 (piastre e anello del nastro più spesso, `rr_ring2_4`).
Nulla è stato provato nel client.

**Fatto in M3.8** (switch ancora spento). `Celebrations/Queue.lua` e `Celebrations/Conditions.lua`
([SPEC-09 §15.2.1 e §15.3](SPEC-09-celebrations.md), [SPEC-01 §9.18](SPEC-01-platform-architecture.md)): le chiavi
`cel.wait.<cond>` si applicano subito. Nessun frame e nessun testo: il riproduttore di M3.9 si registra con
`Queue.SetPlayer`. Nulla è stato provato nel client.

**Fatto in M3.4** (switch ancora spento). `UI/MainFrame.lua` (§4), `UI/BoostIndicator.lua` (§5.9),
`UI/About.lua` (§5.7) e `UI/Minimap.lua` (§5.8, modulo `ns.MinimapButton`). La voce dell'AddOn Compartment si registra
al login con `AddonCompartmentFrame:RegisterAddon` (`Compat.UI.AddToCompartment`) e non con i campi del TOC, che
comparirebbero anche con lo switch spento e chiederebbero funzioni globali. Le schede Profilo, Cronologia e la pagina
Generali mostrano un testo segnaposto che M3.5–M3.7 sostituiscono con `MainFrame.AddView` e `AddPage`. L'avviso del
gruppo è un frame proprio e semplice, non il sistema di toast di Accord. Nulla è stato provato nel client.

## 10. Domande aperte applicate come proposte

| Domanda | Proposta applicata | Dove |
|---|---|---|
| Q3 profilo a 3 livelli | Overview, dettagli di una categoria (con la timeline), Titoli (albo), Statistiche | §5.1–§5.4, `UI/ProfileView.lua` (M3.5) |
| Q4 celebrazione combinata | finestra di 3 s, Global per primo, livello più alto tra le promozioni | §7.4, `Celebrations/Queue.lua` `COMBINE_WINDOW` (M3.8) |
| Q5 suoni | set Discreto (predefinito) ed Epico, scelta del canale (predefinito SFX), suono degli apex a parte | §2, §5.6, `Celebrations/Sounds.lua` (M3.9) |
| Q6 trasporti | rinvio solo su taxi, navi e zeppelin (`cel.wait.transport`) | §2, `Celebrations/Conditions.lua` (M3.8) |
| Q7 mappa | mappa aperta → sospensione e ripresa dal punto (`cel.wait.map`) | §2, `Celebrations/Conditions.lua` (M3.8) |
| Q14 tema e crediti | tema predefinito **Prestige**; "Created and designed by Finland", famiglia di addon nella pagina Info, NEBULA non citata | §3, §5.7, `UI/Theme.lua` `DEFAULT_THEME`, `UI/About.lua` |
| Q35 durata (nuova) | la durata è un fattore su L2–L4 e sulla discesa, L1 fisso | §7.6, `Celebrations/Timeline.lua` (M3.9) |

## 11. Testi e eventi

**Aree delle chiavi di locale di M3** (regole di [SPEC-01 §9.10](SPEC-01-platform-architecture.md)): `UI_` (finestra, schede,
viste, stati vuoti), `SET_` (impostazioni), `ABOUT_` (Info e crediti), `BOOST_` (indicatore, tooltip, avviso), `CEL_`
(testi delle celebrazioni: `CEL_NEW_FAMILY`, `CEL_PP`, `CEL_HALL`, `CEL_DEMOTED`, `CEL_AWAY`, `CEL_SKIP`…),
`CEL_APEX_<ID>` (la frase di ogni apex, nove chiavi), `RULE_<ID>` (il nome leggibile di ogni regola del ruleset, per
Cronologia e Statistiche), `THEME_<ID>` (nomi dei temi). Le famiglie composte (`CEL_APEX_<ID>`, `RULE_<ID>`, `THEME_<ID>`)
si aggiungono all'elenco di `Tests/test_locales.lua`. I nomi dei rank restano `RANK_<ID>`, quelli delle famiglie
`FAMILY_<ID>` ([SPEC-02 §6.3](SPEC-02-progression-scoring.md)).

**Eventi del bus proposti** (lo step che li emette li aggiunge a [SPEC-01 §9.8](SPEC-01-platform-architecture.md) e a
`Bus.EVENTS`): `THEME_CHANGED(id)` (M3.2), `SETTINGS_CHANGED(chiave)` (M3.7), `CELEBRATION_QUEUED(id, livello)`,
`CELEBRATION_STARTED(id, livello)`, `CELEBRATION_ENDED(id, come)` con `come` = `done`, `skip`, `expired` o `error` (M3.8; [SPEC-01 §9.8](SPEC-01-platform-architecture.md)).

## 12. Il prototipo delle celebrazioni (D-49)

[`docs/prototypes/celebrations.html`](../prototypes/celebrations.html) è una pagina sola, **senza nessun indirizzo
esterno** (CSS e JavaScript nella pagina, disegno su `<canvas>`), che si apre con un doppio clic anche senza rete. Mostra
ogni scena con forme vettoriali segnaposto nei colori delle famiglie, **senza arte definitiva** e nulla preso da altri
giochi:

- i quattro livelli (toast di divisione 2 s, pannello di materiale 4,5 s, scena di famiglia 7,5 s, cinematica apex 12 s);
- i cinque riti (martello e scintille, metallo fuso, cristallo che cresce, fuoco di drago, luce cosmica);
- Legend (15 s, aura iridescente) e la **discesa** di un apex (6 s);
- comandi: scelta della scena, **Riproduci**, **Riduci effetti**, **Alto contrasto**, lo slider della **Durata** (§7.6),
  e la linea del tempo con le fasi della tabella di [SPEC-09 §15.4.1](SPEC-09-celebrations.md).

I tempi della pagina sono quelli di quella tabella: se cambia una, cambia anche l'altra. `tools/check_docs.py` controlla
che le pagine di `docs/prototypes/` non carichino nulla dalla rete. Il **proprietario lo approva prima di M3.9**; le
modifiche che chiede tornano in SPEC-09 e in questa pagina. ✅ **Approvato dal proprietario il 2026-11-30**: è il riferimento
di M3.9.

## 13. Cosa non è verificato nel client

Questa specifica è solo documentazione: **nulla è stato provato nel client vero**. Oltre a quanto dice Accord §7:

- l'aspetto del tema **Prestige** sullo schermo (i colori sono scelti da un'immagine, non da una prova) e la
  leggibilità dell'avorio su petrolio;
- la leggibilità dei pallini e dei pip a 16 px e nella variante ad alto contrasto;
- il caricamento dei PNG degli strati (🔍 [SPEC-08 §14.7](SPEC-08-ui-badges.md); in caso contrario `.tga`);
- il costo di 96 particelle e di `ADD` su più strati a 256 px in una cinematica; il riempimento dal basso con
  `SetTexCoord`;
- il frame di skip con `SetPropagateKeyboardInput` e la cinematica in `FULLSCREEN_DIALOG` sopra l'interfaccia del gioco;
- le animazioni di M3.9: le rotazioni con un'origine (il martello, le ali), il ritaglio del riflesso con `SetClipsChildren`,
  i flipbook, la pausa dei gruppi di una scena sospesa e nascosta, `PlaySoundFile` sul canale scelto;
- i badge di M4.9 e M4.10 sui frame del gioco: leggibilità a 24, 20 e 16 punti, che cosa coprono (aure, icone di ruolo, testi della
  salute), il livello del frame sopra il ritratto; quella a 14 in una riga di chat;
- la riga di sei schede in italiano a 820 punti.
