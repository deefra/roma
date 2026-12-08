class_name DevTools
extends PanelContainer
## A panel of shortcuts for playtesting: speed time up, skip ahead, jump
## around the map, change the player's money and hunger, reset the city and
## see who knows what. Toggle it with the ` key (left of 1), or from the Esc
## menu. Turn it off for real players with "dev_tools": false in
## data/settings.json.
##
## Unlike the conversation box, this panel does not stop time, so you can
## watch the town while you use it.

var _main: Main
var _info: Label
var _report: Label
## What data/work_events.json says the road-event chance is, kept so the dev
## tools can put it back after forcing events.
var _normal_event_chance := float(Content.work_events["chance_per_crate"])


func _init(main: Main) -> void:
	_main = main


func _ready() -> void:
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_left = -320.0
	offset_right = -8.0
	offset_top = 8.0
	offset_bottom = -8.0
	# If anything inside needs more width, grow to the left, not off screen.
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	visible = false
	var solid := StyleBoxFlat.new()
	solid.bg_color = Color("#1c1a18")
	solid.set_content_margin_all(8.0)
	add_theme_stylebox_override("panel", solid)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)

	var title := Label.new()
	title.text = "Dev tools   [ ` ] to hide"
	title.add_theme_color_override("font_color", Color("#ffd24a"))
	box.add_child(title)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(280, 0)
	_info.add_theme_font_size_override("font_size", 13)
	box.add_child(_info)

	_buttons(box, 1, [["Ledger screen: stocks, money, log (F1)", func() -> void: _main.dev_screen.toggle()]])

	_section(box, "Time speed")
	_buttons(box, 4, [
		["x1", func() -> void: _main.time_speed = 1.0],
		["x5", func() -> void: _main.time_speed = 5.0],
		["x20", func() -> void: _main.time_speed = 20.0],
		["x60", func() -> void: _main.time_speed = 60.0],
	])

	_section(box, "Skip ahead (the town keeps living)")
	_buttons(box, 3, [
		["+1 hour", func() -> void: _main.skip_time(60.0, "Skipping")],
		["+1 day", func() -> void: _main.skip_time(GameClock.MINUTES_PER_DAY, "Skipping")],
		["to 6 (dawn)", func() -> void: _main.skip_to_hour(6, "Skipping")],
		["to 9", func() -> void: _main.skip_to_hour(9, "Skipping")],
		["to 15", func() -> void: _main.skip_to_hour(15, "Skipping")],
		["to 20", func() -> void: _main.skip_to_hour(20, "Skipping")],
	])

	_section(box, "Go to a place")
	var places: Array = []
	for b: Dictionary in Content.map["buildings"]:
		places.append([String(b["id"]).capitalize(), _go_to_door.bind(b["id"])])
	for p: Dictionary in Content.map.get("places", []):
		places.append([String(p["id"]).capitalize(), _go_to_point.bind(Content.to_vec2(p["center"]))])
	_buttons(box, 2, places)

	_section(box, "Go to a person")
	var people: Array = []
	for entry: Dictionary in Content.people:
		people.append([entry["name"], _go_to_person.bind(entry["id"])])
	_buttons(box, 2, people)

	_section(box, "Everyone (overrides routines)")
	_buttons(box, 2, [
		["Buy bread", func() -> void: _main.town.routines.force_everyone("buy_bread")],
		["Work", func() -> void: _main.town.routines.force_everyone("work")],
		["Downtime (Forum)", func() -> void: _main.town.routines.force_everyone("downtime")],
		["Go home", func() -> void: _main.town.routines.force_everyone("home")],
		["Normal routines", func() -> void: _main.town.routines.force_everyone("")],
	])

	_section(box, "Player")
	_buttons(box, 2, [
		["+100 asses", func() -> void: _player().money += Money.of(100)],
		["Lose all money", func() -> void: _player().money = 0],
		["Not hungry", func() -> void: _player().hunger = 0.0],
		["Very hungry (90)", func() -> void: _player().hunger = 90.0],
		["Standing +10", func() -> void: _player().standing = mini(100, _player().standing + 10)],
		["Standing -10", func() -> void: _player().standing = maxi(0, _player().standing - 10)],
		["Favour +10", func() -> void: _player().popularity = mini(100, _player().popularity + 10)],
		["Leave patron", func() -> void: _player().patron = ""],
		["Great men notice you", func() -> void:
			for g in Patronage.great_men(_main.state):
				Patronage.add_acquaintance(_main.state, g.id, float(Content.society["acquaintance"]["noticed_at"]))],
		["Great men forget you", func() -> void: _player().acquaintance.clear()],
		["+3 loaves carried", func() -> void: _player().loaves += 3],
		["Bag: fishing gear and fish", func() -> void:
			Inventory.add(_player(), "item:line_and_hook")
			Inventory.add(_player(), "item:bait", 10)
			Inventory.add(_player(), "good:fish", 2)],
		["Nearest asks: a loaf", _nearest_asks.bind("loaf")],
		["Nearest asks: coins", _nearest_asks.bind("coins")],
		["Nearest asks: a hand", _nearest_asks.bind("hand")],
		["Go gambling (men to the corner)", _go_gambling],
	])

	_section(box, "Work (crates)")
	var work_buttons: Array = [
		["Shift by hand (first merchant)", _start_shift_by_hand],
		["Employers' trust +20", _change_trust.bind(20.0)],
		["Employers' trust -20", _change_trust.bind(-20.0)],
		["Employers' trust to the start", func() -> void: _main.state.player.trust.clear()],
		["Road events always (100%)", func() -> void: Content.work_events["chance_per_crate"] = 1.0],
		["Road events normal", func() -> void: Content.work_events["chance_per_crate"] = _normal_event_chance],
	]
	for id: String in Content.work_events["events"]:
		work_buttons.append(["Event now: " + String(id).replace("_", " "), _force_event.bind(id)])
	_buttons(box, 2, work_buttons)

	_section(box, "Economy (stalls and wholesale)")
	var economy_buttons: Array = [
		["A great man gives a dinner today", func() -> void:
			for host in Dinners.hosts(_main.state):
				if not Dinners.plan(_main.state, host, _main.state.clock.day_index()).is_empty():
					_main.hud.toast("%s gives a dinner today (shopping until hour %d)." % [host.name, int(Content.dinners["shop_until_hour"])], 4.0)
					return],
		["Restock the stalls", func() -> void:
			Market.new_day(_main.state)
			_main.hud.toast("The stalls are stocked as at dawn.", 2.5)],
		["Empty the stalls", func() -> void:
			for id in Market.traded():
				_main.state.goods[id].stock = 0],
		["Everything scarce", _set_supply.bind(1)],
		["Everything plentiful", _set_supply.bind(40)],
		["Prices back to normal", func() -> void: Market.new_day(_main.state)],
		["Keepers +100 asses", func() -> void:
			for id in Market.traded():
				Market.keeper_record(_main.state, id).money += Money.of(100)],
		["Keepers have 0 asses", func() -> void:
			for id in Market.traded():
				Market.keeper_record(_main.state, id).money = 0],
		["Run a round of buying", func() -> void: _main.town.stalls.buy_round_now()],
	]
	for id in Market.lots():
		economy_buttons.append(["Give a lot of " + String(Content.goods[id]["name"]), _give_lot.bind(id)])
	economy_buttons.append(["Own all the stalls", func() -> void:
		for id in Market.traded():
			if not Ownership.owns(_main.state, id):
				_player().owned_stalls[id] = 0])
	economy_buttons.append(["Tills +50 asses", func() -> void:
		for id: String in _player().owned_stalls:
			_player().owned_stalls[id] = int(_player().owned_stalls[id]) + Money.of(50)])
	economy_buttons.append(["Your debts: overdue past grace", func() -> void:
		for dbt: Dictionary in _player().debts:
			dbt["due_day"] = _main.state.clock.day_index() - int(Content.economy["loans"]["grace_days"])
		_main.hud.toast("Your debts fall overdue at midnight.", 3.0)])
	economy_buttons.append(["Debts fall due now", func() -> void:
		for e: Dictionary in _player().ledger:
			e["due_day"] = _main.state.clock.day_index()
		Credit.new_day(_main.state)])
	economy_buttons.append(["Drop what you carry", func() -> void: _player().carried.clear()])
	_buttons(box, 2, economy_buttons)

	_section(box, "Grain")
	_buttons(box, 2, [
		["Grain boat now", _boat_now],
		["Empty the grain store", _set_grain.bind(0.0)],
		["Grain store nearly empty", _set_grain.bind(5.0)],
		["Grain store full", _set_grain.bind(120.0)],
		["Baker buys grain now", func() -> void:
			for b: BusinessState in _main.state.businesses.values():
				if Production.restock(_main.state, b) == Production.Restock.NOTHING:
					_main.hud.toast("No grain to be had, or no money for it.", 2.5)],
		["Bake as at dawn", func() -> void:
			Production.new_day(_main.state)
			_main.hud.toast("The bakery bakes again from its shelves.", 2.5)],
	])

	_section(box, "City")
	_buttons(box, 2, [
		["Bake fresh bread", _bake_and_deliver],
		["End law effects", func() -> void:
			_main.state.measures.clear()
			Production.reprice(_main.state)
			_bake_and_deliver()],
		["Unrest to 0", func() -> void:
			_main.state.unrest = 0
			_main.state.flags.erase("profiteer")
			_main.refresh_crowds()],
		["Allow a new law now", func() -> void: _main.state.law_cooldown_days = 0],
		["Feed everyone", func() -> void:
			for c: Character in _main.state.npcs.values():
				c.hunger = 0.0],
		["Toggle info (I)", func() -> void: Person.show_info = not Person.show_info],
	])

	_section(box, "Memories")
	_buttons(box, 1, [
		["Who knows what?", _show_report],
		["Everyone forgets the player's crimes", func() -> void:
			for c: Character in _main.state.npcs.values():
				c.memories = c.memories.filter(func(m: Dictionary) -> bool: return m["by"] != "player")
			_show_report()],
		["Everyone hears the player stole bread", _everyone_hears],
	])
	_report = Label.new()
	_report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_report.custom_minimum_size = Vector2(280, 0)
	_report.add_theme_font_size_override("font_size", 12)
	box.add_child(_report)


