class_name TownLife
extends RefCounted
## The daily life of the district's named people (GAME_DESIGN.md 4.2, 8.1).
##
## Every frame it:
## - checks each person's schedule (data/schedules.json) and starts their next
##   activity when the hour comes: going home, to work, to buy bread, to the Forum...
## - makes hunger grow, and lets people eat bread they carry;
## - pays wages when a working day ends;
## - lets people gossip when they meet;
## - moves everyone on the map.
##
## It also answers "who saw that?" when the player commits a crime.
##
## All named people are simulated in full. (A bigger city will need the
## rough "level of detail" simulation for people far from the player, 4.2.)

## Sends a short message for the player to see.
signal message(text: String)

var state: GameState
var map: CityMap
## Named NPCs on the map, by id.
var npcs: Dictionary
## The node holding every person on the map (named people and extras).
var layer: Node2D

## What each named person is doing now, by id:
## {"key": unique per schedule step and day, "do": activity, "place": ..., "hired": bool, "toggle_at": game minute}
var _doing: Dictionary = {}
## When each pair of people last met in the street: "a|b" -> game minute.
var _last_chat: Dictionary = {}
## People stopped in the street to talk: [{"a": Person, "b": Person, "until": game minute}].
var _chats: Array[Dictionary] = []
## The bread line at the bakery counter, front first. May include the player.
var queue: Array[Person] = []
## When the current front of the line got there (game minute).
var _front_since := 0.0
## When the front customer reached the counter (game minute), or -1.
var _front_ready := -1.0
## True while the baker is carrying a batch of bread to the counter.
var _delivering := false
## The longest the bread line has been (for tests and dev tools).
var longest_queue := 0
## How many street conversations have started (for tests and dev tools).
var chats_started := 0
## Dev tools: when set, everyone does this instead of their routine:
## "buy_bread", "work", "downtime" or "home". "" = normal routines.
var forced := ""
var _forced_serial := 0
## Today's routine start times per person: id -> {"day", "starts"}.
var _starts_cache: Dictionary = {}


func _init(game_state: GameState, city: CityMap, npc_nodes: Dictionary, people_layer: Node2D) -> void:
	state = game_state
	map = city
	npcs = npc_nodes
	layer = people_layer


## Runs every frame while the game is not paused.
func update(delta: float, game_minutes: float) -> void:
	for id: String in npcs:
		var p: Person = npcs[id]
		Survival.add_hunger(p.record, game_minutes)
		_eat_if_hungry(p.record)
		_follow_schedule(p)
	for child in layer.get_children():
		var p := child as Person
		if p != null and not p.is_player and not p.is_queued_for_deletion():
			p.step(delta)
	_check_deliveries()
	_serve_queue()
	_street_gossip()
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
	var chance := float(Content.society["gossip"]["home_chance"])
	var ids: Array = npcs.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Character = npcs[ids[i]].record
			var b: Character = npcs[ids[j]].record
			if a.home == b.home:
				Memory.share(a, b, chance)
				Memory.share(b, a, chance)


## What a named person is doing now ("work", "home"...), or "".
func activity_of(id: String) -> String:
	return _doing.get(id, {}).get("do", "")


## True if this person holds a morning reception (their routine includes "receive"),
## and so can take clients.
func takes_clients(id: String) -> bool:
	if not npcs.has(id):
		return false
	for s: Dictionary in Content.schedules[npcs[id].record.schedule]:
		if s["do"] == "receive":
			return true
	return false


## True if this person is receiving callers at their door right now.
func is_receiving(id: String) -> bool:
	return activity_of(id) == "receive"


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
# Schedules
# ---------------------------------------------------------------------------

