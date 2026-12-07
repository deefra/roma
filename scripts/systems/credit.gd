class_name Credit
extends RefCounted
## Goods left with a keeper to be paid for later (GAME_DESIGN.md 8.4 step 6),
## and the ledger of what people owe the player (Character.ledger). A keeper who
## cannot pay cash for the player's goods can take them on credit and pay more
## later: credit_markup times the usual bulk price, credit_days days on.
## Numbers: data/economy.json, market. The ledger is also the base for loans.


## How many units a keeper would take on credit from someone holding `held`:
## whatever fits on his shelf.
static func units_offered(state: GameState, good: String, held: int) -> int:
	return mini(held, Market.shelf_room(state, good))


## What the keeper would owe for those units: the usual bulk price, marked up.
static func owed_for(state: GameState, good: String, units: int) -> int:
	var each := float(state.goods[good].price) * float(Content.goods[good]["lot"]["bulk_share"]) * float(Content.economy["market"]["credit_markup"])
	return roundi(float(units) * each)


## The player leaves what fits of their goods with this keeper, on credit. The
## goods go on his stall (so the price falls) and the debt goes in the ledger.
## Returns the ledger entry, or {} if nothing could be left.
static func lend(state: GameState, good: String, debtor: Character, player: Character) -> Dictionary:
	var units := units_offered(state, good, int(player.carried.get(good, 0)))
	if units < 1 or debtor == null:
		return {}
	var entry := {
		"debtor": debtor.id, "good": good, "units": units,
		"owed": owed_for(state, good, units),
		"due_day": state.clock.day_index() + int(Content.economy["market"]["credit_days"]),
		"overdue": false,
	}
	player.ledger.append(entry)
	var left := int(player.carried[good]) - units
	if left > 0:
		player.carried[good] = left
	else:
		player.carried.erase(good)
	var g := state.goods[good]
	g.stock += units
	g.made += units
	Market.reprice_all(state)
	return entry


## What this person owes the player in all.
static func owed_by(player: Character, id: String) -> int:
	var total := 0
	for e: Dictionary in player.ledger:
		if e["debtor"] == id:
			total += int(e["owed"])
	return total


## What everyone owes the player in all.
static func total_owed(player: Character) -> int:
	var total := 0
	for e: Dictionary in player.ledger:
		total += int(e["owed"])
	return total


## This person pays what they can of the debts to the player that have fallen
## due, oldest first. A debt not paid in full stays, overdue, for what is left;
## it is never written off. Returns how much was paid.
static func collect(state: GameState, c: Character) -> int:
	var paid := 0
	var today := state.clock.day_index()
	for e: Dictionary in state.player.ledger:
		if e["debtor"] != c.id or int(e["due_day"]) > today:
			continue
		var pay := mini(c.money, int(e["owed"]))
		c.money -= pay
		state.player.money += pay
		Journal.money(state, c, state.player, pay, "paying what is owed to you")
		e["owed"] = int(e["owed"]) - pay
		e["overdue"] = int(e["owed"]) > 0
		paid += pay
	state.player.ledger = state.player.ledger.filter(func(e: Dictionary) -> bool: return int(e["owed"]) > 0)
	return paid


## Runs at midnight: whoever owes the player something that has fallen due pays
## what they can.
static func new_day(state: GameState) -> void:
	var seen: Dictionary = {}
	for e: Dictionary in state.player.ledger.duplicate():
		var id: String = e["debtor"]
		if seen.has(id) or not state.npcs.has(id):
			continue
		seen[id] = true
		collect(state, state.npcs[id])
