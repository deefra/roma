class_name Memory
extends RefCounted
## What people remember, and what they think of the player because of it
## (GAME_DESIGN.md 4.6, 8.1).
##
## A memory is a small record of one incident from one person's point of view:
##   {"incident": "theft_3", "event": "theft", "by": "player", "victim": "titus_baker",
##    "day": 4, "how": "saw" | "heard" | "told", "paid": false, "from": "who told them"}
## "saw" = saw it happen, "heard" = heard the shouting, "told" = heard it as gossip.
## A favour the player did is remembered too (event "favour", "kind": "loaf" |
## "coins" | "hand", "owed": true until called in, and for coins "loan" and
## "repay_day"). A promise to do one is event "promise" with "due" (game minute);
## kept it becomes a favour, missed it becomes "broken_promise" (systems/favours.gd).
## A fraud on an employer (the staged robbery, world/work_events.gd) is event
## "fraud": "victim" is the employer; he loses trust once he learns of it
## ("counted": true afterwards).
## A law the player pushed is remembered the same way, with event "law" and
## "law": its id; its weight depends on the law and how it hits the person.
##
## Opinions are not stored: they are worked out from memories each time, so
## they change as memories spread and fade. How much each kind of memory
## counts is set in data/society.json, events.

## The kinds of event the game creates memories of. Each must be described
## in society.json, events (checked when the game starts).
const EVENT_KINDS: Array[String] = ["theft", "law", "favour", "promise", "broken_promise", "fraud", "defaulted"]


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
		# A promise is between two people; it only spreads once it is kept or broken.
		if m["event"] == "promise" or m.get("silenced", false) or knows_incident(to, m["incident"]) or randf() >= chance:
			continue
		var told := m.duplicate()
		told.erase("silenced")
		told.erase("spoken")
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
	var bad := 0.0
	var good := 0.0
	for m in c.memories:
		if m["by"] != "player":
			continue
		var w := memory_weight(state, c, m)
		if w < 0.0:
			bad += w
		else:
			good += w
	# A patron's protection softens bad opinions only.
	var patron: Character = state.npcs.get(state.player.patron)
	if patron != null and patron.standing > c.standing and c != patron:
		bad *= float(Content.society["opinion"]["client_protection"])
	return clampi(roundi(bad + good), -100, 100)


## How much one memory changes this person's opinion of whoever did it
## (society.json, events). Negative = they think worse of them.
static func memory_weight(state: GameState, c: Character, m: Dictionary) -> float:
	var kind: Dictionary = Content.society["events"].get(m["event"], {})
	if kind.is_empty():
		return 0.0
	if kind.get("from_law_data", false):
		return law_weight(state, c, String(m.get("law", "")))
	var how: String = "to_me" if m["victim"] == c.id else m["how"]
	var w := float(kind.get(how, 0.0))
	if m.get("paid", false):
		w += float(kind.get("if_paid", 0.0))
	if kind.has("never_above"):
		w = minf(w, float(kind["never_above"]))
	return w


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


## Every field a memory can have, and its kind. Saving and loading go by this
## table, so a new field only has to be listed here to survive a save (it used
## to need a matching line in the loader, and was lost silently without one).
## Always present: incident, event, by, victim, day, how, paid.
const FIELDS := {
	"incident": "string", "event": "string", "by": "string", "victim": "string",
	"day": "int", "how": "string", "paid": "bool",
	"from": "string",  # who told them
	"law": "string",  # event "law": the law's id
	"kind": "string", "target": "string",  # favours and promises (favours.gd, work_events.gd)
	"due": "float",  # a promise: game minute it is due
	"loan": "int", "repay_day": "int",  # a favour of coins: the loan, and the day it is due back
	"owed": "bool",  # a favour not yet called in
	"silenced": "bool", "spoken": "bool", "counted": "bool",  # already kept quiet / spoken of / counted
}


## A new memory of one incident. `extra` holds any other fields from FIELDS.
static func make(incident: String, event: String, by: String, victim: String, day: int, how: String, extra: Dictionary = {}) -> Dictionary:
	var m := {"incident": incident, "event": event, "by": by, "victim": victim, "day": day, "how": how, "paid": false}
	m.merge(extra, true)
	return m


## A memory loaded from a save file, with its numbers turned back into the
## right kinds (JSON stores every number as a decimal). Fields the table does
## not know are kept as they are, and reported, rather than dropped.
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
	for key: String in d:
		if m.has(key):
			continue
		match FIELDS.get(key, ""):
			"string":
				m[key] = str(d[key])
			"int":
				m[key] = int(d[key])
			"float":
				m[key] = float(d[key])
			"bool":
				m[key] = bool(d[key])
			_:
				push_warning("[Memory] unknown field \"%s\" in a saved memory; keeping it as it is. Add it to Memory.FIELDS." % key)
				m[key] = d[key]
	return m
