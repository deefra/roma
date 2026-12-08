class_name Hud
extends Control
## The on-screen text during play: the status block (top left), the hint line
## (bottom) and short messages that fade out ("toasts", top centre). Several
## messages at once are stacked, newest on top, so none erases another.

var _status: Label
var _prompt: Label
var _toast: Label
## The messages on screen, newest first: {"text", "time" (real seconds left)}.
var _messages: Array[Dictionary] = []
const MAX_MESSAGES := 4


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_status = _make_label(15)
	_status.position = Vector2(12, 8)

	_prompt = _make_label(15)
	_prompt.anchor_left = 0.0
	_prompt.anchor_right = 1.0
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.offset_top = -44.0
	_prompt.offset_bottom = -14.0
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Long hints wrap onto a second line (upward) instead of running off screen.
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN

	_toast = _make_label(17)
	_toast.anchor_left = 0.0
	_toast.anchor_right = 1.0
	_toast.offset_top = 56.0
	_toast.offset_bottom = 110.0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.add_theme_color_override("font_color", Color("#ffe9a8"))


func set_status(text: String) -> void:
	_status.text = text


func set_prompt(text: String) -> void:
	_prompt.text = text


## The hint line would lie across the dialogue box, so it is hidden under one.
func show_prompt(shown: bool) -> void:
	_prompt.visible = shown


## Shows a message for a few real seconds. An empty one clears them all.
func toast(msg: String, seconds: float = 4.0) -> void:
	if msg == "":
		_messages.clear()
	else:
		# Said again: it moves to the top instead of showing twice.
		_messages = _messages.filter(func(m: Dictionary) -> bool: return m["text"] != msg)
		_messages.push_front({"text": msg, "time": seconds})
		if _messages.size() > MAX_MESSAGES:
			_messages.resize(MAX_MESSAGES)
	_show_messages()


## What the messages on screen say, newest first.
func toast_text() -> String:
	return _toast.text


func _show_messages() -> void:
	_toast.text = "\n".join(_messages.map(func(m: Dictionary) -> String: return m["text"]))


func _process(delta: float) -> void:
	if _messages.is_empty():
		return
	for m in _messages:
		m["time"] -= delta
	var before := _messages.size()
	_messages = _messages.filter(func(m: Dictionary) -> bool: return m["time"] > 0.0)
	if _messages.size() != before:
		_show_messages()


func _make_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l
