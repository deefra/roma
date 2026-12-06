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
##   asks.gd           people calling out to the player for a favour
##   escorts.gd        what a great man asks at his reception: the escort, "come tomorrow"
##   player_work.gd    the player's work shift, by hand or by itself
##   work_events.gd    what happens to the player on the road while carrying crates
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

## What each named person is doing now, by id:
## {"key": unique per schedule step and day, "do": activity, "place": ..., "hired": bool, "toggle_at": game minute}
## Shared by all the parts below.
var doing: Dictionary = {}

var routines: Routines
var bread: BreadCounter
var protests: Protests
var witnesses: Witnesses
var gossip: Gossip
var asks: Asks
var escorts: Escorts
var player_work: PlayerWork
var work_events: WorkEvents
## The player's figure on the map, as last seen in update().
var player_node: Person = null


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
	asks = Asks.new(self)
	escorts = Escorts.new(self)
	player_work = PlayerWork.new(self)
	work_events = WorkEvents.new(self)


## Lets go of the parts when this town is thrown away (a new life or a loaded
## game). The parts point back at the town, so without this none of it would
## ever be freed from memory.
func close() -> void:
	routines = null
	bread = null
	protests = null
	witnesses = null
	gossip = null
	asks = null
	escorts = null
	player_work = null
	work_events = null


## Runs every frame while the game is not paused.
func update(delta: float, game_minutes: float) -> void:
	for id: String in npcs:
		var p: Person = npcs[id]
		var hiring := hires_for(p.record)
		var offering := state.player.standing < int(Content.economy["work"]["max_standing"]) and hiring != null and Employment.willing(state, hiring.id)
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
			_check_attendance(p)
			asks.check(p)
			escorts.check(p)
		else:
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
	Patronage.fade_acquaintances(state)
	Employment.hear_of_fraud(state)
	Employment.new_day(state)
	Patronage.hear_bad_news(state)
	gossip.at_home()


## What a named person is doing now ("work", "home"...), or "".
func activity_of(id: String) -> String:
	return doing.get(id, {}).get("do", "")


## True if this person is at their post: on shift (and taken on today), not
## on a bread errand or in the bread line, and not still walking there.
func at_post(id: String) -> bool:
	var node: Person = npcs.get(id)
	if node == null or activity_of(id) != "work" or not doing[id].get("hired", false):
		return false
	return node.inside == "" and not node.is_travelling() and not doing[id].get("errand", false) and not bread.queue.has(node)


## True if the owner of a business is away from it during his working hours:
## not on shift, not taken on, on a bread errand, in the bread line or indoors.
## (Walking to his post counts as being there, so the man minding it is not
## sent back and forth.) His stand-in covers the post meanwhile.
func owner_away(id: String) -> bool:
	var node: Person = npcs.get(id)
	if node == null or activity_of(id) != "work" or not doing[id].get("hired", false):
		return true
	return node.inside != "" or doing[id].get("errand", false) or bread.queue.has(node)


## Who this person can hire the player for: themselves if they are a
## merchant at their post, or the merchant whose business they mind while he
## is away from it and they are at theirs (people.json, stand_in). Null if nobody.
func hires_for(who: Character) -> Character:
	if who.role == "merchant":
		return who if at_post(who.id) else null
	var master: Character = state.npcs.get(Content.stands_in_for(who.id))
	if master == null or master.role != "merchant":
		return null
	return master if at_post(who.id) and not at_post(master.id) else null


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


## A client of this great man is at his reception: what he says of the player,
## if the player is there to hear it (dialogue.json, asks, call_in).
func client_at_reception(client: Person, host_id: String) -> void:
	var said := Patronage.client_speaks(state, client.record, host_id)
	if said == "" or player_node == null or not npcs.has(host_id):
		return
	if player_node.position.distance_to(npcs[host_id].position) > float(Content.society["acquaintance"]["attend_range"]) * 1.5:
		return
	var lines: Dictionary = Content.dialogue["asks"]["call_in"]
	var patron: Character = state.npcs[host_id]
	for kind: String in ["good", "bad"]:
		if said == kind or said == "both":
			message.emit(String(lines["word_" + kind]).replace("{client}", client.record.name).replace("{patron}", patron.name))


## The player standing at a great man's door while he receives callers
## counts as attending his reception (society.json, acquaintance).
func _check_attendance(player_node: Person) -> void:
	var reach := float(Content.society["acquaintance"]["attend_range"])
	for host_id: String in npcs:
		if not is_receiving(host_id) or npcs[host_id].inside != "":
			continue
		if player_node.position.distance_to(npcs[host_id].position) <= reach:
			Patronage.attend(state, host_id)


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
		if takes_clients(id):
			what += ", knows you: %d (%s)" % [roundi(Patronage.knowing(state, id)), String(Patronage.Stage.keys()[Patronage.stage_of(state, id)]).to_lower()]
		if c.role == "merchant":
			what += ", trust in you: %d (%s%s)" % [roundi(Employment.trust(state, id)), Employment.mood(state, id), "" if Employment.willing(state, id) else ", won't hire today"]
			var staged := int(state.player.work_record.get(id, {}).get("staged", 0))
			if staged > 0:
				what += ", cheated %d time(s)" % staged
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
		if asks.repaying.has(id):
			what = "coming to pay you back"
		if asks.ask_of(id) != {}:
			what = "calling out to you for a favour (%s)" % asks.ask_of(id)["kind"]
		if state.flags.has("sponsor:" + id):
			what += ", will speak for you"
		var owed := Favours.owed_count(c)
		if owed > 0:
			what += ", owes you %d" % owed
		if not Favours.open_promise(c).is_empty():
			what += ", you promised them"
		what += " (%s)" % c.habit
		var opinion := Memory.opinion_of_player(state, c)
		var knows := " | knows of %d theft(s), opinion %d" % [c.memories.size(), opinion] if not c.memories.is_empty() else ""
		p.info_text = "%s | hunger %d | bread %d | %s%s" % [what, int(c.hunger), c.loaves, Money.text(c.money), knows]
