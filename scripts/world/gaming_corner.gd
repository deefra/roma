class_name GamingCorner
extends RefCounted
## The knucklebones corner behind the tenements (GAME_DESIGN.md 8.6): who comes
## in the afternoon, the games they play among themselves, and the table the
## player sits at. Part of TownLife. The rules are systems/knucklebones.gd and
## the numbers gambling.json.
##
## While someone is here their daily routine waits (Routines.follow asks
## is_busy). Townsmen only get up when there is nothing in the pool.

var town: TownLife
## The table the player is sitting at, or null.
var table: Knucklebones = null
## Dev tools: everyone who would play comes now, whatever the hour.
var gather_now := false
## Who is here or on the way: id -> the spot where they stand.
var _here: Dictionary = {}
## What each man can still lose today: id -> money.
var _left: Dictionary = {}
var _day := -1
var _next_game := 0.0
var _rng: RandomNumberGenerator


func _init(t: TownLife) -> void:
	town = t


func spot() -> Vector2:
	return Content.to_vec2(Content.map["gaming_corner"])


func is_busy(id: String) -> bool:
	return _here.has(id)


## True once this man is standing at the corner.
func arrived(id: String) -> bool:
	if not _here.has(id):
		return false
	var p: Person = town.npcs[id]
	return not p.is_travelling() and p.position.distance_to(_here[id]) <= 20.0


## Runs every frame.
func check() -> void:
	var state := town.state
	var today := state.clock.day_index()
	if today != _day:
		_day = today
		_left.clear()
		_next_game = 0.0
		_rng = DailyRng.make("bones", "corner", today)
	var now := state.clock.minute_of_day()
	for id: String in town.npcs:
		if not Knucklebones.would_play(town.npcs[id].record):
			continue
		if _here.has(id):
			_keep_or_release(id, now)
		elif _wants_to_come(id, now):
			_come(id)
	if table == null and state.clock.minutes >= _next_game:
		_play_among_themselves()


## When this man means to come and go today, or {} if he stays away.
func _plan(id: String) -> Dictionary:
	var cfg: Dictionary = Content.gambling["corner"]
	var rng := DailyRng.make("corner", id, town.state.clock.day_index())
	if rng.randf() >= float(cfg["come_chance"]):
		return {}
	var come: Array = cfg["arrive_hours"]
	var go: Array = cfg["leave_hours"]
	return {"arrive": rng.randf_range(float(come[0]), float(come[1])) * 60.0, "leave": rng.randf_range(float(go[0]), float(go[1])) * 60.0}


func _evening_over(id: String, now: float) -> bool:
	if gather_now:
		return false
	var plan := _plan(id)
	return plan.is_empty() or now < plan["arrive"] or now >= plan["leave"]


func _wants_to_come(id: String, now: float) -> bool:
	# The dev tools fetch them even from work.
	if _evening_over(id, now) or not (gather_now or _is_free(id)):
		return false
	return Knucklebones.covers(_money_left(id), _smallest_stake())


## Not working, and not wanted for anything else.
func _is_free(id: String) -> bool:
	var act := town.activity(id)
	if act.protest or act.errand or town.asks.is_busy(id) or town.dinners.is_busy(id):
		return false
	return act.do == "wander" or (act.do == "work" and not act.hired)


func _money_left(id: String) -> int:
	var c: Character = town.state.npcs[id]
	if not _left.has(id):
		_left[id] = Knucklebones.purse(town.state, c)
	return mini(_left[id], c.money)


func _smallest_stake() -> int:
	return int(Content.gambling["stakes"][0])


func _come(id: String) -> void:
	var p: Person = town.npcs[id]
	# A place in a ring round the corner, the same man always in the same place.
	var angle := TAU * float(town.npcs.keys().find(id) % 8) / 8.0
	var at := spot() + Vector2.from_angle(angle) * 22.0
	_here[id] = at
	town.bread.leave_queue(p)
	p.travel_to(at, func() -> void: p.anchor_here(3.0))


