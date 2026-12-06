class_name Conversations
extends RefCounted
## Talking to people: how they greet the player, what they say about what
## they remember, and the choices a conversation offers (buying bread,
## working, charity, rumours, becoming a client). Part of main.gd.

var main: Main


func _init(game: Main) -> void:
	main = game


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


func _greeting(npc: Person, tier: int) -> String:
	var d := Content.dialogue
	var line: String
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
	# ...except in the morning, when a great man receives callers at his door.
	if who.role == "noble" and tier <= -2 and note == "" and not town.is_receiving(who.id):
		var attendant := _first_attendant(npc)
		if attendant != null:
			_shove_player_away_from(npc)
			main.hud.toast("%s's attendants push you back." % who.name, 3.5)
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
	var options: Array = []
	var econ := Content.economy

	# Whoever sells at the bread counter sells bread, unless they (or the
	# baker they sell for) won't deal with a known thief.
	if npc == town.bread.server():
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
			# Customers are served in turn (see the bread line in bread_counter.gd).
			var lines: Dictionary = Content.dialogue["bread_line"]
			var place := town.bread.place_in_queue(main.player)
			if place == 0 or (place < 0 and town.bread.queue.is_empty()):
				text += "\n\nBread today: %s a loaf, %d left. You have %s." % [Money.text(state.bread_price), state.bread_stock, Money.text(state.player.money)]
				options.append({"label": "Buy a loaf (%s)" % Money.text(state.bread_price), "call": buy_bread.bind(npc)})
			elif place > 0:
				text += "\n\n" + String(lines["in_line"]).replace("{count}", str(place))
			else:
				text += "\n\n" + String(lines["wait_your_turn"])
				options.append({"label": lines["join"], "call": main.bakery.join_line})

	# A merchant hires porters; while he is away, the man minding his business
	# hires in his name (people.json, stand_in).
	var hiring_for := _hires_for(who)
	if hiring_for != null:
		if state.player.standing < int(econ["work"]["max_standing"]):
			var pay: Array = econ["work"]["pay"]
			if hiring_for == who:
				text += "\n\nThey are always looking for strong backs to unload crates."
			else:
				text += "\n\n" + String(Content.dialogue["work"]["stand_in"]).replace("{master}", hiring_for.name)
			options.append({"label": "Work a shift (%d-%d asses)" % [int(pay[0]), int(pay[1])], "call": work.bind(npc, hiring_for)})
		else:
			text += "\n\n\"Surely a person of your standing isn't looking for stall work?\""

	match who.role:
		"beggar":
			options.append({"label": "Give a coin (%s)" % Money.text(int(econ["charity"]["coin"])), "call": _give_coin.bind(npc)})
		"townsperson":
			options.append({"label": "Ask what people are saying", "call": _ask_rumor.bind(npc)})

	if town.takes_clients(who.id):
		text += _patron_options(npc, options)

	dialogue.open(who.name, text, options)


# ---------------------------------------------------------------------------
# Patron and client (GAME_DESIGN.md 4.3, 8.1)
# ---------------------------------------------------------------------------

## Adds the patron-client choices for a great man to `options`; returns any
## text to add to the conversation.
func _patron_options(npc: Person, options: Array) -> String:
	var state := main.state
	var lines: Dictionary = Content.dialogue["patronage"]
	var cfg: Dictionary = Content.society["patronage"]
	var p := state.player
	var who := npc.record
	if p.patron == who.id:
		if p.last_salutatio_day == state.clock.day_index():
			return "\n\n" + String(lines["already_greeted"])
		if main.town.is_receiving(who.id):
			options.append({"label": lines["greet"], "call": salutatio.bind(npc)})
			return ""
		var hours: Array = cfg["salutatio_hours"]
		return "\n\n" + String(lines["reminder"]).replace("{from}", str(int(hours[0]))).replace("{to}", str(int(hours[1])))
	if p.patron != "" or who.standing - p.standing < int(cfg["min_standing_gap"]):
		return ""
	if Memory.opinion_of_player(state, who) < 0:
		return "\n\n" + String(lines["refuse_thief"])
	options.append({"label": lines["offer"], "call": become_client.bind(npc)})
	return ""


