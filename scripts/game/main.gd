class_name Main
extends Node2D
## ROMA - the game scene.
##
## This script connects everything. It starts a new life or loads a saved one,
## puts the people of the district on the map, and runs the main loop. What the
## rest of it does is in its parts, in this folder:
##   conversations.gd   talking to people (and talk/: what each area of life offers)
##   time_flow.gd       the clock, running the town, skipping time, a new day
##   world_spawner.gd   people and crowds on the map
##   input_router.gd    key presses, the mouse wheel, moving the player
##   main_menus.gd      the Esc menu, the rest menu, starting a new life
##   status_text.gd     the status block on screen
##   nearby_prompt.gd   who the player can talk to, and the hint line
##   camera_rig.gd      zoom
##   bakery_actions.gd  the player in the bread line, stealing, being confronted
##   followers.gd       angry protesters following the player
##   senate_menu.gd     speaking in the Senate for a law
##   dev_tools.gd       the playtesting panel (` key)
##   dev_screen.gd      the ledger screen: stocks, money and a log (F1)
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
## Runs the daily life of the district's people.
var town: TownLife = null

var conversations := Conversations.new(self)
var bakery := BakeryActions.new(self)
var followers := Followers.new(self)
var senate := SenateMenu.new(self)
var time_flow := TimeFlow.new(self)
var spawner := WorldSpawner.new(self)
var input_router := InputRouter.new(self)
var menus := MainMenus.new(self)
var status := StatusText.new(self)
var prompt := NearbyPrompt.new(self)
var camera_rig := CameraRig.new(self)
## The bag (Tab).
var bag := InventoryScreen.new()
## Fishing in the river.
var fishing := FishingView.new()

## How many times faster than normal the world runs (dev tool; 1 = normal).
var time_speed: float:
	get:
		return time_flow.speed
	set(value):
		time_flow.speed = value

## How often the status block is rebuilt (real seconds), and how long ago it was.
const STATUS_REFRESH_SECONDS := 0.15
var _status_age := 1.0
## The dev tools panel (` key), if dev_tools is on in settings.json.
var dev_tools: DevTools = null
var dev_screen: DevScreen
## The arrow over where to go during a shift worked by hand.
var work_marker: WorkMarker = null


# ===========================================================================
# Starting, saving and loading
# ===========================================================================

func _ready() -> void:
	randomize()
	creator.start_requested.connect(_on_start_requested)
	creator.continue_requested.connect(load_game)
	creator.setup(Content.stations, Content.errors, SaveSystem.has_save())
	if not Content.errors.is_empty():
		return  # The creator screen lists the problems; nothing else can run.
	camera_rig.set_zoom(float(Content.settings["zoom"]["default"]))
	get_viewport().size_changed.connect(func() -> void: camera_rig.set_zoom(camera.zoom.x))

	dialogue.closed.connect(conversations.bread.finish_purchase)
	dialogue.find_speaker = _speaker
	bag.who = func() -> Character: return null if state == null else state.player
	$UI.add_child(bag)
	$UI.move_child(bag, creator.get_index())
	fishing.main = self
	$UI.add_child(fishing)
	$UI.move_child(fishing, creator.get_index())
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
		# Lets the ledger be a real window of its own, not a box inside the game's.
		get_tree().root.gui_embed_subwindows = false
		dev_screen = DevScreen.new(self)
		$UI.add_child(dev_screen)


## When the game closes, let go of the town (see TownLife.close).
func _exit_tree() -> void:
	if town != null:
		town.close()


func _on_start_requested(player_name: String, station_id: String) -> void:
	_enter_world(GameState.new_game(player_name, station_id), {})
	hud.toast(Content.say("game.welcome", {"name": state.player.name}), 5.0)


## Puts a game (new or loaded) on the map. positions: id -> [x, y] from a save.
func _enter_world(new_state: GameState, positions: Dictionary) -> void:
	clear_world()
	state = new_state

	var start := city_map.world_size / 2.0
	var station := Content.find_station(state.player.station)
	if not station.is_empty():
		start = Content.to_vec2(station["spawn"])
	if positions.has("player"):
		start = Content.to_vec2(positions["player"])
	player = spawner.spawn(state.player, start)
	player.is_player = true
	player.queue_redraw()

	spawner.spawn_npcs(positions)
	refresh_crowds()
	town = TownLife.new(state, city_map, npc_nodes, people_layer)
	town.message.connect(func(text: String) -> void:
		hud.toast(text, 5.0)
		Journal.event(state, text))
	town.work_event.connect(func(title: String, text: String, options: Array, leave_label: String, on_leave: Callable) -> void:
		dialogue.open(title if title != "" else Content.say("game.road_title"), text, options, leave_label, on_leave))

	_set_dialogue_names()
	creator.visible = false
	get_viewport().gui_release_focus()
	camera.position = player.position
	camera.position_smoothing_enabled = true
	camera.reset_smoothing()


