class_name MapPainter
extends RefCounted
## Draws the district: ground, streets, the Forum, buildings, stalls and the
## things lying about. Only looks: where walls and doors are is decided by
## city_map.gd, and nothing here changes it. What kind of building, stall or
## object goes where comes from data/map.json.
##
## VERIFY (appearance, not checked against the sources): streets paved with
## dark stone blocks, the Forum paved in pale slabs, the look of the Curia and
## of the temple in the late Republic, painted lower walls on houses.

const BUILDING_STYLES: Array[String] = ["temple", "curia", "domus", "insula", "shop", "warehouse"]
const STALL_LOOKS: Array[String] = ["loaves", "amphorae", "fish", "cloth", "vegetables", "pots"]
const SCENERY_KINDS: Array[String] = ["pine", "cypress", "bush", "amphorae", "sacks", "crates", "logs"]

const WOOD := Color("#6b4a2e")
const DARK := Color("#2c1d12")
const STONE := Color("#b9ad94")
## Pixels of the world covered by one pixel of the ground picture.
const GROUND_GRAIN := 4


## A speckled picture of the whole ground: beaten earth, with grass where
## little walks. Made once when the map is built.
static func ground_texture(world: Vector2, earth: Color, grass: Color) -> ImageTexture:
	var w := ceili(world.x / GROUND_GRAIN)
	var h := ceili(world.y / GROUND_GRAIN)
	var image := Image.create(w, h, false, Image.FORMAT_RGB8)
	var patches := FastNoiseLite.new()
	patches.seed = 7
	patches.frequency = 0.022
	var fine := FastNoiseLite.new()
	fine.seed = 21
	fine.frequency = 0.45
	for x in w:
		for y in h:
			var n := patches.get_noise_2d(x, y) + fine.get_noise_2d(x, y) * 0.18
			var c := grass if n > 0.12 else earth
			c = c.darkened(0.06) if fine.get_noise_2d(y, x) > 0.28 else (c.lightened(0.05) if fine.get_noise_2d(y, x) < -0.3 else c)
			image.set_pixel(x, y, c)
	return ImageTexture.create_from_image(image)


## A repeatable "random" number from 0 to 1 for a spot.
static func chance(x: int, y: int) -> float:
	return float(absi(((x * 73856093) ^ (y * 19349663))) % 1000) / 1000.0


static func water(on: CanvasItem, r: Rect2, colour: Color) -> void:
	on.draw_rect(r, colour)
	on.draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.45), Vector2(r.size.x, r.size.y * 0.55)), colour.darkened(0.12))
	# The stone edge of the bank.
	var x := r.position.x
	var k := 0
	while x < r.end.x:
		var width := 18.0 + 14.0 * chance(k, 3)
		on.draw_rect(Rect2(x, r.position.y - 6, width - 1.5, 9), STONE.darkened(0.15 * chance(k, 9)))
		x += width
		k += 1
	on.draw_rect(Rect2(r.position.x, r.position.y + 3, r.size.x, 3), Color(0, 0, 0, 0.25))


## A street of irregular dark paving stones between pale kerbs.
static func road(on: CanvasItem, r: Rect2, colour: Color, others: Array) -> void:
	on.draw_rect(r, colour.darkened(0.18))
	var step := 15.0
	var cols := ceili(r.size.x / step)
	var rows := ceili(r.size.y / step)
	var corner := func(i: int, j: int) -> Vector2:
		var p := r.position + Vector2(i, j) * step
		if i > 0 and i < cols:
			p.x += (chance(int(p.x), int(p.y)) - 0.5) * 9.0
		if j > 0 and j < rows:
			p.y += (chance(int(p.y), int(p.x)) - 0.5) * 9.0
		return p.clamp(r.position, r.end)
	for i in cols:
		for j in rows:
			var points := PackedVector2Array([corner.call(i, j), corner.call(i + 1, j), corner.call(i + 1, j + 1), corner.call(i, j + 1)])
			var centre := (points[0] + points[1] + points[2] + points[3]) / 4.0
			for k in 4:
				points[k] = points[k].move_toward(centre, 0.7)
			if Geometry2D.triangulate_polygon(points).is_empty():
				continue
			var shade := chance(i * 7 + int(r.position.x), j * 13 + int(r.position.y))
			on.draw_colored_polygon(points, colour.darkened(0.04).lerp(colour.lightened(0.09), shade))
	# Kerbs along the long sides, broken where another street crosses.
	var down := r.size.y > r.size.x
	var length := r.size.y if down else r.size.x
	for side in 2:
		var at := 0.0
		while at < length:
			var piece := Rect2(r.position + Vector2(side * (r.size.x - 5.0), at), Vector2(5, 15)) if down \
				else Rect2(r.position + Vector2(at, side * (r.size.y - 5.0)), Vector2(15, 5))
			var crossing := false
			for other: Rect2 in others:
				if other != r and other.intersects(piece):
					crossing = true
					break
			if not crossing:
				on.draw_rect(piece.grow(-0.5), STONE.darkened(0.1 * chance(int(at), side)))
			at += 16.0


