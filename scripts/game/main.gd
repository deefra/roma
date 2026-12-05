extends Node2D
## ROMA - the game scene.
##
## This script connects everything. It starts a new life or loads a saved one,
## places the people of the district on the map, runs the clock, and handles
## talking and the player's actions.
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
## Angry citizens following the player: Person -> {"until": minute}; and
## those resting after giving up: Person -> minute they may follow again.
var _followers: Dictionary = {}
var _follow_rest: Dictionary = {}
var _next_shout := 0.0
## Runs the daily life of the district's people.
var town: TownLife = null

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
## The dev tools panel (` key), if dev_tools is on in settings.json.
var dev_tools: DevTools = null
## True once the conversation has opened for the player's turn at the bread counter.
var _turn_offered := false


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
	if Content.settings.get("dev_tools", false):
		dev_tools = DevTools.new(self)
		$UI.add_child(dev_tools)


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
	_refresh_crowds()
	town = TownLife.new(state, city_map, npc_nodes, people_layer)
	town.message.connect(func(text: String) -> void: hud.toast(text, 5.0))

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
	_followers.clear()
	_follow_rest.clear()
	player = null
	nearby = null
	_skip_until = -1.0
	_skip_done = Callable()
	town = null


func _save_game() -> void:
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
## crowds are the district's own hungry people (town_life.gd, protest).
func _refresh_crowds() -> void:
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


## Protesters at the Forum (town_life.gd, real hungry people) who blame the
## player for a law follow them when they see them, and shout at them
## (society.json, protest.follow). Walking away steadily shakes them off.
func _update_followers() -> void:
	var cfg: Dictionary = Content.society["protest"]["follow"]
	var lines: Dictionary = Content.dialogue["protest"]
	var now := state.clock.minutes
	# Stop following: time is up, left behind, or no longer protesting (they
	# ate, or their shift started).
	for p: Person in _followers.keys():
		if is_instance_valid(p) and p.follow != null and now < float(_followers[p]["until"]) and town.is_protesting(p.record.id):
			continue
		_followers.erase(p)
		if is_instance_valid(p):
			p.follow = null
			_follow_rest[p.record.id] = now + float(cfg["rest_minutes"])
			town.return_to_forum(p)
			hud.toast(String(lines["gave_up"]).replace("{who}", p.record.name), 3.0)
	if is_skipping():
		return
	# Start following: protesters who blame the player and see them.
	for p in town.protesters():
		if _followers.size() >= int(cfg["max_followers"]):
			break
		if _followers.has(p) or p.inside != "" or now < float(_follow_rest.get(p.record.id, -1.0)) or not _blames_for_law(p.record):
			continue
		if p.position.distance_to(player.position) > float(cfg["notice_range"]) or not city_map.line_of_sight(p.position, player.position):
			continue
		_followers[p] = {"until": now + float(cfg["follow_minutes"])}
		p.follow = player
		p.follow_offset = Vector2(randf_range(-30.0, 30.0), randf_range(22.0, 34.0))
		p.follow_speed = float(cfg["speed"])
		p.follow_lose_distance = float(cfg["lose_distance"])
		_next_shout = maxf(_next_shout, now + 2.0)
		hud.toast(String(lines["start_following"]).replace("{who}", p.record.name), 3.0)
	# Shout now and then.
	if not _followers.is_empty() and now >= _next_shout:
		var gap: Array = cfg["shout_every_minutes"]
		_next_shout = now + randf_range(float(gap[0]), float(gap[1]))
		var who: Person = _followers.keys().pick_random()
		var shouts: Array = lines["shouts"]
		hud.toast("%s: %s" % [who.record.name, String(shouts.pick_random()).replace("{name}", state.player.name)], 3.5)


## True if this person knows of a law the player pushed and holds it against them.
func _blames_for_law(c: Character) -> bool:
	var m := Memory.latest_law_by(c, "player")
	return not m.is_empty() and Memory.law_weight(state, c, m["law"]) < 0.0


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
		_continue_skip()
	elif not dialogue.is_open:
		_walk_in_line(delta)
		_move_player(delta)
		_simulate(delta * time_speed)
		_check_collapse()
		_update_nearby()
	camera.position = player.position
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
		_update_followers()


func is_skipping() -> bool:
	return _skip_until >= 0.0


