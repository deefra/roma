class_name WorkEvents
extends RefCounted
## Things that happen to the player on the road while carrying crates by hand
## (GAME_DESIGN.md 8.3 part 3). The events themselves, with their choices and
## what each does, are data (data/work_events.json); this is what rolls for
## them, shows them and carries out what the player chose.
## Part of TownLife; started from PlayerWork.

var town: TownLife
## How many events there have been in this shift.
var shift_events := 0
## A choice agreed to that waits until nobody can see: [event id, choice], or [].
var _waiting: Array = []

## What the event being shown is about: the player's figure, the building the
## crate goes to, the employer, and (for word to carry) the master and target.
var _ctx := {}


func _init(t: TownLife) -> void:
	town = t


## Rolls for an event for the crate just taken, bound for building `dest`.
## Returns {"id", "when", "at"} (at: how far along the road, 0 to 1), or {}.
func roll(dest: String) -> Dictionary:
	var cfg: Dictionary = Content.work_events
	if shift_events >= int(cfg["max_per_shift"]) or randf() >= float(cfg["chance_per_crate"]):
		return {}
	var ids: Array = []
	var total := 0.0
	for id: String in cfg["events"]:
		if _possible(id, dest):
			ids.append(id)
			total += float(cfg["events"][id]["weight"])
	if ids.is_empty():
		return {}
	var pick := randf() * total
	var chosen: String = ids[ids.size() - 1]
	for id: String in ids:
		pick -= float(cfg["events"][id]["weight"])
		if pick <= 0.0:
			chosen = id
			break
	return {"id": chosen, "when": cfg["events"][chosen]["when"], "at": randf_range(float(cfg["event_position"][0]), float(cfg["event_position"][1]))}


func _possible(id: String, dest: String) -> bool:
	var ev: Dictionary = Content.work_events["events"][id]
	if ev.get("needs", "") == "great_house":
		var master := master_of(dest)
		return master != null and Favours.open_promise(master).is_empty() and not other_houses(master).is_empty()
	return true


## The great man who lives in this building, or null.
func master_of(building: String) -> Character:
	for g in Patronage.great_men(town.state):
		if g.home == building:
			return g
	return null


## The buildings of the other great men.
func other_houses(master: Character) -> Array[String]:
	var houses: Array[String] = []
	for g in Patronage.great_men(town.state):
		if g != master and g.home != "":
			houses.append(g.home)
	return houses


## Can this event happen here? Crimes keep away from watching eyes.
func quiet_enough(id: String, pos: Vector2) -> bool:
	var ev: Dictionary = Content.work_events["events"][id]
	return not ev.has("max_watchers") or town.witnesses.witnesses_of(pos).size() <= int(ev["max_watchers"])


## Is someone following the player until nobody can see?
func is_waiting() -> bool:
	return not _waiting.is_empty()


func call_off() -> void:
	_waiting = []


## Every frame with a crate in his arms: if nobody can see now, what was
## agreed happens.
func check_unseen(p: Person) -> void:
	if is_waiting() and town.witnesses.witnesses_of(p.position).is_empty():
		var agreed := _waiting
		_waiting = []
		_carry_out(agreed[0], agreed[1])


## Shows this event to the player, who is at `p`'s position with a crate bound
## for `dest`, working for `employer`.
func fire(id: String, p: Person, dest: String, employer: Character) -> void:
	var ev: Dictionary = Content.work_events["events"][id]
	shift_events += 1
	_ctx = {"p": p, "dest": dest, "employer": employer, "master": master_of(dest), "target": ""}
	if ev.get("needs", "") == "great_house":
		_ctx["target"] = other_houses(_ctx["master"]).pick_random()
	var options: Array = []
	for i in ev["choices"].size():
		options.append({"label": ev["choices"][i]["label"], "call": _choose.bind(id, i)})
	town.work_event.emit(_fill(ev["title"]), _fill(ev["text"]), options, ev["leave"], _choose.bind(id, int(ev["default"])))


func _choose(id: String, index: int) -> void:
	var choice: Dictionary = Content.work_events["events"][id]["choices"][index]
	if choice.has("wait_unseen"):
		_waiting = [id, index]
		town.work_event.emit("", _fill(choice["wait_unseen"]), [], Content.say("game.go_on"), Callable())
		return
	_carry_out(id, index)


