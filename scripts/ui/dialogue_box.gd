class_name DialogueBox
extends PanelContainer
## The conversation panel at the bottom of the screen: who is speaking, what
## they say, and buttons for the player's choices. A "Leave" button is always
## added at the end. Names of people and places are coloured, in what is
## said and on the buttons.

## The box was closed (not just given something new to show).
signal closed

## The usual height; more in the box makes it taller, growing upward.
const HEIGHT := 170.0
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
var _role_label: Label
var _rule: HSeparator
var _portrait: Portrait
## Given the title of the box, says who is speaking: {"person": Character,
## "mood": -1 to 1, "role": String}, or {} if the title is not a person.
var find_speaker := Callable()


var _on_leave := Callable()
## A drawing shown under the speaker's name (set_picture), or null.
var _picture: Control = null


func _ready() -> void:
	anchor_left = 0.08
	anchor_right = 0.92
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_right = 0.0
	offset_top = -HEIGHT
	offset_bottom = -14.0
	# With many choices the panel needs more room: grow upward, never off the
	# bottom of the screen.
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	visible = false
	theme = RomaStyle.theme()
	add_theme_stylebox_override("panel", RomaStyle.panel_box(14.0))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	_portrait = Portrait.new()
	_portrait.visible = false
	row.add_child(_portrait)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(box)

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 10)
	box.add_child(heading)
	_name_label = RomaStyle.label(21, RomaStyle.GOLD, RomaStyle.bold())
	heading.add_child(_name_label)
	_role_label = RomaStyle.label(13, RomaStyle.FADED)
	_role_label.size_flags_vertical = Control.SIZE_SHRINK_END
	heading.add_child(_role_label)
	_rule = HSeparator.new()
	box.add_child(_rule)

	_text_label = RichTextLabel.new()
	_text_label.bbcode_enabled = true
	_text_label.fit_content = true
	_text_label.scroll_active = false
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(0, 56)
	_text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text_label.add_theme_font_size_override("normal_font_size", 16)
	box.add_child(_text_label)

	_options = VBoxContainer.new()
	_options.add_theme_constant_override("separation", 3)
	box.add_child(_options)


func _draw() -> void:
	RomaStyle.trim(self, size)


## options: a list of {"label": "button text", "call": function to run}.
## leave_label: text of the last button, which closes the panel.
## on_leave: runs if the player closes the panel (leave button, E or Esc)
## rather than choosing an option.
func open(speaker: String, text: String, options: Array, leave_label: String = "Leave   [E]", on_leave: Callable = Callable()) -> void:
	is_open = true
	_on_leave = on_leave
	_drop_picture()
	_name_label.text = speaker
	_show_speaker(speaker)
	set_body(text)
	set_choices(options, leave_label)
	visible = true


func _show_speaker(speaker: String) -> void:
	var who: Dictionary = find_speaker.call(speaker) if find_speaker.is_valid() else {}
	_portrait.visible = not who.is_empty()
	_role_label.text = who.get("role", "")
	if not who.is_empty():
		_portrait.show_person(who["person"], who["mood"])


## Presses the n-th choice (0 = the first), as its number key does. The leave
## button is not a numbered choice.
func choose(n: int) -> void:
	if not is_open or n < 0 or n >= _options.get_child_count() - 1:
		return
	var b := _options.get_child(n) as Button
	if not b.disabled:
		b.pressed.emit()


## Changes what the open box says, keeping its picture and buttons.
func set_body(text: String) -> void:
	_body = text
	_text_label.text = marked(text)


## Changes the buttons of the open box. An option with "disabled" cannot be
## pressed yet.
func set_choices(options: Array, leave_label: String) -> void:
	for c in _options.get_children():
		_options.remove_child(c)
		c.queue_free()
	for o: Dictionary in options:
		_add_button(o["label"], o["call"])
		if o.get("disabled", false):
			(_options.get_child(-1) as Button).disabled = true
	_add_button(leave_label, close)
	_fit.call_deferred()


## Shows a drawing above what is said. It goes when the box shows something else.
func set_picture(picture: Control) -> void:
	_drop_picture()
	_picture = picture
	var box := _rule.get_parent()
	box.add_child(picture)
	box.move_child(picture, _rule.get_index() + 1)
	_fit.call_deferred()


func picture() -> Control:
	return _picture


func _drop_picture() -> void:
	if _picture != null:
		_picture.get_parent().remove_child(_picture)
		_picture.queue_free()
		_picture = null
	_fit.call_deferred()


## Sizes the box to what is in it now: the usual height, or taller, growing
## upward. Godot only grows a box when what it needs changes, so one tall
## picture swapped for another would otherwise hang off the screen.
func _fit() -> void:
	offset_top = offset_bottom
	offset_top = -HEIGHT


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
	_drop_picture()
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
	_number_button(b, _options.get_child_count())
	_colour_button(b)


## The first nine choices can be picked with the number keys; the number is
## shown on the button. (The leave button, added last, is given none.)
func _number_button(b: Button, number: int) -> void:
	for state_name: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var style := b.get_theme_stylebox(state_name).duplicate() as StyleBox
		style.content_margin_left = 34.0
		b.add_theme_stylebox_override(state_name, style)
	if number > 9 or b.pressed.is_connected(close):
		return
	var cap := RomaStyle.label(12, RomaStyle.INK, RomaStyle.bold())
	cap.text = str(number)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.add_theme_stylebox_override("normal", RomaStyle.box(RomaStyle.PARCHMENT, RomaStyle.BRONZE, 1, 0.0, 3))
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	cap.offset_left = 8.0
	cap.offset_right = 26.0
	cap.offset_top = -9.0
	cap.offset_bottom = 9.0
	b.add_child(cap)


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
