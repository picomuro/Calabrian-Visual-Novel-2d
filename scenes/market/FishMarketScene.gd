class_name FishMarketScene
extends Control
## FishMarketScene — il mercato del pesce: Osvaldo compra i pesci e vende le esche.
##
## Menu con quattro voci: Compra (esche, che finiscono nello zaino), Vendi (i pesci
## dello zaino, al prezzo di data/fish.json), Parla (una frase a caso) e Vai via.
## La logica sta in FishMarket; questa scena mostra e inoltra i tocchi.
## "Vai via" emette [signal market_closed]: SceneManager lo collega al ritorno sulla mappa.
## Avviata da sola (F6) senza ascoltatori, "Vai via" torna al saluto iniziale.
##
## Parametri (receive_params): "market_path" (di base data/fish_market.json) e
## "rng_seed" (seme delle frasi a caso, per i test).


## Il giocatore vuole lasciare il mercato.
signal market_closed

const MODE_MENU: String = "menu"
const MODE_BUY: String = "buy"
const MODE_SELL: String = "sell"

const CHARS_PER_SECOND: float = 45.0
const ROW_BUTTON_SIZE: Vector2 = Vector2(230, 96)
const ROW_ICON_SIZE: Vector2 = Vector2(150, 100)
const ROW_INFO_FONT_SIZE: int = 32
const COLOR_INFO: Color = Color(0.78, 0.85, 0.9)
const COLOR_TOO_EXPENSIVE: Color = Color(1.0, 0.55, 0.5)

var market_path: String = FishMarket.MARKET_PATH
var rng_seed: int = -1

var _market: FishMarket
var _mode: String = MODE_MENU
var _typing_tween: Tween

@onready var _background_image: TextureRect = %BackgroundImage
@onready var _background: ColorRect = %Background
@onready var _merchant_portrait: TextureRect = %MerchantPortrait
@onready var _coins_label: Label = %CoinsLabel
@onready var _menu_box: VBoxContainer = %MenuBox
@onready var _buy_button: Button = %BuyButton
@onready var _sell_button: Button = %SellButton
@onready var _talk_button: Button = %TalkButton
@onready var _leave_button: Button = %LeaveButton
@onready var _shop_panel: PanelContainer = %ShopPanel
@onready var _shop_title: Label = %ShopTitle
@onready var _rows_box: VBoxContainer = %RowsBox
@onready var _empty_label: Label = %EmptyLabel
@onready var _shop_back_button: Button = %ShopBackButton
@onready var _text_panel: PanelContainer = %TextPanel
@onready var _speaker_label: Label = %SpeakerLabel
@onready var _text_label: Label = %TextLabel


## Chiamato da SceneManager prima di _ready().
func receive_params(params: Dictionary) -> void:
	market_path = str(params.get("market_path", market_path))
	if params.has("rng_seed"):
		rng_seed = int(params["rng_seed"])


func _ready() -> void:
	_market = FishMarket.load_from_file(market_path, rng_seed)
	_apply_background(_market.background)
	_show_merchant()
	_buy_button.pressed.connect(open_buy)
	_sell_button.pressed.connect(open_sell)
	_talk_button.pressed.connect(talk)
	_leave_button.pressed.connect(leave)
	_shop_back_button.pressed.connect(back_to_menu)
	_text_panel.gui_input.connect(_on_text_panel_input)
	GameState.state_changed.connect(_refresh_coins)
	_refresh_coins()
	_show_menu()
	_say(_market.get_line("greeting"))


#region Azioni (usate dai pulsanti e dai test)

## Mostra le esche in vendita.
func open_buy() -> void:
	_mode = MODE_BUY
	_build_buy_rows()
	_show_shop("Esche")
	_say(_market.get_line("buy_intro"))


## Mostra i pesci dello zaino che Osvaldo compra.
func open_sell() -> void:
	_mode = MODE_SELL
	_build_sell_rows()
	_show_shop("Pesci da vendere")
	_say(_market.get_line("sell_empty" if _market.get_sellable_fish().is_empty() else "sell_intro"))


