class_name Asks
extends RefCounted
## People calling out to the player for a favour (GAME_DESIGN.md 8.2 part 1,
## society.json, favours). Part of TownLife.
##
## Someone of about the player's standing, who has a real need and doesn't
## think badly of him, calls out as he passes. The player presses E to listen;
## walking on is a silent no. What the player can do about it (give, lend,
## promise) is in game/conversations.gd; what is remembered afterwards is in
## systems/favours.gd.

var town: TownLife

## People walking up to the player to pay back a loan: id -> {"until": game minute}.
var repaying: Dictionary = {}
## Set by the game while time is being skipped (resting, working): nobody calls out then.
var paused := false
## Who is calling out now: id -> {"kind": "loaf" | "coins" | "hand", "until": game minute}.
var open: Dictionary = {}

## The player's figure, as last seen by check().
var _player: Person = null
var _next_check := 0.0
var _day := -1
var _asked_today := 0
## The last day each person called out: id -> day.
var _last_ask_day: Dictionary = {}


func _init(t: TownLife) -> void:
	town = t


## Runs every frame with the player's figure on the map.
func check(player_node: Person) -> void:
	_player = player_node
	var state := town.state
	var now := state.clock.minutes
	Favours.break_overdue(state)
	_wait_from_arrival(player_node, now)
	_close_stale(player_node, now)
	_pay_back_on_arrival(player_node)
	if paused or now < _next_check:
		return
	var cfg: Dictionary = Content.society["favours"]
	_next_check = now + float(cfg["check_every_minutes"])
	var today := state.clock.day_index()
	if today != _day:
		_day = today
		_asked_today = 0
	var hours: Array = cfg["ask_hours"]
	var hour := state.clock.hour()
	if hour >= int(hours[0]) and hour < int(hours[1]):
		_start_repayments(player_node)
	if _asked_today >= int(cfg["max_per_day"]) or not open.is_empty() or hour < int(hours[0]) or hour >= int(hours[1]):
		return
	for id: String in town.npcs:
		var p: Person = town.npcs[id]
		if not _could_ask(p, player_node):
			continue
		var kind := need_of(p.record)
		if kind == "" or randf() >= float(cfg["ask_chance"]):
			continue
		start(p, kind)
		return


## Makes this person call out for a favour now (also used by the dev tools and the test).
func start(p: Person, kind: String) -> void:
	var cfg: Dictionary = Content.society["favours"]
	var state := town.state
	open[p.record.id] = {"kind": kind, "until": state.clock.minutes + float(cfg["call_out_minutes"]), "follows": false}
	# A keeper asking for goods stays at his stall; the others walk up to the player.
	open[p.record.id]["follows"] = kind != "credit" and kind != "loan" and _approach(p)
	_last_ask_day[p.record.id] = state.clock.day_index()
	_asked_today += 1
	p.asking = true
	p.queue_redraw()
	town.message.emit(String(Content.dialogue["asks"]["calls"]).replace("{who}", p.record.name))


## They stop what they are doing, walk up to the player and stay beside him,
## so he need not run after them. If he walks away fast, they give up.
## Returns false if there is no player to walk to.
func _approach(p: Person) -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	p.start_following(_player, Vector2(24, 4), maxf(p.speed, 30.0) * 1.6, float(Content.society["favours"]["notice_range"]) * 2.0)
	return true


## True if this person is tied up with the player (asking, or coming to pay).
func is_busy(id: String) -> bool:
	return open.has(id) or repaying.has(id)


## Someone who owes the player a loan that is due, and who notices him nearby,
## walks up to pay it back.
func _start_repayments(player_node: Person) -> void:
	var cfg: Dictionary = Content.society["favours"]
	var state := town.state
	for id: String in town.npcs:
		var p: Person = town.npcs[id]
		var c := p.record
		if is_busy(id) or not Favours.loan_due(state, c) or not _free_to_approach(p, player_node):
			continue
		repaying[id] = {"until": state.clock.minutes + float(cfg["call_out_minutes"])}
		if not _approach(p):
			repaying.erase(id)


## Outside, in earshot, and not in the middle of something that can't wait.
func _free_to_approach(p: Person, player_node: Person) -> bool:
	if p.inside != "" or not p.visible or p.chatting_with != null or town.bread.queue.has(p) or town.corner.is_busy(p.record.id):
		return false
	if p.position.distance_to(player_node.position) > float(Content.society["favours"]["notice_range"]):
		return false
	return not town.activity(p.record.id).is_committed()


## Whoever has walked up to the player pays him back.
func _pay_back_on_arrival(player_node: Person) -> void:
	for id: String in repaying.keys():
		var p: Person = town.npcs.get(id)
		if p == null or p.position.distance_to(player_node.position) > float(Content.settings["talk_distance"]) * 0.8:
			continue
		var amount := Favours.repay_due(town.state, p.record)
		if amount > 0:
			town.message.emit(String(Content.dialogue["asks"]["repaid_walkup"]).replace("{who}", p.record.name).replace("{amount}", Money.text(amount)))
		close(id)


