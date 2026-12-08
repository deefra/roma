class_name PlayerWork
extends RefCounted
## The player's work shift when it happens by itself (GAME_DESIGN.md 8.3).
##
## The player's figure does what the town's day labourers do: picks up a crate
## at the employer's post, carries it to one of the district's buildings and
## walks back for the next, while time runs faster so it can be watched. It is
## the same carrying code the NPCs use (Routines.carry_step). Nothing can go
## wrong and nothing special happens on the way.
##
## Or the player does the work by hand: takes a crate at the employer's post,
## walks it to the building named, and comes back for the next, at normal
## speed. Eight crates make a shift (economy.json, work), then back to the post
## for the pay. Failing, and the things that can happen on the way, come with
## 8.3 steps 3 and 4.
## Part of TownLife; started by Conversations.work and work_by_hand.

var town: TownLife
## True during a shift, either way.
var active := false
## True while the player does the work by hand.
var by_hand := false
## Set every frame by the game: the player is running (Shift held, moving).
var running := false
## By hand: the building the crate in his arms goes to ("" = none), the
## crates delivered so far, and the stage: "load" (go to the post), "deliver"
## or "pay" (go back to the post).
var dest := ""
var delivered := 0
var stage := ""
## By hand: crates lost (dropped) and delivered late this shift.
var lost := 0
var late := 0

var _act := Activity.new()
var _job := {}
var _post := Vector2.ZERO
var _ends_at := 0.0
var _employer: Character = null
var _pay := 0
var _on_done := Callable()
var _picked_at := 0.0
## The event that may happen with the crate in his arms: {"id", "when", "at", "start"}.
var _pending := {}


func _init(t: TownLife) -> void:
	town = t


## Sets the player's figure to work for `minutes` of game time at the post of
## `employer` (the merchant, even when his stand-in hired the player).
func start(p: Person, employer: Character, minutes: float) -> void:
	var cfg: Dictionary = Content.economy["work"]
	_job = Content.jobs[cfg["job"]]
	_post = town.work.work_spot(employer)
	_ends_at = town.state.clock.minutes + minutes
	_act = Activity.new()
	_act.toggle_at = town.state.clock.minutes
	active = true
	p.auto_driven = true
	p.speed = float(Content.settings["npc_walk_speed"])


## Called every frame while the game runs: gives the next load when the last
## one is done.
func follow(p: Person, delta: float = 0.0) -> void:
	if by_hand:
		_follow_by_hand(p, delta)
		return
	if not active or p.is_travelling():
		return
	var now := town.state.clock.minutes
	if now < _act.toggle_at:
		return
	var wind_down := float(Content.economy["work"]["wind_down_minutes"])
	if not _act.away and _ends_at - now < wind_down:
		return  # too late for another load
	town.work.carry_step(p, _act, _job, _post)


## Ends the shift. The player's figure is back at the post, where the employer
## pays. SIMPLIFIED: a load still on the way at the end is delivered without
## the walk.
func stop(p: Person) -> void:
	active = false
	by_hand = false
	p.auto_driven = false
	p.carrying = false
	p.position = _post
	p.anchor_here(0.0)


## Ends a shift that was passing by itself before its time: the player stays
## where they have got to.
func stop_early(p: Person) -> void:
	active = false
	p.auto_driven = false
	p.carrying = false
	p.anchor_here(0.0)


# ---------------------------------------------------------------------------
# By hand
# ---------------------------------------------------------------------------

## Begins a shift the player works by hand for `employer`. `pay` is the full
## pay; `on_done` is called with what is actually paid and a line about how it
## went, when the player is back at the post.
func start_by_hand(employer: Character, minutes: float, pay: int, on_done: Callable) -> void:
	active = true
	by_hand = true
	_employer = employer
	_post = town.work.work_spot(employer)
	_ends_at = town.state.clock.minutes + minutes
	_pay = pay
	_on_done = on_done
	delivered = 0
	lost = 0
	late = 0
	dest = ""
	stage = "load"
	_pending = {}
	town.work_events.shift_events = 0
	town.work_events.call_off()


func _follow_by_hand(p: Person, delta: float) -> void:
	var cfg: Dictionary = Content.economy["work"]
	var lines: Dictionary = Content.dialogue["work"]
	var trust: Dictionary = Content.economy["employer_trust"]
	var at_post := p.position.distance_to(_post) <= float(cfg["post_radius"])
	if stage == "load" and town.state.clock.minutes >= _ends_at:
		stage = "pay"
		town.message.emit(Content.say("work.hours_up", {"employer": _employer.name}))
	match stage:
		"load":
			if at_post:
				_take_crate(p)
		"deliver":
			town.work_events.check_unseen(p)
			if stage != "deliver":
				return  # the crate has just changed hands
			# Running with a crate in his arms may drop it.
			if delta > 0.0 and running and randf() < float(cfg["drop_chance_per_second"]) * delta:
				lose_crate(p)
				Employment.add_trust(town.state, _employer.id, -float(trust["lost_crate_loss"]))
				town.message.emit(lines["dropped"])
			elif _pending.get("when", "") == "carrying" and _road_travelled(p) >= float(_pending["at"]) and town.work_events.quiet_enough(_pending["id"], p.position):
				var event_id: String = _pending["id"]
				_pending = {}
				town.work_events.fire(event_id, p, dest, _employer)
			elif p.position.distance_to(town.map.door_of(dest)) <= float(cfg["deliver_radius"]):
				p.carrying = false
				delivered += 1
				if town.work_events.is_waiting():
					town.work_events.call_off()
					town.message.emit(Content.say("work.follower_gone"))
				if town.state.clock.minutes - _picked_at > float(cfg["crate_minutes"]):
					late += 1
					Employment.add_trust(town.state, _employer.id, -float(trust["late_loss"]))
					town.message.emit(lines["late"])
				var left := int(cfg["crates_per_shift"]) - delivered
				if left <= 0 or town.state.clock.minutes >= _ends_at:
					stage = "pay"
					town.message.emit(Content.say("work.last_crate", {"employer": _employer.name}))
				else:
					stage = "load"
					town.message.emit(Content.say("work.delivered", {"left": left}))
				if _pending.get("when", "") == "delivery":
					var event_id: String = _pending["id"]
					_pending = {}
					town.work_events.fire(event_id, p, dest, _employer)
		"pay":
			if at_post:
				_finish(p)


