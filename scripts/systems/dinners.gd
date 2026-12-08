class_name Dinners
extends RefCounted
## Dinners the great houses give (GAME_DESIGN.md 8.5): who decides to host, who
## is invited, what has to be bought, paying for it, and what the guests get.
## Numbers are in data/dinners.json. The walking is world/dinner_life.gd.
##
## A dinner (state.dinners): {"host", "day", "guests": [ids], "needs": {good: n},
## "got": {good: n}, "porters": [ids], "spent": money, "served": bool}.


## Runs at midnight, after the day's goods are in: finished dinners are
## forgotten, hosts decide on tomorrow's, and the player hears of tonight's.
static func new_day(state: GameState) -> Array[String]:
	var today := state.clock.day_index()
	state.dinners = state.dinners.filter(func(d: Dictionary) -> bool: return int(d["day"]) >= today)
	var told: Array[String] = []
	for d in on_day(state, today):
		told.append(Content.say("dinner.today", {"host": state.npcs[d["host"]].name}))
	var cfg: Dictionary = Content.dinners
	for host in hosts(state):
		if DailyRng.make("dinner", host.id, today).randf() < float(cfg["chance_per_day"]):
			plan(state, host, today + 1)
	return told


## The people who can give a dinner: those with estates.
static func hosts(state: GameState) -> Array[Character]:
	var found: Array[Character] = []
	for c: Character in state.npcs.values():
		if Content.find_person(c.id).has("estate_income"):
			found.append(c)
	return found


static func on_day(state: GameState, day: int) -> Array[Dictionary]:
	return state.dinners.filter(func(d: Dictionary) -> bool: return int(d["day"]) == day)


## The host decides on a dinner for `day` and chooses who comes. {} if they are
## already giving one that day, cannot afford it, or nobody is free to come.
static func plan(state: GameState, host: Character, day: int) -> Dictionary:
	var taken := {}
	for d in on_day(state, day):
		taken[d["host"]] = true
		for id: String in d["guests"]:
			taken[id] = true
	if taken.has(host.id):
		return {}
	var rng := DailyRng.make("dinner_guests", host.id, day)
	var range_of: Array = Content.dinners["guests"]
	var wanted := rng.randi_range(int(range_of[0]), int(range_of[1]))
	var guests := guests_for(state, host, taken, wanted, rng)
	if guests.is_empty():
		return {}
	var needs := {}
	var cost := 0
	for good: String in Content.dinners["per_head"]:
		needs[good] = int(Content.dinners["per_head"][good]) * (guests.size() + 1)
		cost += int(needs[good]) * int(Content.goods[good]["normal_price"])
	if host.money < 2 * cost:
		return {}
	var dinner := {"host": host.id, "day": day, "guests": guests, "needs": needs, "got": {}, "porters": [], "spent": 0, "served": false}
	state.dinners.append(dinner)
	Journal.event(state, "%s will give a dinner for %d" % [host.name, guests.size()], host)
	return dinner


## Who is invited. This is the one place that decides it, so that relationships
## and politics can replace the dice. For now: free townspeople at random.
static func guests_for(state: GameState, host: Character, taken: Dictionary, wanted: int, rng: RandomNumberGenerator) -> Array:
	var pool: Array = []
	for c: Character in state.npcs.values():
		if c != host and c.status != "enslaved" and not taken.has(c.id):
			pool.append(c.id)
	var chosen: Array = []
	while not pool.is_empty() and chosen.size() < wanted:
		chosen.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return chosen


## How much of a good that day's dinners were ordered for, so sellers stock it.
static func ordered(state: GameState, good: String, day: int) -> int:
	var units := 0
	for d in on_day(state, day):
		units += int(d["needs"].get(good, 0))
	return units


## What is still to be bought of one good.
static func missing(dinner: Dictionary, good: String) -> int:
	return maxi(0, int(dinner["needs"].get(good, 0)) - int(dinner["got"].get(good, 0)))


## The household buys up to `most` units of a good, out of the host's purse.
## Returns how many it got.
static func buy(state: GameState, dinner: Dictionary, good: String, most: int) -> int:
	var host: Character = state.npcs[dinner["host"]]
	var before := host.money
	var bought := 0
	for i in mini(most, missing(dinner, good)):
		var sold := Economy.sell_loaf(state, host) if good == "bread" else Market.sell_one(state, good, host)
		if not sold:
			break
		bought += 1
		# Ordered ahead, so it does not count towards the seller's usual sales.
		var counter: GoodState = state.bread() if good == "bread" else state.goods[good]
		counter.sold -= 1
	if bought > 0:
		dinner["got"][good] = int(dinner["got"].get(good, 0)) + bought
		dinner["spent"] = int(dinner["spent"]) + before - host.money
	return bought


## How many porters an order is worth hiring, beyond the household's servant.
static func porters_wanted(dinner: Dictionary) -> int:
	var units := 0
	for good: String in dinner["needs"]:
		units += int(dinner["needs"][good])
	var per := int(Content.dinners["units_per_porter"])
	return clampi(ceili(float(units) / per) - 1, 0, int(Content.dinners["max_porters"]))


static func hire_porter(state: GameState, dinner: Dictionary, porter: Character) -> void:
	var host: Character = state.npcs[dinner["host"]]
	var pay := mini(int(Content.dinners["porter_pay"]), host.money)
	host.money -= pay
	porter.money += pay
	dinner["spent"] = int(dinner["spent"]) + pay
	dinner["porters"].append(porter.id)
	Journal.money(state, host, porter, pay, "carrying for a dinner")


## The share of the order that was had, 0 to 1.
static func filled(dinner: Dictionary) -> float:
	var got := 0
	var needed := 0
	for good: String in dinner["needs"]:
		needed += int(dinner["needs"][good])
		got += int(dinner["got"].get(good, 0))
	return float(got) / maxi(needed, 1)


## The meal: the guests eat what there is.
static func serve(state: GameState, dinner: Dictionary) -> void:
	if dinner["served"]:
		return
	dinner["served"] = true
	var relief := float(Content.dinners["hunger_relief"]) * filled(dinner)
	for id: String in dinner["guests"]:
		var guest: Character = state.npcs.get(id)
		if guest != null:
			guest.hunger = maxf(0.0, guest.hunger - relief)
	var host: Character = state.npcs[dinner["host"]]
	Journal.event(state, "%s's dinner: %d guests, %d%% of the order, %s spent" % [host.name, dinner["guests"].size(), roundi(filled(dinner) * 100.0), Money.text(int(dinner["spent"]))], host)
