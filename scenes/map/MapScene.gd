extends Control
## MapScene — mappa del gioco con zone cliccabili.
##
## Il riquadro mappa è dentro un AspectRatioContainer (16:9, modalità "fit"):
## l'immagine non viene mai tagliata e le zone, ancorate in frazioni del
## riquadro, restano allineate su qualsiasi formato di schermo. Lo spazio in
## più sugli schermi più larghi del 16:9 (es. 20:9) è riempito dal colore di sfondo.
##
## Le zone sono figlie di %MapFrame: per aggiungerne una basta istanziare
## MapZone.tscn lì dentro e impostare location_id; la location va anche aggiunta a
## data/locations.json e serve il suo data/dialogues/<id>.json (vedi README), a
## meno che la location apra un minigioco o una scena speciale (es. "spiaggia_pesca"
## apre la pesca, "mercato_pesce" il mercato del pesce).
##
## Solo nelle build di debug (editor e avvio sul telefono dall'editor) in basso a
## sinistra c'è una barra di prova con un pulsante per ogni avversario della Murra.
## Nell'export di release non compare. Va tolta quando la Murra sarà collegata al gioco.


const TOAST_VISIBLE_TIME: float = 2.5
const TOAST_FADE_TIME: float = 0.25
const GAME_MENU_PATH: String = "res://scenes/ui/GameMenuOverlay.tscn"
const INVENTORY_PATH: String = "res://scenes/ui/InventoryOverlay.tscn"

var _toast_tween: Tween

@onready var _map_frame: Control = %MapFrame
@onready var _toast_panel: PanelContainer = %ToastPanel
@onready var _toast_label: Label = %ToastLabel
@onready var _hud: Control = %Hud
@onready var _murra_test_bar: HBoxContainer = %MurraTestBar


func _ready() -> void:
	_toast_panel.modulate.a = 0.0
	_hud.connect(&"inventory_requested", open_inventory)
	_hud.connect(&"menu_requested", open_game_menu)
	for zone: MapZone in get_zones():
		zone.zone_selected.connect(_on_zone_selected)
		zone.locked_zone_selected.connect(_on_locked_zone_selected)
	_build_murra_test_bar()
	# Se all'avvio il salvataggio era danneggiato, il giocatore deve saperlo.
	var startup_notice: String = SaveManager.take_startup_notice()
	if not startup_notice.is_empty():
		show_toast(startup_notice)


## Apre lo zaino mettendo il gioco in pausa.
func open_inventory() -> Node:
	return SceneManager.open_overlay(INVENTORY_PATH, {}, true)


## Apre il menu (salva, carica, nuova partita) mettendo il gioco in pausa.
func open_game_menu() -> Node:
	var menu: Node = SceneManager.open_overlay(GAME_MENU_PATH, {}, true)
	if menu != null and menu.has_signal(&"notice") and not menu.is_connected(&"notice", show_toast):
		menu.connect(&"notice", show_toast)
	return menu


## Apre la Murra di prova contro l'avversario [param opponent_id] (barra di debug),
## con lo sfondo predefinito del minigioco. A fine sfida si torna alla mappa.
func open_murra_test(opponent_id: String) -> void:
	SceneManager.go_to_murra(opponent_id)


## Pulsanti della barra di prova della Murra (vuota fuori dalle build di debug).
func get_murra_test_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for child: Node in _murra_test_bar.get_children():
		if child is Button:
			buttons.append(child)
	return buttons


## Tutte le zone presenti nella mappa.
func get_zones() -> Array[MapZone]:
	var zones: Array[MapZone] = []
	for child: Node in _map_frame.get_children():
		if child is MapZone:
			zones.append(child)
	return zones


## Mostra un breve messaggio in basso che scompare da solo.
func show_toast(message: String) -> void:
	_toast_label.text = message
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, TOAST_FADE_TIME)
	_toast_tween.tween_interval(TOAST_VISIBLE_TIME)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, TOAST_FADE_TIME)


## Crea un pulsante per ogni avversario di data/murra_opponents.json, il predefinito per primo.
func _build_murra_test_bar() -> void:
	if not OS.is_debug_build():
		_murra_test_bar.visible = false
		return
	var entries: Dictionary = MurraOpponentProfile.load_entries()
	var ids: Array[String] = []
	for id: String in entries:
		ids.append(id)
	ids.sort()
	if ids.has(MurraOpponentProfile.DEFAULT_ID):
		ids.erase(MurraOpponentProfile.DEFAULT_ID)
		ids.push_front(MurraOpponentProfile.DEFAULT_ID)
	for id: String in ids:
		var profile: MurraOpponentProfile = MurraOpponentProfile.from_dict(id, entries[id])
		var button: Button = Button.new()
		button.text = "Murra: %s" % profile.display_name
		button.custom_minimum_size = Vector2(0, 96)
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override(&"font_size", 34)
		button.pressed.connect(open_murra_test.bind(id))
		_murra_test_bar.add_child(button)
	_murra_test_bar.visible = not ids.is_empty()


func _on_zone_selected(location_id: String) -> void:
	SceneManager.go_to_location(location_id)


func _on_locked_zone_selected(_location_id: String, hint: String) -> void:
	show_toast(hint)