## Osvaldo dice una frase a caso.
func talk() -> void:
	_say(_market.next_talk_line())


## Lascia il mercato (senza ascoltatori torna al saluto iniziale).
func leave() -> void:
	if market_closed.get_connections().is_empty():
		_show_menu()
		_say(_market.get_line("greeting"))
		return
	market_closed.emit()


## Dalle liste torna al menu con le quattro voci.
func back_to_menu() -> void:
	_show_menu()
	_say(_market.get_line("menu"))


## Tasto indietro: dalle liste torna al menu (true). Dal menu ritorna false e decide SceneManager.
func handle_back() -> bool:
	if _mode == MODE_MENU:
		return false
	back_to_menu()
	return true


func sell(fish_id: String, quantity: int) -> Dictionary:
	var result: Dictionary = _market.sell_fish(fish_id, quantity)
	if result["ok"]:
		_say(_market.get_line("sell_done", {"coins": result["coins"], "count": result["count"], "fish": result["fish"]}))
	elif result["reason"] == FishMarket.REASON_WALLET_FULL:
		_say(_market.get_line("sell_full"))
	_build_sell_rows()
	return result


func buy(bait_id: String) -> Dictionary:
	var result: Dictionary = _market.buy_bait(bait_id)
	if result["ok"]:
		_say(_market.get_line("buy_done", {"bait": result["bait"], "price": result["price"]}))
	elif result["reason"] == FishMarket.REASON_NO_MONEY:
		_say(_market.get_line("buy_no_money", {"bait": result["bait"], "price": result["price"]}))
	_build_buy_rows()
	return result

#endregion


#region Informazioni per i test

func get_market() -> FishMarket:
	return _market


## "menu", "buy" oppure "sell".
func get_mode() -> String:
	return _mode


## Battuta mostrata (tutta, anche se sta ancora comparendo).
func get_shown_text() -> String:
	return _text_label.text


func get_menu_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for child: Node in _menu_box.get_children():
		if child is Button:
			buttons.append(child)
	return buttons


## Pulsanti delle righe della lista aperta (Compra, Vendi 1, Tutti...).
func get_row_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for button: Node in _rows_box.find_children("*", "Button", true, false):
		buttons.append(button)
	return buttons


func is_list_empty() -> bool:
	return _empty_label.visible


func get_merchant_texture() -> Texture2D:
	return _merchant_portrait.texture

#endregion


#region Liste

func _build_sell_rows() -> void:
	_clear_rows()
	for fish_id: String in _market.get_sellable_fish():
		var quantity: int = GameState.get_item_quantity(fish_id)
		var price: int = _market.get_fish_price(fish_id)
		var buttons: Array[Button] = [_make_button("Vendi 1", sell.bind(fish_id, 1))]
		if quantity > 1:
			buttons.append(_make_button("Tutti (%d)" % quantity, sell.bind(fish_id, quantity)))
		_add_row(fish_id, _market.get_fish_name(fish_id),
				"ne hai %d  ·  %d %s a pezzo" % [quantity, price, _coins_word(price)], COLOR_INFO, buttons)
	_empty_label.text = "Non hai pesci da vendere."
	_empty_label.visible = _rows_box.get_child_count() == 0


func _build_buy_rows() -> void:
	_clear_rows()
	for bait_id: String in _market.get_bait_ids():
		var price: int = _market.get_bait_price(bait_id)
		var owned: int = GameState.get_item_quantity(bait_id)
		var info: String = "%d %s" % [price, _coins_word(price)]
		if owned > 0:
			info += "  ·  nello zaino: %d" % owned
		var color: Color = COLOR_INFO if _market.can_afford(bait_id) else COLOR_TOO_EXPENSIVE
		_add_row(bait_id, ItemData.get_display_name(bait_id), info, color, [_make_button("Compra", buy.bind(bait_id))])
	_empty_label.text = "Oggi niente esche."
	_empty_label.visible = _rows_box.get_child_count() == 0


