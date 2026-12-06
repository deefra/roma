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
##   routines.gd       daily schedules, work, and the dev tools' "everyone does X"
##   bread_counter.gd  households' bread, errands, the counter, the line, deliveries
##   protests.gd       hungry people going to the Forum angry
##   witnesses.gd      who sees or hears a theft, and who hears of a law
##   gossip.gd         news passing at home, at the counter and in the street
##
## All named people are simulated in full. (A bigger city will need the
## rough "level of detail" simulation for people far from the player, 4.2.)

## Sends a short message for the player to see.
signal message(text: String)

var state: GameState
var map: CityMap
## Named NPCs on the map, by id.
var npcs: Dictionary
## The node holding every person on the map (named people and extras).
var layer: Node2D

## What each named person is doing now, by id:
## {"key": unique per schedule step and day, "do": activity, "place": ..., "hired": bool, "toggle_at": game minute}
## Shared by all the parts below.
var doing: Dictionary = {}

var routines: Routines
var bread: BreadCounter
var protests: Protests
var witnesses: Witnesses
var gossip: Gossip


func _init(game_state: GameState, city: CityMap, npc_nodes: Dictionary, people_layer: Node2D) -> void:
	state = game_state
	map = city
	npcs = npc_nodes
	layer = people_layer
	routines = Routines.new(self)
	bread = BreadCounter.new(self)
	protests = Protests.new(self)
	witnesses = Witnesses.new(self)
	gossip = Gossip.new(self)


## Lets go of the parts when this town is thrown away (a new life or a loaded
## game). The parts point back at the town, so without this none of it would
## ever be freed from memory.
func close() -> void:
	routines = null
	bread = null
	protests = null
	witnesses = null
	gossip = null


## Runs every frame while the game is not paused.
func update(delta: float, game_minutes: float) -> void:
	for id: String in npcs:
		var p: Person = npcs[id]
		Survival.add_hunger(p.record, game_minutes)
		bread.eat_if_hungry(p.record)
		routines.follow(p)
	for child in layer.get_children():
		var p := child as Person
		if p != null and not p.is_player and not p.is_queued_for_deletion():
			p.step(delta)
	bread.check_deliveries()
	bread.serve()
	gossip.in_street()
	_check_patron()
	if Person.show_info:
		_update_info()


## Runs at midnight, after the economy's new day: old memories fade, and
## people who live together talk over the day.
func on_new_day() -> void:
	var today := state.clock.day_index()
	var keep_days := int(Content.society["memory_days"])
	for c: Character in state.npcs.values():
		Memory.forget_old(c, today, keep_days)
	gossip.at_home()


## What a named person is doing now ("work", "home"...), or "".
func activity_of(id: String) -> String:
	return doing.get(id, {}).get("do", "")


## True if this person holds a morning reception (their routine includes "receive"),
## and so can take clients.
func takes_clients(id: String) -> bool:
	if not npcs.has(id):
		return false
	for s: Dictionary in Content.schedules[npcs[id].record.schedule]:
		if s["do"] == "receive":
			return true
	return false


## True if this person is receiving callers right now: his doors are open
## (systems/patronage.gd, reception_times).
func is_receiving(id: String) -> bool:
	return activity_of(id) == "receive" and Patronage.reception_phase(state, id) == "open"


## The player's patron, if he has learned of a theft by the player, ends the
## link. Called every update; cheap because it only looks at one person.
func _check_patron() -> void:
	var p := state.player
	if p.patron == "" or not state.npcs.has(p.patron):
		return
	var patron: Character = state.npcs[p.patron]
	if not Memory.knows_theft_by(patron, "player"):
		return
	var cfg: Dictionary = Content.society["patronage"]
	p.patron = ""
	p.standing = maxi(0, p.standing - int(cfg["client_standing_bonus"]) - int(cfg["break_standing_loss"]))
	message.emit(String(Content.dialogue["patronage"]["broken"]).replace("{patron}", patron.name))


# ---------------------------------------------------------------------------
# Info overlay (I key)
# ---------------------------------------------------------------------------

func _update_info() -> void:
	for id: String in npcs:
		var p: Person = npcs[id]
		var c := p.record
		var what: String = activity_of(id)
		if what == "work" and not doing[id]["hired"]:
			what = "no work today"
		if what == "call":
			var host: Character = state.npcs.get(doing[id]["place"])
			what = "calling on %s" % (host.name if host != null else "?")
		elif what == "receive":
			match Patronage.reception_phase(state, id):
				"before":
					what = "indoors; %d waiting at his door" % routines.waiting_at(id).size()
				"open":
					what = "receiving callers (%d)" % routines.waiting_at(id).size()
				_:
					what = "reception over"
		if c.patron != "" and state.npcs.has(c.patron):
			what += ", client of %s" % state.npcs[c.patron].name
		if p.chatting_with != null:
			what = "talking with %s" % p.chatting_with.record.name
		if bread.queue.has(p):
			what = "in the bread line (%d)" % (bread.queue.find(p) + 1)
		elif doing.get(id, {}).get("errand", false):
			what = "fetching bread"
		elif protests.is_protesting(id):
			what = "following you" if p.follow != null else "protesting at the Forum"
		elif p == bread.server():
			what = "selling bread (%d on the counter)" % state.bread_stock
		elif p.carrying:
			what = "delivering bread" if p.record.job == "baker" else "carrying a load"
		what += " (%s)" % c.habit
		var opinion := Memory.opinion_of_player(state, c)
		var knows := " | knows of %d theft(s), opinion %d" % [c.memories.size(), opinion] if not c.memories.is_empty() else ""
		p.info_text = "%s | hunger %d | bread %d | %s%s" % [what, int(c.hunger), c.loaves, Money.text(c.money), knows]
