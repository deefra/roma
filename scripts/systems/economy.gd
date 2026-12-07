class_name Economy
extends RefCounted
## The district's economy for the vertical slice: one real bread market, and
## how hunger and unrest feed into each other. Numbers come from data/economy.json.
##
## How the bread market works:
## - In the small hours the baker bakes for the expected demand, if he can
##   afford the grain. The bread waits in the bakery (the bread state's in_store).
## - He carries it to the counter in batches (deliveries, see town_life.gd).
## - The day's price depends on how scarce bread is.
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

	bake(state)
	Market.new_day(state)

	if is_bread_expensive(state):
		var loss := int(unrest_cfg["popularity_loss_when_bread_expensive"])
		state.player.popularity = maxi(0, state.player.popularity - loss)


## The baker bakes the day's bread and sets the price.
static func bake(state: GameState) -> void:
	var bread: Dictionary = Content.economy["bread"]
	var demand := expected_demand(state)
	var variation := float(bread["supply_variation"])
	var supply := roundi(demand * float(bread["supply_ratio"]) * (1.0 + randf_range(-variation, variation)) * _supply_multiplier(state))
	var baker := baker_record(state)
	if baker != null:
		var cost := int(bread["grain_cost_per_loaf"])
		if cost > 0:
			supply = mini(supply, baker.money / cost)
		baker.money -= supply * cost
	state.bread().made = maxi(supply, 0)
	# Yesterday's leftovers are stale; today's bread waits in the bakery.
	state.bread().stock = 0
	state.bread().in_store = state.bread().made
	state.bread().deliveries_made = 0
	state.bread().price = _price(demand, state.bread().made, _price_multiplier(state))


## Sets today's price again from today's baking and the laws in force.
static func reprice(state: GameState) -> void:
	state.bread().price = _price(expected_demand(state), state.bread().made, _price_multiplier(state))


## Loaves the district would eat in a day: everyone named, plus the player.
static func expected_demand(state: GameState) -> float:
	return (state.npcs.size() + 1) * float(Content.economy["bread"]["loaves_per_person_per_day"])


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
	if (market.get("goods", ["bread"]) as Array).has("bread"):
		state.bread().stock = roundi(state.bread().stock * supply_mult)
		state.bread().in_store = roundi(state.bread().in_store * supply_mult)
		state.bread().made = roundi(state.bread().made * supply_mult)
		state.bread().price = _price(expected_demand(state), state.bread().made, _price_multiplier(state))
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


## Sells one loaf, paid by `payer`. Returns false if sold out or they can't pay.
static func sell_loaf(state: GameState, payer: Character) -> bool:
	if state.bread().stock < 1 or payer.money < state.bread().price:
		return false
	state.bread().stock -= 1
	var baker := baker_record(state)
	if payer != baker:
		payer.money -= state.bread().price
		if baker != null:
			baker.money += state.bread().price
	return true


## Pays the baker the price of a loaf already taken. False if the payer can't afford it.
static func pay_for_loaf(state: GameState, payer: Character) -> bool:
	if payer.money < state.bread().price:
		return false
	payer.money -= state.bread().price
	var baker := baker_record(state)
	if baker != null:
		baker.money += state.bread().price
	return true


static func eat_loaf(c: Character) -> void:
	Survival.eat(c, float(Content.economy["bread"]["hunger_relief"]))


static func is_bread_expensive(state: GameState) -> bool:
	return state.bread().price >= int(Content.economy["bread"]["expensive_at"])


## The person whose job is "baker", or null.
static func baker_record(state: GameState) -> Character:
	for c: Character in state.npcs.values():
		if c.job == "baker":
			return c
	return null


static func _price(demand: float, supply: int, multiplier: float) -> int:
	var bread: Dictionary = Content.economy["bread"]
	var scarcity := demand / maxf(float(supply), 1.0)
	return clampi(roundi(float(Content.goods["bread"]["normal_price"]) * scarcity * multiplier), int(bread["min_price"]), int(bread["max_price"]))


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
