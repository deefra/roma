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
	return Content.schedule_receives(c.schedule)


## Everyone who holds a morning reception, in a fixed order. Worked out once
## per game, since who holds receptions does not change while it is played.
static func great_men(state: GameState) -> Array[Character]:
	if not state.great_men_known:
		state.great_men_cache = []
		for id: String in _sorted_ids(state):
			if receives_callers(state.npcs[id]):
				state.great_men_cache.append(state.npcs[id])
		state.great_men_known = true
	return state.great_men_cache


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
	var rng := DailyRng.make("call", c.id, state.clock.day_index())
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
static func reception_times(state: GameState, host_id: String, day: int = -1) -> Dictionary:
	var which := state.clock.day_index() if day < 0 else day
	var key := "%s:%d" % [host_id, which]
	if state.reception_cache.has(key):
		return state.reception_cache[key]
	if state.reception_cache.size() > 40:
		state.reception_cache.clear()  # old days are not needed again
	var cfg: Dictionary = Content.society["morning_calls"]
	var rng := DailyRng.make("reception", host_id, which)
	var hours: Array = cfg["doors_open"]
	var length: Array = cfg["reception_minutes"]
	var open := rng.randf_range(float(hours[0]), float(hours[1])) * 60.0
	var times := {"open": open, "close": open + rng.randf_range(float(length[0]), float(length[1]))}
	state.reception_cache[key] = times
	return times


## "before" the doors open, "open" while he receives, "over" afterwards.
static func reception_phase(state: GameState, host_id: String) -> String:
	var t := reception_times(state, host_id)
	var now := state.clock.minute_of_day()
	if now < float(t["open"]):
		return "before"
	return "open" if now < float(t["close"]) else "over"


## If the player's patron has learned of a theft by the player, the link ends
## and the player loses the standing it gave (society.json, patronage).
## Returns the patron's name if the link just ended, else "". Cheap: it only
## looks at one person, so it can be called every update.
static func end_link_if_thief(state: GameState) -> String:
	var p := state.player
	if p.patron == "" or not state.npcs.has(p.patron):
		return ""
	var patron: Character = state.npcs[p.patron]
	if not Memory.knows_theft_by(patron, "player"):
		return ""
	var cfg: Dictionary = Content.society["patronage"]
	p.patron = ""
	p.standing = maxi(0, p.standing - int(cfg["client_standing_bonus"]) - int(cfg["break_standing_loss"]))
	return patron.name


# ---------------------------------------------------------------------------
# What a great man asks at his reception (GAME_DESIGN.md 8.2 part 1)
# ---------------------------------------------------------------------------

## What this great man asks of the player at today's reception: "escort" (walk
## with him to the Forum), "summon" (be at his door tomorrow, only his clients),
## or "". Only someone he knows by sight, and far enough below him. Worked out
## from the man and the date, so it is the same all day.
static func patron_ask_for_today(state: GameState, host_id: String) -> String:
	var host: Character = state.npcs.get(host_id)
	if host == null or not Favours.open_promise(host).is_empty():
		return ""
	var stage := stage_of(state, host_id)
	if stage < Stage.KNOWN or host.standing - state.player.standing < int(Content.society["patronage"]["min_standing_gap"]):
		return ""
	var cfg: Dictionary = Content.society["patron_asks"]
	var rng := DailyRng.make("patron_ask", host_id, state.clock.day_index())
	var roll := rng.randf()
	if roll < float(cfg["escort_chance"]):
		return "escort"
	if stage == Stage.CLIENT and roll < float(cfg["escort_chance"]) + float(cfg["summon_chance"]):
		return "summon"
	return ""


# ---------------------------------------------------------------------------
# What a great man hears at his reception (GAME_DESIGN.md 8.2 part 3)
# ---------------------------------------------------------------------------