## The Forum: pale slabs and a stone basin.
static func plaza(on: CanvasItem, r: Rect2, colour: Color, pool: Vector2) -> void:
	on.draw_rect(r.grow(5), colour.darkened(0.3))
	var slab := Vector2(40, 30)
	var row := 0
	var y := r.position.y
	while y < r.end.y:
		var x := r.position.x - (slab.x * 0.5 if row % 2 == 1 else 0.0)
		while x < r.end.x:
			var piece := Rect2(x, y, slab.x, slab.y).intersection(r)
			if piece.has_area():
				on.draw_rect(piece.grow(-0.6), colour.darkened(0.07 * chance(int(x), int(y))).lightened(0.05 * chance(int(y), int(x))))
			x += slab.x
		y += slab.y
		row += 1
	on.draw_circle(pool + Vector2(2, 4), 33.0, Color(0, 0, 0, 0.18))
	on.draw_circle(pool, 32.0, STONE.darkened(0.12))
	on.draw_circle(pool, 28.0, STONE.lightened(0.15))
	on.draw_circle(pool, 22.0, Color("#3f7894"))
	on.draw_circle(pool + Vector2(0, 2), 19.0, Color("#5a98b8"))
	for k in 8:
		var a := TAU * k / 8.0
		on.draw_line(pool + Vector2.from_angle(a) * 22.5, pool + Vector2.from_angle(a) * 31.5, STONE.darkened(0.3), 1.0)


## One building. Adds the places lamplight shows after dark to `lamps`
## ({"at", "size", "late": still lit late at night}).
static func building(on: CanvasItem, r: Rect2, style: String, wall: Color, roof: Color, lamps: Array) -> void:
	on.draw_rect(Rect2(r.position + Vector2(7, 9), r.size), Color(0, 0, 0, 0.22))
	var front_height := clampf(r.size.y * 0.42, 28.0, 96.0)
	var top := Rect2(r.position, Vector2(r.size.x, r.size.y - front_height))
	var front := Rect2(r.position.x, top.end.y, r.size.x, front_height)
	on.draw_rect(front, wall)
	on.draw_rect(Rect2(front.position, Vector2(front.size.x, 6)), Color(0, 0, 0, 0.28))  # under the eaves
	match style:
		"temple":
			_temple(on, top, front, wall, roof, lamps)
		"curia":
			_gable(on, top, roof)
			_curia_front(on, front, wall, lamps)
		"domus":
			_court_roof(on, top, roof)
			_domus_front(on, front, wall, roof, lamps)
		"insula":
			_gable(on, top, roof)
			_insula_front(on, front, wall, lamps)
		"warehouse":
			_gable(on, top, roof)
			_warehouse_front(on, front, wall, lamps)
		_:
			_gable(on, top, roof)
			_shop_front(on, front, wall, roof, lamps)
	on.draw_rect(r, Color(DARK, 0.65), false, 1.5)


