class_name Conversations
extends RefCounted
## Talking to people: how they greet the player and what they say about what
## they remember. The choices a conversation offers come from the talk
## providers in game/talk/ (bread, work, street, becoming a client, favours,
## a great man's asks, calling in favours, knucklebones). Part of main.gd.

var main: Main

## The areas of conversation, in the order their text and choices are shown.
## Each one is a TalkProvider (game/talk/); a new feature adds one here.
var bread: BreadTalk
var work: WorkTalk
var street: StreetTalk
var client: ClientTalk
var favours: FavourTalk
var patron_asks: PatronAskTalk
var call_ins: CallInTalk
var stalls: StallTalk
var wholesale: WholesaleTalk
var grain: GrainTalk
var gambling: GamblingTalk
var tackle: FishingTalk
var _providers: Array[TalkProvider] = []


func _init(game: Main) -> void:
	main = game
	bread = BreadTalk.new(game)
	work = WorkTalk.new(game)
	street = StreetTalk.new(game)
	client = ClientTalk.new(game)
	favours = FavourTalk.new(game)
	patron_asks = PatronAskTalk.new(game)
	call_ins = CallInTalk.new(game)
	stalls = StallTalk.new(game)
	wholesale = WholesaleTalk.new(game)
	grain = GrainTalk.new(game)
	gambling = GamblingTalk.new(game)
	tackle = FishingTalk.new(game)
	_providers = [bread, stalls, wholesale, grain, work, street, client, favours, patron_asks, call_ins, gambling, tackle]


## How someone treats the player: set by the difference in standing, then
## lowered by what they remember of the player (GAME_DESIGN.md 8.1).
func reaction_tier(npc: Person) -> int:
	var state := main.state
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
	var state := main.state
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
	var state := main.state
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


## How a great man greets someone he has come to know, or his own client, or
## "" (dialogue.json, patronage, known / noticed / client). Not if he thinks
## badly of the person.
func _acquaintance_greeting(npc: Person) -> String:
	var state := main.state
	if not main.town.receptions.takes_clients(npc.record.id) or Memory.opinion_of_player(state, npc.record) < 0:
		return ""
	var lines: Dictionary = Content.dialogue["patronage"]
	match Patronage.stage_of(state, npc.record.id):
		Patronage.Stage.KNOWN:
			return String(lines["known"]).replace("{name}", state.player.name)
		Patronage.Stage.NOTICED:
			return String(lines["noticed"]).replace("{name}", state.player.name)
		Patronage.Stage.CLIENT:
			return String(lines["client"]).replace("{name}", state.player.name)
	return ""


## What this person says about a favour the player did, or a promise he broke,
## that they remember, or "" (dialogue.json, asks, favour / broken).
func _favour_line(npc: Person) -> String:
	var state := main.state
	var m := Favours.latest_by_player(npc.record, ["favour", "broken_promise"])
	if m.is_empty():
		return ""
	var lines: Dictionary = Content.dialogue["asks"]["favour" if m["event"] == "favour" else "broken"]
	var victim: Character = state.npcs.get(m["victim"])
	var line: String
	if m["victim"] == npc.record.id:
		line = lines["to_me"]
	else:
		var teller: Character = state.npcs.get(m.get("from", ""))
		line = lines["told"] if teller != null and teller != victim and victim != null else lines["told_unknown"]
		if teller != null:
			line = line.replace("{teller}", teller.name)
		if victim != null:
			line = line.replace("{victim}", victim.name)
	return line.replace("{name}", state.player.name)


func _greeting(npc: Person, tier: int) -> String:
	var d := Content.dialogue
	var line: String = _acquaintance_greeting(npc)
	if line != "":
		return line
	match npc.record.role:
		"beggar":
			line = d["beggar"]["to_superior"] if tier >= 1 else d["beggar"]["to_others"]
		_:
			var group: String = d["role_groups"].get(npc.record.role, d["default_group"])
			line = d["greetings"][group][str(tier)]
	return line.replace("{name}", main.state.player.name)


func _first_attendant(noble: Person) -> Person:
	for g in noble.attendants:
		if is_instance_valid(g):
			return g
	return null


func _shove_player_away_from(from: Person) -> void:
	var player := main.player
	var dir := (player.position - from.position).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.DOWN
	for dist: float in [50.0, 40.0, 30.0, 20.0]:
		var np := player.position + dir * dist
		if not main.city_map.is_blocked(np):
			player.position = np
			return


## Opens a conversation. `note` replaces the greeting, e.g. after an action.
func talk(npc: Person, note: String = "") -> void:
	var state := main.state
	var town := main.town
	var dialogue := main.dialogue
	var tier := reaction_tier(npc)
	var who := npc.record

	# The powerful don't talk to nobodies, and their retinue makes sure of it.
	# ...except in the morning, when a great man receives callers at his door,
	# and except for a face he has come to know.
	if who.role == "noble" and tier <= -2 and note == "" and not town.receptions.is_receiving(who.id) and _acquaintance_greeting(npc) == "":
		var attendant := _first_attendant(npc)
		if attendant != null:
			_shove_player_away_from(npc)
			main.hud.toast(Content.say("talk.attendants_push", {"noble": who.name}), 3.5)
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
		elif town.protests.is_protesting(who.id):
			text += "\n\n" + String(Content.dialogue["protest"]["complaint"])
		var favour_line := _favour_line(npc)
		if favour_line != "":
			text += "\n\n" + favour_line
	var options: Array = []
	for provider in _providers:
		text += provider.contribute(npc, options)
	dialogue.open(who.name, text, options)