func _follow_schedule(p: Person) -> void:
	var steps: Array = Content.schedules[p.record.schedule]
	var starts := _step_starts(p.record)
	var now := fmod(state.clock.minutes, GameClock.MINUTES_PER_DAY)
	var index := 0
	for i in steps.size():
		if now >= starts[i]:
			index = i
	var key := "%d:%d" % [state.clock.day_index(), index]
	var step: Dictionary = steps[index]
	if forced != "":
		key = "forced:%s:%d" % [forced, _forced_serial]
		step = _forced_step(p.record)
	var current: Dictionary = _doing.get(p.record.id, {})
	if current.get("key", "") == key:
		if current["do"] == "work":
			_while_working(p, current)
		if forced == "":
			_check_protest(p, current)
			_maybe_fetch_bread(p, current)
		return
	_finish(p, current)
	var next := {"key": key, "do": step["do"], "place": step.get("place", ""), "hired": false, "toggle_at": 0.0, "forced": forced != ""}
	_doing[p.record.id] = next
	_start(p, next)


## Between routine shopping times: someone with free time whose household
## has run out of bread goes to the counter, if there is bread on it, then
## goes back to what they were doing. Checked every 10 game minutes.
func _maybe_fetch_bread(p: Person, act: Dictionary) -> void:
	if act.get("protest", false) or act.get("errand", false) or state.clock.minutes < float(act.get("errand_next", 0.0)):
		return
	var free: bool = act["do"] == "wander" or act["do"] == "home" or (act["do"] == "work" and not act["hired"])
	if not free:
		return
	act["errand_next"] = state.clock.minutes + 10.0
	var c := p.record
	if c.shops == "none" or state.bread_stock <= 0 or not bakery_open() or not _out_of_bread(c):
		return
	act["errand"] = true
	p.travel_to(queue_slot(queue.size()), func() -> void: join_queue(p))


## Hungry people with free time who can't get bread go to the Forum angry
## (society.json, protest), until they can eat or give up. Hunger never makes
## anyone skip work: a new shift ends the protest (see _finish).
func _check_protest(p: Person, act: Dictionary) -> void:
	var cfg: Dictionary = Content.society["protest"]
	var c := p.record
	var now := state.clock.minutes
	if act.get("protest", false):
		if p.follow != null:
			return  # following the player (main.gd decides when to stop)
		if now >= float(act["protest_until"]) or c.hunger < float(cfg["calm_at"]) or c.loaves > 0 or _can_get_bread(c) or not _protest_hours():
			_end_protest(p, act)
			act["protest_next"] = now + float(cfg["again_after_minutes"])
			_start(p, act)  # back to what they would be doing
		return
	if act.get("errand", false) or now < float(act.get("protest_next", 0.0)):
		return
	act["protest_next"] = now + 10.0
	var free: bool = act["do"] == "wander" or act["do"] == "home" or (act["do"] == "work" and not act["hired"])
	if not free or not _protest_hours() or cfg["never_roles"].has(c.role) or cfg["never_status"].has(c.status):
		return
	if c.hunger < float(cfg["hungry_at"]) or c.loaves > 0 or _can_get_bread(c):
		return
	act["protest"] = true
	act["protest_until"] = now + float(cfg["protest_minutes"])
	p.angry = true
	return_to_forum(p)


func _end_protest(p: Person, act: Dictionary) -> void:
	act["protest"] = false
	p.angry = false
	p.follow = null
	p.queue_redraw()


func _protest_hours() -> bool:
	var hours: Array = Content.society["protest"]["hours"]
	var h := state.clock.hour()
	return h >= int(hours[0]) and h < int(hours[1])


## True if there is bread on the counter that this person could pay for.
func _can_get_bread(c: Character) -> bool:
	var payer: Character = c
	if c.status == "enslaved" and state.npcs.has(c.owner):
		payer = state.npcs[c.owner]
	return state.bread_stock > 0 and bakery_open() and payer.money >= state.bread_price


func is_protesting(id: String) -> bool:
	return _doing.get(id, {}).get("protest", false)


## Everyone protesting at the Forum right now (some may be following the player).
func protesters() -> Array[Person]:
	var list: Array[Person] = []
	for id: String in npcs:
		if is_protesting(id):
			list.append(npcs[id])
	return list


