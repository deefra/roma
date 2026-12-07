class_name RiverBoat
extends Node2D
## A cargo boat tied up on the river (placeholder art).


func _draw() -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(-34, -8), Vector2(34, -8), Vector2(24, 8), Vector2(-24, 8)]), Color("#6b4a2b"))
	draw_line(Vector2(0, -8), Vector2(0, -34), Color("#4a3426"), 2.0)  # mast
	for i in 4:
		draw_circle(Vector2(-18 + i * 12, -10), 5.0, Color("#d9c58f"))  # sacks
