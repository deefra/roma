class_name Household
extends RefCounted
## How a household spends (GAME_DESIGN.md 8.5). Essentials come first: bread,
## then rent and what is owed. Then a cushion of a few days of both is put by.
## Of whatever is above that, part may go on comforts: whichever the household
## has missed most. A want grows each day until it is met, so people vary what
## they buy without being told to. Numbers: economy.json, budget; what each good
## is and how much it is wanted: goods.json.
##
## Every free person with a purse runs a household. The player decides for
## themselves what to buy.


## Runs at midnight (and at the start of a game): wants grow, and each household
## works out what it can spare today.
static func new_day(state: GameState) -> void:
	var days := float(Content.economy["budget"]["want_days"])
	for c: Character in state.npcs.values():
		if c.status == "enslaved":
			continue
		for good in Market.traded():
			var daily := appetite(c, good)
			# A want left unmet stops growing: a few days' worth, or one and a half.
			# Rounded, so that a saved game reads back exactly the same.
			c.wants[good] = snappedf(minf(float(c.wants.get(good, 0.0)) + daily, maxf(1.5, daily * days)), 0.001)
		c.budget = budget(state, c)


## Units of a good this household wants a day.
static func appetite(c: Character, good: String) -> float:
	var cfg: Dictionary = Content.goods[good]["market"]
	var mouths := 1 + c.mouths if cfg.get("each_mouth", false) else 1
	return float(cfg["per_person_per_day"]) * mouths


static func loaves_wanted(c: Character) -> int:
	return int(Content.economy["bread"]["loaves_to_keep"]) * (1 + c.mouths)


## What bread and rent cost this household in a day.
static func daily_cost(state: GameState, c: Character) -> int:
	var loaves := float(Content.goods["bread"]["demand"]["per_person_per_day"]) * (1 + c.mouths)
	var rent := int(Content.economy["rent"]["per_day"]) if Incomes.landlord_of(state, c) != null else 0
	return roundi(loaves * state.bread().price) + rent


## The money a household will not touch for comforts: the loaves it still lacks,
## what it owes in rent, and some days of bread and rent put by.
static func cushion(state: GameState, c: Character) -> int:
	var cfg: Dictionary = Content.economy["budget"]
	var days := float(cfg["cushion_days"][Content.find_person(c.id).get("thrift", "usual")])
	var lacking := maxi(0, loaves_wanted(c) - c.loaves) * state.bread().price
	return roundi(daily_cost(state, c) * days) + c.rent_owed + lacking


## What may be spent on comforts today.
static func budget(state: GameState, c: Character) -> int:
	return int(maxi(0, c.money - cushion(state, c)) * float(Content.economy["budget"]["spend_share"]))


## One visit to the stalls that are open (`goods`): at most one unit of each,
## the most missed first, as far as the budget goes.
static func shop(state: GameState, c: Character, goods: Array) -> void:
	var order := goods.filter(func(g: String) -> bool: return float(c.wants.get(g, 0.0)) >= 1.0)
	order.sort_custom(func(a: String, b: String) -> bool: return float(c.wants[a]) > float(c.wants[b]))
	var keep := cushion(state, c)
	for good: String in order:
		var price := state.goods[good].price
		# Their own stall's goods cost them nothing (see Market.sell_one).
		var own := Market.keeper_record(state, good) == c
		if not own and (price > c.budget or c.money - price < keep):
			continue
		if not Market.sell_one(state, good, c):
			if state.goods[good].stock < 1:
				Orders.turned_away(state.goods[good], c.id, 1)
			continue
		if not own:
			c.budget -= price
		c.wants[good] = snappedf(float(c.wants[good]) - 1.0, 0.001)
		if Content.goods[good]["market"].has("hunger_relief"):
			c.larder[good] = int(c.larder.get(good, 0)) + 1


## Fresh food from the larder, eaten before it comes to bread: whoever is
## hungrier, the person or the family at home, has one unit.
static func eat_fresh(c: Character) -> void:
	if c.larder.is_empty():
		return
	var family := c.mouths > 0 and c.family_hunger > c.hunger
	if (c.family_hunger if family else c.hunger) < float(Content.economy["budget"]["eat_fresh_at"]):
		return
	var good: String = c.larder.keys()[0]
	var relief := float(Content.goods[good]["market"]["hunger_relief"])
	if family:
		c.family_hunger = maxf(0.0, c.family_hunger - relief / c.mouths)
	else:
		Survival.eat(c, relief)
	c.larder[good] = int(c.larder[good]) - 1
	if int(c.larder[good]) <= 0:
		c.larder.erase(good)
