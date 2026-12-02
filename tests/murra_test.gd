extends Node
## Test del minigioco della Murra (regole, sfida, mani saltate, profili, IA casuale,
## scena a ritmo), da riga di comando:
##   godot --headless --path . res://tests/murra_test.tscn
## Codice di uscita 0 = tutto ok, 1 = almeno un controllo fallito.
## Righe attese nell'output, da test di fallimento voluti:
## - un ERROR "mossa dell'avversario non valida" (strategia difettosa);
## - un WARNING "punti per vincere non validi (0)";
## - un WARNING "avversario 'inesistente' non trovato".

const SCENE_PATH: String = "res://scenes/minigames/murra/MurraMinigame.tscn"
const SIMULATED_MOVES: int = 100000
const SIMULATED_MATCHES: int = 2000

var _failures: int = 0


## Avversario con mosse prestabilite (in ciclo); registra gli stati ricevuti.
class ScriptedOpponent extends MurraOpponent:
	var moves: Array[Dictionary] = []
	var received_states: Array[Dictionary] = []
	var _next: int = 0

	func _init(scripted: Array[Dictionary]) -> void:
		moves = scripted

	func choose_move(state: Dictionary) -> Dictionary:
		received_states.append(state)
		var move: Dictionary = moves[_next % moves.size()]
		_next += 1
		return move


