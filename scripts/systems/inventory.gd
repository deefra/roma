class_name Inventory
extends RefCounted
## What the player carries, seen as one bag: loaves (Character.loaves), goods
## (Character.carried) and other things (Character.items). What each is called,
## how many fit and whether it can be thrown away is in data/items.json.
##
## An entry's key is "loaf", "good:<id>" or "item:<id>".


## Everything in the bag, in the order it is shown:
## {"key", "name", "description", "icon", "count", "limit", "can_eat", "can_drop"}.
static func entries(c: Character) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var keys: Array[String] = []
	for id: String in Content.items["items"]:
		keys.append("item:" + id)
	keys.append("loaf")
	for id: String in c.carried:
		keys.append("good:" + id)
	for key in keys:
		var held := count(c, key)
		if held > 0:
			var entry := info(key)
			entry["count"] = held
			out.append(entry)
	return out


## What something is, however many are held.
static func info(key: String) -> Dictionary:
	var id := key.get_slice(":", 1)
	if key == "loaf":
		var loaf: Dictionary = Content.items["loaf"]
		return {"key": key, "name": loaf["name"], "description": loaf["description"], "icon": loaf["icon"],
			"limit": int(Content.society["favours"]["player_max_loaves"]), "can_eat": true, "can_drop": true}
	if key.begins_with("item:"):
		var item: Dictionary = Content.items["items"][id]
		return {"key": key, "name": item["name"], "description": item["description"], "icon": item["icon"],
			"limit": int(item["limit"]), "can_eat": false, "can_drop": not item.get("keep", false)}
	var shown: Dictionary = Content.items["goods"].get(id, {})
	return {"key": key, "name": String(Content.goods[id]["name"]).capitalize(), "description": shown.get("description", ""), "icon": shown.get("icon", "crate"),
		"limit": int(shown.get("limit", 0)), "can_eat": _relief(id) > 0.0, "can_drop": true}


static func count(c: Character, key: String) -> int:
	if key == "loaf":
		return c.loaves
	var id := key.get_slice(":", 1)
	return int((c.items if key.begins_with("item:") else c.carried).get(id, 0))


## How many more would fit (a very large number where there is no limit).
static func room(c: Character, key: String) -> int:
	var limit: int = info(key)["limit"]
	return 1000000 if limit <= 0 else maxi(0, limit - count(c, key))


## Puts up to n in the bag, as many as fit, and returns how many went in.
static func add(c: Character, key: String, n: int = 1) -> int:
	var put := clampi(n, 0, room(c, key))
	_set_count(c, key, count(c, key) + put)
	return put


## Eats one. False if there is none, or it is not food.
static func eat(c: Character, key: String) -> bool:
	if count(c, key) < 1 or not info(key)["can_eat"]:
		return false
	_set_count(c, key, count(c, key) - 1)
	if key == "loaf":
		Economy.eat_loaf(c)
	else:
		Survival.eat(c, _relief(key.get_slice(":", 1)))
	return true


## Throws one away. False if there is none, or it is something to keep.
static func drop(c: Character, key: String) -> bool:
	if count(c, key) < 1 or not info(key)["can_drop"]:
		return false
	_set_count(c, key, count(c, key) - 1)
	return true


## Midnight: food that spoils and has already been kept a night is thrown out,
## so it lasts through the day after you get it. Returns what to tell the player.
static func new_day(state: GameState) -> Array[String]:
	var c := state.player
	var told: Array[String] = []
	for good: String in c.carried.keys():
		if not Content.goods[good].get("perishes", false):
			continue
		var lost := mini(int(c.stale.get(good, 0)), int(c.carried[good]))
		if lost > 0:
			c.take_carried(good, lost)
			told.append(Content.say("bag.spoiled", {"count": lost, "good": Content.goods[good]["name"]}))
		c.stale[good] = int(c.carried.get(good, 0))
	for good: String in c.stale.keys():
		if not c.carried.has(good):
			c.stale.erase(good)
	return told


static func _relief(good: String) -> float:
	return float(Content.goods[good].get("market", {}).get("hunger_relief", 0.0))


static func _set_count(c: Character, key: String, n: int) -> void:
	if key == "loaf":
		c.loaves = n
		return
	var id := key.get_slice(":", 1)
	if key.begins_with("good:") and n < count(c, key):
		c.take_carried(id, count(c, key) - n)
		return
	var held := c.items if key.begins_with("item:") else c.carried
	if n > 0:
		held[id] = n
	else:
		held.erase(id)
