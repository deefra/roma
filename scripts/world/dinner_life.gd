class_name DinnerLife
extends RefCounted
## A dinner's day on the map (GAME_DESIGN.md 8.5): the household's servant, and
## porters hired for a big order, fetch the food stall by stall; in the evening
## the guests walk over, go in, and later go home. Part of TownLife. The rules
## are in systems/dinners.gd.
##
## While someone is here their daily routine waits (Routines.follow asks
## is_busy). Nothing relies on being told when a walk ends, so another part of
## the game can borrow someone for a moment without losing the errand.

var town: TownLife
## Runners by id: {"dinner", "stage": "idle" / "out" / "back", "good", "spot"}.
var _runners: Dictionary = {}
## Guests by id: the dinner they have set out for.
var _guests: Dictionary = {}


func _init(t: TownLife) -> void:
	town = t


func is_busy(id: String) -> bool:
	return _runners.has(id) or _guests.has(id)


## For the I key, or "".
func doing_text(id: String) -> String:
	if _runners.has(id):
		return "shopping for %s's dinner" % town.state.npcs[_runners[id]["dinner"]["host"]].name
	if _guests.has(id):
		return "dining with %s" % town.state.npcs[_guests[id]["host"]].name
	return ""


## Runs every frame.
func check() -> void:
	var state := town.state
	var cfg: Dictionary = Content.dinners
	var today := state.clock.day_index()
	var hour := state.clock.hour()
	for d in Dinners.on_day(state, today):
		if hour >= int(cfg["shop_from_hour"]) and hour < int(cfg["shop_until_hour"]):
			_send_runners(d, hour)
		elif hour >= int(cfg["arrive_hour"]) and hour < int(cfg["leave_hour"]):
			_call_guests(d)
			if hour > int(cfg["arrive_hour"]):
				Dinners.serve(state, d)
	for id: String in _runners.keys():
		_run(id)
	for id: String in _guests.keys():
		var d: Dictionary = _guests[id]
		if int(d["day"]) != today or hour >= int(cfg["leave_hour"]):
			_guests.erase(id)
			_let_go(id)


## Puts the servant on the errand, and hires porters once the morning's work has
## been given out.
func _send_runners(d: Dictionary, hour: int) -> void:
	if Dinners.filled(d) >= 1.0:
		return
	var state := town.state
	var servant := _servant_of(d["host"])
	if servant != "" and not is_busy(servant) and not town.asks.is_busy(servant):
		_start_running(servant, d)
	if hour <= int(Content.dinners["shop_from_hour"]):
		return
	for id: String in d["porters"]:
		# Hired before (or before a load): back to it.
		if not is_busy(id):
			_start_running(id, d)
	for id: String in town.npcs:
		if d["porters"].size() >= Dinners.porters_wanted(d):
			break
		var c: Character = state.npcs[id]
		var act := town.activity(id)
		if Content.jobs.get(c.job, {}).has("hire_chance") and act.do == "work" and not act.hired and not act.is_committed() and not is_busy(id) and not town.asks.is_busy(id):
			Dinners.hire_porter(state, d, c)
			_start_running(id, d)


func _start_running(id: String, d: Dictionary) -> void:
	_runners[id] = {"dinner": d, "stage": "idle", "good": "", "spot": Vector2.ZERO}


func _run(id: String) -> void:
	var r: Dictionary = _runners[id]
	var d: Dictionary = r["dinner"]
	var p: Person = town.npcs.get(id)
	if p == null or town.asks.is_busy(id):
		return
	var state := town.state
	var over: bool = int(d["day"]) != state.clock.day_index() or state.clock.hour() >= int(Content.dinners["shop_until_hour"])
	var home: Vector2 = town.map.door_of(state.npcs[d["host"]].home)
	match r["stage"]:
		"idle":
			var good := "" if over else _next_good(d, id)
			if good != "":
				r["stage"] = "out"
				r["good"] = good
				r["spot"] = town.map.stall_queue_slot(_stall_of(good), 0)
				p.travel_to(r["spot"])
			elif over or Dinners.filled(d) >= 1.0:
				_runners.erase(id)
				_let_go(id)
		"out":
			if _arrived(p, r["spot"]):
				if _on_sale(r["good"]) and Dinners.buy(state, d, r["good"], int(Content.dinners["load"])) > 0:
					p.carrying = true
				r["stage"] = "back"
				r["spot"] = home
				p.travel_to(home)
		"back":
			if _arrived(p, r["spot"]):
				p.carrying = false
				r["stage"] = "idle"


## True once there. Sets them walking again if something stopped them.
func _arrived(p: Person, spot: Vector2) -> bool:
	if p.is_travelling():
		return false
	if p.position.distance_to(spot) <= 12.0:
		return true
	p.travel_to(spot)
	return false


## Something still needed that can be bought now, or "". Runners start at
## different places in the list, so they do not all go to one stall.
func _next_good(d: Dictionary, id: String) -> String:
	var goods: Array = d["needs"].keys()
	var first := maxi(0, d["porters"].find(id) + 1)
	for i in goods.size():
		var good: String = goods[(first + i) % goods.size()]
		if Dinners.missing(d, good) > 0 and _on_sale(good):
			return good
	return ""


func _on_sale(good: String) -> bool:
	if good == "bread":
		return town.bread.is_open() and town.state.bread().stock > 0
	return town.stalls.is_open(good) and town.state.goods[good].stock > 0


func _stall_of(good: String) -> String:
	return town.bread.counter_id() if good == "bread" else String(Content.goods[good]["sold_at"])


## The enslaved servant of the host's household, or "".
func _servant_of(host: String) -> String:
	for id: String in town.npcs:
		var c: Character = town.state.npcs[id]
		if c.owner == host and c.job == "household_slave":
			return id
	return ""


func _call_guests(d: Dictionary) -> void:
	var host: Character = town.state.npcs[d["host"]]
	var door: Vector2 = town.map.door_of(host.home)
	for id: String in d["guests"]:
		var p: Person = town.npcs.get(id)
		# Someone out protesting does not leave it for a dinner.
		if p == null or town.asks.is_busy(id) or town.activity(id).protest:
			continue
		if not _guests.has(id):
			_guests[id] = d
			town.bread.leave_queue(p)
		if p.inside != host.home and _arrived(p, door):
			p.go_inside(host.home)


## Back to the daily routine, which starts the current step afresh.
func _let_go(id: String) -> void:
	var p: Person = town.npcs.get(id)
	if p != null:
		p.carrying = false
	town.doing.erase(id)
