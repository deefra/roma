class_name Memory
extends RefCounted
## What people remember, and what they think of the player because of it
## (GAME_DESIGN.md 4.6, 8.1).
##
## A memory is a small record of one incident from one person's point of view:
##   {"incident": "theft_3", "event": "theft", "by": "player", "victim": "titus_baker",
##    "day": 4, "how": "saw" | "heard" | "told", "paid": false, "from": "who told them"}
## "saw" = saw it happen, "heard" = heard the shouting, "told" = heard it as gossip.
## A law the player pushed is remembered the same way, with event "law" and
## "law": its id; its weight depends on the law and how it hits the person.
##
## Opinions are not stored: they are worked out from memories each time, so
## they change as memories spread and fade. Weights come from data/society.json.


## Adds a memory unless this person already knows about that incident.
static func add(c: Character, memory: Dictionary) -> bool:
	if knows_incident(c, memory["incident"]):
		return false
	c.memories.append(memory.duplicate())
	return true


static func knows_incident(c: Character, incident: String) -> bool:
	for m in c.memories:
		if m["incident"] == incident:
			return true
	return false


## True if this person knows of a theft by `actor`.
static func knows_theft_by(c: Character, actor: String) -> bool:
	return not worst_theft_by(c, actor).is_empty()


## The theft by `actor` this person feels most strongly about: one they were
## the victim of, then one they saw, then heard, then were told. {} if none.
static func worst_theft_by(c: Character, actor: String) -> Dictionary:
	var best := {}
	var best_rank := -1
	for m in c.memories:
		if m["event"] != "theft" or m["by"] != actor:
			continue
		var rank: int = {"told": 0, "heard": 1, "saw": 2}.get(m["how"], 0)
		if m["victim"] == c.id:
			rank = 3
		if rank > best_rank:
			best_rank = rank
			best = m
	return best


## Passes on what `from` knows to `to`, each memory with the given chance.
## Returns how many memories were passed on.
static func share(from: Character, to: Character, chance: float) -> int:
	var passed := 0
	for m in from.memories:
		if knows_incident(to, m["incident"]) or randf() >= chance:
			continue
		var told := m.duplicate()
		told["how"] = "told"
		told["from"] = from.id
		to.memories.append(told)
		passed += 1
	return passed


## Forgets memories older than `days`.
static func forget_old(c: Character, today: int, days: int) -> void:
	c.memories = c.memories.filter(func(m: Dictionary) -> bool: return today - int(m["day"]) <= days)


## What this person thinks of the player, from -100 to 100, based on what
## they remember. Being the client of a great man softens the judgement of
## people of lower standing than the patron.
static func opinion_of_player(state: GameState, c: Character) -> int:
	var weights: Dictionary = Content.society["opinion"]
	var bad := 0.0
	var good := 0.0
	for m in c.memories:
		if m["by"] != "player":
			continue
		var w := 0.0
		if m["event"] == "theft":
			if m["victim"] == c.id:
				w = float(weights["victim"])
			else:
				w = float(weights[m["how"]])
			if m.get("paid", false):
				w += float(weights["paid_back"])
			w = minf(w, 0.0)
		elif m["event"] == "law":
			w = law_weight(state, c, String(m.get("law", "")))
		if w < 0.0:
			bad += w
		else:
			good += w
	# A patron's protection softens bad opinions only.
	var patron: Character = state.npcs.get(state.player.patron)
	if patron != null and patron.standing > c.standing and c != patron:
		bad *= float(weights["client_protection"])
	return clampi(roundi(bad + good), -100, 100)


## How a law the player pushed changes this person's opinion of them right
## now (laws.json, reputation): more while it is in force and they are hungry.
static func law_weight(state: GameState, c: Character, law_id: String) -> float:
	var rep: Dictionary = law_reputation(law_id)
	if rep.is_empty() or rep.get("indifferent_roles", []).has(c.role):
		return 0.0
	var w := float(rep.get("knows", 0))
	if law_in_force(state, law_id):
		if rep.has("while_hungry") and c.hunger >= float(rep.get("hungry_at", 55)):
			w += float(rep["while_hungry"])
		w += float(rep.get("job_while_in_force", {}).get(c.job, 0))
	return w


static func law_reputation(law_id: String) -> Dictionary:
	for law: Dictionary in Content.laws["laws"]:
		if law["id"] == law_id:
			return law.get("reputation", {})
	return {}


static func law_in_force(state: GameState, law_id: String) -> bool:
	for m in state.measures:
		if m["law"] == law_id:
			return true
	return false


## The most recent law by `actor` this person remembers, or {} if none.
static func latest_law_by(c: Character, actor: String) -> Dictionary:
	var best := {}
	for m in c.memories:
		if m["event"] == "law" and m["by"] == actor and (best.is_empty() or int(m["day"]) >= int(best["day"])):
			best = m
	return best


## A memory loaded from a save file, with its numbers turned back into the
## right kinds (JSON stores every number as a decimal).
static func from_save(d: Dictionary) -> Dictionary:
	var m := {
		"incident": str(d.get("incident", "")),
		"event": str(d.get("event", "")),
		"by": str(d.get("by", "")),
		"victim": str(d.get("victim", "")),
		"day": int(d.get("day", 0)),
		"how": str(d.get("how", "told")),
		"paid": bool(d.get("paid", false)),
	}
	if d.has("from"):
		m["from"] = str(d["from"])
	if d.has("law"):
		m["law"] = str(d["law"])
	return m
