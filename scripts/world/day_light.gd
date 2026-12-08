class_name DayLight
extends Node2D
## The light of the day over the town: warm at morning and evening, blue and
## dim at night, with lamplight in windows and doorways. The colour for each
## hour is in data/map.json ("light").
## There are no street lamps: at night the only light comes from indoors.
## SIMPLIFIED: the sun rises and sets at the same hours all year.

## Lamps burning in the small hours are only a few.
const LATE_FROM := 22.0
const LATE_UNTIL := 4.5

var _world := Vector2.ZERO
var _lamps: Array = []
var _hours: Array = []
var _shade: Node2D
var _glow: Node2D
var _spot: GradientTexture2D
var _colour := Color.WHITE
var _late := false
var _shown_step := -1


func _init() -> void:
	z_index = 50
	_shade = _layer(CanvasItemMaterial.BLEND_MODE_MUL)
	_glow = _layer(CanvasItemMaterial.BLEND_MODE_ADD)
	_shade.draw.connect(_draw_shade)
	_glow.draw.connect(_draw_glow)
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	_spot = GradientTexture2D.new()
	_spot.gradient = fade
	_spot.fill = GradientTexture2D.FILL_RADIAL
	_spot.fill_from = Vector2(0.5, 0.5)
	_spot.fill_to = Vector2(0.5, 0.0)


func _layer(blend: CanvasItemMaterial.BlendMode) -> Node2D:
	var node := Node2D.new()
	var material_ := CanvasItemMaterial.new()
	material_.blend_mode = blend
	node.material = material_
	add_child(node)
	return node


## hours: [[hour, "#colour"], ...] from midnight to midnight.
func setup(world: Vector2, lamps: Array, hours: Array) -> void:
	_world = world
	_lamps = lamps
	_hours = hours
	_shown_step = -1


## The colour of the light at an hour of the day (0 to 24).
func colour_at(hour: float) -> Color:
	for i in range(1, _hours.size()):
		var to: float = _hours[i][0]
		if hour <= to:
			var from: float = _hours[i - 1][0]
			var t := 0.0 if to <= from else (hour - from) / (to - from)
			return Color(String(_hours[i - 1][1])).lerp(Color(String(_hours[i][1])), t)
	return Color.WHITE


func show_minute(minute: float) -> void:
	var step := int(minute / 4.0)
	if step == _shown_step:
		return
	_shown_step = step
	var hour := minute / 60.0
	_colour = colour_at(hour)
	_late = hour >= LATE_FROM or hour < LATE_UNTIL
	_shade.queue_redraw()
	_glow.queue_redraw()


func _draw_shade() -> void:
	_shade.draw_rect(Rect2(Vector2.ZERO, _world), _colour)


## Lamps show more the darker it gets.
func _draw_glow() -> void:
	var dark := clampf((0.86 - _colour.get_luminance()) / 0.34, 0.0, 1.0)
	if dark <= 0.0:
		return
	for lamp: Dictionary in _lamps:
		if _late and not lamp["late"]:
			continue
		var size: float = lamp["size"]
		var at: Vector2 = lamp["at"]
		_glow.draw_texture_rect(_spot, Rect2(at - Vector2(size, size), Vector2(size, size) * 2.0), false, Color(1.0, 0.62, 0.24, 0.6 * dark))
		_glow.draw_rect(Rect2(at - Vector2(2, 3), Vector2(4, 6)), Color(1.0, 0.75, 0.35, 0.55 * dark))
