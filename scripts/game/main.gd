class_name Main
extends Node2D
## ROMA - the game scene.
##
## This script connects everything. It starts a new life or loads a saved one,
## places the people of the district on the map, runs the clock, and turns
## the player's key presses into actions. Its parts, in this folder:
##   conversations.gd   talking to people and the choices it offers
##   bakery_actions.gd  the player in the bread line, stealing, being confronted
##   followers.gd       angry protesters following the player
##   senate_menu.gd     speaking in the Senate for a law
##   dev_tools.gd       the playtesting panel (` key)
##
## Where things live:
##   data/*.json        content: people, prices, laws, text, calendar, map
##   scripts/core/      loading content, character records, the clock, saving
##   scripts/systems/   game rules: standing, economy, survival, laws
##   scripts/world/     things on the map: the city and the people
##   scripts/ui/        screens and panels

@onready var city_map: CityMap = $CityMap
@onready var people_layer: Node2D = $People
@onready var camera: Camera2D = $Camera2D
@onready var hud: Hud = $UI/Hud
@onready var dialogue: DialogueBox = $UI/DialogueBox
@onready var creator: CharacterCreator = $UI/CharacterCreator

## Everything that gets saved. null while the character creator is showing.
var state: GameState = null

var player: Person = null
## The person close enough to talk to, if any.
var nearby: Person = null
## Named NPCs on the map, by id.
var npc_nodes: Dictionary = {}
var beggars: Array[Person] = []
## Runs the daily life of the district's people.
var town: TownLife = null

var conversations := Conversations.new(self)
var bakery := BakeryActions.new(self)
var followers := Followers.new(self)
var senate := SenateMenu.new(self)

## The world is simulated in steps of at most this many real seconds.
const SIM_STEP := 0.5
## While fast-forwarding, how many steps to run per frame (120 = one game
## day in about 10 frames at normal settings).
const SKIP_STEPS_PER_FRAME := 120
## How many times faster than normal the world runs (dev tool; 1 = normal).
var time_speed := 1.0
## While fast-forwarding: the game minute to stop at, what the player is
## doing meanwhile, and what to do afterwards. -1 = not fast-forwarding.
var _skip_until := -1.0
var _skip_doing := ""
var _skip_done := Callable()
## 0 = jump through the time as fast as possible (resting, sleeping). Above 0 =
## run the world this many times faster than normal, so what happens can be
## watched (the player's work).
var _skip_speed := 0.0
## The dev tools panel (` key), if dev_tools is on in settings.json.
var dev_tools: DevTools = null
## The arrow over where to go during a shift worked by hand.
var work_marker: WorkMarker = null


# ===========================================================================
# Starting, saving and loading
# ===========================================================================

func _ready() -> void:
	randomize()
	creator.start_requested.connect(_on_start_requested)
	creator.continue_requested.connect(_load_game)
	creator.setup(Content.stations, Content.errors, SaveSystem.has_save())
	if not Content.errors.is_empty():
		return  # The creator screen lists the problems; nothing else can run.
	set_zoom(float(Content.settings["zoom"]["default"]))
	get_viewport().size_changed.connect(func() -> void: set_zoom(camera.zoom.x))

	city_map.build(Content.map)
	var size := city_map.world_size
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(size.x)
	camera.limit_bottom = int(size.y)
	camera.position = size / 2.0
	camera.make_current()
	work_marker = WorkMarker.new()
	work_marker.z_index = 50
	work_marker.visible = false
	add_child(work_marker)
	if Content.settings.get("dev_tools", false):
		dev_tools = DevTools.new(self)
		$UI.add_child(dev_tools)


## When the game closes, let go of the town (see TownLife.close).
func _exit_tree() -> void:
	if town != null:
		town.close()


func _on_start_requested(player_name: String, station_id: String) -> void:
	_enter_world(GameState.new_game(player_name, station_id), {})
	hud.toast("Welcome to Rome, %s. Find work, find patrons, find power." % state.player.name, 5.0)


