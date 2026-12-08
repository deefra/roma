class_name Shipments
extends RefCounted
## Goods that come up the river by boat to a dealer, who stores them and sells
## them on (GAME_DESIGN.md 8.5). Grain for now. How often boats come and how much
## the dealer wants to hold is data (goods.json, "shipments" and "store"); the dealer is a
## business that "deals" the good (businesses.json). The porters and the boat on
## the map are in world/porters.gd.
##
## The dealer learns how much is asked of them in a day (systems/orders.gd) and
## orders each boat to match: enough to be comfortable until the next, and more
## in the autumn against the winter, when fewer boats come and each brings less
## than was ordered. A load waits at the quay until it is carried into the store.
## The dealer pays when it arrives, and takes no more than they can pay for and
## have room for. Their price rises as the store runs low.


## The shipped goods this business deals in.
static func dealt(business: BusinessState) -> Array:
	return business.goods.keys().filter(func(good: String) -> bool: return Content.goods[good].has("shipments"))


## Whether few boats come at this time of year.
static func is_lean(state: GameState, good: String) -> bool:
	return Content.goods[good]["shipments"]["lean_months"].has(state.clock.month_id())


static func days_between_boats(state: GameState, good: String) -> int:
	var cfg: Dictionary = Content.goods[good]["shipments"]
	return int(cfg["lean_every_days"] if is_lean(state, good) else cfg["every_days"])


## Runs often through the day: brings in a boat when one is due, and sees that
## its load is in the store by evening. True if a loaded boat has just arrived.
static func check(state: GameState, business: BusinessState, good: String) -> bool:
	var cfg: Dictionary = Content.goods[good]["shipments"]
	var today := state.clock.day_index()
	var hour := state.clock.hour()
	if int(business.next_boat.get(good, -1)) < 0:
		business.next_boat[good] = today + 1
	if afloat(business, good) > 0.0 and hour >= int(cfg["unloaded_by_hour"]):
		land(state, business, good, afloat(business, good))
	if today < int(business.next_boat[good]) or hour < int(cfg["arrives_hour"]):
		return false
	return arrive(state, business, good)


## A boat ties up now. The next is counted from today.
static func arrive(state: GameState, business: BusinessState, good: String) -> bool:
	var cfg: Dictionary = Content.goods[good]["shipments"]
	business.next_boat[good] = state.clock.day_index() + days_between_boats(state, good)
	var keeper := Production.keeper_of(state, business)
	if keeper == null:
		return false
	var variation := float(cfg["cargo_variation"])
	var share := float(cfg["lean_share"]) if is_lean(state, good) else 1.0
	var cargo := roundi(order(state, business, good) * share * (1.0 + randf_range(-variation, variation)))
	var room := float(Content.goods[good]["store"]["capacity"]) - stored(business, good) - afloat(business, good)
	var cost := maxi(roundi(float(Content.goods[good]["normal_price"]) * float(cfg["cost_share"])), 1)
	@warning_ignore("integer_division")
	cargo = maxi(mini(mini(cargo, int(room)), keeper.money / cost), 0)
	keeper.money -= cargo * cost
	Journal.money(state, keeper, null, cargo * cost, "a boatload of %d %s" % [cargo, Content.goods[good]["unit_plural"]])
	business.afloat[good] = afloat(business, good) + cargo
	return cargo > 0


## How much the dealer would like on the next boat: what brings them up to their
## target, less what is in the store and on the way.
static func order(state: GameState, business: BusinessState, good: String) -> float:
	var cfg: Dictionary = Content.goods[good]["shipments"]
	var days := float(Content.goods[good]["store"]["comfortable_days"]) + days_between_boats(state, good)
	if cfg["stock_up_months"].has(state.clock.month_id()):
		days += float(cfg["winter_days"])
	var target := days * Orders.usual(state, good, business.goods[good])
	return maxf(target - stored(business, good) - afloat(business, good), 0.0)


## The store the dealer is comfortable with: below it they ask more.
static func comfortable(state: GameState, business: BusinessState, good: String) -> float:
	return Orders.usual(state, good, business.goods[good]) * float(Content.goods[good]["store"]["comfortable_days"])


## Carries up to `amount` of the load from the quay into the store.
static func land(state: GameState, business: BusinessState, good: String, amount: float) -> void:
	var moved := minf(amount, afloat(business, good))
	if moved <= 0.0:
		return
	business.afloat[good] = afloat(business, good) - moved
	business.inputs[good] = stored(business, good) + moved
	if afloat(business, good) <= 0.0:
		Journal.goods(state, "The boat is unloaded: %d %s of %s in the store" % [int(stored(business, good)), Content.goods[good]["unit_plural"], Content.goods[good]["name"]], Production.keeper_of(state, business))
	reprice(state, business, good)


## Runs at midnight, before anything is made: whatever is still at the quay is
## stored, and a boat whose day passed unnoticed arrives now.
static func new_day(state: GameState) -> void:
	for b: BusinessState in state.businesses.values():
		for good: String in dealt(b):
			var due := int(b.next_boat.get(good, -1))
			if due >= 0 and due < state.clock.day_index():
				arrive(state, b, good)
			land(state, b, good, afloat(b, good))
			reprice(state, b, good)


static func stored(business: BusinessState, good: String) -> float:
	return float(business.inputs.get(good, 0.0))


static func afloat(business: BusinessState, good: String) -> float:
	return float(business.afloat.get(good, 0.0))


## Days until the next boat is due (0 = today).
static func days_to_boat(state: GameState, business: BusinessState, good: String) -> int:
	return maxi(int(business.next_boat.get(good, state.clock.day_index() + 1)) - state.clock.day_index(), 0)


static func is_thin(state: GameState, business: BusinessState, good: String) -> bool:
	return stored(business, good) < comfortable(state, business, good)


## The normal price while the store is well filled; more as it runs low.
static func reprice(state: GameState, business: BusinessState, good: String) -> void:
	var info: Dictionary = Content.goods[good]
	var scarcity := maxf(comfortable(state, business, good) / maxf(stored(business, good), 1.0), 1.0)
	var raw := float(info["normal_price"]) * scarcity * Economy._price_multiplier(state, good)
	business.goods[good].price = mini(roundi(raw), int(info["store"]["max_price"]))
