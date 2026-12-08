class_name Knucklebones
extends RefCounted
## A table of knucklebones playing for a shared pool (GAME_DESIGN.md 8.6): the
## rules and the money. Numbers are in gambling.json. The pool is real money
## taken from the players' purses; it always ends up in one of their purses
## again. Who sits at the corner and when is world/gaming_corner.gd.

## What the journal calls the pool.
const POOL := "pool"

var state: GameState
var stake := 0
var pool := 0
## Those at the table, in throwing order.
var players: Array[Character] = []
## How much more each person who has sat here can still lose.
var _limit: Dictionary = {}
## Where the throws come from; null for the game's own dice.
var rng: RandomNumberGenerator = null
## Bones to throw next, for tests: a list of throws.
var rigged: Array = []


## How much `c` is ready to lose: what their household has to spare, or a little
## pocket money if there is still food money at home.
static func purse(state: GameState, c: Character) -> int:
	if c == state.player:
		return c.money
	var food := int(Content.economy["rent"]["keep_for_food"]) * (1 + c.mouths)
	var pocket := mini(int(Content.gambling["pocket"]), c.money - food)
	return maxi(0, maxi(Household.budget(state, c), pocket))


## True if `c` is the sort of person who plays at the corner.
static func would_play(c: Character) -> bool:
	if c.sex != "male" or c.status == "enslaved" or c.role == "noble" or c.role == "beggar":
		return false
	return c.standing <= int(Content.gambling["max_standing"])


## Whether this much is enough to sit down for this stake.
static func covers(amount: int, stake_size: int) -> bool:
	return amount >= stake_size * int(Content.gambling["min_stakes"])


static func is_venus(bones: Array) -> bool:
	var seen := {}
	for face: int in bones:
		seen[face] = true
	return seen.size() == bones.size()


## How many of these bones cost a stake.
static func marks(bones: Array) -> int:
	var count := 0
	for face: int in bones:
		for pay: Variant in Content.gambling["pay_faces"]:
			if int(pay) == face:
				count += 1
	return count


func _init(game: GameState, stake_size: int) -> void:
	state = game
	stake = stake_size


## Someone joins, ready to lose at most `limit`. Joining while there are coins
## in the pool costs a stake.
func sit(c: Character, limit: int) -> void:
	players.append(c)
	_limit[c] = limit
	if pool > 0:
		_pay(c, stake)


## Someone gets up. Their coins stay; if only one is left, he takes the pool.
func stand(c: Character) -> void:
	players.erase(c)
	if players.size() == 1 and pool > 0:
		_take(players[0])


func is_seated(c: Character) -> bool:
	return players.has(c)


## What this person can still lose here.
func limit_of(c: Character) -> int:
	return _limit.get(c, 0)


## Everyone who has sat at this table.
func everyone() -> Array:
	return _limit.keys()


## True when there is no game left to play.
func is_over() -> bool:
	return players.size() < 2


## The player gets up. Those still at the table play for what is in the pool.
func get_up() -> void:
	stand(state.player)
	resolve()


## Plays on until the pool has been won.
func resolve() -> void:
	for i in 200:
		if pool == 0 or is_over():
			return
		play_round()
	_take(players[0])


## Everyone throws once. Returns what happened, one entry for each step:
## {"who": Character, "bones": [faces], "paid": money, "won": money,
## "venus": bool, "out": bool, "tie": bool, "takes": bool, "last": bool,
## "pool": what the pool held after this step}.
## Antes into an empty pool are paid first. A Venus takes the pool at the end of
## the round ("takes"), with everything the others paid in it, so it does not
## matter who throws first. A player who cannot pay in full is out; if one
## player is left, he takes the pool ("last"). If more than one throws Venus it
## is a tie: no coin moves, and the round is thrown again.
func play_round() -> Array:
	var happened: Array = []
	if is_over():
		return happened
	if pool == 0:
		for c: Character in players.duplicate():
			if _pay(c, stake) < stake:
				players.erase(c)
				happened.append(_entry(c, [], {"out": true}))
	var winner: Character = null
	if not is_over():
		var throws: Array = []
		for i in players.size():
			throws.append(_throw())
		var tie := throws.filter(is_venus).size() > 1
		var order := players.duplicate()
		for i in order.size():
			var c: Character = order[i]
			var entry := _entry(c, throws[i], {"tie": tie, "venus": is_venus(throws[i])})
			happened.append(entry)
			if tie:
				continue
			if entry["venus"]:
				winner = c
			else:
				var owed := marks(throws[i]) * stake
				entry["paid"] = _pay(c, owed)
				if entry["paid"] < owed:
					entry["out"] = true
					players.erase(c)
				entry["pool"] = pool
	if winner != null:
		var taken := _take(winner)
		happened.append(_entry(winner, [], {"takes": true, "won": taken}))
	elif players.size() == 1 and pool > 0:
		var left := players[0]
		var won := _take(left)
		happened.append(_entry(left, [], {"last": true, "won": won}))
	return happened


func _entry(c: Character, bones: Array, more: Dictionary) -> Dictionary:
	var entry := {"who": c, "bones": bones, "paid": 0, "won": 0, "venus": false, "out": false, "tie": false, "takes": false, "last": false, "pool": pool}
	entry.merge(more, true)
	return entry


func _throw() -> Array:
	if not rigged.is_empty():
		return rigged.pop_front()
	var faces: Array = Content.gambling["faces"]
	var bones: Array = []
	for i in int(Content.gambling["bones"]):
		var roll := rng.randi() if rng != null else randi()
		bones.append(int(faces[roll % faces.size()]))
	return bones


## Moves up to `amount` from a player into the pool. Returns what moved.
func _pay(c: Character, amount: int) -> int:
	var paid := mini(amount, mini(_limit[c], c.money))
	c.money -= paid
	_limit[c] -= paid
	pool += paid
	Journal.money(state, c, POOL, paid, "knucklebones")
	return paid


## Gives the whole pool to a player. Returns it.
func _take(c: Character) -> int:
	var won := pool
	pool = 0
	c.money += won
	_limit[c] += won
	Journal.money(state, POOL, c, won, "knucklebones")
	return won
