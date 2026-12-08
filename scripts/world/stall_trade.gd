class_name StallTrade
extends RefCounted
## The townspeople buying at the stalls through the day (GAME_DESIGN.md 8.4,
## 8.5). At a few set hours (economy.json, market) each household buys what it
## wants and can spare the money for (systems/household.gd), and some people
## passing through buy too. If a stall's keeper is not at it at that hour, its
## round waits until they are, the same day.
## Customers are not shown walking to the stall yet (SIMPLIFIED).
## Part of TownLife. What a stall holds and charges is in systems/market.gd.

var town: TownLife


func _init(t: TownLife) -> void:
	town = t


## Runs every frame; does something only when a round of buying has come due.
func check() -> void:
	var state := town.state
	var hours: Array = Content.economy["market"]["settle_hours"]
	var hour := state.clock.hour()
	var due := 0
	for h: Variant in hours:
		if hour >= int(h):
			due += 1
	while true:
		var open: Array = []
		for good in Market.traded():
			if state.goods[good].deliveries_made < due and is_open(good):
				open.append(good)
		if open.is_empty():
			return
		_buy_round(open)
		for good: String in open:
			state.goods[good].deliveries_made += 1


## Whether the stall for this good is open: its keeper is at work and standing
## at his stall. Not while he minds someone else's business (people.json,
## stand_in), or is away fetching goods or indoors.
func is_open(good: String) -> bool:
	var keeper := Market.keeper_record(town.state, good)
	if keeper == null or town.activity_of(keeper.id) != "work" or town.activity(keeper.id).covering:
		return false
	var p: Person = town.npcs.get(keeper.id)
	if p == null or p.inside != "" or not p.visible:
		return false
	var stall: String = Content.goods[good]["sold_at"]
	return p.position.distance_to(town.map.stall_spot(stall)) <= float(Content.economy["market"]["stall_radius"])


## Dev tools: a round of buying now at every open stall.
func buy_round_now() -> void:
	_buy_round(Market.traded().filter(is_open))


func _buy_round(goods: Array) -> void:
	var state := town.state
	var buyers: Array = state.npcs.keys()
	# A different household gets there first each day.
	var first := state.clock.day_index() % buyers.size()
	for i in buyers.size():
		var c: Character = state.npcs[buyers[(first + i) % buyers.size()]]
		if c.status != "enslaved":
			Household.shop(state, c, goods)
	for good: String in goods:
		var passers := Market.passers_wanting(state, good, state.goods[good].deliveries_made)
		for i in passers:
			if not Market.sell_to_passer(state, good):
				# They do not come back, so each round's are counted.
				var g := state.goods[good]
				Orders.turned_away(g, "", int(g.missed.get("", 0)) + passers - i)
				break
