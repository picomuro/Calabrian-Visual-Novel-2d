class_name MurraOpponentProfile
extends RefCounted
## MurraOpponentProfile — chi è l'avversario della Murra e come gioca.
##
## I profili stanno in res://data/murra_opponents.json:
##   {"opponents": {id: {
##       "name": "Oste",                 nome mostrato
##       "strategy": "random",           strategia dell'IA (vedi STRATEGIES)
##       "forfeit_line": "...",          frase detta quando il giocatore perde a tavolino
##       "beat_duration": 2.0,           facoltativo: secondi per scegliere (default 2)
##       "speedup": {                    facoltativo: il battito accelera a ogni mano
##           "step": 0.1,                secondi tolti a ogni mano
##           "min_beat_duration": 1.2    sotto questo non si scende
##       }
##   }}}
## Le chiavi che iniziano con "_" sono note e vengono ignorate.


const PROFILES_PATH: String = "res://data/murra_opponents.json"
## Profilo usato quando non se ne indica uno.
const DEFAULT_ID: String = "sfidante"
const DEFAULT_BEAT_DURATION: float = 2.0
## Limiti accettati nel JSON, per evitare battiti impossibili da seguire.
const MIN_BEAT_DURATION: float = 0.5
const MAX_BEAT_DURATION: float = 10.0
## Strategie conosciute. Per aggiungerne una: nuovo nome qui e in create_opponent().
const STRATEGIES: Array[String] = ["random"]
const KNOWN_KEYS: Array[String] = ["name", "strategy", "forfeit_line", "beat_duration", "speedup"]
const KNOWN_SPEEDUP_KEYS: Array[String] = ["step", "min_beat_duration"]

var id: String = ""
var display_name: String = "Avversario"
var strategy: String = "random"
var forfeit_line: String = "Se non giochi, la sfida è mia!"
var beat_duration: float = DEFAULT_BEAT_DURATION
## Secondi tolti al battito a ogni mano (0 = ritmo costante).
var speedup_step: float = 0.0
var min_beat_duration: float = DEFAULT_BEAT_DURATION


## Durata del battito per la mano numero [param hand_number] (da 1).
func beat_for_hand(hand_number: int) -> float:
	if speedup_step <= 0.0:
		return beat_duration
	var beat: float = beat_duration - speedup_step * maxi(hand_number - 1, 0)
	return maxf(beat, min_beat_duration)


func has_speedup() -> bool:
	return speedup_step > 0.0


## Nuova istanza della strategia del profilo.
func create_opponent() -> MurraOpponent:
	match strategy:
		"random":
			return MurraRandomOpponent.new()
	push_warning("MurraOpponentProfile: strategia '%s' sconosciuta, uso quella casuale." % strategy)
	return MurraRandomOpponent.new()


## Profilo [param profile_id] letto dal file. Se manca o non è valido restituisce
## un profilo predefinito (con un avviso): il minigioco non deve mai bloccarsi.
static func load_profile(profile_id: String, path: String = PROFILES_PATH) -> MurraOpponentProfile:
	var entries: Dictionary = load_entries(path)
	var entry: Variant = entries.get(profile_id)
	if not entry is Dictionary:
		push_warning("MurraOpponentProfile: avversario '%s' non trovato in %s, uso un profilo predefinito." % [
			profile_id, path])
		var fallback: MurraOpponentProfile = MurraOpponentProfile.new()
		fallback.id = profile_id
		return fallback
	var errors: Array[String] = validate_entry(profile_id, entry)
	if not errors.is_empty():
		push_warning("MurraOpponentProfile: profilo '%s' con errori (%s), uso i valori validi." % [
			profile_id, "; ".join(errors)])
	return from_dict(profile_id, entry)


