# Calabrian Visual Novel 2D

Visual novel 2D in **Godot 4.7.2**, scritta solo in **GDScript**, per **Android e iOS** in orientamento orizzontale.

Il giocatore si muove su una **mappa** a zone. Ogni zona apre un **dialogo** scritto in JSON, con scelte che cambiano karma, statistiche, inventario e flag della storia. In cima alla mappa ci sono karma e statistiche, lo **zaino** con gli oggetti e il **menu**. La partita si salva da sola ogni volta che si torna sulla mappa.

---

## Indice
1. [Avvio rapido](#avvio-rapido)
2. [Struttura del progetto](#struttura-del-progetto)
3. [Test](#test)
4. [Come aggiungere un dialogo](#come-aggiungere-un-dialogo)
5. [Come aggiungere un personaggio](#come-aggiungere-un-personaggio)
6. [Come aggiungere un oggetto](#come-aggiungere-un-oggetto)
7. [Come aggiungere una zona (location)](#come-aggiungere-una-zona-location)
8. [Salvataggi](#salvataggi)
9. [Minigioco della Murra](#minigioco-della-murra)
10. [Minigioco della pesca](#minigioco-della-pesca)
11. [Mercato del pesce](#mercato-del-pesce)
12. [Export per Android](#export-per-android)
13. [Export per iOS](#export-per-ios)

---

## Avvio rapido

1. Scarica **Godot 4.7.2** da <https://godotengine.org/download>. Va bene sia la versione standard sia la .NET, perché il progetto non usa C#. Per l'export conviene la standard (vedi [Export per Android](#export-per-android)).
2. Apri Godot, poi **Importa** e seleziona `project.godot`.
3. Premi **F5**: parte dalla mappa (`scenes/map/MapScene.tscn`).

Per provare un dialogo da solo, apri `scenes/dialogue/DialogueScene.tscn`, scegli il file nella proprietà **Dialogue Path** e premi **F6**.

## Struttura del progetto

```
autoload/              servizi sempre attivi
  GameState.gd         karma, statistiche, inventario, flag, effetti e requisiti
  SaveManager.gd       salvataggi (automatico + manuale, copie di sicurezza)
  SceneManager.gd      cambi di scena con dissolvenza, finestre sopra il gioco, tasto indietro
data/
  characters.json      tutti i personaggi (nome, colore, ritratti)
  locations.json       tutte le location (nome, eventuale minigioco)
  dialogues/<id>.json  un dialogo per location
  items/<id>.tres      un file per oggetto (anche i pesci e le esche)
  fish.json            pesci del minigioco della pesca (con il prezzo di vendita)
  fish_market.json     mercato del pesce: esche in vendita, battute e frasi di Osvaldo
  GameRegistry.gd      legge characters.json e locations.json
  ItemData.gd          definizione di un oggetto
scenes/
  map/                 mappa e zone cliccabili
  dialogue/            scena del dialogo, motore dei dialoghi (DialogueRunner), ritratti
  ui/                  HUD della mappa, zaino, menu di gioco, finestra di conferma, margini per notch e bordi
  minigames/murra/     minigioco della Murra (regole, sfida, avversario IA, scena)
  minigames/fishing/   minigioco della pesca (logica, pesci, scena)
  market/              mercato del pesce (logica e scena)
assets/                sfondi, personaggi, tema grafico, mani della Murra, pesci
tests/                 smoke test, test della Murra, della pesca e del mercato
```

## Test

Lo smoke test controlla in pochi secondi stato, salvataggi, dialoghi, mappa e navigazione. Inoltre gioca ogni dialogo 40 volte con scelte casuali. Da PowerShell, nella cartella del progetto (sostituisci il percorso di Godot con il tuo):

```powershell
& "C:\percorso\Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://tests/smoke_test.tscn
```

Deve finire con `SMOKE TEST: OK (0 fallimenti)`. Alcune righe `ERROR`/`WARNING` sono normali, perché vengono da test che provocano errori apposta. Le righe `[info]` elencano le immagini citate dai dialoghi che non ci sono ancora.

**Lancialo dopo ogni modifica ai dialoghi**: il validatore trova da solo nodi sbagliati, personaggi o oggetti inesistenti, effetti scritti male, nodi irraggiungibili e scelte che possono bloccare il giocatore.

Il minigioco della Murra ha un test a parte (regole, mani saltate, profili degli avversari, sfide simulate, IA casuale, scena a ritmo):

```powershell
& "C:\percorso\Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://tests/murra_test.tscn
```

Deve finire con `MURRA TEST: OK (0 fallimenti)`. Sono normali una riga `ERROR` ("mossa dell'avversario non valida") e due `WARNING` ("punti per vincere non validi" e "avversario 'inesistente' non trovato"), che vengono da test voluti.

Anche la pesca ha il suo test (dati dei pesci, oggetti dello zaino, fasi del lancio, recupero, scelta del pesce, scena):

```powershell
& "C:\percorso\Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://tests/fishing_test.tscn
```

Deve finire con `FISHING TEST: OK (0 fallimenti)`. Sono normali due `WARNING` ("pesce 'inesistente' non trovato" e "nessun pesce disponibile"). Le righe `[info]` dicono quanti pesci prende, per ogni difficoltà, un giocatore simulato molto attento: guardale quando cambi la taratura.

Il mercato del pesce ha il suo test (dati, prezzi, vendita, acquisto delle esche, frasi a caso, scena, sezione Esche dello zaino):

```powershell
& "C:\percorso\Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://tests/fish_market_test.tscn
```

Deve finire con `FISH MARKET TEST: OK (0 fallimenti)`. È normale una riga `ERROR` ("file mancante user://mercato_inesistente.json"), da un test voluto. Non tocca i salvataggi.

---

## Come aggiungere un dialogo

Ogni location ha un dialogo in `data/dialogues/<id>.json`, dove `<id>` è l'id della location (vedi [Come aggiungere una zona](#come-aggiungere-una-zona-location)). Un dialogo è un insieme di **nodi**: ognuno mostra una battuta e porta al successivo, oppure propone delle scelte.

### Esempio minimo

```json
{
	"id": "porto",
	"start": "inizio",
	"nodes": {
		"inizio": {
			"background": {"image": "res://assets/backgrounds/porto.webp", "color": "#20304a"},
			"characters": {"left": "tu", "right": "padre"},
			"speaker": "padre",
			"text": "Siamo arrivati. Senti che odore di mare?",
			"next": "scelta"
		},
		"scelta": {
			"speaker": "tu",
			"text": "Cosa rispondi?",
			"choices": [
				{"text": "Bellissimo!", "effects": {"karma": 5}, "next": "fine"},
				{"text": "Puzza di pesce.", "effects": {"karma": -5}, "next": "fine"},
				{"text": "[Carisma 3] Fai una battuta", "requires": {"stats": {"carisma": 3}}, "effects": {"stats": {"carisma": 1}}, "next": "fine"}
			]
		},
		"fine": {
			"speaker": "padre",
			"text": "Andiamo, che la nonna ci aspetta.",
			"next": "@map"
		}
	}
}
```

### Campi di un nodo

| Campo | Cosa fa |
|---|---|
| `text` | La battuta. Ammette BBCode, per esempio `[b]grassetto[/b]` o `[i]corsivo[/i]`. |
| `speaker` | Chi parla: l'id di un personaggio (es. `"padre"`), un nome libero (es. `"Voce lontana"`) oppure niente per il narratore. |
| `characters` | Chi è in scena negli slot `left`, `center` e `right`. Si scrive `"tu"`, oppure `{"id": "tu", "expression": "default"}`, oppure `null` per togliere il personaggio. |
| `clear_characters` | `true` toglie tutti i personaggi prima di mostrare quelli del nodo. |
| `background` | Colore (`"#20304a"` o `"black"`), immagine (`"res://..."`) oppure `{"image": ..., "color": ...}`. Se l'immagine non esiste ancora, si vede il colore. |
| `next` | Nodo successivo, oppure un'uscita: `@map` (torna alla mappa), `@end` (fine), `@location:<id>` (va a un'altra location) o `@murra:<avversario>` (sfida a Murra contro un profilo di `data/murra_opponents.json`, davanti allo stesso sfondo del dialogo; a fine sfida si torna alla mappa). |
| `choices` | Elenco di scelte, ognuna con `text` e `next`, più facoltativi `effects`, `requires`, `hidden_if_locked` e `repeat`. |
| `effects` | Cambiamenti allo stato applicati all'ingresso nel nodo (vedi sotto). |
| `branches` | Deviazioni automatiche: `[{"requires": {...}, "next": "..."}]`. Vince il primo branch con i requisiti soddisfatti; se nessuno lo è, si segue `next`. |
| `repeat` | `true` = gli effetti si applicano a ogni passaggio (vedi sotto). |
| `_qualcosa` | I campi che iniziano con `_` (es. `"_todo"`) sono note per chi scrive e vengono ignorati. |

### Effetti e requisiti

Effetti e requisiti usano lo stesso formato nei dialoghi e nelle zone della mappa.

```json
"effects": {
	"karma": 5,
	"stats": {"forza": 1},
	"items": {"moneta": 3, "chiave_antica": -1},
	"flags": {"loft_aperto": true}
}

"requires": {
	"stats": {"carisma": 3},
	"items": ["chiave_antica"],
	"flags": {"loft_aperto": true, "spirito_adirato": false},
	"karma": {"min": 10},
	"karma_tier": "buono"
}
```

- **Effetti:**
  - `items` con un numero positivo aggiunge pezzi, con un numero negativo li toglie;
  - `flags` con `false` toglie il flag.
- **Statistiche** (`stats`): `forza`, `carisma`, `intelligenza`. All'inizio della partita valgono 1.
- **Fasce di karma** (`karma_tier`): `cattivo` (karma −10 o meno), `neutro` e `buono` (karma +10 o più). Il karma va da −100 a +100.
- **Scelte con requisiti:** una scelta con `requires` non soddisfatti appare disattivata con la scritta "Richiede: …". Con `"hidden_if_locked": true` invece non compare proprio.
- **Scelte sempre disponibili:** ogni nodo con scelte deve averne almeno una senza `requires`, altrimenti il giocatore potrebbe restare bloccato. Il validatore lo segnala.

### Effetti una volta sola

Gli effetti valgono **una volta per partita**, così rigiocando un dialogo non si raccolgono di nuovo monete e karma. Per le scelte conta la **prima decisione** presa in quel nodo. Per effetti che devono ripetersi, come un negozio, aggiungi `"repeat": true` al nodo o alla scelta.

### Personaggi in un dialogo

I personaggi si prendono da `data/characters.json` usando il loro id: `tu`, `padre`, `madre`, `irina`, `spirito`, `lia`, `capitano`, `oste`, `mirta`. Un dialogo può definire un personaggio che compare solo lì, oppure ridefinirne uno solo per sé, nel campo `"characters"` in cima al file (stesso formato di `characters.json`).

## Come aggiungere un personaggio

1. Metti le immagini in `assets/characters/<id>/`. Vanno bene PNG o WebP con sfondo trasparente, ritagliate attorno alla figura.
2. Aggiungi il personaggio in `data/characters.json`:

```json
"nonna": {
	"name": "Nonna Teresa",
	"color": "#c98a5a",
	"default_expression": "default",
	"expressions": {
		"default": "res://assets/characters/nonna/nonna.webp",
		"arrabbiata": "res://assets/characters/nonna/arrabbiata.webp"
	}
}
```

- `color` è il colore del nome nel riquadro del testo.
- Si possono indicare immagini che ancora non esistono: al loro posto si vede un riquadro con il nome, e lo smoke test le elenca come "immagini ancora da fornire".

## Come aggiungere un oggetto

1. In Godot, nel pannello FileSystem, fai clic destro su `data/items/` e scegli **Nuovo → Risorsa…** di tipo **ItemData**. Salvala come `data/items/<id>.tres`. In alternativa duplica `moneta.tres` e modificala.
2. Compila i campi:
   - `id`: uguale al nome del file, es. `ciambella`;
   - `display_name`: il nome mostrato, es. `Ciambella della nonna`;
   - `description`: la descrizione per l'inventario;
   - `icon`: l'immagine dell'oggetto; per ora va bene un segnaposto;
   - `category`: la sezione dello zaino, `oggetti` (predefinita), `pesci` o `esche`. Le sezioni sono in `ItemData.SECTIONS`: per aggiungerne una basta una riga lì e il nuovo valore in `@export_enum`.
3. Da quel momento l'oggetto si può usare in effetti e requisiti: `"items": {"ciambella": 1}`. Il validatore segnala gli id che non hanno il loro file. Quando il giocatore lo ottiene, compare nello **zaino** con icona, nome e descrizione.

## Come aggiungere una zona (location)

Una location richiede tre cose, tutte con lo **stesso id** (es. `porto`):

1. **Una riga** in `data/locations.json`:

```json
"porto": {"name": "Porto"}
```

2. **Il dialogo** `data/dialogues/porto.json` (vedi [Come aggiungere un dialogo](#come-aggiungere-un-dialogo)).
3. **La zona sulla mappa.** Apri `scenes/map/MapScene.tscn`, trascina `scenes/map/MapZone.tscn` dentro il nodo `MapFrame` e nell'Inspector imposta:
   - **Location Id**: `porto`;
   - **posizione e dimensione con le ancore** (Layout → Anchors Preset → Custom), in frazioni della mappa da 0 a 1. Per esempio left 0.4, top 0.6, right 0.64, bottom 0.8; guarda le zone esistenti come riferimento;
   - **Requires** (facoltativo): requisiti per aprire la zona, es. `{"flags": {"porto_scoperto": true}}`;
   - **Locked Hint**: il messaggio mostrato toccando la zona chiusa;
   - **Placeholder Color**: il colore della zona finché non c'è un'immagine;
   - **Display Name**: lascialo vuoto per usare il nome di `locations.json`.

Lo smoke test controlla che ogni zona sia nel registro e che ogni location abbia il suo dialogo.

**Zona che apre un minigioco.** Invece del dialogo, una location può aprire direttamente un minigioco: basta il campo `minigame` in `locations.json` (`"pesca"` oppure `"mercato_pesce"`, che apre il [mercato del pesce](#mercato-del-pesce)), senza nessun file in `data/dialogues/`. È il caso di **Spiaggia (pesca)**:

```json
"spiaggia_pesca": {"name": "Spiaggia (pesca)", "minigame": "pesca"}
```

Funziona sia toccando la zona sulla mappa sia con l'uscita `"next": "@location:spiaggia_pesca"` da un dialogo.

## Salvataggi

- **Automatico:** a ogni ritorno sulla mappa e quando l'app va in background sulla mappa. All'avvio il gioco riprende da lì. Non si salva mai a metà dialogo.
- **Manuale:** pulsante **Menu** in alto a destra sulla mappa, poi **Salva**. Dallo stesso menu ci sono anche **Carica** (torna al salvataggio manuale) e **Nuova partita**.
- **File:** `user://save.json` e `user://save_manuale.json`, più le copie di sicurezza `.bak`. Su Windows `user://` è `%APPDATA%\Godot\app_userdata\Madonna's Quest\`.
- **Se un file si rovina,** il gioco carica la copia `.bak` e conserva quello rotto come `.illeggibile`.

## Minigioco della Murra

Sfida a due, frenetica, tra giocatore e avversario IA con le regole della Murra: ognuno mostra da 1 a 5 dita e dichiara la somma; fa un punto solo chi indovina la somma esatta. Si gioca fino a un numero di punti stabilito (3 di solito, 1 per la "Murra secca").

**Come si gioca.** Ogni mano dura un battito di 2 secondi ("Uno… Due… Tre…" e una barra che si svuota). Le dita si scelgono con il pollice sinistro (colonna "Dita") e la somma con il destro (colonna "Somma"); si può cambiare fino all'ultimo e non c'è un pulsante di conferma. Allo scadere le mani si rivelano da sole, con le somme gridate nei fumetti; l'esito resta a schermo 1 secondo e poi riparte la mano successiva. I pulsanti della somma mostrano sempre e solo le somme valide; scelti prima delle dita compaiono come "+1"…"+5" (le dita previste dell'avversario). Chi non sceglie in tempo salta la mano (nessun punto per nessuno); **tre mani saltate di fila fanno perdere a tavolino**, e l'avversario dice la sua frase.

**Avversari** (`data/murra_opponents.json`). Ogni avversario ha:
- `name`: il nome mostrato;
- `strategy`: per ora solo `"random"`;
- `forfeit_line`: la frase detta quando il giocatore perde a tavolino;
- `beat_duration` (facoltativo): secondi per scegliere, 2 se manca;
- `speedup` (facoltativo): `{"step": 0.1, "min_beat_duration": 1.2}` fa accelerare il battito di 0,1 secondi a ogni mano, fino a 1,2. Mettilo solo agli avversari forti.

`sfidante` è il profilo predefinito; `prova_veloce` è un esempio con il ritmo crescente. Il test della Murra controlla che il file sia scritto bene (chiavi sconosciute, valori fuori range).

- **Provarla:** apri `scenes/minigames/murra/MurraMinigame.tscn` e premi **F6**. Nell'Inspector puoi cambiare **Opponent Id** (ad esempio `prova_veloce`), **Points To Win** e **Result Duration**. Avviata da sola, a fine sfida "Continua" fa ricominciare.
- **Provarla sul telefono:** nelle build di debug (gioco avviato dall'editor o con l'icona Android) la mappa ha in basso a sinistra un pulsante **Murra: <avversario>** per ogni profilo di `data/murra_opponents.json`. La sfida usa lo sfondo predefinito (colore scuro); a fine sfida "Continua" riporta alla mappa, e a metà sfida si esce col tasto indietro e conferma. Nell'export di release i pulsanti non compaiono. Sono solo di prova: vanno tolti (`MurraTestBar` in `MapScene`) quando la Murra sarà collegata al gioco.
- **Usarla nel gioco da un dialogo:** basta un'uscita `"next": "@murra:<id avversario>"`, come nella location `saletta` (`data/dialogues/saletta.json`, dove Peppe sfida il giocatore). `SceneManager.go_to_murra(id, sfondo)` apre il minigioco con lo sfondo dell'ultimo nodo del dialogo e, al tocco di "Continua", torna alla mappa. Il risultato della sfida per ora non cambia nulla nella partita.
- **Usarla altrove:** istanziala (o aprila con `SceneManager.open_overlay`) passando i parametri con `receive_params({"opponent_id": "oste", "points_to_win": 3})`, e collega il segnale `murra_finished(player_won, player_points, opponent_points, forfeited)`, emesso quando il giocatore tocca "Continua": è chi la ospita a chiuderla in quel momento. Ci sono anche `hand_started(hand_number, beat_duration)` e `hand_resolved(result)`, utili per suoni o reazioni. Il minigioco non tocca `GameState` né `SceneManager`: premi e karma li decide chi lo ospita. Attenzione: aperta come overlay, il tasto indietro la chiude senza emettere il segnale.
- **File:** `MurraRules.gd` (regole pure), `MurraMatch.gd` (una sfida: punteggi, mani saltate, storico, fine), `MurraOpponent.gd` (interfaccia dell'IA), `MurraRandomOpponent.gd` (IA casuale), `MurraOpponentProfile.gd` (profili degli avversari), `MurraMinigame.tscn/.gd` (interfaccia). Le mani sono in `assets/minigames/murra/hand_<dita>.png`; quella dell'avversario è specchiata. Lo sfondo arriva col parametro `background` (stesso formato del campo `background` dei dialoghi): un'immagine viene ritagliata per riempire lo schermo (nodo `BackgroundImage`) e scurita da `BackgroundShade`; senza parametro resta il colore scuro. Il tavolo è semitrasparente per lasciarlo vedere. Le grida dei fumetti sono nella costante `SHOUTS` di `MurraMinigame.gd`.
- **Nuova strategia per l'avversario:** crea una classe che estende `MurraOpponent` e ridefinisce `choose_move(state) -> {"fingers": int, "guess": int}`. `state` contiene punteggi, mani saltate e storico delle mani già giocate (mai la mossa del giocatore per la mano in corso). Aggiungi il suo nome in `STRATEGIES` e in `create_opponent()` di `MurraOpponentProfile.gd`, così si può usare nel JSON. Una mossa non valida viene rifiutata e segnalata con un errore.

---

## Minigioco della pesca

Si gioca con un dito solo, toccando un punto qualsiasi dello schermo (su PC anche clic o barra spaziatrice):

1. **Lancio:** tieni premuto, la potenza sale e scende; rilasciando lanci. Più lontano lanci, più pesci rari trovi.
2. **Attesa:** quando compare **"!"** il pesce ha abboccato: tocca subito. Se tocchi prima, scappa.
3. **Recupero:** tenendo premuto la zona della barra a destra sale, lasciando scende. Tieni la sagoma del pesce dentro la zona finché la barra verde della cattura si riempie.

Ogni pesce preso entra **subito nello zaino**, nella sezione **Pesci**, e si salva al ritorno sulla mappa come gli altri oggetti. Si esce con **Basta così** o con il tasto indietro (con conferma); i pesci presi restano comunque.

**Pesci** (`data/fish.json`). Ogni pesce ha:
- `name`: il nome mostrato;
- `difficulty`: da 1 (facile) a 5: zona più piccola, pesce più veloce, meno tempo per ferrare;
- `weight`: quanto è comune (intero da 1 in su: più alto, più spesso abbocca);
- `min_cast`: lancio minimo, da 0 a 1, per trovarlo (i pesci rari stanno al largo);
- `image` (facoltativo): di base `assets/minigames/fishing/fish/<id>.png`;
- `effects` (facoltativo): effetti in più della cattura, nel formato dei dialoghi;
- `price`: monete che Osvaldo paga per un pezzo al [mercato del pesce](#mercato-del-pesce) (intero da 0 in su). I prezzi sono una prima stima: crescono con difficoltà e rarità, e il test del mercato controlla che un pesce più difficile non valga meno di uno più facile.

Ogni pesce deve avere anche il suo oggetto `data/items/<id>.tres`, con `category` = `pesci`, lo stesso nome e la sua immagine come icona: il test della pesca controlla che le due cose coincidano.

- **Provarla:** apri `scenes/minigames/fishing/FishingMinigame.tscn` e premi **F6**. Avviata da sola, "Basta così" fa ricominciare e i pesci non vanno nello zaino.
- **Nel gioco:** zona **Spiaggia (pesca)** della mappa (location `spiaggia_pesca` con `"minigame": "pesca"`): abboccano tutti i pesci, con la foto della spiaggia come sfondo. Da un dialogo ci si arriva con `"next": "@location:spiaggia_pesca"`.
- **Aprirla dal codice:** `SceneManager.go_to_fishing(["sardina", "orata"], sfondo)`. Senza elenco abboccano tutti i pesci, senza sfondo si usa `assets/backgrounds/spiaggia_pesca.webp`.
- **Taratura:** le costanti in testa a `FishingGame.gd` (tempi, dimensioni della zona, velocità del pesce, velocità della cattura), con un valore per la difficoltà 1 e uno per la 5.
- **File:** `FishingGame.gd` (logica senza nodi), `FishData.gd` (legge e controlla `fish.json`), `FishingMinigame.tscn/.gd` (interfaccia). La scena non tocca `GameState`: emette `cast_finished(result)` dopo ogni lancio e `fishing_finished(caught_ids)` con "Basta così", e `SceneManager` mette i pesci nello zaino e torna alla mappa.

## Mercato del pesce

Zona **Mercato del pesce** della mappa (location `mercato_pesce` con `"minigame": "mercato_pesce"`). Dietro il bancone c'è **Osvaldo**, il pescatore, con quattro voci:

- **Compra:** esche (vermi di mare, gamberetti, strisce di calamaro), che finiscono nello zaino nella sezione **Esche**. Per ora non fanno niente nella pesca.
- **Vendi:** i pesci dello zaino, uno alla volta o tutti insieme, al prezzo di `fish.json`. Le monete sono l'oggetto `moneta`.
- **Parla:** una frase a caso sui pesci (mai la stessa due volte di fila). Gli errori di grammatica sono voluti: Osvaldo parla così.
- **Vai via:** torna alla mappa (dove scatta il salvataggio automatico).

Il tasto indietro chiude la lista aperta e, dal menu, torna alla mappa senza chiedere conferma (lì non si perde niente).

**Dati** (`data/fish_market.json`): `merchant` (il personaggio, `osvaldo` in `characters.json`), `currency` (l'oggetto usato come denaro), `background` facoltativo (formato dei dialoghi; senza, la scena mostra un segnaposto con cielo, mare e bancone), `baits` (esca → `price`; ogni esca è un oggetto `data/items/<id>.tres` con `category` = `esche`), `lines` (le battute di Osvaldo: `{fish}`, `{bait}`, `{count}`, `{coins}` e `{price}` vengono sostituiti) e `talk` (le frasi di "Parla"). Per aggiungere un'esca: crea il suo `.tres` e aggiungi una riga in `baits`.

- **Provarlo:** apri `scenes/market/FishMarketScene.tscn` e premi **F6** (lavora sullo zaino della partita in memoria). Avviato da solo, "Vai via" torna al saluto.
- **Aprirlo dal codice:** `SceneManager.go_to_fish_market()`.
- **File:** `FishMarket.gd` (logica senza nodi: prezzi, vendita, acquisto, frasi) e `FishMarketScene.tscn/.gd` (interfaccia). La scena emette `market_closed` con "Vai via" e `SceneManager` torna alla mappa. Il ritratto è `assets/characters/osvaldo/osvaldo.png`.

## Export per Android

Si può esportare da Windows, macOS o Linux.

### 1. Programmi da installare (una volta sola)

- **Godot 4.7.2 standard**, non .NET. Il progetto è solo GDScript, e con la versione .NET l'export Android di C# è ancora sperimentale. Il progetto si apre allo stesso modo in tutte e due le versioni.
- **Export templates 4.7.2**, della stessa versione dell'editor: in Godot apri **Editor → Gestisci modelli di esportazione… (Manage Export Templates)** e scegli **Download and Install**.
- **OpenJDK 17**, per esempio [Adoptium Temurin 17](https://adoptium.net/temurin/releases/?version=17).
- **Android SDK.** Il modo più semplice è installare [Android Studio](https://developer.android.com/studio), aprire **SDK Manager** e installare:
  - Android SDK Platform-Tools 35.0.0 o successivo;
  - Android SDK Build-Tools 35.0.1;
  - Android SDK Platform 35;
  - Android SDK Command-line Tools (ultima versione);
  - CMake 3.10.2.4988404;
  - NDK 28.1.13356709.

  In alternativa, da riga di comando:
  ```powershell
  sdkmanager --sdk_root=<percorso_sdk> "platform-tools" "build-tools;35.0.1" "platforms;android-35" "cmdline-tools;latest" "cmake;3.10.2.4988404" "ndk;28.1.13356709"
  ```

### 2. Configurare Godot (una volta sola)

In **Editor → Impostazioni dell'editor → Export → Android** imposta:
- **Java SDK Path**: la cartella di OpenJDK 17, es. `C:\Program Files\Eclipse Adoptium\jdk-17...`;
- **Android SDK Path**: la cartella dell'SDK, es. `%LOCALAPPDATA%\Android\Sdk`. Deve contenere `platform-tools\adb.exe`.

### 3. Creare il preset di export

1. Apri **Progetto → Esporta… → Aggiungi… → Android**.
2. Imposta **Package → Unique Name** con un identificativo univoco, es. `com.tuonome.calabrianvn`. Una volta pubblicato non va più cambiato.
3. L'orientamento è già impostato nel progetto: orizzontale, con rotazione automatica.
4. Il file dei preset (`export_presets.cfg`) si può committare. Le password finiscono in `.godot/export_credentials.cfg`, che resta fuori da git.

### 4. Provare sul telefono

1. Sul telefono attiva le **Opzioni sviluppatore** e il **Debug USB**, poi collegalo con il cavo.
2. Nel preset Android spunta **Runnable**.
3. In alto a destra nell'editor compare l'icona del dispositivo Android: cliccala per installare e avviare il gioco con un clic.

In alternativa, **Esporta progetto** con estensione `.apk` e copia il file sul telefono.

### 5. Versione da pubblicare (Google Play)

1. Crea una chiave di firma (**da conservare con cura**: senza non potrai più aggiornare l'app):
   ```powershell
   keytool -v -genkey -keystore calabrianvn.keystore -alias calabrianvn -keyalg RSA -validity 10000
   ```
   Usa solo lettere e numeri nella password, e la stessa password per keystore e chiave.
2. Nel preset compila **Keystore → Release** (percorso del file), **Release User** (l'alias) e **Release Password**. Togli la spunta da **Export With Debug** al momento dell'export.
3. Google Play vuole il formato **AAB**, che richiede la build Gradle: **Progetto → Installa modello di build Android**, poi nel preset attiva **Gradle Build → Use Gradle Build** e scegli **Export Format: AAB**. La cartella `android/` creata dal modello è già esclusa da git.
4. Prepara un'icona vera, perché oggi c'è quella di Godot: almeno 192×192, e 432×432 per le icone adattive.

## Export per iOS

### Requisiti

- Un **Mac con Xcode**: l'export per iOS si può fare solo da macOS.
- Un **account Apple Developer**. Con un Apple ID gratuito puoi provare sul tuo iPhone; per pubblicare sull'App Store serve l'abbonamento a pagamento.
- **Godot 4.7.2 standard** con gli **export templates 4.7.2** installati (come per Android).

### Passi

1. Copia il progetto sul Mac (es. `git clone` della repository) e aprilo con Godot.
2. Apri **Progetto → Esporta… → Aggiungi… → iOS** e compila:
   - **Application → App Store Team ID**: il codice di 10 caratteri del tuo team (es. `ABCDE12XYZ`), visibile su [developer.apple.com](https://developer.apple.com) in alto a destra, accanto al nome. Non è il nome del team mostrato da Xcode;
   - **Application → Bundle Identifier**: identificativo univoco in stile `com.tuonome.calabrianvn`, solo lettere, numeri, trattini e punti.

   Se uno dei due resta vuoto, l'export dà errore.
3. Premi **Esporta progetto**, scegli una **cartella vuota** e un nome file **senza spazi**. Godot crea un progetto Xcode (`<nome>.xcodeproj`).
4. Apri il `.xcodeproj` con Xcode, collega l'iPhone, selezionalo come destinazione e premi **Run**. Per l'App Store si usa **Product → Archive**.
5. Dopo ogni modifica al gioco va rifatto l'export dal punto 3.

Il **simulatore iOS** supporta solo il renderer **Compatibility**, mentre il progetto usa **Mobile**. Per questo è meglio provare su un iPhone vero.
