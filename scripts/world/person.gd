class_name Person
extends Node2D
## A figure on the map: the player or any NPC.
##
## The person's facts (name, standing, money...) live in `record`, a
## Character. This node only handles where they are, how they move and how
## they look. What they decide to do comes from TownLife (world/town_life.gd).
## The figure is drawn in _draw(); sprites can replace it later.
##
## Movement happens in step(), which the game calls every frame. (Not in
## Godot's own _process, so the automated test can run the town at any speed.)

## When true, every NPC shows what they're doing (toggled with the I key).
static var show_info := false

var record: Character
var is_player := false
var is_attendant := false
## Shows a red "!" above their head.
var angry := false:
	set(value):
		angry = value
		queue_redraw()
## Offering the player work (a merchant at his post, or the man minding it): a small crate above their head.
var offering_work := false:
	set(value):
		offering_work = value
		queue_redraw()
## The player has promised them something that is still to be done: a gold ring above their head.
var promised := false:
	set(value):
		promised = value
		queue_redraw()
## Calling out to the player for a favour: shows a gold "?" above their head.
var asking := false:
	set(value):
		asking = value
		queue_redraw()
## The retinue escorting this person (nobles only).
var attendants: Array[Person] = []
## For attendants: the person they walk beside, and where.
var _follow: Person = null
var _follow_offset := Vector2.ZERO
## For followers who can be shaken off (angry citizens): their own walking
## speed, and how far behind they give up. 0 = keep up at any distance.
var _follow_speed := 0.0
var _follow_lose_distance := 0.0

var map: CityMap = null
var speed := 30.0
## The building this person is inside (and hidden in), or "".
var inside := ""
## A line of text shown above them when show_info is on.
var info_text := ""
## Someone they have stopped in the street to talk to (set by TownLife).
## While talking they stand still and show a speech bubble.
var chatting_with: Person = null:
	set(value):
		chatting_with = value
		queue_redraw()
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
## What the last drawing showed that can change without anyone telling us: the
## starving bowl, and the info line. Used to redraw only when it changes.
var _drawn_starving := false
var _drawn_info := false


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


## Walks beside `target` at `offset` from it. speed_ (0 = a little faster than
## the target) and lose_distance (0 = keep up at any distance, else give up
## when left that far behind) are for followers who can be shaken off.
## Who this person is walking beside, or null. Set only through
## start_following and stop_following.
func following() -> Person:
	return _follow


func start_following(target: Person, offset: Vector2, speed_: float = 0.0, lose_distance: float = 0.0) -> void:
	_follow = target
	_follow_offset = offset
	_follow_speed = speed_
	_follow_lose_distance = lose_distance


## Stops following anyone, and forgets how they followed.
func stop_following() -> void:
	_follow = null
	_follow_speed = 0.0
	_follow_lose_distance = 0.0


func set_show_name(v: bool) -> void:
	if _show_name != v:
		_show_name = v
		queue_redraw()


## Moves this person for one frame. Moving needs no redraw: the picture is the
## same, only the node's position changes. It is redrawn when something about
## it changes (the setters above), or when the starving bowl or the info line
## should appear or go.
func step(delta: float) -> void:
	_redraw_if_changed()
	if is_player and not auto_driven:
		return
	if chatting_with != null:
		return
	if _follow != null:
		_step_follow(delta)
	elif is_travelling():
		_step_travel(delta)
	elif _wander_radius > 0.0:
		_step_wander(delta)


func _redraw_if_changed() -> void:
	var starving := record.id != "" and not is_player and record.hunger >= float(Content.economy["unrest"]["hungry_at"])
	if starving != _drawn_starving or show_info or _drawn_info:
		_drawn_starving = starving
		_drawn_info = show_info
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
	if not is_instance_valid(_follow):
		_follow = null
		return
	visible = _follow.visible
	var goal := _follow.position + _follow_offset
	var to_goal := goal - position
	if _follow_lose_distance > 0.0 and to_goal.length() > _follow_lose_distance:
		_follow = null  # left behind
		anchor_here(_wander_radius)
		return
	var spd := _follow_speed if _follow_speed > 0.0 else maxf(_follow.speed, 30.0) * 1.3
	if _follow_lose_distance <= 0.0 and to_goal.length() > 200.0:
		position = goal
	elif to_goal.length() > 2.0:
		position += to_goal.normalized() * minf(spd * delta, to_goal.length())


