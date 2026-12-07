class_name CityMap
extends Node2D
## The district: ground, roads, the Forum plaza and buildings.
## The layout comes from data/map.json. Placeholder art is drawn in _draw();
## real tiles can replace it later without changing the rest of the game.
##
## It also answers questions about the map for the rest of the game: where
## a building's door is, how to walk from A to B around buildings, and
## whether one point can be seen from another.

## Size of a path-finding grid cell in pixels.
const CELL := 16
## How far below a building's bottom wall its door point is.
const DOOR_OFFSET := 24.0

var world_size := Vector2(1800, 1300)
var _data: Dictionary = {}
var _buildings: Array[Dictionary] = []
var _doors: Dictionary = {}   # building id -> Vector2
var _places: Dictionary = {}  # place id -> {"center": Vector2, "radius": float}
## Stalls and counters by id: {"rect": Rect2, "label": String, "awning": Color,
## "seller": direction from the stall to where the seller stands, "queue": direction a line runs}.
var _stalls: Dictionary = {}
var _grid := AStarGrid2D.new()
## Water (the river): rectangles nobody can walk into.
var _water: Array[Rect2] = []


func build(data: Dictionary) -> void:
	_data = data
	world_size = Content.to_vec2(data["world_size"])
	_buildings.clear()
	_doors.clear()
	_places.clear()
	_stalls.clear()
	_water.clear()
	for w: Dictionary in data.get("water", []):
		_water.append(Content.to_rect(w["rect"]))
	for b: Dictionary in data["buildings"]:
		var rect := Content.to_rect(b["rect"])
		_doors[b["id"]] = Vector2(rect.get_center().x, rect.end.y + DOOR_OFFSET)
		_buildings.append({
			"rect": rect,
			"label": b["label"],
			"wall": Color(b["wall"]),
			"roof": Color(b["roof"]),
		})
	for p: Dictionary in data["places"]:
		_places[p["id"]] = {"center": Content.to_vec2(p["center"]), "radius": float(p["radius"])}
	for s: Dictionary in data.get("stalls", []):
		var seller := Vector2.UP if s.get("seller_side", "south") == "north" else Vector2.DOWN
		_stalls[s["id"]] = {
			"rect": Content.to_rect(s["rect"]), "label": s["label"], "awning": Color(s["awning"]),
			"seller": seller, "queue": Content.to_vec2(s["queue"]).normalized() if s.has("queue") else -seller,
		}
	_build_grid()
	queue_redraw()


func has_building(id: String) -> bool:
	return _doors.has(id)


## The name written on a building ("Bakery"), or its id if it has none.
func label_of(building_id: String) -> String:
	for b: Dictionary in _data["buildings"]:
		if b["id"] == building_id:
			return b["label"]
	return building_id


func has_stall(id: String) -> bool:
	return _stalls.has(id)


## Where the seller stands: just behind the stall, on the seller's side.
func stall_spot(id: String) -> Vector2:
	var r: Rect2 = _stalls[id]["rect"]
	var side: Vector2 = _stalls[id]["seller"]
	return r.get_center() + side * (r.size.y * 0.5 + 9.0)


## Where the n-th customer stands (0 = at the stall), on the customers' side,
## with the line running in the stall's queue direction.
func stall_queue_slot(id: String, n: int) -> Vector2:
	var r: Rect2 = _stalls[id]["rect"]
	var front: Vector2 = r.get_center() - _stalls[id]["seller"] * (r.size.y * 0.5 + 12.0)
	return front + _stalls[id]["queue"] * (n * 14.0)


func door_of(building_id: String) -> Vector2:
	return _doors.get(building_id, world_size / 2.0)


## A random free spot at a place ("forum") or near a building's door.
func spot_at(place_id: String, spread: float = 40.0) -> Vector2:
	var center: Vector2
	var radius := spread
	if _places.has(place_id):
		center = _places[place_id]["center"]
		radius = _places[place_id]["radius"]
	else:
		center = door_of(place_id)
	for attempt in 20:
		var p := center + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * radius
		if not is_blocked(p, 10.0):
			return p
	return center


## A walking route from one point to another, around buildings.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := _free_cell(_cell_of(from))
	var b := _free_cell(_cell_of(to))
	var points := _grid.get_point_path(a, b)
	if not is_blocked(to, 7.0):
		points.append(to)
	if points.is_empty():
		points.append(to)
	return points


## True if nothing solid stands between the two points.
func line_of_sight(a: Vector2, b: Vector2) -> bool:
	for building in _buildings:
		var r: Rect2 = building["rect"]
		if r.has_point(a) or r.has_point(b):
			return false
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 4:
			if Geometry2D.segment_intersects_segment(a, b, corners[i], corners[(i + 1) % 4]) != null:
				return false
	return true


func _build_grid() -> void:
	_grid.region = Rect2i(0, 0, ceili(world_size.x / CELL), ceili(world_size.y / CELL))
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.offset = Vector2(CELL / 2.0, CELL / 2.0)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for x in _grid.region.size.x:
		for y in _grid.region.size.y:
			var center := Vector2(x * CELL + CELL / 2.0, y * CELL + CELL / 2.0)
			if is_blocked(center, 10.0):
				_grid.set_point_solid(Vector2i(x, y))


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x / CELL), 0, _grid.region.size.x - 1), clampi(int(p.y / CELL), 0, _grid.region.size.y - 1))