func _process(_delta: float) -> void:
	if not visible or _main.state == null:
		return
	var s: GameState = _main.state
	_info.text = "%s, hour %d   speed x%d\nBread %s: %d on counter, %d in bakery   unrest %d" % [
		s.clock.date_text(), s.clock.hour(), int(_main.time_speed),
		Money.text(s.bread().price), s.bread().stock, s.bread().in_store, s.unrest]
	for b: BusinessState in s.businesses.values():
		for good: String in Shipments.dealt(b):
			_info.text += "\nGrain %s: %d in store, %d at the quay, days to the next boat: %d" % [Money.text(b.goods[good].price), int(Shipments.stored(b, good)), int(Shipments.afloat(b, good)), Shipments.days_to_boat(s, b, good)]
	for id in Market.traded():
		var g := s.goods[id]
		var keeper := Market.keeper_record(s, id)
		_info.text += "
%s %s: %d of %d left, keeper has %s%s" % [String(Content.goods[id]["name"]).capitalize(), Money.text(g.price), g.stock, g.made, Money.text(keeper.money if keeper != null else 0), ("" if _main.town.stalls.is_open(id) else " (closed)") + (" (short)" if g.is_short() else "")]
	if _main.town.routines.forced != "":
		_info.text += "\nEveryone forced: %s (press Normal routines to undo)" % _main.town.routines.forced

