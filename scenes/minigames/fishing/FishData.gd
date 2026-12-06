class_name FishData
extends RefCounted
## FishData — un pesce del minigioco di pesca.
##
## I pesci stanno in res://data/fish.json:
##   {"fish": {id: {
##       "name": "Orata",        nome mostrato
##       "difficulty": 2,        da 1 (facile) a 5 (difficilissimo): zona più piccola,
##                               pesce più veloce e meno tempo per ferrare
##       "weight": 6,            quanto è comune (intero >= 1): più alto = abbocca più spesso
##       "min_cast": 0.2,        lancio minimo (da 0 a 1) per trovarlo: i pesci rari stanno al largo
##       "image": "res://...",   facoltativo: di base assets/minigames/fishing/fish/<id>.png
##       "effects": {...},       facoltativo: effetti della cattura (formato di GameState.apply_effects)
##       "price": 6              monete che Osvaldo paga per un pezzo al mercato del pesce
##                               (intero >= 0; senza = 0, ma il test del mercato vuole un prezzo per ogni pesce)
##   }}}
## Le chiavi che iniziano con "_" sono note e vengono ignorate.
## Un'immagine mancante non è un errore: la scena mostrerà un segnaposto.


const FISH_PATH: String = "res://data/fish.json"
const IMAGES_DIR: String = "res://assets/minigames/fishing/fish/"
const MIN_DIFFICULTY: float = 1.0
const MAX_DIFFICULTY: float = 5.0
const KNOWN_KEYS: Array[String] = ["name", "difficulty", "weight", "min_cast", "image", "effects", "price"]

var id: String = ""
var display_name: String = "Pesce"
var difficulty: float = MIN_DIFFICULTY
var weight: int = 1
var min_cast: float = 0.0
var image_path: String = ""
var effects: Dictionary = {}
## Monete pagate al mercato del pesce per un pezzo (0 = non vale niente).
var price: int = 0


## Difficoltà riportata tra 0 (la più facile) e 1 (la più difficile).
func difficulty_ratio() -> float:
	return clampf((difficulty - MIN_DIFFICULTY) / (MAX_DIFFICULTY - MIN_DIFFICULTY), 0.0, 1.0)


## true se il file dell'immagine esiste.
func has_image() -> bool:
	return not image_path.is_empty() and ResourceLoader.exists(image_path)


## Immagine del pesce, o null se manca.
func load_image() -> Texture2D:
	if not has_image():
		return null
	return load(image_path) as Texture2D


## Percorso convenzionale dell'immagine di un pesce.
static func default_image_path(fish_id: String) -> String:
	return IMAGES_DIR.path_join(fish_id + ".png")


## Pesce generico, usato quando i dati mancano: il minigioco non deve mai bloccarsi.
static func placeholder() -> FishData:
	var fish: FishData = FishData.new()
	fish.id = "pesce"
	return fish


## Tutti i pesci del file, nell'ordine in cui compaiono. [] se il file non si legge.
static func load_all(path: String = FISH_PATH) -> Array[FishData]:
	var all_fish: Array[FishData] = []
	var entries: Dictionary = load_entries(path)
	for fish_id: String in entries:
		if entries[fish_id] is Dictionary:
			all_fish.append(from_dict(fish_id, entries[fish_id]))
	return all_fish


## Pesce [param fish_id] letto dal file; se manca, un pesce generico (con un avviso).
static func load_by_id(fish_id: String, path: String = FISH_PATH) -> FishData:
	var entry: Variant = load_entries(path).get(fish_id)
	if not entry is Dictionary:
		push_warning("FishData: pesce '%s' non trovato in %s, uso un pesce generico." % [fish_id, path])
		var fallback: FishData = placeholder()
		fallback.id = fish_id
		return fallback
	return from_dict(fish_id, entry)