## Fast-forwards the world by `minutes` of game time: the player stays where
## they are (sleeping, working...) while everyone else carries on. `doing`
## is shown on screen meanwhile; `done` runs when the time is up.
func skip_time(minutes: float, doing: String, done: Callable = Callable()) -> void:
	if is_skipping() or minutes <= 0.0:
		return
	if dialogue.is_open:
		dialogue.close()
	_skip_until = state.clock.minutes + minutes
	_skip_doing = doing
	_skip_done = done


## Fast-forwards to the next time the clock shows `hour` (0-23).
func skip_to_hour(hour: int, doing: String, done: Callable = Callable()) -> void:
	var now := fmod(state.clock.minutes, GameClock.MINUTES_PER_DAY)
	var minutes := hour * 60.0 - now
	if minutes <= 0.0:
		minutes += GameClock.MINUTES_PER_DAY
	skip_time(minutes, doing, done)


func _continue_skip() -> void:
	var minutes_per_second := GameClock.MINUTES_PER_DAY / float(Content.settings["day_length_seconds"])
	for i in SKIP_STEPS_PER_FRAME:
		var left := _skip_until - state.clock.minutes
		if left <= 0.001:
			break
		_simulate(minf(SIM_STEP, left / minutes_per_second))
	hud.set_prompt("%s...   %s, hour %d" % [_skip_doing, state.clock.date_text(), state.clock.hour()])
	if state.clock.minutes < _skip_until - 0.001:
		return
	_skip_until = -1.0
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
		town.update(real_delta, game_minutes)


func _start_new_day() -> void:
	Economy.new_day(state)
	Laws.new_day(state)
	if town != null:
		town.on_new_day()
	_refresh_crowds()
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
	if dir == Vector2.ZERO:
		return
	var speed := float(Content.settings["player_walk_speed"])
	if Input.is_key_pressed(KEY_SHIFT):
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
	var place := town.place_in_queue(player)
	if place == 0 and town.server() != null and town.server().visible:
		best = town.server()
	if best != nearby:
		if nearby != null and is_instance_valid(nearby):
			nearby.set_show_name(false)
		nearby = best
		if nearby != null:
			nearby.set_show_name(true)
	var steal_note := ""
	if _can_steal():
		var eyes := town.witnesses_of(player.position).size()
		steal_note = "   [T]  Grab a loaf from the counter (%s)" % ("nobody is watching" if eyes == 0 else "%d %s can see you" % [eyes, "person" if eyes == 1 else "people"])
	var line_text: Dictionary = Content.dialogue["bread_line"]
	if place == 0 and nearby == town.server() and nearby != null:
		hud.set_prompt(String(line_text["your_turn_prompt"]).replace("{server}", nearby.record.name) + steal_note)
	elif place > 0:
		hud.set_prompt(String(line_text["waiting_prompt"]).replace("{count}", str(place)) + steal_note)
	elif _near_bread_line():
		hud.set_prompt(String(line_text["join_prompt"]).replace("{count}", str(town.queue.size())) + steal_note)
	elif nearby != null:
		hud.set_prompt("[E]  Talk to %s%s" % [nearby.record.name, steal_note])
	elif steal_note != "":
		hud.set_prompt(steal_note.strip_edges())
	else:
		hud.set_prompt("WASD / arrows: move   Shift: run   E: talk   L: speak in the Senate (senators)   R: rest / sleep   I: show what people are doing   Esc: menu")


func _status_text() -> String:
	var c := state.player
	var station := Content.find_station(c.station)
	var station_name: String = station.get("name", "?")
	return "%s  -  %s (%s)\n%s order, %s census class\nDay %d: %s, %s     Money: %s\nStanding: %d%s     Favour of the people: %d\nHunger: %d%%     Bread: %s a loaf (bakery: %s)     Unrest: %d" % [
		c.name, station_name, StandingRules.rank_title(c.standing),
		Content.social_name("orders", c.order), Content.social_name("census_classes", c.census_class),
		state.clock.day_index() + 1, state.clock.date_text(), state.clock.part_of_day(), Money.text(c.money),
		c.standing, _client_text(), c.popularity,
		int(c.hunger), Money.text(state.bread_price), _bakery_text(), state.unrest]


func _client_text() -> String:
	if state.player.patron == "" or not state.npcs.has(state.player.patron):
		return ""
	return " (client of %s)" % state.npcs[state.player.patron].name


