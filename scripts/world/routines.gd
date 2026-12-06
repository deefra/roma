class_name Routines
extends RefCounted
## People's daily routines (data/schedules.json): when each step of the day
## starts, what starting and ending a step means, and what work looks like.
## Part of TownLife; what each person is doing now is kept in town.doing.

var town: TownLife

## Dev tools: when set, everyone does this instead of their routine:
## "buy_bread", "work", "downtime" or "home". "" = normal routines.
var forced := ""
var _forced_serial := 0
## Today's routine per person: id -> {"day", "steps", "starts"}.
var starts_cache: Dictionary = {}
## The callers standing in front of each great man's door, and where:
## host id -> {Person: place number}. A newcomer takes the first free place.
var door_crowds: Dictionary = {}


func _init(t: TownLife) -> void:
	town = t


## Starts this person's next routine step when its time comes, and keeps the
## current one going (work, protests, bread errands).
func follow(p: Person) -> void:
	# Someone who has walked up to the player to ask a favour waits on him.
	if town.asks.is_busy(p.record.id):
		return
	var state := town.state
	var steps := steps_today(p.record)
	var starts := step_starts(p.record)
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
	var current: Dictionary = town.doing.get(p.record.id, {})
	if current.get("key", "") == key:
		if current["do"] == "work":
			_while_working(p, current)
		elif current["do"] == "receive":
			_while_receiving(p, current)
		if forced == "":
			town.protests.check(p, current)
			town.bread.maybe_fetch(p, current)
		return
	finish(p, current)
	var next := {"key": key, "do": step["do"], "place": step.get("place", ""), "hired": false, "toggle_at": 0.0, "forced": forced != ""}
	town.doing[p.record.id] = next
	start(p, next)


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
			if c.workplace == town.bread.counter_id() or c.job == "baker":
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
func step_starts(c: Character) -> Array[float]:
	var day := town.state.clock.day_index()
	var cached: Dictionary = starts_cache.get(c.id, {})
	if cached.get("day", -1) == day and cached.has("starts"):
		return cached["starts"]
	var steps := steps_today(c)
	var cfg: Dictionary = Content.society["routine"]
	var habit: Dictionary = cfg["habits"].get(c.habit, {})
	var vary := float(cfg["daily_variation_minutes"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%d" % [c.id, day])
	var calls: Dictionary = Content.society["morning_calls"]
	var push := 0.0  # how much later a morning call makes the next steps
	var starts: Array[float] = []
	for i in steps.size():
		var start_at := float(steps[i]["from"]) * 60.0
		var jitter := rng.randf_range(-vary, vary)
		if i > 0:
			# The first step starts at midnight and never moves.
			start_at += jitter + float(habit.get("all", 0.0))
			if steps[i - 1]["do"] == "wander":
				start_at += float(habit.get("leave_wander", 0.0))
			if steps[i]["do"] == "call":
				# Callers set out in good time, to be waiting when the doors open.
				var out: Array = calls["set_out_minutes"]
				start_at = float(steps[i]["from"]) * 60.0 + rng.randf_range(float(out[0]), float(out[1]))
			elif steps[i - 1]["do"] == "call":
				# The crowd leaves together when the reception ends; the rest
				# of the morning moves later by as much as needed.
				var spread: Array = calls["disperse_minutes"]
				var leave := float(Patronage.reception_times(town.state, steps[i - 1]["place"])["close"]) + rng.randf_range(float(spread[0]), float(spread[1]))
				push = maxf(0.0, leave - start_at)
			if push > 0.0 and float(steps[i]["from"]) < float(calls["delay_until_hour"]) and steps[i]["do"] != "call":
				start_at += push
			# Never before the previous step, never past midnight.
			start_at = clampf(start_at, starts[i - 1] + 10.0, GameClock.MINUTES_PER_DAY - 1.0)
		starts.append(start_at)
	starts_cache[c.id]["starts"] = starts
	return starts


## The minute of the day this person starts the first step of the given kind
## today ("work", "call"...), or -1 if they don't do it today.
func start_of(c: Character, what: String) -> float:
	var steps := steps_today(c)
	for i in steps.size():
		if steps[i]["do"] == what:
			return step_starts(c)[i]
	return -1.0


## This person's routine for today (schedules.json). On a morning when he calls
## on a great man (systems/patronage.gd), a "call" step is put in at the
## calling hour. When it starts and ends, and how much later the rest of his
## morning begins, is worked out in step_starts (society.json, morning_calls).
func steps_today(c: Character) -> Array:
	var day := town.state.clock.day_index()
	var cached: Dictionary = starts_cache.get(c.id, {})
	if cached.get("day", -1) == day:
		return cached["steps"]
	var steps: Array = Content.schedules[c.schedule]
	var host := Patronage.calls_on_today(town.state, c)
	if host != "":
		var call_at := float(Content.society["morning_calls"]["call_hour"])
		var changed: Array = []
		var call_added := false
		for s: Dictionary in steps:
			if float(s["from"]) >= call_at and not call_added:
				changed.append({"from": call_at, "do": "call", "place": host})
				call_added = true
			changed.append(s)
		steps = changed
	starts_cache[c.id] = {"day": day, "steps": steps}
	return steps


## Begins an activity: sends the person where it happens.
func start(p: Person, act: Dictionary) -> void:
	var c := p.record
	var map := town.map
	match act["do"]:
		"home":
			if p.inside == c.home:
				return
			p.travel_to(map.door_of(c.home), func() -> void: p.go_inside(c.home))
		"receive":
			# A great man waits indoors until his doors open (_while_receiving).
			if p.inside == c.home:
				return
			p.travel_to(map.door_of(c.home), func() -> void: p.go_inside(c.home))
		"wander":
			p.travel_to(map.spot_at(act["place"]), func() -> void: p.anchor_here(50.0))
		"call":
			# Wait with the other callers in front of the great man's door.
			var host: Character = town.state.npcs.get(act["place"])
			if host == null:
				return
			p.travel_to(map.door_of(host.home) + Vector2(0, 40), func() -> void: _join_door_crowd(p, host.id))
		"work":
			var job: Dictionary = Content.jobs.get(c.job, {})
			act["hired"] = act.get("forced", false) or act.get("hired", false) or randf() < float(job.get("hire_chance", 1.0))
			if not act["hired"]:
				# No work today: hang about the Forum hoping for something.
				p.travel_to(map.spot_at("forum"), func() -> void: p.anchor_here(50.0))
				return
			p.travel_to(work_spot(c), func() -> void: p.anchor_here(float(job.get("work_wander", 15.0))))
		"buy_bread":
			if not town.bread.needs_bread(c) and not act.get("forced", false):
				if p.inside == "":
					p.anchor_here(20.0)
				return
			# Walk to the end of the bread line, then join it.
			var bread := town.bread
			p.travel_to(bread.queue_slot(bread.queue.size()), func() -> void: bread.join_queue(p))


## Ends an activity. A finished working day is paid; someone still waiting
## for bread when it is time to do something else gives up.
func finish(p: Person, act: Dictionary) -> void:
	if act.get("do", "") == "work" and act.get("hired", false):
		p.record.money += int(Content.jobs.get(p.record.job, {}).get("wage", 0))
		p.carrying = false
	if act.get("do", "") == "buy_bread" or act.get("errand", false):
		town.bread.leave_queue(p)
	if act.get("protest", false):
		town.protests.end(p, act)
	if act.get("do", "") == "call":
		_leave_door_crowd(p, act.get("place", ""))


# ---------------------------------------------------------------------------
# The morning reception
# ---------------------------------------------------------------------------

## A great man's morning: indoors until his doors open, then in his doorway
## receiving the crowd, then back inside when the reception is over
## (society.json, morning_calls). SIMPLIFIED: callers were really let into
## the atrium; without interiors he steps into his doorway instead.
func _while_receiving(p: Person, act: Dictionary) -> void:
	if p.is_travelling():
		return
	var home := p.record.home
	match Patronage.reception_phase(town.state, p.record.id):
		"open":
			if act.get("doors", "") != "open":
				act["doors"] = "open"
				if p.inside != "":
					p.come_out()
				p.position = town.map.door_of(home)
				p.anchor_here(3.0)
				town.gossip.at_opening(p.record.id)
				Patronage.hear_bad_news(town.state)
				for caller in waiting_at(p.record.id):
					if not caller.is_travelling():
						town.client_at_reception(caller, p.record.id)
		"over":
			if act.get("doors", "") != "closed":
				act["doors"] = "closed"
				if town.escorts.take_leaving(p.record.id):
					# The player has promised to walk him down to the Forum.
					var id := p.record.id
					p.travel_to(town.map.spot_at("forum"), func() -> void:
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
		town.client_at_reception(p, host_id)


func _leave_door_crowd(p: Person, host_id: String) -> void:
	door_crowds.get(host_id, {}).erase(p)


## The callers waiting in front of this great man's door now.
func waiting_at(host_id: String) -> Array[Person]:
	var list: Array[Person] = []
	for o: Variant in door_crowds.get(host_id, {}).keys():
		if is_instance_valid(o):
			list.append(o)
	return list


## Where someone stands to work: behind their stall, or near their workplace.
func work_spot(c: Character) -> Vector2:
	if town.map.has_stall(c.workplace):
		return town.map.stall_spot(c.workplace)
	return town.map.spot_at(c.workplace, 18.0)


## A man minding someone's business (people.json, stand_in) takes the owner's
## post while the owner is away from it, and goes back to his own work when the
## owner returns. Returns true while he is covering (or has just changed over),
## so the rest of his work waits.
func _cover_post(p: Person, act: Dictionary) -> bool:
	var master: Character = town.state.npcs.get(Content.stands_in_for(p.record.id))
	if master == null or not act.get("hired", false):
		return false
	var covering: bool = act.get("covering", false)
	var away := town.owner_away(master.id)
	if away and not covering:
		act["covering"] = true
		act["post"] = work_spot(master)
		p.carrying = false
		p.travel_to(act["post"], func() -> void: p.anchor_here(float(Content.jobs.get(master.job, {}).get("work_wander", 10.0))))
		return true
	if not away and covering:
		act["covering"] = false
		p.travel_to(work_spot(p.record), func() -> void: p.anchor_here(float(Content.jobs.get(p.record.job, {}).get("work_wander", 10.0))))
		act["toggle_at"] = town.state.clock.minutes + 30.0
		return true
	if covering and not p.is_travelling() and not act.get("errand", false) and not town.bread.queue.has(p) 			and p.position.distance_to(act["post"]) > 40.0:
		p.travel_to(act["post"], func() -> void: p.anchor_here(10.0))  # back to the post after an errand
	return covering


## What work looks like, by the job's style (data/jobs.json):
## indoors - mostly inside the workplace, stepping out now and then;
## stall - behind a market stall, sometimes fetching goods from the store;
## carry - carrying loads to other buildings and walking back for more.
func _while_working(p: Person, act: Dictionary) -> void:
	if _cover_post(p, act):
		return
	if not act["hired"] or p.is_travelling() or town.bread.queue.has(p) or act.get("returning", false) and town.bread.return_to_oven(p, act):
		return
	var state := town.state
	if state.clock.minutes < float(act["toggle_at"]):
		return
	var map := town.map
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
				p.travel_to(work_spot(p.record), func() -> void: p.anchor_here(wander))
				act["toggle_at"] = now + randf_range(30.0, 90.0)
			elif randf() < float(job.get("indoor_share", 0.15)):
				p.travel_to(map.door_of(store), func() -> void:
					p.go_inside(store)
					act["toggle_at"] = state.clock.minutes + randf_range(5.0, 15.0))
			else:
				act["toggle_at"] = now + randf_range(30.0, 90.0)
		"carry":
			carry_step(p, act, job, work_spot(p.record))


## One step of carrying work: load up and take the load to one of the job's
## destinations, then walk back to `post` for the next. Used by the town's
## porters and labourers, and by the player's character when the work happens
## by itself (world/player_work.gd).
func carry_step(p: Person, act: Dictionary, job: Dictionary, post: Vector2) -> void:
	var state := town.state
	var map := town.map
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
		p.travel_to(post, func() -> void:
			p.anchor_here(float(job.get("work_wander", 10.0)))
			act["toggle_at"] = state.clock.minutes + randf_range(5.0, 20.0))  # loading
