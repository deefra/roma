class_name Person
extends Node2D
## A figure on the map: the player or any NPC.
##
## The person's facts (name, standing, money...) live in `record`, a
## Character. This node only handles where they are, how they move and how
## they look. What they decide to do comes from TownLife (world/town_life.gd).
## Placeholder art is drawn in _draw(); sprites can replace it later.
##
## Movement happens in step(), which the game calls every frame. (Not in
## Godot's own _process, so the automated test can run the town at any speed.)

## When true, every NPC shows what they're doing (toggled with the I key).
static var show_info := false

var record: Character
var is_player := false
var is_attendant := false
## Shows a red "!" above their head.
var angry := false
## Offering the player work (a merchant at his post, or the man minding it): a small crate above their head.
var offering_work := false
## The player has promised them something that is still to be done: a gold ring above their head.
var promised := false
## Calling out to the player for a favour: shows a gold "?" above their head.
var asking := false
## The retinue escorting this person (nobles only).
var attendants: Array[Person] = []
## For attendants: the person they walk beside, and where.
var follow: Person = null
var follow_offset := Vector2.ZERO
## For followers who can be shaken off (angry citizens): their own walking
## speed, and how far behind they give up. 0 = keep up at any distance.
var follow_speed := 0.0
var follow_lose_distance := 0.0

var map: CityMap = null
var speed := 30.0
## The building this person is inside (and hidden in), or "".
var inside := ""
## A line of text shown above them when show_info is on.
var info_text := ""
## Someone they have stopped in the street to talk to (set by TownLife).
## While talking they stand still and show a speech bubble.
var chatting_with: Person = null
## Carrying a load (porters and labourers at work): shown as a crate.
var carrying := false:
	set(value):
		if carrying != value:
			carrying = value
			queue_redraw()  # the player's figure is not redrawn every frame
## The player's figure walking by itself while their work happens by itself
## (world/player_work.gd). Normally the player's figure only moves with the keys.
var auto_driven := false

## Wandering around an anchor point when not walking anywhere.
var _anchor := Vector2.ZERO
var _wander_radius := 0.0
var _target := Vector2.ZERO
var _wait := 0.0
## Following a route.
var _path := PackedVector2Array()
var _path_index := 0
var _on_arrive := Callable()
var _show_name := false


func setup(who: Character, pos: Vector2, city: CityMap, wander: float = 0.0) -> void:
	record = who
	position = pos
	map = city
	anchor_here(wander)
	_wait = randf_range(0.5, 3.0)


## Walk to a point along a route around buildings. on_arrive runs when there.
func travel_to(destination: Vector2, on_arrive: Callable = Callable()) -> void:
	if inside != "":
		come_out()
	_path = map.find_path(position, destination)
	_path_index = 0
	_on_arrive = on_arrive
	_wander_radius = 0.0


func is_travelling() -> bool:
	return _path_index < _path.size()


## Stay around the current spot, moving up to `radius` pixels away.
func anchor_here(radius: float) -> void:
	_path = PackedVector2Array()
	_path_index = 0
	_anchor = position
	_target = position
	_wander_radius = radius


func go_inside(building_id: String) -> void:
	inside = building_id
	visible = false
	_wander_radius = 0.0


func come_out() -> void:
	inside = ""
	visible = true


func set_show_name(v: bool) -> void:
	if _show_name != v:
		_show_name = v
		queue_redraw()


## Moves this person for one frame.
func step(delta: float) -> void:
	if is_player and not auto_driven:
		return
	if chatting_with != null:
		queue_redraw()
		return
	if follow != null:
		_step_follow(delta)
	elif is_travelling():
		_step_travel(delta)
	elif _wander_radius > 0.0:
		_step_wander(delta)
	queue_redraw()


func _step_travel(delta: float) -> void:
	var remaining := speed * delta
	while remaining > 0.0 and is_travelling():
		var to_point := _path[_path_index] - position
		if to_point.length() <= remaining:
			position = _path[_path_index]
			remaining -= to_point.length()
			_path_index += 1
		else:
			position += to_point.normalized() * remaining
			remaining = 0.0
	if not is_travelling():
		_anchor = position
		_target = position
		var arrived := _on_arrive
		_on_arrive = Callable()
		if arrived.is_valid():
			arrived.call()