## Puts an extra day's worth of fresh bread on the counter, on top of what is
## there. The bread in the bakery, today's deliveries, the price and the
## baker's money stay as they are.
func _bake_and_deliver() -> void:
	var s: GameState = _main.state
	var n := roundi(Economy.expected_demand(s) * float(Content.goods["bread"]["demand"]["supply_ratio"]))
	s.bread().stock += n
	_main.hud.toast("%d fresh loaves on the counter (%d now)." % [n, s.bread().stock], 3.0)


func _boat_now() -> void:
	for b: BusinessState in _main.state.businesses.values():
		for good: String in Shipments.dealt(b):
			if Shipments.arrive(_main.state, b, good):
				_main.hud.toast(Content.say("grain.boat_in"), 2.5)
			else:
				_main.hud.toast("No boat: the store is full, or the dealer has no money.", 3.0)


func _set_grain(amount: float) -> void:
	for b: BusinessState in _main.state.businesses.values():
		for good: String in Shipments.dealt(b):
			b.inputs[good] = amount
			Shipments.reprice(_main.state, b, good)


## Sets how much of each stalled good was brought in today, and prices it again.
func _set_supply(units: int) -> void:
	for id in Market.traded():
		var g: GoodState = _main.state.goods[id]
		g.wanted = units
		g.made = units
		g.stock = units
	Market.reprice_all(_main.state)


## Puts a whole lot of a good in the player's arms, free.
func _give_lot(good: String) -> void:
	var lot: Dictionary = Content.goods[good]["lot"]
	_player().carried[good] = int(_player().carried.get(good, 0)) + int(lot["units"])


func _player() -> Character:
	return _main.state.player


func _section(box: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("#c8b88a"))
	l.add_theme_font_size_override("font_size", 13)
	box.add_child(l)


