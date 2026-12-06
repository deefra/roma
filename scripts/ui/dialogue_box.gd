class_name DialogueBox
extends PanelContainer
## The conversation panel at the bottom of the screen: who is speaking, what
## they say, and buttons for the player's choices. A "Leave" button is always
## added at the end.

var is_open := false

var _name_label: Label
var _text_label: Label
var _options: VBoxContainer


var _on_leave := Callable()


func _ready() -> void:
	anchor_left = 0.08
	anchor_right = 0.92
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_right = 0.0
	offset_top = -270.0
	offset_bottom = -14.0
	# With many choices the panel needs more room: grow upward, never off the
	# bottom of the screen.
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	visible = false

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)

	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 19)
	_name_label.add_theme_color_override("font_color", Color("#ffd24a"))
	box.add_child(_name_label)

	_text_label = Label.new()
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(0, 70)
	_text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text_label.add_theme_font_size_override("font_size", 16)
	box.add_child(_text_label)

	_options = VBoxContainer.new()
	_options.add_theme_constant_override("separation", 4)
	box.add_child(_options)


## options: a list of {"label": "button text", "call": function to run}.
## leave_label: text of the last button, which closes the panel.
## on_leave: runs if the player closes the panel (leave button, E or Esc)
## rather than choosing an option.
func open(speaker: String, text: String, options: Array, leave_label: String = "Leave   [E]", on_leave: Callable = Callable()) -> void:
	is_open = true
	_on_leave = on_leave
	_name_label.text = speaker
	_text_label.text = text
	for c in _options.get_children():
		_options.remove_child(c)
		c.queue_free()
	for o: Dictionary in options:
		_add_button(o["label"], o["call"])
	_add_button(leave_label, close)
	visible = true


## Who is speaking (the title of the box).
func title_text() -> String:
	return _name_label.text


## What the box says.
func body_text() -> String:
	return _text_label.text


## The text of every button, in order (the leave button is last).
func option_labels() -> Array[String]:
	var labels: Array[String] = []
	for b: Button in _options.get_children():
		labels.append(b.text)
	return labels


## The buttons themselves, in order (for pressing one by label).
func buttons() -> Array:
	return _options.get_children()


## How many buttons the box has, the leave button included.
func option_count() -> int:
	return _options.get_child_count()


## Presses the n-th button (0 = the first), as a click would.
func press(n: int) -> void:
	(_options.get_child(n) as Button).pressed.emit()


func close() -> void:
	is_open = false
	visible = false
	var action := _on_leave
	_on_leave = Callable()
	if action.is_valid():
		action.call()


func _add_button(label: String, action: Callable) -> void:
	var b := Button.new()
	b.text = label
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	_options.add_child(b)
