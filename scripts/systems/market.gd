class_name Market
extends RefCounted
## The stalls other than the bakery (GAME_DESIGN.md 8.4). Each morning a stall's
## goods are brought in, enough for the district's expected demand give or take,
## and the day's price follows how scarce they are, as bread's does. Through the
## day the townspeople buy from the keeper. Bread has its own rules (economy.gd).
## Numbers: data/goods.json (each good's market block) and economy.json, market.


## The ids of the goods sold at stalls (those with a market block).
static func traded() -> Array[String]:
	var ids: Array[String] = []
	for id: String in Content.goods:
		if Content.goods[id].has("market"):
			ids.append(id)
	return ids


## How many units would be bought in a day: by everyone named, the player, and
## those passing through.
static func expected_demand(state: GameState, good: String) -> float:
	var cfg: Dictionary = Content.goods[good]["market"]
	return (state.npcs.size() + 1) * float(cfg["per_person_per_day"]) + float(cfg.get("passers_per_day", 0))


## Runs at midnight: the day's goods are brought to the stalls and priced.
static func new_day(state: GameState) -> void:
	for id in traded():
		stock_up(state, id)
	Ownership.pay_wages(state)


## Brings one good's supply for today to its stall and prices it. Also used
## when a game starts, and for a good an older save did not have.
static func stock_up(state: GameState, id: String) -> void:
	var cfg: Dictionary = Content.goods[id]["market"]
	var rng := DailyRng.make("market_supply", id, state.clock.day_index())
	var variation := float(cfg["supply_variation"])
	var demand := expected_demand(state, id)
	var wanted := maxi(1, roundi(demand * float(cfg["supply_ratio"]) * (1.0 + rng.randf_range(-variation, variation)) * Economy._supply_multiplier(state, id)))
	# What did not sell stays on the stall, unless it spoils.
	var left: int = 0 if Content.goods[id].get("perishes", false) else state.goods[id].stock
	var short := maxi(0, wanted - left)
	# The keeper pays for his goods, and stocks only what he can afford.
	var supply := short
	var keeper := keeper_record(state, id)
	var unit_cost := float(Content.goods[id]["normal_price"]) * float(cfg["cost_share"])
	if Ownership.owns(state, id):
		# The player's stall: the goods are paid for out of the till.
		var till := Ownership.till(state, id)
		supply = mini(short, int(floor(float(till) / unit_cost)))
		state.player.owned_stalls[id] = till - mini(till, ceili(float(supply) * unit_cost))
		_pay_supplier(state, id, "till:" + id, mini(till, ceili(float(supply) * unit_cost)), supply)
	elif keeper != null:
		supply = mini(short, int(floor(float(maxi(keeper.money, 0)) / unit_cost)))
		var spent := mini(keeper.money, ceili(float(supply) * unit_cost))
		keeper.money -= spent
		_pay_supplier(state, id, keeper, spent, supply)
	var g := state.goods[id]
	g.wanted = wanted
	g.made = left + supply
	g.stock = left + supply
	g.in_store = 0
	g.deliveries_made = 0
	Journal.goods(state, "The %s stall is stocked: %d of %d wanted" % [Content.goods[id]["name"], g.stock, wanted], keeper)
	g.price = _price(state, id, demand, g.stock)


## What a stall pays for its stock goes to the wholesaler, for the goods they
## deal in, and otherwise to growers outside the district.
static func _pay_supplier(state: GameState, id: String, from: Variant, amount: int, units: int) -> void:
	var what := "%d %s for the stall" % [units, Content.goods[id]["unit_plural"]]
	var dealer := dealer_record(state) if Content.goods[id].has("lot") else null
	if dealer == null or (from is Character and from == dealer):
		Journal.money(state, from, null, amount, what)
		return
	dealer.money += amount
	Journal.money(state, from, dealer, amount, what)
	_dealer_restocks(state, dealer, id, amount)


