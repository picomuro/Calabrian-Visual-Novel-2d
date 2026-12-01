class_name MurraMinigame
extends Control
## MurraMinigame — scena autonoma del minigioco della Murra (giocatore contro IA).
##
## La logica sta in MurraMatch / MurraRules: qui si mostrano le mani e si
## raccolgono le scelte. La scena non conosce SceneManager né GameState: chi la
## ospita ascolta [signal murra_finished] e decide premi, karma, dialoghi...
##
## Parametri (receive_params, chiamato prima di _ready):
##   points_to_win: int (default 3; 1 = "Murra secca")
##   opponent: MurraOpponent (default: strategia casuale)
##   opponent_name: String (default "Avversario")
##   countdown_step_duration: float (secondi per "Uno", "Due", "Tre"; 0 = niente animazione)
## Avviata da sola (F6) usa i valori esportati, e "Continua" fa ricominciare.
##
## Fasi: SCELTA (si scelgono dita e somma) -> RIVELAZIONE (countdown, input
## bloccato) -> ESITO (pulsante "Prossima mano") oppure FINE (pulsante "Continua").


## Fine della sfida: emesso quando il giocatore tocca "Continua" sulla schermata finale.
signal murra_finished(player_won: bool, player_points: int, opponent_points: int)
## Una mano è stata rivelata (resoconto nel formato di MurraMatch.play_hand()).
signal hand_resolved(result: Dictionary)


enum Phase { CHOOSING, REVEALING, RESULT, FINISHED }

const HAND_TEXTURE_PATH: String = "res://assets/minigames/murra/hand_%d.png"
const COUNTDOWN_WORDS: Array[String] = ["Uno…", "Due…", "Tre!"]
const PREVIEW_ALPHA: float = 0.45
const COLOR_GUESSED: Color = Color(0.45, 0.92, 0.5)
const COLOR_MISSED: Color = Color(0.62, 0.6, 0.66)
const COLOR_NORMAL: Color = Color(0.96, 0.92, 0.84)
const CHOICE_BUTTON_SIZE: Vector2 = Vector2(150, 120)

@export_range(1, 99) var points_to_win: int = MurraRules.DEFAULT_POINTS_TO_WIN
@export var opponent_name: String = "Avversario"
@export_range(0.0, 2.0, 0.05) var countdown_step_duration: float = 0.45

var _match: MurraMatch
var _phase: Phase = Phase.CHOOSING
var _selected_fingers: int = 0
var _selected_guess: int = 0
## Somme mostrate sui pulsanti, nello stesso ordine di _guess_buttons.
var _guess_values: Array[int] = []
var _finger_buttons: Array[Button] = []
var _guess_buttons: Array[Button] = []
## Indice = numero di dita (l'indice 0 resta vuoto).
var _hand_textures: Array[Texture2D] = []
var _opponent: MurraOpponent = null
var _finish_emitted: bool = false

@onready var _player_score_label: Label = %PlayerScoreLabel
@onready var _opponent_score_label: Label = %OpponentScoreLabel
@onready var _target_label: Label = %TargetLabel
@onready var _player_hand: TextureRect = %PlayerHand
@onready var _opponent_hand: TextureRect = %OpponentHand
@onready var _player_guess_label: Label = %PlayerGuessLabel
@onready var _opponent_guess_label: Label = %OpponentGuessLabel
@onready var _opponent_title_label: Label = %OpponentTitleLabel
@onready var _countdown_label: Label = %CountdownLabel
@onready var _message_label: Label = %MessageLabel
@onready var _fingers_box: HBoxContainer = %FingersBox
@onready var _guess_box: HBoxContainer = %GuessBox
@onready var _confirm_button: Button = %ConfirmButton
@onready var _next_button: Button = %NextButton
@onready var _continue_button: Button = %ContinueButton


## Chiamato da SceneManager (o da chi istanzia la scena) prima di _ready().
func receive_params(params: Dictionary) -> void:
	if params.has("points_to_win"):
		var raw: Variant = params["points_to_win"]
		if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
			points_to_win = int(raw)
		else:
			push_warning("MurraMinigame: points_to_win non numerico (%s)." % str(raw))
	if params.get("opponent") is MurraOpponent:
		_opponent = params["opponent"]
	if params.has("opponent_name"):
		opponent_name = str(params["opponent_name"])
	if params.has("countdown_step_duration"):
		countdown_step_duration = maxf(float(params["countdown_step_duration"]), 0.0)


func _ready() -> void:
	_load_hand_textures()
	_build_choice_buttons()
	_confirm_button.pressed.connect(_on_confirm_pressed)
	_next_button.pressed.connect(_on_next_pressed)
	_continue_button.pressed.connect(_on_continue_pressed)
	_opponent_hand.flip_h = true  # le due mani si guardano
	_opponent_title_label.text = opponent_name
	_start_match()


