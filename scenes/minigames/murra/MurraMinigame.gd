class_name MurraMinigame
extends Control
## MurraMinigame — scena autonoma del minigioco della Murra (giocatore contro IA), a ritmo.
##
## Ogni mano dura un battito ("Uno… Due… Tre…", 2 secondi di default): dita e somma
## si scelgono con due pollici (dita a sinistra, somma a destra) e si possono
## cambiare fino all'ultimo. Allo scadere le mani si rivelano da sole; l'esito resta
## a schermo per [member result_duration] e poi riparte la mano successiva.
## Chi non sceglie in tempo salta la mano; tre mani saltate di fila = sconfitta a
## tavolino, con la frase del profilo dell'avversario.
##
## La logica sta in MurraMatch / MurraRules; l'avversario (nome, strategia, frase,
## ritmo) viene da MurraOpponentProfile. La scena non conosce SceneManager né
## GameState: chi la ospita ascolta [signal murra_finished].
##
## Parametri (receive_params, chiamato prima di _ready):
##   opponent_id: String (profilo in data/murra_opponents.json, default "sfidante")
##   profile: MurraOpponentProfile (al posto di opponent_id)
##   points_to_win: int (default 3; 1 = "Murra secca")
##   opponent: MurraOpponent (sostituisce la strategia del profilo)
##   beat_duration: float (sostituisce il ritmo del profilo, senza accelerazione)
##   result_duration: float (secondi in cui resta l'esito, default 1)
##   background: sfondo della scena da cui parte la sfida, nello stesso formato dei
##     dialoghi: "#rrggbb", "res://immagine" oppure {image, color}. Senza, resta il
##     colore scuro predefinito. L'immagine viene scurita un po' per la leggibilità.
## Avviata da sola (F6) usa i valori esportati, e "Continua" fa ricominciare.


## Fine della sfida: emesso quando il giocatore tocca "Continua" sulla schermata finale.
## [param forfeited] è true se il giocatore ha perso a tavolino (mani saltate).
signal murra_finished(player_won: bool, player_points: int, opponent_points: int, forfeited: bool)
## È iniziata una mano: si ha [param beat_duration] secondi per scegliere.
signal hand_started(hand_number: int, beat_duration: float)
## Una mano è stata rivelata (resoconto nel formato di MurraMatch.play_hand()).
signal hand_resolved(result: Dictionary)


enum Phase { CHOOSING, RESULT, FINISHED }

const HAND_TEXTURE_PATH: String = "res://assets/minigames/murra/hand_%d.png"
## Parole del battito, distribuite in parti uguali sulla durata della mano.
const BEAT_WORDS: Array[String] = ["Uno…", "Due…", "Tre…"]
## Grida dei fumetti per ogni somma (si possono cambiare, ad esempio in dialetto).
const SHOUTS: Dictionary[int, String] = {
	2: "Due!", 3: "Tre!", 4: "Quattro!", 5: "Cinque!", 6: "Sei!",
	7: "Sette!", 8: "Otto!", 9: "Nove!", 10: "Dieci!",
}
const PREVIEW_ALPHA: float = 0.5
const SILHOUETTE_COLOR: Color = Color(0, 0, 0, 0.35)
const COLOR_GUESSED: Color = Color(0.45, 0.92, 0.5)
const COLOR_MISSED: Color = Color(0.62, 0.6, 0.66)
const COLOR_NORMAL: Color = Color(0.96, 0.92, 0.84)
const COLOR_LATE: Color = Color(0.95, 0.45, 0.4)
const SHAKE_STRENGTH: float = 14.0
const SHOUT_FONT_SIZE: int = 52
const SENTENCE_FONT_SIZE: int = 36
const SHORT_SHOUT_LENGTH: int = 14

@export var opponent_id: String = MurraOpponentProfile.DEFAULT_ID
@export_range(1, 99) var points_to_win: int = MurraRules.DEFAULT_POINTS_TO_WIN
@export_range(0.0, 5.0, 0.05) var result_duration: float = 1.0

