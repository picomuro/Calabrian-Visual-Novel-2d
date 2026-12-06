extends Node
## Test del minigioco di pesca (dati dei pesci, fasi del lancio, recupero con la barra,
## scelta del pesce, taratura della difficoltà, scena giocabile), da riga di comando:
##   godot --headless --path . res://tests/fishing_test.tscn
## Codice di uscita 0 = tutto ok, 1 = almeno un controllo fallito.
## Righe attese nell'output, da test di fallimento voluti:
## - un WARNING "pesce 'inesistente' non trovato";
## - un WARNING "nessun pesce disponibile".
## Le righe [info] riportano le percentuali di cattura simulate: servono per tarare.

const STEP: float = 1.0 / 60.0
const SIMULATED_CASTS: int = 200

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_data_file()
	_test_fish_items()
	_test_validation()
	_test_fallbacks()
	_test_charging()
	_test_early_tap()
	_test_missed_bite()
	_test_hook()
	_test_finished_and_restart()
	_test_fish_choice()
	_test_determinism()
	_test_balance()
	await _test_scene_flow()
	await _test_scene_standalone_and_background()

	print("FISHING TEST: %s (%d fallimenti)" % ["OK" if _failures == 0 else "FALLITO", _failures])
	get_tree().quit(1 if _failures > 0 else 0)


#region Aiuti

func _fish(fish_id: String, difficulty: float, weight: int = 1, min_cast: float = 0.0) -> FishData:
	return FishData.from_dict(fish_id, {
		"name": fish_id.capitalize(), "difficulty": difficulty, "weight": weight, "min_cast": min_cast,
	})


func _game(pool: Array[FishData], seed_value: int) -> FishingGame:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	return FishingGame.new(pool, rng)


## Chiama update() per [param seconds] secondi a passi di 1/60.
func _advance(game: FishingGame, seconds: float, pressed: bool) -> void:
	for i: int in roundi(seconds / STEP):
		game.update(STEP, pressed)


## Avanza senza premere finché si arriva in [param target]; false se non succede entro [param max_seconds].
func _advance_until(game: FishingGame, target: FishingGame.State, max_seconds: float) -> bool:
	var elapsed: float = 0.0
	while game.state != target and elapsed < max_seconds:
		game.update(STEP, false)
		elapsed += STEP
	return game.state == target


## Lancio: tiene premuto [param hold] secondi e rilascia.
func _cast(game: FishingGame, hold: float = 0.4) -> void:
	game.update(STEP, true)
	_advance(game, hold, true)
	game.update(STEP, false)


## Giocatore simulato che preme quando il centro della zona (anticipando la sua velocità)
## sta sotto il pesce.
func _bot_presses(game: FishingGame) -> bool:
	var center: float = game.zone_position + game.zone_size / 2.0
	return center + game.zone_velocity * 0.25 < game.fish_position


## Un lancio completo contro un solo pesce. [param bot]: "bravo" usa _bot_presses, "fermo" non preme mai.
func _play_cast(fish: FishData, seed_value: int, bot: String) -> Dictionary:
	var game: FishingGame = _game([fish] as Array[FishData], seed_value)
	_cast(game)
	if not _advance_until(game, FishingGame.State.BITE, 10.0):
		return {}
	game.update(STEP, true)
	var elapsed: float = 0.0
	while game.state == FishingGame.State.REELING and elapsed < 120.0:
		game.update(STEP, bot == "bravo" and _bot_presses(game))
		elapsed += STEP
	return game.last_result

#endregion


#region Dati