## The body: a tunic and a head, outlined and lit from the left. Everyone's
## colouring is their own (the same as in their portrait).
func _draw_body() -> void:
	var look := Portrait.looks(record)
	var skin: Color = look["skin"]
	var hair: Color = look["hair"]
	var woman: bool = look["woman"]
	var tunic := Color(record.tunic)
	var edge := Color(0.16, 0.1, 0.06, 0.9)

	draw_set_transform(Vector2(0, 9), 0.0, Vector2(1.0, 0.55))
	draw_circle(Vector2.ZERO, 8.5, Color(0, 0, 0, 0.28))
	draw_set_transform(Vector2.ZERO)

	var body := Rect2(-6, -5, 12, 14)
	draw_style_box(_tunic_box(edge, edge), body.grow(1.0))
	draw_style_box(_tunic_box(tunic, tunic), body)
	draw_rect(Rect2(2, -4, 4, 12), tunic.darkened(0.16))  # the side away from the light
	draw_rect(Rect2(-5, -4, 2, 12), tunic.lightened(0.14))
	if record.stripe != "":
		draw_rect(Rect2(-4.5, -5, 3, 14), Color(record.stripe))
	draw_rect(Rect2(-6, 3.5, 12, 2), tunic.darkened(0.42))  # belt
	draw_colored_polygon(PackedVector2Array([Vector2(-2.5, -5), Vector2(2.5, -5), Vector2(0, -2)]), skin.darkened(0.18))  # neckline

	var head := Vector2(0, -10)
	if woman:
		draw_circle(head + Vector2(0, -4.5), 3.6, edge)
		draw_circle(head + Vector2(0, -4.5), 2.8, hair)
		draw_circle(head, 6.4, edge)
		draw_circle(head, 5.7, hair)
		draw_circle(head + Vector2(0, 0.9), 4.4, skin)
		return
	draw_circle(head, 5.8, edge)
	draw_circle(head, 5.0, skin)
	var crown := PackedVector2Array()
	for k in 13:
		crown.append(head + Vector2.from_angle(PI * 1.04 + PI * 0.92 * k / 12.0) * 5.2)
	crown.append(head + Vector2(2.5, -2.6))
	crown.append(head + Vector2(-2.5, -2.2))
	draw_colored_polygon(crown, hair)


## The slightly rounded shape of the tunic.
static func _tunic_box(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.corner_radius_top_left = 4
	box.corner_radius_top_right = 4
	box.corner_radius_bottom_left = 2
	box.corner_radius_bottom_right = 2
	box.anti_aliasing_size = 0.35  # a crisp edge, not a soft one
	return box


func _draw() -> void:
	_draw_body()
	if carrying:
		draw_rect(Rect2(-7, -3, 14, 9), Color("#9c6b3a"))  # crate held in front
		draw_rect(Rect2(-7, -3, 14, 9), Color("#5a3a1e"), false, 1.0)
		draw_line(Vector2(-7, 1.5), Vector2(7, 1.5), Color("#5a3a1e"), 1.0)
	var f := RomaStyle.bold()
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
		draw_circle(Vector2(0, -22), 3.2, Color(0.16, 0.1, 0.06, 0.9))
		draw_circle(Vector2(0, -22), 2.5, Color("#ffd24a"))  # marker above the player
	if chatting_with != null:
		# Speech bubble: they are talking with someone.
		var side := 1.0 if chatting_with.position.x >= position.x else -1.0
		var bubble := Rect2(Vector2(side * 4.0 - 7.0, -31.0), Vector2(14, 9))
		draw_rect(bubble, Color("#f4efe2"))
		for k in 3:
			draw_circle(bubble.position + Vector2(3.5 + k * 3.5, 4.5), 0.9, Color("#5a4a30"))
	if _show_name:
		var p := Vector2(-100, -26)
		draw_string_outline(f, p, record.name, HORIZONTAL_ALIGNMENT_CENTER, 200, 11, 4, Color.BLACK)
		draw_string(f, p, record.name, HORIZONTAL_ALIGNMENT_CENTER, 200, 11, Color.WHITE)
	if show_info and info_text != "":
		var p := Vector2(-90, 24)
		draw_string_outline(f, p, info_text, HORIZONTAL_ALIGNMENT_CENTER, 180, 9, 3, Color.BLACK)
		draw_string(f, p, info_text, HORIZONTAL_ALIGNMENT_CENTER, 180, 9, Color("#c8f0ff"))