## Sends a protester (back) to the Forum.
func return_to_forum(p: Person) -> void:
	if is_protesting(p.record.id):
		p.travel_to(map.spot_at("forum"), func() -> void: p.anchor_here(40.0))


## True if this person, or anyone they shop for, has no bread at all.
func _out_of_bread(c: Character) -> bool:
	var members: Array[Character] = [c]
	if c.shops == "household":
		members = _household(c)
	for member in members:
		if member.loaves == 0:
			return true
	return false


## Dev tools: makes everyone do the same thing until set back to "".
func force_everyone(what: String) -> void:
	forced = what
	_forced_serial += 1


## What someone does when the dev tools force everyone to `forced`. People
## who don't shop or have no workplace go home instead. While everyone buys
## bread, the seller and the baker keep working so there is someone to buy from.
func _forced_step(c: Character) -> Dictionary:
	match forced:
		"buy_bread":
			if c.workplace == counter_id() or c.job == "baker":
				return {"do": "work"}
			if c.shops != "none":
				return {"do": "buy_bread"}
		"work":
			if c.workplace != "":
				return {"do": "work"}
		"downtime":
			return {"do": "wander", "place": "forum"}
	return {"do": "home"}


## The minute of the day each step of this person's routine starts today.
## Step times shift by a daily random amount and by the person's habit
## (society.json, routine). The random part is worked out from the person
## and the date, so it is the same all day, and after loading a save.
func _step_starts(c: Character) -> Array[float]:
	var day := state.clock.day_index()
	var cached: Dictionary = _starts_cache.get(c.id, {})
	if cached.get("day", -1) == day:
		return cached["starts"]
	var steps: Array = Content.schedules[c.schedule]
	var cfg: Dictionary = Content.society["routine"]
	var habit: Dictionary = cfg["habits"].get(c.habit, {})
	var vary := float(cfg["daily_variation_minutes"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%d" % [c.id, day])
	var starts: Array[float] = []
	for i in steps.size():
		var start := float(steps[i]["from"]) * 60.0
		var jitter := rng.randf_range(-vary, vary)
		if i > 0:
			# The first step starts at midnight and never moves.
			start += jitter + float(habit.get("all", 0.0))
			if steps[i - 1]["do"] == "wander":
				start += float(habit.get("leave_wander", 0.0))
			# Never before the previous step, never past midnight.
			start = clampf(start, starts[i - 1] + 10.0, GameClock.MINUTES_PER_DAY - 1.0)
		starts.append(start)
	_starts_cache[c.id] = {"day": day, "starts": starts}
	return starts


func _start(p: Person, act: Dictionary) -> void:
	var c := p.record
	match act["do"]:
		"home":
			if p.inside == c.home:
				return
			p.travel_to(map.door_of(c.home), func() -> void: p.go_inside(c.home))
		"receive":
			# A great man receives visitors at his door in the morning.
			p.travel_to(map.door_of(c.home), func() -> void: p.anchor_here(6.0))
		"wander":
			p.travel_to(map.spot_at(act["place"]), func() -> void: p.anchor_here(50.0))
		"work":
			var job: Dictionary = Content.jobs.get(c.job, {})
			act["hired"] = act.get("forced", false) or randf() < float(job.get("hire_chance", 1.0))
			if not act["hired"]:
				# No work today: hang about the Forum hoping for something.
				p.travel_to(map.spot_at("forum"), func() -> void: p.anchor_here(50.0))
				return
			p.travel_to(_work_spot(c), func() -> void: p.anchor_here(float(job.get("work_wander", 15.0))))
		"buy_bread":
			if not _needs_bread(c) and not act.get("forced", false):
				if p.inside == "":
					p.anchor_here(20.0)
				return
			# Walk to the end of the bread line, then join it.
			p.travel_to(queue_slot(queue.size()), func() -> void: join_queue(p))


## Ends an activity. A finished working day is paid; someone still waiting
## for bread when it is time to do something else gives up.
func _finish(p: Person, act: Dictionary) -> void:
	if act.get("do", "") == "work" and act.get("hired", false):
		p.record.money += int(Content.jobs.get(p.record.job, {}).get("wage", 0))
		p.carrying = false
	if act.get("do", "") == "buy_bread" or act.get("errand", false):
		leave_queue(p)
	if act.get("protest", false):
		_end_protest(p, act)


## Where someone stands to work: behind their stall, or near their workplace.
func _work_spot(c: Character) -> Vector2:
	if map.has_stall(c.workplace):
		return map.stall_spot(c.workplace)
	return map.spot_at(c.workplace, 18.0)


## What work looks like, by the job's style (data/jobs.json):
## indoors - mostly inside the workplace, stepping out now and then;
## stall - behind a market stall, sometimes fetching goods from the store;
## carry - carrying loads to other buildings and walking back for more.
func _while_working(p: Person, act: Dictionary) -> void:
	if not act["hired"] or p.is_travelling() or queue.has(p) or act.get("returning", false) and _return_to_oven(p, act):
		return
	if state.clock.minutes < float(act["toggle_at"]):
		return
	var job: Dictionary = Content.jobs.get(p.record.job, {})
	var now := state.clock.minutes
	var wander := float(job.get("work_wander", 10.0))
	match job.get("style", "stand"):
		"indoors":
			# Long spells inside, short breaks outside.
			if randf() < float(job.get("indoor_share", 0.5)):
				p.go_inside(p.record.workplace)
				act["toggle_at"] = now + randf_range(30.0, 90.0)
			else:
				if p.inside != "":
					p.come_out()
					p.anchor_here(wander)
				act["toggle_at"] = now + randf_range(10.0, 25.0)
		"stall":
			var store: String = job["store"]
			if p.inside == store:
				# Back to the stall with fresh goods.
				p.come_out()
				p.travel_to(_work_spot(p.record), func() -> void: p.anchor_here(wander))
				act["toggle_at"] = now + randf_range(30.0, 90.0)
			elif randf() < float(job.get("indoor_share", 0.15)):
				p.travel_to(map.door_of(store), func() -> void:
					p.go_inside(store)
					act["toggle_at"] = state.clock.minutes + randf_range(5.0, 15.0))
			else:
				act["toggle_at"] = now + randf_range(30.0, 90.0)
		"carry":
			var targets: Array = job["carry_to"]
			if not act.get("away", false):
				# Loaded up at the workplace: take it somewhere.
				var dest: String = targets.pick_random()
				p.carrying = true
				act["away"] = true
				p.travel_to(map.door_of(dest), func() -> void:
					p.carrying = false
					p.anchor_here(6.0)
					act["toggle_at"] = state.clock.minutes + randf_range(3.0, 8.0))  # unloading
			else:
				# Delivered: walk back for the next load.
				act["away"] = false
				p.travel_to(_work_spot(p.record), func() -> void:
					p.anchor_here(wander)
					act["toggle_at"] = state.clock.minutes + randf_range(5.0, 20.0))  # loading


# ---------------------------------------------------------------------------
# Bread
# ---------------------------------------------------------------------------

func _eat_if_hungry(c: Character) -> void:
	if c.loaves > 0 and c.hunger >= float(Content.economy["bread"]["eat_when_hunger"]):
		c.loaves -= 1
		Economy.eat_loaf(c)


func _needs_bread(c: Character) -> bool:
	var keep := int(Content.economy["bread"]["loaves_to_keep"])
	match c.shops:
		"self":
			return c.loaves < keep
		"household":
			for member in _household(c):
				if member.loaves < keep:
					return true
	return false


## Everyone a household shopper buys for: themselves, the people at home who
## don't shop for themselves, and anyone they own.
func _household(shopper: Character) -> Array[Character]:
	var members: Array[Character] = [shopper]
	for id: String in npcs:
		var c: Character = npcs[id].record
		if c == shopper or c.shops != "none":
			continue
		if c.home == shopper.home or c.owner == shopper.id:
			members.append(c)
	return members


# ---------------------------------------------------------------------------
# The bread counter: the line, the seller, and the baker's deliveries
# ---------------------------------------------------------------------------

## The stall id of the bread counter (economy.json, bread, counter).
func counter_id() -> String:
	return Content.economy["bread"]["counter"]


## Where the n-th person in the bread line stands (0 = front, at the counter).
func queue_slot(n: int) -> Vector2:
	return map.stall_queue_slot(counter_id(), n)


## Where the seller stands, behind the counter.
func counter_spot() -> Vector2:
	return map.stall_spot(counter_id())


## The person selling at the counter now (on shift and outside), or null.
func server() -> Person:
	for id: String in npcs:
		var p: Person = npcs[id]
		var act: Dictionary = _doing.get(id, {})
		if p.record.workplace == counter_id() and act.get("do", "") == "work" and act.get("hired", false) and p.inside == "":
			return p
	return null


## Puts someone at the back of the bread line.
func join_queue(p: Person) -> void:
	if queue.has(p):
		return
	queue.append(p)
	longest_queue = maxi(longest_queue, queue.size())
	if queue.size() == 1:
		_front_since = state.clock.minutes
	_walk_to_slot(p, queue.size() - 1)


## Takes someone out of the bread line; everyone behind moves up.
func leave_queue(p: Person) -> void:
	var i := queue.find(p)
	if i < 0:
		return
	queue.remove_at(i)
	if i == 0:
		_front_since = state.clock.minutes
		_front_ready = -1.0
	for k in range(i, queue.size()):
		_walk_to_slot(queue[k], k)


## Place in line: 0 = front. -1 if not in line.
func place_in_queue(p: Person) -> int:
	return queue.find(p)


func _walk_to_slot(p: Person, n: int) -> void:
	if p.is_player:
		return  # The player walks themselves (see main.gd).
	p.travel_to(queue_slot(n), func() -> void: p.anchor_here(0.0))


## Serves the front of the line, one customer every serve_minutes.
func _serve_queue() -> void:
	queue = queue.filter(func(p: Person) -> bool: return is_instance_valid(p) and not p.is_queued_for_deletion())
	if queue.is_empty() or not bakery_open():
		return
	if state.bread_stock <= 0:
		_send_line_home()
		return
	var bread: Dictionary = Content.economy["bread"]
	var now := state.clock.minutes
	var front: Person = queue[0]
	if front.is_player:
		# The player buys by talking to the seller. Dawdle too long and the
		# next customer is called.
		if now - _front_since > float(bread["front_wait_minutes"]):
			leave_queue(front)
			message.emit("\"Next!\" You took too long, and the next customer is served.")
		return
	if front.is_travelling() or front.position.distance_to(queue_slot(0)) > 4.0:
		# Waiting for them to step up. Someone who never arrives loses their place,
		# so the line can never jam.
		_front_ready = -1.0
		if now - _front_since > 30.0:
			leave_queue(front)
			_after_shopping(front, false)
		return
	if _front_ready < 0.0:
		_front_ready = now
	if now - _front_ready < float(bread["serve_minutes"]):
		return
	leave_queue(front)
	_buy_bread(front, _doing.get(front.record.id, {}).get("forced", false))
	_after_shopping(front, true)


## The counter is empty: everyone waiting goes home, to come back another time.
func _send_line_home() -> void:
	var lines: Dictionary = Content.dialogue["bread_line"]
	var hour := Economy.next_delivery_hour(state)
	for p in queue.duplicate():
		leave_queue(p)
		if p.is_player:
			if hour >= 0:
				message.emit(String(lines["empty_line"]).replace("{hour}", str(hour)))
			else:
				message.emit(String(lines["sold_out_today"]))
		else:
			_after_shopping(p, false)


## After shopping (or failing to): someone on a bread errand goes back to
## what they were doing (trying again later if they got nothing); anyone
## else carries their bread home.
func _after_shopping(p: Person, served: bool) -> void:
	var act: Dictionary = _doing.get(p.record.id, {})
	if not act.get("errand", false):
		_take_bread_home(p)
		return
	act["errand"] = false
	if not served:
		act["errand_next"] = state.clock.minutes + float(Content.economy["bread"]["errand_retry_minutes"])
	if act["do"] == "work":
		p.travel_to(map.spot_at("forum"), func() -> void: p.anchor_here(50.0))
	else:
		_start(p, act)


## After shopping (or failing to), people carry the bread home.
func _take_bread_home(p: Person) -> void:
	var home := p.record.home
	p.travel_to(map.door_of(home), func() -> void: p.go_inside(home))


## The counter is open while someone is selling there.
func bakery_open() -> bool:
	return server() != null


## When a delivery is due, the baker carries the batch out to the counter.
## Before the first one he keeps back what his own household needs. At the
## counter the seller tells him what has happened (gossip, including thefts).
func _check_deliveries() -> void:
	var hour := Economy.next_delivery_hour(state)
	if hour < 0 or _delivering:
		return
	var now := fmod(state.clock.minutes, GameClock.MINUTES_PER_DAY)
	if now < hour * 60.0:
		return
	var baker_c := Economy.baker_record(state)
	var baker: Person = npcs.get(baker_c.id if baker_c != null else "")
	var available := baker != null and activity_of(baker.record.id) == "work" and not baker.is_travelling()
	if not available:
		# Nobody to carry it (the baker is not at work): after two hours the
		# batch goes out anyway, so the town is never left without bread.
		if now >= hour * 60.0 + 120.0:
			Economy.put_on_counter(state, Economy.next_delivery_size(state))
			state.bread_deliveries_made += 1
		return
	if state.bread_deliveries_made == 0:
		_keep_household_bread(baker_c)
	_delivering = true
	var act: Dictionary = _doing[baker.record.id]
	if baker.inside != "":
		baker.come_out()
		baker.position = map.door_of(baker.record.workplace)
	baker.carrying = true
	baker.travel_to(counter_spot() + Vector2(14, 0), func() -> void:
		baker.carrying = false
		Economy.put_on_counter(state, Economy.next_delivery_size(state))
		state.bread_deliveries_made += 1
		var seller := server()
		if seller != null:
			Memory.share(seller.record, baker.record, float(Content.society["gossip"]["delivery_chance"]))
		baker.anchor_here(0.0)
		# A few minutes at the counter, then back to the oven.
		act["toggle_at"] = state.clock.minutes + randf_range(4.0, 8.0)
		act["returning"] = true
		_delivering = false)


## After a delivery the baker lingers at the counter for a few minutes, then
## goes back in to the oven. Returns true while this is going on, so his
## usual work routine waits.
func _return_to_oven(p: Person, act: Dictionary) -> bool:
	if state.clock.minutes < float(act["toggle_at"]):
		return true
	act["returning"] = false
	var bakery := p.record.workplace
	p.travel_to(map.door_of(bakery), func() -> void: p.go_inside(bakery))
	act["toggle_at"] = state.clock.minutes + randf_range(40.0, 90.0)
	return true


## The baker's own household takes its bread before any goes on sale.
func _keep_household_bread(baker_c: Character) -> void:
	var keep := int(Content.economy["bread"]["loaves_to_keep"])
	for member in _household(baker_c):
		while member.loaves < keep and state.bread_in_bakery > 0:
			member.loaves += 1
			state.bread_in_bakery -= 1


## at_least_one: buy a loaf even if nobody needs one (dev tools: everyone buys bread).
func _buy_bread(p: Person, at_least_one: bool = false) -> void:
	var c := p.record
	var members: Array[Character] = [c]
	if c.shops == "household":
		members = _household(c)
	# An enslaved shopper spends their owner's money.
	var payer: Character = c
	if c.status == "enslaved" and state.npcs.has(c.owner):
		payer = state.npcs[c.owner]
	# Buy one loaf at a time for whoever has least, so a short supply is shared.
	var keep := int(Content.economy["bread"]["loaves_to_keep"])
	for r in keep:
		for member in members:
			if member.loaves <= r:
				if not Economy.sell_loaf(state, payer):
					_shop_gossip(c)
					return
				member.loaves += 1
				at_least_one = false
	if at_least_one and Economy.sell_loaf(state, payer):
		c.loaves += 1
	_shop_gossip(c)


# ---------------------------------------------------------------------------
# Crime and witnesses
# ---------------------------------------------------------------------------

## Named people outside, close enough and with a clear view of `pos`.
func witnesses_of(pos: Vector2) -> Array[Person]:
	var sight := float(Content.society["witness"]["sight_range"])
	var seen: Array[Person] = []
	for id: String in npcs:
		var p: Person = npcs[id]
		if p.inside == "" and p.position.distance_to(pos) <= sight and map.line_of_sight(p.position, pos):
			seen.append(p)
	return seen


## Named people close enough to hear shouting at `pos`, indoors or out.
func within_hearing(pos: Vector2) -> Array[Person]:
	var hearing := float(Content.society["witness"]["hearing_range"])
	var heard: Array[Person] = []
	for id: String in npcs:
		var p: Person = npcs[id]
		var where := map.door_of(p.inside) if p.inside != "" else p.position
		if where.distance_to(pos) <= hearing:
			heard.append(p)
	return heard


## The player takes a loaf from the bakery counter. Everyone who sees it
## remembers; if anyone sees, their shouting is heard nearby.
## Returns {"incident": id, "witnesses": Array[Person], "confronter": the baker
## or the seller if either saw it (they demand payment), else null}.
## A law the player pushed has passed. The nobles and everyone at the Forum
## (or in the Senate house) hear of it at once; gossip carries it further.
## Returns how many heard.
func announce_law(law_id: String) -> int:
	state.incident_counter += 1
	var memory := {"incident": "law_%d" % state.incident_counter, "event": "law", "law": law_id, "by": "player",
		"victim": "", "day": state.clock.day_index(), "how": "saw", "paid": false}
	var forum := map.spot_at("forum", 0.0)
	var heard := 0
	for id: String in npcs:
		var p: Person = npcs[id]
		var there := p.inside == "curia" or (p.inside == "" and p.position.distance_to(forum) <= 170.0)
		if p.record.role == "noble" or there:
			if Memory.add(p.record, memory):
				heard += 1
	return heard


func steal_bread(pos: Vector2) -> Dictionary:
	state.bread_stock -= 1
	Economy.eat_loaf(state.player)
	state.incident_counter += 1
	var baker := Economy.baker_record(state)
	var memory := {
		"incident": "theft_%d" % state.incident_counter,
		"event": "theft",
		"by": "player",
		"victim": baker.id if baker != null else "",
		"day": state.clock.day_index(),
		"paid": false,
	}
	var seen := witnesses_of(pos)
	var confronter: Person = null
	var seller := server()
	for p in seen:
		Memory.add(p.record, memory.merged({"how": "saw"}))
		if p.record == baker:
			confronter = p
		elif p == seller and confronter == null:
			confronter = p
	if not seen.is_empty():
		for p in within_hearing(pos):
			Memory.add(p.record, memory.merged({"how": "heard"}))
	return {"incident": memory["incident"], "witnesses": seen, "confronter": confronter}


## Marks a theft as paid for, in the memory of the baker and the seller
## (the seller passes it on to the baker with the rest of the news).
func pay_for_theft(incident: String) -> void:
	var people: Array[Character] = []
	var baker := Economy.baker_record(state)
	if baker != null:
		people.append(baker)
	var seller := server()
	if seller != null:
		people.append(seller.record)
	for c in people:
		for m in c.memories:
			if m["incident"] == incident:
				m["paid"] = true


# ---------------------------------------------------------------------------
# Gossip
# ---------------------------------------------------------------------------

## Whoever serves at the bakery tells the customer what they know.
func _shop_gossip(customer: Character) -> void:
	var chance := float(Content.society["gossip"]["shop_chance"])
	for id: String in npcs:
		var c: Character = npcs[id].record
		if c.workplace == "bakery" and activity_of(id) == "work":
			Memory.share(c, customer, chance)


## Two people who pass close by in the street sometimes stop to talk for a
## few minutes, and pass on what they know while they do.
func _street_gossip() -> void:
	var cfg: Dictionary = Content.society["gossip"]
	var now := state.clock.minutes
	# End finished conversations.
	for chat in _chats:
		if now >= float(chat["until"]) or not is_instance_valid(chat["a"]) or not is_instance_valid(chat["b"]):
			for who: String in ["a", "b"]:
				if is_instance_valid(chat[who]):
					chat[who].chatting_with = null
	_chats = _chats.filter(func(chat: Dictionary) -> bool: return now < float(chat["until"]) and is_instance_valid(chat["a"]) and is_instance_valid(chat["b"]))
	# Start new ones.
	var reach := float(cfg["street_range"])
	var ids: Array = npcs.keys()
	for i in ids.size():
		var a: Person = npcs[ids[i]]
		if not _can_chat(a):
			continue
		for j in range(i + 1, ids.size()):
			var b: Person = npcs[ids[j]]
			if not _can_chat(b) or a.position.distance_to(b.position) > reach:
				continue
			var pair := "%s|%s" % [ids[i], ids[j]]
			if now - float(_last_chat.get(pair, -100000.0)) < float(cfg["street_cooldown_minutes"]):
				continue
			_last_chat[pair] = now
			if randf() >= float(cfg["chat_chance"]):
				continue
			var length: Array = cfg["chat_minutes"]
			_chats.append({"a": a, "b": b, "until": now + randf_range(float(length[0]), float(length[1]))})
			a.chatting_with = b
			b.chatting_with = a
			chats_started += 1
			var share := float(cfg["chat_share_chance"])
			Memory.share(a.record, b.record, share)
			Memory.share(b.record, a.record, share)
			break


## People stop to talk only when they are out in the street with nothing
## pressing: not while working, receiving callers, or already talking.
func _can_chat(p: Person) -> bool:
	if p.inside != "" or p.chatting_with != null or queue.has(p):
		return false
	var act: Dictionary = _doing.get(p.record.id, {})
	match act.get("do", ""):
		"work":
			return not act.get("hired", false)
		"receive":
			return false
	return true


# ---------------------------------------------------------------------------
# Info overlay (I key)
# ---------------------------------------------------------------------------

func _update_info() -> void:
	for id: String in npcs:
		var p: Person = npcs[id]
		var c := p.record
		var what: String = activity_of(id)
		if what == "work" and not _doing[id]["hired"]:
			what = "no work today"
		if p.chatting_with != null:
			what = "talking with %s" % p.chatting_with.record.name
		if queue.has(p):
			what = "in the bread line (%d)" % (queue.find(p) + 1)
		elif _doing.get(id, {}).get("errand", false):
			what = "fetching bread"
		elif is_protesting(id):
			what = "following you" if p.follow != null else "protesting at the Forum"
		elif p == server():
			what = "selling bread (%d on the counter)" % state.bread_stock
		elif p.carrying:
			what = "delivering bread" if p.record.job == "baker" else "carrying a load"
		what += " (%s)" % c.habit
		var opinion := Memory.opinion_of_player(state, c)
		var knows := " | knows of %d theft(s), opinion %d" % [c.memories.size(), opinion] if not c.memories.is_empty() else ""
		p.info_text = "%s | hunger %d | bread %d | %s%s" % [what, int(c.hunger), c.loaves, Money.text(c.money), knows]
