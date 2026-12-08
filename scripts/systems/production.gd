class_name Production
extends RefCounted
## Businesses that make goods from ingredients (GAME_DESIGN.md 8.5). What exists
## is data: each made good has a recipe and a demand block (goods.json), and each
## business says which goods it makes and who runs it (businesses.json). A new
## good needs no new code here.
##
## In the afternoon a business buys what it will need for the next day from the
## business that deals in it (a shipped good, see shipments.gd), paying its
## keeper and emptying its store; a porter brings it over (world/porters.gd).
## In the night it plans how much to make from what the district is expected to
## want, makes what the ingredients on its shelves allow, and prices it by how
## scarce it is and what the ingredients cost. No ingredients, no product.
##
## Not built yet: ingredients bought from a business that makes them, how much
## work a recipe takes, and a buyer choosing between several sellers.

## What check() did: nothing was due, supplies were bought (or none were needed),
## or something was needed and none could be had.
enum Restock { NOT_DUE, DONE, NOTHING }


## The business a buyer gets this good from. This is the one place that decides
## it, so that choosing between sellers (by price, habit and opinion) can be
## added here. For now: the first that makes it.
static func seller_for(state: GameState, good: String, _buyer: Character = null) -> BusinessState:
	for b: BusinessState in state.businesses.values():
		if b.goods.has(good):
			return b
	return null


static func makers_of(state: GameState, good: String) -> int:
	var n := 0
	for b: BusinessState in state.businesses.values():
		if b.goods.has(good):
			n += 1
	return n


## The person who runs the business, or null.
static func keeper_of(state: GameState, business: BusinessState) -> Character:
	return state.npcs.get(business.keeper) if business != null else null


## Units the makers of a good expect to be asked for in a day: their usual sales
## (orders.gd), and any dinner ordered for `day` (-1 = today).
static func expected_demand(state: GameState, good: String, day: int = -1) -> float:
	var total := float(Dinners.ordered(state, good, state.clock.day_index() if day < 0 else day))
	for b: BusinessState in state.businesses.values():
		if b.goods.has(good):
			total += Orders.usual(state, good, b.goods[good])
	return total


## The share of that one business expects: its own usual sales, and its part of
## the dinner orders.
static func expected_at(state: GameState, business: BusinessState, good: String, day: int = -1) -> float:
	var dinners := float(Dinners.ordered(state, good, state.clock.day_index() if day < 0 else day))
	return Orders.usual(state, good, business.goods[good]) + dinners / makers_of(state, good)


## Runs at the start of each day.
static func new_day(state: GameState) -> void:
	Shipments.new_day(state)
	for b: BusinessState in state.businesses.values():
		for input: String in b.coming.keys():
			carry_in(state, b, input, coming(b, input))
		# A business that did not shop during the day (a new game, or one with no
		# shopping hour) gets its supplies now, at once.
		if not Content.find_business(b.id).has("restock_hour") or b.restocked_day < state.clock.day_index() - 1:
			restock(state, b)
			for input: String in b.coming.keys():
				carry_in(state, b, input, coming(b, input))
		for good: String in b.goods:
			if Content.goods[good].has("recipe"):
				make(state, b, good)


## Runs often through the day: shops for tomorrow at the business's hour, and
## sees that what was bought is in by evening.
static func check(state: GameState, business: BusinessState) -> Restock:
	var entry := Content.find_business(business.id)
	if not entry.has("restock_hour"):
		return Restock.NOT_DUE
	if state.clock.hour() >= int(entry["delivered_by_hour"]):
		for input: String in business.coming.keys():
			carry_in(state, business, input, coming(business, input))
	if state.clock.hour() < int(entry["restock_hour"]) or business.restocked_day >= state.clock.day_index():
		return Restock.NOT_DUE
	business.restocked_day = state.clock.day_index()
	return restock(state, business)