## A tiled roof with its ridge running across.
static func _gable(on: CanvasItem, r: Rect2, roof: Color) -> void:
	# A small roof is a single slope.
	if r.size.y < 40.0:
		_tiles(on, r, roof.lightened(0.18), true)
		on.draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), roof.darkened(0.2))
		on.draw_rect(Rect2(r.position.x - 3, r.end.y - 3, r.size.x + 6, 4), roof.darkened(0.4))
		return
	var half := r.size.y * 0.5
	_tiles(on, Rect2(r.position, Vector2(r.size.x, half)), roof.lightened(0.14), true)
	_tiles(on, Rect2(r.position + Vector2(0, half), Vector2(r.size.x, half)), roof.darkened(0.06), true)
	on.draw_rect(Rect2(r.position + Vector2(0, half - 2.5), Vector2(r.size.x, 5)), roof.darkened(0.3))
	var x := r.position.x + 5.0
	while x < r.end.x - 4.0:
		on.draw_circle(Vector2(x, r.position.y + half), 2.6, roof.lightened(0.1))
		x += 9.0
	on.draw_rect(Rect2(r.position.x - 2, r.end.y - 3, r.size.x + 4, 4), roof.darkened(0.4))


## Rows of roof tiles, running down the slope (or across it).
static func _tiles(on: CanvasItem, r: Rect2, colour: Color, down: bool) -> void:
	on.draw_rect(r, colour)
	var length := r.size.x if down else r.size.y
	var at := 4.0
	while at < length:
		var a := r.position + (Vector2(at, 0) if down else Vector2(0, at))
		var b := a + (Vector2(0, r.size.y) if down else Vector2(r.size.x, 0))
		var side := Vector2(1.6, 0) if down else Vector2(0, 1.6)
		on.draw_line(a, b, colour.darkened(0.25), 2.0)
		on.draw_line(a + side, b + side, colour.lightened(0.14), 1.0)
		at += 8.0


## A house roof sloping in to the opening over the atrium, with the rain basin.
static func _court_roof(on: CanvasItem, r: Rect2, roof: Color) -> void:
	var hole := Rect2(r.position + r.size * Vector2(0.34, 0.3), r.size * Vector2(0.32, 0.4))
	var o := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var i := [hole.position, Vector2(hole.end.x, hole.position.y), hole.end, Vector2(hole.position.x, hole.end.y)]
	var shades: Array[Color] = [roof.lightened(0.16), roof.darkened(0.14), roof.darkened(0.04), roof.lightened(0.04)]
	for k in 4:
		var slope := PackedVector2Array([o[k], o[(k + 1) % 4], i[(k + 1) % 4], i[k]])
		on.draw_colored_polygon(slope, shades[k])
		var count := int((o[(k + 1) % 4] - o[k]).length() / 9.0)
		for n in range(1, count):
			var t := float(n) / count
			on.draw_line(o[k].lerp(o[(k + 1) % 4], t), i[k].lerp(i[(k + 1) % 4], t), shades[k].darkened(0.22), 1.5)
	for k in 4:
		on.draw_line(o[k], i[k], roof.darkened(0.35), 3.0)
	on.draw_rect(hole.grow(3), roof.darkened(0.42))
	on.draw_rect(hole, Color("#a8906c"))
	var basin := hole.grow_individual(-hole.size.x * 0.22, -hole.size.y * 0.22, -hole.size.x * 0.22, -hole.size.y * 0.22)
	on.draw_rect(basin.grow(3), STONE.lightened(0.15))
	on.draw_rect(basin, Color("#4f8aa8"))


static func _door(on: CanvasItem, front: Rect2, width: float, height: float, lamps: Array, colour: Color = WOOD) -> void:
	var d := Rect2(front.get_center().x - width * 0.5, front.end.y - height, width, height)
	on.draw_rect(d.grow_individual(3, 3, 3, 0), STONE.lightened(0.1))
	on.draw_rect(d, colour)
	on.draw_line(Vector2(d.get_center().x, d.position.y), Vector2(d.get_center().x, d.end.y), colour.darkened(0.45), 1.5)
	for x: float in [-3.0, 3.0]:
		on.draw_circle(Vector2(d.get_center().x + x, d.get_center().y + 2), 1.2, Color("#d9ab55"))
	lamps.append({"at": Vector2(d.get_center().x, d.end.y), "size": 34.0, "late": false})


## A small unglazed window with a shutter beside it.
static func _window(on: CanvasItem, at: Vector2, size: Vector2, lamps: Array, lit: bool, late: bool) -> void:
	var w := Rect2(at - size * 0.5, size)
	on.draw_rect(w.grow(1.5), STONE.darkened(0.2))
	on.draw_rect(w, DARK)
	on.draw_rect(Rect2(w.position, Vector2(size.x * 0.42, size.y)), WOOD.lightened(0.08))
	if lit:
		lamps.append({"at": at + Vector2(size.x * 0.2, 0), "size": size.y * 1.7, "late": late})


