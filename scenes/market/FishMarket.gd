class_name FishMarket
extends RefCounted
## FishMarket — logica del mercato del pesce (senza nodi): compravendita e battute.
##
## I dati stanno in res://data/fish_market.json:
##   "merchant": "osvaldo"        personaggio di data/characters.json che fa il mercante
##   "currency": "moneta"         oggetto dello zaino usato come denaro
##   "background": ...            facoltativo, nel formato del campo "background" dei dialoghi
##   "baits": {id: {"price": 8}}  esche in vendita (oggetti di data/items con categoria "esche")
##   "lines": {chiave: testo}     battute del mercante (vedi LINE_KEYS); {fish}, {bait},
##                                {count}, {coins} e {price} vengono sostituiti
##   "talk": [testo, ...]         frasi a caso del pulsante "Parla"
## Il prezzo di vendita di ogni pesce è il campo "price" di data/fish.json.
##
## Compra e vende modificando l'inventario di GameState: i pesci venduti escono dallo
## zaino, le monete entrano; le esche comprate entrano, le monete escono.


const MARKET_PATH: String = "res://data/fish_market.json"
const KNOWN_KEYS: Array[String] = ["merchant", "currency", "background", "baits", "lines", "talk"]
const LINE_KEYS: Array[String] = [
	"greeting", "menu", "buy_intro", "buy_done", "buy_no_money",
	"sell_intro", "sell_done", "sell_empty", "sell_full",
]
const DEFAULT_MERCHANT: String = "osvaldo"
const DEFAULT_CURRENCY: String = "moneta"

## Esiti di vendite e acquisti (campo "reason" del risultato).
const REASON_OK: String = "ok"
const REASON_NO_FISH: String = "no_fish"
const REASON_NO_MONEY: String = "no_money"
const REASON_WALLET_FULL: String = "wallet_full"
const REASON_UNKNOWN: String = "unknown"

var merchant_id: String = DEFAULT_MERCHANT
var currency_id: String = DEFAULT_CURRENCY
## Sfondo nel formato dei dialoghi (null = segnaposto della scena).
var background: Variant = null
## Esche in vendita, nell'ordine del file: id -> prezzo.
var bait_prices: Dictionary[String, int] = {}
var lines: Dictionary[String, String] = {}
var talk_lines: Array[String] = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _last_talk_index: int = -1
## Pesci di data/fish.json, nell'ordine del file.
var _fish: Array[FishData] = []


func _init(rng_seed: int = -1) -> void:
	if rng_seed >= 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()
	_fish = FishData.load_all()


## Mercato letto da [param path]. Se il file non si legge, mercato vuoto (con un errore).
static func load_from_file(path: String = MARKET_PATH, rng_seed: int = -1) -> FishMarket:
	var market: FishMarket = FishMarket.new(rng_seed)
	var data: Dictionary = _read_file(path)
	market._apply_data(data)
	return market


#region Battute

## Battuta [param key] con i segnaposto sostituiti ("" se manca).
func get_line(key: String, values: Dictionary = {}) -> String:
	var text: String = lines.get(key, "")
	return text.format(values)


## Una frase a caso del pulsante "Parla", mai la stessa due volte di fila.
func next_talk_line() -> String:
	if talk_lines.is_empty():
		return ""
	var index: int = _rng.randi_range(0, talk_lines.size() - 1)
	if talk_lines.size() > 1 and index == _last_talk_index:
		# Prende la successiva invece di ripescare: resta casuale e finisce sempre.
		index = (index + 1 + _rng.randi_range(0, talk_lines.size() - 2)) % talk_lines.size()
	_last_talk_index = index
	return talk_lines[index]

#endregion


#region Vendita dei pesci

## Monete del giocatore.
func get_coins() -> int:
	return GameState.get_item_quantity(currency_id)


## Prezzo di un pezzo di [param fish_id] (0 se il pesce non è in data/fish.json).
func get_fish_price(fish_id: String) -> int:
	var fish: FishData = _find_fish(fish_id)
	return fish.price if fish != null else 0


