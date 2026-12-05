class_name FishingMinigame
extends Control
## FishingMinigame — scena del minigioco di pesca (un dito solo).
##
## Si tiene premuto in un punto qualsiasi dello schermo: la potenza del lancio sale e
## scende, e rilasciando si lancia il galleggiante. Quando compare "!" si tocca per
## ferrare, poi si recupera con la barra a destra: tenendo premuto la zona sale,
## lasciando scende, e il pesce va tenuto dentro la zona finché la cattura si riempie.
## Su desktop funzionano anche il clic e la barra spaziatrice.
##
## La logica sta in FishingGame, i pesci in FishData (data/fish.json). La scena non
## conosce SceneManager né GameState: chi la ospita ascolta i segnali.
##
## Parametri (receive_params, chiamato prima di _ready):
##   background: sfondo nello stesso formato dei dialoghi ("#rrggbb", "res://immagine"
##     oppure {image, color}). Senza, si usa [member default_background].
##   fish_ids: Array di id dei pesci che possono abboccare qui (senza = tutti).
##   rng_seed: int, rende ripetibile la scelta dei pesci (usato dai test).
## Avviata da sola (F6), "Basta così" fa ricominciare da capo.


## Fine di un lancio (risultato nel formato di FishingGame.last_result).
signal cast_finished(result: Dictionary)
## Il giocatore ha toccato "Basta così": [param caught_ids] sono i pesci presi, in ordine.
signal fishing_finished(caught_ids: Array[String])

const DEFAULT_BACKGROUND: String = "res://assets/backgrounds/spiaggia_pesca.webp"
## Posizione del galleggiante sulla foto, in frazioni dello schermo: un lancio corto
## cade vicino alla riva, uno lungo verso l'orizzonte (e sembra più piccolo).
const FLOAT_X: float = 0.46
const FLOAT_Y_SHORE: float = 0.7
const FLOAT_Y_HORIZON: float = 0.57
const FLOAT_SCALE_FAR: float = 0.5
const FLOAT_BOB: float = 5.0
const COLOR_ZONE_IN: Color = Color(0.45, 0.92, 0.5, 0.65)
const COLOR_ZONE_OUT: Color = Color(0.95, 0.55, 0.35, 0.55)
## Il pesce all'amo si vede solo come sagoma: chi sia si scopre a fine recupero.
const COLOR_SILHOUETTE: Color = Color(0.04, 0.08, 0.14, 0.9)
const COLOR_CAUGHT: Color = Color(0.45, 0.92, 0.5)
const COLOR_LOST: Color = Color(0.95, 0.55, 0.45)

@export_file("*.webp", "*.png", "*.jpg") var default_background: String = DEFAULT_BACKGROUND

var _background: Variant = null
var _fish_ids: Array[String] = []
var _rng_seed: int = -1
var _game: FishingGame
var _touch_down: bool = false
var _caught_ids: Array[String] = []
var _finish_emitted: bool = false
## Tempo trascorso, per l'oscillazione del galleggiante.
var _time: float = 0.0

@onready var _background_color: ColorRect = %Background
@onready var _background_image: TextureRect = %BackgroundImage
@onready var _water: Control = %Water
@onready var _float: Control = %Float
@onready var _bite_label: Label = %BiteLabel
@onready var _touch_area: Control = %TouchArea
@onready var _catch_count_label: Label = %CatchCountLabel
@onready var _message_label: Label = %MessageLabel
@onready var _stop_button: Button = %StopButton
@onready var _reel_panel: Control = %ReelPanel
@onready var _track: Control = %Track
@onready var _zone: ColorRect = %Zone
@onready var _fish_icon: TextureRect = %FishIcon
@onready var _catch_bar: ProgressBar = %CatchBar
@onready var _power_box: Control = %PowerBox
@onready var _power_bar: ProgressBar = %PowerBar
@onready var _result_panel: Control = %ResultPanel
@onready var _result_title: Label = %ResultTitle
@onready var _result_fish: TextureRect = %ResultFish
@onready var _result_text: Label = %ResultText
@onready var _again_button: Button = %AgainButton


## Chiamato da SceneManager (o da chi istanzia la scena) prima di _ready().
func receive_params(params: Dictionary) -> void:
	if params.has("background"):
		_background = params["background"]
	if params.get("fish_ids") is Array:
		_fish_ids.clear()
		for fish_id: Variant in params["fish_ids"]:
			_fish_ids.append(str(fish_id))
	if typeof(params.get("rng_seed")) == TYPE_INT:
		_rng_seed = params["rng_seed"]


