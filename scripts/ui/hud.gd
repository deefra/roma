class_name Hud
extends Control
## What is on screen during play:
##   top left    you: name and station, money, hunger, standing
##   under it    business and promises, only when there is something
##   top right   the city: the date, the price of bread, unrest
##   top centre  short messages that fade out ("toasts"), newest on top
##   bottom      the hint line, saying what the keys do here
## What it shows is worked out by game/status_text.gd.

const MAX_MESSAGES := 4
const CARD_WIDTH := 268.0
const FADE_SECONDS := 0.6

## The card about the player, and the hint line.
var _status: PanelContainer
var _prompt: PanelContainer
var _prompt_text: RichTextLabel
var _prompt_shown := ""
var _city: PanelContainer
var _notes: PanelContainer
var _notes_box: VBoxContainer
var _notes_shown: Array = []
var _toasts: VBoxContainer
## The messages on screen, newest first: {"text", "time" (real seconds left), "card"}.
var _messages: Array[Dictionary] = []

var _name: Label
var _station: Label
var _order: Label
var _money: Row
var _hunger: Row
var _standing: Row
var _favour: Row
var _dial: Dial
var _date: Label
var _day: Label
var _bread: Row
var _bakery: Label
var _unrest: Row


## One line of a card: a small picture, words, and sometimes a bar.
class Row:
	extends Control
	var _icon: String
	var _label: Label
	var _fraction := -1.0
	var _colour := RomaStyle.GREEN

	func _init(icon: String, size: int = 15) -> void:
		_icon = icon
		custom_minimum_size = Vector2(0, 24)
		_label = RomaStyle.label(size)
		_label.position = Vector2(28, 1)
		add_child(_label)

	func show_text(text: String) -> void:
		_label.text = text

	## A bar after the words, filled this much (0 to 1).
	func show_bar(fraction: float, colour: Color) -> void:
		_fraction = clampf(fraction, 0.0, 1.0)
		_colour = colour
		queue_redraw()

	func _draw() -> void:
		RomaStyle.icon(self, _icon, Vector2(11, 12))
		if _fraction >= 0.0:
			var bar := Rect2(132, 8, maxf(size.x - 132.0, 20.0), 9)
			draw_rect(bar, Color(0, 0, 0, 0.45))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * _fraction, bar.size.y)), _colour)
			draw_rect(bar, Color(RomaStyle.BRONZE, 0.8), false, 1.0)


## The time of day: the sun or moon on its way across the sky.
class Dial:
	extends Control
	var _minute := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(52, 40)

	func show_minute(minute: float) -> void:
		_minute = minute
		queue_redraw()

	func _draw() -> void:
		var hour := _minute / 60.0
		var day := hour >= 6.0 and hour < 18.0
		var sky := Color("#6f9cc4") if day else Color("#1d2547")
		if (hour >= 5.0 and hour < 7.5) or (hour >= 16.5 and hour < 19.0):
			sky = Color("#c97b4a")
		var centre := Vector2(26, 34)
		var points := PackedVector2Array()
		for k in 17:
			points.append(centre + Vector2.from_angle(PI + PI * k / 16.0) * 25.0)
		draw_colored_polygon(points, sky)
		draw_polyline(points, RomaStyle.BRONZE, 1.5, true)
		var along := fposmod(hour - 6.0, 12.0) / 12.0
		var at := centre + Vector2.from_angle(PI + PI * clampf(along, 0.06, 0.94)) * 17.0
		if day:
			draw_circle(at, 5.0, Color("#ffdf7a"))
		else:
			draw_circle(at, 5.0, Color("#e7e9f2"))
			draw_circle(at + Vector2(2.4, -1.6), 4.2, sky)
		draw_line(Vector2(0, 35), Vector2(52, 35), RomaStyle.BRONZE, 2.0)


## A framed panel with the bronze trim.
class Card:
	extends PanelContainer

	func _draw() -> void:
		RomaStyle.trim(self, size)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = RomaStyle.theme()
	_build_player_card()
	_build_city_card()
	_build_notes_card()
	_build_toasts()
	_build_prompt()
	_ignore_mouse(self)
	clear_status()


