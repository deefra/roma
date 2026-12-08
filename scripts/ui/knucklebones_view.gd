class_name KnucklebonesView
extends Control
## The picture of a game of knucklebones, shown inside the conversation box:
## the bones each player throws and the coins in the pool. It only shows what
## systems/knucklebones.gd has already decided, but one player at a time and
## one bone at a time, so the result is not known until it has landed
## (gambling.json, reveal). A click shows the rest at once.

## A step of the round has settled (its place in the list given to show_table).
signal landed(step: int)
## Everything has been shown.
signal finished

const BONE := Vector2(30, 38)
const GAP := 8.0
const ROW_HEIGHT := 44.0
const LABEL_WIDTH := 170.0

const IVORY := Color("#e8dcc0")
const EDGE := Color("#6b5a3e")
const PAY := Color("#c4553f")
const GOLD := Color("#ffd24a")
const INK := Color("#2b2417")

var _names: Array = []
## Bones that have settled, by row.
var _bones: Dictionary = {}
## {"row": which player, "bones": [faces] or empty, "pool": the pool after it}
var _steps: Array = []
## The step being shown, and for how long (real seconds).
var _step := 0
var _age := 0.0
var _pool := 0
var _stake := 1


func show_table(names: Array, steps: Array, pool: int, stake: int) -> void:
	_names = names
	_steps = steps
	_pool = pool
	_stake = stake
	_bones.clear()
	_step = 0
	_age = 0.0
	custom_minimum_size = Vector2(0, maxf(ROW_HEIGHT * names.size(), 100.0) + 6.0)
	set_process(busy())
	queue_redraw()


## True while there is still something to show.
func busy() -> bool:
	return _step < _steps.size()


## Shows the rest at once.
func hurry() -> void:
	while busy():
		_land()
		_step += 1
	_done()


func _ready() -> void:
	set_process(busy())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and busy():
		hurry()


func _process(delta: float) -> void:
	if not busy():
		return
	var cfg: Dictionary = Content.gambling["reveal"]
	var before := _age
	_age += delta
	var bones: Array = _steps[_step]["bones"]
	var settle := _settle_time(bones)
	if before <= settle and _age > settle:
		_land()
	var pause := float(cfg["venus_pause" if not bones.is_empty() and Knucklebones.is_venus(bones) else "pause"])
	if _age > settle + pause:
		_step += 1
		_age = 0.0
		if not busy():
			_done()
	queue_redraw()


## How long until the last bone of a throw has settled.
func _settle_time(bones: Array) -> float:
	if bones.is_empty():
		return 0.0
	var cfg: Dictionary = Content.gambling["reveal"]
	return float(cfg["tumble"]) + float(cfg["bone_gap"]) * (bones.size() - 1)


func _land() -> void:
	var step: Dictionary = _steps[_step]
	if not step["bones"].is_empty():
		_bones[step["row"]] = step["bones"]
	_pool = step["pool"]
	queue_redraw()
	landed.emit(_step)


func _done() -> void:
	set_process(false)
	queue_redraw()
	finished.emit()


func _draw() -> void:
	var font := get_theme_default_font()
	var cfg: Dictionary = Content.gambling["reveal"]
	# The flat stone they throw on.
	var board := Rect2(LABEL_WIDTH - 12.0, 0, int(Content.gambling["bones"]) * (BONE.x + GAP) + 16.0, ROW_HEIGHT * _names.size() + 4.0)
	draw_rect(board, Color("#55493a"))
	draw_rect(board, RomaStyle.BRONZE, false, 1.5)
	for r in _names.size():
		var y := r * ROW_HEIGHT + 4.0
		var throwing: bool = busy() and _steps[_step]["row"] == r and not _steps[_step]["bones"].is_empty()
		draw_string(font, Vector2(0, y + 24), _names[r], HORIZONTAL_ALIGNMENT_LEFT, LABEL_WIDTH, 15, GOLD if throwing else Color.WHITE)
		var bones: Array = _steps[_step]["bones"] if throwing else _bones.get(r, [])
		for i in int(Content.gambling["bones"]):
			var at := Vector2(LABEL_WIDTH + i * (BONE.x + GAP), y)
			if bones.is_empty():
				_draw_bone(font, at, "", EDGE)
			elif throwing and _age < float(cfg["tumble"]) + float(cfg["bone_gap"]) * i:
				var names: Array = Content.gambling["face_names"]
				var hop := Vector2(0, -6.0 * absf(sin(_age * 18.0 + i)))
				_draw_bone(font, at + hop, names[(int(_age * 16.0) + i + r) % names.size()], EDGE)
			else:
				var face: int = bones[i]
				# Gold only once all four are down: a Venus is not known before.
				var all_down: bool = not throwing or _age >= _settle_time(bones)
				var venus := all_down and Knucklebones.is_venus(bones)
				var edge := GOLD if venus else (PAY if Knucklebones.marks([face]) > 0 else EDGE)
				_draw_bone(font, at, _name_of(face), edge)
	_draw_pool(font, LABEL_WIDTH + int(Content.gambling["bones"]) * (BONE.x + GAP) + 40.0)


## A knucklebone: waisted, with the number it shows. A red rim costs a stake, a
## gold one is part of a Venus.
func _draw_bone(font: Font, at: Vector2, face: String, edge: Color) -> void:
	var w := BONE.x
	var h := BONE.y
	var outline := PackedVector2Array([
		at + Vector2(w * 0.12, 0), at + Vector2(w * 0.5, h * 0.09), at + Vector2(w * 0.88, 0),
		at + Vector2(w, h * 0.16), at + Vector2(w * 0.84, h * 0.5), at + Vector2(w, h * 0.84),
		at + Vector2(w * 0.88, h), at + Vector2(w * 0.5, h * 0.91), at + Vector2(w * 0.12, h),
		at + Vector2(0, h * 0.84), at + Vector2(w * 0.16, h * 0.5), at + Vector2(0, h * 0.16)])
	draw_colored_polygon(outline, IVORY)
	outline.append(outline[0])
	draw_polyline(outline, edge, 2.5, true)
	draw_string(font, at + Vector2(0, h * 0.5 + 5), face, HORIZONTAL_ALIGNMENT_CENTER, w, 14, INK)


func _draw_pool(font: Font, x: float) -> void:
	draw_string(font, Vector2(x, 24), Content.say("bones.pool", {"pool": Money.text(_pool)}), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, GOLD)
	for i in mini(_pool / _stake, 40):
		var at := Vector2(x + 8 + (i % 10) * 14.0, 44 + floorf(i / 10.0) * 14.0)
		draw_circle(at, 6.0, Color("#b08d4a"))
		draw_arc(at, 6.0, 0, TAU, 16, EDGE, 1.0, true)


func _name_of(face: int) -> String:
	var faces: Array = Content.gambling["faces"]
	for i in faces.size():
		if int(faces[i]) == face:
			return Content.gambling["face_names"][i]
	return str(face)