func become_client(npc: Person) -> void:
	var player := main.state.player
	var cfg: Dictionary = Content.society["patronage"]
	player.patron = npc.record.id
	player.standing = mini(100, player.standing + int(cfg["client_standing_bonus"]))
	main.hud.toast("You are now a client of %s. Your standing rises." % npc.record.name, 4.0)
	talk(npc, String(Content.dialogue["patronage"]["accept"]).replace("{patron}", npc.record.name))


## The morning greeting at the patron's door. Sometimes he gives a small gift.
func salutatio(npc: Person) -> void:
	var state := main.state
	var cfg: Dictionary = Content.society["patronage"]
	var lines: Dictionary = Content.dialogue["patronage"]
	state.player.last_salutatio_day = state.clock.day_index()
	var text: String = lines["greet_no_gift"]
	if randf() < float(cfg["gift_chance"]):
		var range_: Array = cfg["gift"]
		var gift := randi_range(int(range_[0]), int(range_[1]))
		state.player.money += gift
		text = String(lines["greet_gift"]).replace("{gift}", Money.text(gift))
	talk(npc, text.replace("{patron}", npc.record.name))


# ---------------------------------------------------------------------------
# Choices offered in conversation
# ---------------------------------------------------------------------------

func buy_bread(npc: Person) -> void:
	var state := main.state
	main.town.bread.leave_queue(main.player)
	var p := state.player
	if state.bread_stock <= 0:
		talk(npc, "\"Sold out, I said.\"")
		return
	if not Economy.sell_loaf(state, p):
		talk(npc, "\"No coin, no bread,\" comes the answer, with a shrug.")
		return
	Economy.eat_loaf(p)
	talk(npc, "You buy a warm loaf and eat it on the spot.")


## Who this person can hire the player for: themselves if they are a
## merchant, or the merchant whose business they mind while he is away from
## his work (people.json, stand_in). Null if nobody.
func _hires_for(who: Character) -> Character:
	if who.role == "merchant":
		return who
	var master: Character = main.state.npcs.get(Content.stands_in_for(who.id))
	if master == null or master.role != "merchant":
		return null
	var master_node: Person = main.town.npcs.get(master.id)
	var at_work := main.town.activity_of(master.id) == "work" and master_node != null and not master_node.is_travelling()
	return null if at_work else master


## A shift of hauling crates, paid by `employer`: the merchant, even when his
## stand-in hired you.
func work(npc: Person, employer: Character = null) -> void:
	var player := main.state.player
	if employer == null:
		employer = npc.record
	var work_cfg: Dictionary = Content.economy["work"]
	var pay_range: Array = work_cfg["pay"]
	var pay := randi_range(int(pay_range[0]), int(pay_range[1]))
	player.money += pay
	player.hunger = minf(100.0, player.hunger + float(work_cfg["hunger_cost"]))
	main.skip_time(float(work_cfg["hours"]) * 60.0, "Hauling crates", func() -> void:
		talk(npc, "You haul crates for a few hours. %s pays you %s." % [npc.record.name if employer == npc.record else "%s, for %s," % [npc.record.name, employer.name], Money.text(pay)]))


func _give_coin(npc: Person) -> void:
	var player := main.state.player
	var charity: Dictionary = Content.economy["charity"]
	var coin := int(charity["coin"])
	if player.money < coin:
		talk(npc, "You have nothing to give.")
		return
	player.money -= coin
	player.popularity = mini(100, player.popularity + int(charity["popularity_gain"]))
	talk(npc, "The beggar blesses you. Word of small kindnesses travels fast.")


func _ask_rumor(npc: Person) -> void:
	var state := main.state
	var rumors: Dictionary = Content.dialogue["rumors"]
	var line: String = rumors["quiet"]
	if state.unrest > 20:
		line = rumors["unrest"]
	elif Economy.is_bread_expensive(state):
		line = rumors["expensive_bread"]
	elif state.player.popularity < 30:
		line = rumors["unpopular"]
	talk(npc, line.replace("{name}", state.player.name))