var _profile: MurraOpponentProfile
var _opponent_override: MurraOpponent = null
## > 0: battito fisso al posto di quello del profilo (usato dai test).
var _beat_override: float = -1.0
## Sfondo ricevuto da receive_params (null = predefinito).
var _background: Variant = null
var _match: MurraMatch
var _phase: Phase = Phase.CHOOSING
## Dita scelte (0 = nessuna).
var _fingers: int = 0
## Dita che si prevede mostrerà l'avversario (0 = nessuna): la somma dichiarata è
## _fingers + _offset. Così cambiando le dita la previsione resta la stessa.
var _offset: int = 0
var _hand_number: int = 0
var _beat: float = MurraOpponentProfile.DEFAULT_BEAT_DURATION
var _elapsed: float = 0.0
var _beat_tick: int = -1
var _finish_emitted: bool = false
var _finger_buttons: Array[Button] = []
var _guess_buttons: Array[Button] = []
## Indice = numero di dita (l'indice 0 resta vuoto).
var _hand_textures: Array[Texture2D] = []
var _shake_tween: Tween

@onready var _player_score_label: Label = %PlayerScoreLabel
@onready var _opponent_score_label: Label = %OpponentScoreLabel
@onready var _target_label: Label = %TargetLabel
@onready var _player_hand: TextureRect = %PlayerHand
@onready var _opponent_hand: TextureRect = %OpponentHand
@onready var _player_shout: Label = %PlayerShout
@onready var _opponent_shout: Label = %OpponentShout
@onready var _player_guess_label: Label = %PlayerGuessLabel
@onready var _opponent_guess_label: Label = %OpponentGuessLabel
@onready var _countdown_label: Label = %CountdownLabel
@onready var _timer_bar: ProgressBar = %TimerBar
@onready var _message_label: Label = %MessageLabel
@onready var _fingers_box: VBoxContainer = %FingersBox
@onready var _guess_box: VBoxContainer = %GuessBox
@onready var _continue_button: Button = %ContinueButton
@onready var _table: Control = %Table
@onready var _background_color: ColorRect = %Background
@onready var _background_image: TextureRect = %BackgroundImage
@onready var _background_shade: ColorRect = %BackgroundShade


## Chiamato da SceneManager (o da chi istanzia la scena) prima di _ready().
func receive_params(params: Dictionary) -> void:
	if params.get("profile") is MurraOpponentProfile:
		_profile = params["profile"]
	if params.has("opponent_id"):
		opponent_id = str(params["opponent_id"])
	if params.has("points_to_win"):
		var raw: Variant = params["points_to_win"]
		if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
			points_to_win = int(raw)
		else:
			push_warning("MurraMinigame: points_to_win non numerico (%s)." % str(raw))
	if params.get("opponent") is MurraOpponent:
		_opponent_override = params["opponent"]
	if params.has("beat_duration"):
		_beat_override = maxf(float(params["beat_duration"]), 0.05)
	if params.has("result_duration"):
		result_duration = maxf(float(params["result_duration"]), 0.0)
	if params.has("background"):
		_background = params["background"]


func _ready() -> void:
	if _profile == null:
		_profile = MurraOpponentProfile.load_profile(opponent_id)
	_apply_background(_background)
	_load_hand_textures()
	_build_choice_buttons()
	_continue_button.pressed.connect(_on_continue_pressed)
	_opponent_hand.flip_h = true  # le due mani si guardano
	_start_match()


## Mostra lo sfondo [param background] ("#rrggbb", "res://immagine" o {image, color}).
## Un'immagine che non esiste viene ignorata e resta il colore.
func _apply_background(background: Variant) -> void:
	var image_path: String = ""
	var color_text: String = ""
	if background is Dictionary:
		image_path = str(background.get("image", ""))
		color_text = str(background.get("color", ""))
	elif background is String:
		if (background as String).begins_with("res://"):
			image_path = background
		else:
			color_text = background
	elif background != null:
		push_warning("MurraMinigame: sfondo non valido (%s)." % str(background))
	if not color_text.is_empty():
		_background_color.color = Color.from_string(color_text, _background_color.color)
	var texture: Texture2D = null
	if not image_path.is_empty() and ResourceLoader.exists(image_path):
		texture = load(image_path) as Texture2D
	_background_image.texture = texture
	_background_image.visible = texture != null
	_background_shade.visible = texture != null


