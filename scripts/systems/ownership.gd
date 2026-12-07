class_name Ownership
extends RefCounted
## The player owning a stall (GAME_DESIGN.md 8.4 step 7). Buying a stall's
## business keeps its keeper on as a hired man. What the stall sells goes into
## a till that belongs to the player (Character.owned_stalls: good -> asses in
## the till); the morning's stock and the keeper's wage are paid out of it.
## Numbers: goods.json (stall_price) and economy.json, market (keeper_wage).


static func owns(state: GameState, good: String) -> bool:
	return state.player.owned_stalls.has(good)


static func price(good: String) -> int:
	return int(Content.goods[good]["market"]["stall_price"])


static func till(state: GameState, good: String) -> int:
	return int(state.player.owned_stalls.get(good, 0))


## The player buys the business of the stall that sells this good. False if they
## already own it, it has no keeper, or they cannot pay. (SIMPLIFIED: the price
## goes to no one in particular; who really owned stalls is not researched.)
static func buy(state: GameState, good: String) -> bool:
	if owns(state, good) or Market.keeper_record(state, good) == null or state.player.money < price(good):
		return false
	state.player.money -= price(good)
	state.player.owned_stalls[good] = 0
	Journal.money(state, state.player, null, price(good), "buying the %s stall" % Content.goods[good]["name"])
	return true


## The player takes the till's money. Returns how much.
static func take_takings(state: GameState, good: String) -> int:
	var amount := till(state, good)
	if amount > 0:
		state.player.money += amount
		state.player.owned_stalls[good] = 0
		Journal.money(state, "till:" + good, state.player, amount, "taking the takings")
	return amount


## The player puts coins in the till (at most what they have). Returns how much.
static func deposit(state: GameState, good: String, amount: int) -> int:
	var put := mini(amount, state.player.money)
	if put > 0 and owns(state, good):
		state.player.money -= put
		state.player.owned_stalls[good] = till(state, good) + put
		Journal.money(state, state.player, "till:" + good, put, "money put in the till")
		return put
	return 0


## The player puts what they carry of this good on their own stall, as much as
## fits on the shelf, for nothing: it is their own stock. Returns the units.
static func stock_from_carried(state: GameState, good: String) -> int:
	var player := state.player
	var units := mini(int(player.carried.get(good, 0)), Market.shelf_room(state, good))
	if units < 1 or not owns(state, good):
		return 0
	var left := int(player.carried[good]) - units
	if left > 0:
		player.carried[good] = left
	else:
		player.carried.erase(good)
	var g := state.goods[good]
	g.stock += units
	g.made += units
	Market.reprice_all(state)
	return units


## Runs at midnight, after the stalls are stocked: each keeper is paid his
## wage out of the till, if there is that much in it. (An unpaid wage is
## simply not paid for now; the keeper keeps working.)
static func pay_wages(state: GameState) -> void:
	var wage := int(Content.economy["market"]["keeper_wage"])
	for good: String in state.player.owned_stalls:
		var keeper := Market.keeper_record(state, good)
		var pay := mini(till(state, good), wage)
		if keeper != null and pay > 0:
			state.player.owned_stalls[good] = till(state, good) - pay
			keeper.money += pay
			Journal.money(state, "till:" + good, keeper, pay, "the keeper's wage")