func _add_row(item_id: String, title: String, info: String, info_color: Color, buttons: Array[Button]) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 20)
	var icon: TextureRect = TextureRect.new()
	icon.custom_minimum_size = ROW_ICON_SIZE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var item: ItemData = ItemData.load_by_id(item_id)
	if item != null:
		icon.texture = item.icon
	row.add_child(icon)

	var texts: VBoxContainer = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	var title_label: Label = Label.new()
	title_label.text = title
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(title_label)
	var info_label: Label = Label.new()
	info_label.text = info
	info_label.add_theme_font_size_override(&"font_size", ROW_INFO_FONT_SIZE)
	info_label.add_theme_color_override(&"font_color", info_color)
	texts.add_child(info_label)
	row.add_child(texts)
	for button: Button in buttons:
		row.add_child(button)
	_rows_box.add_child(row)


func _make_button(text: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = ROW_BUTTON_SIZE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: action.call())
	return button


func _clear_rows() -> void:
	for child: Node in _rows_box.get_children():
		_rows_box.remove_child(child)
		child.queue_free()


static func _coins_word(amount: int) -> String:
	return "moneta" if amount == 1 else "monete"

#endregion


#region Presentazione

func _show_menu() -> void:
	_mode = MODE_MENU
	_clear_rows()
	_shop_panel.visible = false
	_menu_box.visible = true


func _show_shop(title: String) -> void:
	_shop_title.text = title
	_menu_box.visible = false
	_shop_panel.visible = true


func _refresh_coins() -> void:
	_coins_label.text = "Monete: %d" % _market.get_coins()


## Ritratto e nome del mercante dal registro dei personaggi.
func _show_merchant() -> void:
	var character: Variant = GameRegistry.get_characters().get(_market.merchant_id, {})
	if not character is Dictionary:
		character = {}
	_speaker_label.text = str(character.get("name", _market.merchant_id.capitalize()))
	_speaker_label.add_theme_color_override(&"font_color",
			Color.from_string(str(character.get("color", "")), Color(0.85, 0.7, 0.4)))
	var expressions: Variant = character.get("expressions", {})
	var expression: String = str(character.get("default_expression", "default"))
	var path: String = str(expressions.get(expression, "")) if expressions is Dictionary else ""
	_merchant_portrait.texture = load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path) else null


## Sfondo nel formato dei dialoghi; senza immagine resta il segnaposto della scena.
func _apply_background(background: Variant) -> void:
	if background == null:
		return
	var image_path: String = ""
	var color_text: String = ""
	if background is Dictionary:
		image_path = str(background.get("image", ""))
		color_text = str(background.get("color", ""))
	elif str(background).begins_with("res://"):
		image_path = str(background)
	else:
		color_text = str(background)
	if not color_text.is_empty():
		_background.color = Color.from_string(color_text, _background.color)
	if not image_path.is_empty() and ResourceLoader.exists(image_path):
		_background_image.texture = load(image_path) as Texture2D
		_background_image.visible = true


## Battuta di Osvaldo con l'effetto macchina da scrivere.
func _say(text: String) -> void:
	if _typing_tween != null:
		_typing_tween.kill()
	_text_label.text = text
	_text_label.visible_ratio = 0.0
	var duration: float = maxf(float(text.length()) / CHARS_PER_SECOND, 0.05)
	_typing_tween = create_tween()
	_typing_tween.tween_property(_text_label, "visible_ratio", 1.0, duration)


## Un tocco sul riquadro del testo lo mostra subito tutto.
func _on_text_panel_input(event: InputEvent) -> void:
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event != null and mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
		if _typing_tween != null and _typing_tween.is_running():
			_typing_tween.kill()
			_text_label.visible_ratio = 1.0

#endregion