## Picks up a crate and names where it goes (never twice in a row to the same
## building).
func _take_crate(p: Person) -> void:
	var targets: Array = Content.jobs[Content.economy["work"]["job"]]["carry_to"].duplicate()
	targets.erase(dest)
	dest = targets.pick_random()
	p.carrying = true
	_picked_at = town.state.clock.minutes
	stage = "deliver"
	_pending = town.work_events.roll(dest)
	if not _pending.is_empty():
		_pending["start"] = p.position.distance_to(town.map.door_of(dest))
	town.message.emit(Content.say("work.crate_for", {"place": town.map.label_of(dest)}))


## How far along the road to the door he is, 0 to 1.
func _road_travelled(p: Person) -> float:
	var start := float(_pending.get("start", 1.0))
	if start <= 1.0:
		return 1.0
	return 1.0 - p.position.distance_to(town.map.door_of(dest)) / start


## The crate in his arms is gone (dropped, stolen, handed over). He goes back
## to the post for another; what it costs him with the employer is up to the
## caller.
func lose_crate(p: Person) -> void:
	p.carrying = false
	lost += 1
	dest = ""
	_pending = {}
	town.work_events.call_off()
	stage = "pay" if town.state.clock.minutes >= _ends_at else "load"


func _finish(p: Person) -> void:
	var full := int(Content.economy["work"]["crates_per_shift"])
	var pay := earned()
	var lines: Dictionary = Content.dialogue["work"]
	var note := ""
	if lost > 0:
		note += String(lines["note_lost"]).replace("{n}", str(lost))
	if late > 0:
		note += String(lines["note_late"]).replace("{n}", str(late))
	if delivered >= full and lost == 0 and late == 0:
		# A full shift with nothing lost or late: he remembers it.
		Employment.add_trust(town.state, _employer.id, float(Content.economy["employer_trust"]["reliable_gain"]))
		note += lines["note_reliable"]
	var done := _on_done
	_reset_by_hand(p)
	if done.is_valid():
		done.call(pay, note)


## The pay for the crates delivered so far, less what the lost ones cost.
func earned() -> int:
	var full := int(Content.economy["work"]["crates_per_shift"])
	var pay := roundi(float(_pay) * minf(1.0, float(delivered) / float(full)))
	return maxi(0, pay - lost * int(Content.economy["work"]["lost_crate_pay"]))


## Ends a shift worked by hand before the pay is collected. Leaving work undone
## costs trust: he does not forget being left in the lurch. Whoever calls this
## pays what was earned.
func abandon(p: Person) -> void:
	if stage != "pay":
		Employment.add_trust(town.state, _employer.id, -float(Content.economy["employer_trust"]["give_up_loss"]))
	_reset_by_hand(p)


func _reset_by_hand(p: Person) -> void:
	active = false
	by_hand = false
	stage = ""
	dest = ""
	_pending = {}
	town.work_events.call_off()
	p.carrying = false
	_on_done = Callable()


## Whoever the player works for in this shift (by hand), or null.
func employer() -> Character:
	return _employer if by_hand else null


## Where the player is meant to go now, or null.
func objective_spot() -> Variant:
	if not by_hand:
		return null
	if stage == "deliver":
		return town.map.door_of(dest)
	return _post


## Real seconds left to deliver the crate in his arms before it is late (0 = late).
func seconds_left() -> int:
	var minutes := float(Content.economy["work"]["crate_minutes"]) - (town.state.clock.minutes - _picked_at)
	return maxi(0, ceili(minutes * float(Content.settings["day_length_seconds"]) / GameClock.MINUTES_PER_DAY))


## While someone waits to be unseen: how many can see the player.
func _follower_text() -> String:
	if not town.work_events.is_waiting() or town.player_node == null:
		return ""
	var eyes := town.witnesses.witnesses_of(town.player_node.position).size()
	var watchers := Content.say("hint.one_watcher") if eyes == 1 else Content.say("hint.many_watchers", {"count": eyes})
	return "\n" + Content.say("work.followed", {"watchers": watchers})


## What to tell the player about the shift (shown in the status panel).
func objective_text() -> String:
	if not by_hand:
		return ""
	var full := int(Content.economy["work"]["crates_per_shift"])
	match stage:
		"deliver":
			var text := Content.say("work.task_deliver", {"employer": _employer.name, "place": town.map.label_of(dest), "done": delivered, "full": full})
			var left := seconds_left()
			return text + "\n" + (Content.say("work.timer", {"seconds": left}) if left > 0 else Content.say("work.timer_late")) + _follower_text() + "\n" + Content.say("work.give_up_hint")
		"pay":
			return Content.say("work.task_pay", {"employer": _employer.name})
	return Content.say("work.task_load", {"employer": _employer.name, "done": delivered, "full": full}) + "\n" + Content.say("work.give_up_hint")