func _test_data_file() -> void:
	var errors: Array[String] = FishData.validate_file()
	_check(errors.is_empty(), "fish.json valido" + ("" if errors.is_empty() else ": " + "; ".join(errors)))
	var all_fish: Array[FishData] = FishData.load_all()
	_check(all_fish.size() == 12, "12 pesci in fish.json (trovati %d)" % all_fish.size())
	var missing: Array[String] = FishData.find_missing_images()
	_check(missing.is_empty(), "ogni pesce ha la sua immagine" + ("" if missing.is_empty() else ": " + ", ".join(missing)))
	var textures_ok: bool = true
	var effects_ok: bool = true
	for fish: FishData in all_fish:
		if fish.has_image() and fish.load_image() == null:
			textures_ok = false
			printerr("    immagine non caricabile: ", fish.image_path)
		if not fish.effects.is_empty():
			var issues: PackedStringArray = GameState.validate_effects(fish.effects)
			if not issues.is_empty():
				effects_ok = false
				printerr("    effetti di '%s': %s" % [fish.id, "; ".join(issues)])
	_check(textures_ok, "le immagini dei pesci si caricano come Texture2D")
	_check(effects_ok, "gli effetti dei pesci sono validi per GameState")
	var orata: FishData = FishData.load_by_id("orata")
	_check(orata.display_name == "Orata" and orata.difficulty == 2.0 and orata.weight == 6
			and is_equal_approx(orata.min_cast, 0.2), "lettura dei campi dell'orata")
	_check(orata.image_path == "res://assets/minigames/fishing/fish/orata.png", "percorso predefinito dell'immagine")


## Ogni pesce è anche un oggetto dello zaino (data/items/<id>.tres) nella sezione
## "pesci", con lo stesso nome e la sua immagine come icona; e viceversa.
func _test_fish_items() -> void:
	var problems: Array[String] = []
	var fish_ids: Array[String] = []
	for fish: FishData in FishData.load_all():
		fish_ids.append(fish.id)
		if not ResourceLoader.exists(ItemData.get_item_path(fish.id)):
			problems.append("%s: manca %s" % [fish.id, ItemData.get_item_path(fish.id)])
			continue
		var item: ItemData = ItemData.load_by_id(fish.id)
		if item.id != fish.id:
			problems.append("%s: id dell'oggetto '%s'" % [fish.id, item.id])
		if item.category != ItemData.CATEGORY_FISH:
			problems.append("%s: categoria '%s' invece di 'pesci'" % [fish.id, item.category])
		if item.display_name != fish.display_name:
			problems.append("%s: nome '%s' nello zaino, '%s' in fish.json" % [fish.id, item.display_name, fish.display_name])
		if item.icon == null or item.icon.resource_path != fish.image_path:
			problems.append("%s: l'icona non è %s" % [fish.id, fish.image_path])
		if item.description.strip_edges().is_empty():
			problems.append("%s: manca la descrizione" % fish.id)
	for file_name: String in DirAccess.get_files_at(ItemData.ITEMS_DIR):
		if not file_name.ends_with(".tres"):
			continue
		var item_id: String = file_name.get_basename()
		if ItemData.get_category(item_id) == ItemData.CATEGORY_FISH and not fish_ids.has(item_id):
			problems.append("%s: oggetto nella sezione pesci ma assente da fish.json" % item_id)
	_check(problems.is_empty(), "ogni pesce ha il suo oggetto nello zaino" + ("" if problems.is_empty() else ": " + "; ".join(problems)))
	_check(ItemData.get_category("moneta") == ItemData.CATEGORY_ITEMS and ItemData.get_category("non_esiste") == ItemData.CATEGORY_ITEMS,
			"gli oggetti normali (e quelli senza file) stanno nella sezione Oggetti")


