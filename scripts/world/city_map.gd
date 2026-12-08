class_name CityMap
extends Node2D
## The district: ground, roads, the Forum plaza and buildings.
## The layout comes from data/map.json. map_painter.gd draws it; real art can
## replace that later without changing the rest of the game.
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
## The picture of the ground, made when the map is built.
var _ground: ImageTexture
## Where lamplight shows after dark (filled while drawing).
var lamps: Array = []
var _ambience: Ambience
var _light: DayLight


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
			"style": b["style"],
		})
	for p: Dictionary in data["places"]:
		_places[p["id"]] = {"center": Content.to_vec2(p["center"]), "radius": float(p["radius"])}
	for s: Dictionary in data.get("stalls", []):
		var seller := Vector2.UP if s.get("seller_side", "south") == "north" else Vector2.DOWN
		_stalls[s["id"]] = {
			"rect": Content.to_rect(s["rect"]), "label": s["label"], "awning": Color(s["awning"]),
			"look": s["look"], "seller": seller, "queue": Content.to_vec2(s["queue"]).normalized() if s.has("queue") else -seller,
		}
	_build_grid()
	var ground: Dictionary = data["ground"]
	_ground = MapPainter.ground_texture(world_size, Color(ground["earth"]), Color(ground["grass"]))
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _ambience == null:
		_ambience = Ambience.new()
		add_child(_ambience)
		_light = DayLight.new()
		add_child(_light)
	var smoke: Array[Vector2] = []
	for at: Array in data["smoke"]:
		smoke.append(Content.to_vec2(at))
	_ambience.setup(_water, Content.to_vec2(data["plaza"]["pool"]), smoke)
	_light.setup(world_size, lamps, data["light"])
	queue_redraw()


## True if someone standing here is at the water's edge, near enough to fish.
func on_bank(p: Vector2, distance: float = -1.0) -> bool:
	if distance < 0.0:
		distance = float(Content.fishing["bank_distance"])
	for w in _water:
		if w.grow(distance).has_point(p):
			return true
	return false


## Sets the light for the time of day.
func show_time(minute: float) -> void:
	if _light != null:
		_light.show_minute(minute)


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
	lamps.clear()
	draw_texture_rect(_ground, Rect2(Vector2.ZERO, _ground.get_size() * MapPainter.GROUND_GRAIN), false)

	for w: Dictionary in _data.get("water", []):
		var wr := Content.to_rect(w["rect"])
		MapPainter.water(self, wr, Color(w["color"]))

	var roads: Array = []
	for road: Array in _data["roads"]:
		roads.append(Content.to_rect(road))
	for road: Rect2 in roads:
		MapPainter.road(self, road, Color(_data["road_color"]), roads)

	var plaza: Dictionary = _data["plaza"]
	var pr := Content.to_rect(plaza["rect"])
	MapPainter.plaza(self, pr, Color(plaza["color"]), Content.to_vec2(plaza["pool"]))
	MapPainter.sign_board(self, Vector2(pr.get_center().x, pr.position.y + 16), plaza["label"], 12)

	for b in _buildings:
		var r: Rect2 = b["rect"]
		MapPainter.building(self, r, b["style"], b["wall"], b["roof"], lamps)

	if _data.has("gaming_corner"):
		var at := Content.to_vec2(_data["gaming_corner"])
		MapPainter.gaming_corner(self, at)
		MapPainter.sign_board(self, at + Vector2(0, -28), "Knucklebones", 8)

	for item: Dictionary in _data["scenery"]:
		MapPainter.scenery(self, item["kind"], Content.to_vec2(item["at"]))

	for s: Dictionary in _stalls.values():
		MapPainter.stall(self, s["rect"], s["awning"], s["look"])
		var r: Rect2 = s["rect"]
		# A seller standing behind the counter would hide a sign above it.
		var sign_y := r.end.y + 9.0 if s["seller"] == Vector2.UP else r.position.y - 23.0
		MapPainter.sign_board(self, Vector2(r.get_center().x, sign_y), s["label"], 7)

	for b in _buildings:
		var r: Rect2 = b["rect"]
		var small := r.size.x < 120.0
		MapPainter.sign_board(self, Vector2(r.get_center().x, r.position.y + (9.0 if small else 22.0)), b["label"], 9 if small else 12)

	for w: Dictionary in _data.get("water", []):
		var wr := Content.to_rect(w["rect"])
		draw_string(RomaStyle.serif(), wr.position + Vector2(0, 27), w["label"], HORIZONTAL_ALIGNMENT_CENTER, wr.size.x, 14, Color("#e8f1f6"))