func _bakery_text() -> String:
	var next_hour := Economy.next_delivery_hour(state)
	var more := "" if next_hour < 0 else ", more at hour %d" % next_hour
	if town != null and not town.bakery_open():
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
			elif _near_bread_line():
				_join_bread_line()
			elif nearby != null and is_instance_valid(nearby):
				_talk(nearby)
		KEY_ESCAPE:
			if dialogue.is_open:
				dialogue.close()
			else:
				_open_game_menu()
		KEY_L:
			if not dialogue.is_open:
				_propose_law_menu()
		KEY_I:
			Person.show_info = not Person.show_info
		KEY_R:
			if not dialogue.is_open:
				_open_rest_menu()
		KEY_T:
			if not dialogue.is_open and _can_steal():
				_steal_bread()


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


# ===========================================================================
# Talking
# ===========================================================================

## How someone treats the player: set by the difference in standing, then
## lowered by what they remember of the player (GAME_DESIGN.md 8.1).
func _reaction_tier(npc: Person) -> int:
	var tier := StandingRules.reaction_tier(state.player.standing, npc.record.standing)
	var opinion := Memory.opinion_of_player(state, npc.record)
	var r: Dictionary = Content.society["reactions"]
	if opinion <= int(r["tier_down_two_at"]):
		tier -= 2
	elif opinion <= int(r["tier_down_one_at"]):
		tier -= 1
	elif opinion >= int(r["tier_up_one_at"]):
		tier += 1
	return clampi(tier, -2, 2)


## A line about the latest law the player pushed that this person knows of,
## or "" (dialogue.json, law_talk).
func _law_line(npc: Person) -> String:
	var m := Memory.latest_law_by(npc.record, "player")
	if m.is_empty() or Memory.law_weight(state, npc.record, m["law"]) == 0.0:
		return ""
	var lines: Dictionary = Content.dialogue["law_talk"].get(m["law"], {})
	var rep := Memory.law_reputation(m["law"])
	var hungry: bool = Memory.law_in_force(state, m["law"]) and npc.record.hunger >= float(rep.get("hungry_at", 55))
	if hungry and lines.has("hungry"):
		return lines["hungry"]
	return lines.get("knows", "")


## A line about the theft this person remembers, or "" if none.
func _theft_line(npc: Person) -> String:
	var m := Memory.worst_theft_by(npc.record, "player")
	if m.is_empty():
		return ""
	var lines: Dictionary = Content.dialogue["theft"]
	var victim: Character = state.npcs.get(m["victim"])
	var victim_name := victim.name if victim != null else "someone"
	var line: String
	if m["victim"] == npc.record.id:
		line = lines["victim"]
	elif m["how"] == "told":
		var teller: Character = state.npcs.get(m.get("from", ""))
		line = lines["told"] if teller != null and teller != victim else lines["told_unknown"]
		if teller != null:
			line = line.replace("{teller}", teller.name)
	else:
		line = lines[m["how"]]
	return line.replace("{victim}", victim_name)


func _greeting(npc: Person, tier: int) -> String:
	var d := Content.dialogue
	var line: String
	match npc.record.role:
		"beggar":
			line = d["beggar"]["to_superior"] if tier >= 1 else d["beggar"]["to_others"]
		_:
			var group: String = d["role_groups"].get(npc.record.role, d["default_group"])
			line = d["greetings"][group][str(tier)]
	return line.replace("{name}", state.player.name)


func _first_attendant(noble: Person) -> Person:
	for g in noble.attendants:
		if is_instance_valid(g):
			return g
	return null


func _shove_player_away_from(from: Person) -> void:
	var dir := (player.position - from.position).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.DOWN
	for dist: float in [50.0, 40.0, 30.0, 20.0]:
		var np := player.position + dir * dist
		if not city_map.is_blocked(np):
			player.position = np
			return