func _test_validation() -> void:
	var good: Dictionary = {"name": "Prova", "difficulty": 3, "weight": 2, "min_cast": 0.5}
	_check(FishData.validate_entry("prova", good).is_empty(), "validazione: pesce corretto")
	_check(FishData.validate_entry("prova", {"name": "Prova", "difficulty": 1, "weight": 1}).is_empty(),
			"validazione: min_cast facoltativo")
	_check(not FishData.validate_entry("prova", "orata").is_empty(), "validazione: rifiuta un pesce che non è un oggetto")
	var cases: Array[Dictionary] = [
		{"data": {"difficulty": 3, "weight": 2}, "text": "manca il nome", "label": "nome mancante"},
		{"data": {"name": " ", "difficulty": 3, "weight": 2}, "text": "manca il nome", "label": "nome vuoto"},
		{"data": {"name": "P", "difficulty": 9, "weight": 2}, "text": "difficulty", "label": "difficoltà oltre 5"},
		{"data": {"name": "P", "difficulty": 0.5, "weight": 2}, "text": "difficulty", "label": "difficoltà sotto 1"},
		{"data": {"name": "P", "difficulty": "3", "weight": 2}, "text": "difficulty", "label": "difficoltà come stringa"},
		{"data": {"name": "P", "difficulty": 3, "weight": 0}, "text": "weight", "label": "weight zero"},
		{"data": {"name": "P", "difficulty": 3, "weight": 2.5}, "text": "weight", "label": "weight non intero"},
		{"data": {"name": "P", "difficulty": 3}, "text": "weight", "label": "weight mancante"},
		{"data": {"name": "P", "difficulty": 3, "weight": 2, "min_cast": 1.5}, "text": "min_cast", "label": "min_cast oltre 1"},
		{"data": {"name": "P", "difficulty": 3, "weight": 2, "image": 3}, "text": "image", "label": "image non stringa"},
		{"data": {"name": "P", "difficulty": 3, "weight": 2, "effects": []}, "text": "effects", "label": "effects non oggetto"},
		{"data": {"name": "P", "difficulty": 3, "weight": 2, "peso": 2}, "text": "chiave sconosciuta", "label": "chiave sconosciuta"},
		{"data": {"name": "P", "difficulty": 3, "weight": 2, "price": -1}, "text": "price", "label": "prezzo negativo"},
		{"data": {"name": "P", "difficulty": 3, "weight": 2, "price": 2.5}, "text": "price", "label": "prezzo non intero"},
		{"data": {"name": "P", "difficulty": 3, "weight": 2, "price": "6"}, "text": "price", "label": "prezzo come stringa"},
	]
	for case: Dictionary in cases:
		var errors: Array[String] = FishData.validate_entry("p", case["data"])
		_check(errors.size() == 1 and errors[0].contains(case["text"]), "validazione: %s" % case["label"])
	_check(FishData.validate_entry("p", {"name": "P", "difficulty": 3, "weight": 2, "_nota": "x"}).is_empty(),
			"validazione: le chiavi con _ sono note")

	# from_dict non deve mai produrre valori fuori dai limiti.
	var clamped: FishData = FishData.from_dict("x", {"difficulty": 12, "weight": -3, "min_cast": 4, "price": -5})
	_check(clamped.display_name == "x" and clamped.difficulty == 5.0 and clamped.weight == 1 and clamped.min_cast == 1.0 			and clamped.price == 0,
			"from_dict riporta i valori nei limiti")


func _test_fallbacks() -> void:
	var missing: FishData = FishData.load_by_id("inesistente")
	_check(missing != null and missing.id == "inesistente", "pesce inesistente: pesce generico (WARNING atteso)")
	var game: FishingGame = FishingGame.new([] as Array[FishData])
	_check(game.get_pool().size() == 1, "nessun pesce: si gioca con un pesce generico (WARNING atteso)")

#endregion


#region Fasi del lancio

