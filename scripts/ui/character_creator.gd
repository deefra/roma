class_name CharacterCreator
extends ColorRect
## The opening screen: choose a name and a station, or continue a saved life.
## The stations come from data/stations.json. If the data files have problems,
## this screen lists them instead of letting the game start.

signal start_requested(player_name: String, station_id: String)
signal continue_requested

var _stations: Array = []
var _name_edit: LineEdit
var _station_option: OptionButton
var _description: Label
var _start_button: Button
var _continue_button: Button
var _message: Label


func _ready() -> void:
	color = Color("#1a1410")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(540, 0)
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	var title := Label.new()
	title.text = "ROMA - Sandbox of the Republic"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("#ffd24a"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var sub := Label.new()
	sub.text = "Create your character. Your station in society decides how hard your life will be."
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var name_label := Label.new()
	name_label.text = "Your name:"
	box.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.text = "Gaius"
	_name_edit.max_length = 24
	box.add_child(_name_edit)

	var station_label := Label.new()
	station_label.text = "Your station:"
	box.add_child(station_label)
	_station_option = OptionButton.new()
	_station_option.item_selected.connect(_on_station_selected)
	box.add_child(_station_option)

	_description = Label.new()
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size = Vector2(540, 100)
	box.add_child(_description)

	_start_button = Button.new()
	_start_button.text = "Begin your life in Rome"
	_start_button.custom_minimum_size = Vector2(0, 40)
	_start_button.pressed.connect(_on_start_pressed)
	box.add_child(_start_button)

	_continue_button = Button.new()
	_continue_button.text = "Continue saved life"
	_continue_button.custom_minimum_size = Vector2(0, 32)
	_continue_button.pressed.connect(func() -> void: continue_requested.emit())
	box.add_child(_continue_button)

	_message = Label.new()
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(540, 0)
	_message.add_theme_color_override("font_color", Color("#ff8a80"))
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
		_message.text = text
		return
	# Stations not playable yet are listed but cannot be chosen.
	_station_option.clear()
	var first_playable := -1
	for i in _stations.size():
		var s: Dictionary = _stations[i]
		var playable: bool = s.get("playable", true)
		_station_option.add_item("%s  (%s)%s" % [s["name"], s["difficulty"], "" if playable else "  -  to be added"])
		_station_option.set_item_disabled(i, not playable)
		if playable and first_playable < 0:
			first_playable = i
	if first_playable < 0:
		_start_button.disabled = true
		return
	_station_option.select(first_playable)
	_on_station_selected(first_playable)


## Shows this screen again after leaving a game.
func show_again(can_continue: bool) -> void:
	_continue_button.visible = can_continue
	_message.text = ""
	visible = true


func show_message(text: String) -> void:
	_message.text = text


func _on_station_selected(index: int) -> void:
	if index < 0 or index >= _stations.size():
		return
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
	var index := _station_option.selected
	if index < 0 or index >= _stations.size() or not _stations[index].get("playable", true):
		return
	_name_edit.release_focus()
	start_requested.emit(player_name, _stations[index]["id"])