## Nome del pesce come in data/fish.json (l'id se manca).
func get_fish_name(fish_id: String) -> String:
	var fish: FishData = _find_fish(fish_id)
	return fish.display_name if fish != null else fish_id


## Pesci che il giocatore ha nello zaino, nell'ordine di data/fish.json.
func get_sellable_fish() -> Array[String]:
	var ids: Array[String] = []
	for fish: FishData in _fish:
		if GameState.has_item(fish.id):
			ids.append(fish.id)
	return ids


## Vende [param quantity] pezzi di [param fish_id] (meno, se le monete supererebbero il
## massimo dello zaino). Ritorna {ok, reason, count, coins, fish}: pezzi venduti e monete prese.
func sell_fish(fish_id: String, quantity: int = 1) -> Dictionary:
	var result: Dictionary = {"ok": false, "reason": REASON_OK, "count": 0, "coins": 0, "fish": get_fish_name(fish_id)}
	if _find_fish(fish_id) == null:
		result["reason"] = REASON_UNKNOWN
		return result
	var count: int = mini(quantity, GameState.get_item_quantity(fish_id))
	if count <= 0:
		result["reason"] = REASON_NO_FISH
		return result
	var price: int = get_fish_price(fish_id)
	if price > 0:
		@warning_ignore("integer_division")
		count = mini(count, (GameState.MAX_ITEM_QUANTITY - get_coins()) / price)
		if count <= 0:
			result["reason"] = REASON_WALLET_FULL
			return result
	GameState.remove_item(fish_id, count)
	if price > 0:
		GameState.add_item(currency_id, count * price)
	result["ok"] = true
	result["count"] = count
	result["coins"] = count * price
	return result

#endregion


#region Acquisto delle esche

## Esche in vendita, nell'ordine del file.
func get_bait_ids() -> Array[String]:
	var ids: Array[String] = []
	for bait_id: String in bait_prices:
		ids.append(bait_id)
	return ids


func get_bait_price(bait_id: String) -> int:
	return bait_prices.get(bait_id, 0)


func can_afford(bait_id: String) -> bool:
	return bait_prices.has(bait_id) and get_coins() >= get_bait_price(bait_id)


## Compra un'esca. Ritorna {ok, reason, bait, price}.
func buy_bait(bait_id: String) -> Dictionary:
	var result: Dictionary = {"ok": false, "reason": REASON_OK, "bait": ItemData.get_display_name(bait_id),
			"price": get_bait_price(bait_id)}
	if not bait_prices.has(bait_id):
		result["reason"] = REASON_UNKNOWN
		return result
	if not can_afford(bait_id):
		result["reason"] = REASON_NO_MONEY
		return result
	if GameState.get_item_quantity(bait_id) >= GameState.MAX_ITEM_QUANTITY:
		result["reason"] = REASON_WALLET_FULL
		return result
	var price: int = get_bait_price(bait_id)
	if price > 0:
		GameState.remove_item(currency_id, price)
	GameState.add_item(bait_id)
	result["ok"] = true
	return result

#endregion


#region Validazione