func _test_charging() -> void:
	var game: FishingGame = _game([_fish("a", 1)] as Array[FishData], 1)
	_advance(game, 0.5, false)
	_check(game.state == FishingGame.State.IDLE, "senza toccare resta in attesa")
	game.update(STEP, true)
	_check(game.state == FishingGame.State.CHARGING, "premere inizia la carica")
	_advance(game, 0.4, true)
	_check(absf(game.cast_power - 0.5) < 0.03, "dopo 0,4 s la potenza è circa 0,5 (%.3f)" % game.cast_power)
	var in_range: bool = true
	var reached_top: bool = false
	for i: int in 240:
		game.update(STEP, true)
		in_range = in_range and game.cast_power >= 0.0 and game.cast_power <= 1.0
		reached_top = reached_top or game.cast_power > 0.97
	_check(in_range and reached_top, "la potenza oscilla tra 0 e 1")
	var power: float = game.cast_power
	game.update(STEP, false)
	_check(game.state == FishingGame.State.WAITING and game.cast_distance == power, "rilasciare lancia con la potenza raggiunta")
	_check(game.hooked_fish == null, "il pesce resta segreto finché non abbocca")


func _test_early_tap() -> void:
	var game: FishingGame = _game([_fish("a", 1)] as Array[FishData], 2)
	var results: Array[Dictionary] = []
	game.finished.connect(func(result: Dictionary) -> void: results.append(result))
	_cast(game)
	_advance(game, 0.5, false)
	game.update(STEP, true)
	_check(game.state == FishingGame.State.ESCAPED, "toccare prima che abbocchi fa scappare il pesce")
	_check(results.size() == 1 and results[0]["reason"] == FishingGame.REASON_EARLY and results[0]["fish_id"] == "",
			"risultato 'early' senza rivelare il pesce")


func _test_missed_bite() -> void:
	var game: FishingGame = _game([_fish("a", 1)] as Array[FishData], 3)
	_cast(game)
	var waited: float = 0.0
	while game.state == FishingGame.State.WAITING and waited < 10.0:
		game.update(STEP, false)
		waited += STEP
	_check(game.state == FishingGame.State.BITE, "il pesce abbocca da solo")
	_check(waited >= FishingGame.MIN_WAIT - STEP and waited <= FishingGame.MAX_WAIT + STEP,
			"attesa tra %s e %s s (%.2f)" % [FishingGame.MIN_WAIT, FishingGame.MAX_WAIT, waited])
	_check(is_equal_approx(game.bite_time_left, FishingGame.BITE_WINDOW_EASY), "pesce facile: finestra di %s s" % FishingGame.BITE_WINDOW_EASY)
	_advance(game, FishingGame.BITE_WINDOW_EASY + 0.05, false)
	_check(game.state == FishingGame.State.ESCAPED and game.last_result["reason"] == FishingGame.REASON_MISSED_BITE
			and game.last_result["fish_id"] == "a", "non ferrare in tempo: scappa, ma si sa che pesce era")

	var hard: FishingGame = _game([_fish("b", 5)] as Array[FishData], 3)
	_cast(hard)
	_advance_until(hard, FishingGame.State.BITE, 10.0)
	_check(is_equal_approx(hard.bite_time_left, FishingGame.BITE_WINDOW_HARD), "pesce difficile: finestra di %s s" % FishingGame.BITE_WINDOW_HARD)

	# Tenere premuto dal lancio in poi non conta come tocco: serve un tocco nuovo.
	var held: FishingGame = _game([_fish("c", 1)] as Array[FishData], 4)
	held.update(STEP, true)
	_advance(held, 0.3, true)
	held.update(STEP, false)
	held.update(STEP, false)
	_check(held.state == FishingGame.State.WAITING, "dopo il rilascio il galleggiante è in acqua")