## Immagine di sfondo mostrata (null = solo colore). Usato dai test.
func get_background_texture() -> Texture2D:
	return _background_image.texture if _background_image.visible else null


func _process(delta: float) -> void:
	if _phase == Phase.CHOOSING:
		_elapsed += delta
		var progress: float = clampf(_elapsed / _beat, 0.0, 1.0)
		_timer_bar.value = 1.0 - progress
		var tick: int = mini(int(progress * BEAT_WORDS.size()), BEAT_WORDS.size() - 1)
		if tick != _beat_tick:
			_beat_tick = tick
			_on_beat(tick)
		if _elapsed >= _beat:
			_resolve_hand()
	elif _phase == Phase.RESULT:
		_elapsed += delta
		if _elapsed >= result_duration:
			_start_hand()


## Godot converte in mouse solo il primo dito: i tocchi degli altri dita (due
## pollici insieme) li gestiamo qui. Selezionare due volte lo stesso valore non
## ha effetti, quindi un tocco contato due volte è innocuo.
func _input(event: InputEvent) -> void:
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	if touch == null or not touch.pressed or _phase != Phase.CHOOSING:
		return
	for index: int in _finger_buttons.size():
		if _finger_buttons[index].get_global_rect().has_point(touch.position):
			_on_finger_pressed(index + 1)
			return
	for index: int in _guess_buttons.size():
		if _guess_buttons[index].get_global_rect().has_point(touch.position):
			_on_offset_pressed(index + 1)
			return


## Cambia la strategia dell'avversario (anche a sfida iniziata).
func set_opponent(opponent: MurraOpponent) -> void:
	_opponent_override = opponent
	if _match != null:
		_match.set_opponent(opponent)


## Durata del battito della mano in corso, in secondi.
func get_beat_duration() -> float:
	return _beat


#region Flusso della sfida

func _start_match() -> void:
	var opponent: MurraOpponent = _opponent_override if _opponent_override != null else _profile.create_opponent()
	_match = MurraMatch.new(points_to_win, opponent)
	_hand_number = 0
	_finish_emitted = false
	var target: String = "Murra secca" if _match.points_to_win == 1 else "Si gioca a %d punti" % _match.points_to_win
	if _beat_override <= 0.0 and _profile.has_speedup():
		target += " · ritmo crescente"
	_target_label.text = target
	_update_score()
	_start_hand()


func _start_hand() -> void:
	# L'avversario sceglie ora, prima del giocatore e senza vederne la mossa.
	if not _match.start_hand():
		_show_fatal_error()
		return
	_hand_number += 1
	_beat = _beat_override if _beat_override > 0.0 else _profile.beat_for_hand(_hand_number)
	_elapsed = 0.0
	_beat_tick = -1
	_fingers = 0
	_offset = 0
	_phase = Phase.CHOOSING
	_timer_bar.value = 1.0
	_countdown_label.text = ""
	_player_shout.modulate.a = 0.0
	_opponent_shout.modulate.a = 0.0
	_player_guess_label.add_theme_color_override(&"font_color", COLOR_NORMAL)
	_opponent_guess_label.add_theme_color_override(&"font_color", COLOR_NORMAL)
	_opponent_guess_label.text = "Dichiara: ?"
	_set_silhouette(_opponent_hand)
	if _match.missed_streak > 0:
		_message_label.text = "Mani saltate di fila: %d su %d!" % [_match.missed_streak, _match.max_consecutive_misses]
		_message_label.add_theme_color_override(&"font_color", COLOR_LATE)
	else:
		_message_label.text = "Scegli dita e somma!" if _hand_number == 1 else ""
		_message_label.add_theme_color_override(&"font_color", COLOR_NORMAL)
	_refresh_choice()
	hand_started.emit(_hand_number, _beat)


func _on_finger_pressed(fingers: int) -> void:
	if _phase == Phase.CHOOSING:
		_fingers = fingers
	_refresh_choice()


func _on_offset_pressed(offset: int) -> void:
	if _phase == Phase.CHOOSING:
		_offset = offset
	_refresh_choice()


