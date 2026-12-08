class_name CharacterCreator
extends ColorRect
## The opening screen: choose a name and a station, or continue a saved life.
## The stations come from data/stations.json. If the data files have problems,
## this screen lists them instead of letting the game start.

signal start_requested(player_name: String, station_id: String)
signal continue_requested

const WIDTH := 620.0

var _stations: Array = []
var _name_edit: LineEdit
var _station_grid: GridContainer
var _selected := -1
var _description: Label
var _start_button: Button
var _continue_button: Button
var _message: Label


## The evening sky over a roofline and a colonnade, drawn behind the choices.
class Skyline:
	extends Control

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var bands: Array[Color] = [Color("#171022"), Color("#2a1830"), Color("#4a2234"), Color("#7a3430"), Color("#a8502e"), Color("#cf7a36")]
		var band := h * 0.8 / bands.size()
		for i in bands.size():
			draw_rect(Rect2(0, i * band, w, band + 1.0), bands[i])
		draw_circle(Vector2(w * 0.8, h * 0.7), 46.0, Color("#f0b455"))

		var far := Color("#4b2220")
		var x := 0.0
		var k := 0
		while x < w:
			var width := 70.0 + float((k * 37) % 60)
			var top := h * 0.72 - float((k * 53) % 50)
			draw_rect(Rect2(x, top, width, h - top), far)
			draw_colored_polygon(PackedVector2Array([Vector2(x - 6, top), Vector2(x + width * 0.5, top - 18), Vector2(x + width + 6, top)]), far)
			x += width + 8.0
			k += 1

		var near := Color("#1c100d")
		draw_rect(Rect2(0, h * 0.88, w, h * 0.12), near)
		# A colonnade with its pediment, to the left.
		var base := h * 0.88
		for i in 6:
			draw_rect(Rect2(28 + i * 34, base - 108, 13, 108), near)
			draw_rect(Rect2(24 + i * 34, base - 114, 21, 7), near)
		draw_rect(Rect2(18, base - 128, 208, 15), near)
		draw_colored_polygon(PackedVector2Array([Vector2(14, base - 128), Vector2(122, base - 168), Vector2(230, base - 128)]), near)
		# Tenement roofs, to the right.
		for i in 4:
			var left := w - 300.0 + i * 74.0
			var top := base - 46.0 - float((i * 31) % 44)
			draw_rect(Rect2(left, top, 68, base - top), near)
			draw_colored_polygon(PackedVector2Array([Vector2(left - 5, top), Vector2(left + 34, top - 16), Vector2(left + 73, top)]), near)
			draw_rect(Rect2(left + 16, top + 14, 9, 12), Color("#e2a04a"))


func _ready() -> void:
	color = Color("#171022")
	theme = RomaStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var sky := Skyline.new()
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := Hud.Card.new()
	card.add_theme_stylebox_override("panel", RomaStyle.panel_box(26.0))
	center.add_child(card)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)

	var title := RomaStyle.label(54, RomaStyle.GOLD, RomaStyle.bold())
	title.text = "R O M A"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var sub := RomaStyle.label(14, RomaStyle.FADED)
	sub.text = "A life in the Roman Republic. Your station decides how hard it will be."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	box.add_child(HSeparator.new())

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	box.add_child(name_row)
	var name_label := RomaStyle.label(16, RomaStyle.GOLD)
	name_label.text = "Your name"
	name_row.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.text = "Gaius"
	_name_edit.max_length = 24
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_name_edit)

	_station_grid = GridContainer.new()
	_station_grid.columns = 2
	_station_grid.add_theme_constant_override("h_separation", 8)
	_station_grid.add_theme_constant_override("v_separation", 8)
	box.add_child(_station_grid)

	_description = RomaStyle.label(14)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size = Vector2(WIDTH, 96)
	box.add_child(_description)

	_start_button = Button.new()
	_start_button.text = "Begin your life in Rome"
	_start_button.custom_minimum_size = Vector2(0, 42)
	_start_button.add_theme_font_size_override("font_size", 18)
	_start_button.focus_mode = Control.FOCUS_NONE
	_start_button.pressed.connect(_on_start_pressed)
	box.add_child(_start_button)

	_continue_button = Button.new()
	_continue_button.text = "Continue saved life"
	_continue_button.custom_minimum_size = Vector2(0, 32)
	_continue_button.focus_mode = Control.FOCUS_NONE
	_continue_button.pressed.connect(func() -> void: continue_requested.emit())
	box.add_child(_continue_button)

	_message = RomaStyle.label(14, Color("#ff9a8a"))
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(WIDTH, 0)
	_message.visible = false
	box.add_child(_message)


func setup(stations: Array, content_errors: PackedStringArray, can_continue: bool) -> void:
	_stations = stations
	_continue_button.visible = can_continue
	if not content_errors.is_empty():
		_start_button.disabled = true
		_continue_button.disabled = true
		var shown := content_errors.slice(0, 12)
		var text := "The game's data files have problems, so the game can't start:\n- " + "\n- ".join(shown)
		if content_errors.size() > shown.size():
			text += "\n...and %d more (see the Output panel in Godot)." % (content_errors.size() - shown.size())
		show_message(text)
		return
	# Stations not playable yet are listed but cannot be chosen.
	for child in _station_grid.get_children():
		_station_grid.remove_child(child)
		child.queue_free()
	var group := ButtonGroup.new()
	var first_playable := -1
	for i in _stations.size():
		var s: Dictionary = _stations[i]
		var playable: bool = s.get("playable", true)
		var b := Button.new()
		b.text = "%s\n%s" % [s["name"], s["difficulty"] if playable else "to be added"]
		b.toggle_mode = true
		b.button_group = group
		b.disabled = not playable
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2((WIDTH - 8.0) / 2.0, 52)
		b.pressed.connect(_on_station_selected.bind(i))
		_station_grid.add_child(b)
		if playable and first_playable < 0:
			first_playable = i
	if first_playable < 0:
		_start_button.disabled = true
		return
	(_station_grid.get_child(first_playable) as Button).button_pressed = true
	_on_station_selected(first_playable)


## Shows this screen again after leaving a game.
func show_again(can_continue: bool) -> void:
	_continue_button.visible = can_continue
	show_message("")
	visible = true


func show_message(text: String) -> void:
	_message.text = text
	_message.visible = text != ""


func _on_station_selected(index: int) -> void:
	if index < 0 or index >= _stations.size():
		return
	_selected = index
	var s: Dictionary = _stations[index]
	_description.text = "%s\n\nOrder: %s     Census class: %s\nStarting standing: %d     Starting money: %s" % [
		s["description"],
		Content.social_name("orders", s["order"]),
		Content.social_name("census_classes", s["census_class"]),
		int(s["standing"]), Money.text(int(s["money"]))]


func _on_start_pressed() -> void:
	var player_name := _name_edit.text.strip_edges()
	if player_name == "":
		player_name = "Gaius"
	if _selected < 0 or _selected >= _stations.size() or not _stations[_selected].get("playable", true):
		return
	_name_edit.release_focus()
	start_requested.emit(player_name, _stations[_selected]["id"])