## Cambia la strategia dell'avversario (anche a sfida iniziata).
func set_opponent(opponent: MurraOpponent) -> void:
	_opponent = opponent
	if _match != null:
		_match.set_opponent(opponent)


#region Flusso della sfida

func _start_match() -> void:
	_match = MurraMatch.new(points_to_win, _opponent)
	_finish_emitted = false
	_target_label.text = "Murra secca: vince il primo punto" if _match.points_to_win == 1 \
			else "Si gioca a %d punti" % _match.points_to_win
	_update_score()
	_start_hand()


func _start_hand() -> void:
	_selected_fingers = 0
	_selected_guess = 0
	_countdown_label.text = ""
	_player_guess_label.add_theme_color_override(&"font_color", COLOR_NORMAL)
	_opponent_guess_label.add_theme_color_override(&"font_color", COLOR_NORMAL)
	_opponent_hand.modulate.a = 0.0
	_opponent_guess_label.text = "Dichiara: ?"
	# L'avversario sceglie ora, prima del giocatore e senza vederne la mossa.
	if not _match.start_hand():
		_show_fatal_error()
		return
	_phase = Phase.CHOOSING
	_refresh_choice()


func _on_finger_pressed(fingers: int) -> void:
	if _phase != Phase.CHOOSING:
		return
	_selected_fingers = fingers
	if not MurraRules.valid_guesses(fingers).has(_selected_guess):
		_selected_guess = 0
	_refresh_choice()


func _on_guess_pressed(index: int) -> void:
	if _phase != Phase.CHOOSING or index >= _guess_values.size():
		return
	_selected_guess = _guess_values[index]
	_refresh_choice()


func _on_confirm_pressed() -> void:
	if _phase != Phase.CHOOSING:
		return
	var move: Dictionary = MurraRules.make_move(_selected_fingers, _selected_guess)
	if not MurraRules.is_valid_move(move):
		return
	# Da qui ogni altro tocco viene ignorato fino alla fine della rivelazione.
	_phase = Phase.REVEALING
	_refresh_choice()
	var result: Dictionary = _match.play_hand(move)
	if result.is_empty():
		push_error("MurraMinigame: mano rifiutata: " + _match.last_error)
		_phase = Phase.CHOOSING
		_refresh_choice()
		return
	await _play_countdown()
	if not is_inside_tree():
		return
	_show_result(result)


func _on_next_pressed() -> void:
	if _phase == Phase.RESULT:
		_start_hand()


func _on_continue_pressed() -> void:
	if _phase != Phase.FINISHED or _finish_emitted:
		return
	_finish_emitted = true
	_continue_button.disabled = true
	if murra_finished.get_connections().is_empty():
		# Nessuno ascolta (scena avviata da sola): si ricomincia.
		_start_match()
		return
	murra_finished.emit(_match.is_player_winner(), _match.player_points, _match.opponent_points)


## L'avversario non ha prodotto una mossa valida: non si blocca il giocatore,
## la sfida si chiude con il punteggio attuale.
func _show_fatal_error() -> void:
	_phase = Phase.FINISHED
	_message_label.text = "L'avversario non riesce a giocare. La sfida finisce qui."
	_refresh_choice()

#endregion


#region Rivelazione

func _play_countdown() -> void:
	_player_hand.modulate.a = 0.0
	_opponent_hand.modulate.a = 0.0
	_message_label.text = ""
	if countdown_step_duration <= 0.0:
		return
	for word: String in COUNTDOWN_WORDS:
		_countdown_label.text = word
		_countdown_label.pivot_offset = _countdown_label.size / 2.0
		_countdown_label.scale = Vector2(1.35, 1.35)
		var tween: Tween = create_tween()
		tween.tween_property(_countdown_label, "scale", Vector2.ONE, countdown_step_duration) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await tween.finished


func _show_result(result: Dictionary) -> void:
	var player: Dictionary = result["player"]
	var opponent: Dictionary = result["opponent"]
	_player_hand.texture = _hand_texture(player["fingers"])
	_opponent_hand.texture = _hand_texture(opponent["fingers"])
	_pop_in(_player_hand)
	_pop_in(_opponent_hand)

	_player_guess_label.text = "%s · dichiari %d" % [_fingers_text(player["fingers"]), player["guess"]]
	_opponent_guess_label.text = "%s · dichiara %d" % [_fingers_text(opponent["fingers"]), opponent["guess"]]
	_player_guess_label.add_theme_color_override(&"font_color",
			COLOR_GUESSED if result["player_guessed"] else COLOR_MISSED)
	_opponent_guess_label.add_theme_color_override(&"font_color",
			COLOR_GUESSED if result["opponent_guessed"] else COLOR_MISSED)
	_countdown_label.scale = Vector2.ONE
	_countdown_label.text = "%d + %d = %d" % [player["fingers"], opponent["fingers"], result["total"]]

	var outcome: int = result["outcome"]
	var message: String = "Nessuno ha indovinato: nessun punto."
	if outcome == MurraRules.Outcome.PLAYER:
		message = "Hai indovinato: punto per te!"
	elif outcome == MurraRules.Outcome.OPPONENT:
		message = "%s ha indovinato: punto suo." % opponent_name
	elif outcome == MurraRules.Outcome.BOTH:
		message = "Avete indovinato entrambi: nessun punto."
	_update_score()

	if _match.is_finished():
		_phase = Phase.FINISHED
		message += "\n" + ("Hai vinto la sfida!" if _match.is_player_winner() \
				else "%s vince la sfida." % opponent_name)
	else:
		_phase = Phase.RESULT
	_message_label.text = message
	_refresh_choice()
	hand_resolved.emit(result)