## Tells the dialogue box who and where can be named, so it can colour them.
## "Titus the Baker" is also "Titus"; "Domus of the Fabii" is as on the map.
func _set_dialogue_names() -> void:
	var people: Array = [state.player.name]
	for c: Character in state.npcs.values():
		var full := c.name.get_slice(" (", 0).trim_prefix("Senator ")
		people.append(full)
		if full.contains(" the "):
			people.append(full.get_slice(" the ", 0))
	var places: Array = Content.map.get("place_names", []).duplicate()
	for b: Dictionary in Content.map["buildings"]:
		places.append(b["label"])
		places.append(String(b["label"]).get_slice(" (", 0))
	dialogue.set_names(people, places)


## Who the dialogue box's title names, for their portrait, or {}.
func _speaker(title: String) -> Dictionary:
	if state == null:
		return {}
	for c: Character in state.npcs.values():
		if c.name == title:
			var opinion := Memory.opinion_of_player(state, c)
			var r: Dictionary = Content.society["reactions"]
			var mood := 1 if opinion >= int(r["tier_up_one_at"]) else (-1 if opinion <= int(r["tier_down_one_at"]) else 0)
			return {"person": c, "mood": mood, "role": String(Content.jobs.get(c.job, {}).get("name", ""))}
	return {}


## Removes everyone from the map and forgets the town (a new life, or a loaded game).
func clear_world() -> void:
	bag.close()
	fishing.close()
	dialogue.close()
	for c in people_layer.get_children():
		people_layer.remove_child(c)
		c.queue_free()
	npc_nodes.clear()
	spawner.beggars.clear()
	followers.clear()
	player = null
	nearby = null
	time_flow.reset()
	if town != null:
		town.close()
	town = null


## Shows the arrow over where the player is meant to go on a shift by hand.
func _update_work_marker() -> void:
	var spot: Variant = town.player_work.objective_spot() if town != null else null
	work_marker.visible = spot != null
	if spot != null:
		work_marker.position = spot


func save_game() -> void:
	if town.player_work.by_hand:
		hud.toast(Content.say("game.save_blocked"), 4.0)
		return
	var positions := {"player": [player.position.x, player.position.y]}
	for id: String in npc_nodes:
		var p: Person = npc_nodes[id]
		positions[id] = [p.position.x, p.position.y]
	var error := SaveSystem.save_game(state, positions)
	if error == "":
		hud.toast(Content.say("game.saved"), 2.5)
	else:
		hud.toast(Content.say("game.save_failed", {"error": error}), 4.0)


func load_game() -> void:
	var result := SaveSystem.load_game()
	if result.has("error"):
		var msg := Content.say("game.load_failed", {"error": result["error"]})
		if state == null:
			creator.show_message(msg)
		else:
			hud.toast(msg, 4.0)
		return
	_enter_world(result["state"], result["positions"])
	hud.toast(Content.say("game.loaded", {"date": state.clock.date_text(), "part": state.clock.part_of_day()}), 3.0)


# ===========================================================================
# Main loop
# ===========================================================================

func _process(delta: float) -> void:
	if state == null:
		return
	if time_flow.is_skipping():
		time_flow.continue_skip(delta)
	elif not dialogue.is_open and not bag.visible and not fishing.visible:
		bakery.walk_in_line(delta)
		input_router.move_player(delta)
		time_flow.simulate(delta * time_flow.speed)
		time_flow.check_collapse()
		prompt.update()
	camera.position = player.position
	hud.show_prompt(not dialogue.is_open and not bag.visible and not fishing.visible)
	_update_work_marker()
	city_map.show_time(state.clock.minute_of_day())
	# The status block is long to build and changes slowly: refresh it a few times a second.
	_status_age += delta
	# Not while the bones are still falling: the purse would give the result away.
	if _status_age >= STATUS_REFRESH_SECONDS and not conversations.gambling.revealing():
		_status_age = 0.0
		hud.set_status(status.data())


func _unhandled_input(event: InputEvent) -> void:
	input_router.handle(event)


# The parts of the game that other parts call into.

func is_skipping() -> bool:
	return time_flow.is_skipping()


## Fast-forwards the world (see TimeFlow.skip_time).
func skip_time(minutes: float, doing: String, done: Callable = Callable(), speed: float = 0.0) -> void:
	time_flow.skip_time(minutes, doing, done, speed)


## Fast-forwards to the next time the clock shows `hour` (0-23).
func skip_to_hour(hour: int, doing: String, done: Callable = Callable()) -> void:
	time_flow.skip_to_hour(hour, doing, done)


## Beggars grow in number as bread gets expensive (data/crowds.json).
func refresh_crowds() -> void:
	spawner.refresh_crowds()


## Eats a loaf the player carries (F key).
func eat_carried_loaf() -> void:
	var lines: Dictionary = Content.dialogue["asks"]["carry"]
	if state.player.loaves < 1:
		hud.toast(lines["none"], 2.5)
		return
	state.player.loaves -= 1
	Economy.eat_loaf(state.player)
	hud.toast(lines["eat"], 2.5)
