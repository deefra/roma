class_name Escorts
extends RefCounted
## What a great man asks of someone he knows, at his morning reception
## (GAME_DESIGN.md 8.2 part 1, society.json, patron_asks): to walk with him
## down to the Forum (the escort, a bigger duty than calling), or to be at his
## door again tomorrow. Part of TownLife.
##
## Either is a promise like any other (systems/favours.gd): kept, it becomes a
## favour he owes the player and he knows him better; missed, it is a broken
## promise, remembered and spread like one.

var town: TownLife

## Asks open now: great man's id -> "escort" or "summon". He shows a gold "?".
var offers: Dictionary = {}
## An escort the player has accepted: {"host": id, "state": "waiting" | "walking", "slack": game minutes}, or {}.
## Not saved: a game loaded mid-walk leaves the promise to run out.
var walk: Dictionary = {}

## The day each great man's ask was last decided: id -> day.
var _decided: Dictionary = {}
## Great men to whom the player promised to come tomorrow: id -> true (for the toast when it fails).
var _summoned: Dictionary = {}
## Great men whose summons the player has just kept (so no "failed" message follows).
var _just_kept: Dictionary = {}
var _last_minutes := -1.0


func _init(t: TownLife) -> void:
	town = t


## Runs every frame with the player's figure.
func check(player_node: Person) -> void:
	var state := town.state
	var now := state.clock.minutes
	var today := state.clock.day_index()
	var reach := float(Content.society["acquaintance"]["attend_range"]) * 1.5
	for id: String in town.npcs:
		if not town.receptions.takes_clients(id):
			continue
		var host: Person = town.npcs[id]
		var receiving := town.receptions.is_receiving(id) and host.inside == ""
		if offers.has(id) and not receiving:
			close_offer(id)
		if receiving:
			if not offers.has(id) and int(_decided.get(id, -1)) != today and host.position.distance_to(player_node.position) <= reach:
				_decided[id] = today
				var kind := Patronage.patron_ask_for_today(state, id)
				if kind != "":
					offer(id, kind)
			_check_summon(id, player_node)
		if _summoned.has(id) and Favours.open_promise(state.npcs[id]).is_empty():
			_summoned.erase(id)
			if not _just_kept.has(id):
				_say("summon", "failed", id)
			_just_kept.erase(id)
	_watch_walk(player_node, now)
	_last_minutes = now



## The great man asks the player for something ("escort" or "summon").
func offer(host_id: String, kind: String) -> void:
	offers[host_id] = kind
	var host: Person = town.npcs.get(host_id)
	if host != null:
		host.asking = true
		host.queue_redraw()


func close_offer(host_id: String) -> void:
	offers.erase(host_id)
	var host: Person = town.npcs.get(host_id)
	if host != null:
		host.asking = false
		host.queue_redraw()


## The player says yes. False if he has a promise to this man open already.
func accept(host_id: String) -> bool:
	var state := town.state
	var kind: String = offers.get(host_id, "")
	var cfg: Dictionary = Content.society["patron_asks"]
	if kind == "" or not state.npcs.has(host_id):
		return false
	var today := state.clock.day_index()
	var due: float
	if kind == "escort":
		due = float(today) * GameClock.MINUTES_PER_DAY + float(Patronage.reception_times(state, host_id)["close"]) + float(cfg["escort_due_minutes"])
	else:
		due = float(today + 1) * GameClock.MINUTES_PER_DAY + float(Patronage.reception_times(state, host_id, today + 1)["close"])
	if not Favours.promise(state, state.npcs[host_id], kind, due):
		return false
	close_offer(host_id)
	if kind == "escort":
		walk = {"host": host_id, "state": "waiting", "slack": 0.0}
	else:
		_summoned[host_id] = true
	return true


## The reception is over. If the player has promised to walk this man to the
## Forum, he sets out for it now; returns true if so.
func take_leaving(host_id: String) -> bool:
	if walk.is_empty() or walk["host"] != host_id or walk["state"] != "waiting":
		return false
	walk["state"] = "walking"
	walk["slack"] = 0.0
	return true


## He has got to the Forum.
func arrived(host_id: String) -> void:
	if walk.is_empty() or walk["host"] != host_id or walk["state"] != "walking":
		return
	var host: Person = town.npcs[host_id]
	var near := town.player_node != null and host.position.distance_to(town.player_node.position) <= float(Content.society["patron_asks"]["escort_range"]) * 1.3
	if near:
		_finish("escort", host_id)
		walk.clear()
	else:
		_fail(host_id)


## While they walk, the player has to keep up with him.
func _watch_walk(player_node: Person, now: float) -> void:
	if walk.is_empty():
		return
	var host_id: String = walk["host"]
	if Favours.open_promise(town.state.npcs[host_id]).is_empty():
		walk.clear()
		return
	if walk["state"] != "walking":
		return
	var host: Person = town.npcs[host_id]
	if host.position.distance_to(player_node.position) <= float(Content.society["patron_asks"]["escort_range"]):
		walk["slack"] = 0.0
		return
	if _last_minutes >= 0.0:
		walk["slack"] = float(walk["slack"]) + maxf(0.0, now - _last_minutes)
	if float(walk["slack"]) > float(Content.society["patron_asks"]["escort_slack_minutes"]):
		_fail(host_id)


## "Be at my door tomorrow": the player is there while he receives.
func _check_summon(host_id: String, player_node: Person) -> void:
	var state := town.state
	var host_char: Character = state.npcs[host_id]
	var m := Favours.open_promise(host_char)
	if m.is_empty() or m.get("kind", "") != "summon" or int(m["day"]) >= state.clock.day_index():
		return
	if town.npcs[host_id].position.distance_to(player_node.position) <= float(Content.society["acquaintance"]["attend_range"]):
		_just_kept[host_id] = true
		_finish("summon", host_id)


func _finish(kind: String, host_id: String) -> void:
	var state := town.state
	Favours.keep_promise(state.npcs[host_id])
	Patronage.add_acquaintance(state, host_id, float(Content.society["patron_asks"][kind + "_gain"]))
	_say(kind, "done", host_id)


func _fail(host_id: String) -> void:
	var state := town.state
	Favours.break_promise(state.npcs[host_id])
	Patronage.hear_bad_news(state)
	walk.clear()
	_say("escort", "failed", host_id)


func _say(kind: String, what: String, host_id: String) -> void:
	var patron: Character = town.state.npcs[host_id]
	town.message.emit(String(Content.dialogue["patron_asks"][kind][what]).replace("{patron}", patron.name))
