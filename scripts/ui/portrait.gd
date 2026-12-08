class_name Portrait
extends Control
## A head-and-shoulders picture of the person speaking, drawn in code. Their
## clothes are the colours they wear on the map; face and hair are picked from
## their id, so each person always looks the same. Their face shows how they
## feel about the player: warm, plain or cold.
## Men are shown clean-shaven. VERIFY: that this was the usual custom in the
## late Republic.

const SIZE := Vector2(86, 106)
const SKIN: Array[Color] = [Color("#e8c19a"), Color("#d9a878"), Color("#c99468"), Color("#efcdac")]
const HAIR: Array[Color] = [Color("#241812"), Color("#3d2616"), Color("#5a3820"), Color("#1b1412"), Color("#6e665e")]
const LIP := Color("#8a4436")

var _who: Character = null
## 1 warm, 0 plain, -1 cold.
var _mood := 0


func _init() -> void:
	custom_minimum_size = SIZE
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN


## What someone looks like, the same here and on the map: skin, hair, whether a
## woman, and a number to pick other details with.
static func looks(who: Character) -> Dictionary:
	var seed_of := absi(hash(who.id if who.id != "" else who.name))
	var hair: Color = HAIR[(seed_of / 7) % HAIR.size()]
	return {"seed": seed_of, "skin": SKIN[seed_of % SKIN.size()], "hair": hair, "woman": who.sex == "female"}


func show_person(who: Character, mood: int) -> void:
	_who = who
	_mood = mood
	queue_redraw()


func _draw() -> void:
	if _who == null:
		return
	var look := looks(_who)
	var seed_of: int = look["seed"]
	var skin: Color = look["skin"]
	var hair: Color = look["hair"]
	var woman: bool = look["woman"]
	var wide := 15.0 + float((seed_of / 11) % 4)

	# The niche behind them.
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color("#4a3524"))
	draw_circle(Vector2(43, 42), 36.0, Color("#5d442d"))

	if woman:
		draw_circle(Vector2(43, 44), wide + 7.0, hair)
		draw_circle(Vector2(43, 22), 10.0, hair)  # hair tied up

	# Shoulders and tunic.
	var tunic := Color(_who.tunic)
	draw_colored_polygon(PackedVector2Array([Vector2(10, 106), Vector2(15, 82), Vector2(32, 72), Vector2(54, 72), Vector2(71, 82), Vector2(76, 106)]), tunic)
	if _who.stripe != "":
		for x: float in [26.0, 56.0]:
			draw_rect(Rect2(x, 76, 4, 30), Color(_who.stripe))
	draw_rect(Rect2(37, 60, 12, 16), skin.darkened(0.12))  # neck
	draw_colored_polygon(PackedVector2Array([Vector2(34, 72), Vector2(52, 72), Vector2(43, 82)]), skin.darkened(0.12))

	# Head.
	var head := PackedVector2Array()
	for k in 28:
		var a := TAU * k / 28.0
		var jaw := 1.0 - 0.16 * maxf(0.0, sin(a))
		head.append(Vector2(43, 45) + Vector2(cos(a) * wide * jaw, sin(a) * 21.0))
	draw_colored_polygon(head, skin)
	for ear: float in [-wide, wide]:
		draw_circle(Vector2(43 + ear, 47), 3.5, skin)

	# Hair over the forehead.
	var style := (seed_of / 13) % 3
	var top := PackedVector2Array()
	for k in 15:
		var a := PI + PI * k / 14.0
		top.append(Vector2(43, 40) + Vector2(cos(a) * (wide + 1.5), sin(a) * 18.5))
	var fringe: Array = [
		[Vector2(wide - 1.5, -7), Vector2(6, -12), Vector2(-6, -11), Vector2(-wide + 1.5, -7)],
		[Vector2(wide - 3, -3), Vector2(4, -10), Vector2(-3, -6), Vector2(-wide + 3, -9)],
		[Vector2(wide - 5, -11), Vector2(0, -14), Vector2(-wide + 5, -11), Vector2(-wide, -4)]][style]
	if woman:
		fringe = [Vector2(wide, -2), Vector2(2, -13), Vector2(-2, -13), Vector2(-wide, -2)]
	for p: Vector2 in fringe:
		top.append(Vector2(43, 40) + p)
	draw_colored_polygon(top, hair)

	# Face.
	for x: float in [-6.5, 6.5]:
		draw_circle(Vector2(43 + x, 45), 2.6, Color("#f4ece0"))
		draw_circle(Vector2(43 + x, 45.3), 1.5, Color("#2a1c12"))
		var inner: float = 43 + x - signf(x) * 3.5
		var outer: float = 43 + x + signf(x) * 3.5
		var lift := -2.0 if _mood < 0 else 0.0
		draw_line(Vector2(inner, 40.0 - lift), Vector2(outer, 40.0 + lift * 0.5 - (1.0 if _mood > 0 else 0.0)), hair.darkened(0.2), 1.8, true)
	draw_polyline(PackedVector2Array([Vector2(43, 46), Vector2(41, 54), Vector2(44, 55)]), skin.darkened(0.3), 1.4, true)
	var curve := 3.0 * _mood
	draw_polyline(PackedVector2Array([Vector2(37, 60.0 - curve * 0.5), Vector2(40, 60.0 + curve * 0.4), Vector2(46, 60.0 + curve * 0.4), Vector2(49, 60.0 - curve * 0.5)]), LIP, 1.8, true)

	draw_rect(Rect2(Vector2.ZERO, SIZE), RomaStyle.BRONZE, false, 2.0)
	draw_rect(Rect2(Vector2(3, 3), SIZE - Vector2(6, 6)), Color(RomaStyle.GOLD, 0.45), false, 1.0)
