class_name Porters
extends RefCounted
## Goods carried across the map: a boat's load from the quay into the dealer's
## store, and what a business has bought from there to its own door. When things
## are bought and shipped is decided in systems/shipments.gd and
## systems/production.gd; this shows it. Part of TownLife.

var town: TownLife
## The porters on each haul now under way, by haul name.
var _hauls: Dictionary[String, Array] = {}
## The boat at the quay, for each dealer business with a load there.
var _boats: Dictionary[String, RiverBoat] = {}


func _init(t: TownLife) -> void:
	town = t


## Runs every frame.
func check() -> void:
	var state := town.state
	for b: BusinessState in state.businesses.values():
		for good: String in Shipments.dealt(b):
			_check_quay(b, good)
		match Production.check(state, b):
			Production.Restock.NOTHING:
				town.message.emit(Content.say("grain.none_for", {"business": Content.find_business(b.id)["name"]}))
		for made: String in b.goods:
			for input: String in Content.goods[made].get("recipe", {}).get("needs", {}):
				_check_supplies(b, input)


## Takes the boats and porters off the map (a new life or a loaded game).
func close() -> void:
	for name: String in _hauls.keys():
		_end(name)
	for id: String in _boats.keys():
		_remove_boat(id)


## The porters now on a haul, or an empty list.
func on_haul(name: String) -> Array:
	return _hauls.get(name, [])


func _check_quay(b: BusinessState, good: String) -> void:
	var state := town.state
	if Shipments.check(state, b, good):
		town.message.emit(Content.say("grain.boat_in"))
	var name := "%s:boat:%s" % [b.id, good]
	if Shipments.afloat(b, good) <= 0.0:
		_end(name)
		_remove_boat(b.id)
		return
	if _hauls.has(name):
		return
	var entry := Content.find_business(b.id)
	var quay := _quay(entry["quay"])
	var boat := RiverBoat.new()
	boat.position = Content.to_vec2(quay["boat"])
	town.map.add_child(boat)
	_boats[b.id] = boat
	var load := float(Content.goods[good]["shipments"]["porter_load"])
	_start(name, int(Content.crowds["porter"]["count"]), Content.to_vec2(quay["landing"]), town.map.door_of(entry["building"]),
		func() -> void: Shipments.land(state, b, good, load),
		func() -> bool: return Shipments.afloat(b, good) > 0.0)


## One porter brings what a business has bought from the seller's door to its own.
func _check_supplies(b: BusinessState, good: String) -> void:
	var state := town.state
	var name := "%s:supplies:%s" % [b.id, good]
	if Production.coming(b, good) <= 0.0:
		_end(name)
		return
	var seller := Production.seller_for(state, good)
	var to: String = Content.find_business(b.id).get("building", "")
	if _hauls.has(name) or seller == null or to == "":
		return
	var load := float(Content.goods[good]["shipments"]["porter_load"])
	_start(name, 1, town.map.door_of(Content.find_business(seller.id)["building"]), town.map.door_of(to),
		func() -> void: Production.carry_in(state, b, good, load),
		func() -> bool: return Production.coming(b, good) > 0.0)


## Puts porters on a haul, spread along the way so they do not walk as one.
## `deliver` runs each time one arrives; they keep going while `more` is true.
func _start(name: String, count: int, from: Vector2, to: Vector2, deliver: Callable, more: Callable) -> void:
	var look: Dictionary = Content.crowds["porter"]
	var porters: Array = []
	for i in count:
		var p := Person.new()
		p.setup(Character.extra(look["name"], "porter", int(look["standing"]), look["tunic"]), from.lerp(to, float(i) / count), town.map)
		p.speed = float(look["speed"])
		town.layer.add_child(p)
		porters.append(p)
		_trip(p, from, to, deliver, more)
	_hauls[name] = porters


## To one end for a load, to the other with it, and back again.
func _trip(p: Person, from: Vector2, to: Vector2, deliver: Callable, more: Callable) -> void:
	p.travel_to(from, func() -> void:
		p.carrying = true
		p.travel_to(to, func() -> void:
			p.carrying = false
			deliver.call()
			if more.call():
				_trip(p, from, to, deliver, more)))


func _end(name: String) -> void:
	for p: Variant in _hauls.get(name, []):
		if is_instance_valid(p):
			p.queue_free()
	_hauls.erase(name)


func _remove_boat(id: String) -> void:
	if _boats.has(id) and is_instance_valid(_boats[id]):
		_boats[id].queue_free()
	_boats.erase(id)


func _quay(id: String) -> Dictionary:
	for q: Dictionary in Content.map["quays"]:
		if q["id"] == id:
			return q
	return {}