func _test_hook() -> void:
	var fish: FishData = _fish("a", 3)
	var game: FishingGame = _game([fish] as Array[FishData], 5)
	var hooked: Array[FishData] = []
	game.fish_hooked.connect(func(f: FishData) -> void: hooked.append(f))
	_cast(game)
	_advance_until(game, FishingGame.State.BITE, 10.0)
	game.update(STEP, true)
	_check(game.state == FishingGame.State.REELING, "toccare quando abbocca inizia il recupero")
	_check(hooked.size() == 1 and hooked[0] == fish and game.hooked_fish == fish, "segnale fish_hooked con il pesce giusto")
	_check(game.is_fish_in_zone(), "il recupero parte con il pesce dentro la zona")
	_check(is_equal_approx(game.zone_size, lerpf(FishingGame.ZONE_SIZE_EASY, FishingGame.ZONE_SIZE_HARD, 0.5)),
			"difficoltà 3: zona a metà tra facile e difficile")
	_check(game.progress >= FishingGame.START_PROGRESS - 0.01, "cattura iniziale %s" % FishingGame.START_PROGRESS)

	# La zona sale tenendo premuto, scende lasciando e resta nella barra.
	var start: float = game.zone_position
	_advance(game, 0.3, true)
	_check(game.zone_position > start, "tenendo premuto la zona sale")
	var high: float = game.zone_position
	# La zona ha inerzia: prima rallenta, poi scende.
	_advance(game, 0.8, false)
	_check(game.zone_position < high, "lasciando la zona scende")
	var inside: bool = true
	var game2: FishingGame = _game([fish] as Array[FishData], 6)
	_cast(game2)
	_advance_until(game2, FishingGame.State.BITE, 10.0)
	game2.update(STEP, true)
	for i: int in 600:
		game2.update(STEP, (i / 90) % 2 == 0)
		inside = inside and game2.zone_position >= 0.0 and game2.zone_position + game2.zone_size <= 1.0001 \
				and game2.fish_position >= 0.0 and game2.fish_position <= 1.0 \
				and game2.progress >= 0.0 and game2.progress <= 1.0
		if game2.is_finished():
			break
	_check(inside, "zona, pesce e cattura restano nei limiti")

	# Un frame lunghissimo non rompe la simulazione.
	var game3: FishingGame = _game([fish] as Array[FishData], 7)
	_cast(game3)
	_advance_until(game3, FishingGame.State.BITE, 10.0)
	game3.update(STEP, true)
	game3.update(2.0, true)
	_check(game3.zone_position >= 0.0 and game3.zone_position + game3.zone_size <= 1.0001, "un frame di 2 s resta nei limiti")


func _test_finished_and_restart() -> void:
	var game: FishingGame = _game([_fish("a", 1)] as Array[FishData], 8)
	var results: Array[Dictionary] = []
	var states: Array[int] = []
	game.finished.connect(func(result: Dictionary) -> void: results.append(result))
	game.state_changed.connect(func(new_state: FishingGame.State, _old: FishingGame.State) -> void: states.append(new_state))
	_cast(game)
	_advance_until(game, FishingGame.State.BITE, 10.0)
	game.update(STEP, true)
	var elapsed: float = 0.0
	while not game.is_finished() and elapsed < 60.0:
		game.update(STEP, _bot_presses(game))
		elapsed += STEP
	_check(game.state == FishingGame.State.CAUGHT, "pesce facile con giocatore attento: preso")
	_check(results.size() == 1 and results[0]["caught"] and results[0]["fish_id"] == "a" and results[0]["fish_name"] == "A"
			and results[0]["reel_time"] > 0.0, "risultato della cattura")
	var expected: Array[int] = [FishingGame.State.CHARGING, FishingGame.State.WAITING, FishingGame.State.BITE,
			FishingGame.State.REELING, FishingGame.State.CAUGHT]
	_check(states == expected, "fasi nell'ordine giusto")
	_advance(game, 1.0, true)
	_check(game.state == FishingGame.State.CAUGHT and results.size() == 1, "a lancio finito update() non fa nulla")

	game.restart()
	_check(game.state == FishingGame.State.IDLE and game.last_result.is_empty() and game.hooked_fish == null,
			"restart() prepara un nuovo lancio")
	game.update(STEP, true)
	_check(game.state == FishingGame.State.IDLE, "dopo restart() un dito già appoggiato non carica")
	game.update(STEP, false)
	game.update(STEP, true)
	_check(game.state == FishingGame.State.CHARGING, "un tocco nuovo dopo restart() carica il lancio")