## Costruisce un profilo da un dizionario; i valori mancanti o sbagliati restano predefiniti.
static func from_dict(profile_id: String, data: Dictionary) -> MurraOpponentProfile:
	var profile: MurraOpponentProfile = MurraOpponentProfile.new()
	profile.id = profile_id
	if data.get("name") is String and not str(data["name"]).is_empty():
		profile.display_name = data["name"]
	if data.get("strategy") is String and STRATEGIES.has(data["strategy"]):
		profile.strategy = data["strategy"]
	if data.get("forfeit_line") is String and not str(data["forfeit_line"]).is_empty():
		profile.forfeit_line = data["forfeit_line"]
	if _is_number(data.get("beat_duration")):
		profile.beat_duration = clampf(float(data["beat_duration"]), MIN_BEAT_DURATION, MAX_BEAT_DURATION)
	profile.min_beat_duration = profile.beat_duration
	var speedup: Variant = data.get("speedup")
	if speedup is Dictionary and _is_number(speedup.get("step")) and float(speedup["step"]) > 0.0:
		profile.speedup_step = float(speedup["step"])
		if _is_number(speedup.get("min_beat_duration")):
			profile.min_beat_duration = clampf(float(speedup["min_beat_duration"]),
					MIN_BEAT_DURATION, profile.beat_duration)
		else:
			profile.min_beat_duration = MIN_BEAT_DURATION
	return profile


## Tutti i profili del file (id -> dizionario), senza le note. {} se il file non si legge.
static func load_entries(path: String = PROFILES_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("MurraOpponentProfile: file %s inesistente." % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.get("opponents") is Dictionary:
		push_warning("MurraOpponentProfile: %s non contiene un oggetto \"opponents\"." % path)
		return {}
	var entries: Dictionary = {}
	var opponents: Dictionary = parsed["opponents"]
	for key: Variant in opponents:
		if not str(key).begins_with("_"):
			entries[str(key)] = opponents[key]
	return entries


## Errori del file dei profili ([] = tutto ok). Usato dai test.
static func validate_file(path: String = PROFILES_PATH) -> Array[String]:
	var errors: Array[String] = []
	var entries: Dictionary = load_entries(path)
	if entries.is_empty():
		errors.append("%s: nessun avversario definito" % path)
	elif not entries.has(DEFAULT_ID):
		errors.append("%s: manca l'avversario predefinito '%s'" % [path, DEFAULT_ID])
	for profile_id: String in entries:
		errors.append_array(validate_entry(profile_id, entries[profile_id]))
	return errors


## Errori di un singolo profilo ([] = valido).
static func validate_entry(profile_id: String, data: Variant) -> Array[String]:
	var errors: Array[String] = []
	var prefix: String = "avversario '%s': " % profile_id
	if not data is Dictionary:
		errors.append(prefix + "deve essere un oggetto")
		return errors
	for key: Variant in data:
		if not str(key).begins_with("_") and not KNOWN_KEYS.has(str(key)):
			errors.append(prefix + "chiave sconosciuta '%s'" % key)
	if not data.get("name") is String or str(data["name"]).strip_edges().is_empty():
		errors.append(prefix + "manca il nome ('name')")
	if not data.get("strategy") is String or not STRATEGIES.has(data["strategy"]):
		errors.append(prefix + "strategia non valida (%s); valori ammessi: %s" % [
			str(data.get("strategy")), ", ".join(STRATEGIES)])
	if not data.get("forfeit_line") is String or str(data["forfeit_line"]).strip_edges().is_empty():
		errors.append(prefix + "manca la frase di sconfitta a tavolino ('forfeit_line')")
	var beat: float = DEFAULT_BEAT_DURATION
	if data.has("beat_duration"):
		if not _is_number(data["beat_duration"]) \
				or float(data["beat_duration"]) < MIN_BEAT_DURATION or float(data["beat_duration"]) > MAX_BEAT_DURATION:
			errors.append(prefix + "beat_duration deve essere un numero tra %s e %s" % [MIN_BEAT_DURATION, MAX_BEAT_DURATION])
		else:
			beat = float(data["beat_duration"])
	if data.has("speedup"):
		var speedup: Variant = data["speedup"]
		if not speedup is Dictionary:
			errors.append(prefix + "speedup deve essere un oggetto {step, min_beat_duration}")
		else:
			for key: Variant in speedup:
				if not str(key).begins_with("_") and not KNOWN_SPEEDUP_KEYS.has(str(key)):
					errors.append(prefix + "chiave sconosciuta in speedup '%s'" % key)
			if not _is_number(speedup.get("step")) or float(speedup["step"]) <= 0.0:
				errors.append(prefix + "speedup.step deve essere un numero maggiore di 0")
			if not _is_number(speedup.get("min_beat_duration")) \
					or float(speedup["min_beat_duration"]) < MIN_BEAT_DURATION \
					or float(speedup["min_beat_duration"]) > beat:
				errors.append(prefix + "speedup.min_beat_duration deve essere un numero tra %s e beat_duration (%s)" % [
					MIN_BEAT_DURATION, beat])
	return errors


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
