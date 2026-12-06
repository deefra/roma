class_name Protests
extends RefCounted
## Hungry people with free time who can't get bread go to the Forum angry
## (society.json, protest), until they can eat or give up. Hunger never makes
## anyone skip work: a new shift ends the protest (see Routines.finish).
## Part of TownLife. Following and shouting at the player is in
## scripts/game/followers.gd.

var town: TownLife


func _init(t: TownLife) -> void:
	town = t


## Starts or ends this person's protest. Runs while their current routine
## step goes on.
func check(p: Person, act: Dictionary) -> void:
	var cfg: Dictionary = Content.society["protest"]
	var c := p.record
	var now := town.state.clock.minutes
	if act.get("protest", false):
		if p.follow != null:
			return  # following the player (followers.gd decides when to stop)
		if now >= float(act["protest_until"]) or c.hunger < float(cfg["calm_at"]) or c.loaves > 0 or town.bread.can_get_bread(c) or not _protest_hours():
			end(p, act)
			act["protest_next"] = now + float(cfg["again_after_minutes"])
			town.routines.start(p, act)  # back to what they would be doing
		return
	if act.get("errand", false) or now < float(act.get("protest_next", 0.0)):
		return
	act["protest_next"] = now + 10.0
	var free: bool = act["do"] == "wander" or act["do"] == "home" or (act["do"] == "work" and not act["hired"])
	if not free or not _protest_hours() or cfg["never_roles"].has(c.role) or cfg["never_status"].has(c.status):
		return
	if c.hunger < float(cfg["hungry_at"]) or c.loaves > 0 or town.bread.can_get_bread(c):
		return
	act["protest"] = true
	act["protest_until"] = now + float(cfg["protest_minutes"])
	p.angry = true
	return_to_forum(p)


func end(p: Person, act: Dictionary) -> void:
	act["protest"] = false
	p.angry = false
	p.follow = null
	p.queue_redraw()


func _protest_hours() -> bool:
	var hours: Array = Content.society["protest"]["hours"]
	var h := town.state.clock.hour()
	return h >= int(hours[0]) and h < int(hours[1])


func is_protesting(id: String) -> bool:
	return town.doing.get(id, {}).get("protest", false)


## Everyone protesting at the Forum right now (some may be following the player).
func protesters() -> Array[Person]:
	var list: Array[Person] = []
	for id: String in town.npcs:
		if is_protesting(id):
			list.append(town.npcs[id])
	return list


## Sends a protester (back) to the Forum.
func return_to_forum(p: Person) -> void:
	if is_protesting(p.record.id):
		p.travel_to(town.map.spot_at("forum"), func() -> void: p.anchor_here(40.0))