## Adds buttons in a grid. items: [[label, function], ...]. The buttons never
## take keyboard focus, so WASD and E keep working while the panel is open.
func _buttons(box: VBoxContainer, columns: int, items: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = columns
	box.add_child(grid)
	for item: Array in items:
		var b := Button.new()
		b.text = item[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 12)
		var action: Callable = item[1]
		b.pressed.connect(func() -> void:
			if _main.state != null:
				action.call())
		grid.add_child(b)


func _go_to_point(pos: Vector2) -> void:
	_main.player.position = pos
	_main.camera.reset_smoothing()


func _go_to_door(building_id: String) -> void:
	_go_to_point(_main.city_map.door_of(building_id))


func _go_to_person(id: String) -> void:
	var p: Person = _main.npc_nodes[id]
	if p.inside != "":
		_go_to_door(p.inside)
		_main.hud.toast("%s is inside (%s)." % [p.record.name, p.inside], 3.0)
	else:
		_go_to_point(p.position + Vector2(0, 24))


## Starts a shift by hand with the first merchant and puts the player at his post.
func _start_shift_by_hand() -> void:
	var town: TownLife = _main.town
	if town.player_work.active:
		_main.hud.toast("A shift is already on.", 2.5)
		return
	for id: String in _main.npc_nodes:
		var p: Person = _main.npc_nodes[id]
		if p.record.role == "merchant":
			_main.player.position = town.work.work_spot(p.record)
			# A dev shift ignores the one-a-day limit and slack days.
			_main.state.player.last_shift_day = -1
			_main.state.flags["always_work"] = true
			_main.conversations.work.work_by_hand(p)
			_main.state.flags.erase("always_work")
			return


func _change_trust(amount: float) -> void:
	for c: Character in _main.state.npcs.values():
		if c.role == "merchant":
			Employment.add_trust(_main.state, c.id, amount)


## Shows a road event now. It needs a shift by hand with a crate in your arms.
func _force_event(id: String) -> void:
	var work: PlayerWork = _main.town.player_work
	if not work.by_hand or not _main.player.carrying:
		_main.hud.toast("Start a shift by hand and pick up a crate first.", 3.0)
		return
	var dest := work.dest
	if Content.work_events["events"][id].get("needs", "") == "great_house" and _main.town.work_events.master_of(dest) == null:
		dest = Patronage.great_men(_main.state)[0].home  # as if the crate were bound for a great house
	_main.town.work_events.fire(id, _main.player, dest, work.employer())


## Brings the men to the gaming corner now, with coin to play, and the player.
func _go_gambling() -> void:
	var corner := _main.town.corner
	corner.gather_now = true
	for c: Character in _main.state.npcs.values():
		if Knucklebones.would_play(c):
			c.money = maxi(c.money, Money.of(300))
			var p: Person = _main.npc_nodes[c.id]
			p.come_out()
			p.position = corner.spot() + Vector2(0, -40)
	_player().money = maxi(_player().money, Money.of(20))
	_go_to_point(corner.spot() + Vector2(0, 36))
	_main.hud.toast("The men are gathering at the corner. Talk to one of them.", 4.0)


## Makes the nearest free named person call out for this kind of favour
## ("loaf", "coins" or "hand"), whatever they actually need.
func _nearest_asks(kind: String) -> void:
	var best: Person = null
	var best_d := INF
	for id: String in _main.npc_nodes:
		var p: Person = _main.npc_nodes[id]
		var c := p.record
		if c.status != "free" or c.role == "noble" or p.inside != "" or _main.town.asks.open.has(id):
			continue
		var d: float = _main.player.position.distance_to(p.position)
		if d < best_d:
			best_d = d
			best = p
	if best == null:
		_main.hud.toast("Nobody is outside to ask.", 2.5)
		return
	_main.town.asks.start(best, kind)


func _everyone_hears() -> void:
	var s: GameState = _main.state
	s.incident_counter += 1
	var baker := Economy.baker_record(s)
	for c: Character in s.npcs.values():
		Memory.add(c, Memory.make("theft_%d" % s.incident_counter, "theft", "player", baker.id if baker != null else "", s.clock.day_index(), "told"))
	_show_report()


## Lists every named person, what they think of the player and why.
func _show_report() -> void:
	var s: GameState = _main.state
	var lines: Array = []
	for id: String in _main.npc_nodes:
		var c: Character = s.npcs[id]
		var known: Array = []
		for m: Dictionary in c.memories:
			known.append("%s %s (day %d)%s" % [m["how"], m["incident"], int(m["day"]) + 1, ", paid" if m.get("paid", false) else ""])
		lines.append("%s: opinion %d, %s%s" % [c.name, Memory.opinion_of_player(s, c), _main.town.activity_of(id),
			"" if known.is_empty() else "\n    " + "; ".join(known)])
	_report.text = "\n".join(lines)