## Scaduto il battito: si gioca la mossa scelta, o si salta la mano se è incompleta.
func _resolve_hand() -> void:
	var result: Dictionary
	if _fingers > 0 and _offset > 0:
		result = _match.play_hand(MurraRules.make_move(_fingers, _fingers + _offset))
	else:
		result = _match.miss_hand()
	if result.is_empty():
		push_error("MurraMinigame: mano rifiutata: " + _match.last_error)
		_show_fatal_error()
		return
	_show_result(result)


func _on_continue_pressed() -> void:
	if _phase != Phase.FINISHED or _finish_emitted:
		return
	_finish_emitted = true
	_continue_button.disabled = true
	if murra_finished.get_connections().is_empty():
		# Nessuno ascolta (scena avviata da sola): si ricomincia.
		_start_match()
		return
	murra_finished.emit(_match.is_player_winner(), _match.player_points, _match.opponent_points, _match.forfeited)


## L'avversario non ha prodotto una mossa valida: non si blocca il giocatore,
## la sfida si chiude con il punteggio attuale.
func _show_fatal_error() -> void:
	_phase = Phase.FINISHED
	_message_label.text = "L'avversario non riesce a giocare. La sfida finisce qui."
	_refresh_choice()

#endregion


#region Rivelazione

## Colpo del battito: parola grande al centro e mani che "pompano" come nella Murra vera.
func _on_beat(tick: int) -> void:
	_countdown_label.text = BEAT_WORDS[tick]
	_pulse(_countdown_label, 1.3, 0.18)
	_pulse(_player_hand, 1.08, 0.15)
	_pulse(_opponent_hand, 1.08, 0.15)


func _show_result(result: Dictionary) -> void:
	_elapsed = 0.0
	_timer_bar.value = 0.0
	var opponent: Dictionary = result["opponent"]
	_reveal_hand(_opponent_hand, opponent["fingers"])
	_show_shout(_opponent_shout, SHOUTS.get(opponent["guess"], str(opponent["guess"])))
	_opponent_guess_label.text = "%s · dichiara %d" % [_fingers_text(opponent["fingers"]), opponent["guess"]]
	_opponent_guess_label.add_theme_color_override(&"font_color",
			COLOR_GUESSED if result["opponent_guessed"] else COLOR_MISSED)

	var message: String
	if result["player_missed"]:
		_player_hand.modulate.a = 0.0
		_player_guess_label.text = "Nessuna mano!"
		_player_guess_label.add_theme_color_override(&"font_color", COLOR_LATE)
		_countdown_label.text = "Tardi!"
		message = "Hai saltato la mano: nessun punto."
		_message_label.add_theme_color_override(&"font_color", COLOR_LATE)
	else:
		var player: Dictionary = result["player"]
		_reveal_hand(_player_hand, player["fingers"])
		_show_shout(_player_shout, SHOUTS.get(player["guess"], str(player["guess"])))
		_player_guess_label.text = "%s · dichiari %d" % [_fingers_text(player["fingers"]), player["guess"]]
		_player_guess_label.add_theme_color_override(&"font_color",
				COLOR_GUESSED if result["player_guessed"] else COLOR_MISSED)
		_countdown_label.text = "%d + %d = %d" % [player["fingers"], opponent["fingers"], result["total"]]
		_message_label.add_theme_color_override(&"font_color", COLOR_NORMAL)
		var outcome: int = result["outcome"]
		message = "Nessuno ha indovinato."
		if outcome == MurraRules.Outcome.PLAYER:
			message = "Punto per te!"
			_shake()
		elif outcome == MurraRules.Outcome.OPPONENT:
			message = "Punto per %s!" % _profile.display_name
			_shake()
		elif outcome == MurraRules.Outcome.BOTH:
			message = "Indovinato da entrambi: nessun punto."
	_countdown_label.scale = Vector2.ONE
	_update_score()

	if _match.is_finished():
		_phase = Phase.FINISHED
		if _match.forfeited:
			# La frase unica dell'avversario al posto del grido.
			_show_shout(_opponent_shout, _profile.forfeit_line)
			message = "%d mani saltate di fila: hai perso a tavolino." % _match.max_consecutive_misses
		else:
			message += "\n" + ("Hai vinto la sfida!" if _match.is_player_winner() \
					else "%s vince la sfida." % _profile.display_name)
	else:
		_phase = Phase.RESULT
	_message_label.text = message
	_refresh_choice()
	hand_resolved.emit(result)


