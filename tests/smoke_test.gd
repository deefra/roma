extends Node
## Automated check that the game's main features still work.
## It loads the real game scene, plays it from code, and reports PASS/FAIL.
##
## Run from a terminal (no window opens):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/smoke_test.tscn
## Note: it overwrites the save in slot 1.

var _failures := 0
var _main: Node


func _ready() -> void:
	_main = load("res://main.tscn").instantiate()
	add_child(_main)
	await get_tree().process_frame
	await _run()
	print("\n%s: %d problem(s) found." % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if ok:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		_failures += 1


## Plays the game in half-second frames until the given day (0 = first) and hour.
func _run_until(day: int, hour: int) -> void:
	var clock: GameClock = _main.state.clock
	while clock.day_index() < day or (clock.day_index() == day and clock.hour() < hour):
		_main._process(0.5)


## Lets a fast-forward (sleep, work, collapse) run to the end. Returns the number of frames it took.
var _seen_in_line := {}


func _finish_skip() -> int:
	var frames := 0
	while _main.is_skipping() and frames < 1000:
		_main._process(0.016)
		frames += 1
	return frames


func _run() -> void:
	print("Content")
	_expect(Content.errors.is_empty(), "data files load with no errors")
	_expect(Content.stations.size() == 4, "four stations")

	print("Content checker catches mistakes")
	var before := Content.errors.size()
	Content._check("test", {"standng": 5}, {"standing": "int"})
	_expect(Content.errors.size() == before + 2, "a typo gives 'missing field' and 'unknown field'")
	Content._check("test", {"tunic": "purple-ish"}, {"tunic": "color"})
	_expect(Content.errors.size() == before + 3, "a bad colour is reported")
	Content.errors.resize(before)

	print("Money")
	_expect(Money.text(1) == "1 as" and Money.text(12) == "12 asses", "small sums in asses (got %s)" % Money.text(12))
	_expect(Money.text(9600) == "9,600 asses (2,400 HS)", "large sums also in sesterces (got %s)" % Money.text(9600))

	print("Calendar")
	var clock := GameClock.create("ianuarius", 1, 7)
	_expect(GameClock._year_length() == 355, "pre-Julian year has 355 days")
	_expect(clock.date_text() == "1 Ianuarius" and clock.part_of_day() == "morning", "starts 1 Ianuarius, morning")
	_expect(clock.advance(17 * 60) == 1 and clock.date_text() == "2 Ianuarius", "midnight starts a new day")
	clock.advance(27 * GameClock.MINUTES_PER_DAY)
	_expect(clock.date_text() == "29 Ianuarius", "29 Ianuarius exists (got %s)" % clock.date_text())
	clock.advance(GameClock.MINUTES_PER_DAY)
	_expect(clock.date_text() == "1 Februarius", "Ianuarius has 29 days, then Februarius (got %s)" % clock.date_text())
	clock.advance(355 * GameClock.MINUTES_PER_DAY)
	_expect(clock.date_text() == "1 Februarius", "the year wraps around after 355 days (got %s)" % clock.date_text())

	print("Every station starts correctly")
	for s: Dictionary in Content.stations:
		_main._on_start_requested("Tester", s["id"])
		var p: Character = _main.state.player
		_expect(p.order == s["order"] and p.census_class == s["census_class"] and p.money == int(s["money"]),
			"%s: order %s, census class %s, %s" % [s["name"], p.order, p.census_class, Money.text(p.money)])

	print("A day of play")
	_main._on_start_requested("Tester", "poor_citizen")
	var state: GameState = _main.state
	_expect(_main.npc_nodes.size() == Content.people.size(), "all %d named people are on the map" % Content.people.size())
	_expect(state.bread_baked > 0 and state.bread_in_bakery == state.bread_baked and state.bread_price >= 1, "the bakery has baked (%d loaves at %s), still in the bakery" % [state.bread_baked, Money.text(state.bread_price)])
	# Simulate 10 real minutes in 1-second frames: exactly one game day.
	for i in 600:
		_main._process(1.0)
	_expect(state.clock.day_index() == 1, "10 real minutes = 1 game day")
	_expect(is_equal_approx(state.player.hunger, 10.0 + 100.0 / 2.5), "hunger rises 40 points per day (full to starving in 2.5 days)")

	print("Town life")
	_run_until(2, 1)  # 1 at night on day 3 (the baker starts baking around 2)
	var not_home: Array = []
	for id: String in _main.npc_nodes:
		var p: Person = _main.npc_nodes[id]
		if p.inside != p.record.home:
			not_home.append(id)
	_expect(not_home.is_empty(), "at night everyone is at home, indoors (not home: %s)" % ", ".join(not_home))
	var vettius_away := false
	var longest_line := 0
	var served_in_line := 0
	var stock_at_dawn := -1
	var clumped := 0
	while _main.state.clock.day_index() == 2 and _main.state.clock.hour() < 9:
		_main._process(0.5)
		if stock_at_dawn < 0 and _main.state.clock.hour() >= 3:
			stock_at_dawn = _main.state.bread_stock
		var line: Array = _main.town.queue
		longest_line = maxi(longest_line, line.size())
		for q in line:
			if not _seen_in_line.has(q.record.id):
				_seen_in_line[q.record.id] = "%d:%02d" % [_main.state.clock.hour(), int(fmod(_main.state.clock.minutes, 60.0))]
		for a in line.size():
			for b in range(a + 1, line.size()):
				if not line[a].is_travelling() and not line[b].is_travelling() and line[a].position.distance_to(line[b].position) < 6.0:
					clumped += 1
		var v: Person = _main.npc_nodes["gaius_rufus"]
		if v.position.distance_to(_main.city_map.door_of("domus_vettii")) > 60.0:
			vettius_away = true
	_expect(not vettius_away, "Vettius stays at home in the early morning; Philemon fetches his bread")
	print("    joined the line: %s" % str(_seen_in_line))
	_expect(clumped == 0, "people in line stand in their own places, not on top of each other")
	_expect(_main.town.queue.size() <= 1, "by 9 the line has been served (%d left)" % _main.town.queue.size())
	# Work looks like work: watch the working morning.
	var carried := {}
	var stall_samples := 0
	var at_stall := 0
	var cobbler_samples := 0
	var cobbler_inside := 0
	while _main.state.clock.hour() < 12:
		_main._process(0.5)
		for id: String in _main.npc_nodes:
			var p: Person = _main.npc_nodes[id]
			var job: Dictionary = Content.jobs.get(p.record.job, {})
			if _main.town.activity_of(id) != "work":
				continue
			match job.get("style", "stand"):
				"carry":
					if p.carrying:
						carried[p.record.name] = true
				"stall":
					stall_samples += 1
					if p.inside == "market" or (not p.is_travelling() and p.position.distance_to(_main.city_map.stall_spot(p.record.workplace)) < 6.0):
						at_stall += 1
				"indoors":
					if id == "sextus_cobbler":
						cobbler_samples += 1
						if p.inside == "workshop":
							cobbler_inside += 1
	var quintus_p: Person = _main.npc_nodes["quintus_merchant"]
	_expect(_main.town.activity_of("quintus_merchant") == "work" and quintus_p.inside == "" and quintus_p.position.distance_to(_main.city_map.door_of("market")) < 40.0, "Quintus stands outside the market, where you can ask him for work (%.0f px from the door)" % quintus_p.position.distance_to(_main.city_map.door_of("market")))
	_expect(_main.town.activity_of("tertius") == "work", "Tertius keeps the stall of wares")
	_expect(carried.size() >= 2, "porters and labourers carry loads around the district (%s)" % ", ".join(carried.keys()))
	_expect(at_stall >= stall_samples * 0.7, "sellers stay at their stalls, or fetch goods from the market (%d%% of the time)" % (100 * at_stall / maxi(1, stall_samples)))
	_expect(cobbler_inside >= cobbler_samples * 0.5, "the cobbler works mostly inside his workshop (%d%% of the time)" % (100 * cobbler_inside / maxi(1, cobbler_samples)))
	_expect(state.bread_stock < state.bread_baked, "people have bought bread this morning (%d of %d left)" % [state.bread_stock, state.bread_baked])
	var hungry: Array = []
	for c: Character in state.npcs.values():
		if c.hunger >= 80.0:
			hungry.append(c.name)
	_expect(hungry.size() <= 2, "with normal supply, almost nobody is starving (starving: %s)" % ", ".join(hungry))
	var titus: Character = state.npcs["titus_baker"]
	_expect(titus.money > 0, "the baker has money left after buying grain and selling bread (%s)" % Money.text(titus.money))

	print("Routines vary")
	var work_starts: Array = []
	for id: String in ["livia", "decimus", "aulus_porter", "fulvia", "spurius"]:
		work_starts.append(int(_main.town._step_starts(state.npcs[id])[2]))
	var distinct := {}
	for m: int in work_starts:
		distinct[m] = true
	_expect(distinct.size() >= 4, "workers start work at different minutes today: %s" % str(work_starts))
	_expect(_main.town._step_starts(state.npcs["livia"]) == _main.town._step_starts(state.npcs["livia"]), "a person's times stay the same all day")
	var early_total := 0.0
	var late_total := 0.0
	var real_day := state.clock.minutes
	for d in 20:
		state.clock.minutes = d * GameClock.MINUTES_PER_DAY + 60.0
		_main.town._starts_cache.clear()
		early_total += _main.town._step_starts(state.npcs["fulvia"])[2]
		late_total += _main.town._step_starts(state.npcs["aulus_porter"])[2]
	state.clock.minutes = real_day
	_main.town._starts_cache.clear()
	_expect(late_total / 20.0 - early_total / 20.0 > 25.0, "an early riser starts work earlier than a late one, on average (%.0f vs %.0f minutes past 7)" % [early_total / 20.0 - 420.0, late_total / 20.0 - 420.0])
	_expect(_main.town.chats_started > 0, "people stopped in the street to talk (%d conversations so far)" % _main.town.chats_started)

	print("Ten days of normal life")
	for d in range(3, 13):
		_run_until(d, 0)
		var starving: Array = []
		for c: Character in state.npcs.values():
			if c.hunger >= 80.0:
				starving.append(c.name)
		print("    day %d: baked %d at %s, baker has %s, unrest %d, starving: %s" % [
			d, state.bread_baked, Money.text(state.bread_price), Money.text(titus.money), state.unrest, ", ".join(starving)])
	_expect(titus.money > 0 and state.bread_baked >= int(Economy.expected_demand(state) * 0.8), "after ten days the baker still bakes enough (%d loaves)" % state.bread_baked)
	_expect(_main.town.longest_queue >= 3, "on busy mornings a bread line forms (longest so far: %d people)" % _main.town.longest_queue)
	var poor_money: Array = []
	for id: String in ["aulus_porter", "fulvia", "spurius"]:
		poor_money.append("%s %s" % [state.npcs[id].name, Money.text(state.npcs[id].money)])
	print("    the poorest after ten days: " + ", ".join(poor_money))

	_run_until(state.clock.day_index(), 6)  # after the first delivery
	_finish_skip()  # in case the (hungry) test player had collapsed
	state.player.hunger = 50.0
	if state.bread_stock == 0:
		state.bread_stock = 5  # test setup: make sure there is bread to buy
	var baker: Person = _main.town.server()
	state.player.money = 50
	var money_before := state.player.money
	var hunger_before := state.player.hunger
	_main._buy_bread(baker)
	_expect(state.player.money == money_before - state.bread_price, "buying bread costs the bread price")
	_expect(is_equal_approx(state.player.hunger, maxf(0.0, hunger_before - 35.0)), "bread reduces hunger by 35")

	var minutes_before := state.clock.minutes
	money_before = state.player.money
	_main._work(_main.npc_nodes["quintus_merchant"])
	_finish_skip()
	_expect(absf(state.clock.minutes - minutes_before - 360.0) < 0.01, "a work shift takes 6 game hours (%.2f minutes)" % (state.clock.minutes - minutes_before))
	_expect(_main.dialogue.is_open, "after the shift, the merchant pays and talks")
	_expect(state.player.money - money_before >= 5 and state.player.money - money_before <= 7, "a work shift pays 5-7 asses")
	_main.dialogue.close()

	state.player.hunger = 100.0
	money_before = state.player.money
	_main._check_collapse()
	_expect(state.player.hunger == 65.0 and state.player.money == money_before - mini(money_before, 6), "starving makes you collapse and lose money")
	_expect(_main.is_skipping(), "and lose some hours")
	_finish_skip()

	print("Resting, sleeping and time speed")
	state.player.hunger = 0.0
	var day_before := state.clock.day_index()
	_main._open_rest_menu()
	_expect(_main.dialogue.is_open, "R opens the rest menu")
	_main.skip_to_hour(6, "Sleeping")
	_expect(not _main.dialogue.is_open, "sleeping closes the menu")
	var frames := _finish_skip()
	_expect(state.clock.hour() == 6 and state.clock.day_index() == day_before + 1, "sleep until dawn wakes you at hour 6 the next day (%s, hour %d, %d frames)" % [state.clock.date_text(), state.clock.hour(), frames])
	var baker_home: Person = _main.npc_nodes["titus_baker"]
	_expect(baker_home.inside == "" or baker_home.inside == "bakery" or _main.town.activity_of("titus_baker") != "", "people kept to their routines during the night")
	var m0 := state.clock.minutes
	_main.time_speed = 20.0
	_main._process(1.0)
	_main.time_speed = 1.0
	_expect(absf(state.clock.minutes - m0 - 48.0) < 0.01, "at speed x20, one real second is 48 game minutes")
	_expect(_main.dev_tools != null, "the dev tools panel exists (dev_tools is on in settings.json)")
	_main.dev_tools._go_to_door("bakery")
	_expect(_main.player.position == _main.city_map.door_of("bakery"), "dev tools: jump to the bakery door")
	_main.dev_tools._everyone_hears()
	_expect(Memory.knows_theft_by(state.npcs["fabia"], "player"), "dev tools: everyone hears of a theft")
	_expect(_main.dev_tools._report.text.contains("Fabia: opinion -"), "dev tools: the who-knows-what report lists opinions")
	for c: Character in state.npcs.values():
		c.memories.clear()

	print("A noble's retinue")
	_run_until(state.clock.day_index(), 11)  # after his morning reception
	var noble: Person = _main.npc_nodes["marcus_cornelius"]
	_expect(noble.attendants.size() == 2, "Marcus Cornelius has two attendants")
	_main.player.position = noble.position + Vector2(-20, 0)  # along the street, open space behind
	_main._talk(noble)
	_expect(_main.dialogue._name_label.text == "Attendant of Marcus Cornelius", "his attendants turn a poor citizen away")
	_expect(_main.player.position.distance_to(noble.position) > 20.0, "and push the player back")
	_main.dialogue.close()

	print("Theft, witnesses and gossip")
	_main._on_start_requested("Thief", "poor_citizen")
	state = _main.state
	_run_until(0, 10)
	var titus_node: Person = _main.npc_nodes["titus_baker"]
	var syrus_node: Person = _main.npc_nodes["syrus"]
	_expect(_main.town.server() == syrus_node, "Syrus is selling at the counter")
	if titus_node.inside == "" and not titus_node.is_travelling():
		titus_node.go_inside("bakery")
	_main.player.position = _main.town.queue_slot(0)
	_expect(_main._can_steal(), "at the bread counter, the player can grab a loaf")
	var tier_before: int = _main._reaction_tier(titus_node)
	var stock := state.bread_stock
	_main._steal_bread()
	_expect(state.bread_stock == stock - 1, "a loaf is gone from the counter")
	_expect(_main.dialogue.is_open and _main.dialogue._name_label.text == syrus_node.record.name, "Syrus saw it and confronts the player")
	_main.dialogue.close()
	_expect(Memory.knows_theft_by(syrus_node.record, "player"), "Syrus remembers the theft")
	var titus_heard := Memory.worst_theft_by(titus_node.record, "player")
	_expect(not titus_heard.is_empty() and titus_heard["how"] == "heard", "Titus, at his oven next door, hears the shouting")
	_main._talk(syrus_node)
	_expect(_main.dialogue._text_label.text.contains("don't sell to thieves"), "Syrus refuses to sell to the player")
	_main.dialogue.close()
	# A theft Titus could not have heard about: Syrus tells him at the next delivery.
	Memory.add(syrus_node.record, {"incident": "theft_quiet", "event": "theft", "by": "player", "victim": "titus_baker", "day": 0, "how": "saw", "paid": false})
	_run_until(0, 14)  # after the 13:00 delivery
	_expect(Memory.knows_incident(titus_node.record, "theft_quiet"), "when Titus delivers bread, Syrus tells him what happened")
	var victim_memory := Memory.worst_theft_by(titus_node.record, "player")
	_expect(_main._reaction_tier(titus_node) < tier_before, "the baker now treats the player worse (tier %d -> %d)" % [tier_before, _main._reaction_tier(titus_node)])
	var knew_day0 := 0
	for c: Character in state.npcs.values():
		if Memory.knows_theft_by(c, "player"):
			knew_day0 += 1
	_run_until(1, 12)
	var knew_day1: Array = []
	for c: Character in state.npcs.values():
		if Memory.knows_theft_by(c, "player"):
			knew_day1.append(c.name)
	print("    knew on the day: %d, by next noon: %d (%s)" % [knew_day0, knew_day1.size(), ", ".join(knew_day1)])
	_expect(knew_day1.size() > knew_day0, "word spreads: more people know by the next day")
	var told_someone := false
	for c: Character in state.npcs.values():
		var m := Memory.worst_theft_by(c, "player")
		if not m.is_empty() and m["how"] == "told" and c.role != "noble":
			told_someone = true
			var p: Person = _main.npc_nodes[c.id]
			_main._talk(p)
			_expect(_main.dialogue._text_label.text.contains("thief") or _main.dialogue._text_label.text.contains("what you did"),
				"%s, who only heard about it, mentions it: %s" % [c.name, _main.dialogue._text_label.text.get_slice("\n\n", 1)])
			_main.dialogue.close()
			break
	_expect(told_someone, "someone heard about it second-hand")
	var opinion_before := Memory.opinion_of_player(state, titus_node.record)
	_main.town.pay_for_theft(victim_memory["incident"])
	_expect(Memory.opinion_of_player(state, titus_node.record) > opinion_before, "paying for the loaf softens the baker's opinion")
	for c: Character in state.npcs.values():
		Memory.forget_old(c, 100, int(Content.society["memory_days"]))
	_expect(not Memory.knows_theft_by(titus_node.record, "player"), "after a month, memories fade")

	print("The player in the bread line")
	_main._on_start_requested("Customer", "plebeian")
	state = _main.state
	_run_until(0, 10)
	var town: TownLife = _main.town
	var syrus: Person = _main.npc_nodes["syrus"]
	_main.player.position = town.queue_slot(3) + Vector2(20, 0)
	town.join_queue(_main.npc_nodes["livia"])
	town.join_queue(_main.npc_nodes["decimus"])
	_main._talk(syrus)
	_expect(_main.dialogue._text_label.text.contains("Wait your turn"), "with people in line, the player is told to wait their turn")
	_main.dialogue.close()
	for i in 20:
		_main._process(0.05)  # the two walk to their places in line
	_main.player.position = town.queue_slot(2) + Vector2(10, 6)
	_main._update_nearby()
	_expect(_main.hud._prompt.text.contains("Join the bread line"), "standing by the back of the line, the prompt offers to join: %s" % _main.hud._prompt.text)
	var e_key := InputEventKey.new()
	e_key.keycode = KEY_E
	e_key.pressed = true
	_main._unhandled_input(e_key)
	_expect(town.place_in_queue(_main.player) == 2, "the player joins at the back (3rd)")
	var waited := 0
	while town.place_in_queue(_main.player) != 0 and waited < 2000:
		_main._process(0.1)
		waited += 1
	_expect(town.place_in_queue(_main.player) == 0 and town.queue.size() == 1, "the line moves up until it is the player's turn (%.1f real seconds)" % (waited * 0.1))
	for i in 5:
		_main._process(0.1)
	_expect(_main.player.position.distance_to(town.queue_slot(0)) < 3.0, "the player shuffled forward to the counter")
	_expect(_main.dialogue.is_open and _main.dialogue._name_label.text == "Syrus", "at the front, the conversation with Syrus opens by itself")
	var buy_offered := false
	for b in _main.dialogue._options.get_children():
		if b.text.begins_with("Buy a loaf"):
			buy_offered = true
	_expect(buy_offered, "with a Buy button ready")
	var m_before := state.clock.minutes
	for i in 20:
		_main._process(0.5)
	_expect(state.clock.minutes == m_before and town.place_in_queue(_main.player) == 0, "time stands still while deciding, so nobody takes the place")
	var money_line := state.player.money
	_main._buy_bread(town.server())
	_expect(state.player.money == money_line - state.bread_price and town.place_in_queue(_main.player) == -1, "the player buys a loaf and leaves the line")
	_main.dialogue.close()
	_main._join_bread_line()
	for i in 5:
		_main._process(0.1)
	_main.dialogue.close()  # choose Leave without buying
	for i in 200:
		_main._process(0.1)
	_expect(not _main.dialogue.is_open, "after choosing Leave, the conversation does not keep reopening")
	_expect(town.place_in_queue(_main.player) == -1, "dawdle at the front too long and the next customer is called")

	print("Fetching bread when out of it")
	_main.dialogue.close()
	_run_until(state.clock.day_index(), 16)
	_main.town.force_everyone("")
	var livia_p: Person = _main.npc_nodes["livia"]
	var livia_c: Character = livia_p.record
	if state.bread_stock < 5:
		state.bread_stock = 5  # test setup: bread on the counter
	livia_c.loaves = 0
	var fetched := false
	var went := false
	var start_min := state.clock.minutes
	while state.clock.minutes - start_min < 120.0 and not fetched:
		_main._process(0.5)
		went = went or _main.town._doing["livia"].get("errand", false)
		fetched = livia_c.loaves > 0
	_expect(went and fetched, "Livia, free and out of bread, fetches some from the counter (activity: %s)" % _main.town.activity_of("livia"))
	for i in 40:
		_main._process(0.5)
	_expect(not _main.town._doing["livia"].get("errand", false) and _main.town.place_in_queue(livia_p) == -1, "then goes back to what she was doing (%s)" % _main.town.activity_of("livia"))

	print("Dev tools: bake fresh bread")
	var counter_before := state.bread_stock
	var bakery_before := state.bread_in_bakery
	var dev_price_before := state.bread_price
	var baker_money_before := Economy.baker_record(state).money
	_main.dev_tools._bake_and_deliver()
	_expect(state.bread_stock > counter_before + 10, "adds a day's bread on top of the counter (%d -> %d)" % [counter_before, state.bread_stock])
	_expect(state.bread_in_bakery == bakery_before and state.bread_price == dev_price_before and Economy.baker_record(state).money == baker_money_before, "and leaves the bakery, the price and the baker's money alone")

	print("Dev tools: everyone does the same thing")
	_main.town.force_everyone("home")
	_run_until(state.clock.day_index() + 1, 9)
	var away: Array = []
	for id: String in _main.npc_nodes:
		var p: Person = _main.npc_nodes[id]
		if p.inside != p.record.home:
			away.append(id)
	_expect(away.is_empty(), "Go home: everyone is at home, even at 9 in the morning (not home: %s)" % ", ".join(away))
	_main.town.force_everyone("work")
	for i in 120:
		_main._process(0.5)
	_expect(_main.town.activity_of("spurius") == "work" and _main.town._doing["spurius"]["hired"], "Work: even the day labourer is hired")
	_expect(_main.town.activity_of("marcus_cornelius") == "home", "Work: people without a job go home")
	var line_before: int = _main.town.longest_queue
	_main.town.longest_queue = 0
	if state.bread_stock < 20:
		state.bread_stock = 20  # test setup
	_main.town.force_everyone("buy_bread")
	for i in 300:
		_main._process(0.5)
	_expect(_main.town.longest_queue >= 3, "Buy bread: a line forms (%d people)" % _main.town.longest_queue)
	_expect(_main.town.server() != null, "Buy bread: Syrus stays behind the counter")
	_expect(state.bread_stock < 20, "Buy bread: the line is actually served (%d of 20 loaves left)" % state.bread_stock)
	_main.town.longest_queue = maxi(line_before, _main.town.longest_queue)
	_main.town.force_everyone("downtime")
	for i in 200:
		_main._process(0.5)
	_expect(_main.town.activity_of("titus_baker") == "wander" and _main.town.activity_of("livia") == "wander", "Downtime: everyone spends time at the Forum")
	_main.town.force_everyone("")
	_main._process(0.5)
	var still_forced: Array = []
	for id: String in _main.npc_nodes:
		if String(_main.town._doing[id]["key"]).begins_with("forced"):
			still_forced.append(id)
	_expect(still_forced.is_empty(), "Normal routines: everyone is back on their own routine")

	print("Patron and client")
	_main._on_start_requested("Client", "poor_citizen")
	state = _main.state
	_run_until(0, 8)
	var marcus: Person = _main.npc_nodes["marcus_cornelius"]
	_expect(_main.town.is_receiving("marcus_cornelius"), "in the morning Marcus Cornelius receives callers")
	_main.player.position = marcus.position + Vector2(0, 24)
	_main._talk(marcus)
	_expect(_main.dialogue._name_label.text == "Marcus Cornelius", "during the reception, his attendants let a poor citizen through")
	var labels: Array = []
	for b in _main.dialogue._options.get_children():
		labels.append(b.text)
	_expect(labels.has(Content.dialogue["patronage"]["offer"]), "the player can offer himself as a client")
	_main.dialogue.close()
	var standing_before := state.player.standing
	_main._become_client(marcus)
	_expect(state.player.patron == "marcus_cornelius" and state.player.standing == standing_before + 10, "now a client: standing %d -> %d" % [standing_before, state.player.standing])
	_expect(_main._status_text().contains("client of Marcus Cornelius"), "the status panel shows the patron")
	var money_now := state.player.money
	_main._salutatio(marcus)
	_expect(state.player.last_salutatio_day == 0 and state.player.money >= money_now, "the morning greeting is done (money %s -> %s)" % [Money.text(money_now), Money.text(state.player.money)])
	_main._talk(marcus)
	_expect(_main.dialogue._text_label.text.contains(Content.dialogue["patronage"]["already_greeted"]), "only one greeting a day")
	_main.dialogue.close()
	var livia: Character = state.npcs["livia"]
	Memory.add(livia, {"incident": "theft_x", "event": "theft", "by": "player", "victim": "titus_baker", "day": 0, "how": "saw", "paid": false})
	_expect(Memory.opinion_of_player(state, livia) == -20, "a client's theft weighs half as much on lesser people (opinion %d)" % Memory.opinion_of_player(state, livia))
	Memory.share(livia, state.npcs["marcus_cornelius"], 1.0)
	_main._process(0.5)
	_expect(state.player.patron == "" and state.player.standing < standing_before, "when the patron hears of the theft, the link breaks (standing %d)" % state.player.standing)
	_expect(Memory.opinion_of_player(state, livia) == -40, "and the protection is gone")
	_main._talk(marcus)
	_expect(_main.dialogue._text_label.text.contains(Content.dialogue["patronage"]["refuse_thief"]), "he won't take the player back")
	_main.dialogue.close()

	print("Laws")
	_main._on_start_requested("Senator", "patrician")
	state = _main.state
	_expect(Laws.why_cannot_propose(state) == "", "a patrician may propose a law")
	var monopoly: Dictionary = Content.laws["laws"][0]
	var price_before := state.bread_price
	var stock_before := state.bread_baked
	_main._enact_law(monopoly)
	_expect(state.bread_price > price_before and state.bread_baked < stock_before,
		"Grain Monopoly: bread %s -> %s, today's bread %d -> %d loaves" % [Money.text(price_before), Money.text(state.bread_price), stock_before, state.bread_baked])
	_expect(state.unrest == 15 and state.player.money == 14400, "Grain Monopoly: unrest 15, +4,800 asses")
	_expect(state.measures.size() == 1 and int(state.measures[0]["days_left"]) == 10, "the monopoly lasts 10 days")
	_expect(state.flags.has("profiteer") and _main.town.protesters().is_empty(), "the player is a profiteer; nobody is angry enough to protest yet")
	var knew_at_once: Array = []
	for c: Character in state.npcs.values():
		if not Memory.latest_law_by(c, "player").is_empty():
			knew_at_once.append(c.name)
	_expect(knew_at_once.has("Marcus Cornelius") and knew_at_once.size() < state.npcs.size(), "the nobles and people at the Forum hear of it at once (%s)" % ", ".join(knew_at_once))
	_expect(Memory.opinion_of_player(state, state.npcs["marcus_cornelius"]) == 0, "the nobles don't hold it against the player")
	_expect(Laws.why_cannot_propose(state) != "", "can't propose again straight away")
	var sold_out_days := 0
	var first_avg := -1
	var avg := 0
	var stores_after := 0
	var worst := 0
	var unrest_by_day: Array = []
	for d in range(1, 5):
		_run_until(d, 17)
		var starving := 0
		var total_hunger := 0.0
		stores_after = 0
		for c: Character in state.npcs.values():
			total_hunger += c.hunger
			stores_after += c.loaves
			if c.hunger >= 80.0:
				starving += 1
		worst = maxi(worst, starving)
		if state.bread_stock == 0:
			sold_out_days += 1
		avg = int(total_hunger / state.npcs.size())
		if first_avg < 0:
			first_avg = avg
		var knowing := 0
		for c: Character in state.npcs.values():
			if not Memory.latest_law_by(c, "player").is_empty():
				knowing += 1
		unrest_by_day.append(state.unrest)
		print("    monopoly day %d, evening: baked %d at %s, %d left, loaves kept at home %d, average hunger %d, %d starving, unrest %d, %d know who did it, %d protesting" % [d, state.bread_baked, Money.text(state.bread_price), state.bread_stock, stores_after, int(total_hunger / state.npcs.size()), starving, state.unrest, knowing, _main.town.protesters().size()])
	_expect(sold_out_days >= 3, "under the monopoly, bread is sold out most evenings (%d of 4 days)" % sold_out_days)
	_expect(avg > first_avg, "and people get hungrier day by day (average hunger %d -> %d)" % [first_avg, avg])
	_main.dialogue.close()

	print("Blame for the law")
	_expect(int(unrest_by_day[-1]) > int(unrest_by_day[0]), "unrest rises as people go hungry (by evening: %s)" % str(unrest_by_day))
	_expect(state.flags.has("profiteer"), "the player is still blamed while the law lasts")
	var know_all := 0
	var commoners := 0
	for c: Character in state.npcs.values():
		if c.role != "noble":
			commoners += 1
			if not Memory.latest_law_by(c, "player").is_empty():
				know_all += 1
	_expect(know_all >= commoners - 2, "by day 4 the news has spread (%d of %d commoners know)" % [know_all, commoners])
	var spurius_c: Character = state.npcs["spurius"]
	spurius_c.memories.clear()
	Memory.add(spurius_c, {"incident": "law_test", "event": "law", "law": "grain_monopoly", "by": "player", "victim": "", "day": state.clock.day_index(), "how": "told", "paid": false})
	spurius_c.hunger = 30.0
	var fed_opinion := Memory.opinion_of_player(state, spurius_c)
	spurius_c.hunger = 70.0
	var hungry_opinion := Memory.opinion_of_player(state, spurius_c)
	_expect(fed_opinion == -15 and hungry_opinion == -45, "a fed man holds it against you a little (%d), a hungry one a lot (%d)" % [fed_opinion, hungry_opinion])
	_main._talk(_main.npc_nodes["spurius"])
	_expect(_main.dialogue._text_label.text.contains("haven't eaten properly"), "and says so")
	_main.dialogue.close()
	var syrus_c: Character = state.npcs["syrus"]
	syrus_c.memories.clear()
	Memory.add(syrus_c, {"incident": "law_test2", "event": "law", "law": "grain_monopoly", "by": "player", "victim": "", "day": state.clock.day_index(), "how": "told", "paid": false})
	syrus_c.hunger = 70.0
	_main._talk(_main.npc_nodes["syrus"])
	_expect(_main.dialogue._text_label.text.contains(Content.dialogue["theft"]["refuse_trade"]), "a hungry seller who blames you won't sell you bread")
	_main.dialogue.close()
	syrus_c.hunger = 20.0
	var titus_c: Character = state.npcs["titus_baker"]
	titus_c.hunger = 20.0
	titus_c.memories.clear()
	Memory.add(titus_c, {"incident": "law_test3", "event": "law", "law": "grain_monopoly", "by": "player", "victim": "", "day": state.clock.day_index(), "how": "told", "paid": false})
	_expect(Memory.opinion_of_player(state, titus_c) == -30, "the baker, short of grain, blames you more (%d)" % Memory.opinion_of_player(state, titus_c))

	print("Hungry people protest, and those who blame you follow you")
	var spurius_p: Person = _main.npc_nodes["spurius"]
	var protest_start := state.clock.minutes
	while not _main.town.is_protesting("spurius") and state.clock.minutes - protest_start < 60.0:
		spurius_c.hunger = 70.0
		spurius_c.loaves = 0
		state.bread_stock = 0
		_main._process(0.5)
	_expect(_main.town.is_protesting("spurius") and spurius_p.angry, "Spurius, hungry and free with no bread to be had, protests at the Forum (%s)" % _main.town.activity_of("spurius"))
	for i in 200:
		if not spurius_p.is_travelling():
			break
		_main._process(0.5)
	# Test setup: send away anyone already following, so Spurius has room.
	for p: Person in _main.town.protesters():
		if p != spurius_p:
			p.follow = null
			_main._follow_rest[p.record.id] = state.clock.minutes + 9999.0
	_main._process(0.1)
	_main.player.position = spurius_p.position + Vector2(40, 0)
	_main.hud._toast.text = ""
	for i in 10:
		_main._process(0.1)
	_expect(_main._followers.has(spurius_p) and spurius_p.follow == _main.player, "he blames the player, so when he sees them he follows (%d following)" % _main._followers.size())
	var shouted := false
	var start_pos: Vector2 = spurius_p.position
	for i in 150:
		_main.player.position += Vector2(0.6, 0)
		_main._process(0.1)
		shouted = shouted or _main.hud._toast.text.begins_with("Spurius:")
	_expect(shouted, "and shouts at them by name")
	_expect(spurius_p.position.distance_to(start_pos) > 40.0 and spurius_p.position.distance_to(_main.player.position) < 80.0, "keeping close as they walk")
	_main.player.position += Vector2(0, 400)
	for i in 5:
		_main._process(0.1)
	_expect(not _main._followers.has(spurius_p), "walking well away shakes him off")
	for i in 20:
		_main.player.position = spurius_p.position + Vector2(30, 0)
		_main._process(0.1)
	_expect(not _main._followers.has(spurius_p), "and he doesn't start again straight away")
	spurius_c.loaves = 2
	for i in 60:
		_main._process(0.5)
	_expect(not _main.town.is_protesting("spurius") and not spurius_p.angry, "once he has bread he stops protesting (%s)" % _main.town.activity_of("spurius"))

	print("Unrest calms once people eat")
	state.measures.clear()
	for c: Character in state.npcs.values():
		c.hunger = 10.0
		c.loaves = 2
	var calm_before := state.unrest
	Economy.new_day(state)
	_main._refresh_crowds()
	_expect(state.unrest < calm_before, "with the law over and everyone fed, unrest falls (%d -> %d)" % [calm_before, state.unrest])

	print("The Grain Dole is remembered kindly")
	var livia_d: Character = state.npcs["livia"]
	livia_d.memories.clear()
	var livia_tier_before: int = _main._reaction_tier(_main.npc_nodes["livia"])
	Memory.add(livia_d, {"incident": "law_dole", "event": "law", "law": "grain_dole", "by": "player", "victim": "", "day": state.clock.day_index(), "how": "told", "paid": false})
	_expect(Memory.opinion_of_player(state, livia_d) == 15, "people who know you got them cheap grain like you (%d)" % Memory.opinion_of_player(state, livia_d))
	_expect(_main._reaction_tier(_main.npc_nodes["livia"]) >= mini(livia_tier_before + 1, 2), "and greet you more warmly")
	_main._talk(_main.npc_nodes["livia"])
	_expect(_main.dialogue._text_label.text.contains("cheap grain"), "and say so")
	_main.dialogue.close()

	print("Everything fits on screen")
	get_tree().root.size = Vector2i(1152, 648)  # the usual window size
	await get_tree().process_frame

	print("Zoom")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	for i in 30:
		_main._unhandled_input(wheel)
	var view: Vector2 = _main.get_viewport().get_visible_rect().size
	var seen: Vector2 = view / _main.camera.zoom
	_expect(_main.camera.zoom.x < 1.0 and seen.x <= _main.city_map.world_size.x + 1.0 and seen.y <= _main.city_map.world_size.y + 1.0, "the mouse wheel zooms out until the map fills the window (zoom %.2f, seeing %s of %s)" % [_main.camera.zoom.x, seen.round(), _main.city_map.world_size])
	var plus := InputEventKey.new()
	plus.keycode = KEY_EQUAL
	plus.pressed = true
	for i in 30:
		_main._unhandled_input(plus)
	_expect(is_equal_approx(_main.camera.zoom.x, float(Content.settings["zoom"]["closest"])), "+ zooms in, up to the closest view (zoom %.2f)" % _main.camera.zoom.x)
	var zero := InputEventKey.new()
	zero.keycode = KEY_0
	zero.pressed = true
	_main._unhandled_input(zero)
	_expect(is_equal_approx(_main.camera.zoom.x, 2.0), "0 goes back to the normal view")

	var screen := _main.get_viewport().get_visible_rect()
	_main._open_game_menu()
	await get_tree().process_frame
	var menu_rect: Rect2 = _main.dialogue.get_global_rect()
	_expect(screen.encloses(menu_rect), "the Esc menu fits on screen (menu %s, screen %s)" % [menu_rect, screen.size])
	_main.dialogue.close()
	_main.dev_tools.visible = true
	_main.dev_tools._show_report()
	_main.dev_tools._process(0.0)
	await get_tree().process_frame
	var dev_rect: Rect2 = _main.dev_tools.get_global_rect()
	_expect(screen.encloses(dev_rect), "the dev tools panel fits on screen (panel %s, screen %s)" % [dev_rect, screen.size])
	_main.dev_tools.visible = false
	_main._update_nearby()
	await get_tree().process_frame
	var prompt_rect: Rect2 = _main.hud._prompt.get_global_rect()
	var status_rect: Rect2 = _main.hud._status.get_global_rect()
	_expect(screen.encloses(prompt_rect) and screen.encloses(status_rect), "the status block and hint line fit on screen (status %s, hint %s)" % [status_rect, prompt_rect])

	print("Save and load")
	_main._open_game_menu()
	_expect(_main.dialogue.is_open, "Esc opens the game menu (time stops)")
	_main.dialogue.close()
	_main.player.position = Vector2(777, 755)
	state.player.patron = "marcus_cornelius"
	Memory.add(state.npcs["livia"], {"incident": "theft_1", "event": "theft", "by": "player", "victim": "titus_baker", "day": 0, "how": "saw", "paid": false})
	var saved := state.to_dict()
	_main._save_game()
	_expect(SaveSystem.has_save(), "a save file exists")
	_main._on_start_requested("Someone Else", "plebeian")
	_main._load_game()
	var loaded: GameState = _main.state
	_expect(loaded != state, "a fresh state was loaded")
	_expect(JSON.stringify(loaded.to_dict()) == JSON.stringify(saved), "loaded game matches the saved one exactly")
	_expect(_main.player.position.is_equal_approx(Vector2(777, 755)), "player is back where they stood")
	_expect(_main.creator.visible == false, "the game is showing, not the creator")

	print("Start a new life from the menu")
	_main._return_to_creator()
	_expect(_main.state == null and _main.creator.visible, "back on the opening screen")
	_expect(_main.people_layer.get_child_count() == 0, "the old game's people are gone")
	_main._on_start_requested("Second Life", "plebeian")
	_expect(_main.state.player.name == "Second Life" and _main.state.clock.day_index() == 0, "a fresh life starts on day 1")
	_main._return_to_creator()
	_main._load_game()
	_expect(_main.state != null and _main.state.player.name == "Senator", "the saved game can still be loaded from the opening screen")