## Controlla il file del mercato. Ritorna l'elenco dei problemi (vuoto = valido).
static func validate_file(path: String = MARKET_PATH) -> Array[String]:
	var errors: Array[String] = []
	var data: Dictionary = _read_file(path)
	if data.is_empty():
		errors.append("%s non si legge o è vuoto" % path)
		return errors
	for key: Variant in data:
		if not str(key).begins_with("_") and not KNOWN_KEYS.has(str(key)):
			errors.append("chiave sconosciuta '%s'" % key)
	var merchant: String = str(data.get("merchant", ""))
	if not GameRegistry.has_character(merchant):
		errors.append("il mercante '%s' non è in data/characters.json" % merchant)
	var currency: String = str(data.get("currency", ""))
	if currency.is_empty() or not ResourceLoader.exists(ItemData.get_item_path(currency)):
		errors.append("la moneta '%s' non ha il suo file in data/items" % currency)
	if data.has("background") and not _is_valid_background(data["background"]):
		errors.append("background non valido (colore \"#rrggbb\", percorso res:// oppure {image, color})")

	var baits: Variant = data.get("baits")
	if not baits is Dictionary or (baits as Dictionary).is_empty():
		errors.append("'baits' deve essere un oggetto con almeno un'esca")
	else:
		for bait_id: Variant in baits:
			if str(bait_id).begins_with("_"):
				continue
			var prefix: String = "esca '%s': " % bait_id
			var entry: Variant = baits[bait_id]
			if not entry is Dictionary or not _is_whole_number(entry.get("price")) or int(entry["price"]) < 1:
				errors.append(prefix + "serve un prezzo intero maggiore o uguale a 1 ('price')")
			if not ResourceLoader.exists(ItemData.get_item_path(str(bait_id))):
				errors.append(prefix + "manca il file %s" % ItemData.get_item_path(str(bait_id)))
			elif ItemData.get_category(str(bait_id)) != ItemData.CATEGORY_BAIT:
				errors.append(prefix + "l'oggetto deve avere la categoria '%s'" % ItemData.CATEGORY_BAIT)

	var raw_lines: Variant = data.get("lines")
	if not raw_lines is Dictionary:
		errors.append("'lines' deve essere un oggetto")
	else:
		for key: String in LINE_KEYS:
			if not raw_lines.get(key) is String or str(raw_lines[key]).strip_edges().is_empty():
				errors.append("manca la battuta '%s' in 'lines'" % key)
		for key: Variant in raw_lines:
			if not str(key).begins_with("_") and not LINE_KEYS.has(str(key)):
				errors.append("battuta sconosciuta '%s' in 'lines'" % key)

	var talk: Variant = data.get("talk")
	if not talk is Array or (talk as Array).is_empty():
		errors.append("'talk' deve essere un elenco con almeno una frase")
	else:
		for line: Variant in talk:
			if not line is String or str(line).strip_edges().is_empty():
				errors.append("'talk' contiene una frase vuota o non di testo")
	return errors

#endregion


func _apply_data(data: Dictionary) -> void:
	merchant_id = str(data.get("merchant", DEFAULT_MERCHANT))
	currency_id = str(data.get("currency", DEFAULT_CURRENCY))
	background = data.get("background", null)
	var baits: Variant = data.get("baits", {})
	if baits is Dictionary:
		for bait_id: Variant in baits:
			var entry: Variant = baits[bait_id]
			if str(bait_id).begins_with("_") or not entry is Dictionary or not _is_whole_number(entry.get("price")):
				continue
			bait_prices[str(bait_id)] = maxi(int(entry["price"]), 0)
	var raw_lines: Variant = data.get("lines", {})
	if raw_lines is Dictionary:
		for key: Variant in raw_lines:
			if not str(key).begins_with("_"):
				lines[str(key)] = str(raw_lines[key])
	var talk: Variant = data.get("talk", [])
	if talk is Array:
		for line: Variant in talk:
			if line is String and not str(line).strip_edges().is_empty():
				talk_lines.append(line)


func _find_fish(fish_id: String) -> FishData:
	for fish: FishData in _fish:
		if fish.id == fish_id:
			return fish
	return null


static func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("FishMarket: file mancante %s." % path)
		return {}
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		push_error("FishMarket: JSON non valido in %s (riga %d)." % [path, json.get_error_line()])
		return {}
	return json.data


static func _is_whole_number(value: Variant) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and float(value) == floorf(float(value))


static func _is_valid_background(value: Variant) -> bool:
	if value is Dictionary:
		return value.has("image") or value.has("color")
	if not value is String:
		return false
	var text: String = value
	return text.begins_with("res://") or Color.html_is_valid(text)