func _step_wander(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		return
	var to_target := _target - position
	if to_target.length() < 3.0:
		_wait = randf_range(1.0, 4.0)
		var candidate := _anchor + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _wander_radius
		if map == null or not map.is_blocked(candidate, 7.0):
			_target = candidate
		return
	var next := position + to_target.normalized() * minf(speed * delta, to_target.length())
	if map != null and map.is_blocked(next, 7.0):
		_target = position
		return
	position = next


func _step_follow(delta: float) -> void:
	if not is_instance_valid(follow):
		follow = null
		return
	visible = follow.visible
	var goal := follow.position + follow_offset
	var to_goal := goal - position
	if follow_lose_distance > 0.0 and to_goal.length() > follow_lose_distance:
		follow = null  # left behind
		anchor_here(_wander_radius)
		return
	var spd := follow_speed if follow_speed > 0.0 else maxf(follow.speed, 30.0) * 1.3
	if follow_lose_distance <= 0.0 and to_goal.length() > 200.0:
		position = goal
	elif to_goal.length() > 2.0:
		position += to_goal.normalized() * minf(spd * delta, to_goal.length())


func _draw() -> void:
	draw_circle(Vector2(0, 9), 7.0, Color(0, 0, 0, 0.22))  # shadow
	draw_rect(Rect2(-6, -5, 12, 14), Color(record.tunic))
	if record.stripe != "":
		draw_rect(Rect2(-6, -5, 3, 14), Color(record.stripe))
	draw_rect(Rect2(-6, 4, 12, 2), Color(0, 0, 0, 0.25))  # belt
	draw_circle(Vector2(0, -10), 5.0, Color("#e2b891"))  # head
	if carrying:
		draw_rect(Rect2(-7, -3, 14, 9), Color("#9c6b3a"))  # crate held in front
		draw_rect(Rect2(-7, -3, 14, 9), Color("#5a3a1e"), false, 1.0)
		draw_line(Vector2(-7, 1.5), Vector2(7, 1.5), Color("#5a3a1e"), 1.0)
	var f := ThemeDB.fallback_font
	if angry:
		draw_string(f, Vector2(-3, -19), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#ff4040"))
	elif asking:
		draw_string(f, Vector2(-3, -19), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#ffd24a"))
	elif promised:
		draw_arc(Vector2(0, -18), 3.5, 0.0, TAU, 12, Color("#ffd24a"), 1.8)
		draw_circle(Vector2(0, -18), 1.2, Color("#ffd24a"))
	elif offering_work:
		draw_rect(Rect2(-4, -23, 8, 6), Color("#c8923e"))
		draw_rect(Rect2(-4, -23, 8, 6), Color("#5a3a1e"), false, 1.0)
		draw_line(Vector2(-4, -20), Vector2(4, -20), Color("#5a3a1e"), 1.0)
	elif record.id != "" and not is_player and record.hunger >= float(Content.economy["unrest"]["hungry_at"]):
		# Starving: a small empty bowl above their head.
		draw_arc(Vector2(0, -18), 4.0, 0.0, PI, 8, Color("#e8dcc0"), 1.5)
	if is_player:
		draw_circle(Vector2(0, -22), 2.5, Color("#ffd24a"))  # marker above the player
	if chatting_with != null:
		# Speech bubble: they are talking with someone.
		var side := 1.0 if chatting_with.position.x >= position.x else -1.0
		var bubble := Rect2(Vector2(side * 4.0 - 7.0, -31.0), Vector2(14, 9))
		draw_rect(bubble, Color("#f4efe2"))
		for k in 3:
			draw_circle(bubble.position + Vector2(3.5 + k * 3.5, 4.5), 0.9, Color("#5a4a30"))
	if _show_name:
		var p := Vector2(-70, -26)
		draw_string_outline(f, p, record.name, HORIZONTAL_ALIGNMENT_CENTER, 140, 11, 4, Color.BLACK)
		draw_string(f, p, record.name, HORIZONTAL_ALIGNMENT_CENTER, 140, 11, Color.WHITE)
	if show_info and info_text != "":
		var p := Vector2(-90, 24)
		draw_string_outline(f, p, info_text, HORIZONTAL_ALIGNMENT_CENTER, 180, 9, 3, Color.BLACK)
		draw_string(f, p, info_text, HORIZONTAL_ALIGNMENT_CENTER, 180, 9, Color("#c8f0ff"))