func _ready() -> void:
	_apply_background(_background if _background != null else default_background)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	if _rng_seed >= 0:
		rng.seed = _rng_seed
	else:
		rng.randomize()
	_game = FishingGame.new(_build_pool(), rng)
	_game.state_changed.connect(_on_state_changed)
	_game.fish_hooked.connect(_on_fish_hooked)
	_game.finished.connect(_on_cast_finished)
	_touch_area.gui_input.connect(_on_touch_area_input)
	_again_button.pressed.connect(_on_again_pressed)
	_stop_button.pressed.connect(_on_stop_pressed)
	_update_catch_count()
	_on_state_changed(_game.state, _game.state)


func _process(delta: float) -> void:
	step(delta)


## Avanza la pesca di [param delta] secondi e aggiorna lo schermo (chiamato da _process;
## i test lo chiamano direttamente per controllare il tempo).
func step(delta: float) -> void:
	_time += delta
	_game.update(delta, is_touch_pressed())
	_refresh_view()


## true se il giocatore sta toccando lo schermo (o tiene premuto spazio/invio).
func is_touch_pressed() -> bool:
	return _touch_down or Input.is_action_pressed(&"ui_accept")


## Appoggia o solleva il dito. Usato dalla zona sensibile e dai test.
func set_touch_pressed(pressed: bool) -> void:
	_touch_down = pressed


## La logica della partita (usata dai test).
func get_game() -> FishingGame:
	return _game


## Pesci presi finora, in ordine.
func get_caught_ids() -> Array[String]:
	return _caught_ids.duplicate()


## Immagine di sfondo mostrata (null = solo colore). Usato dai test.
func get_background_texture() -> Texture2D:
	return _background_image.texture if _background_image.visible else null


func _on_touch_area_input(event: InputEvent) -> void:
	# Il tocco arriva anche come clic del mouse (emulazione di Godot): basta il clic sinistro.
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse != null and mouse.button_index == MOUSE_BUTTON_LEFT:
		set_touch_pressed(mouse.pressed)
		_touch_area.accept_event()


## Se l'app va in secondo piano col dito appoggiato, il rilascio non arriva mai.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_touch_down = false


#region Flusso

func _build_pool() -> Array[FishData]:
	var all_fish: Array[FishData] = FishData.load_all()
	if _fish_ids.is_empty():
		return all_fish
	var pool: Array[FishData] = []
	for fish: FishData in all_fish:
		if _fish_ids.has(fish.id):
			pool.append(fish)
	for fish_id: String in _fish_ids:
		if not pool.any(func(fish: FishData) -> bool: return fish.id == fish_id):
			push_warning("FishingMinigame: pesce '%s' non trovato in fish.json, ignorato." % fish_id)
	return pool


func _on_state_changed(new_state: FishingGame.State, _old_state: FishingGame.State) -> void:
	match new_state:
		FishingGame.State.IDLE:
			_message_label.text = "Tieni premuto per caricare il lancio"
		FishingGame.State.CHARGING:
			_message_label.text = "Lascia per lanciare!"
		FishingGame.State.WAITING:
			_message_label.text = "Aspetta che abbocchi…"
		FishingGame.State.BITE:
			_message_label.text = "Abbocca! Tocca!"
			_pulse(_bite_label, 1.6, 0.2)
		FishingGame.State.REELING:
			_message_label.text = "Tieni premuto per alzare la zona: tieni dentro il pesce!"
	var finished: bool = _game.is_finished()
	var idle: bool = new_state == FishingGame.State.IDLE
	_stop_button.visible = idle or finished
	_result_panel.visible = finished
	_reel_panel.visible = new_state == FishingGame.State.REELING
	_power_box.visible = new_state == FishingGame.State.CHARGING
	_float.visible = new_state in [FishingGame.State.WAITING, FishingGame.State.BITE, FishingGame.State.REELING]
	_bite_label.visible = new_state == FishingGame.State.BITE


func _on_fish_hooked(fish: FishData) -> void:
	_fish_icon.texture = fish.load_image()
	_fish_icon.modulate = COLOR_SILHOUETTE


