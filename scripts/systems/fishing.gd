class_name Fishing
extends RefCounted
## Fishing in the river: buying the tackle, using up bait, and what is caught.
## One cast and the tug of war are in fishing_cast.gd; numbers in
## data/fishing.json. A line and hook is bought once; every cast uses a bait.

const LINE := "item:line_and_hook"
const BAIT := "item:bait"
const FISH := "good:fish"


## Why no cast can be made now: "no_line", "no_bait", "full", or "" if it can.
static func blocked(c: Character) -> String:
	if Inventory.count(c, LINE) < 1:
		return "no_line"
	if Inventory.count(c, BAIT) < 1:
		return "no_bait"
	if Inventory.room(c, FISH) < 1:
		return "full"
	return ""


## True when E should fish rather than talk: right at the water, ready to cast.
static func at_the_edge(c: Character, map: CityMap, at: Vector2) -> bool:
	return blocked(c) == "" and map.on_bank(at, float(Content.fishing["edge_distance"]))


static func bite_chance(state: GameState) -> float:
	var hour := state.clock.minute_of_day() / 60.0
	for span: Array in Content.fishing["good_hours"]:
		if hour >= float(span[0]) and hour < float(span[1]):
			return float(Content.fishing["good_bite_chance"])
	return float(Content.fishing["bite_chance"])


## Baits the hook and throws it in. Null if no cast can be made.
static func cast(state: GameState, rng: RandomNumberGenerator) -> FishingCast:
	if blocked(state.player) != "":
		return null
	Inventory.drop(state.player, BAIT)
	return FishingCast.new(bite_chance(state), rng)


## Puts a landed catch in the bag. Returns the fish that fitted.
static func keep(c: Character, done: FishingCast) -> int:
	if done.outcome != "landed":
		return 0
	return Inventory.add(c, FISH, int(done.hooked["fish"]))


## Buys the line ("line") or some bait ("bait") from the stall that sells it.
## False if the player cannot pay or has no room. The coin goes to the keeper,
## or into the till if the player owns that stall.
static func buy(state: GameState, what: String, count: int = 1) -> bool:
	var key := LINE if what == "line" else BAIT
	var good: String = Content.fishing[what + "_sold_with"]
	var price := int(Content.fishing[what + "_price"]) * count
	var player := state.player
	if player.money < price or Inventory.room(player, key) < count:
		return false
	player.money -= price
	var note := "a line and hook" if what == "line" else "%d bait" % count
	if Ownership.owns(state, good):
		player.owned_stalls[good] = Ownership.till(state, good) + price
		Journal.money(state, player, "till:" + good, price, note)
	else:
		var keeper := Market.keeper_record(state, good)
		if keeper != null:
			keeper.money += price
		Journal.money(state, player, keeper, price, note)
	Inventory.add(player, key, count)
	return true