func _keep_or_release(id: String, now: float) -> void:
	# Fetched away for a dinner, or to ask a favour: they have him now.
	if town.dinners.is_busy(id) or town.asks.is_busy(id):
		_stand_up(id)
		_here.erase(id)
		return
	var p: Person = town.npcs[id]
	var seated := table != null and table.is_seated(p.record)
	var broke := not seated and not Knucklebones.covers(_money_left(id), _smallest_stake())
	if (_evening_over(id, now) or broke) and not (seated and table.pool > 0):
		_stand_up(id)
		_here.erase(id)
		# Back to the daily routine, which starts the current step afresh.
		town.doing.erase(id)
	elif not p.is_travelling() and p.position.distance_to(_here[id]) > 20.0:
		p.travel_to(_here[id], func() -> void: p.anchor_here(3.0))


func _stand_up(id: String) -> void:
	var c: Character = town.state.npcs[id]
	if table != null and table.is_seated(c):
		_left[id] = table.limit_of(c)
		table.stand(c)


# ---------------------------------------------------------------------------
# Games among themselves
# ---------------------------------------------------------------------------

## Now and then the men at the corner play a pool out between them.
func _play_among_themselves() -> void:
	var stake := _smallest_stake()
	var ready: Array = _here.keys().filter(func(id: String) -> bool:
		return arrived(id) and Knucklebones.covers(_money_left(id), stake))
	if ready.size() < 2:
		return
	_next_game = town.state.clock.minutes + float(Content.gambling["corner"]["minutes_between_games"])
	var game := Knucklebones.new(town.state, stake)
	game.rng = _rng
	while not ready.is_empty() and game.players.size() < int(Content.gambling["max_players"]):
		var id: String = ready.pop_at(_rng.randi() % ready.size())
		game.sit(town.state.npcs[id], _money_left(id))
	game.play_round()
	game.resolve()
	_remember_losses(game)


func _remember_losses(game: Knucklebones) -> void:
	for c: Character in game.everyone():
		if c != town.state.player:
			_left[c.id] = game.limit_of(c)


# ---------------------------------------------------------------------------
# The player's table
# ---------------------------------------------------------------------------

## The stakes the player and this man could play for.
func stakes_with(id: String) -> Array[int]:
	var out: Array[int] = []
	for s: Variant in Content.gambling["stakes"]:
		var stake := int(s)
		if Knucklebones.covers(_money_left(id), stake) and town.state.player.money >= stake * int(Content.gambling["player_min_stakes"]):
			out.append(stake)
	return out


## The player sits down, with the man they spoke to and whoever else can join.
func sit_down(first: String, stake: int) -> Knucklebones:
	var state := town.state
	table = Knucklebones.new(state, stake)
	table.sit(state.player, state.player.money)
	table.sit(state.npcs[first], _money_left(first))
	_fill_seats()
	return table


## Before a round: men whose evening is over leave (if the pool is empty) and
## newcomers sit down. Returns {"joined": [Character], "left": [Character]}.
func change_seats() -> Dictionary:
	var left: Array = []
	var now := town.state.clock.minute_of_day()
	if table.pool == 0:
		for c: Character in table.players.duplicate():
			if c == town.state.player:
				continue
			if _evening_over(c.id, now) or table.limit_of(c) < table.stake:
				_stand_up(c.id)
				left.append(c)
	return {"joined": _fill_seats(), "left": left}


func _fill_seats() -> Array:
	var joined: Array = []
	var now := town.state.clock.minute_of_day()
	for id: String in _here.keys():
		if table.players.size() >= int(Content.gambling["max_players"]):
			break
		var c: Character = town.state.npcs[id]
		if table.is_seated(c) or not arrived(id) or _evening_over(id, now):
			continue
		if Knucklebones.covers(_money_left(id), table.stake) and Memory.opinion_of_player(town.state, c) >= 0:
			table.sit(c, _money_left(id))
			joined.append(c)
	return joined


## The player gets up; the others play out what is in the pool.
func leave_table() -> void:
	if table == null:
		return
	table.get_up()
	_remember_losses(table)
	table = null
	_next_game = town.state.clock.minutes + float(Content.gambling["corner"]["minutes_between_games"])