## Puts a game (new or loaded) on the map. positions: id -> [x, y] from a save.
func _enter_world(new_state: GameState, positions: Dictionary) -> void:
	_clear_world()
	state = new_state

	var start := city_map.world_size / 2.0
	var station := Content.find_station(state.player.station)
	if not station.is_empty():
		start = Content.to_vec2(station["spawn"])
	if positions.has("player"):
		start = Content.to_vec2(positions["player"])
	player = _spawn(state.player, start)
	player.is_player = true
	player.queue_redraw()

	_spawn_npcs(positions)
	refresh_crowds()
	town = TownLife.new(state, city_map, npc_nodes, people_layer)
	town.message.connect(func(text: String) -> void: hud.toast(text, 5.0))
	town.work_event.connect(func(title: String, text: String, options: Array, leave_label: String, on_leave: Callable) -> void:
		dialogue.open(title if title != "" else "On the road", text, options, leave_label, on_leave))

	creator.visible = false
	get_viewport().gui_release_focus()
	camera.position = player.position
	camera.position_smoothing_enabled = true
	camera.reset_smoothing()


func _clear_world() -> void:
	dialogue.close()
	for c in people_layer.get_children():
		people_layer.remove_child(c)
		c.queue_free()
	npc_nodes.clear()
	beggars.clear()
	followers.clear()
	player = null
	nearby = null
	_skip_until = -1.0
	_skip_speed = 0.0
	_skip_done = Callable()
	if town != null:
		town.close()
	town = null


## Shows the arrow over where the player is meant to go on a shift by hand.
func _update_work_marker() -> void:
	var spot: Variant = town.player_work.objective_spot() if town != null else null
	work_marker.visible = spot != null
	if spot != null:
		work_marker.position = spot


func _save_game() -> void:
	if town.player_work.by_hand:
		hud.toast("Finish the shift before saving, or give it up from the menu.", 4.0)
		return
	var positions := {"player": [player.position.x, player.position.y]}
	for id: String in npc_nodes:
		var p: Person = npc_nodes[id]
		positions[id] = [p.position.x, p.position.y]
	var error := SaveSystem.save_game(state, positions)
	if error == "":
		hud.toast("Game saved.", 2.5)
	else:
		hud.toast("Could not save the game: " + error, 4.0)


func _load_game() -> void:
	var result := SaveSystem.load_game()
	if result.has("error"):
		var msg := "Could not load the game: %s." % result["error"]
		if state == null:
			creator.show_message(msg)
		else:
			hud.toast(msg, 4.0)
		return
	_enter_world(result["state"], result["positions"])
	hud.toast("Game loaded. %s, %s." % [state.clock.date_text(), state.clock.part_of_day()], 3.0)


# ===========================================================================
# Placing people on the map
# ===========================================================================

func _spawn(who: Character, pos: Vector2, wander: float = 0.0) -> Person:
	var p := Person.new()
	p.setup(who, pos, city_map, wander)
	people_layer.add_child(p)
	return p


func _spawn_npcs(positions: Dictionary) -> void:
	for entry: Dictionary in Content.people:
		var id: String = entry["id"]
		if not state.npcs.has(id):
			continue
		var pos := city_map.door_of(entry["home"])
		if entry.has("position"):
			pos = Content.to_vec2(entry["position"])
		if positions.has(id):
			pos = Content.to_vec2(positions[id])
		var p := _spawn(state.npcs[id], pos)
		p.speed = float(Content.settings["npc_walk_speed"])
		npc_nodes[id] = p
		if entry.get("attendants", false):
			_add_attendants(p)


