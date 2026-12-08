class_name DialogueBox
extends PanelContainer
## The conversation panel at the bottom of the screen: who is speaking, what
## they say, and buttons for the player's choices. A "Leave" button is always
## added at the end. Names of people and places are coloured, in what is
## said and on the buttons.

## The box was closed (not just given something new to show).
signal closed

const PERSON_COLOR := "#ffd24a"
const PLACE_COLOR := "#7fc8ff"

var is_open := false

var _name_label: Label
var _text_label: RichTextLabel
var _body := ""
## Finds the names to colour, and which of them are people (set_names).
var _names: RegEx = null
var _people := {}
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

	_text_label = RichTextLabel.new()
	_text_label.bbcode_enabled = true
	_text_label.fit_content = true
	_text_label.scroll_active = false
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(0, 70)
	_text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text_label.add_theme_font_size_override("normal_font_size", 16)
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
	_body = text
	_text_label.text = marked(text)
	for c in _options.get_children():
		_options.remove_child(c)
		c.queue_free()
	for o: Dictionary in options:
		_add_button(o["label"], o["call"])
	_add_button(leave_label, close)
	visible = true


## Which words are the names of people (matched as written) and of places
## (with or without capitals).
func set_names(people: Array, places: Array) -> void:
	_people.clear()
	var found := {}
	for n: String in places:
		found[n] = "(?i:\\Q%s\\E)" % n
	for n: String in people:
		_people[n] = true
		found[n] = "\\Q%s\\E" % n
	# Longest first, so "Sextus the Cobbler" is not read as the cobbler's shop.
	var names: Array = found.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	_names = null
	if names.is_empty():
		return
	var patterns := PackedStringArray()
	for n: String in names:
		patterns.append(found[n])
	_names = RegEx.create_from_string("(?<!\\w)(?:%s)(?!\\w)" % "|".join(patterns))


## The text with the names in it wrapped in their colours.
func marked(text: String) -> String:
	var out := ""
	var done := 0
	for m in (_names.search_all(text) if _names != null else []):
		var word := m.get_string()
		var color := PERSON_COLOR if _people.has(word) else PLACE_COLOR
		out += _plain(text.substr(done, m.get_start() - done)) + "[color=%s]%s[/color]" % [color, _plain(word)]
		done = m.get_end()
	return out + _plain(text.substr(done))


## So that a "[" in the text is shown, not read as a colour tag.
func _plain(text: String) -> String:
	return text.replace("[", "[lb]")


## Who is speaking (the title of the box).
func title_text() -> String:
	return _name_label.text


## What the box says.
func body_text() -> String:
	return _body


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
	var was_open := is_open
	is_open = false
	visible = false
	var action := _on_leave
	_on_leave = Callable()
	if action.is_valid():
		action.call()
	if was_open:
		closed.emit()


func _add_button(label: String, action: Callable) -> void:
	var b := Button.new()
	b.text = label
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	_options.add_child(b)
	_colour_button(b)


## A button cannot colour part of its text, so a label with the colours is laid
## over it and its own text is made see-through (it still gives the button its
## size).
func _colour_button(b: Button) -> void:
	var coloured := marked(b.text)
	if coloured == _plain(b.text):
		return
	var over := RichTextLabel.new()
	over.bbcode_enabled = true
	over.scroll_active = false
	over.autowrap_mode = TextServer.AUTOWRAP_OFF
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_theme_font_size_override("normal_font_size", b.get_theme_font_size("font_size"))
	over.add_theme_color_override("default_color", b.get_theme_color("font_color"))
	over.text = coloured
	var style := b.get_theme_stylebox("normal")
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.offset_left = style.get_margin(SIDE_LEFT)
	over.offset_top = style.get_margin(SIDE_TOP)
	b.add_child(over)
	for state_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state_name, Color.TRANSPARENT)
