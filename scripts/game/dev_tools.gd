class_name DevTools
extends PanelContainer
## A panel of shortcuts for playtesting: speed time up, skip ahead, jump
## around the map, change the player's money and hunger, reset the city and
## see who knows what. Toggle it with the ` key (left of 1), or from the Esc
## menu. Turn it off for real players with "dev_tools": false in
## data/settings.json.
##
## Unlike the conversation box, this panel does not stop time, so you can
## watch the town while you use it.

var _main: Node
var _info: Label
var _report: Label


func _init(main: Node) -> void:
	_main = main


func _ready() -> void:
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_left = -320.0
	offset_right = -8.0
	offset_top = 8.0
	offset_bottom = -8.0
	# If anything inside needs more width, grow to the left, not off screen.
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	visible = false

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)

	var title := Label.new()
	title.text = "Dev tools   [ ` ] to hide"
	title.add_theme_color_override("font_color", Color("#ffd24a"))
	box.add_child(title)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(280, 0)
	_info.add_theme_font_size_override("font_size", 13)
	box.add_child(_info)

	_section(box, "Time speed")
	_buttons(box, 4, [
		["x1", func() -> void: _main.time_speed = 1.0],
		["x5", func() -> void: _main.time_speed = 5.0],
		["x20", func() -> void: _main.time_speed = 20.0],
		["x60", func() -> void: _main.time_speed = 60.0],
	])

	_section(box, "Skip ahead (the town keeps living)")
	_buttons(box, 3, [
		["+1 hour", func() -> void: _main.skip_time(60.0, "Skipping")],
		["+1 day", func() -> void: _main.skip_time(GameClock.MINUTES_PER_DAY, "Skipping")],
		["to 6 (dawn)", func() -> void: _main.skip_to_hour(6, "Skipping")],
		["to 9", func() -> void: _main.skip_to_hour(9, "Skipping")],
		["to 15", func() -> void: _main.skip_to_hour(15, "Skipping")],
		["to 20", func() -> void: _main.skip_to_hour(20, "Skipping")],
	])

	_section(box, "Go to a place")
	var places: Array = []
	for b: Dictionary in Content.map["buildings"]:
		places.append([String(b["id"]).capitalize(), _go_to_door.bind(b["id"])])
	for p: Dictionary in Content.map.get("places", []):
		places.append([String(p["id"]).capitalize(), _go_to_point.bind(Content.to_vec2(p["center"]))])
	_buttons(box, 2, places)

	_section(box, "Go to a person")
	var people: Array = []
	for entry: Dictionary in Content.people:
		people.append([entry["name"], _go_to_person.bind(entry["id"])])
	_buttons(box, 2, people)

	_section(box, "Everyone (overrides routines)")
	_buttons(box, 2, [
		["Buy bread", func() -> void: _main.town.routines.force_everyone("buy_bread")],
		["Work", func() -> void: _main.town.routines.force_everyone("work")],
		["Downtime (Forum)", func() -> void: _main.town.routines.force_everyone("downtime")],
		["Go home", func() -> void: _main.town.routines.force_everyone("home")],
		["Normal routines", func() -> void: _main.town.routines.force_everyone("")],
	])

	_section(box, "Player")
	_buttons(box, 2, [
		["+100 asses", func() -> void: _player().money += 100],
		["Lose all money", func() -> void: _player().money = 0],
		["Not hungry", func() -> void: _player().hunger = 0.0],
		["Very hungry (90)", func() -> void: _player().hunger = 90.0],
		["Standing +10", func() -> void: _player().standing = mini(100, _player().standing + 10)],
		["Standing -10", func() -> void: _player().standing = maxi(0, _player().standing - 10)],
		["Favour +10", func() -> void: _player().popularity = mini(100, _player().popularity + 10)],
		["Leave patron", func() -> void: _player().patron = ""],
	])

	_section(box, "City")
	_buttons(box, 2, [
		["Bake fresh bread", _bake_and_deliver],
		["End law effects", func() -> void:
			_main.state.measures.clear()
			Economy.reprice(_main.state)
			_bake_and_deliver()],
		["Unrest to 0", func() -> void:
			_main.state.unrest = 0
			_main.state.flags.erase("profiteer")
			_main.refresh_crowds()],
		["Allow a new law now", func() -> void: _main.state.law_cooldown_days = 0],
		["Feed everyone", func() -> void:
			for c: Character in _main.state.npcs.values():
				c.hunger = 0.0],
		["Toggle info (I)", func() -> void: Person.show_info = not Person.show_info],
	])

	_section(box, "Memories")
	_buttons(box, 1, [
		["Who knows what?", _show_report],
		["Everyone forgets the player's crimes", func() -> void:
			for c: Character in _main.state.npcs.values():
				c.memories = c.memories.filter(func(m: Dictionary) -> bool: return m["by"] != "player")
			_show_report()],
		["Everyone hears the player stole bread", _everyone_hears],
	])
	_report = Label.new()
	_report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_report.custom_minimum_size = Vector2(280, 0)
	_report.add_theme_font_size_override("font_size", 12)
	box.add_child(_report)