#endregion


#region Scelta del pesce e taratura

func _test_fish_choice() -> void:
	var common: FishData = _fish("comune", 1, 9, 0.0)
	var rare: FishData = _fish("raro", 1, 1, 0.0)
	var far: FishData = _fish("lontano", 1, 5, 0.8)
	var game: FishingGame = _game([common, rare, far] as Array[FishData], 9)
	var counts: Dictionary = {"comune": 0, "raro": 0, "lontano": 0}
	for i: int in 3000:
		counts[game.choose_fish(0.1).id] += 1
	_check(counts["lontano"] == 0, "lancio corto: niente pesci del largo")
	var share: float = counts["comune"] / 3000.0
	_check(share > 0.86 and share < 0.94, "weight 9 contro 1: circa 90%% (%.1f%%)" % (share * 100.0))
	counts = {"comune": 0, "raro": 0, "lontano": 0}
	for i: int in 3000:
		counts[game.choose_fish(1.0).id] += 1
	share = counts["lontano"] / 3000.0
	_check(share > 0.28 and share < 0.39, "lancio lungo: anche il pesce del largo, circa 1/3 (%.1f%%)" % (share * 100.0))
	var exact_hit: bool = false
	for i: int in 500:
		exact_hit = exact_hit or game.choose_fish(0.8).id == "lontano"
	_check(exact_hit, "un lancio lungo esattamente min_cast trova il pesce")

	var only_far: FishingGame = _game([_fish("x", 1, 1, 0.5), _fish("y", 1, 1, 0.9)] as Array[FishData], 10)
	var always_x: bool = true
	for i: int in 200:
		always_x = always_x and only_far.choose_fish(0.1).id == "x"
	_check(always_x, "lancio troppo corto per tutti: si prende il pesce più vicino")

	# Con i dati veri: un lancio corto trova solo pesci con min_cast 0.
	var real: FishingGame = _game(FishData.load_all(), 11)
	var short_ok: bool = true
	var seen_long: Dictionary = {}
	for i: int in 2000:
		short_ok = short_ok and real.choose_fish(0.0).min_cast == 0.0
		seen_long[real.choose_fish(1.0).id] = true
	_check(short_ok, "dati veri: lancio corto, solo sardine e acciughe")
	_check(seen_long.size() == 12, "dati veri: con il lancio massimo abboccano tutti i 12 pesci")


func _test_determinism() -> void:
	var a: Dictionary = _play_cast(_fish("a", 3), 1234, "bravo")
	var b: Dictionary = _play_cast(_fish("a", 3), 1234, "bravo")
	_check(not a.is_empty() and a == b, "stesso seme, stessa partita")


## Percentuali di cattura simulate per difficoltà: un giocatore attento deve prendere
## quasi sempre i pesci facili e a volte quelli difficili; chi non preme mai non prende nulla.
func _test_balance() -> void:
	var rates: Dictionary = {}
	for difficulty: float in [1.0, 2.0, 3.0, 4.0, 5.0]:
		var caught: int = 0
		var idle_caught: int = 0
		var total_time: float = 0.0
		for i: int in SIMULATED_CASTS:
			var result: Dictionary = _play_cast(_fish("p", difficulty), 1000 + i, "bravo")
			if result.get("caught", false):
				caught += 1
				total_time += result["reel_time"]
			if _play_cast(_fish("p", difficulty), 5000 + i, "fermo").get("caught", false):
				idle_caught += 1
		rates[difficulty] = float(caught) / SIMULATED_CASTS
		print("  [info] difficoltà %d: giocatore attento %d%% (recupero medio %.1f s), fermo %d%%" % [
			difficulty, roundi(rates[difficulty] * 100.0), total_time / maxi(caught, 1),
			roundi(100.0 * idle_caught / SIMULATED_CASTS)])
		_check(idle_caught * 20 <= SIMULATED_CASTS, "difficoltà %d: senza premere si prende al massimo il 5%%" % difficulty)
	_check(rates[1.0] >= 0.95, "difficoltà 1: un giocatore attento prende quasi sempre il pesce")
	_check(rates[5.0] < rates[1.0], "la difficoltà 5 è più dura della 1")

