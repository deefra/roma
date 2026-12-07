class_name WorkTalk
extends TalkProvider
## A merchant (or the man minding his business) offering the player work, and
## the two kinds of shift (GAME_DESIGN.md 8.3).


func contribute(npc: Person, options: Array) -> String:
	var state := main.state
	var town := main.town
	var who := npc.record
	var text := ""
	var econ := Content.economy
	# A merchant hires porters; while he is away, the man minding his business
	# hires in his name (people.json, stand_in).
	var hiring_for := town.work.hires_for(who)
	if hiring_for != null:
		if state.player.standing < int(econ["work"]["max_standing"]):
			var pay: Array = econ["work"]["pay"]
			var work_lines: Dictionary = Content.dialogue["work"]
			var mood := Employment.mood(state, hiring_for.id)
			if hiring_for == who:
				text += Content.say("work.always_hiring")
			else:
				text += "\n\n" + String(work_lines["stand_in"]).replace("{master}", hiring_for.name)
			if mood != "normal":
				text += "\n\n" + String(work_lines["trust_" + mood]).replace("{name}", state.player.name)
			if not Employment.willing(state, hiring_for.id):
				text += "\n\n" + work_lines["refused"]
			elif not Employment.can_pay(state, hiring_for):
				text += Content.say("work.no_coin")
			elif not town.player_work.active:
				options.append({"label": Content.say("work.by_hand", {"low": Money.text(int(pay[0])), "high": Money.text(int(pay[1]))}), "call": work_by_hand.bind(npc, hiring_for)})
				options.append({"label": Content.say("work.by_itself", {"low": Money.text(int(pay[0])), "high": Money.text(int(pay[1]))}), "call": work.bind(npc, hiring_for)})
		else:
			text += Content.say("work.too_grand")

	return text


## The pay comes out of the employer's purse, as far as it goes. Returns it.
func _pay_player(employer: Character, amount: int) -> int:
	var pay := mini(amount, employer.money)
	employer.money -= pay
	main.state.player.money += pay
	Journal.money(main.state, employer, main.state.player, pay, "wages")
	return pay


## Who pays, as the conversation names him: the merchant himself, or the man
## minding his business "for" him.
func _payer_text(npc: Person, employer: Character) -> String:
	if employer == npc.record:
		return npc.record.name
	return Content.say("work.paid_via", {"agent": npc.record.name, "employer": employer.name})


## What both kinds of shift need before they start: the pay is rolled, and the
## shift can start only if nothing else is going on and the employer takes the
## player on. Returns the pay, or -1 if the shift cannot start. Costs the
## player's hunger for the day's work.
func _begin_shift(employer: Character) -> int:
	var work_cfg: Dictionary = Content.economy["work"]
	var pay_range: Array = work_cfg["pay"]
	var pay := Money.random_between(int(pay_range[0]), int(pay_range[1]))
	if main.is_skipping() or main.town.player_work.active or not Employment.willing(main.state, employer.id) or not Employment.can_pay(main.state, employer):
		return -1
	var player := main.state.player
	player.hunger = minf(100.0, player.hunger + float(work_cfg["hunger_cost"]))
	return pay


## A shift of hauling crates, paid by `employer`: the merchant, even when his
## stand-in hired you.
func work(npc: Person, employer: Character = null) -> void:
	var player := main.state.player
	if employer == null:
		employer = npc.record
	var work_cfg: Dictionary = Content.economy["work"]
	var pay := _begin_shift(employer)
	if pay < 0:
		return
	# The work happens by itself (GAME_DESIGN.md 8.3): the player's figure
	# carries crates round the district while time runs faster. Paid at the end.
	var minutes := float(work_cfg["hours"]) * 60.0
	main.town.player_work.start(main.player, employer, minutes)
	main.skip_time(minutes, Content.say("work.hauling"), func() -> void:
		main.town.player_work.stop(main.player)
		var got := _pay_player(employer, pay)
		main.conversations.talk(npc, Content.say("work.hauled", {"who": _payer_text(npc, employer), "pay": Money.text(got)})), float(work_cfg["auto_speed"]))


## A shift of hauling crates that the player does by hand (GAME_DESIGN.md 8.3):
## a crate at a time from the employer's post to the building named, then back
## to the post for the pay. Time runs at its normal speed.
func work_by_hand(npc: Person, employer: Character = null) -> void:
	var player := main.state.player
	if employer == null:
		employer = npc.record
	var work_cfg: Dictionary = Content.economy["work"]
	var pay := _begin_shift(employer)
	if pay < 0:
		return
	main.dialogue.close()
	var who := _payer_text(npc, employer)
	main.town.player_work.start_by_hand(employer, float(work_cfg["hours"]) * 60.0, pay, func(paid: int, note: String) -> void:
		paid = _pay_player(employer, paid)
		if paid > 0:
			var delivered: int = main.town.player_work.delivered
			main.conversations.talk(npc, Content.say("work.carried_one" if delivered == 1 else "work.carried_many", {"count": delivered, "who": who, "pay": Money.text(paid), "note": note}))
		else:
			main.conversations.talk(npc, Content.say("work.carried_none", {"who": who, "note": note})))
