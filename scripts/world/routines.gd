class_name Routines
extends RefCounted
## People's daily routines (data/schedules.json): when each step of the day
## starts, and which step each person is on. What a step means (going home,
## working, calling on a great man...) is done by one handler for each kind of
## activity (activity_handler.gd). Part of TownLife; what each person is doing
## now is kept in town.doing.

var town: TownLife

## Dev tools: when set, everyone does this instead of their routine:
## "buy_bread", "work", "downtime" or "home". "" = normal routines.
var forced := ""
var _forced_serial := 0
## Today's routine per person: id -> {"day", "steps", "starts"}.
var starts_cache: Dictionary = {}
## What each kind of activity does (activity name -> handler). To add an
## activity, write a handler (activity_handler.gd) and list it here.
var _handlers: Dictionary = {}


func _init(t: TownLife) -> void:
	town = t
	var basic := BasicActivities.new(t)
	var reception := Receptions.new(t)
	_handlers = {
		"home": basic, "wander": basic, "buy_bread": basic,
		"work": WorkActivity.new(t),
		"receive": reception, "call": reception,
	}


## The handler for an activity ("work", "receive"...), or null.
func handler_for(activity_name: String) -> ActivityHandler:
	return _handlers.get(activity_name)


## Starts this person's next routine step when its time comes, and keeps the
## current one going (work, protests, bread errands).
func follow(p: Person) -> void:
	# Someone who has walked up to the player to ask a favour waits on him.
	if town.asks.is_busy(p.record.id) or town.dinners.is_busy(p.record.id) or town.corner.is_busy(p.record.id):
		return
	var state := town.state
	var steps := steps_today(p.record)
	var starts := step_starts(p.record)
	var now := state.clock.minute_of_day()
	var index := 0
	for i in steps.size():
		if now >= starts[i]:
			index = i
	var key := "%d:%d" % [state.clock.day_index(), index]
	var step: Dictionary = steps[index]
	if forced != "":
		key = "forced:%s:%d" % [forced, _forced_serial]
		step = _forced_step(p.record)
	var current := town.activity(p.record.id)
	if current.key == key:
		var handler: ActivityHandler = _handlers.get(current.do)
		if handler != null:
			handler.update(p, current)
		if forced == "":
			town.protests.check(p, current)
			town.bread.maybe_fetch(p, current)
		return
	finish(p, current)
	var next := Activity.of(step["do"], step.get("place", ""), false, key)
	next.forced = forced != ""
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
			return {"do": "wander", "place": Content.place_for("public_square")}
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
	var rng := DailyRng.make("", c.id, day)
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
func start(p: Person, act: Activity) -> void:
	var handler: ActivityHandler = _handlers.get(act.do)
	if handler != null:
		handler.start(p, act)


## Ends an activity. A finished working day is paid; someone still waiting
## for bread when it is time to do something else gives up.
func finish(p: Person, act: Activity) -> void:
	var handler: ActivityHandler = _handlers.get(act.do)
	if handler != null:
		handler.finish(p, act)
	if act.do == "buy_bread" or act.errand:
		town.bread.leave_queue(p)
	if act.protest:
		town.protests.end(p, act)


## Whether people in this activity may stop in the street to talk.
func allows_chat(act: Activity) -> bool:
	var handler: ActivityHandler = _handlers.get(act.do)
	return handler == null or handler.allows_chat(act)
