class_name Hud
extends Control
## The on-screen text during play: the status block (top left), the hint line
## (bottom) and short messages that fade out ("toasts", top centre).

var _status: Label
var _prompt: Label
var _toast: Label
var _toast_time := 0.0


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


## Shows a message for a few real seconds.
func toast(msg: String, seconds: float = 4.0) -> void:
	_toast.text = msg
	_toast_time = seconds


func _process(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0:
			_toast.text = ""


func _make_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l
