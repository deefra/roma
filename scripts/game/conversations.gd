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


## How a great man greets someone he has come to know, or his own client, or
## "" (dialogue.json, patronage, known / noticed / client). Not if he thinks
## badly of the person.
func _acquaintance_greeting(npc: Person) -> String:
	var state := main.state
	if not main.town.takes_clients(npc.record.id) or Memory.opinion_of_player(state, npc.record) < 0:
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
	if who.role == "noble" and tier <= -2 and note == "" and not town.is_receiving(who.id) and _acquaintance_greeting(npc) == "":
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
		var favour_line := _favour_line(npc)
		if favour_line != "":
			text += "\n\n" + favour_line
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
				options.append({"label": String(Content.dialogue["asks"]["carry"]["buy"]) % Money.text(state.bread_price), "call": buy_bread.bind(npc, true)})
			elif place > 0:
				text += "\n\n" + String(lines["in_line"]).replace("{count}", str(place))
			else:
				text += "\n\n" + String(lines["wait_your_turn"])
				options.append({"label": lines["join"], "call": main.bakery.join_line})

	# A merchant hires porters; while he is away, the man minding his business
	# hires in his name (people.json, stand_in).
	var hiring_for := town.hires_for(who)
	if hiring_for != null:
		if state.player.standing < int(econ["work"]["max_standing"]):
			var pay: Array = econ["work"]["pay"]
			var work_lines: Dictionary = Content.dialogue["work"]
			var mood := Employment.mood(state, hiring_for.id)
			if hiring_for == who:
				text += "\n\nThey are always looking for strong backs to unload crates."
			else:
				text += "\n\n" + String(work_lines["stand_in"]).replace("{master}", hiring_for.name)
			if mood != "normal":
				text += "\n\n" + String(work_lines["trust_" + mood]).replace("{name}", state.player.name)
			if not Employment.willing(state, hiring_for.id):
				text += "\n\n" + work_lines["refused"]
			elif not town.player_work.active:
				options.append({"label": "Work a shift: carry the crates yourself (%d-%d asses)" % [int(pay[0]), int(pay[1])], "call": work_by_hand.bind(npc, hiring_for)})
				options.append({"label": "Work a shift: let the hours pass (%d-%d asses)" % [int(pay[0]), int(pay[1])], "call": work.bind(npc, hiring_for)})
		else:
			text += "\n\n\"Surely a person of your standing isn't looking for stall work?\""

	match who.role:
		"beggar":
			options.append({"label": "Give a coin (%s)" % Money.text(int(econ["charity"]["coin"])), "call": _give_coin.bind(npc)})
		"townsperson":
			options.append({"label": "Ask what people are saying", "call": _ask_rumor.bind(npc)})

	if town.takes_clients(who.id):
		text += _patron_options(npc, options)

	text += _favour_options(npc, options)
	text += _patron_ask_options(npc, options)
	_call_in_options(npc, options)
	dialogue.open(who.name, text, options)


# ---------------------------------------------------------------------------
# Favours (GAME_DESIGN.md 8.2 part 1)
# ---------------------------------------------------------------------------

## Adds the choices for a favour this person is asking now, or a promise the
## player made them; returns any text to add. A loan that has come due is repaid.
func _favour_options(npc: Person, options: Array) -> String:
	var state := main.state
	var cfg: Dictionary = Content.society["favours"]
	var lines: Dictionary = Content.dialogue["asks"]
	var who := npc.record
	var text := ""
	var repaid := Favours.repay_due(state, who)
	if repaid > 0:
		text += "\n\n" + String(lines["repaid"]).replace("{amount}", Money.text(repaid))
	var ask := main.town.asks.ask_of(who.id)
	if not ask.is_empty():
		var kind: String = ask["kind"]
		var k: Dictionary = lines[kind]
		text += "\n\n" + String(k["ask"]).replace("{name}", state.player.name).replace("{amount}", Money.text(int(cfg["coin_amount"])))
		match kind:
			"loaf":
				if state.player.loaves > 0:
					options.append({"label": k["give"], "call": give_loaf.bind(npc)})
				else:
					text += "\n" + String(lines["no_loaf"])
					if Favours.open_promise(who).is_empty() and state.clock.hour() < int(cfg["promise_due_hour"]) - 1:
						options.append({"label": k["promise"], "call": promise_loaf.bind(npc)})
			"coins":
				var amount := int(cfg["coin_amount"])
				if state.player.money >= amount:
					options.append({"label": String(k["give"]).replace("{amount}", Money.text(amount)), "call": lend_coins.bind(npc)})
			"hand":
				options.append({"label": k["give"], "call": lend_hand.bind(npc)})
	var promised := Favours.open_promise(who)
	if not promised.is_empty() and promised.get("kind", "") == "loaf":
		text += "\n\n" + String(lines["promised"]["reminder"])
		if state.player.loaves > 0:
			options.append({"label": lines["promised"]["deliver"], "call": deliver_promise.bind(npc)})
	return text