## Buys what a day of making could use and is not already on the shelf or on its
## way, as far as the sellers' stores and the keeper's money go.
static func restock(state: GameState, business: BusinessState) -> Restock:
	var keeper := keeper_of(state, business)
	var wanted := {}
	# Shopping in the afternoon is for tomorrow.
	var day := state.clock.day_index() + (1 if state.clock.hour() >= 12 else 0)
	for good: String in business.goods:
		if not Content.goods[good].has("recipe"):
			continue
		var cfg: Dictionary = Content.goods[good]["demand"]
		# Enough for the biggest day the plan can come to.
		var most := ceili(expected_at(state, business, good, day) * float(cfg["supply_ratio"]) * (1.0 + float(cfg["supply_variation"])) * Economy._supply_multiplier(state, good))
		for input: String in Content.goods[good]["recipe"]["needs"]:
			if Content.goods[input]["source"] != "outside":
				wanted[input] = float(wanted.get(input, 0.0)) + _needed(good, input, most)
	var result := Restock.DONE
	for input: String in wanted:
		var missing := float(wanted[input]) - float(business.inputs.get(input, 0.0)) - coming(business, input)
		if missing <= 0.0001:
			continue
		var seller := seller_for(state, input)
		if seller != null and seller.goods.has(input):
			# What was asked for, had or not, is what the dealer learns from.
			seller.goods[input].asked = snappedf(seller.goods[input].asked + missing, 0.001)
		var amount := 0.0
		if keeper != null and seller != null:
			amount = minf(minf(missing, Shipments.stored(seller, input)), float(keeper.money) / maxf(float(_input_price(state, input)), 1.0))
		if amount <= 0.0001:
			result = Restock.NOTHING
			continue
		_buy(state, keeper, input, amount, business.coming)
	return result


## What has been bought and is still on its way to the business.
static func coming(business: BusinessState, input: String) -> float:
	return float(business.coming.get(input, 0.0))


## Puts up to `amount` of what is on its way onto the shelf.
static func carry_in(state: GameState, business: BusinessState, input: String, amount: float) -> void:
	var moved := minf(amount, coming(business, input))
	if moved <= 0.0:
		return
	business.coming[input] = coming(business, input) - moved
	business.inputs[input] = float(business.inputs.get(input, 0.0)) + moved
	if coming(business, input) <= 0.0001:
		business.coming.erase(input)
		Journal.goods(state, "The %s has arrived at %s: %.1f %s on the shelves" % [Content.goods[input]["name"], Content.find_business(business.id)["name"], float(business.inputs[input]), Content.goods[input]["unit_plural"]], keeper_of(state, business))


## One business makes its day's supply of one good.
static func make(state: GameState, business: BusinessState, good: String) -> void:
	var info: Dictionary = Content.goods[good]
	var cfg: Dictionary = info["demand"]
	var g := business.goods[good]
	if info.get("perishes", false):
		# Yesterday's leftovers are spoiled.
		g.stock = 0
		g.in_store = 0
	var demand := expected_at(state, business, good)
	var variation := float(cfg["supply_variation"])
	var planned := roundi(demand * float(cfg["supply_ratio"]) * (1.0 + randf_range(-variation, variation)) * Economy._supply_multiplier(state, good))
	planned = maxi(planned - g.stock - g.in_store, 0)
	var keeper := keeper_of(state, business)
	var made := _how_many(state, business, good, planned, keeper.money) if keeper != null else 0
	if made > 0:
		for input: String in info["recipe"]["needs"]:
			if Content.goods[input]["source"] == "outside":
				_buy(state, keeper, input, _missing(business, good, input, made), business.inputs)
			business.inputs[input] = maxf(float(business.inputs.get(input, 0.0)) - _needed(good, input, made), 0.0)
	g.wanted = planned
	g.made = made
	if Content.find_business(business.id).get("holds_back", false):
		g.in_store += made  # waits indoors to be carried out (the bakery's deliveries)
	else:
		g.stock += made
	g.deliveries_made = 0
	g.price = _price(state, good, demand, g.stock + g.in_store)
	Journal.goods(state, "%s made %d of %d %s, at %s" % [String(Content.find_business(business.id)["name"]).capitalize(), made, planned, info["unit_plural"], Money.text(g.price)], keeper)


