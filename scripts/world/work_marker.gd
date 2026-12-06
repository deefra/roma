class_name WorkMarker
extends Node2D
## A bobbing gold arrow over the place the player is meant to go during a shift
## worked by hand (world/player_work.gd).


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var bob := sin(Time.get_ticks_msec() / 200.0) * 3.0
	var tip := Vector2(0, -8 + bob)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-7, -12), tip + Vector2(7, -12)]), Color("#ffd24a"))
	draw_polyline(PackedVector2Array([tip, tip + Vector2(-7, -12), tip + Vector2(7, -12), tip]), Color("#5a3a1e"), 1.5)