## The wholesaler replaces what they sold, from outside the district.
static func _dealer_restocks(state: GameState, dealer: Character, id: String, taken: int) -> void:
	var cost := mini(dealer.money, roundi(float(taken) * float(Content.goods[id]["lot"]["dealer_cost_share"])))
	dealer.money -= cost
	Journal.money(state, dealer, null, cost, "%s to replace what was sold" % Content.goods[id]["name"])


## Sets every good's price again from today's supply and the laws in force.
static func reprice_all(state: GameState) -> void:
	for id in traded():
		var g := state.goods[id]
		g.price = _price(state, id, expected_demand(state, id), maxi(g.made, 1))


static func _price(state: GameState, good: String, demand: float, supply: int) -> int:
	var cfg: Dictionary = Content.goods[good]["market"]
	var scarcity := demand / maxf(float(supply), 1.0)
	var raw := float(Content.goods[good]["normal_price"]) * scarcity * Economy._price_multiplier(state, good)
	return clampi(roundi(raw), int(cfg["min_price"]), int(cfg["max_price"]))


## The person who keeps the stall where this good is sold, or null.
static func keeper_record(state: GameState, good: String) -> Character:
	var stall: String = Content.goods[good]["sold_at"]
	for c: Character in state.npcs.values():
		if c.workplace == stall:
			return c
	return null


## Whether this person buys one unit in this round of buying (several rounds a
## day, economy.json, market). The same answer for the same person and round on
## the same day, and it does not use the game's general random numbers.
static func wants_one(state: GameState, good: String, c: Character, round_index: int) -> bool:
	var rounds := float((Content.economy["market"]["settle_hours"] as Array).size())
	var chance := float(Content.goods[good]["market"]["per_person_per_day"]) / rounds
	return DailyRng.make("market_buy:%s:%d" % [good, round_index], c.id, state.clock.day_index()).randf() < chance


## One unit sold: the buyer pays the keeper and the stock goes down. False if
## there is none left or the buyer cannot pay.
static func sell_one(state: GameState, good: String, buyer: Character) -> bool:
	var g := state.goods[good]
	if g.stock < 1 or buyer.money < g.price:
		return false
	g.stock -= 1
	if Ownership.owns(state, good):
		# The player's own stall: what is paid goes into the till (the player buying from it pays themselves).
		if buyer != state.player:
			buyer.money -= g.price
			state.player.owned_stalls[good] = Ownership.till(state, good) + g.price
			Journal.money(state, buyer, "till:" + good, g.price, "a %s of %s" % [Content.goods[good]["unit"], Content.goods[good]["name"]])
		return true
	var keeper := keeper_record(state, good)
	if buyer != keeper:
		buyer.money -= g.price
		if keeper != null:
			keeper.money += g.price
		Journal.money(state, buyer, keeper, g.price, "a %s of %s" % [Content.goods[good]["unit"], Content.goods[good]["name"]])
	return true


## How many units people passing through want in this round of buying. The same
## answer for the same round on the same day.
static func passers_wanting(state: GameState, good: String, round_index: int) -> int:
	var per_day := float(Content.goods[good]["market"].get("passers_per_day", 0))
	var rng := DailyRng.make("passers", good, state.clock.day_index())
	var today := int(per_day) + (1 if rng.randf() < per_day - int(per_day) else 0)
	var rounds := (Content.economy["market"]["settle_hours"] as Array).size()
	var i := posmod(round_index, rounds)
	# A single sale need not always fall in the same round.
	var shift := rng.randi_range(0, rounds - 1)
	var at := (i + shift) % rounds
	return today * (at + 1) / rounds - today * at / rounds