## Sets every made good's price again from today's supply and the laws in force.
static func reprice(state: GameState) -> void:
	for b: BusinessState in state.businesses.values():
		for good: String in Shipments.dealt(b):
			Shipments.reprice(state, b, good)
	for b: BusinessState in state.businesses.values():
		for good: String in b.goods:
			if not Content.goods[good].has("recipe"):
				continue
			var g := b.goods[good]
			var supply := g.made if Content.goods[good].get("perishes", false) else g.stock + g.in_store
			g.price = _price(state, good, expected_at(state, b, good), supply)


static func _price(state: GameState, good: String, demand: float, supply: int) -> int:
	var cfg: Dictionary = Content.goods[good]["demand"]
	var scarcity := demand / maxf(float(supply), 1.0)
	var raw := float(Content.goods[good]["normal_price"]) * scarcity * _cost_factor(state, good) * Economy._price_multiplier(state, good)
	return clampi(roundi(raw), int(cfg["min_price"]), int(cfg["max_price"]))


## How much of an ingredient `units` of the good use up.
static func _needed(good: String, input: String, units: int) -> float:
	var recipe: Dictionary = Content.goods[good]["recipe"]
	return float(units) * float(recipe["needs"][input]) / float(recipe["makes"])


## What the ingredients cost today compared with their normal prices, so dear
## grain makes dear bread.
static func _cost_factor(state: GameState, good: String) -> float:
	var now := 0.0
	var normal := 0.0
	var needs: Dictionary = Content.goods[good]["recipe"]["needs"]
	for input: String in needs:
		now += float(needs[input]) * _input_price(state, input)
		normal += float(needs[input]) * float(Content.goods[input]["normal_price"])
	return now / normal


static func _input_price(state: GameState, input: String) -> int:
	var seller := seller_for(state, input)
	return seller.goods[input].price if seller != null else int(Content.goods[input]["normal_price"])


## How much of an ingredient has to be bought to make `units`.
static func _missing(business: BusinessState, good: String, input: String, units: int) -> float:
	return maxf(_needed(good, input, units) - float(business.inputs.get(input, 0.0)), 0.0)


static func _cost(state: GameState, input: String, amount: float) -> int:
	# The small amount taken off stops rounding noise adding a coin.
	return ceili(amount * _input_price(state, input) - 0.0001)


## Pays for an ingredient and adds it to `into` (the shelf, or what is on its
## way). From a dealer, it leaves their store and they get the money.
static func _buy(state: GameState, keeper: Character, input: String, amount: float, into: Dictionary) -> void:
	if amount <= 0.0:
		return
	var cost := _cost(state, input, amount)
	keeper.money -= cost
	var seller := seller_for(state, input)
	if seller != null:
		seller.inputs[input] = maxf(Shipments.stored(seller, input) - amount, 0.0)
		var dealer := keeper_of(state, seller)
		if dealer != null:
			dealer.money += cost
	into[input] = float(into.get(input, 0.0)) + amount
	Journal.money(state, keeper, keeper_of(state, seller) if seller != null else null, cost, "%.1f %s of %s" % [amount, Content.goods[input]["unit_plural"], Content.goods[input]["name"]])


## The most units, up to `planned`, that the shelves allow. Only an ingredient
## from outside can still be bought now, with `money`.
static func _how_many(state: GameState, business: BusinessState, good: String, planned: int, money: int) -> int:
	var units := planned
	while units > 0:
		var cost := 0
		var available := true
		for input: String in Content.goods[good]["recipe"]["needs"]:
			var missing := _missing(business, good, input, units)
			if Content.goods[input]["source"] == "outside":
				cost += _cost(state, input, missing)
			else:
				available = available and missing <= 0.0001
		if available and cost <= money:
			break
		units -= 1
	return units
