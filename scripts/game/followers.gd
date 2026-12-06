class_name Followers
extends RefCounted
## Protesters at the Forum (world/protests.gd, real hungry people) who blame
## the player for a law follow them when they see them, and shout at them
## (society.json, protest.follow). Walking away steadily shakes them off.
## Part of main.gd.

var main: Main
## Angry citizens following the player: Person -> {"until": minute}.
var following: Dictionary = {}
## Those resting after giving up: id -> minute they may follow again.
var resting: Dictionary = {}
var _next_shout := 0.0


func _init(game: Main) -> void:
	main = game


func clear() -> void:
	following.clear()
	resting.clear()


func update() -> void:
	var state := main.state
	var town := main.town
	var player := main.player
	var hud := main.hud
	var cfg: Dictionary = Content.society["protest"]["follow"]
	var lines: Dictionary = Content.dialogue["protest"]
	var now := state.clock.minutes
	# Stop following: time is up, left behind, or no longer protesting (they
	# ate, or their shift started).
	for p: Person in following.keys():
		if is_instance_valid(p) and p.follow != null and now < float(following[p]["until"]) and town.protests.is_protesting(p.record.id):
			continue
		following.erase(p)
		if is_instance_valid(p):
			p.follow = null
			resting[p.record.id] = now + float(cfg["rest_minutes"])
			town.protests.return_to_forum(p)
			hud.toast(String(lines["gave_up"]).replace("{who}", p.record.name), 3.0)
	if main.is_skipping():
		return
	# Start following: protesters who blame the player and see them.
	for p in town.protests.protesters():
		if following.size() >= int(cfg["max_followers"]):
			break
		if following.has(p) or p.inside != "" or now < float(resting.get(p.record.id, -1.0)) or not _blames_for_law(p.record):
			continue
		if p.position.distance_to(player.position) > float(cfg["notice_range"]) or not main.city_map.line_of_sight(p.position, player.position):
			continue
		following[p] = {"until": now + float(cfg["follow_minutes"])}
		p.follow = player
		p.follow_offset = Vector2(randf_range(-30.0, 30.0), randf_range(22.0, 34.0))
		p.follow_speed = float(cfg["speed"])
		p.follow_lose_distance = float(cfg["lose_distance"])
		_next_shout = maxf(_next_shout, now + 2.0)
		hud.toast(String(lines["start_following"]).replace("{who}", p.record.name), 3.0)
	# Shout now and then.
	if not following.is_empty() and now >= _next_shout:
		var gap: Array = cfg["shout_every_minutes"]
		_next_shout = now + randf_range(float(gap[0]), float(gap[1]))
		var who: Person = following.keys().pick_random()
		var shouts: Array = lines["shouts"]
		hud.toast("%s: %s" % [who.record.name, String(shouts.pick_random()).replace("{name}", state.player.name)], 3.5)


## True if this person knows of a law the player pushed and holds it against them.
func _blames_for_law(c: Character) -> bool:
	var m := Memory.latest_law_by(c, "player")
	return not m.is_empty() and Memory.law_weight(main.state, c, m["law"]) < 0.0
