extends Node
## Test del minigioco della Murra (regole, sfida, IA casuale, scena), da riga di comando:
##   godot --headless --path . res://tests/murra_test.tscn
## Codice di uscita 0 = tutto ok, 1 = almeno un controllo fallito.
## Righe attese nell'output, da test di fallimento voluti:
## - un ERROR "mossa dell'avversario non valida" (strategia difettosa);
## - un WARNING "punti per vincere non validi (0)".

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
	_test_random_opponent()
	_test_simulated_matches()
	await _test_scene_secca()
	await _test_scene_three_points()

	print("MURRA TEST: %s (%d fallimenti)" % ["OK" if _failures == 0 else "FALLITO", _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _move(fingers: int, guess: int) -> Dictionary:
	return MurraRules.make_move(fingers, guess)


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
	# Murra secca: il primo punto chiude la sfida.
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


## Molte sfide complete IA contro IA: finiscono sempre e i punteggi tornano.
func _test_simulated_matches() -> void:
	var player_ai: MurraRandomOpponent = MurraRandomOpponent.new(99)
	var problems: int = 0
	var longest: int = 0
	for i: int in SIMULATED_MATCHES:
		var target: int = 1 if i % 2 == 0 else 3
		var game: MurraMatch = MurraMatch.new(target, MurraRandomOpponent.new(1000 + i))
		var hands: int = 0
		while not game.is_finished() and hands < 1000:
			if game.play_hand(player_ai.choose_move(game.get_state())).is_empty():
				problems += 1
				break
			hands += 1
		longest = maxi(longest, hands)
		var points_ok: bool = maxi(game.player_points, game.opponent_points) == target \
				and mini(game.player_points, game.opponent_points) < target
		if not game.is_finished() or not points_ok or game.history.size() != hands:
			problems += 1
	_check(problems == 0, "%d sfide simulate (secca e a 3) finite correttamente (la più lunga: %d mani)" % [
			SIMULATED_MATCHES, longest])


#region Scena

func _new_scene(params: Dictionary) -> MurraMinigame:
	var packed: PackedScene = load(SCENE_PATH)
	_check(packed != null, "scena caricabile")
	if packed == null:
		return null
	var scene: MurraMinigame = packed.instantiate()
	scene.receive_params(params)
	get_tree().root.add_child(scene)
	return scene


func _press(button: Button) -> void:
	if not button.disabled:
		button.pressed.emit()


## Sceglie dita e somma toccando i pulsanti, come farebbe il giocatore.
func _choose(scene: MurraMinigame, fingers: int, guess: int) -> bool:
	_press(scene.get_node(^"%FingersBox").get_child(fingers - 1) as Button)
	for button: Node in scene.get_node(^"%GuessBox").get_children():
		if (button as Button).text == str(guess):
			_press(button as Button)
			return true
	return false


## Attende che [param results] arrivi a [param count] elementi (al massimo [param timeout] secondi).
func _wait_results(results: Array, count: int, timeout: float = 5.0) -> bool:
	var elapsed: float = 0.0
	while results.size() < count and elapsed < timeout:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return results.size() >= count


func _test_scene_secca() -> void:
	var opponent: ScriptedOpponent = ScriptedOpponent.new([_move(3, 8)])
	var scene: MurraMinigame = _new_scene({
		"points_to_win": 1,
		"opponent": opponent,
		"opponent_name": "Oste",
		"countdown_step_duration": 0.05,
	})
	if scene == null:
		return
	await get_tree().process_frame
	var confirm: Button = scene.get_node(^"%ConfirmButton")
	var guess_box: Node = scene.get_node(^"%GuessBox")
	var finger_box: Node = scene.get_node(^"%FingersBox")
	var results: Array[Dictionary] = []
	var finished: Array = []
	scene.hand_resolved.connect(func(result: Dictionary) -> void: results.append(result))
	scene.murra_finished.connect(func(won: bool, p: int, o: int) -> void: finished.append([won, p, o]))

	_check((scene.get_node(^"%TargetLabel") as Label).text.contains("secca"), "scena: indicata la Murra secca")
	_check(opponent.received_states.size() == 1, "scena: l'avversario ha già scelto all'apertura")
	_check(confirm.disabled and (guess_box.get_child(0) as Button).disabled, "scena: senza dita niente somma né conferma")
	_check(finger_box.get_child_count() == 5 and guess_box.get_child_count() == 5, "scena: 5 pulsanti dita e 5 somme")

	_press(finger_box.get_child(3) as Button)  # 4 dita
	var texts: Array[String] = []
	for button: Node in guess_box.get_children():
		texts.append((button as Button).text)
	_check(texts == ["5", "6", "7", "8", "9"], "scena: con 4 dita si propongono solo le somme 5..9")
	_check(confirm.disabled, "scena: conferma disattivata senza somma")
	_press(guess_box.get_child(2) as Button)  # 7
	_check(not confirm.disabled, "scena: conferma attiva con dita e somma")
	_press(finger_box.get_child(0) as Button)  # 1 dito: 7 non è più valida
	_check(confirm.disabled, "scena: cambiando le dita una somma non più valida viene tolta")
	_check(_choose(scene, 4, 7), "scena: scelta 4 dita e somma 7")

	confirm.pressed.emit()
	confirm.pressed.emit()  # doppio tocco: va ignorato
	_press(finger_box.get_child(0) as Button)  # tocco durante la rivelazione: ignorato
	_check((finger_box.get_child(0) as Button).disabled, "scena: dita bloccate durante la rivelazione")
	_check(await _wait_results(results, 1), "scena: mano rivelata")
	await get_tree().create_timer(0.3).timeout
	_check(results.size() == 1, "scena: la doppia conferma non gioca due mani")
	if results.size() == 1:
		_check(results[0]["player"] == {"fingers": 4, "guess": 7} and results[0]["total"] == 7,
				"scena: giocata la mossa scelta prima dei tocchi successivi")
	_check((scene.get_node(^"%PlayerScoreLabel") as Label).text == "Tu: 1", "scena: punteggio aggiornato")
	_check((scene.get_node(^"%OpponentScoreLabel") as Label).text == "Oste: 0", "scena: nome dell'avversario")
	var continue_button: Button = scene.get_node(^"%ContinueButton")
	_check(continue_button.visible and not confirm.visible, "scena: a fine sfida compare «Continua»")
	_check((scene.get_node(^"%MessageLabel") as Label).text.contains("Hai vinto"), "scena: annunciato il vincitore")
	_check((scene.get_node(^"%OpponentHand") as TextureRect).texture != null, "scena: mano dell'avversario mostrata")
	_check(finished.is_empty(), "scena: il segnale finale aspetta «Continua»")
	continue_button.pressed.emit()
	continue_button.pressed.emit()
	_check(finished == [[true, 1, 0]], "scena: murra_finished(true, 1, 0) emesso una volta sola")
	scene.queue_free()
	await get_tree().process_frame


func _test_scene_three_points() -> void:
	# L'avversario mostra sempre 2 dita e dichiara 4 (vince se il giocatore mostra 2).
	var scene: MurraMinigame = _new_scene({
		"points_to_win": 3,
		"opponent": ScriptedOpponent.new([_move(2, 4)]),
		"countdown_step_duration": 0.0,
	})
	if scene == null:
		return
	await get_tree().process_frame
	var results: Array[Dictionary] = []
	var finished: Array = []
	scene.hand_resolved.connect(func(result: Dictionary) -> void: results.append(result))
	scene.murra_finished.connect(func(won: bool, p: int, o: int) -> void: finished.append([won, p, o]))
	var confirm: Button = scene.get_node(^"%ConfirmButton")
	var next_button: Button = scene.get_node(^"%NextButton")

	# Giocatore: punto, pari (entrambi), nulla, punto avversario x3.
	var plays: Array[Array] = [[1, 3], [2, 4], [3, 4], [2, 3], [2, 3], [2, 3]]
	for i: int in plays.size():
		_choose(scene, plays[i][0], plays[i][1])
		_press(confirm)
		await _wait_results(results, i + 1)
		if i < plays.size() - 1:
			_check(next_button.visible and not next_button.disabled, "scena a 3: «Prossima mano» dopo la mano %d" % (i + 1))
			_press(next_button)
			_press(next_button)  # doppio tocco innocuo
	_check(results.size() == 6, "scena a 3: giocate 6 mani")
	var outcomes: Array[int] = []
	for result: Dictionary in results:
		outcomes.append(result["outcome"])
	_check(outcomes == [MurraRules.Outcome.PLAYER, MurraRules.Outcome.BOTH, MurraRules.Outcome.NOBODY,
			MurraRules.Outcome.OPPONENT, MurraRules.Outcome.OPPONENT, MurraRules.Outcome.OPPONENT],
			"scena a 3: esiti attesi (punto, pari, nulla, tre punti avversari)")
	_check(not next_button.visible and confirm.disabled, "scena a 3: niente nuove mani a sfida finita")
	(scene.get_node(^"%ContinueButton") as Button).pressed.emit()
	_check(finished == [[false, 1, 3]], "scena a 3: murra_finished(false, 1, 3)")
	scene.queue_free()
	await get_tree().process_frame

#endregion


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  [ok] ", label)
	else:
		_failures += 1
		printerr("  [FALLITO] ", label)