#endregion


#region Scena

const SCENE_PATH: String = "res://scenes/minigames/fishing/FishingMinigame.tscn"


func _new_scene(params: Dictionary) -> FishingMinigame:
	var scene: FishingMinigame = (load(SCENE_PATH) as PackedScene).instantiate() as FishingMinigame
	scene.receive_params(params)
	add_child(scene)
	# Il tempo lo decide il test con step(), non i frame veri.
	scene.set_process(false)
	return scene


## Avanza la scena di [param seconds] secondi tenendo il dito appoggiato o no.
func _scene_advance(scene: FishingMinigame, seconds: float, pressed: bool) -> void:
	scene.set_touch_pressed(pressed)
	for i: int in roundi(seconds / STEP):
		scene.step(STEP)


func _visible(scene: FishingMinigame, unique_name: String) -> bool:
	return (scene.get_node("%" + unique_name) as CanvasItem).visible


func _test_scene_flow() -> void:
	var scene: FishingMinigame = _new_scene({"fish_ids": ["sardina"], "rng_seed": 3})
	await get_tree().process_frame
	var casts: Array[Dictionary] = []
	var finished: Array = []
	scene.cast_finished.connect(func(result: Dictionary) -> void: casts.append(result))
	scene.fishing_finished.connect(func(ids: Array[String]) -> void: finished.append(ids))
	var game: FishingGame = scene.get_game()
	_check(game.get_pool().size() == 1 and game.get_pool()[0].id == "sardina", "scena: fish_ids limita i pesci")
	_check(scene.get_background_texture() != null, "scena: sfondo predefinito della spiaggia")
	_check(_visible(scene, "StopButton") and not _visible(scene, "ResultPanel") and not _visible(scene, "ReelPanel"),
			"scena: all'inizio solo il messaggio e \"Basta così\"")

	_scene_advance(scene, 0.4, true)
	_check(game.state == FishingGame.State.CHARGING and _visible(scene, "PowerBox")
			and not _visible(scene, "StopButton"), "scena: tenendo premuto compare la barra della potenza")
	_check(absf((scene.get_node("%PowerBar") as ProgressBar).value - game.cast_power) < 0.001, "scena: la barra mostra la potenza")
	_scene_advance(scene, STEP, false)
	_check(game.state == FishingGame.State.WAITING and _visible(scene, "Float") and not _visible(scene, "PowerBox"),
			"scena: rilasciando compare il galleggiante")
	var float_node: Control = scene.get_node("%Float")
	var water: Control = scene.get_node("%Water")
	var float_center: Vector2 = float_node.position + float_node.size * float_node.scale / 2.0
	_check(Rect2(Vector2.ZERO, water.size).has_point(float_center), "scena: il galleggiante è dentro lo schermo")

	var waited: float = 0.0
	while game.state == FishingGame.State.WAITING and waited < 10.0:
		_scene_advance(scene, STEP, false)
		waited += STEP
	_check(game.state == FishingGame.State.BITE and _visible(scene, "BiteLabel"), "scena: quando abbocca compare \"!\"")
	_scene_advance(scene, STEP, true)
	_check(game.state == FishingGame.State.REELING and _visible(scene, "ReelPanel") and not _visible(scene, "BiteLabel"),
			"scena: toccando parte il recupero con la barra")
	await get_tree().process_frame
	var icon: TextureRect = scene.get_node("%FishIcon")
	_check(icon.texture != null and icon.modulate == FishingMinigame.COLOR_SILHOUETTE,
			"scena: sulla barra il pesce si vede solo come sagoma")

	var elapsed: float = 0.0
	while game.state == FishingGame.State.REELING and elapsed < 60.0:
		_scene_advance(scene, STEP, _bot_presses(game))
		elapsed += STEP
	var track: Control = scene.get_node("%Track")
	var zone: Control = scene.get_node("%Zone")
	_check(zone.position.y >= -0.5 and zone.position.y + zone.size.y <= track.size.y + 0.5, "scena: la zona resta dentro la barra")
	_check(game.state == FishingGame.State.CAUGHT and _visible(scene, "ResultPanel") and not _visible(scene, "ReelPanel"),
			"scena: a fine recupero compare il risultato")
	_check((scene.get_node("%ResultText") as Label).text == "Sardina" and (scene.get_node("%ResultFish") as TextureRect).texture != null,
			"scena: il risultato mostra nome e immagine del pesce")
	_check(casts.size() == 1 and casts[0]["caught"] and scene.get_caught_ids() == ["sardina"]
			and (scene.get_node("%CatchCountLabel") as Label).text == "Pescato: 1", "scena: cattura contata e segnale cast_finished")

	(scene.get_node("%AgainButton") as Button).pressed.emit()
	_scene_advance(scene, STEP, false)
	_check(game.state == FishingGame.State.IDLE and not _visible(scene, "ResultPanel"), "scena: \"Lancia ancora\" prepara un nuovo lancio")

	# Lancio buttato: si tocca prima che abbocchi.
	_scene_advance(scene, 0.3, true)
	_scene_advance(scene, 0.3, false)
	_scene_advance(scene, STEP, true)
	_check(game.state == FishingGame.State.ESCAPED and (scene.get_node("%ResultTitle") as Label).text == "Troppo presto!"
			and scene.get_caught_ids().size() == 1, "scena: tocco troppo presto, nessuna cattura in più")

	(scene.get_node("%StopButton") as Button).pressed.emit()
	(scene.get_node("%StopButton") as Button).pressed.emit()
	_check(finished.size() == 1 and finished[0] == ["sardina"], "scena: \"Basta così\" emette fishing_finished una volta sola")
	scene.queue_free()
	await get_tree().process_frame