func _add_attendants(noble: Person) -> void:
	var g: Dictionary = Content.crowds["attendant"]
	for offset: Array in g["offsets"]:
		var who := Character.extra(String(g["name"]).replace("{name}", noble.record.name), "attendant", int(g["standing"]), g["tunic"])
		var attendant := _spawn(who, noble.position + Content.to_vec2(offset))
		attendant.is_attendant = true
		attendant.follow = noble
		attendant.follow_offset = Content.to_vec2(offset)
		attendant.queue_redraw()
		noble.attendants.append(attendant)


## Beggars grow in number as bread gets expensive (data/crowds.json). Angry
## crowds are the district's own hungry people (world/protests.gd).
func refresh_crowds() -> void:
	var b: Dictionary = Content.crowds["beggar"]
	var normal_price := int(Content.economy["bread"]["normal_price"])
	var want_beggars := clampi(int(b["min"]) + int((state.bread_price - normal_price) / float(b["price_step"])), int(b["min"]), int(b["max"]))
	_resize_crowd(beggars, want_beggars, b, "beggar", false)


func _resize_crowd(crowd: Array[Person], wanted: int, template: Dictionary, role: String, angry: bool) -> void:
	while crowd.size() > wanted:
		var old: Person = crowd.pop_back()
		if is_instance_valid(old):
			old.queue_free()
	var area := Content.to_rect(template["area"])
	while crowd.size() < wanted:
		var pos := area.position + Vector2(randf() * area.size.x, randf() * area.size.y)
		var who := Character.extra(template["name"], role, int(template["standing"]), template["tunic"])
		var p := _spawn(who, pos, float(template["wander"]))
		p.angry = angry
		p.queue_redraw()
		crowd.append(p)


## Zooms the camera in (+1) or out (-1) by one step (settings.json, zoom).
func zoom_by(steps: int) -> void:
	set_zoom(camera.zoom.x * pow(float(Content.settings["zoom"]["step"]), steps))


## Sets the camera zoom (2 = normal, higher = closer), never further out
## than where the map fills the window, so nothing outside it shows.
func set_zoom(z: float) -> void:
	var view := get_viewport().get_visible_rect().size
	var furthest := maxf(view.x / city_map.world_size.x, view.y / city_map.world_size.y)
	z = clampf(z, furthest, float(Content.settings["zoom"]["closest"]))
	camera.zoom = Vector2(z, z)


# ===========================================================================
# Main loop and time
# ===========================================================================

func _process(delta: float) -> void:
	if state == null:
		return
	if is_skipping():
		_continue_skip(delta)
	elif not dialogue.is_open:
		bakery.walk_in_line(delta)
		_move_player(delta)
		_simulate(delta * time_speed)
		_check_collapse()
		_update_nearby()
	camera.position = player.position
	_update_work_marker()
	hud.set_status(_status_text())


## Runs the world for this many real seconds, in small steps so that people
## keep walking, shopping and noticing things even when time is sped up.
## The one place real seconds turn into game minutes.
func _simulate(real_seconds: float) -> void:
	var minutes_per_second := GameClock.MINUTES_PER_DAY / float(Content.settings["day_length_seconds"])
	while real_seconds > 0.00001:
		var step := minf(real_seconds, SIM_STEP)
		real_seconds -= step
		var game_minutes := step * minutes_per_second
		Survival.add_hunger(state.player, game_minutes)
		_pass_time(game_minutes, step)
		followers.update()


func is_skipping() -> bool:
	return _skip_until >= 0.0


## Fast-forwards the world by `minutes` of game time: the player stays where
## they are (sleeping, working...) while everyone else carries on. `doing`
## is shown on screen meanwhile; `done` runs when the time is up. With a
## `speed` above 0 the time does not jump: the world runs that many times
## faster than normal, so the player can watch.
func skip_time(minutes: float, doing: String, done: Callable = Callable(), speed: float = 0.0) -> void:
	if is_skipping() or minutes <= 0.0:
		return
	if dialogue.is_open:
		dialogue.close()
	_skip_until = state.clock.minutes + minutes
	_skip_doing = doing
	_skip_done = done
	_skip_speed = speed


