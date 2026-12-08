class_name Orders
extends RefCounted
## What sellers expect to sell, learned from their own trade (GAME_DESIGN.md
## 8.5). Each place a good is sold keeps its usual daily sales. Each midnight it
## moves part of the way towards what was asked for that day: what was sold,
## plus those who were turned away. A first figure comes from how many people
## there are. Dinner orders are known ahead and added on top, so they are not
## learned (systems/dinners.gd). Numbers: economy.json, ordering.


## Runs at midnight, before the day's goods are made or brought in.
static func new_day(state: GameState) -> void:
	for id in Market.traded():
		learn(state, id, state.goods[id])
	for b: BusinessState in state.businesses.values():
		for good: String in b.goods:
			if Content.goods[good].has("recipe"):
				learn(state, good, b.goods[good])
			elif Content.goods[good].has("shipments"):
				_learn_dealing(state, good, b.goods[good])


## The usual daily sales of this good at this place.
static func usual(state: GameState, good: String, g: GoodState) -> float:
	if g.usual < 0.0:
		g.usual = snappedf(first_guess(state, good), 0.001)
	return g.usual


## Before there is anything to learn from: what the people would want.
static func first_guess(state: GameState, good: String) -> float:
	var info: Dictionary = Content.goods[good]
	if info.has("shipments"):
		# A dealer: what the makers who use it would need on an ordinary day.
		var needed := 0.0
		for made: String in Content.goods:
			var recipe: Dictionary = Content.goods[made].get("recipe", {})
			if recipe.get("needs", {}).has(good):
				needed += first_guess(state, made) * maxi(Production.makers_of(state, made), 1) * float(Content.goods[made]["demand"]["supply_ratio"]) * float(recipe["needs"][good]) / float(recipe["makes"])
		return needed
	if info.has("recipe"):
		var eaters := state.npcs.size() + 1
		for c: Character in state.npcs.values():
			eaters += c.mouths
		return eaters * float(info["demand"]["per_person_per_day"]) / maxi(Production.makers_of(state, good), 1)
	var cfg: Dictionary = info["market"]
	var units := float(cfg["per_person_per_day"]) + float(cfg.get("passers_per_day", 0))
	for c: Character in state.npcs.values():
		if c.status != "enslaved":
			units += Household.appetite(c, good)
	return units


## A unit sold to `buyer` ("" for someone passing through).
static func sold(g: GoodState, buyer: String) -> void:
	g.sold += 1
	# Someone turned away earlier who has now been served was not lost.
	if g.missed.has(buyer):
		g.missed[buyer] = int(g.missed[buyer]) - 1
		if int(g.missed[buyer]) <= 0:
			g.missed.erase(buyer)


## `buyer` wanted `units` and found none. Asking again the same day does not
## count twice.
static func turned_away(g: GoodState, buyer: String, units: int) -> void:
	if units > 0:
		g.missed[buyer] = maxi(int(g.missed.get(buyer, 0)), units)


## A dealer learns from what was asked of them, whether or not they had it. More
## slowly than a stall: buyers do not take the same amount every day.
static func _learn_dealing(state: GameState, good: String, g: GoodState) -> void:
	var expected := usual(state, good, g)
	g.usual = snappedf(expected + (g.asked - expected) * float(Content.economy["ordering"]["dealer_rate"]), 0.001)
	g.asked = 0.0


static func learn(state: GameState, good: String, g: GoodState) -> void:
	var cfg: Dictionary = Content.economy["ordering"]
	var expected := usual(state, good, g)
	var missed := 0
	for units: Variant in g.missed.values():
		missed += int(units)
	var left := g.stock + g.in_store
	var asked := float(g.sold + missed)
	if g.made > 0 and left == 0 and g.made >= g.wanted:
		# Sold out of all that was meant to be there: there may have been more to sell.
		asked = maxf(asked, g.sold * (1.0 + float(cfg["sold_out_raise"])))
	elif left == 0:
		# Sold out for want of money or goods: this says nothing against the usual figure.
		asked = maxf(asked, expected)
	# Rounded, so that a saved game reads back exactly the same.
	g.usual = snappedf(expected + (asked - expected) * float(cfg["learn_rate"]), 0.001)
	g.last_missed = missed
	g.last_left = left
	g.sold = 0
	g.missed.clear()