static func _insula_front(on: CanvasItem, front: Rect2, wall: Color, lamps: Array) -> void:
	var storeys := 2 if front.size.y > 70.0 else 1
	var ground_top := front.end.y - 28.0
	var upper := (ground_top - front.position.y - 6.0) / storeys
	for s in storeys:
		var y := front.position.y + 6.0 + upper * (s + 0.5)
		on.draw_line(Vector2(front.position.x, y + upper * 0.5), Vector2(front.end.x, y + upper * 0.5), wall.darkened(0.25), 2.0)
		var count := int(front.size.x / 34.0)
		for k in count:
			var x := front.position.x + front.size.x * (k + 0.5) / count
			var roll := chance(int(x), int(y))
			_window(on, Vector2(x, y), Vector2(13, minf(upper - 7.0, 16.0)), lamps, roll < 0.45, roll < 0.08)
	# Shops on the ground floor, either side of the stair door.
	for side: float in [-1.0, 1.0]:
		var width := front.size.x * 0.28
		var shop := Rect2(front.get_center().x + side * front.size.x * 0.28 - width * 0.5, ground_top + 7.0, width, front.end.y - ground_top - 7.0)
		on.draw_rect(shop, DARK.lightened(0.06))
		on.draw_rect(Rect2(shop.position.x, shop.end.y - 8, shop.size.x * 0.7, 8), WOOD.lightened(0.12))
		on.draw_rect(Rect2(shop.position.x - 3, shop.position.y - 5, shop.size.x + 6, 5), WOOD.darkened(0.15))
	_door(on, front, 18.0, 22.0, lamps)


static func _domus_front(on: CanvasItem, front: Rect2, wall: Color, roof: Color, lamps: Array) -> void:
	on.draw_rect(Rect2(front.position.x, front.end.y - 22, front.size.x, 22), roof.darkened(0.05))  # painted lower wall
	on.draw_line(Vector2(front.position.x, front.end.y - 23), Vector2(front.end.x, front.end.y - 23), Color("#d9ab55"), 1.5)
	for k: float in [0.12, 0.27, 0.73, 0.88]:
		_window(on, Vector2(front.position.x + front.size.x * k, front.position.y + front.size.y * 0.34), Vector2(11, 12), lamps, k == 0.27 or k == 0.73, false)
	var x := front.get_center().x
	for side: float in [-23.0, 17.0]:
		on.draw_rect(Rect2(x + side, front.end.y - 40, 6, 40), STONE.lightened(0.2))
	on.draw_rect(Rect2(x - 27, front.end.y - 45, 54, 6), STONE.lightened(0.28))
	_door(on, front, 24.0, 34.0, lamps)


static func _curia_front(on: CanvasItem, front: Rect2, wall: Color, lamps: Array) -> void:
	for k in 7:
		if k == 3:
			continue
		_window(on, Vector2(front.position.x + front.size.x * (k + 0.5) / 7.0, front.position.y + 24), Vector2(14, 18), lamps, k == 2 or k == 4, false)
	for k in 8:
		var x := front.position.x + 6.0 + (front.size.x - 20.0) * k / 7.0
		on.draw_rect(Rect2(x, front.position.y + 42, 8, front.size.y - 52), wall.darkened(0.1))
		on.draw_line(Vector2(x, front.position.y + 42), Vector2(x, front.end.y - 10), wall.lightened(0.25), 1.5)
	for step in 3:
		var width := 96.0 - step * 14.0
		on.draw_rect(Rect2(front.get_center().x - width * 0.5, front.end.y - 4 - step * 4, width, 4), STONE.lightened(0.08 * step))
	_door(on, Rect2(front.position, front.size - Vector2(0, 12)), 34.0, 46.0, lamps, Color("#7d5f2c"))