## What a great man asks at his reception: the choice to accept, or a reminder
## of what the player has promised him (dialogue.json, patron_asks).
func _patron_ask_options(npc: Person, options: Array) -> String:
	var lines: Dictionary = Content.dialogue["patron_asks"]
	var who := npc.record
	var kind: String = main.town.escorts.offers.get(who.id, "")
	if kind != "":
		var l: Dictionary = lines[kind]
		options.append({"label": String(l["accept"]).replace("{patron}", who.name), "call": accept_patron_ask.bind(npc)})
		return "\n\n" + String(l["offer"]).replace("{name}", main.state.player.name).replace("{patron}", who.name)
	var promised := Favours.open_promise(who)
	if not promised.is_empty() and lines.has(promised.get("kind", "")):
		return "\n\n" + String(lines[promised["kind"]]["reminder"])
	return ""


func accept_patron_ask(npc: Person) -> void:
	var kind: String = main.town.escorts.offers.get(npc.record.id, "")
	if kind == "" or not main.town.escorts.accept(npc.record.id):
		talk(npc, "")
		return
	talk(npc, String(Content.dialogue["patron_asks"][kind]["accepted"]))


## Adds the choices for calling in a favour: ask someone who knows of a theft
## to keep quiet, or ask a great man's client to speak for the player. Whether
## they agree is decided when asked (Favours.willing).
func _call_in_options(npc: Person, options: Array) -> void:
	var state := main.state
	var who := npc.record
	var lines: Dictionary = Content.dialogue["asks"]["call_in"]
	var theft := Memory.worst_theft_by(who, "player")
	if not theft.is_empty() and theft["victim"] != who.id and not theft.get("silenced", false):
		options.append({"label": lines["silence"], "call": ask_silence.bind(npc)})
	var patron: Character = state.npcs.get(who.patron)
	if patron != null and who.patron != state.player.patron and not state.flags.has("sponsor:" + who.id):
		options.append({"label": String(lines["speak"]).replace("{patron}", patron.name), "call": ask_to_speak.bind(npc)})


## "Say nothing of this."
func ask_silence(npc: Person) -> void:
	var lines: Dictionary = Content.dialogue["asks"]["call_in"]
	var how := Favours.willing(main.state, npc.record)
	if how == "":
		talk(npc, lines["silence_refuse"])
		return
	if how == "owes":
		Favours.use_up_favour(npc.record)
	Favours.silence_thefts(npc.record)
	talk(npc, lines["silence_done"])


## "Speak for me" to his patron, at the next reception he attends.
func ask_to_speak(npc: Person) -> void:
	var state := main.state
	var lines: Dictionary = Content.dialogue["asks"]["call_in"]
	var how := Favours.willing(state, npc.record)
	if how == "":
		talk(npc, lines["speak_refuse"])
		return
	if how == "owes":
		Favours.use_up_favour(npc.record)
	state.flags["sponsor:" + npc.record.id] = true
	var patron: Character = state.npcs[npc.record.patron]
	talk(npc, String(lines["speak_done"]).replace("{patron}", patron.name))


func give_loaf(npc: Person) -> void:
	var state := main.state
	if state.player.loaves < 1:
		talk(npc, String(Content.dialogue["asks"]["no_loaf"]))
		return
	state.player.loaves -= 1
	npc.record.loaves += 1
	Favours.do_favour(state, npc.record, "loaf")
	main.town.asks.close(npc.record.id)
	talk(npc, String(Content.dialogue["asks"]["loaf"]["done"]))


func promise_loaf(npc: Person) -> void:
	Favours.promise(main.state, npc.record, "loaf")
	main.town.asks.close(npc.record.id)
	talk(npc, String(Content.dialogue["asks"]["loaf"]["promise_done"]))


func deliver_promise(npc: Person) -> void:
	var state := main.state
	if state.player.loaves < 1:
		talk(npc, String(Content.dialogue["asks"]["no_loaf"]))
		return
	state.player.loaves -= 1
	npc.record.loaves += 1
	Favours.keep_promise(npc.record)
	talk(npc, String(Content.dialogue["asks"]["promised"]["delivered"]))


