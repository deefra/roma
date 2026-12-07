class_name Lending
extends RefCounted
## Money lent and borrowed with interest (GAME_DESIGN.md 8.4 step 8).
##
## The player lends to a keeper who is short of cash: it goes in the ledger
## (Character.ledger, kind "loan") and is paid back, with interest, as goods on
## credit are (credit.gd).
##
## The player borrows from the wholesaler, against the stalls they own
## (Character.debts). If a debt stays unpaid past its grace period the lender
## takes the till of each of the player's stalls toward it, stops dealing with
## the player, and it is remembered and gossiped about (the "defaulted"
## memory). The player never loses a stall.
## Numbers: data/economy.json, loans.


static func cfg() -> Dictionary:
	return Content.economy["loans"]


# ---------------------------------------------------------------------------
# The player lends
# ---------------------------------------------------------------------------

## True if this keeper owes the player no money already.
static func can_lend_to(state: GameState, keeper: Character) -> bool:
	for e: Dictionary in state.player.ledger:
		if e["debtor"] == keeper.id and e.get("kind", "goods") == "loan":
			return false
	return true


## The player lends `option` ({"amount", "repay", "days"}) to a keeper. False if
## they cannot afford it.
static func lend(state: GameState, keeper: Character, option: Dictionary) -> bool:
	var amount := int(option["amount"])
	if state.player.money < amount or not can_lend_to(state, keeper):
		return false
	state.player.money -= amount
	keeper.money += amount
	Journal.money(state, state.player, keeper, amount, "your loan to them")
	state.player.ledger.append({
		"debtor": keeper.id, "good": "", "units": 0, "kind": "loan",
		"owed": int(option["repay"]), "due_day": state.clock.day_index() + int(option["days"]), "overdue": false,
	})
	return true


# ---------------------------------------------------------------------------
# The player borrows
# ---------------------------------------------------------------------------

static func total_debt(player: Character) -> int:
	var total := 0
	for d: Dictionary in player.debts:
		total += int(d["owed"])
	return total


## How much more the player may borrow: a share of the price of the stalls they
## own, less what they owe already.
static func borrowing_limit(state: GameState) -> int:
	var security := 0.0
	for good: String in state.player.owned_stalls:
		security += float(Ownership.price(good))
	return maxi(0, int(floor(security * float(cfg()["security_share"]))) - total_debt(state.player))


## What the player would owe for borrowing `amount`: the amount and the fee.
static func owed_for(amount: int) -> int:
	return amount + roundi(float(amount) * float(cfg()["borrow_fee_share"]))


## True if the player owes money that is long overdue: the lender will not deal.
static func is_defaulted(state: GameState) -> bool:
	for d: Dictionary in state.player.debts:
		if d.get("defaulted", false):
			return true
	return false


## The player borrows from the wholesaler. False if it is more than the limit,
## the lender is not there to lend, or the player is in default.
static func borrow(state: GameState, amount: int) -> bool:
	var lender := Market.dealer_record(state)
	if lender == null or amount < 1 or amount > borrowing_limit(state) or is_defaulted(state) or lender.money < amount:
		return false
	lender.money -= amount
	state.player.money += amount
	Journal.money(state, lender, state.player, amount, "a loan to you")
	state.player.debts.append({"lender": lender.id, "owed": owed_for(amount), "due_day": state.clock.day_index() + int(cfg()["borrow_days"]), "defaulted": false, "incident": ""})
	return true


## The player pays what they owe, oldest first, as far as their money goes.
## Returns how much was paid.
static func repay(state: GameState) -> int:
	var paid := 0
	for d: Dictionary in state.player.debts:
		var pay := mini(state.player.money, int(d["owed"]))
		state.player.money -= pay
		d["owed"] = int(d["owed"]) - pay
		paid += pay
		var lender: Character = state.npcs.get(d["lender"])
		Journal.money(state, state.player, lender, pay, "paying your debt")
		if lender != null:
			lender.money += pay
			if int(d["owed"]) <= 0 and d.get("incident", "") != "":
				for m in lender.memories:
					if m["incident"] == d["incident"]:
						m["paid"] = true
	state.player.debts = state.player.debts.filter(func(d: Dictionary) -> bool: return int(d["owed"]) > 0)
	return paid


## Runs at midnight. A debt that has fallen due is collected from the player's
## purse as far as it goes. One that stays unpaid past its grace period puts the
## player in default: the lender takes the stalls' tills toward it, and
## remembers. Returns what the player should be told.
static func new_day(state: GameState) -> Array[String]:
	var told: Array[String] = []
	var today := state.clock.day_index()
	for d: Dictionary in state.player.debts:
		if int(d["due_day"]) > today:
			continue
		var lender: Character = state.npcs.get(d["lender"])
		var pay := mini(state.player.money, int(d["owed"]))
		state.player.money -= pay
		d["owed"] = int(d["owed"]) - pay
		if lender != null:
			lender.money += pay
		Journal.money(state, state.player, lender, pay, "a debt falling due")
		if int(d["owed"]) <= 0:
			continue
		if today - int(d["due_day"]) < int(cfg()["grace_days"]):
			continue
		if not d.get("defaulted", false):
			d["defaulted"] = true
			if lender != null:
				state.incident_counter += 1
				d["incident"] = "default_%d" % state.incident_counter
				Memory.add(lender, Memory.make(d["incident"], "defaulted", "player", lender.id, today, "saw"))
			told.append(Content.say("loan.defaulted", {"who": lender.name if lender != null else "?"}))
		for good: String in state.player.owned_stalls:
			var take := mini(Ownership.till(state, good), int(d["owed"]))
			if take > 0:
				state.player.owned_stalls[good] = Ownership.till(state, good) - take
				d["owed"] = int(d["owed"]) - take
				if lender != null:
					lender.money += take
				Journal.money(state, "till:" + good, lender, take, "seized for your debt")
	state.player.debts = state.player.debts.filter(func(d: Dictionary) -> bool: return int(d["owed"]) > 0)
	return told
