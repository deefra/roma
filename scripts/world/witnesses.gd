class_name Witnesses
extends RefCounted
## Who sees and hears what the player does, and what they remember of it
## (GAME_DESIGN.md 4.6, 8.1): thefts at the bread counter, and laws the player
## pushed through. Part of TownLife. Memories are kept by systems/memory.gd.
##
## Every named person is checked each time. Fine for one district; a much
## bigger city will need a faster way to find who is nearby (see 4.2).

var town: TownLife


func _init(t: TownLife) -> void:
	town = t


## Named people outside, close enough and with a clear view of `pos`.
func witnesses_of(pos: Vector2) -> Array[Person]:
	var sight := float(Content.society["witness"]["sight_range"])
	var seen: Array[Person] = []
	for id: String in town.npcs:
		var p: Person = town.npcs[id]
		if p.inside == "" and p.position.distance_to(pos) <= sight and town.map.line_of_sight(p.position, pos):
			seen.append(p)
	return seen


## Named people close enough to hear shouting at `pos`, indoors or out.
func within_hearing(pos: Vector2) -> Array[Person]:
	var hearing := float(Content.society["witness"]["hearing_range"])
	var heard: Array[Person] = []
	for id: String in town.npcs:
		var p: Person = town.npcs[id]
		var where := town.map.door_of(p.inside) if p.inside != "" else p.position
		if where.distance_to(pos) <= hearing:
			heard.append(p)
	return heard


## A law the player pushed has passed. The nobles and everyone at the Forum
## (or in the Senate house) hear of it at once; gossip carries it further.
## Returns how many heard.
func announce_law(law_id: String) -> int:
	var state := town.state
	state.incident_counter += 1
	var memory := Memory.make("law_%d" % state.incident_counter, "law", "player", "", state.clock.day_index(), "saw", {"law": law_id})
	var forum := town.map.spot_at(Content.place_for("public_square"), 0.0)
	var radius := float(Content.society["witness"]["law_news_radius"])
	var heard := 0
	for id: String in town.npcs:
		var p: Person = town.npcs[id]
		var there := p.inside == Content.place_for("senate_house") or (p.inside == "" and p.position.distance_to(forum) <= radius)
		if p.record.role == "noble" or there:
			if Memory.add(p.record, memory):
				heard += 1
	return heard


## The player takes a loaf from the bakery counter. Everyone who sees it
## remembers; if anyone sees, their shouting is heard nearby.
## Returns {"incident": id, "witnesses": Array[Person], "confronter": the baker
## or the seller if either saw it (they demand payment), else null}.
func steal_bread(pos: Vector2) -> Dictionary:
	var state := town.state
	state.bread().stock -= 1
	Economy.eat_loaf(state.player)
	state.incident_counter += 1
	Journal.event(state, "You take a loaf from the counter without paying", state.player)
	var baker := Economy.baker_record(state)
	var memory := Memory.make("theft_%d" % state.incident_counter, "theft", "player", baker.id if baker != null else "", state.clock.day_index(), "saw")
	var seen := witnesses_of(pos)
	var confronter: Person = null
	var seller := town.bread.server()
	for p in seen:
		Memory.add(p.record, memory)
		if p.record == baker:
			confronter = p
		elif p == seller and confronter == null:
			confronter = p
	if not seen.is_empty():
		for p in within_hearing(pos):
			Memory.add(p.record, memory.merged({"how": "heard"}, true))
	return {"incident": memory["incident"], "witnesses": seen, "confronter": confronter}


## Marks a theft as paid for, in the memory of the baker and the seller
## (the seller passes it on to the baker with the rest of the news).
func pay_for_theft(incident: String) -> void:
	var people: Array[Character] = []
	var baker := Economy.baker_record(town.state)
	if baker != null:
		people.append(baker)
	var seller := town.bread.server()
	if seller != null:
		people.append(seller.record)
	for c in people:
		for m in c.memories:
			if m["incident"] == incident:
				m["paid"] = true