func _on_cast_finished(result: Dictionary) -> void:
	var fish: FishData = null
	for candidate: FishData in _game.get_pool():
		if candidate.id == result["fish_id"]:
			fish = candidate
	var texture: Texture2D = fish.load_image() if fish != null else null
	_result_fish.texture = texture
	_result_fish.visible = texture != null
	# Un pesce che non si è preso resta in ombra.
	_result_fish.modulate = Color.WHITE if result["caught"] else Color(0.25, 0.3, 0.38, 0.85)
	match str(result["reason"]):
		FishingGame.REASON_CAUGHT:
			_caught_ids.append(str(result["fish_id"]))
			_result_title.text = "Preso!"
			_result_text.text = str(result["fish_name"])
			_message_label.text = "Che bella pesca!"
			_pulse(_result_fish, 1.25, 0.25)
		FishingGame.REASON_EARLY:
			_result_title.text = "Troppo presto!"
			_result_text.text = "Hai tirato prima che abboccasse."
			_message_label.text = "Aspetta il segnale \"!\" prima di toccare."
		FishingGame.REASON_MISSED_BITE:
			_result_title.text = "Troppo tardi!"
			_result_text.text = "Ti è sfuggito: %s" % result["fish_name"]
			_message_label.text = "Quando compare \"!\" tocca subito."
		_:
			_result_title.text = "Si è liberato!"
			_result_text.text = "Ti è sfuggito: %s" % result["fish_name"]
			_message_label.text = "Tieni il pesce dentro la zona verde."
	_result_title.add_theme_color_override(&"font_color", COLOR_CAUGHT if result["caught"] else COLOR_LOST)
	_update_catch_count()
	cast_finished.emit(result)


func _on_again_pressed() -> void:
	_game.restart()


func _on_stop_pressed() -> void:
	if _finish_emitted:
		return
	if fishing_finished.get_connections().is_empty():
		# Nessuno ascolta (scena avviata da sola): si ricomincia da capo.
		_caught_ids.clear()
		_update_catch_count()
		_game.restart()
		return
	_finish_emitted = true
	_stop_button.disabled = true
	fishing_finished.emit(_caught_ids.duplicate())

#endregion


#region Interfaccia

func _refresh_view() -> void:
	match _game.state:
		FishingGame.State.CHARGING:
			_power_bar.value = _game.cast_power
		FishingGame.State.WAITING, FishingGame.State.BITE, FishingGame.State.REELING:
			_place_float()
	if _game.state == FishingGame.State.REELING:
		_refresh_reel()


## Galleggiante dove è caduto il lancio: ondeggia in attesa, va sotto quando abbocca.
func _place_float() -> void:
	var distance: float = _game.cast_distance
	var float_scale: float = lerpf(1.0, FLOAT_SCALE_FAR, distance)
	var spot: Vector2 = _water.size * Vector2(FLOAT_X, lerpf(FLOAT_Y_SHORE, FLOAT_Y_HORIZON, distance))
	var offset: Vector2 = Vector2(0.0, sin(_time * 3.0) * FLOAT_BOB * float_scale)
	if _game.state == FishingGame.State.BITE:
		offset = Vector2(randf_range(-4.0, 4.0), 14.0 * float_scale)
	elif _game.state == FishingGame.State.REELING:
		offset = Vector2(sin(_time * 17.0) * 6.0, 8.0) * float_scale
	_float.scale = Vector2(float_scale, float_scale)
	_float.position = spot + offset - _float.size * float_scale / 2.0
	_bite_label.position = spot - Vector2(_bite_label.size.x / 2.0, _bite_label.size.y + 30.0 * float_scale)


## Zona e pesce sulla barra: 0 è il fondo della barra, 1 la cima.
func _refresh_reel() -> void:
	var height: float = _track.size.y
	var width: float = _track.size.x
	_zone.position = Vector2(0.0, height * (1.0 - _game.zone_position - _game.zone_size))
	_zone.size = Vector2(width, height * _game.zone_size)
	_zone.color = COLOR_ZONE_IN if _game.is_fish_in_zone() else COLOR_ZONE_OUT
	_fish_icon.size = Vector2(width, minf(width * 0.6, height * 0.12))
	_fish_icon.position = Vector2(0.0, height * (1.0 - _game.fish_position) - _fish_icon.size.y / 2.0)
	_catch_bar.value = _game.progress


func _update_catch_count() -> void:
	_catch_count_label.text = "Pescato: %d" % _caught_ids.size()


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
		push_warning("FishingMinigame: sfondo non valido (%s)." % str(background))
	if not color_text.is_empty():
		_background_color.color = Color.from_string(color_text, _background_color.color)
	var texture: Texture2D = null
	if not image_path.is_empty() and ResourceLoader.exists(image_path):
		texture = load(image_path) as Texture2D
	_background_image.texture = texture
	_background_image.visible = texture != null


func _pulse(control: Control, from_scale: float, duration: float) -> void:
	control.pivot_offset = control.size / 2.0
	control.scale = Vector2(from_scale, from_scale)
	var tween: Tween = create_tween()
	tween.tween_property(control, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

#endregion
