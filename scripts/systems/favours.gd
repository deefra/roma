class_name Favours
extends RefCounted
## Favours the player does for people, and promises to do them (GAME_DESIGN.md
## 8.2 part 1). Numbers are in data/society.json, favours; how much each kind
## of memory counts is in society.json, events.
##
## A favour is remembered like a theft, but as something good, by the person
## helped, and spreads by the same gossip. That person "owes you one" until you
## call it in (step 5). A promise ("by evening") is a memory too, kept private
## by the person promised; kept, it becomes a favour; missed, a broken promise,
## which is remembered and spreads.


## The player did this person a favour (kind: "loaf", "coins" or "hand").
## `loan` is the money lent, to be repaid later if they can.
static func do_favour(state: GameState, asker: Character, kind: String, loan: int = 0) -> void:
	state.incident_counter += 1
	var memory := _memory(state, asker, "favour_%d" % state.incident_counter, "favour", kind)
	memory["owed"] = true
	if loan > 0:
		var days: Array = Content.society["favours"]["repay_after_days"]
		memory["loan"] = loan
		memory["repay_day"] = state.clock.day_index() + randi_range(int(days[0]), int(days[1]))
	Memory.add(asker, memory)


## The player promises this person a favour by evening. False if the player
## has already a promise to them open.
static func promise(state: GameState, asker: Character, kind: String, due_minute: float = -1.0) -> bool:
	if not open_promise(asker).is_empty():
		return false
	state.incident_counter += 1
	var memory := _memory(state, asker, "favour_%d" % state.incident_counter, "promise", kind)
	var due_hour := float(Content.society["favours"]["promise_due_hour"])
	memory["due"] = due_minute if due_minute >= 0.0 else float(state.clock.day_index()) * GameClock.MINUTES_PER_DAY + due_hour * 60.0
	state.next_promise_due = minf(state.next_promise_due, float(memory["due"]))
	Memory.add(asker, memory)
	return true


## Every promise the player has open: [{"who": name, "kind": ..., "due": game minute}].
static func open_promises(state: GameState) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for c: Character in state.npcs.values():
		var m := open_promise(c)
		if not m.is_empty():
			list.append({"who": c.name, "kind": m.get("kind", ""), "due": float(m.get("due", 0.0)), "target": m.get("target", "")})
	return list


## The promise the player has open with this person, or {} (the memory itself).
static func open_promise(asker: Character) -> Dictionary:
	for m in asker.memories:
		if m["event"] == "promise" and m["by"] == "player":
			return m
	return {}


## The player keeps the promise: it becomes a favour done.
static func keep_promise(asker: Character) -> void:
	var m := open_promise(asker)
	if m.is_empty():
		return
	m["event"] = "favour"
	m["owed"] = true
	m.erase("due")


## The player gave up on the promise: it is a broken promise now.
static func break_promise(asker: Character) -> void:
	var m := open_promise(asker)
	if m.is_empty():
		return
	m["event"] = "broken_promise"
	m.erase("due")


## Promises not kept by their time become broken promises. Runs every frame, but
## only looks at the memories when some promise may have come due.
static func break_overdue(state: GameState) -> void:
	if state.clock.minutes < state.next_promise_due:
		return
	var next := INF
	for c: Character in state.npcs.values():
		for m in c.memories:
			if m["event"] != "promise":
				continue
			var due := float(m.get("due", INF))
			if state.clock.minutes >= due:
				m["event"] = "broken_promise"
				m.erase("due")
			else:
				next = minf(next, due)
	state.next_promise_due = next


## Whether this person would do the player a favour now: "owes" (he owes the
## player one, which will be used up), "likes" (thinks well enough of him), or ""
## (no). society.json, call_in.
static func willing(state: GameState, c: Character) -> String:
	if owed_count(c) > 0:
		return "owes"
	if Memory.opinion_of_player(state, c) >= int(Content.society["call_in"]["opinion_bar"]):
		return "likes"
	return ""


## Uses up one favour this person owed the player.
static func use_up_favour(c: Character) -> void:
	for m in c.memories:
		if m["event"] == "favour" and m["by"] == "player" and m.get("owed", false) and m["victim"] == c.id:
			m["owed"] = false
			return


## "Say nothing of this": this person keeps what they know of the player's
## thefts to themselves from now on. They still know it, and think what they think.
static func silence_thefts(c: Character) -> void:
	for m in c.memories:
		if m["event"] == "theft" and m["by"] == "player":
			m["silenced"] = true


## How many favours the player did this person that are still owed.
static func owed_count(c: Character) -> int:
	var n := 0
	for m in c.memories:
		if m["event"] == "favour" and m["by"] == "player" and m.get("owed", false) and m["victim"] == c.id:
			n += 1
	return n


## True if this person owes the player a loan that is due back and they can pay it.
static func loan_due(state: GameState, c: Character) -> bool:
	return not _due_loan(state, c).is_empty()


## A loan the player made this person that is due back and that they can pay.
## Returns how much they hand over (0 if none) and settles it.
static func repay_due(state: GameState, c: Character) -> int:
	var m := _due_loan(state, c)
	if m.is_empty():
		return 0
	var amount := int(m["loan"])
	c.money -= amount
	state.player.money += amount
	Journal.money(state, c, state.player, amount, "paying back your loan")
	m["loan"] = 0
	return amount


static func _due_loan(state: GameState, c: Character) -> Dictionary:
	for m in c.memories:
		if m["event"] != "favour" or m["by"] != "player" or m["victim"] != c.id or int(m.get("loan", 0)) <= 0:
			continue
		if state.clock.day_index() >= int(m.get("repay_day", 0)) and c.money >= int(m["loan"]):
			return m
	return {}


## The latest favour, or broken promise, by the player that this person
## remembers, or {} if none. The one done to them comes first.
static func latest_by_player(c: Character, kinds: Array) -> Dictionary:
	var best := {}
	var best_rank := -1
	for m in c.memories:
		if m["by"] != "player" or not kinds.has(m["event"]):
			continue
		var rank := int(m["day"]) * 2 + (1 if m["victim"] == c.id else 0)
		if rank > best_rank:
			best_rank = rank
			best = m
	return best


static func _memory(state: GameState, asker: Character, incident: String, event: String, kind: String) -> Dictionary:
	return Memory.make(incident, event, "player", asker.id, state.clock.day_index(), "to_me", {"kind": kind})