func _carry_out(id: String, index: int) -> void:
	var choice: Dictionary = Content.work_events["events"][id]["choices"][index]
	for outcome: Dictionary in choice["outcomes"]:
		if randf() >= float(outcome.get("chance", 1.0)):
			continue
		var extra := ""
		for effect: Dictionary in outcome["do"]:
			extra += _apply(effect)
		town.work_event.emit("", _fill(outcome["result"], extra), [], Content.say("game.go_on"), Callable())
		return


## Carries out one effect. Returns text for {extra}, if it has any.
func _apply(effect: Dictionary) -> String:
	var state := town.state
	var employer: Character = _ctx["employer"]
	var key: String = effect.keys()[0]
	match key:
		"money":
			state.player.money += int(effect[key])
			Journal.money(state, null, state.player, int(effect[key]), "something on the road")
		"trust":
			Employment.add_trust(state, employer.id, float(effect[key]))
		"lose_crate":
			town.player_work.lose_crate(_ctx["p"])
		"staged":
			_staged(employer)
		"popularity":
			state.player.popularity = clampi(state.player.popularity + int(effect[key]), 0, 100)
		"loaf":
			state.player.loaves = mini(state.player.loaves + int(effect[key]), int(Content.society["favours"]["player_max_loaves"]))
		"message":
			_start_message()
		"rumour":
			return _rumour()
	return ""


## The staged robbery: the employer is cheated. Trust drops, more each time;
## anyone who sees the handover remembers a fraud on him.
func _staged(employer: Character) -> void:
	var state := town.state
	var cfg: Dictionary = Content.work_events["staged"]
	var record: Dictionary = state.player.work_record.get(employer.id, {"staged": 0})
	Employment.add_trust(state, employer.id, -(float(cfg["trust_loss"]) + float(cfg["repeat_extra"]) * int(record["staged"])))
	record["staged"] = int(record["staged"]) + 1
	state.player.work_record[employer.id] = record
	state.incident_counter += 1
	var memory := Memory.make("fraud_%d" % state.incident_counter, "fraud", "player", employer.id, state.clock.day_index(), "saw")
	for w in town.witnesses.witnesses_of((_ctx["p"] as Person).position):
		Memory.add(w.record, memory)


## Promises the master of the house to carry word to the target house.
func _start_message() -> void:
	var master: Character = _ctx["master"]
	var cfg: Dictionary = Content.work_events["message"]
	if master == null or _ctx["target"] == "":
		return
	if Favours.promise(town.state, master, "message", town.state.clock.minutes + float(cfg["minutes"])):
		Favours.open_promise(master)["target"] = _ctx["target"]


## Something overheard: a client at his patron's door, or idle talk.
func _rumour() -> String:
	var lines: Dictionary = Content.work_events["rumour_lines"]
	var pairs: Array[Character] = []
	for c: Character in town.state.npcs.values():
		if c.patron != "" and town.state.npcs.has(c.patron):
			pairs.append(c)
	if pairs.is_empty():
		return lines["quiet"]
	var client: Character = pairs.pick_random()
	return String(lines["client"]).replace("{client}", client.name).replace("{patron}", town.state.npcs[client.patron].name)


## Every frame: has the player reached the door he promised to carry word to?
func check_message(p: Person) -> void:
	var state := town.state
	var reach := float(Content.economy["work"]["deliver_radius"]) * 1.5
	for g in Patronage.great_men(state):
		var m := Favours.open_promise(g)
		if m.is_empty() or m.get("kind", "") != "message":
			continue
		if p.position.distance_to(town.map.door_of(String(m["target"]))) <= reach:
			Favours.keep_promise(g)
			Patronage.add_acquaintance(state, g.id, float(Content.work_events["message"]["acquaintance_gain"]))
			town.message.emit(Content.say("talk.message_passed", {"patron": g.name}))


func _fill(text: String, extra: String = "") -> String:
	var master: Character = _ctx.get("master")
	var employer: Character = _ctx.get("employer")
	return text.replace("{house}", town.map.label_of(_ctx.get("dest", ""))) \
		.replace("{master}", master.name if master != null else "") \
		.replace("{target}", town.map.label_of(_ctx.get("target", ""))) \
		.replace("{employer}", employer.name if employer != null else "") \
		.replace("{extra}", extra)