## Costruisce un pesce da un dizionario; i valori mancanti o sbagliati restano predefiniti.
static func from_dict(fish_id: String, data: Dictionary) -> FishData:
	var fish: FishData = FishData.new()
	fish.id = fish_id
	fish.display_name = fish_id
	if data.get("name") is String and not str(data["name"]).strip_edges().is_empty():
		fish.display_name = data["name"]
	if _is_number(data.get("difficulty")):
		fish.difficulty = clampf(float(data["difficulty"]), MIN_DIFFICULTY, MAX_DIFFICULTY)
	if _is_number(data.get("weight")):
		fish.weight = maxi(int(data["weight"]), 1)
	if _is_number(data.get("min_cast")):
		fish.min_cast = clampf(float(data["min_cast"]), 0.0, 1.0)
	fish.image_path = default_image_path(fish_id)
	if data.get("image") is String and not str(data["image"]).is_empty():
		fish.image_path = data["image"]
	if data.get("effects") is Dictionary:
		fish.effects = (data["effects"] as Dictionary).duplicate(true)
	if _is_number(data.get("price")):
		fish.price = maxi(int(data["price"]), 0)
	return fish


## Tutti i pesci del file (id -> dizionario), senza le note. {} se il file non si legge.
static func load_entries(path: String = FISH_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("FishData: file %s inesistente." % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.get("fish") is Dictionary:
		push_warning("FishData: %s non contiene un oggetto \"fish\"." % path)
		return {}
	var entries: Dictionary = {}
	var all_fish: Dictionary = parsed["fish"]
	for key: Variant in all_fish:
		if not str(key).begins_with("_"):
			entries[str(key)] = all_fish[key]
	return entries


## Errori del file dei pesci ([] = tutto ok). Usato dai test.
## Gli effetti si controllano a parte con GameState.validate_effects (qui niente autoload).
static func validate_file(path: String = FISH_PATH) -> Array[String]:
	var errors: Array[String] = []
	var entries: Dictionary = load_entries(path)
	if entries.is_empty():
		errors.append("%s: nessun pesce definito" % path)
	var reachable: bool = false
	for fish_id: String in entries:
		errors.append_array(validate_entry(fish_id, entries[fish_id]))
		var entry: Variant = entries[fish_id]
		if entry is Dictionary and (not _is_number(entry.get("min_cast")) or float(entry["min_cast"]) <= 0.0):
			reachable = true
	if not entries.is_empty() and not reachable:
		errors.append("%s: serve almeno un pesce con min_cast 0, pescabile anche con un lancio corto" % path)
	return errors


## Errori di un singolo pesce ([] = valido).
static func validate_entry(fish_id: String, data: Variant) -> Array[String]:
	var errors: Array[String] = []
	var prefix: String = "pesce '%s': " % fish_id
	if not data is Dictionary:
		errors.append(prefix + "deve essere un oggetto")
		return errors
	for key: Variant in data:
		if not str(key).begins_with("_") and not KNOWN_KEYS.has(str(key)):
			errors.append(prefix + "chiave sconosciuta '%s'" % key)
	if not data.get("name") is String or str(data["name"]).strip_edges().is_empty():
		errors.append(prefix + "manca il nome ('name')")
	if not _is_number(data.get("difficulty")) \
			or float(data["difficulty"]) < MIN_DIFFICULTY or float(data["difficulty"]) > MAX_DIFFICULTY:
		errors.append(prefix + "difficulty deve essere un numero tra %d e %d" % [MIN_DIFFICULTY, MAX_DIFFICULTY])
	if not _is_number(data.get("weight")) or float(data["weight"]) < 1.0 \
			or float(data["weight"]) != floorf(float(data["weight"])):
		errors.append(prefix + "weight deve essere un numero intero maggiore o uguale a 1")
	if data.has("min_cast") and (not _is_number(data["min_cast"]) \
			or float(data["min_cast"]) < 0.0 or float(data["min_cast"]) > 1.0):
		errors.append(prefix + "min_cast deve essere un numero tra 0 e 1")
	if data.has("image") and not data["image"] is String:
		errors.append(prefix + "image deve essere un percorso (stringa)")
	if data.has("effects") and not data["effects"] is Dictionary:
		errors.append(prefix + "effects deve essere un oggetto")
	if data.has("price") and (not _is_number(data["price"]) or float(data["price"]) < 0.0 			or float(data["price"]) != floorf(float(data["price"]))):
		errors.append(prefix + "price deve essere un numero intero maggiore o uguale a 0")
	return errors


## Pesci del file la cui immagine non esiste (non sono errori). Usato dai test.
static func find_missing_images(path: String = FISH_PATH) -> Array[String]:
	var missing: Array[String] = []
	for fish: FishData in load_all(path):
		if not fish.has_image():
			missing.append("%s (%s)" % [fish.id, fish.image_path])
	return missing


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