func _build_player_card() -> void:
	_status = Card.new()
	_status.position = Vector2(10, 10)
	_status.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	add_child(_status)
	var column := _column(_status)
	_name = RomaStyle.label(21, RomaStyle.GOLD, RomaStyle.bold())
	column.add_child(_name)
	_station = RomaStyle.label(13, RomaStyle.PARCHMENT)
	column.add_child(_station)
	_order = RomaStyle.label(12, RomaStyle.FADED)
	column.add_child(_order)
	column.add_child(HSeparator.new())
	_money = Row.new("coin", 17)
	_hunger = Row.new("loaf")
	_standing = Row.new("laurel")
	_favour = Row.new("people")
	for row: Row in [_money, _hunger, _standing, _favour]:
		column.add_child(row)


func _build_city_card() -> void:
	_city = Card.new()
	_city.anchor_left = 1.0
	_city.anchor_right = 1.0
	_city.offset_left = -CARD_WIDTH - 10.0
	_city.offset_right = -10.0
	_city.offset_top = 10.0
	_city.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(_city)
	var column := _column(_city)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	column.add_child(top)
	_dial = Dial.new()
	top.add_child(_dial)
	var when := VBoxContainer.new()
	when.add_theme_constant_override("separation", -2)
	top.add_child(when)
	_date = RomaStyle.label(18, RomaStyle.GOLD, RomaStyle.bold())
	when.add_child(_date)
	_day = RomaStyle.label(12, RomaStyle.FADED)
	when.add_child(_day)
	column.add_child(HSeparator.new())
	_bread = Row.new("loaf")
	column.add_child(_bread)
	_bakery = RomaStyle.label(12, RomaStyle.FADED)
	_bakery.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bakery.custom_minimum_size = Vector2(CARD_WIDTH - 24.0, 0)
	column.add_child(_bakery)
	_unrest = Row.new("flame")
	column.add_child(_unrest)


func _build_notes_card() -> void:
	_notes = Card.new()
	_notes.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	add_child(_notes)
	_notes_box = _column(_notes)


func _build_toasts() -> void:
	_toasts = VBoxContainer.new()
	_toasts.anchor_left = 0.5
	_toasts.anchor_right = 0.5
	_toasts.offset_left = -270.0
	_toasts.offset_right = 270.0
	_toasts.offset_top = 10.0
	_toasts.add_theme_constant_override("separation", 6)
	add_child(_toasts)


func _build_prompt() -> void:
	_prompt = PanelContainer.new()
	var style := RomaStyle.box(Color(RomaStyle.WOOD, 0.9), Color(RomaStyle.BRONZE, 0.8), 1, 6.0, 14)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	_prompt.add_theme_stylebox_override("panel", style)
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.offset_bottom = -10.0
	_prompt.offset_top = -10.0
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_prompt)
	_prompt_text = RichTextLabel.new()
	_prompt_text.bbcode_enabled = true
	_prompt_text.fit_content = true
	_prompt_text.scroll_active = false
	_prompt_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_prompt_text.add_theme_font_size_override("normal_font_size", 14)
	_prompt_text.add_theme_font_size_override("bold_font_size", 13)
	_prompt.add_child(_prompt_text)


func _column(card: PanelContainer) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	card.add_child(column)
	return column


## The overlay never takes a click or the mouse wheel from the game.
func _ignore_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse(child)


## Fills the cards (see StatusText.data).
func set_status(d: Dictionary) -> void:
	_status.visible = true
	_city.visible = true
	_name.text = d["name"]
	_station.text = d["station_line"]
	_order.text = d["order_line"]
	_money.show_text(d["money"])
	_hunger.show_text(d["hunger_line"])
	var hunger: float = d["hunger"]
	_hunger.show_bar(hunger / 100.0, RomaStyle.GREEN if hunger < 50.0 else (RomaStyle.AMBER if hunger < 80.0 else RomaStyle.RED))
	_standing.show_text(d["standing_line"])
	_favour.show_text(d["favour_line"])
	_dial.show_minute(d["minute"])
	_date.text = d["date"]
	_day.text = d["day_line"]
	_bread.show_text(d["price_line"])
	_bakery.text = d["bakery_line"]
	_unrest.show_text(d["unrest_line"])
	var unrest: float = d["unrest"]
	_unrest.show_bar(unrest / 100.0, RomaStyle.AMBER if unrest < 55.0 else RomaStyle.RED)
	_show_notes(d["notes"])


## No game on: the cards are put away.
func clear_status() -> void:
	_status.visible = false
	_city.visible = false
	_notes.visible = false
	_notes_shown = []
	set_prompt("")