func _pop_in(hand: TextureRect) -> void:
	hand.modulate.a = 1.0
	if countdown_step_duration <= 0.0:
		return
	hand.pivot_offset = hand.size / 2.0
	hand.scale = Vector2(0.7, 0.7)
	var tween: Tween = create_tween()
	tween.tween_property(hand, "scale", Vector2.ONE, 0.25) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

#endregion


#region Interfaccia

func _build_choice_buttons() -> void:
	for fingers: int in range(MurraRules.MIN_FINGERS, MurraRules.MAX_FINGERS + 1):
		var button: Button = _make_choice_button(str(fingers))
		button.pressed.connect(_on_finger_pressed.bind(fingers))
		_fingers_box.add_child(button)
		_finger_buttons.append(button)
	# Le somme valide sono sempre cinque (da dita+1 a dita+5): i testi cambiano con le dita.
	for index: int in range(MurraRules.MAX_FINGERS):
		var button: Button = _make_choice_button("–")
		button.pressed.connect(_on_guess_pressed.bind(index))
		_guess_box.add_child(button)
		_guess_buttons.append(button)


func _make_choice_button(text: String) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.toggle_mode = true
	button.custom_minimum_size = CHOICE_BUTTON_SIZE
	button.focus_mode = Control.FOCUS_NONE
	return button


## Aggiorna pulsanti, anteprima della mano e suggerimento in base a fase e scelte.
func _refresh_choice() -> void:
	var choosing: bool = _phase == Phase.CHOOSING
	for index: int in _finger_buttons.size():
		var button: Button = _finger_buttons[index]
		button.disabled = not choosing
		button.set_pressed_no_signal(index + MurraRules.MIN_FINGERS == _selected_fingers)

	_guess_values = MurraRules.valid_guesses(_selected_fingers)
	for index: int in _guess_buttons.size():
		var button: Button = _guess_buttons[index]
		var has_value: bool = index < _guess_values.size()
		button.text = str(_guess_values[index]) if has_value else "–"
		button.disabled = not choosing or not has_value
		button.set_pressed_no_signal(has_value and _guess_values[index] == _selected_guess)

	var ready_to_confirm: bool = choosing and _selected_fingers > 0 and _selected_guess > 0
	_confirm_button.disabled = not ready_to_confirm
	_confirm_button.visible = _phase == Phase.CHOOSING or _phase == Phase.REVEALING
	_next_button.visible = _phase == Phase.RESULT
	_continue_button.visible = _phase == Phase.FINISHED
	_continue_button.disabled = _finish_emitted

	if not choosing:
		return
	# Anteprima semitrasparente della propria mano mentre si sceglie.
	_player_hand.scale = Vector2.ONE
	_player_hand.texture = _hand_texture(_selected_fingers)
	_player_hand.modulate.a = PREVIEW_ALPHA if _selected_fingers > 0 else 0.0
	_player_guess_label.text = "Dichiari: %s" % (str(_selected_guess) if _selected_guess > 0 else "–")
	if _selected_fingers == 0:
		_message_label.text = "Quante dita mostri?"
	elif _selected_guess == 0:
		_message_label.text = "Che somma dichiari?"
	else:
		_message_label.text = "Tocca «Gioca» quando sei pronto."


func _update_score() -> void:
	_player_score_label.text = "Tu: %d" % _match.player_points
	_opponent_score_label.text = "%s: %d" % [opponent_name, _match.opponent_points]


func _load_hand_textures() -> void:
	_hand_textures.resize(MurraRules.MAX_FINGERS + 1)
	for fingers: int in range(MurraRules.MIN_FINGERS, MurraRules.MAX_FINGERS + 1):
		var path: String = HAND_TEXTURE_PATH % fingers
		if ResourceLoader.exists(path):
			_hand_textures[fingers] = load(path) as Texture2D
		else:
			# Senza immagine la mano resta vuota: le dita si leggono comunque nel testo.
			push_warning("MurraMinigame: immagine mancante %s." % path)


func _hand_texture(fingers: int) -> Texture2D:
	if fingers < 0 or fingers >= _hand_textures.size():
		return null
	return _hand_textures[fingers]


static func _fingers_text(fingers: int) -> String:
	return "1 dito" if fingers == 1 else "%d dita" % fingers

#endregion