func _process(_delta: float) -> void:
	if not visible or _main.state == null:
		return
	var s: GameState = _main.state
	_info.text = "%s, hour %d   speed x%d\nBread %s: %d on counter, %d in bakery   unrest %d" % [
		s.clock.date_text(), s.clock.hour(), int(_main.time_speed),
		Money.text(s.bread_price), s.bread_stock, s.bread_in_bakery, s.unrest]
	if _main.town.routines.forced != "":
		_info.text += "\nEveryone forced: %s (press Normal routines to undo)" % _main.town.routines.forced

## Puts an extra day's worth of fresh bread on the counter, on top of what is
## there. The bread in the bakery, today's deliveries, the price and the
## baker's money stay as they are.
func _bake_and_deliver() -> void:
	var s: GameState = _main.state
	var n := roundi(Economy.expected_demand(s) * float(Content.economy["bread"]["supply_ratio"]))
	s.bread_stock += n
	_main.hud.toast("%d fresh loaves on the counter (%d now)." % [n, s.bread_stock], 3.0)


func _player() -> Character:
	return _main.state.player


func _section(box: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("#c8b88a"))
	l.add_theme_font_size_override("font_size", 13)
	box.add_child(l)


## Adds buttons in a grid. items: [[label, function], ...]. The buttons never
## take keyboard focus, so WASD and E keep working while the panel is open.
func _buttons(box: VBoxContainer, columns: int, items: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = columns
	box.add_child(grid)
	for item: Array in items:
		var b := Button.new()
		b.text = item[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 12)
		var action: Callable = item[1]
		b.pressed.connect(func() -> void:
			if _main.state != null:
				action.call())
		grid.add_child(b)


func _go_to_point(pos: Vector2) -> void:
	_main.player.position = pos
	_main.camera.reset_smoothing()


func _go_to_door(building_id: String) -> void:
	_go_to_point(_main.city_map.door_of(building_id))


func _go_to_person(id: String) -> void:
	var p: Person = _main.npc_nodes[id]
	if p.inside != "":
		_go_to_door(p.inside)
		_main.hud.toast("%s is inside (%s)." % [p.record.name, p.inside], 3.0)
	else:
		_go_to_point(p.position + Vector2(0, 24))


func _everyone_hears() -> void:
	var s: GameState = _main.state
	s.incident_counter += 1
	var baker := Economy.baker_record(s)
	for c: Character in s.npcs.values():
		Memory.add(c, {"incident": "theft_%d" % s.incident_counter, "event": "theft", "by": "player",
			"victim": baker.id if baker != null else "", "day": s.clock.day_index(), "how": "told", "paid": false})
	_show_report()


## Lists every named person, what they think of the player and why.
func _show_report() -> void:
	var s: GameState = _main.state
	var lines: Array = []
	for id: String in _main.npc_nodes:
		var c: Character = s.npcs[id]
		var known: Array = []
		for m: Dictionary in c.memories:
			known.append("%s %s (day %d)%s" % [m["how"], m["incident"], int(m["day"]) + 1, ", paid" if m.get("paid", false) else ""])
		lines.append("%s: opinion %d, %s%s" % [c.name, Memory.opinion_of_player(s, c), _main.town.activity_of(id),
			"" if known.is_empty() else "\n    " + "; ".join(known)])
	_report.text = "\n".join(lines)