## Strategia difettosa: dichiara una somma impossibile.
class BrokenOpponent extends MurraOpponent:
	func choose_move(_state: Dictionary) -> Dictionary:
		return {"fingers": 2, "guess": 9}


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_rules()
	_test_validation()
	_test_match_outcomes()
	_test_match_end()
	_test_match_secrecy_and_state()
	_test_match_rejections()
	_test_missed_hands()
	_test_profiles()
	_test_random_opponent()
	_test_simulated_matches()
	await _test_scene_secca()
	await _test_scene_forfeit()
	await _test_scene_three_points()
	await _test_scene_speedup()
	await _test_scene_background()

	print("MURRA TEST: %s (%d fallimenti)" % ["OK" if _failures == 0 else "FALLITO", _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _move(fingers: int, guess: int) -> Dictionary:
	return MurraRules.make_move(fingers, guess)


#region Regole e sfida

func _test_rules() -> void:
	_check(MurraRules.valid_guesses(1) == [2, 3, 4, 5, 6], "somme valide con 1 dito: 2..6")
	_check(MurraRules.valid_guesses(3) == [4, 5, 6, 7, 8], "somme valide con 3 dita: 4..8")
	_check(MurraRules.valid_guesses(5) == [6, 7, 8, 9, 10], "somme valide con 5 dita: 6..10")
	_check(MurraRules.valid_guesses(0).is_empty() and MurraRules.valid_guesses(6).is_empty(),
			"nessuna somma valida con 0 o 6 dita")
	_check(MurraRules.real_sum(_move(3, 7), _move(4, 6)) == 7, "somma reale 3 + 4 = 7")
	_check(MurraRules.real_sum(_move(1, 2), _move(1, 2)) == 2, "somma minima 2")
	_check(MurraRules.real_sum(_move(5, 10), _move(5, 10)) == 10, "somma massima 10")

	# I quattro esiti (l'esempio delle regole: A 3 dita e 7, B 4 dita e 6).
	_check(MurraRules.hand_outcome(_move(3, 7), _move(4, 6)) == MurraRules.Outcome.PLAYER, "esito: solo il giocatore indovina")
	_check(MurraRules.hand_outcome(_move(3, 6), _move(4, 7)) == MurraRules.Outcome.OPPONENT, "esito: solo l'avversario indovina")
	_check(MurraRules.hand_outcome(_move(3, 7), _move(4, 7)) == MurraRules.Outcome.BOTH, "esito: indovinano entrambi")
	_check(MurraRules.hand_outcome(_move(3, 5), _move(4, 6)) == MurraRules.Outcome.NOBODY, "esito: non indovina nessuno")


func _test_validation() -> void:
	var valid_count: int = 0
	for fingers: int in range(-2, 9):
		for guess: int in range(-2, 14):
			var expected: bool = fingers >= 1 and fingers <= 5 and guess >= fingers + 1 and guess <= fingers + 5
			if MurraRules.is_valid_move(_move(fingers, guess)) != expected:
				_check(false, "validazione di %d dita / somma %d" % [fingers, guess])
			if expected:
				valid_count += 1
	_check(valid_count == 25, "esattamente 25 mosse valide (5 dita x 5 somme)")
	_check(not MurraRules.is_valid_move(_move(0, 3)), "rifiutate 0 dita (pugno chiuso)")
	_check(not MurraRules.is_valid_move(_move(6, 8)), "rifiutate 6 dita")
	_check(not MurraRules.is_valid_move(_move(3, 9)), "rifiutata somma incoerente (3 dita, 9)")
	_check(not MurraRules.is_valid_move(_move(3, 3)), "rifiutata somma incoerente (3 dita, 3)")
	_check(not MurraRules.is_valid_move(_move(1, 1)), "rifiutata somma 1")
	_check(not MurraRules.is_valid_move(_move(5, 11)), "rifiutata somma 11")
	_check(not MurraRules.is_valid_move({"fingers": "3", "guess": 7}), "rifiutate dita come stringa")
	_check(not MurraRules.is_valid_move({"fingers": 3.0, "guess": 7}), "rifiutate dita come float")
	_check(not MurraRules.is_valid_move({"fingers": true, "guess": 2}), "rifiutate dita come bool")
	_check(not MurraRules.is_valid_move({"fingers": 3}), "rifiutata mossa senza somma")
	_check(not MurraRules.is_valid_move(null) and not MurraRules.is_valid_move([3, 7]), "rifiutate mosse che non sono dizionari")
	_check(MurraRules.move_error(_move(3, 9)).contains("tra 4 e 8"), "messaggio d'errore con l'intervallo corretto")


func _test_match_outcomes() -> void:
	var opponent: ScriptedOpponent = ScriptedOpponent.new([_move(4, 6), _move(4, 7), _move(4, 7), _move(4, 6)])
	var game: MurraMatch = MurraMatch.new(3, opponent)
	var result: Dictionary = game.play_hand(_move(3, 7))
	_check(result["outcome"] == MurraRules.Outcome.PLAYER and game.player_points == 1 and game.opponent_points == 0,
			"sfida: solo il giocatore indovina -> punto al giocatore")
	_check(result["player_guessed"] and not result["opponent_guessed"] and result["total"] == 7, "sfida: resoconto della mano")
	result = game.play_hand(_move(3, 6))
	_check(result["outcome"] == MurraRules.Outcome.OPPONENT and game.player_points == 1 and game.opponent_points == 1,
			"sfida: solo l'avversario indovina -> punto all'avversario")
	result = game.play_hand(_move(3, 7))
	_check(result["outcome"] == MurraRules.Outcome.BOTH and game.player_points == 1 and game.opponent_points == 1,
			"sfida: indovinano entrambi -> nessun punto")
	result = game.play_hand(_move(3, 5))
	_check(result["outcome"] == MurraRules.Outcome.NOBODY and game.player_points == 1 and game.opponent_points == 1,
			"sfida: non indovina nessuno -> nessun punto")
	_check(game.history.size() == 4 and not game.is_finished(), "sfida: le mani nulle non bloccano e non chiudono la sfida")
	_check(game.history[3]["hand"] == 4 and game.history[3]["player_points"] == 1, "sfida: storico numerato con i punteggi")


func _test_match_end() -> void:
	# L'avversario mostra sempre 2 dita e dichiara 6.
	var secca: MurraMatch = MurraMatch.new(1, ScriptedOpponent.new([_move(2, 6)]))
	secca.play_hand(_move(2, 5))  # somma 4: nessuno
	_check(not secca.is_finished(), "secca: dopo una mano nulla si continua")
	var last: Dictionary = secca.play_hand(_move(4, 6))  # somma 6: entrambi
	_check(not secca.is_finished() and not last["finished"], "secca: dopo un pari si continua")
	last = secca.play_hand(_move(1, 3))  # somma 3: solo il giocatore
	_check(secca.is_finished() and secca.is_player_winner() and last["finished"], "secca: il primo punto vince")
	_check(secca.play_hand(_move(1, 3)).is_empty() and secca.last_error.contains("finita"), "secca: niente mani a sfida finita")
	_check(not secca.start_hand() and secca.history.size() == 3, "secca: start_hand rifiutato a sfida finita")

	# A 3 punti vince l'avversario: la sfida finisce esattamente al terzo punto.
	var game: MurraMatch = MurraMatch.new(3, ScriptedOpponent.new([_move(2, 4)]))
	for i: int in 2:
		game.play_hand(_move(2, 5))
		_check(not game.is_finished(), "a 3: %d punti all'avversario, si continua" % (i + 1))
	game.play_hand(_move(3, 6))  # somma 5: nessuno
	_check(not game.is_finished(), "a 3: mano nulla sul 2-0")
	game.play_hand(_move(2, 5))
	_check(game.is_finished() and not game.is_player_winner() and game.opponent_points == 3 and game.player_points == 0,
			"a 3: vince l'avversario 3-0")


func _test_match_secrecy_and_state() -> void:
	var opponent: ScriptedOpponent = ScriptedOpponent.new([_move(2, 5), _move(1, 6)])
	var game: MurraMatch = MurraMatch.new(3, opponent)
	_check(game.start_hand() and opponent.received_states.size() == 1, "l'avversario sceglie all'inizio della mano")
	_check(game.start_hand() and opponent.received_states.size() == 1, "una seconda start_hand non fa cambiare la scelta")
	var state: Dictionary = opponent.received_states[0]
	_check(state["hands_played"] == 0 and (state["history"] as Array).is_empty(), "stato iniziale: storico vuoto")
	_check(not state.has("player") and not state.has("player_move"), "lo stato non contiene la mossa del giocatore")
	game.play_hand(_move(3, 5))
	game.play_hand(_move(3, 6))
	var second_state: Dictionary = opponent.received_states[1]
	_check(second_state["hands_played"] == 1 and (second_state["history"] as Array).size() == 1,
			"l'avversario riceve lo storico delle mani giocate")
	_check(second_state["history"][0]["player"] == {"fingers": 3, "guess": 5}, "lo storico contiene le mosse passate")
	# Lo stato e i resoconti sono copie: modificarli non cambia la sfida.
	second_state["history"][0]["player"]["fingers"] = 99
	(second_state["history"] as Array).clear()
	_check(game.history.size() == 2 and game.history[0]["player"]["fingers"] == 3, "lo stato passato all'IA è una copia")

	# Cambiare strategia a mano aperta fa scegliere subito il nuovo avversario.
	var other: ScriptedOpponent = ScriptedOpponent.new([_move(5, 10)])
	game.start_hand()
	game.set_opponent(other)
	_check(other.received_states.size() == 1, "set_opponent a mano aperta: il nuovo avversario sceglie subito")
	var result: Dictionary = game.play_hand(_move(5, 10))
	_check(result["opponent"] == {"fingers": 5, "guess": 10}, "set_opponent: vale la mossa del nuovo avversario")


func _test_match_rejections() -> void:
	var opponent: ScriptedOpponent = ScriptedOpponent.new([_move(2, 4)])
	var game: MurraMatch = MurraMatch.new(3, opponent)
	game.start_hand()
	_check(game.play_hand(_move(0, 3)).is_empty() and game.last_error.contains("giocatore"), "mossa del giocatore non valida rifiutata")
	_check(game.play_hand({"fingers": 2, "guess": 9}).is_empty(), "somma incoerente del giocatore rifiutata dalla logica")
	_check(game.history.is_empty() and game.player_points == 0, "una mossa rifiutata non cambia la sfida")
	_check(opponent.received_states.size() == 1, "una mossa rifiutata non fa riscegliere l'avversario")
	_check(not game.play_hand(_move(2, 4)).is_empty() and game.last_error.is_empty(), "dopo il rifiuto la mano si gioca normalmente")

	# Strategia difettosa: la mossa viene rifiutata (ERROR atteso nell'output).
	var broken: MurraMatch = MurraMatch.new(3, BrokenOpponent.new())
	_check(broken.play_hand(_move(2, 4)).is_empty() and broken.last_error.contains("avversario"),
			"mossa non valida dell'avversario rifiutata")
	_check(broken.history.is_empty(), "nessuna mano registrata con l'avversario difettoso")

	# Punti per vincere non validi (WARNING atteso nell'output).
	_check(MurraMatch.new(0).points_to_win == MurraRules.DEFAULT_POINTS_TO_WIN, "punti per vincere 0 -> 3")
	_check(MurraMatch.new().points_to_win == 3 and MurraMatch.new(1).points_to_win == 1, "punti per vincere: default 3, secca 1")


func _test_missed_hands() -> void:
	var opponent: ScriptedOpponent = ScriptedOpponent.new([_move(2, 4)])
	var game: MurraMatch = MurraMatch.new(3, opponent)
	var result: Dictionary = game.miss_hand()
	_check(result["player_missed"] and result["outcome"] == MurraRules.Outcome.MISSED, "mano saltata: esito MISSED")
	_check(result["player"].is_empty() and result["total"] == -1 and result["opponent"] == {"fingers": 2, "guess": 4},
			"mano saltata: si rivela solo la mano dell'avversario")
	_check(game.player_points == 0 and game.opponent_points == 0 and game.missed_streak == 1, "mano saltata: nessun punto, 1 di fila")
	game.miss_hand()
	_check(game.missed_streak == 2 and not game.is_finished(), "due mani saltate: si continua")
	game.play_hand(_move(2, 4))
	_check(game.missed_streak == 0, "giocare azzera le mani saltate di fila")
	var state: Dictionary = opponent.received_states.back()
	# Ultimo stato ricevuto: inizio della terza mano, dopo due mani saltate.
	_check(state["missed_streak"] == 2 and state["history"][0]["player_missed"], "l'IA vede le mani saltate nello storico")
	game.miss_hand()
	game.miss_hand()
	_check(not game.is_finished(), "due mani saltate dopo una giocata: si continua")
	result = game.miss_hand()
	_check(game.forfeited and game.is_finished() and not game.is_player_winner(), "tre mani saltate di fila: sconfitta a tavolino")
	_check(result["forfeited"] and result["finished"] and result["missed_streak"] == 3, "resoconto della sconfitta a tavolino")
	_check(game.miss_hand().is_empty() and game.play_hand(_move(2, 4)).is_empty(), "niente mani dopo la sconfitta a tavolino")

	# Si perde a tavolino anche in vantaggio.
	var ahead: MurraMatch = MurraMatch.new(3, ScriptedOpponent.new([_move(2, 6)]))
	ahead.play_hand(_move(1, 3))
	ahead.play_hand(_move(1, 3))
	for i: int in 3:
		ahead.miss_hand()
	_check(ahead.forfeited and not ahead.is_player_winner() and ahead.player_points == 2,
			"a tavolino si perde anche in vantaggio 2-0")

	# Con max_misses = 0 non si perde mai a tavolino.
	var patient: MurraMatch = MurraMatch.new(3, ScriptedOpponent.new([_move(2, 4)]), 0)
	for i: int in 10:
		patient.miss_hand()
	_check(not patient.is_finished() and patient.missed_streak == 10, "max_misses 0: nessuna sconfitta a tavolino")


func _test_profiles() -> void:
	_check(MurraOpponentProfile.validate_file().is_empty(), "data/murra_opponents.json valido: %s" %
			str(MurraOpponentProfile.validate_file()))
	var entries: Dictionary = MurraOpponentProfile.load_entries()
	_check(entries.has(MurraOpponentProfile.DEFAULT_ID), "profilo predefinito presente")
	for profile_id: String in entries:
		var profile: MurraOpponentProfile = MurraOpponentProfile.load_profile(profile_id)
		_check(profile.display_name == entries[profile_id]["name"] and profile.forfeit_line == entries[profile_id]["forfeit_line"]
				and profile.create_opponent() is MurraRandomOpponent, "profilo '%s' caricato" % profile_id)

	var fast: MurraOpponentProfile = MurraOpponentProfile.load_profile("prova_veloce")
	_check(fast.has_speedup() and is_equal_approx(fast.beat_for_hand(1), 2.0) and is_equal_approx(fast.beat_for_hand(2), 1.9),
			"ritmo crescente: 2.0 s, poi 1.9 s")
	_check(is_equal_approx(fast.beat_for_hand(9), 1.2) and is_equal_approx(fast.beat_for_hand(100), 1.2),
			"ritmo crescente: non scende sotto il minimo")
	var steady: MurraOpponentProfile = MurraOpponentProfile.load_profile("oste")
	_check(not steady.has_speedup() and is_equal_approx(steady.beat_for_hand(30), 2.0), "senza speedup il ritmo resta 2 s")

	# Avversario inesistente: profilo predefinito (WARNING atteso nell'output).
	var missing: MurraOpponentProfile = MurraOpponentProfile.load_profile("inesistente")
	_check(missing.id == "inesistente" and missing.display_name == "Avversario"
			and is_equal_approx(missing.beat_duration, 2.0), "avversario inesistente: profilo predefinito")

	var valid: Dictionary = {"name": "Prova", "strategy": "random", "forfeit_line": "Ciao"}
	_check(MurraOpponentProfile.validate_entry("v", valid).is_empty(), "validatore: profilo minimo valido")
	_check(MurraOpponentProfile.validate_entry("v", {}).size() == 3, "validatore: mancano nome, strategia e frase")
	var typo: Dictionary = valid.duplicate()
	typo["forfiet_line"] = "x"
	_check(str(MurraOpponentProfile.validate_entry("v", typo)).contains("chiave sconosciuta"), "validatore: chiave scritta male")
	var bad: Dictionary = valid.duplicate()
	bad["strategy"] = "furba"
	bad["beat_duration"] = 0.1
	_check(MurraOpponentProfile.validate_entry("v", bad).size() == 2, "validatore: strategia e battito non validi")
	var bad_speed: Dictionary = valid.duplicate()
	bad_speed["speedup"] = {"step": 0, "min_beat_duration": 3.0}
	_check(MurraOpponentProfile.validate_entry("v", bad_speed).size() == 2, "validatore: speedup non valido")
	_check(is_equal_approx(MurraOpponentProfile.from_dict("v", {"beat_duration": 0.1}).beat_duration, 0.5),
			"battito troppo corto portato al minimo")

#endregion


#region IA e simulazioni

func _test_random_opponent() -> void:
	var opponent: MurraRandomOpponent = MurraRandomOpponent.new(12345)
	var seen: Dictionary[String, int] = {}
	var invalid: int = 0
	var state: Dictionary = MurraMatch.new().get_state()
	for i: int in SIMULATED_MOVES:
		var move: Dictionary = opponent.choose_move(state)
		if not MurraRules.is_valid_move(move):
			invalid += 1
			if invalid == 1:
				printerr("  prima mossa non valida: ", move, " -> ", MurraRules.move_error(move))
		var key: String = "%d/%d" % [move.get("fingers", 0), move.get("guess", 0)]
		seen[key] = seen.get(key, 0) + 1
	_check(invalid == 0, "IA casuale: %d mosse, nessuna non valida" % SIMULATED_MOVES)
	_check(seen.size() == 25, "IA casuale: compaiono tutte le 25 mosse valide")
	var min_count: int = SIMULATED_MOVES
	for count: int in seen.values():
		min_count = mini(min_count, count)
	# Atteso circa 4000 per mossa: sotto 3000 la distribuzione sarebbe sbilanciata.
	_check(min_count > 3000, "IA casuale: distribuzione uniforme (minimo %d)" % min_count)

	var a: MurraRandomOpponent = MurraRandomOpponent.new(7)
	var b: MurraRandomOpponent = MurraRandomOpponent.new(7)
	var same: bool = true
	for i: int in 50:
		same = same and a.choose_move({}) == b.choose_move({})
	_check(same, "IA casuale: stesso seme, stesse mosse")


## Molte sfide complete IA contro IA, con mani saltate a caso: finiscono sempre e i punteggi tornano.
func _test_simulated_matches() -> void:
	var player_ai: MurraRandomOpponent = MurraRandomOpponent.new(99)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2024
	var problems: int = 0
	var longest: int = 0
	var forfeits: int = 0
	for i: int in SIMULATED_MATCHES:
		var target: int = 1 if i % 2 == 0 else 3
		var game: MurraMatch = MurraMatch.new(target, MurraRandomOpponent.new(1000 + i))
		var hands: int = 0
		while not game.is_finished() and hands < 1000:
			var result: Dictionary = game.miss_hand() if rng.randf() < 0.25 \
					else game.play_hand(player_ai.choose_move(game.get_state()))
			if result.is_empty():
				problems += 1
				break
			hands += 1
		longest = maxi(longest, hands)
		if game.forfeited:
			forfeits += 1
		var points_ok: bool = game.forfeited and game.missed_streak == 3 \
				or (maxi(game.player_points, game.opponent_points) == target \
				and mini(game.player_points, game.opponent_points) < target)
		if not game.is_finished() or not points_ok or game.history.size() != hands:
			problems += 1
	_check(problems == 0 and forfeits > 0, "%d sfide simulate finite correttamente (%d a tavolino, la più lunga: %d mani)" % [
			SIMULATED_MATCHES, forfeits, longest])

#endregion


#region Scena

## Istanzia la scena e registra i suoi segnali negli array PRIMA di aggiungerla
## all'albero: la prima mano parte già in _ready().
func _new_scene(params: Dictionary, started: Array, results: Array, finished: Array) -> MurraMinigame:
	var packed: PackedScene = load(SCENE_PATH)
	_check(packed != null, "scena caricabile")
	if packed == null:
		return null
	var scene: MurraMinigame = packed.instantiate()
	scene.receive_params(params)
	_record(scene, started, results, finished)
	get_tree().root.add_child(scene)
	return scene


func _test_profile(display_name: String, forfeit_line: String) -> MurraOpponentProfile:
	var profile: MurraOpponentProfile = MurraOpponentProfile.new()
	profile.id = "test"
	profile.display_name = display_name
	profile.forfeit_line = forfeit_line
	return profile


## Registra i segnali della scena negli array (le lambda catturano gli array per riferimento).
func _record(scene: MurraMinigame, started: Array, results: Array, finished: Array) -> void:
	scene.hand_started.connect(func(number: int, beat: float) -> void: started.append([number, beat]))
	scene.hand_resolved.connect(func(result: Dictionary) -> void: results.append(result))
	scene.murra_finished.connect(func(won: bool, p: int, o: int, forfeit: bool) -> void: finished.append([won, p, o, forfeit]))


## Sceglie dita e "dita previste dell'avversario" toccando i pulsanti.
func _select(scene: MurraMinigame, fingers: int, offset: int) -> void:
	(scene.get_node(^"%FingersBox").get_child(fingers - 1) as Button).pressed.emit()
	(scene.get_node(^"%GuessBox").get_child(offset - 1) as Button).pressed.emit()


## Attende che [param items] arrivi a [param count] elementi (al massimo [param timeout] secondi).
func _wait_size(items: Array, count: int, timeout: float = 5.0) -> bool:
	var elapsed: float = 0.0
	while items.size() < count and elapsed < timeout:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return items.size() >= count


func _button_texts(box: Node) -> Array[String]:
	var texts: Array[String] = []
	for button: Node in box.get_children():
		texts.append((button as Button).text)
	return texts


func _touch(scene: MurraMinigame, button: Button, index: int) -> void:
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = index
	touch.pressed = true
	touch.position = button.get_global_rect().get_center()
	scene._input(touch)


func _test_scene_secca() -> void:
	var opponent: ScriptedOpponent = ScriptedOpponent.new([_move(3, 8)])
	var started: Array = []
	var results: Array[Dictionary] = []
	var finished: Array = []
	var scene: MurraMinigame = _new_scene({
		"profile": _test_profile("Oste", "Frase dell'oste"),
		"points_to_win": 1,
		"opponent": opponent,
		"beat_duration": 0.6,
		"result_duration": 0.05,
	}, started, results, finished)
	if scene == null:
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var finger_box: Node = scene.get_node(^"%FingersBox")
	var guess_box: Node = scene.get_node(^"%GuessBox")

	_check((scene.get_node(^"%TargetLabel") as Label).text.contains("secca"), "scena: indicata la Murra secca")
	_check(opponent.received_states.size() == 1, "scena: l'avversario ha già scelto all'apertura")
	_check(finger_box.get_child_count() == 5 and guess_box.get_child_count() == 5, "scena: 5 pulsanti dita e 5 somme")
	_check(_button_texts(guess_box) == ["+1", "+2", "+3", "+4", "+5"], "scena: senza dita le somme sono '+n'")
	_check(not scene.has_node(^"%ConfirmButton"), "scena: niente pulsante di conferma")

	# Somma scelta prima delle dita: la previsione resta e la somma si adatta.
	(guess_box.get_child(2) as Button).pressed.emit()  # +3
	(finger_box.get_child(3) as Button).pressed.emit()  # 4 dita
	_check(_button_texts(guess_box) == ["5", "6", "7", "8", "9"], "scena: con 4 dita le somme sono 5..9")
	_check((scene.get_node(^"%PlayerGuessLabel") as Label).text == "Dichiari: 7", "scena: dichiarato 7")
	(finger_box.get_child(1) as Button).pressed.emit()  # 2 dita
	_check((scene.get_node(^"%PlayerGuessLabel") as Label).text == "Dichiari: 5", "scena: cambiando le dita la previsione resta (+3)")

	# Secondo pollice: i tocchi non convertiti in mouse sono gestiti dalla scena.
	_touch(scene, finger_box.get_child(3) as Button, 1)
	_check((finger_box.get_child(3) as Button).button_pressed and not (finger_box.get_child(1) as Button).button_pressed,
			"scena: tocco multiplo (secondo dito) sulle dita")
	_touch(scene, guess_box.get_child(4) as Button, 2)
	_touch(scene, guess_box.get_child(2) as Button, 1)
	_check((scene.get_node(^"%PlayerGuessLabel") as Label).text == "Dichiari: 7", "scena: tocco multiplo sulle somme")

	_check(await _wait_size(results, 1), "scena: allo scadere del battito la mano si rivela da sola")
	if results.size() == 1:
		_check(results[0]["player"] == {"fingers": 4, "guess": 7} and results[0]["total"] == 7
				and results[0]["outcome"] == MurraRules.Outcome.PLAYER, "scena: giocata la scelta fatta in tempo")
	_check(started.size() == 1 and is_equal_approx(started[0][1], 0.6), "scena: hand_started con la durata del battito")
	_check((scene.get_node(^"%PlayerScoreLabel") as Label).text == "Tu: 1", "scena: punteggio aggiornato")
	_check((scene.get_node(^"%OpponentScoreLabel") as Label).text == "Oste: 0", "scena: nome dal profilo")
	_check((scene.get_node(^"%PlayerShout") as Label).text == "Sette!" and (scene.get_node(^"%OpponentShout") as Label).text == "Otto!",
			"scena: grida nei fumetti")
	var continue_button: Button = scene.get_node(^"%ContinueButton")
	_check(continue_button.visible, "scena: a fine sfida compare «Continua»")
	_check((scene.get_node(^"%MessageLabel") as Label).text.contains("Hai vinto"), "scena: annunciato il vincitore")
	_check((finger_box.get_child(0) as Button).disabled, "scena: pulsanti bloccati a sfida finita")
	await get_tree().create_timer(0.2).timeout
	_check(started.size() == 1 and results.size() == 1, "scena: a sfida finita non partono altre mani")
	_check(finished.is_empty(), "scena: il segnale finale aspetta «Continua»")
	continue_button.pressed.emit()
	continue_button.pressed.emit()
	_check(finished == [[true, 1, 0, false]], "scena: murra_finished(true, 1, 0, false) emesso una volta sola")
	scene.queue_free()
	await get_tree().process_frame


func _test_scene_forfeit() -> void:
	var started: Array = []
	var results: Array[Dictionary] = []
	var finished: Array = []
	var scene: MurraMinigame = _new_scene({
		"profile": _test_profile("Capitano", "Chi non tira la mano, perde il tavolo!"),
		"points_to_win": 3,
		"opponent": ScriptedOpponent.new([_move(2, 4)]),
		"beat_duration": 0.1,
		"result_duration": 0.03,
	}, started, results, finished)
	if scene == null:
		return
	_check(await _wait_size(results, 3), "tavolino: tre mani passano da sole senza scegliere")
	await get_tree().create_timer(0.2).timeout
	_check(results.size() == 3, "tavolino: dopo la terza mano saltata la sfida si ferma")
	var all_missed: bool = true
	for result: Dictionary in results:
		all_missed = all_missed and result["player_missed"]
	_check(all_missed and results[2]["forfeited"], "tavolino: tre mani saltate, sconfitta a tavolino")
	_check((scene.get_node(^"%OpponentShout") as Label).text == "Chi non tira la mano, perde il tavolo!",
			"tavolino: l'avversario dice la sua frase")
	_check((scene.get_node(^"%MessageLabel") as Label).text.contains("tavolino"), "tavolino: messaggio di sconfitta")
	(scene.get_node(^"%ContinueButton") as Button).pressed.emit()
	_check(finished == [[false, 0, 0, true]], "tavolino: murra_finished(false, 0, 0, true)")
	scene.queue_free()
	await get_tree().process_frame


func _test_scene_three_points() -> void:
	# L'avversario mostra sempre 2 dita e dichiara 4 (vince se il giocatore mostra 2).
	var started: Array = []
	var results: Array[Dictionary] = []
	var finished: Array = []
	var scene: MurraMinigame = _new_scene({
		"profile": _test_profile("Sfidante", "..."),
		"points_to_win": 3,
		"opponent": ScriptedOpponent.new([_move(2, 4)]),
		"beat_duration": 0.25,
		"result_duration": 0.05,
	}, started, results, finished)
	if scene == null:
		return

	# [dita, dita previste dell'avversario]: punto, pari, nulla, saltata, tre punti avversari.
	var plays: Array[Array] = [[1, 2], [2, 2], [3, 1], [], [2, 1], [2, 1], [2, 1]]
	for i: int in plays.size():
		await _wait_size(started, i + 1)
		if not plays[i].is_empty():
			_select(scene, plays[i][0], plays[i][1])
		await _wait_size(results, i + 1)
	var outcomes: Array[int] = []
	for result: Dictionary in results:
		outcomes.append(result["outcome"])
	_check(outcomes == [MurraRules.Outcome.PLAYER, MurraRules.Outcome.BOTH, MurraRules.Outcome.NOBODY,
			MurraRules.Outcome.MISSED, MurraRules.Outcome.OPPONENT, MurraRules.Outcome.OPPONENT,
			MurraRules.Outcome.OPPONENT], "scena a 3: mani che si susseguono da sole con gli esiti attesi")
	await get_tree().create_timer(0.2).timeout
	_check(results.size() == 7 and started.size() == 7, "scena a 3: niente nuove mani a sfida finita")
	(scene.get_node(^"%ContinueButton") as Button).pressed.emit()
	_check(finished == [[false, 1, 3, false]], "scena a 3: murra_finished(false, 1, 3, false)")
	scene.queue_free()
	await get_tree().process_frame


func _test_scene_speedup() -> void:
	var profile: MurraOpponentProfile = _test_profile("Veloce", "Troppo lento!")
	profile.beat_duration = 0.3
	profile.speedup_step = 0.1
	profile.min_beat_duration = 0.15
	var started: Array = []
	var results: Array[Dictionary] = []
	var finished: Array = []
	var scene: MurraMinigame = _new_scene({
		"profile": profile,
		"opponent": ScriptedOpponent.new([_move(2, 4)]),
		"result_duration": 0.03,
	}, started, results, finished)
	if scene == null:
		return
	_check((scene.get_node(^"%TargetLabel") as Label).text.contains("ritmo crescente"), "ritmo crescente: indicato in alto")
	await _wait_size(results, 3)
	var beats: Array[float] = []
	for entry: Array in started:
		beats.append(entry[1])
	_check(beats.size() == 3 and is_equal_approx(beats[0], 0.3) and is_equal_approx(beats[1], 0.2)
			and is_equal_approx(beats[2], 0.15), "ritmo crescente: battiti 0.3, 0.2, 0.15 (minimo) — %s" % str(beats))
	scene.queue_free()
	await get_tree().process_frame


## Sfondo passato da chi lancia la sfida: immagine (scurita), solo colore, immagine mancante.
func _test_scene_background() -> void:
	var image_path: String = "res://assets/backgrounds/saletta.webp"
	var cases: Array[Dictionary] = [
		{"background": {"image": image_path, "color": "#123456"}, "image": true, "color": Color("#123456"), "label": "immagine e colore"},
		{"background": image_path, "image": true, "color": null, "label": "solo immagine"},
		{"background": "#204060", "image": false, "color": Color("#204060"), "label": "solo colore"},
		{"background": "res://non/esiste.webp", "image": false, "color": null, "label": "immagine mancante: resta il colore"},
		{"image": false, "color": null, "label": "nessuno sfondo: predefinito"},
	]
	for case: Dictionary in cases:
		var params: Dictionary = {"result_duration": 0.0}
		if case.has("background"):
			params["background"] = case["background"]
		var scene: MurraMinigame = _new_scene(params, [], [], [])
		if scene == null:
			return
		var has_image: bool = scene.get_background_texture() != null
		var shade_visible: bool = (scene.get_node(^"%BackgroundShade") as CanvasItem).visible
		var color_ok: bool = case["color"] == null or (scene.get_node(^"%Background") as ColorRect).color.is_equal_approx(case["color"])
		_check(has_image == case["image"] and shade_visible == case["image"] and color_ok, "sfondo: %s" % case["label"])
		scene.queue_free()
		await get_tree().process_frame

#endregion


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  [ok] ", label)
	else:
		_failures += 1
		printerr("  [FALLITO] ", label)
