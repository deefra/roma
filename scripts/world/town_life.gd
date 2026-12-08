class_name TownLife
extends RefCounted
## The daily life of the district's named people (GAME_DESIGN.md 4.2, 8.1).
##
## Every frame it:
## - makes hunger grow, and lets people eat bread they have;
## - keeps everyone on their daily routine (routines.gd);
## - moves everyone on the map;
## - runs the bread counter (bread_counter.gd) and street talk (gossip.gd);
## - checks whether the player's patron has heard something bad.
##
## The work is shared out between its parts:
##   routines.gd       daily schedules, and the dev tools' "everyone does X". What each
##                     kind of step means is done by its handler: basic_activities.gd
##                     (home, wander, buy bread), work_activity.gd, receptions.gd
##   info_overlay.gd   the I key: what everyone is doing and knows
##   bread_counter.gd  households' bread, errands, the counter, the line, deliveries
##   protests.gd       hungry people going to the Forum angry
##   witnesses.gd      who sees or hears a theft, and who hears of a law
##   gossip.gd         news passing at home, at the counter and in the street
##   stall_trade.gd    the townspeople buying at the stalls
##   porters.gd        grain boats, and porters carrying goods across the map
##   asks.gd           people calling out to the player for a favour
##   escorts.gd        what a great man asks at his reception: the escort, "come tomorrow"
##   player_work.gd    the player's work shift, by hand or by itself
##   work_events.gd    what happens to the player on the road while carrying crates
##   dinner_life.gd    the shopping for a great house's dinner, and the guests
##   gaming_corner.gd  knucklebones behind the tenements in the afternoon
##
## All named people are simulated in full. (A bigger city will need the
## rough "level of detail" simulation for people far from the player, 4.2.)

## Sends a short message for the player to see.
signal message(text: String)
## Something happens to the player that needs a choice (world/work_events.gd): the
## game shows a box with these options. on_leave runs if he just closes it.
signal work_event(title: String, text: String, options: Array, leave_label: String, on_leave: Callable)

var state: GameState
var map: CityMap
## Named NPCs on the map, by id.
var npcs: Dictionary
## The node holding every person on the map (named people and extras).
var layer: Node2D

## What each named person is doing now, by id (see world/activity.gd).
## Shared by all the parts below. Read it through activity().
var doing: Dictionary[String, Activity] = {}

var routines: Routines
## The handlers for work and for receptions are kept by routines; these are shortcuts.
var work: WorkActivity
var receptions: Receptions
var info: InfoOverlay
var bread: BreadCounter
var stalls: StallTrade
var porters: Porters
var protests: Protests
var witnesses: Witnesses
var gossip: Gossip
var asks: Asks
var escorts: Escorts
var player_work: PlayerWork
var work_events: WorkEvents
var dinners: DinnerLife
var corner: GamingCorner
## The player's figure on the map, as last seen in update().
var player_node: Person = null


func _init(game_state: GameState, city: CityMap, npc_nodes: Dictionary, people_layer: Node2D) -> void:
	state = game_state
	map = city
	npcs = npc_nodes
	layer = people_layer
	routines = Routines.new(self)
	work = routines.handler_for("work")
	receptions = routines.handler_for("receive")
	info = InfoOverlay.new(self)
	bread = BreadCounter.new(self)
	stalls = StallTrade.new(self)
	porters = Porters.new(self)
	protests = Protests.new(self)
	witnesses = Witnesses.new(self)
	gossip = Gossip.new(self)
	asks = Asks.new(self)
	escorts = Escorts.new(self)
	player_work = PlayerWork.new(self)
	work_events = WorkEvents.new(self)
	dinners = DinnerLife.new(self)
	corner = GamingCorner.new(self)


## Lets go of the parts when this town is thrown away (a new life or a loaded
## game). The parts point back at the town, so without this none of it would
## ever be freed from memory.
func close() -> void:
	routines = null
	work = null
	receptions = null
	info = null
	bread = null
	stalls = null
	if porters != null:
		porters.close()
	porters = null
	protests = null
	witnesses = null
	gossip = null
	asks = null
	escorts = null
	player_work = null
	work_events = null
	dinners = null
	corner = null


## Runs every frame while the game is not paused.
func update(delta: float, game_minutes: float) -> void:
	for id: String in npcs:
		var p: Person = npcs[id]
		var hiring := work.hires_for(p.record)
		var offering := state.player.standing < int(Content.economy["work"]["max_standing"]) and hiring != null and Employment.can_take_on(state, hiring)
		if offering != p.offering_work:
			p.offering_work = offering
			p.queue_redraw()
		var owed_something := not Favours.open_promise(p.record).is_empty()
		if owed_something != p.promised:
			p.promised = owed_something
			p.queue_redraw()
		Survival.add_hunger(p.record, game_minutes)
		bread.eat_if_hungry(p.record)
		routines.follow(p)
	for child in layer.get_children():
		var p := child as Person
		if p == null or p.is_queued_for_deletion():
			continue
		if p.is_player:
			player_node = p
			player_work.follow(p, delta)
			work_events.check_message(p)
			p.step(delta)  # moves only while the work happens by itself
			receptions.check_attendance(p)
			asks.check(p)
			escorts.check(p)
		else:
			p.step(delta)
	bread.check_deliveries()
	stalls.check()
	porters.check()
	dinners.check()
	corner.check()
	bread.serve()
	gossip.in_street()
	_check_patron()
	if Person.show_info:
		info.update()


## Runs at midnight, after the economy's new day: old memories fade, and
## people who live together talk over the day.
func on_new_day() -> void:
	var today := state.clock.day_index()
	var keep_days := int(Content.society["memory_days"])
	for c: Character in state.npcs.values():
		Memory.forget_old(c, today, keep_days)
	Patronage.fade_acquaintances(state)
	state.prune_flags()
	Employment.hear_of_fraud(state)
	Employment.new_day(state)
	Patronage.hear_bad_news(state)
	gossip.at_home()


## What a named person is doing now. Someone with no step yet gets Activity.NONE
## (do = ""), which must not be changed.
func activity(id: String) -> Activity:
	return doing.get(id, Activity.NONE)


## What a named person is doing now ("work", "home"...), or "".
func activity_of(id: String) -> String:
	return activity(id).do


## The player's patron, if he has learned of a theft by the player, ends the
## link. Called every update; cheap because it only looks at one person.
func _check_patron() -> void:
	var broken := Patronage.end_link_if_thief(state)
	if broken != "":
		message.emit(String(Content.dialogue["patronage"]["broken"]).replace("{patron}", broken))