static func _temple(on: CanvasItem, top: Rect2, front: Rect2, wall: Color, roof: Color, lamps: Array) -> void:
	var mid := top.get_center().x
	_tiles(on, Rect2(top.position, Vector2(top.size.x * 0.5, top.size.y)), roof.lightened(0.14), false)
	_tiles(on, Rect2(mid, top.position.y, top.size.x * 0.5, top.size.y), roof.darkened(0.12), false)
	on.draw_rect(Rect2(mid - 3, top.position.y, 6, top.size.y), roof.darkened(0.35))
	var peak := Vector2(mid, top.end.y - 34)
	var gable := PackedVector2Array([Vector2(top.position.x - 3, top.end.y + 4), peak, Vector2(top.end.x + 3, top.end.y + 4)])
	on.draw_colored_polygon(gable, wall)
	on.draw_polyline(gable, roof.darkened(0.3), 5.0)
	on.draw_circle(Vector2(mid, top.end.y - 11), 8.0, Color("#d9ab55"))
	on.draw_rect(Rect2(top.position.x - 3, top.end.y + 2, top.size.x + 6, 6), STONE.lightened(0.2))
	# The shadowed porch behind the columns, then the steps up to it.
	var porch := Rect2(front.position.x + 4, front.position.y + 8, front.size.x - 8, front.size.y - 24)
	on.draw_rect(porch, wall.darkened(0.55))
	_door(on, Rect2(porch.position, porch.size), 26.0, porch.size.y - 12.0, lamps, Color("#7d5f2c"))
	for k in 6:
		var x := porch.position.x + 8.0 + (porch.size.x - 28.0) * k / 5.0
		on.draw_rect(Rect2(x, porch.position.y, 12, porch.size.y), wall)
		on.draw_rect(Rect2(x + 8, porch.position.y, 4, porch.size.y), wall.darkened(0.18))
		on.draw_rect(Rect2(x - 3, porch.position.y, 18, 5), wall.lightened(0.2))
		on.draw_rect(Rect2(x - 2, porch.end.y - 4, 16, 4), wall.darkened(0.12))
	for step in 4:
		on.draw_rect(Rect2(front.position.x - step * 2, porch.end.y + step * 4, front.size.x + step * 4, 4), STONE.lightened(0.28 - step * 0.07))


static func _warehouse_front(on: CanvasItem, front: Rect2, wall: Color, lamps: Array) -> void:
	var count := int(front.size.x / 38.0)
	for k in count + 1:
		var x := front.position.x + (front.size.x - 7.0) * k / count
		on.draw_rect(Rect2(x, front.position.y + 6, 7, front.size.y - 6), wall.darkened(0.16))
	for k in count:
		var x := front.position.x + front.size.x * (k + 0.5) / count
		if absf(x - front.get_center().x) > 22.0:
			on.draw_rect(Rect2(x - 2, front.position.y + 13, 4, 11), DARK)
	_door(on, front, 32.0, minf(front.size.y - 12.0, 32.0), lamps, WOOD.darkened(0.1))


## A workshop: open to the street, with a counter and an awning of boards.
static func _shop_front(on: CanvasItem, front: Rect2, wall: Color, roof: Color, lamps: Array) -> void:
	var open := Rect2(front.position.x + 7, front.position.y + 8, front.size.x - 14, front.size.y - 8)
	on.draw_rect(open, DARK.lightened(0.04))
	on.draw_rect(Rect2(open.position.x, open.end.y - 9, open.size.x * 0.3, 9), wall.darkened(0.2))
	on.draw_rect(Rect2(open.end.x - open.size.x * 0.3, open.end.y - 9, open.size.x * 0.3, 9), wall.darkened(0.2))
	on.draw_rect(Rect2(open.position.x - 3, open.position.y - 3, open.size.x + 6, 5), WOOD)
	for k: float in [0.2, 0.8]:
		on.draw_circle(Vector2(open.position.x + open.size.x * k, open.position.y + 7), 3.0, roof.lightened(0.25))
	lamps.append({"at": Vector2(open.get_center().x, open.end.y - 4), "size": 36.0, "late": false})