## Opens a conversation. `note` replaces the greeting, e.g. after an action.
func _talk(npc: Person, note: String = "") -> void:
	var tier := _reaction_tier(npc)
	var who := npc.record

	# The powerful don't talk to nobodies, and their retinue makes sure of it.
	# ...except in the morning, when a great man receives callers at his door.
	if who.role == "noble" and tier <= -2 and note == "" and not town.is_receiving(who.id):
		var attendant := _first_attendant(npc)
		if attendant != null:
			_shove_player_away_from(npc)
			hud.toast("%s's attendants push you back." % who.name, 3.5)
			dialogue.open(attendant.record.name, String(Content.dialogue["attendant_turns_away"]).replace("{noble}", who.name), [])
			return
		dialogue.open(who.name, _greeting(npc, tier), [])
		return

	var text := note
	if note == "":
		text = _greeting(npc, tier)
		var theft := _theft_line(npc)
		if theft != "":
			text += "\n\n" + theft
		var law_line := _law_line(npc)
		if law_line != "":
			text += "\n\n" + law_line
		elif town.is_protesting(who.id):
			text += "\n\n" + String(Content.dialogue["protest"]["complaint"])
	var options: Array = []
	var econ := Content.economy

	# Whoever sells at the bread counter sells bread, unless they (or the
	# baker they sell for) won't deal with a known thief.
	if npc == town.server():
		var refuse_at := int(Content.society["reactions"]["refuse_trade_at"])
		var baker := Economy.baker_record(state)
		var line_text: Dictionary = Content.dialogue["bread_line"]
		if Memory.opinion_of_player(state, who) <= refuse_at:
			text += "\n\n" + String(Content.dialogue["theft"]["refuse_trade"])
		elif baker != null and baker != who and Memory.opinion_of_player(state, baker) <= refuse_at:
			text += "\n\n" + String(Content.dialogue["theft"]["refuse_trade_master"])
		elif state.bread_stock <= 0:
			var next_hour := Economy.next_delivery_hour(state)
			if next_hour >= 0:
				text += "\n\n" + String(line_text["empty_more_coming"]).replace("{hour}", str(next_hour))
			else:
				text += "\n\n" + String(line_text["sold_out_today"])
		else:
			# Customers are served in turn (see the bread line in town_life.gd).
			var lines: Dictionary = Content.dialogue["bread_line"]
			var place := town.place_in_queue(player)
			if place == 0 or (place < 0 and town.queue.is_empty()):
				text += "\n\nBread today: %s a loaf, %d left. You have %s." % [Money.text(state.bread_price), state.bread_stock, Money.text(state.player.money)]
				options.append({"label": "Buy a loaf (%s)" % Money.text(state.bread_price), "call": _buy_bread.bind(npc)})
			elif place > 0:
				text += "\n\n" + String(lines["in_line"]).replace("{count}", str(place))
			else:
				text += "\n\n" + String(lines["wait_your_turn"])
				options.append({"label": lines["join"], "call": _join_bread_line})

	match who.role:
		"merchant":
			if state.player.standing < int(econ["work"]["max_standing"]):
				var pay: Array = econ["work"]["pay"]
				text += "\n\nThey are always looking for strong backs to unload crates."
				options.append({"label": "Work a shift (%d-%d asses)" % [int(pay[0]), int(pay[1])], "call": _work.bind(npc)})
			else:
				text += "\n\n\"Surely a person of your standing isn't looking for stall work?\""
		"beggar":
			options.append({"label": "Give a coin (%s)" % Money.text(int(econ["charity"]["coin"])), "call": _give_coin.bind(npc)})
		"townsperson":
			options.append({"label": "Ask what people are saying", "call": _ask_rumor.bind(npc)})

	if town.takes_clients(who.id):
		text += _patron_options(npc, options)

	dialogue.open(who.name, text, options)


## Adds the patron-client choices for a great man to `options`; returns any
## text to add to the conversation (GAME_DESIGN.md 4.3, 8.1).
func _patron_options(npc: Person, options: Array) -> String:
	var lines: Dictionary = Content.dialogue["patronage"]
	var cfg: Dictionary = Content.society["patronage"]
	var p := state.player
	var who := npc.record
	if p.patron == who.id:
		if p.last_salutatio_day == state.clock.day_index():
			return "\n\n" + String(lines["already_greeted"])
		if town.is_receiving(who.id):
			options.append({"label": lines["greet"], "call": _salutatio.bind(npc)})
			return ""
		var hours: Array = cfg["salutatio_hours"]
		return "\n\n" + String(lines["reminder"]).replace("{from}", str(int(hours[0]))).replace("{to}", str(int(hours[1])))
	if p.patron != "" or who.standing - p.standing < int(cfg["min_standing_gap"]):
		return ""
	if Memory.opinion_of_player(state, who) < 0:
		return "\n\n" + String(lines["refuse_thief"])
	options.append({"label": lines["offer"], "call": _become_client.bind(npc)})
	return ""