func _reveal_hand(hand: TextureRect, fingers: int) -> void:
	hand.texture = _hand_texture(fingers)
	hand.modulate = Color.WHITE
	# Le mani "sbattono" sul tavolo: partono più grandi e si assestano.
	hand.pivot_offset = hand.size / 2.0
	hand.scale = Vector2(1.25, 1.25)
	var tween: Tween = create_tween()
	tween.tween_property(hand, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _show_shout(shout: Label, text: String) -> void:
	shout.text = text
	# Le grida sono brevi; una frase intera (sconfitta a tavolino) va più piccola.
	shout.add_theme_font_size_override(&"font_size",
			SHOUT_FONT_SIZE if text.length() <= SHORT_SHOUT_LENGTH else SENTENCE_FONT_SIZE)
	shout.modulate.a = 1.0
	_pulse(shout, 1.2, 0.2)


## Mano in attesa: sagoma scura che non rivela nulla.
func _set_silhouette(hand: TextureRect) -> void:
	hand.texture = _hand_texture(MurraRules.MAX_FINGERS)
	hand.modulate = SILHOUETTE_COLOR


func _pulse(control: Control, from_scale: float, duration: float) -> void:
	control.pivot_offset = control.size / 2.0
	control.scale = Vector2(from_scale, from_scale)
	var tween: Tween = create_tween()
	tween.tween_property(control, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Scossone del tavolo quando qualcuno fa punto.
func _shake() -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	for i: int in 4:
		var offset: Vector2 = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * SHAKE_STRENGTH
		_shake_tween.tween_property(_table, "position", _table.position + offset, 0.03)
	# Alla fine il contenitore rimette il tavolo al suo posto.
	var parent: Container = _table.get_parent() as Container
	if parent != null:
		_shake_tween.tween_callback(parent.queue_sort)

#endregion


#region Interfaccia

func _build_choice_buttons() -> void:
	for fingers: int in range(MurraRules.MIN_FINGERS, MurraRules.MAX_FINGERS + 1):
		var button: Button = _make_choice_button()
		button.pressed.connect(_on_finger_pressed.bind(fingers))
		_fingers_box.add_child(button)
		_finger_buttons.append(button)
	# Le somme valide sono sempre cinque (da dita+1 a dita+5): il pulsante n vuol
	# dire "l'avversario mostrerà n dita", il testo è la somma che ne risulta.
	for offset: int in range(MurraRules.MIN_FINGERS, MurraRules.MAX_FINGERS + 1):
		var button: Button = _make_choice_button()
		button.pressed.connect(_on_offset_pressed.bind(offset))
		_guess_box.add_child(button)
		_guess_buttons.append(button)


func _make_choice_button() -> Button:
	var button: Button = Button.new()
	button.toggle_mode = true
	# Scatta appena si tocca, non al rilascio: conta ogni frazione di secondo.
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 56)
	return button


## Aggiorna pulsanti, anteprima della propria mano e somma dichiarata.
func _refresh_choice() -> void:
	var finished: bool = _phase == Phase.FINISHED
	for index: int in _finger_buttons.size():
		var button: Button = _finger_buttons[index]
		button.text = str(index + 1)
		button.disabled = finished
		button.set_pressed_no_signal(index + 1 == _fingers)
	for index: int in _guess_buttons.size():
		var button: Button = _guess_buttons[index]
		var offset: int = index + 1
		button.text = str(_fingers + offset) if _fingers > 0 else "+%d" % offset
		button.disabled = finished
		button.set_pressed_no_signal(offset == _offset)
	_continue_button.visible = finished
	_continue_button.disabled = _finish_emitted

	if _phase != Phase.CHOOSING:
		return
	if _fingers > 0:
		_player_hand.texture = _hand_texture(_fingers)
		_player_hand.modulate = Color(1, 1, 1, PREVIEW_ALPHA)
	else:
		_set_silhouette(_player_hand)
	_player_guess_label.text = "Dichiari: %s" % (str(_fingers + _offset) if _fingers > 0 and _offset > 0 else "–")


func _update_score() -> void:
	_player_score_label.text = "Tu: %d" % _match.player_points
	_opponent_score_label.text = "%s: %d" % [_profile.display_name, _match.opponent_points]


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