## notes: [{"icon", "text"}].
func _show_notes(notes: Array) -> void:
	_notes.visible = not notes.is_empty()
	_notes.position = Vector2(10, 18 + _status.size.y)
	if notes == _notes_shown:
		return
	_notes_shown = notes.duplicate(true)
	for child in _notes_box.get_children():
		_notes_box.remove_child(child)
		child.queue_free()
	for note: Dictionary in notes:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		var picture := Row.new(note["icon"])
		picture.custom_minimum_size = Vector2(22, 22)
		picture.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(picture)
		var words := RomaStyle.label(13)
		words.text = note["text"]
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.custom_minimum_size = Vector2(CARD_WIDTH - 52.0, 0)
		line.add_child(words)
		_notes_box.add_child(line)
	_ignore_mouse(_notes)
	_notes.reset_size()


func set_prompt(text: String) -> void:
	if text == _prompt_shown and _prompt.visible == (text != ""):
		return
	_prompt_shown = text
	_prompt.visible = text != ""
	_prompt_text.text = _with_keycaps(text)
	# The keycaps make it wider than the letters alone.
	var plain_width := RomaStyle.serif().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 14.0 * (text.count(": ") + text.count("["))
	var most := get_viewport_rect().size.x - 80.0
	# A long hint wraps onto a second line (upward) instead of running off screen.
	_prompt_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if plain_width > most else TextServer.AUTOWRAP_OFF
	_prompt_text.custom_minimum_size = Vector2(most if plain_width > most else 0.0, 0.0)
	_prompt.offset_left = 0.0
	_prompt.offset_right = 0.0
	_prompt.offset_top = _prompt.offset_bottom


## What the hint line says.
func prompt_text() -> String:
	return _prompt_shown


## "[E]  Talk to Livia" and "WASD: move   Shift: run" with the keys as keycaps.
func _with_keycaps(text: String) -> String:
	var bracketed := RegEx.create_from_string("\\[([^\\]]{1,5})\\]")
	var listed := RegEx.create_from_string("(^|\\s{3})([A-Z][A-Za-z]{0,4}(?: / arrows)?): ")
	var out := ""
	var done := 0
	for m in bracketed.search_all(text):
		out += text.substr(done, m.get_start() - done) + RomaStyle.keycap(m.get_string(1))
		done = m.get_end()
	out += text.substr(done)
	var result := ""
	done = 0
	for m in listed.search_all(out):
		result += out.substr(done, m.get_start() - done) + m.get_string(1) + RomaStyle.keycap(m.get_string(2)) + "  "
		done = m.get_end()
	return result + out.substr(done)


## The hint line would lie across the dialogue box, so it is hidden under one.
func show_prompt(shown: bool) -> void:
	_prompt.visible = shown and _prompt_shown != ""


## Shows a message for a few real seconds. An empty one clears them all.
func toast(msg: String, seconds: float = 4.0) -> void:
	if msg == "":
		while not _messages.is_empty():
			_drop(0)
		return
	# Said again: it moves to the top instead of showing twice.
	for i in range(_messages.size() - 1, -1, -1):
		if _messages[i]["text"] == msg:
			_drop(i)
	var card := PanelContainer.new()
	var style := RomaStyle.box(Color(RomaStyle.WOOD, 0.92), RomaStyle.BRONZE, 1, 6.0, 3)
	style.border_width_left = 4
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	card.add_theme_stylebox_override("panel", style)
	var words := RomaStyle.label(15, Color("#ffe9a8"))
	words.text = msg
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size = Vector2(500, 0)
	card.add_child(words)
	_toasts.add_child(card)
	_toasts.move_child(card, 0)
	_ignore_mouse(card)
	_messages.push_front({"text": msg, "time": seconds, "card": card})
	while _messages.size() > MAX_MESSAGES:
		_drop(_messages.size() - 1)


func _drop(i: int) -> void:
	var card: Control = _messages[i]["card"]
	_toasts.remove_child(card)
	card.queue_free()
	_messages.remove_at(i)


## What the messages on screen say, newest first.
func toast_text() -> String:
	return "\n".join(_messages.map(func(m: Dictionary) -> String: return m["text"]))


func _process(delta: float) -> void:
	for i in range(_messages.size() - 1, -1, -1):
		var m := _messages[i]
		m["time"] -= delta
		if m["time"] <= 0.0:
			_drop(i)
		else:
			(m["card"] as Control).modulate.a = minf(1.0, m["time"] / FADE_SECONDS)
