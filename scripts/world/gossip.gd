class_name Gossip
extends RefCounted
## How news passes between people (GAME_DESIGN.md 8.1): at home among people
## who live together, at the bread counter, and when two people stop to talk
## in the street. Chances are in data/society.json, gossip. Part of TownLife.
##
## Street talk checks every pair of people. Fine for one district; a much
## bigger city will need a faster way to find who is nearby (see 4.2).

var town: TownLife

## How many street conversations have started (for tests and dev tools).
var chats_started := 0
## When each pair of people last met in the street: "a|b" -> game minute.
var _last_chat: Dictionary = {}
## People stopped in the street to talk: [{"a": Person, "b": Person, "until": game minute}].
var _chats: Array[Dictionary] = []


func _init(t: TownLife) -> void:
	town = t


## Once a night, people who live together talk over the day.
func at_home() -> void:
	var chance := float(Content.society["gossip"]["home_chance"])
	var ids: Array = town.npcs.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Character = town.npcs[ids[i]].record
			var b: Character = town.npcs[ids[j]].record
			if a.home == b.home:
				Memory.share(a, b, chance)
				Memory.share(b, a, chance)


## Whoever serves at the bakery tells the customer what they know.
func at_counter(customer: Character) -> void:
	var chance := float(Content.society["gossip"]["shop_chance"])
	for id: String in town.npcs:
		var c: Character = town.npcs[id].record
		if c.workplace == Content.place_for("bakery") and town.activity_of(id) == "work":
			Memory.share(c, customer, chance)


## A caller has arrived at a great man's door. He swaps news with the others
## already waiting there, and with the great man if he is receiving
## (society.json, morning_calls, door_chance).
func at_door(caller: Person, host_id: String) -> void:
	var chance := float(Content.society["morning_calls"]["door_chance"])
	for id: String in town.npcs:
		var other: Person = town.npcs[id]
		if other == caller or other.is_travelling():
			continue
		var act := town.activity(id)
		var waiting: bool = act.do == "call" and act.place == host_id
		if waiting or (id == host_id and town.receptions.is_receiving(id)):
			Memory.share(caller.record, other.record, chance)
			Memory.share(other.record, caller.record, chance)


## The great man's doors open: he and each caller waiting there swap news.
func at_opening(host_id: String) -> void:
	var host: Character = town.state.npcs.get(host_id)
	if host == null:
		return
	var chance := float(Content.society["morning_calls"]["door_chance"])
	for p in town.receptions.waiting_at(host_id):
		if not p.is_travelling():
			Memory.share(p.record, host, chance)
			Memory.share(host, p.record, chance)


## Two people who pass close by in the street sometimes stop to talk for a
## few minutes, and pass on what they know while they do.
func in_street() -> void:
	var cfg: Dictionary = Content.society["gossip"]
	var now := town.state.clock.minutes
	# End finished conversations.
	for chat in _chats:
		if now >= float(chat["until"]) or not is_instance_valid(chat["a"]) or not is_instance_valid(chat["b"]):
			for who: String in ["a", "b"]:
				if is_instance_valid(chat[who]):
					chat[who].chatting_with = null
	_chats = _chats.filter(func(chat: Dictionary) -> bool: return now < float(chat["until"]) and is_instance_valid(chat["a"]) and is_instance_valid(chat["b"]))
	# Start new ones. Only people in the same or a neighbouring grid square
	# (each as wide as the street range) can be close enough, so the rest are
	# not even compared. The order of the checks is the same as checking every
	# pair, so the random numbers fall the same way.
	var reach := float(cfg["street_range"])
	var npcs := town.npcs
	var ids: Array = npcs.keys()
	var eligible: Array[bool] = []
	var squares := {}
	for i in ids.size():
		var person: Person = npcs[ids[i]]
		var ok := _can_chat(person)
		eligible.append(ok)
		if ok:
			var square := _square_of(person.position, reach)
			if not squares.has(square):
				squares[square] = []
			squares[square].append(i)
	for i in ids.size():
		if not eligible[i]:
			continue
		var a: Person = npcs[ids[i]]
		var square_a := _square_of(a.position, reach)
		var near: Array = []
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				near.append_array(squares.get(square_a + Vector2i(dx, dy), []))
		near.sort()
		for j: int in near:
			if j <= i or not eligible[j]:
				continue
			var b: Person = npcs[ids[j]]
			if a.position.distance_to(b.position) > reach:
				continue
			var pair := "%s|%s" % [ids[i], ids[j]]
			if now - float(_last_chat.get(pair, -100000.0)) < float(cfg["street_cooldown_minutes"]):
				continue
			_last_chat[pair] = now
			if randf() >= float(cfg["chat_chance"]):
				continue
			var length: Array = cfg["chat_minutes"]
			_chats.append({"a": a, "b": b, "until": now + randf_range(float(length[0]), float(length[1]))})
			a.chatting_with = b
			b.chatting_with = a
			eligible[i] = false
			eligible[j] = false
			chats_started += 1
			var share := float(cfg["chat_share_chance"])
			Memory.share(a.record, b.record, share)
			Memory.share(b.record, a.record, share)
			break


func _square_of(pos: Vector2, size: float) -> Vector2i:
	return Vector2i(floori(pos.x / size), floori(pos.y / size))


## People stop to talk only when they are out in the street with nothing
## pressing: not while working, receiving or making a morning call, or
## already talking.
func _can_chat(p: Person) -> bool:
	if p.inside != "" or p.chatting_with != null or town.bread.queue.has(p):
		return false
	# Someone on another's heels does not stop to talk.
	if p.following() != null:
		return false
	return town.routines.allows_chat(town.activity(p.record.id))