func lend_coins(npc: Person) -> void:
	var state := main.state
	var amount := int(Content.society["favours"]["coin_amount"])
	if state.player.money < amount:
		talk(npc, "You have too little to spare.")
		return
	state.player.money -= amount
	npc.record.money += amount
	Favours.do_favour(state, npc.record, "coins", amount)
	main.town.asks.close(npc.record.id)
	talk(npc, String(Content.dialogue["asks"]["coins"]["done"]))


## An hour of work beside them, unpaid.
func lend_hand(npc: Person) -> void:
	var cfg: Dictionary = Content.society["favours"]
	var state := main.state
	main.town.asks.close(npc.record.id)
	state.player.hunger = minf(100.0, state.player.hunger + float(cfg["hand_hunger_cost"]))
	main.skip_time(float(cfg["hand_minutes"]), "Lending a hand", func() -> void:
		Favours.do_favour(state, npc.record, "hand")
		talk(npc, String(Content.dialogue["asks"]["hand"]["done"])))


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
	# He takes a man as client only once he has noticed him (society.json, acquaintance).
	if Patronage.stage_of(state, who.id) < Patronage.Stage.NOTICED:
		return ""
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

## Buys a loaf and eats it, or (carry) keeps it to give away or eat later.
func buy_bread(npc: Person, carry: bool = false) -> void:
	var state := main.state
	var p := state.player
	if carry and p.loaves >= int(Content.society["favours"]["player_max_loaves"]):
		talk(npc, String(Content.dialogue["asks"]["carry"]["full"]))
		return
	main.town.bread.leave_queue(main.player)
	if state.bread_stock <= 0:
		talk(npc, "\"Sold out, I said.\"")
		return
	if not Economy.sell_loaf(state, p):
		talk(npc, "\"No coin, no bread,\" comes the answer, with a shrug.")
		return
	if carry:
		p.loaves += 1
		talk(npc, "You buy a warm loaf and tuck it into your tunic. (%d carried)" % p.loaves)
		return
	Economy.eat_loaf(p)
	talk(npc, "You buy a warm loaf and eat it on the spot.")



## A shift of hauling crates, paid by `employer`: the merchant, even when his
## stand-in hired you.
func work(npc: Person, employer: Character = null) -> void:
	var player := main.state.player
	if employer == null:
		employer = npc.record
	var work_cfg: Dictionary = Content.economy["work"]
	var pay_range: Array = work_cfg["pay"]
	var pay := randi_range(int(pay_range[0]), int(pay_range[1]))
	if main.is_skipping() or main.town.player_work.active or not Employment.willing(main.state, employer.id):
		return
	player.hunger = minf(100.0, player.hunger + float(work_cfg["hunger_cost"]))
	# The work happens by itself (GAME_DESIGN.md 8.3): the player's figure
	# carries crates round the district while time runs faster. Paid at the end.
	var minutes := float(work_cfg["hours"]) * 60.0
	main.town.player_work.start(main.player, employer, minutes)
	main.skip_time(minutes, "Hauling crates", func() -> void:
		main.town.player_work.stop(main.player)
		player.money += pay
		talk(npc, "You haul crates for a few hours. %s pays you %s." % [npc.record.name if employer == npc.record else "%s, for %s," % [npc.record.name, employer.name], Money.text(pay)]), float(work_cfg["auto_speed"]))


## A shift of hauling crates that the player does by hand (GAME_DESIGN.md 8.3):
## a crate at a time from the employer's post to the building named, then back
## to the post for the pay. Time runs at its normal speed.
func work_by_hand(npc: Person, employer: Character = null) -> void:
	var player := main.state.player
	if employer == null:
		employer = npc.record
	var work_cfg: Dictionary = Content.economy["work"]
	var pay_range: Array = work_cfg["pay"]
	var pay := randi_range(int(pay_range[0]), int(pay_range[1]))
	if main.is_skipping() or main.town.player_work.active or not Employment.willing(main.state, employer.id):
		return
	player.hunger = minf(100.0, player.hunger + float(work_cfg["hunger_cost"]))
	main.dialogue.close()
	var who := npc.record.name if employer == npc.record else "%s, for %s," % [npc.record.name, employer.name]
	main.town.player_work.start_by_hand(employer, float(work_cfg["hours"]) * 60.0, pay, func(paid: int, note: String) -> void:
		player.money += paid
		if paid > 0:
			talk(npc, "You have carried %d %s today. %s pays you %s.%s" % [main.town.player_work.delivered, "crate" if main.town.player_work.delivered == 1 else "crates", who, Money.text(paid), note])
		else:
			talk(npc, "You have carried nothing worth paying for, so %s pays you nothing.%s" % [who, note]))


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