## Someone passing through buys a unit; the money comes from outside.
static func sell_to_passer(state: GameState, good: String) -> bool:
	var g := state.goods[good]
	if g.stock < 1:
		return false
	g.stock -= 1
	var what := "a passer-by buys a %s of %s" % [Content.goods[good]["unit"], Content.goods[good]["name"]]
	if Ownership.owns(state, good):
		state.player.owned_stalls[good] = Ownership.till(state, good) + g.price
		Journal.money(state, null, "till:" + good, g.price, what)
		return true
	var keeper := keeper_record(state, good)
	if keeper != null:
		keeper.money += g.price
		Journal.money(state, null, keeper, g.price, what)
	return true


# ---------------------------------------------------------------------------
# The wholesaler and the bulk sale (GAME_DESIGN.md 8.4 step 3)
# ---------------------------------------------------------------------------

## The goods the wholesaler sells in lots (those with a lot block).
static func lots() -> Array[String]:
	var ids: Array[String] = []
	for id: String in Content.goods:
		if Content.goods[id].has("lot"):
			ids.append(id)
	return ids


## The person whose job is "wholesaler", or null.
static func dealer_record(state: GameState) -> Character:
	for c: Character in state.npcs.values():
		if c.job == "wholesaler":
			return c
	return null


## The buyer buys one sealed lot of a good from the wholesaler. False if the
## buyer cannot pay. (SIMPLIFIED: anyone with the price may buy; research/trade.md.)
static func buy_lot(state: GameState, good: String, buyer: Character) -> bool:
	var lot: Dictionary = Content.goods[good]["lot"]
	if buyer.money < int(lot["price"]) or (buyer == state.player and Lending.is_defaulted(state)):
		return false
	buyer.money -= int(lot["price"])
	var dealer := dealer_record(state)
	if dealer != buyer:
		if dealer != null:
			dealer.money += int(lot["price"])
		Journal.money(state, buyer, dealer, int(lot["price"]), "a lot of %s" % Content.goods[good]["name"])
		if dealer != null:
			_dealer_restocks(state, dealer, good, int(lot["price"]))
	buyer.carried[good] = int(buyer.carried.get(good, 0)) + int(lot["units"])
	return true


## How many more units the keeper would put on his shelf today: what shelf_days
## days of the district's buying come to, less what is on it already.
static func shelf_room(state: GameState, good: String) -> int:
	var days := float(Content.economy["market"]["shelf_days"])
	return maxi(0, roundi(expected_demand(state, good) * days) - state.goods[good].stock)


## What the keeper would take in bulk from someone holding `held` units, and
## pay: {"units": n, "pay": asses}. He takes what fits on his shelf and what he
## can pay for, at bulk_share of today's price for each.
static func bulk_offer(state: GameState, good: String, held: int) -> Dictionary:
	var keeper := keeper_record(state, good)
	if keeper == null or held < 1:
		return {"units": 0, "pay": 0}
	var each := float(state.goods[good].price) * float(Content.goods[good]["lot"]["bulk_share"])
	var units := mini(held, shelf_room(state, good))
	units = mini(units, int(floor(float(keeper.money) / maxf(each, 0.01))))
	if units < 1:
		return {"units": 0, "pay": 0}
	return {"units": units, "pay": mini(roundi(float(units) * each), keeper.money)}


## The seller sells what the keeper will take of their goods. Returns what
## happened ({"units", "pay"}); the units go on the stall, so the price falls.
static func sell_bulk(state: GameState, good: String, seller: Character) -> Dictionary:
	var offer := bulk_offer(state, good, int(seller.carried.get(good, 0)))
	if int(offer["units"]) < 1:
		return offer
	var units: int = offer["units"]
	var pay: int = offer["pay"]
	seller.money += pay
	keeper_record(state, good).money -= pay
	Journal.money(state, keeper_record(state, good), seller, pay, "%d %s of %s in bulk" % [units, Content.goods[good]["unit_plural"], Content.goods[good]["name"]])
	var left := int(seller.carried[good]) - units
	if left > 0:
		seller.carried[good] = left
	else:
		seller.carried.erase(good)
	var g := state.goods[good]
	g.stock += units
	g.made += units
	reprice_all(state)
	return offer