## A name on a small board.
static func sign_board(on: CanvasItem, centre: Vector2, text: String, size: int) -> void:
	var font := RomaStyle.serif()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var board := Rect2(centre - Vector2(width * 0.5 + 5.0, size * 0.5 + 3.0), Vector2(width + 10.0, size + 6.0))
	on.draw_rect(board, Color(RomaStyle.WOOD, 0.82))
	on.draw_rect(board, Color(RomaStyle.BRONZE, 0.9), false, 1.0)
	on.draw_string(font, Vector2(board.position.x + 5.0, centre.y + size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, RomaStyle.PARCHMENT)


static func stall(on: CanvasItem, r: Rect2, awning: Color, look: String) -> void:
	on.draw_rect(Rect2(r.position + Vector2(3, 6), r.size), Color(0, 0, 0, 0.22))
	for x: float in [r.position.x - 1, r.end.x - 2]:
		on.draw_rect(Rect2(x, r.position.y - 9, 3, r.size.y + 11), WOOD.darkened(0.25))  # posts
	on.draw_rect(r, Color("#9a7449"))
	on.draw_line(Vector2(r.position.x, r.end.y - 1), Vector2(r.end.x, r.end.y - 1), WOOD.darkened(0.3), 2.0)
	var count := int((r.size.x - 6.0) / 8.0)
	for k in count:
		var at := r.position + Vector2(7 + k * 8, r.size.y * 0.55)
		match look:
			"amphorae":
				_amphora(on, at + Vector2(0, -1), 0.6)
			"fish":
				var skin := Color("#a9c0c9") if k % 2 == 0 else Color("#8ea7b3")
				on.draw_colored_polygon(PackedVector2Array([at + Vector2(-3, -3), at + Vector2(0, -5), at + Vector2(3, -2), at + Vector2(0, 3), at + Vector2(-2, 1)]), skin)
				on.draw_colored_polygon(PackedVector2Array([at + Vector2(0, 2), at + Vector2(3, 6), at + Vector2(-3, 6)]), skin.darkened(0.15))
			"cloth":
				var dye: Color = [Color("#a33a3a"), Color("#c8923e"), Color("#4a6b8e"), Color("#e8dcc0")][k % 4]
				on.draw_rect(Rect2(at + Vector2(-3.5, -5), Vector2(7, 10)), dye)
				on.draw_line(at + Vector2(-3.5, -2), at + Vector2(3.5, -2), dye.darkened(0.3), 1.0)
			"vegetables":
				var green: Color = [Color("#6f9a3c"), Color("#b4553a"), Color("#c9b458")][k % 3]
				for p: Vector2 in [Vector2(-2, 1), Vector2(2, 1), Vector2(0, -2)]:
					on.draw_circle(at + p, 2.4, green.darkened(0.1 * p.y))
			"pots":
				on.draw_circle(at, 3.4, Color("#a8603c"))
				on.draw_circle(at + Vector2(0, -1), 1.6, DARK)
			_:
				on.draw_circle(at, 3.4, Color("#c98d47"))
				on.draw_line(at + Vector2(-2, 0), at + Vector2(2, 0), Color("#8a5222"), 1.0)
	var top := Rect2(r.position + Vector2(-4, -16), Vector2(r.size.x + 8, 9))
	on.draw_rect(top, awning)
	var k := 0
	var x := top.position.x
	while x < top.end.x - 0.5:
		var width := minf(7.0, top.end.x - x)
		var stripe := awning.lightened(0.45) if k % 2 == 1 else awning
		on.draw_rect(Rect2(x, top.position.y, width, top.size.y), stripe)
		on.draw_circle(Vector2(x + width * 0.5, top.end.y), width * 0.5, stripe)
		x += 7.0
		k += 1
	on.draw_rect(Rect2(top.position, Vector2(top.size.x, 2)), Color(0, 0, 0, 0.2))


static func _amphora(on: CanvasItem, at: Vector2, scale: float) -> void:
	var clay := Color("#b5693f")
	var points := PackedVector2Array()
	for p: Vector2 in [Vector2(-2, -9), Vector2(2, -9), Vector2(3, -5), Vector2(6, -2), Vector2(4, 5), Vector2(0, 10), Vector2(-4, 5), Vector2(-6, -2), Vector2(-3, -5)]:
		points.append(at + p * scale)
	on.draw_colored_polygon(points, clay)
	on.draw_line(at + Vector2(-5, -1) * scale, at + Vector2(5, -1) * scale, clay.darkened(0.3), 1.0)
	on.draw_line(at + Vector2(-3, -9) * scale, at + Vector2(3, -9) * scale, clay.lightened(0.25), 1.5)


static func scenery(on: CanvasItem, kind: String, at: Vector2) -> void:
	match kind:
		"pine":
			on.draw_circle(at + Vector2(9, 8), 20.0, Color(0, 0, 0, 0.2))
			on.draw_rect(Rect2(at + Vector2(-3, -8), Vector2(6, 18)), WOOD.darkened(0.1))
			for p: Array in [[Vector2(-12, -14), 12.0, "#3f5a2c"], [Vector2(12, -13), 13.0, "#3f5a2c"], [Vector2(0, -20), 16.0, "#4d6b33"], [Vector2(-5, -25), 9.0, "#668544"], [Vector2(9, -21), 7.0, "#5c7a3d"]]:
				on.draw_circle(at + p[0], p[1], Color(p[2]))
		"cypress":
			on.draw_circle(at + Vector2(8, 7), 9.0, Color(0, 0, 0, 0.2))
			on.draw_rect(Rect2(at + Vector2(-2, 2), Vector2(4, 7)), WOOD)
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -40), at + Vector2(7, -20), at + Vector2(9, -2), at + Vector2(0, 5), at + Vector2(-9, -2), at + Vector2(-7, -20)]), Color("#33502d"))
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -38), at + Vector2(-6, -18), at + Vector2(-6, -3), at + Vector2(-1, 2)]), Color("#47663a"))
		"bush":
			on.draw_circle(at + Vector2(3, 4), 8.0, Color(0, 0, 0, 0.18))
			for p: Vector2 in [Vector2(-5, 0), Vector2(5, 0), Vector2(0, -4)]:
				on.draw_circle(at + p, 6.0, Color("#55723a"))
			on.draw_circle(at + Vector2(-1, -5), 3.5, Color("#74924a"))
		"amphorae":
			on.draw_circle(at + Vector2(2, 8), 10.0, Color(0, 0, 0, 0.18))
			for p: Vector2 in [Vector2(-8, -2), Vector2(2, -4), Vector2(10, -1), Vector2(-2, 3)]:
				_amphora(on, at + p, 0.95)
		"sacks":
			on.draw_circle(at + Vector2(2, 6), 11.0, Color(0, 0, 0, 0.18))
			for p: Vector2 in [Vector2(-7, 2), Vector2(6, 3), Vector2(0, -5)]:
				on.draw_circle(at + p, 7.0, Color("#bda374"))
				on.draw_circle(at + p + Vector2(-1, -2), 4.0, Color("#cfb688"))
				on.draw_line(at + p + Vector2(-3, -6), at + p + Vector2(3, -6), WOOD, 1.5)
		"crates":
			for p: Vector2 in [Vector2(-9, 0), Vector2(5, 2), Vector2(-3, -10)]:
				var box := Rect2(at + p + Vector2(-6, -6), Vector2(13, 12))
				on.draw_rect(Rect2(box.position + Vector2(2, 3), box.size), Color(0, 0, 0, 0.18))
				on.draw_rect(box, Color("#a8763f"))
				on.draw_rect(box, WOOD.darkened(0.2), false, 1.2)
				on.draw_line(box.position, box.end, WOOD.darkened(0.2), 1.0)
		"logs":
			for k in 4:
				var y := -6.0 + k * 4.0
				on.draw_line(at + Vector2(-13, y), at + Vector2(11, y), WOOD.lightened(0.05 * (k % 2)), 3.5)
				on.draw_circle(at + Vector2(11, y), 1.9, Color("#c9a36b"))


## The flat stone behind the tenements, with bones lying on it.
static func gaming_corner(on: CanvasItem, at: Vector2) -> void:
	on.draw_circle(at + Vector2(2, 3), 14.0, Color(0, 0, 0, 0.2))
	on.draw_circle(at, 14.0, Color("#8d8677"))
	on.draw_circle(at + Vector2(-1, -1), 11.0, Color("#a8a192"))
	for off: Vector2 in [Vector2(-5, -2), Vector2(2, 1), Vector2(-2, 4), Vector2(4, -5)]:
		on.draw_rect(Rect2(at + off, Vector2(3, 4)), Color("#efe4c8"))
