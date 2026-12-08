class_name Economy
extends RefCounted
## The district's economy for the vertical slice: one real bread market, and
## how hunger and unrest feed into each other. Numbers come from data/economy.json.
##
## How the bread market works:
## - In the small hours the bakery makes bread from its recipe (production.gd).
##   The bread waits in the bakery (the bread state's in_store).
## - He carries it to the counter in batches (deliveries, see town_life.gd).
## - Everyone, NPCs and player alike, buys from the counter (the bread state's stock).
##   When the day's bread runs out, nobody else eats bread that day.
## - Laws can change supply and price for some days ("measures").


## Runs once at the start of each new day (midnight).
static func new_day(state: GameState) -> void:
	var unrest_cfg: Dictionary = Content.economy["unrest"]

	# Unrest follows hunger: it builds while people go hungry and only calms
	# down once almost everyone is fed.
	var restless := 0
	var starving := 0
	for c: Character in state.npcs.values():
		if c.hunger >= float(unrest_cfg["restless_at"]):
			restless += 1
		if c.hunger >= float(unrest_cfg["hungry_at"]):
			starving += 1
	var change := restless * int(unrest_cfg["per_restless_person"]) + starving * int(unrest_cfg["per_hungry_person"])
	if restless <= int(unrest_cfg["calm_when_at_most"]) and not Laws.resented_law_in_force(state):
		change -= int(unrest_cfg["daily_decrease"])
	state.unrest = clampi(state.unrest + change, 0, 100)
	if state.unrest == 0 and not Laws.resented_law_in_force(state):
		state.flags.erase("profiteer")

	# Laws in force count down.
	for m in state.measures:
		m["days_left"] = int(m["days_left"]) - 1
	state.measures = state.measures.filter(func(m: Dictionary) -> bool: return int(m["days_left"]) > 0)

	Production.new_day(state)
	Market.new_day(state)

	if is_bread_expensive(state):
		var loss := int(unrest_cfg["popularity_loss_when_bread_expensive"])
		state.player.popularity = maxi(0, state.player.popularity - loss)


## Loaves the district would eat in a day: everyone named, plus the player.
static func expected_demand(state: GameState) -> float:
	return Production.expected_demand(state, "bread")


## A law takes effect on the market at once, and for some days after.
static func add_measure(state: GameState, law_id: String, market: Dictionary) -> void:
	var supply_mult := float(market.get("supply_multiply", 1.0))
	state.measures.append({
		"law": law_id,
		"days_left": int(market.get("days", 1)),
		"supply_multiply": supply_mult,
		"price_multiply": float(market.get("price_multiply", 1.0)),
		"goods": market.get("goods", ["bread"]),
	})
	for b: BusinessState in state.businesses.values():
		for good: String in b.goods:
			if (market.get("goods", ["bread"]) as Array).has(good):
				var g := b.goods[good]
				g.stock = roundi(g.stock * supply_mult)
				g.in_store = roundi(g.in_store * supply_mult)
				g.made = roundi(g.made * supply_mult)
	Production.reprice(state)
	Market.reprice_all(state)


## How many loaves the next delivery brings: its share of the day's baking,
## or everything left for the last one. 0 if all deliveries are done.
static func next_delivery_size(state: GameState) -> int:
	var list: Array = Content.economy["bread"]["deliveries"]
	var i := state.bread().deliveries_made
	if i >= list.size():
		return 0
	if i == list.size() - 1:
		return state.bread().in_store
	return mini(state.bread().in_store, roundi(state.bread().made * float(list[i]["share"])))


## The hour of the next delivery today, or -1 if there is none.
static func next_delivery_hour(state: GameState) -> int:
	var list: Array = Content.economy["bread"]["deliveries"]
	if state.bread().deliveries_made >= list.size():
		return -1
	return int(list[state.bread().deliveries_made]["hour"])


## Moves loaves from the bakery to the counter.
static func put_on_counter(state: GameState, loaves: int) -> void:
	var n := mini(loaves, state.bread().in_store)
	state.bread().in_store -= n
	state.bread().stock += n
	if n > 0:
		Journal.goods(state, "%d loaves carried to the counter (%d on sale)" % [n, state.bread().stock])


## Sells one loaf, paid by `payer`. Returns false if sold out or they can't pay.
static func sell_loaf(state: GameState, payer: Character) -> bool:
	if state.bread().stock < 1 or payer.money < state.bread().price:
		return false
	state.bread().stock -= 1
	Orders.sold(state.bread(), payer.id)
	var baker := baker_record(state)
	if payer != baker:
		payer.money -= state.bread().price
		if baker != null:
			baker.money += state.bread().price
		Journal.money(state, payer, baker, state.bread().price, "a loaf")
	return true


## Pays the baker the price of a loaf already taken. False if the payer can't afford it.
static func pay_for_loaf(state: GameState, payer: Character) -> bool:
	if payer.money < state.bread().price:
		return false
	payer.money -= state.bread().price
	var baker := baker_record(state)
	if baker != null:
		baker.money += state.bread().price
	Journal.money(state, payer, baker, state.bread().price, "a loaf already taken")
	return true


static func eat_loaf(c: Character) -> void:
	Survival.eat(c, float(Content.economy["bread"]["hunger_relief"]))


static func is_bread_expensive(state: GameState) -> bool:
	return state.bread().price >= int(Content.economy["bread"]["expensive_at"])


## The person who runs the business that sells bread, or null.
static func baker_record(state: GameState) -> Character:
	return Production.keeper_of(state, Production.seller_for(state, "bread"))


## How much the laws in force multiply the supply of a good by (1.0 for none).
static func _supply_multiplier(state: GameState, good: String = "bread") -> float:
	var m := 1.0
	for measure in state.measures:
		if (measure.get("goods", ["bread"]) as Array).has(good):
			m *= float(measure["supply_multiply"])
	return m


static func _price_multiplier(state: GameState, good: String = "bread") -> float:
	var m := 1.0
	for measure in state.measures:
		if (measure.get("goods", ["bread"]) as Array).has(good):
			m *= float(measure["price_multiply"])
	return m