## A client of this great man has come to his reception. He may speak well of
## the player (a favour done him, or one he was asked to speak for) or against
## him (he was wronged). At most one good and one bad word at each reception.
## Returns "good", "bad", "both" or "" for what was said.
static func client_speaks(state: GameState, client: Character, host_id: String) -> String:
	if client.patron != host_id or not state.npcs.has(host_id):
		return ""
	var cfg: Dictionary = Content.society["call_in"]
	var today := state.clock.day_index()
	var good_key := "word:good:%s:%d" % [host_id, today]
	var bad_key := "word:bad:%s:%d" % [host_id, today]
	var said := ""
	if not state.flags.has(good_key):
		var sponsor_key := "sponsor:%s" % client.id
		var spoken_for := state.flags.has(sponsor_key)
		var gain := float(cfg["strong_word_gain"]) if spoken_for else 0.0
		if spoken_for:
			state.flags.erase(sponsor_key)
		for m in client.memories:
			if m["event"] == "favour" and m["by"] == "player" and m["victim"] == client.id and not m.get("spoken", false):
				m["spoken"] = true
				gain = maxf(gain, float(cfg["good_word_gain"]))
				break
		if gain > 0.0:
			state.flags[good_key] = true
			add_acquaintance(state, host_id, gain)
			said = "good"
	if not state.flags.has(bad_key):
		for m in client.memories:
			var wronged: bool = m["by"] == "player" and m["victim"] == client.id and not m.get("spoken", false) \
				and (m["event"] == "broken_promise" or m["event"] == "theft")
			if wronged:
				m["spoken"] = true
				state.flags[bad_key] = true
				add_acquaintance(state, host_id, -float(cfg["bad_word_drop"]))
				said = "both" if said == "good" else "bad"
				break
	return said


## Great men who have learned of a theft by the player, or a broken promise, know
## him less well, once for each incident. Run now and then (at midnight, and when
## a reception begins).
static func hear_bad_news(state: GameState) -> void:
	var drop := float(Content.society["call_in"]["bad_news_drop"])
	for host in great_men(state):
		for m in host.memories:
			if m["by"] != "player" or (m["event"] != "theft" and m["event"] != "broken_promise"):
				continue
			var key := "noted:%s:%s" % [host.id, m["incident"]]
			if state.flags.has(key):
				continue
			state.flags[key] = true
			add_acquaintance(state, host.id, -drop)


# ---------------------------------------------------------------------------
# How well a great man knows the player (GAME_DESIGN.md 8.2 part 3)
# ---------------------------------------------------------------------------

## The stages, in order. CLIENT is the actual link (the player's patron).
enum Stage { STRANGER, KNOWN, NOTICED, CLIENT }


## How well this great man knows the player (0 = not at all). Kept for the
## shows-in-his-greeting stages below; never shown as a number.
static func knowing(state: GameState, host_id: String) -> float:
	return float(state.player.acquaintance.get(host_id, {}).get("know", 0.0))


static func stage_of(state: GameState, host_id: String) -> Stage:
	if state.player.patron == host_id:
		return Stage.CLIENT
	var cfg: Dictionary = Content.society["acquaintance"]
	var k := knowing(state, host_id)
	if k >= float(cfg["noticed_at"]):
		return Stage.NOTICED
	return Stage.KNOWN if k >= float(cfg["known_at"]) else Stage.STRANGER


## Makes this great man know the player better (or worse, with a negative
## amount), and counts as contact today. Used by attending a reception now,
## and by good words and services in later steps.
static func add_acquaintance(state: GameState, host_id: String, amount: float) -> void:
	var cfg: Dictionary = Content.society["acquaintance"]
	var today := state.clock.day_index()
	var e: Dictionary = state.player.acquaintance.get(host_id, {"know": 0.0, "last_day": today, "attended_day": -1})
	e["know"] = clampf(float(e["know"]) + amount, 0.0, float(cfg["max"]))
	if amount > 0.0:
		e["last_day"] = today
	if float(e["know"]) <= 0.0 and int(e["attended_day"]) < 0:
		state.player.acquaintance.erase(host_id)
	else:
		state.player.acquaintance[host_id] = e


## The player is at this great man's door while he receives: he is known a
## little better, once a day. Returns true if it counted.
static func attend(state: GameState, host_id: String) -> bool:
	var today := state.clock.day_index()
	if int(state.player.acquaintance.get(host_id, {}).get("attended_day", -1)) == today:
		return false
	add_acquaintance(state, host_id, float(Content.society["acquaintance"]["attend_gain"]))
	state.player.acquaintance[host_id]["attended_day"] = today
	return true


## Runs at midnight: great men forget the faces of people who stay away.
static func fade_acquaintances(state: GameState) -> void:
	var cfg: Dictionary = Content.society["acquaintance"]
	var today := state.clock.day_index()
	for host_id: String in state.player.acquaintance.keys():
		var e: Dictionary = state.player.acquaintance[host_id]
		if today - int(e["last_day"]) <= int(cfg["fade_after_days"]):
			continue
		e["know"] = float(e["know"]) - float(cfg["fade_per_day"])
		if float(e["know"]) <= 0.0:
			state.player.acquaintance.erase(host_id)


static func _sorted_ids(state: GameState) -> Array:
	var ids: Array = state.npcs.keys()
	ids.sort()
	return ids