## Fast-forwards to the next time the clock shows `hour` (0-23).
func skip_to_hour(hour: int, doing: String, done: Callable = Callable()) -> void:
	var now := fmod(state.clock.minutes, GameClock.MINUTES_PER_DAY)
	var minutes := hour * 60.0 - now
	if minutes <= 0.0:
		minutes += GameClock.MINUTES_PER_DAY
	skip_time(minutes, doing, done)


func _continue_skip(delta: float) -> void:
	var minutes_per_second := GameClock.MINUTES_PER_DAY / float(Content.settings["day_length_seconds"])
	if _skip_speed > 0.0:
		var left := _skip_until - state.clock.minutes
		if left > 0.001:
			_simulate(minf(delta * _skip_speed, left / minutes_per_second))
	else:
		for i in SKIP_STEPS_PER_FRAME:
			var left := _skip_until - state.clock.minutes
			if left <= 0.001:
				break
			_simulate(minf(SIM_STEP, left / minutes_per_second))
	hud.set_prompt("%s...   %s, hour %d" % [_skip_doing, state.clock.date_text(), state.clock.hour()])
	if state.clock.minutes < _skip_until - 0.001:
		return
	# Land exactly on the target, so "until hour 6" never shows 5:59.
	if state.clock.minutes < _skip_until:
		_pass_time(_skip_until - state.clock.minutes)
	_skip_until = -1.0
	_skip_speed = 0.0
	var done := _skip_done
	_skip_done = Callable()
	if done.is_valid():
		done.call()
	_check_collapse()
	_update_nearby()


## Moves the clock forward, runs whatever happens when a new day begins, and
## lets the town live. Used both for normal time passing (real_delta = the
## frame's real seconds) and for time skipped by actions (real_delta = 0).
func _pass_time(game_minutes: float, real_delta: float = 0.0) -> void:
	var new_days := state.clock.advance(game_minutes)
	for i in new_days:
		_start_new_day()
	if town != null:
		town.asks.paused = is_skipping()
		town.update(real_delta, game_minutes)


func _start_new_day() -> void:
	Economy.new_day(state)
	Laws.new_day(state)
	if town != null:
		town.on_new_day()
	refresh_crowds()
	hud.toast("%s begins. Bread now costs %s a loaf." % [state.clock.date_text(), Money.text(state.bread_price)], 3.0)


func _check_collapse() -> void:
	var lost := Survival.collapse_if_starving(state.player)
	if lost >= 0:
		skip_time(Survival.collapse_minutes(), "You have collapsed from hunger", func() -> void:
			hud.toast("You wake hours later, %s lighter. Buy bread!" % Money.text(lost), 5.0))