func _test_scene_standalone_and_background() -> void:
	# Senza nessuno in ascolto "Basta così" ricomincia da capo.
	var scene: FishingMinigame = _new_scene({"fish_ids": ["sardina"], "rng_seed": 5})
	await get_tree().process_frame
	var game: FishingGame = scene.get_game()
	_scene_advance(scene, 0.3, true)
	_scene_advance(scene, 0.3, false)
	_scene_advance(scene, STEP, true)
	_scene_advance(scene, STEP, false)
	(scene.get_node("%StopButton") as Button).pressed.emit()
	_scene_advance(scene, STEP, false)
	_check(game.state == FishingGame.State.IDLE and scene.get_caught_ids().is_empty(), "scena da sola: \"Basta così\" ricomincia")
	scene.queue_free()

	var cases: Array[Dictionary] = [
		{"background": "#123456", "image": false, "label": "colore"},
		{"background": {"image": "res://assets/backgrounds/saletta.webp", "color": "#000000"}, "image": true, "label": "immagine e colore"},
		{"background": "res://assets/backgrounds/non_esiste.webp", "image": false, "label": "immagine mancante: resta il colore"},
	]
	for case: Dictionary in cases:
		var with_background: FishingMinigame = _new_scene({"background": case["background"]})
		await get_tree().process_frame
		_check((with_background.get_background_texture() != null) == case["image"], "scena, sfondo: %s" % case["label"])
		with_background.queue_free()
	await get_tree().process_frame

#endregion


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  [ok] ", label)
	else:
		_failures += 1
		printerr("  [FALLITO] ", label)
