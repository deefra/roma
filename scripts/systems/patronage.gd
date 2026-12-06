class_name Patronage
extends RefCounted
## Patrons, clients and the morning calls (GAME_DESIGN.md 8.2,
## research/patronage.md). Numbers are in data/society.json, morning_calls.
##
## - Who is a client of whom is drawn at random when a new game starts, and
##   saved with the game. A fixed "patron" in people.json skips the draw.
## - Each morning some townspeople call on a great man: clients on their
##   patron, others now and then on a great man of their choosing.

## Set once the clients have been drawn (older saves get their draw on loading).
const DRAWN_FLAG := "clients_drawn"


## True if this person holds a morning reception (their routine includes "receive").
static func receives_callers(c: Character) -> bool:
	for s: Dictionary in Content.schedules.get(c.schedule, []):
		if s["do"] == "receive":
			return true
	return false


## Everyone who holds a morning reception, in a fixed order.
static func great_men(state: GameState) -> Array[Character]:
	var list: Array[Character] = []
	for id: String in _sorted_ids(state):
		if receives_callers(state.npcs[id]):
			list.append(state.npcs[id])
	return list


## True if this person could go calling in the morning: a free man whose
## routine leaves time for it (morning_calls, caller_schedules and caller_sex).
static func can_call(c: Character) -> bool:
	var cfg: Dictionary = Content.society["morning_calls"]
	return c.status == "free" and c.sex == cfg["caller_sex"] and cfg["caller_schedules"].has(c.schedule)


## Draws who is whose client for a new game. Every great man gets at least one
## client if anyone fits; about client_share of the possible callers become
## clients; the standing gap must be big enough (patronage, min_standing_gap).
static func draw_clients(state: GameState) -> void:
	state.flags[DRAWN_FLAG] = true
	var cfg: Dictionary = Content.society["morning_calls"]
	var gap := int(Content.society["patronage"]["min_standing_gap"])
	var greats := great_men(state)
	var free: Array[Character] = []
	for id: String in _sorted_ids(state):
		var c: Character = state.npcs[id]
		if can_call(c) and c.patron == "":
			free.append(c)
	free.shuffle()
	var wanted := roundi(free.size() * float(cfg["client_share"]))
	var made := 0
	# First one client for each great man, so no door stands empty...
	for great in greats:
		for c in free:
			if c.patron == "" and great.standing - c.standing >= gap:
				c.patron = great.id
				made += 1
				break
	# ...then more, each with a great man picked at random among those far enough above him.
	for c in free:
		if made >= wanted:
			break
		if c.patron != "":
			continue
		var options := greats.filter(func(g: Character) -> bool: return g.standing - c.standing >= gap)
		if options.is_empty():
			continue
		c.patron = options.pick_random().id
		made += 1


## The great man this person calls on this morning, or "" if he doesn't.
## Worked out from the person and the date, so it stays the same all day and
## after loading a save.
static func calls_on_today(state: GameState, c: Character) -> String:
	if not can_call(c):
		return ""
	# Someone has to mind the business: a stand-in stays when his master calls.
	var master := Content.stands_in_for(c.id)
	if master != "" and state.npcs.has(master) and calls_on_today(state, state.npcs[master]) != "":
		return ""
	var cfg: Dictionary = Content.society["morning_calls"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("call:%s:%d" % [c.id, state.clock.day_index()])
	var roll := rng.randf()
	if c.patron != "" and state.npcs.has(c.patron):
		return c.patron if roll < float(cfg["client_call_chance"]) else ""
	if roll >= float(cfg["other_call_chance"]):
		return ""
	var greats := great_men(state)
	if greats.is_empty():
		return ""
	return greats[rng.randi_range(0, greats.size() - 1)].id


## When this great man's doors open and close today, as minutes of the day:
## {"open": minute, "close": minute} (morning_calls, doors_open and
## reception_minutes). Worked out from the man and the date, so it stays the
## same all day and after loading a save.
static func reception_times(state: GameState, host_id: String) -> Dictionary:
	var cfg: Dictionary = Content.society["morning_calls"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("reception:%s:%d" % [host_id, state.clock.day_index()])
	var hours: Array = cfg["doors_open"]
	var length: Array = cfg["reception_minutes"]
	var open := rng.randf_range(float(hours[0]), float(hours[1])) * 60.0
	return {"open": open, "close": open + rng.randf_range(float(length[0]), float(length[1]))}


## "before" the doors open, "open" while he receives, "over" afterwards.
static func reception_phase(state: GameState, host_id: String) -> String:
	var t := reception_times(state, host_id)
	var now := fmod(state.clock.minutes, GameClock.MINUTES_PER_DAY)
	if now < float(t["open"]):
		return "before"
	return "open" if now < float(t["close"]) else "over"


static func _sorted_ids(state: GameState) -> Array:
	var ids: Array = state.npcs.keys()
	ids.sort()
	return ids