func _move_player(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	var running := dir != Vector2.ZERO and Input.is_key_pressed(KEY_SHIFT)
	town.player_work.running = running
	if dir == Vector2.ZERO:
		return
	var speed := float(Content.settings["player_walk_speed"])
	if running:
		speed = float(Content.settings["player_run_speed"])
	var step := dir.normalized() * speed * delta
	# Try each direction separately so the player slides along walls.
	var px := player.position + Vector2(step.x, 0.0)
	if not city_map.is_blocked(px):
		player.position = px
	var py := player.position + Vector2(0.0, step.y)
	if not city_map.is_blocked(py):
		player.position = py


func _update_nearby() -> void:
	var bread := town.bread
	var best: Person = null
	var best_distance := float(Content.settings["talk_distance"])
	for c in people_layer.get_children():
		var p := c as Person
		if p == null or p == player or p.is_queued_for_deletion() or not p.visible:
			continue
		var d := player.position.distance_to(p.position)
		if d < best_distance:
			best_distance = d
			best = p
	# At the front of the bread line, E always talks to whoever is serving.
	var place := bread.place_in_queue(player)
	if place == 0 and bread.server() != null and bread.server().visible:
		best = bread.server()
	if best != nearby:
		if nearby != null and is_instance_valid(nearby):
			nearby.set_show_name(false)
		nearby = best
		if nearby != null:
			nearby.set_show_name(true)
	var steal_note := ""
	if bakery.can_steal():
		var eyes := town.witnesses.witnesses_of(player.position).size()
		steal_note = "   [T]  Grab a loaf from the counter (%s)" % ("nobody is watching" if eyes == 0 else "%d %s can see you" % [eyes, "person" if eyes == 1 else "people"])
	var line_text: Dictionary = Content.dialogue["bread_line"]
	if place == 0 and nearby == bread.server() and nearby != null:
		hud.set_prompt(String(line_text["your_turn_prompt"]).replace("{server}", nearby.record.name) + steal_note)
	elif place > 0:
		hud.set_prompt(String(line_text["waiting_prompt"]).replace("{count}", str(place)) + steal_note)
	elif bakery.near_line():
		hud.set_prompt(String(line_text["join_prompt"]).replace("{count}", str(bread.queue.size())) + steal_note)
	elif nearby != null:
		hud.set_prompt("[E]  Talk to %s%s" % [nearby.record.name, steal_note])
	elif steal_note != "":
		hud.set_prompt(steal_note.strip_edges())
	else:
		hud.set_prompt("WASD / arrows: move   Shift: run   E: talk   L: speak in the Senate (senators)   R: rest / sleep   F: eat a loaf you carry   I: show what people are doing   Esc: menu")


func _status_text() -> String:
	var c := state.player
	var station := Content.find_station(c.station)
	var station_name: String = station.get("name", "?")
	var text := "%s  -  %s (%s)\n%s order, %s census class\nDay %d: %s, %s     Money: %s\nStanding: %d%s     Favour of the people: %d\nHunger: %d%%%s     Bread: %s a loaf (bakery: %s)     Unrest: %d" % [
		c.name, station_name, StandingRules.rank_title(c.standing),
		Content.social_name("orders", c.order), Content.social_name("census_classes", c.census_class),
		state.clock.day_index() + 1, state.clock.date_text(), state.clock.part_of_day(), Money.text(c.money),
		c.standing, _client_text(), c.popularity,
		int(c.hunger), "" if c.loaves == 0 else " (carrying %d loaves, F to eat)" % c.loaves, Money.text(state.bread_price), _bakery_text(), state.unrest]
	if town != null and town.player_work.by_hand:
		text += "
" + town.player_work.objective_text()
	for promise in Favours.open_promises(state):
		var lines: Dictionary = Content.dialogue["asks"]["promise_status"]
		text += "\n" + String(lines.get(promise["kind"], lines["other"])).replace("{who}", promise["who"]).replace("{target}", city_map.label_of(promise["target"]))
	return text


## Eats a loaf the player carries (F key).
func eat_carried_loaf() -> void:
	var lines: Dictionary = Content.dialogue["asks"]["carry"]
	if state.player.loaves < 1:
		hud.toast(lines["none"], 2.5)
		return
	state.player.loaves -= 1
	Economy.eat_loaf(state.player)
	hud.toast(lines["eat"], 2.5)


func _client_text() -> String:
	if state.player.patron == "" or not state.npcs.has(state.player.patron):
		return ""
	return " (client of %s)" % state.npcs[state.player.patron].name


func _bakery_text() -> String:
	var next_hour := Economy.next_delivery_hour(state)
	var more := "" if next_hour < 0 else ", more at hour %d" % next_hour
	if town != null and not town.bread.is_open():
		return "closed"
	if state.bread_stock <= 0:
		return "sold out" if next_hour < 0 else "empty" + more
	return "%d on the counter%s" % [state.bread_stock, more]


# ===========================================================================
# Input
# ===========================================================================

func _unhandled_input(event: InputEvent) -> void:
	if state == null:
		return
	var wheel := event as InputEventMouseButton
	if wheel != null and wheel.pressed:
		if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(1)
		elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(-1)
		return
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_EQUAL, KEY_KP_ADD:
			zoom_by(1)
			return
		KEY_MINUS, KEY_KP_SUBTRACT:
			zoom_by(-1)
			return
		KEY_0, KEY_KP_0:
			set_zoom(float(Content.settings["zoom"]["default"]))
			return
	if key.echo:
		return
	if key.keycode == KEY_QUOTELEFT and dev_tools != null:
		dev_tools.visible = not dev_tools.visible
		return
	if is_skipping():
		return
	match key.keycode:
		KEY_E:
			if dialogue.is_open:
				dialogue.close()
			elif bakery.near_line():
				bakery.join_line()
			elif nearby != null and is_instance_valid(nearby):
				conversations.talk(nearby)
		KEY_ESCAPE:
			if dialogue.is_open:
				dialogue.close()
			else:
				_open_game_menu()
		KEY_L:
			if not dialogue.is_open:
				senate.open()
		KEY_I:
			Person.show_info = not Person.show_info
		KEY_R:
			if not dialogue.is_open:
				_open_rest_menu()
		KEY_T:
			if not dialogue.is_open and bakery.can_steal():
				bakery.steal()
		KEY_F:
			if not dialogue.is_open:
				eat_carried_loaf()


# ===========================================================================
# Menus
# ===========================================================================

## Esc menu. Function keys are avoided on purpose: when the game runs inside
## the Godot editor, the editor uses them (F5 runs the project, F9 pauses it).
func _open_game_menu() -> void:
	var options: Array = [
		{"label": "Save game", "call": func() -> void:
			dialogue.close()
			_save_game()},
	]
	if SaveSystem.has_save():
		options.append({"label": "Load saved game", "call": _load_game})
	options.append({"label": "Rest or sleep   [R]", "call": _open_rest_menu})
	if town.player_work.by_hand:
		options.append({"label": "Give up the shift (no pay)", "call": func() -> void:
			dialogue.close()
			town.player_work.abandon(player)
			hud.toast("You give up the shift.", 3.0)})
	if dev_tools != null:
		options.append({"label": "Dev tools   [`]", "call": func() -> void:
			dialogue.close()
			dev_tools.visible = true})
	options.append({"label": "Start a new life", "call": _confirm_new_life})
	dialogue.open("Game menu", "Time stands still while this menu is open.", options, "Resume   [Esc]")


func _confirm_new_life() -> void:
	dialogue.open("Start a new life?",
		"You will return to the opening screen. Anything you have not saved will be lost.",
		[{"label": "Yes, start a new life", "call": _return_to_creator}],
		"No, go back   [Esc]")


## Leaves the current game and shows the opening screen again.
func _return_to_creator() -> void:
	_clear_world()
	state = null
	hud.set_status("")
	hud.set_prompt("")
	hud.toast("", 0.0)
	camera.position_smoothing_enabled = false
	camera.position = city_map.world_size / 2.0
	creator.show_again(SaveSystem.has_save())


## The rest menu (R key or Esc menu). The player has no home yet, so they
## rest wherever they are (SIMPLIFIED placeholder until housing exists).
func _open_rest_menu() -> void:
	if town.player_work.by_hand:
		dialogue.close()
		hud.toast("You are on shift. Finish it, or give it up from the menu.", 3.5)
		return
	dialogue.open("Rest", "Time passes quickly while you rest. People go about their day, and you still get hungry.", [
		{"label": "Wait one hour", "call": func() -> void: skip_time(60.0, "Waiting")},
		{"label": "Wait until midday (hour 12)", "call": func() -> void: skip_to_hour(12, "Waiting")},
		{"label": "Sleep until dawn (hour 6)", "call": func() -> void:
			skip_to_hour(6, "Sleeping", func() -> void: hud.toast("You wake at dawn, %s." % state.clock.date_text(), 4.0))},
	], "Back   [Esc]")