## The nearest walkable cell, if the given one is inside a wall.
func _free_cell(c: Vector2i) -> Vector2i:
	if not _grid.is_point_solid(c):
		return c
	for r in range(1, 6):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if _grid.is_in_boundsv(n) and not _grid.is_point_solid(n):
					return n
	return c


## True if a person of radius r standing at p would be inside a wall or
## off the edge of the map.
func is_blocked(p: Vector2, r: float = 8.0) -> bool:
	if p.x < r or p.y < r or p.x > world_size.x - r or p.y > world_size.y - r:
		return true
	for w in _water:
		if w.grow(r).has_point(p):
			return true
	for b in _buildings:
		var rect: Rect2 = b["rect"]
		if rect.grow(r).has_point(p):
			return true
	for s: Dictionary in _stalls.values():
		var rect: Rect2 = s["rect"]
		if rect.grow(r * 0.5).has_point(p):
			return true
	return false


func _draw() -> void:
	if _data.is_empty():
		return
	var font := ThemeDB.fallback_font

	# Ground: a slightly varied grass pattern.
	var ground: Dictionary = _data["ground"]
	var tile := int(ground["tile"])
	var color_a := Color(ground["color_a"])
	var color_b := Color(ground["color_b"])
	for gx in range(0, int(world_size.x), tile):
		for gy in range(0, int(world_size.y), tile):
			var h := float(((gx * 73856093) ^ (gy * 19349663)) % 100) / 100.0
			draw_rect(Rect2(gx, gy, tile, tile), color_a.lerp(color_b, h))

	for w: Dictionary in _data.get("water", []):
		var wr := Content.to_rect(w["rect"])
		draw_rect(wr, Color(w["color"]))
		for x in range(int(wr.position.x) + 40, int(wr.end.x), 120):
			draw_line(Vector2(x, wr.position.y + 12), Vector2(x + 40, wr.position.y + 12), Color(1, 1, 1, 0.25), 2.0)
		draw_string(font, wr.position + Vector2(0, 26), w["label"], HORIZONTAL_ALIGNMENT_CENTER, wr.size.x, 14, Color("#e8f1f6"))

	var road_color := Color(_data["road_color"])
	for road: Array in _data["roads"]:
		draw_rect(Content.to_rect(road), road_color)

	# The Forum plaza with paving lines and a pool.
	var plaza: Dictionary = _data["plaza"]
	var pr := Content.to_rect(plaza["rect"])
	draw_rect(pr, Color(plaza["color"]))
	for x in range(int(pr.position.x), int(pr.end.x), 50):
		draw_line(Vector2(x, pr.position.y), Vector2(x, pr.end.y), Color(0, 0, 0, 0.06), 1.0)
	for y in range(int(pr.position.y), int(pr.end.y), 50):
		draw_line(Vector2(pr.position.x, y), Vector2(pr.end.x, y), Color(0, 0, 0, 0.06), 1.0)
	var pool := Content.to_vec2(plaza["pool"])
	draw_circle(pool, 26.0, Color("#8fa6a8"))
	draw_circle(pool, 18.0, Color("#5fa3c7"))
	draw_string(font, pr.position + Vector2(0, 20), plaza["label"], HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 14, Color(plaza["label_color"]))

	for b in _buildings:
		var r: Rect2 = b["rect"]
		draw_rect(Rect2(r.position + Vector2(4, 6), r.size), Color(0, 0, 0, 0.25))  # shadow
		draw_rect(r, b["wall"])
		draw_rect(Rect2(r.position, Vector2(r.size.x, 22)), b["roof"])
		draw_rect(Rect2(r.position.x + r.size.x * 0.5 - 9, r.end.y - 22, 18, 22), Color("#4a3426"))  # door
		draw_string(font, Vector2(r.position.x, r.position.y + r.size.y * 0.5), b["label"], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, Color("#2b2118"))

	# Market stalls: a table with goods and a striped awning.
	for s: Dictionary in _stalls.values():
		var r: Rect2 = s["rect"]
		draw_rect(Rect2(r.position + Vector2(2, 4), r.size), Color(0, 0, 0, 0.22))  # shadow
		draw_rect(r, Color("#8a6a45"))  # table
		for k in int(r.size.x / 8.0):
			draw_circle(r.position + Vector2(5 + k * 8, r.size.y * 0.55), 2.5, s["awning"].lightened(0.35))  # goods
		var awning := Rect2(r.position + Vector2(-2, -10), Vector2(r.size.x + 4, 9))
		draw_rect(awning, s["awning"])
		for k in range(0, int(awning.size.x), 8):
			draw_rect(Rect2(awning.position + Vector2(k, 0), Vector2(4, awning.size.y)), Color(1, 1, 1, 0.35))
		draw_string(font, Vector2(r.position.x - 10, r.position.y - 13), s["label"], HORIZONTAL_ALIGNMENT_CENTER, r.size.x + 20, 9, Color("#2b2118"))