func _become_client(npc: Person) -> void:
	var cfg: Dictionary = Content.society["patronage"]
	state.player.patron = npc.record.id
	state.player.standing = mini(100, state.player.standing + int(cfg["client_standing_bonus"]))
	hud.toast("You are now a client of %s. Your standing rises." % npc.record.name, 4.0)
	_talk(npc, String(Content.dialogue["patronage"]["accept"]).replace("{patron}", npc.record.name))


## The morning greeting at the patron's door. Sometimes he gives a small gift.
func _salutatio(npc: Person) -> void:
	var cfg: Dictionary = Content.society["patronage"]
	var lines: Dictionary = Content.dialogue["patronage"]
	state.player.last_salutatio_day = state.clock.day_index()
	var text: String = lines["greet_no_gift"]
	if randf() < float(cfg["gift_chance"]):
		var range_: Array = cfg["gift"]
		var gift := randi_range(int(range_[0]), int(range_[1]))
		state.player.money += gift
		text = String(lines["greet_gift"]).replace("{gift}", Money.text(gift))
	_talk(npc, text.replace("{patron}", npc.record.name))


# ===========================================================================
# Actions
# ===========================================================================

## True if the player, not yet in it, stands by the bread line: next to anyone
## waiting, or at the empty spot at the back. E then joins the line.
func _near_bread_line() -> bool:
	if town == null or town.queue.is_empty() or town.place_in_queue(player) >= 0 or not town.bakery_open():
		return false
	var reach := 26.0
	if player.position.distance_to(town.queue_slot(town.queue.size())) <= reach:
		return true
	for p in town.queue:
		if player.position.distance_to(p.position) <= reach:
			return true
	return false


func _join_bread_line() -> void:
	dialogue.close()
	_turn_offered = false
	town.join_queue(player)
	hud.toast(Content.dialogue["bread_line"]["joined"], 3.0)


## While the player is in the bread line, they shuffle forward with it.
## Pressing a movement key steps out of the line.
func _walk_in_line(delta: float) -> void:
	var place := town.place_in_queue(player)
	if place < 0:
		return
	for k: Key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		if Input.is_key_pressed(k):
			town.leave_queue(player)
			hud.toast(Content.dialogue["bread_line"]["left"], 2.5)
			return
	var to_slot := town.queue_slot(place) - player.position
	var step := float(Content.settings["player_walk_speed"]) * delta
	player.position += to_slot.normalized() * minf(step, to_slot.length())
	# Reaching the counter opens the conversation with the seller, once per
	# turn (time stands still while it is open, so nobody takes the place).
	if place != 0:
		_turn_offered = false
	elif not _turn_offered and player.position.distance_to(town.queue_slot(0)) < 3.0 and town.server() != null:
		_turn_offered = true
		_talk(town.server())


func _buy_bread(npc: Person) -> void:
	town.leave_queue(player)
	var p := state.player
	if state.bread_stock <= 0:
		_talk(npc, "\"Sold out, I said.\"")
		return
	if not Economy.sell_loaf(state, p):
		_talk(npc, "\"No coin, no bread,\" comes the answer, with a shrug.")
		return
	Economy.eat_loaf(p)
	_talk(npc, "You buy a warm loaf and eat it on the spot.")


## True if the player stands at the bakery counter while it is open and
## there is bread on it.
func _can_steal() -> bool:
	if town == null or player == null or state.bread_stock <= 0 or not town.bakery_open():
		return false
	var reach := float(Content.society["witness"]["steal_distance"])
	return player.position.distance_to(town.queue_slot(0)) <= reach


## Grabs a loaf. Whoever sees it remembers; if the seller or the baker sees,
## they confront the player on the spot.
func _steal_bread() -> void:
	var result := town.steal_bread(player.position)
	var seen: Array = result["witnesses"]
	if seen.is_empty():
		hud.toast("You slip a loaf under your tunic and eat it in an alley. Nobody saw.", 4.0)
		return
	if result["confronter"] != null:
		_confront(result["confronter"], result["incident"])
		return
	var names: Array = []
	for p: Person in seen:
		names.append(p.record.name)
	hud.toast("\"Thief!\" %s saw you. People turn to look." % ", ".join(names), 5.0)


