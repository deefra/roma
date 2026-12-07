class_name StallTrade
extends RefCounted
## The townspeople buying at the stalls through the day (GAME_DESIGN.md 8.4).
## At a few set hours (economy.json, market) each named person may buy a unit
## of each good, if they have money to spare, and some people passing through
## buy too. If its keeper is not at his stall
## at that hour, the customers come back when he is, the same day.
## They are not shown walking to the stall yet (SIMPLIFIED).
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
	for good in Market.traded():
		var g := state.goods[good]
		while g.deliveries_made < due and is_open(good):
			_buy_round(good, g.deliveries_made)
			g.deliveries_made += 1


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


## Dev tools: everyone who would buy in a round does so now (for every good).
func buy_round_now() -> void:
	for good in Market.traded():
		_buy_round(good, town.state.goods[good].deliveries_made)


func _buy_round(good: String, round_index: int) -> void:
	if not is_open(good):
		return
	var state := town.state
	var spare := int(Content.economy["market"]["keep_for_bread"])
	var g := state.goods[good]
	for id: String in state.npcs:
		var c: Character = state.npcs[id]
		if c.shops == "none" or g.stock < 1 or c.money - g.price < spare:
			continue
		if Market.wants_one(state, good, c, round_index):
			Market.sell_one(state, good, c)
	for i in Market.passers_wanting(state, good, round_index):
		if not Market.sell_to_passer(state, good):
			break