## The favour this person is asking for now: {"kind", "until"}, or {}.
func ask_of(id: String) -> Dictionary:
	return open.get(id, {})


## Ends the call (answered, or it lapsed).
func close(id: String) -> void:
	open.erase(id)
	repaying.erase(id)
	var p: Person = town.npcs.get(id)
	if p == null:
		return
	p.asking = false
	if p.following() != null and p.following() == _player:
		p.stop_following()
		p.anchor_here(0.0)
	# Back to what they were doing.
	var act := town.activity(id)
	if not act.is_none():
		town.routines.start(p, act)
	p.queue_redraw()


## What this person needs from someone like the player right now: "loaf" (no
## bread to be had), "coins" (bread on the counter but no money), "hand" (a busy
## worker), or "" for nothing.
func need_of(c: Character) -> String:
	var state := town.state
	var cfg: Dictionary = Content.society["favours"]
	if c.status != "free" or cfg["never_roles"].has(c.role):
		return ""
	var act := town.activity(c.id)
	if act.is_committed():
		return ""
	if credit_need_of(c) != "":
		return "credit"
	if loan_need_of(c) != "":
		return "loan"
	var hungry := c.hunger >= float(Content.society["protest"]["hungry_at"])
	if hungry and c.loaves == 0 and not town.bread.can_get_bread(c):
		if state.bread().stock > 0 and town.bread.is_open() and c.money < state.bread().price:
			return "coins"
		return "loaf"
	if not hungry and act.do == "work" and act.hired and cfg["hand_jobs"].has(c.job):
		return "hand"
	return ""


## The good this person, a keeper, is short of and the player carries, or "".
## He can ask for it on credit only while his stall is open.
func credit_need_of(c: Character) -> String:
	var state := town.state
	for good in Market.lots():
		if state.goods[good].is_short() and int(state.player.carried.get(good, 0)) > 0 and Market.keeper_record(state, good) == c and not Ownership.owns(state, good) \
				and town.stalls.is_open(good) and Market.shelf_room(state, good) > 0:
			return good
	return ""


## The good this person, a keeper, is short of and has not the cash to buy
## stock for, when the player has money to lend him ("" if not).
func loan_need_of(c: Character) -> String:
	var state := town.state
	var smallest := int((Content.economy["loans"]["lend"] as Array)[0]["amount"])
	for good in Market.traded():
		if state.goods[good].is_short() and Market.keeper_record(state, good) == c and not Ownership.owns(state, good) \
				and town.stalls.is_open(good) and state.player.money >= smallest and Lending.can_lend_to(state, c):
			return good
	return ""


## True if this person is in a position to call out to the player: free,
## outside, within earshot, not in the middle of something, of about the
## player's standing, not thinking badly of him, and not asked recently.
func _could_ask(p: Person, player_node: Person) -> bool:
	var cfg: Dictionary = Content.society["favours"]
	var state := town.state
	var c := p.record
	if p.inside != "" or not p.visible or p.chatting_with != null or town.bread.queue.has(p) or open.has(c.id):
		return false
	if p.position.distance_to(player_node.position) > float(cfg["notice_range"]):
		return false
	if absf(c.standing - state.player.standing) > float(cfg["standing_gap"]):
		return false
	if state.clock.day_index() - int(_last_ask_day.get(c.id, -1000)) < int(cfg["again_after_days"]):
		return false
	return Memory.opinion_of_player(state, c) >= int(cfg["min_opinion"])


## Someone walking up to the player starts waiting for an answer when they
## reach him, not when they first call out.
func _wait_from_arrival(player_node: Person, now: float) -> void:
	for id: String in open:
		var p: Person = town.npcs.get(id)
		if p == null or not open[id]["follows"] or open[id].get("arrived", false):
			continue
		if p.position.distance_to(player_node.position) < float(Content.settings["talk_distance"]):
			open[id]["arrived"] = true
			open[id]["until"] = now + float(Content.society["favours"]["call_out_minutes"])


## Calls that were answered by walking away, or that have gone on too long, lapse.
func _close_stale(player_node: Person, now: float) -> void:
	var range_ := float(Content.society["favours"]["notice_range"]) * 2.0
	for id: String in open.keys():
		var p: Person = town.npcs.get(id)
		if p == null or now >= float(open[id]["until"]) or p.position.distance_to(player_node.position) > range_ \
				or (open[id]["follows"] and p.following() == null):
			close(id)
	for id: String in repaying.keys():
		var p: Person = town.npcs.get(id)
		if p == null or now >= float(repaying[id]["until"]) or p.position.distance_to(player_node.position) > range_ or p.following() == null:
			close(id)