## The victim demands payment for what was taken.
func _confront(victim: Person, incident: String) -> void:
	var lines: Dictionary = Content.dialogue["theft"]
	var price := Money.text(state.bread_price)
	var options: Array = []
	if state.player.money >= state.bread_price:
		options.append({"label": String(lines["confront_pay"]).replace("{price}", price), "call": func() -> void:
			Economy.pay_for_loaf(state, state.player)
			town.pay_for_theft(incident)
			dialogue.open(victim.record.name, lines["paid"], [])})
	dialogue.open(victim.record.name, String(lines["confront"]).replace("{price}", price), options,
		String(lines["confront_refuse"]) + "   [E]",
		func() -> void: hud.toast("%s shouts after you: %s" % [victim.record.name, lines["refused"]], 4.0))


func _work(npc: Person) -> void:
	var work: Dictionary = Content.economy["work"]
	var pay_range: Array = work["pay"]
	var pay := randi_range(int(pay_range[0]), int(pay_range[1]))
	state.player.money += pay
	state.player.hunger = minf(100.0, state.player.hunger + float(work["hunger_cost"]))
	skip_time(float(work["hours"]) * 60.0, "Hauling crates", func() -> void:
		_talk(npc, "You haul crates for a few hours. %s pays you %s." % [npc.record.name, Money.text(pay)]))


## The rest menu (R key or Esc menu). The player has no home yet, so they
## rest wherever they are (SIMPLIFIED placeholder until housing exists).
func _open_rest_menu() -> void:
	dialogue.open("Rest", "Time passes quickly while you rest. People go about their day, and you still get hungry.", [
		{"label": "Wait one hour", "call": func() -> void: skip_time(60.0, "Waiting")},
		{"label": "Wait until midday (hour 12)", "call": func() -> void: skip_to_hour(12, "Waiting")},
		{"label": "Sleep until dawn (hour 6)", "call": func() -> void:
			skip_to_hour(6, "Sleeping", func() -> void: hud.toast("You wake at dawn, %s." % state.clock.date_text(), 4.0))},
	], "Back   [Esc]")


func _give_coin(npc: Person) -> void:
	var charity: Dictionary = Content.economy["charity"]
	var coin := int(charity["coin"])
	if state.player.money < coin:
		_talk(npc, "You have nothing to give.")
		return
	state.player.money -= coin
	state.player.popularity = mini(100, state.player.popularity + int(charity["popularity_gain"]))
	_talk(npc, "The beggar blesses you. Word of small kindnesses travels fast.")


func _ask_rumor(npc: Person) -> void:
	var rumors: Dictionary = Content.dialogue["rumors"]
	var line: String = rumors["quiet"]
	if state.unrest > 20:
		line = rumors["unrest"]
	elif Economy.is_bread_expensive(state):
		line = rumors["expensive_bread"]
	elif state.player.popularity < 30:
		line = rumors["unpopular"]
	_talk(npc, line.replace("{name}", state.player.name))


# ===========================================================================
# Politics (prototype)
# ===========================================================================

func _propose_law_menu() -> void:
	var why_not := Laws.why_cannot_propose(state)
	if why_not != "":
		hud.toast(why_not, 4.5)
		return
	var options: Array = []
	for law: Dictionary in Content.laws["laws"]:
		options.append({"label": "Urge the %s: %s%s" % [law["name"], law["summary"], _law_money_note(law)], "call": _enact_law.bind(law)})
	dialogue.open("The Senate", "You rise to address the Senate. Which measure will you speak for?", options)


## " (costs you 3,200 asses)" or " (you gain 4,800 asses)", from the law's data.
func _law_money_note(law: Dictionary) -> String:
	var cost := int(law["cost"])
	var gain := int(law["effects"].get("money", 0))
	if cost > 0:
		return " (costs you %s)" % Money.text(cost)
	if gain > 0:
		return " (you gain %s)" % Money.text(gain)
	return ""


func _enact_law(law: Dictionary) -> void:
	var money_before := state.player.money
	var message := Laws.enact(state, law)
	if state.player.money != money_before or int(law["cost"]) == 0:
		town.announce_law(law["id"])
	_refresh_crowds()
	dialogue.close()
	hud.toast(message, 6.0)
