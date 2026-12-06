class_name Receptions
extends ActivityHandler
## A great man's morning reception (GAME_DESIGN.md 8.2, society.json,
## morning_calls): the great man indoors until his doors open, then in his
## doorway receiving, then back inside; and the callers who set out to wait at
## his door ("call"). Handles the activities "receive" and "call".

## The callers standing in front of each great man's door, and where:
## host id -> {Person: place number}. A newcomer takes the first free place.
var door_crowds: Dictionary = {}


func start(p: Person, act: Activity) -> void:
	var c := p.record
	match act.do:
		"receive":
			# A great man waits indoors until his doors open (_while_receiving).
			if p.inside == c.home:
				return
			p.travel_to(town.map.door_of(c.home), func() -> void: p.go_inside(c.home))
		"call":
			# Wait with the other callers in front of the great man's door.
			var host: Character = town.state.npcs.get(act.place)
			if host == null:
				return
			p.travel_to(town.map.door_of(host.home) + Vector2(0, 40), func() -> void: _join_door_crowd(p, host.id))


func update(p: Person, act: Activity) -> void:
	if act.do == "receive":
		_while_receiving(p, act)


func finish(p: Person, act: Activity) -> void:
	if act.do == "call":
		_leave_door_crowd(p, act.place)


## Callers talk at the door instead of in the street (Gossip.at_door).
func allows_chat(_act: Activity) -> bool:
	return false


# ---------------------------------------------------------------------------
# Questions about receptions
# ---------------------------------------------------------------------------

## True if this person holds a morning reception (their routine includes "receive"),
## and so can take clients.
func takes_clients(id: String) -> bool:
	return town.npcs.has(id) and Content.schedule_receives(town.npcs[id].record.schedule)


## True if this person is receiving callers right now: his doors are open
## (systems/patronage.gd, reception_times).
func is_receiving(id: String) -> bool:
	return town.activity_of(id) == "receive" and Patronage.reception_phase(town.state, id) == "open"


## A client of this great man is at his reception: what he says of the player,
## if the player is there to hear it (dialogue.json, asks, call_in).
func client_at_reception(client: Person, host_id: String) -> void:
	var said := Patronage.client_speaks(town.state, client.record, host_id)
	if said == "" or town.player_node == null or not town.npcs.has(host_id):
		return
	if town.player_node.position.distance_to(town.npcs[host_id].position) > float(Content.society["acquaintance"]["attend_range"]) * 1.5:
		return
	var lines: Dictionary = Content.dialogue["asks"]["call_in"]
	var patron: Character = town.state.npcs[host_id]
	for kind: String in ["good", "bad"]:
		if said == kind or said == "both":
			town.message.emit(String(lines["word_" + kind]).replace("{client}", client.record.name).replace("{patron}", patron.name))


## The player standing at a great man's door while he receives callers
## counts as attending his reception (society.json, acquaintance).
func check_attendance(player: Person) -> void:
	var reach := float(Content.society["acquaintance"]["attend_range"])
	for host_id: String in town.npcs:
		if not is_receiving(host_id) or town.npcs[host_id].inside != "":
			continue
		if player.position.distance_to(town.npcs[host_id].position) <= reach:
			Patronage.attend(town.state, host_id)


# ---------------------------------------------------------------------------
# The morning reception
# ---------------------------------------------------------------------------

## A great man's morning: indoors until his doors open, then in his doorway
## receiving the crowd, then back inside when the reception is over
## (society.json, morning_calls). SIMPLIFIED: callers were really let into
## the atrium; without interiors he steps into his doorway instead.
func _while_receiving(p: Person, act: Activity) -> void:
	if p.is_travelling():
		return
	var home := p.record.home
	match Patronage.reception_phase(town.state, p.record.id):
		"open":
			if act.doors != "open":
				act.doors = "open"
				if p.inside != "":
					p.come_out()
				p.position = town.map.door_of(home)
				p.anchor_here(3.0)
				town.gossip.at_opening(p.record.id)
				Patronage.hear_bad_news(town.state)
				for caller in waiting_at(p.record.id):
					if not caller.is_travelling():
						client_at_reception(caller, p.record.id)
		"over":
			if act.doors != "closed":
				act.doors = "closed"
				if town.escorts.take_leaving(p.record.id):
					# The player has promised to walk him down to the Forum.
					var id := p.record.id
					p.travel_to(town.map.spot_at(Content.place_for("public_square")), func() -> void:
						p.anchor_here(50.0)
						town.escorts.arrived(id))
				elif p.inside != home:
					p.travel_to(town.map.door_of(home), func() -> void: p.go_inside(home))


## Where the n-th caller stands in the crowd in front of a door: rows of
## four, the first row a few steps from the door, every other row shifted a
## little so it looks like a crowd and not a parade.
func door_crowd_spot(host_id: String, n: int) -> Vector2:
	var host: Character = town.state.npcs.get(host_id)
	var door := town.map.door_of(host.home if host != null else "")
	var row := n / 4
	var col := n % 4
	var x := (col - 1.5) * 16.0 + (7.0 if row % 2 == 1 else 0.0)
	return door + Vector2(x, 26.0 + row * 15.0)


func _join_door_crowd(p: Person, host_id: String) -> void:
	var crowd: Dictionary = door_crowds.get(host_id, {})
	for o: Variant in crowd.keys():
		if not is_instance_valid(o):
			crowd.erase(o)
	if not crowd.has(p):
		var n := 0
		while crowd.values().has(n):
			n += 1
		crowd[p] = n
	door_crowds[host_id] = crowd
	p.travel_to(door_crowd_spot(host_id, crowd[p]), func() -> void: p.anchor_here(2.0))
	town.gossip.at_door(p, host_id)
	if Patronage.reception_phase(town.state, host_id) == "open":
		client_at_reception(p, host_id)


func _leave_door_crowd(p: Person, host_id: String) -> void:
	door_crowds.get(host_id, {}).erase(p)


## The callers waiting in front of this great man's door now.
func waiting_at(host_id: String) -> Array[Person]:
	var list: Array[Person] = []
	for o: Variant in door_crowds.get(host_id, {}).keys():
		if is_instance_valid(o):
			list.append(o)
	return list
