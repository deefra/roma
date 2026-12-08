class_name Ambience
extends Node2D
## The small things that move: glints on the water and smoke from the ovens.
## Only for the eye.

const FRAME_SECONDS := 0.12

var _water: Array[Rect2] = []
var _pool := Vector2.ZERO
var _smoke: Array[Vector2] = []
var _time := 0.0
var _age := 0.0


func setup(water: Array[Rect2], pool: Vector2, smoke: Array[Vector2]) -> void:
	_water = water
	_pool = pool
	_smoke = smoke
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	_age += delta
	if _age >= FRAME_SECONDS:
		_age = 0.0
		queue_redraw()


func _draw() -> void:
	for r in _water:
		var x := r.position.x + 20.0
		var k := 0
		while x < r.end.x:
			var y := r.position.y + 11.0 + float((k * 13) % int(maxf(r.size.y - 18.0, 1.0)))
			var drift := fposmod(_time * (6.0 + k % 3 * 2.0) + k * 17.0, 60.0)
			var shine := 0.10 + 0.22 * absf(sin(_time * 1.3 + k * 1.7))
			draw_line(Vector2(x + drift, y), Vector2(x + drift + 18.0, y), Color(1, 1, 1, shine), 1.5)
			x += 62.0
			k += 1
	for k in 3:
		var t := fposmod(_time * 0.35 + k / 3.0, 1.0)
		draw_arc(_pool, 3.0 + t * 17.0, 0.0, TAU, 24, Color(1, 1, 1, 0.35 * (1.0 - t)), 1.0)
	for at in _smoke:
		draw_rect(Rect2(at + Vector2(-5, -2), Vector2(10, 7)), Color("#7a6552"))
		draw_rect(Rect2(at + Vector2(-3, -2), Vector2(6, 3)), Color("#2c1d12"))
		for k in 5:
			var t := fposmod(_time * 0.22 + k / 5.0, 1.0)
			var puff := at + Vector2(t * 16.0 + sin(_time + k * 2.0) * 3.0 * t, -4.0 - t * 38.0)
			draw_circle(puff, 3.0 + t * 6.0, Color(0.86, 0.84, 0.8, 0.45 * (1.0 - t)))
