extends Node
## Test del mercato del pesce (dati, prezzi, vendita, acquisto delle esche, frasi a caso,
## scena), da riga di comando:
##   godot --headless --path . res://tests/fish_market_test.tscn
## Codice di uscita 0 = tutto ok, 1 = almeno un controllo fallito.
## Usa GameState ma non scrive salvataggi (salvataggio automatico disattivato).
## Riga attesa nell'output, da un test di fallimento voluto:
## - un ERROR "FishMarket: file mancante user://mercato_inesistente.json".

const BAD_MARKET_PATH: String = "user://test_mercato_rotto.json"

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveManager.autosave_enabled = false
	GameState.reset()
	_test_data()
	_test_validation()
	_test_selling()
	_test_buying()
	_test_talk()
	await _test_scene()
	await _test_inventory_section()
	GameState.reset()

	print("FISH MARKET TEST: %s (%d fallimenti)" % ["OK" if _failures == 0 else "FALLITO", _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok  ", label)
	else:
		_failures += 1
		print("  FALLITO  ", label)


## Porta le monete del giocatore a [param amount].
func _set_coins(amount: int) -> void:
	var coins: int = GameState.get_item_quantity("moneta")
	if coins > amount:
		GameState.remove_item("moneta", coins - amount)
	elif coins < amount:
		GameState.add_item("moneta", amount - coins)


func _test_data() -> void:
	var errors: Array[String] = FishMarket.validate_file()
	_check(errors.is_empty(), "data/fish_market.json valido %s" % [errors])
	var market: FishMarket = FishMarket.load_from_file()
	_check(market.merchant_id == "osvaldo" and market.currency_id == "moneta", "mercante Osvaldo, si paga in monete")
	_check(GameRegistry.has_character("osvaldo")
			and ResourceLoader.exists("res://assets/characters/osvaldo/osvaldo.png"), "Osvaldo è nel registro e ha il ritratto")

	var all_fish: Array[FishData] = FishData.load_all()
	var unpriced: Array[String] = []
	for fish: FishData in all_fish:
		if fish.price <= 0:
			unpriced.append(fish.id)
	_check(unpriced.is_empty(), "ogni pesce ha un prezzo %s" % [unpriced])
	# Un pesce più difficile non vale mai meno di uno più facile.
	var inverted: Array[String] = []
	for a: FishData in all_fish:
		for b: FishData in all_fish:
			if a.difficulty < b.difficulty and a.price > b.price:
				inverted.append("%s > %s" % [a.id, b.id])
	_check(inverted.is_empty(), "i prezzi crescono con la difficoltà %s" % [inverted])

	_check(market.get_bait_ids().size() == 3, "tre esche in vendita")
	for bait_id: String in market.get_bait_ids():
		_check(ItemData.get_category(bait_id) == ItemData.CATEGORY_BAIT and market.get_bait_price(bait_id) > 0,
				"esca '%s': oggetto della sezione Esche con un prezzo" % bait_id)
	_check(ItemData.SECTIONS.has(ItemData.CATEGORY_BAIT) and ItemData.SECTIONS[ItemData.CATEGORY_BAIT] == "Esche",
			"lo zaino ha la sezione Esche")
	_check(market.talk_lines.size() >= 10, "Osvaldo ha almeno 10 frasi")


func _test_validation() -> void:
	var bad: Dictionary = {
		"merchant": "nessuno",
		"currency": "moneta",
		"colore": "x",
		"background": 3,
		"baits": {"moneta": {"price": 2}, "esca_vermi": {"price": 0}},
		"lines": {"greeting": "Ciao", "saluto": "x"},
		"talk": ["", 4],
	}
	var file: FileAccess = FileAccess.open(BAD_MARKET_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(bad))
	file.close()
	var errors: Array[String] = FishMarket.validate_file(BAD_MARKET_PATH)
	var joined: String = "\n".join(errors)
	for expected: String in ["chiave sconosciuta 'colore'", "mercante 'nessuno'", "background non valido",
			"esca 'moneta': l'oggetto deve avere la categoria", "esca 'esca_vermi': serve un prezzo",
			"manca la battuta 'menu'", "battuta sconosciuta 'saluto'", "'talk' contiene"]:
		_check(joined.contains(expected), "validazione: segnala \"%s\"" % expected)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(BAD_MARKET_PATH))
	_check(not FishMarket.validate_file("user://mercato_inesistente.json").is_empty(),
			"validazione: file mancante (ERROR atteso)")


func _test_selling() -> void:
	GameState.reset()
	var market: FishMarket = FishMarket.load_from_file(FishMarket.MARKET_PATH, 1)
	_check(market.sell_fish("orata")["reason"] == FishMarket.REASON_NO_FISH, "vendita: senza il pesce non si vende")
	_check(market.sell_fish("moneta")["reason"] == FishMarket.REASON_UNKNOWN, "vendita: Osvaldo compra solo pesci")
	var price: int = market.get_fish_price("orata")
	GameState.add_item("orata", 3)
	var result: Dictionary = market.sell_fish("orata")
	_check(result["ok"] and result["count"] == 1 and result["coins"] == price
			and GameState.get_item_quantity("orata") == 2 and market.get_coins() == price, "vendita: un'orata")
	result = market.sell_fish("orata", 5)
	_check(result["count"] == 2 and GameState.get_item_quantity("orata") == 0 and market.get_coins() == price * 3,
			"vendita: \"tutti\" vende solo quelli che ci sono")

	GameState.add_item("tonno_rosso")
	GameState.add_item("sardina", 4)
	GameState.add_item("esca_vermi")
	_check(market.get_sellable_fish() == (["sardina", "tonno_rosso"] as Array[String]),
			"vendita: elenco dei pesci nello zaino, nell'ordine di fish.json (le esche no)")
	_set_coins(GameState.MAX_ITEM_QUANTITY - 5)
	result = market.sell_fish("tonno_rosso")
	_check(result["reason"] == FishMarket.REASON_WALLET_FULL and GameState.has_item("tonno_rosso"),
			"vendita: con il borsellino pieno il tonno resta nello zaino")
	result = market.sell_fish("sardina", 4)
	_check(result["count"] == 2 and GameState.get_item_quantity("sardina") == 2
			and market.get_coins() == GameState.MAX_ITEM_QUANTITY - 1, "vendita: si vende solo quanto entra nel borsellino")
	_check(market.get_line("sell_done", {"coins": 12, "count": 2, "fish": "Orata"}).contains("12"),
			"battute: i segnaposto vengono sostituiti")


func _test_buying() -> void:
	GameState.reset()
	var market: FishMarket = FishMarket.load_from_file()
	_check(market.buy_bait("esca_vermi")["reason"] == FishMarket.REASON_NO_MONEY and not GameState.has_item("esca_vermi"),
			"acquisto: senza monete niente esca")
	_check(market.buy_bait("moneta")["reason"] == FishMarket.REASON_UNKNOWN, "acquisto: solo le esche in vendita")
	var price: int = market.get_bait_price("esca_gamberetti")
	_set_coins(price + 1)
	var result: Dictionary = market.buy_bait("esca_gamberetti")
	_check(result["ok"] and GameState.get_item_quantity("esca_gamberetti") == 1 and market.get_coins() == 1,
			"acquisto: l'esca entra nello zaino e le monete escono")
	_check(not market.can_afford("esca_gamberetti") and market.buy_bait("esca_gamberetti")["reason"] == FishMarket.REASON_NO_MONEY,
			"acquisto: non basta una moneta")
	_set_coins(price)
	market.buy_bait("esca_gamberetti")
	_check(market.get_coins() == 0 and not GameState.has_item("moneta"), "acquisto: si possono spendere tutte le monete")


func _test_talk() -> void:
	var market: FishMarket = FishMarket.load_from_file(FishMarket.MARKET_PATH, 5)
	var same: FishMarket = FishMarket.load_from_file(FishMarket.MARKET_PATH, 5)
	var previous: String = ""
	var repeated: bool = false
	var unknown: bool = false
	var deterministic: bool = true
	var seen: Dictionary = {}
	for i: int in 200:
		var line: String = market.next_talk_line()
		repeated = repeated or line == previous
		unknown = unknown or not market.talk_lines.has(line)
		deterministic = deterministic and line == same.next_talk_line()
		seen[line] = true
		previous = line
	_check(not repeated, "Parla: mai la stessa frase due volte di fila")
	_check(not unknown and seen.size() == market.talk_lines.size(), "Parla: escono tutte le frasi, e solo quelle")
	_check(deterministic, "Parla: con lo stesso seme le stesse frasi")


func _test_scene() -> void:
	GameState.reset()
	var packed: PackedScene = load("res://scenes/market/FishMarketScene.tscn")
	var scene: FishMarketScene = packed.instantiate()
	scene.receive_params({"rng_seed": 3})
	add_child(scene)
	await get_tree().process_frame
	var market: FishMarket = scene.get_market()
	var labels: Array[String] = []
	for button: Button in scene.get_menu_buttons():
		labels.append(button.text)
	_check(labels == (["Compra", "Vendi", "Parla", "Vai via"] as Array[String]), "scena: le quattro voci %s" % [labels])
	_check(scene.get_merchant_texture() != null and (scene.get_node(^"%SpeakerLabel") as Label).text == "Osvaldo",
			"scena: ritratto e nome di Osvaldo")
	_check(scene.get_shown_text() == market.get_line("greeting"), "scena: Osvaldo saluta")
	(scene.get_node(^"%TalkButton") as Button).pressed.emit()
	_check(market.talk_lines.has(scene.get_shown_text()), "scena: Parla mostra una frase a caso")

	(scene.get_node(^"%SellButton") as Button).pressed.emit()
	_check(scene.get_mode() == FishMarketScene.MODE_SELL and scene.is_list_empty()
			and scene.get_shown_text() == market.get_line("sell_empty"), "scena: Vendi senza pesci")
	scene.back_to_menu()
	GameState.add_item("orata", 2)
	scene.open_sell()
	var buttons: Array[Button] = scene.get_row_buttons()
	_check(buttons.size() == 2 and buttons[0].text == "Vendi 1" and buttons[1].text == "Tutti (2)", "scena: righe dei pesci")
	buttons[1].pressed.emit()
	var earned: int = market.get_fish_price("orata") * 2
	_check(market.get_coins() == earned and scene.is_list_empty() and scene.get_shown_text().contains(str(earned)),
			"scena: Tutti vende le orate e Osvaldo dice quanto paga")
	_check((scene.get_node(^"%CoinsLabel") as Label).text == "Monete: %d" % earned, "scena: contatore delle monete aggiornato")

	(scene.get_node(^"%ShopBackButton") as Button).pressed.emit()
	(scene.get_node(^"%BuyButton") as Button).pressed.emit()
	buttons = scene.get_row_buttons()
	_check(scene.get_mode() == FishMarketScene.MODE_BUY and buttons.size() == market.get_bait_ids().size(),
			"scena: Compra mostra le esche")
	var first_bait: String = market.get_bait_ids()[0]
	buttons[0].pressed.emit()
	_check(GameState.get_item_quantity(first_bait) == 1 and market.get_coins() == earned - market.get_bait_price(first_bait),
			"scena: Compra mette l'esca nello zaino")
	_set_coins(0)
	scene.get_row_buttons()[0].pressed.emit()
	_check(GameState.get_item_quantity(first_bait) == 1 and scene.get_shown_text() == market.get_line("buy_no_money"),
			"scena: senza monete Osvaldo non vende")

	_check(scene.handle_back() and scene.get_mode() == FishMarketScene.MODE_MENU, "scena: indietro chiude la lista")
	_check(not scene.handle_back(), "scena: dal menu indietro decide SceneManager")
	(scene.get_node(^"%LeaveButton") as Button).pressed.emit()
	_check(scene.get_mode() == FishMarketScene.MODE_MENU and scene.get_shown_text() == market.get_line("greeting"),
			"scena: senza ascoltatori Vai via torna al saluto")
	var closed: Array[int] = [0]
	scene.market_closed.connect(func() -> void: closed[0] += 1)
	(scene.get_node(^"%LeaveButton") as Button).pressed.emit()
	_check(closed[0] == 1, "scena: Vai via emette market_closed")
	scene.queue_free()
	await get_tree().process_frame


func _test_inventory_section() -> void:
	GameState.reset()
	GameState.add_item("moneta", 3)
	GameState.add_item("sardina")
	GameState.add_item("esca_calamaro", 2)
	var bag: Node = (load("res://scenes/ui/InventoryOverlay.tscn") as PackedScene).instantiate()
	add_child(bag)
	await get_tree().process_frame
	_check(bag.call(&"get_shown_sections") == PackedStringArray(["Oggetti", "Pesci", "Esche"]),
			"zaino: le esche hanno la loro sezione, dopo i pesci")
	_check(bag.call(&"get_shown_names") == PackedStringArray(["Moneta", "Sardina", "Strisce di calamaro"]),
			"zaino: nomi delle esche")
	bag.queue_free()
	await get_tree().process_frame
