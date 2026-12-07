class_name Journal
extends RefCounted
## A record of what happened, for the developer's ledger screen
## (game/dev_screen.gd): money changing hands, goods moving, and events. It is
## not part of the game's rules and is not saved. Wherever the game moves money,
## it says so here (a test checks that nothing is missed).

const LIMIT := 5000
## Money that comes from, or goes to, nobody the game keeps count of.
const OUTSIDE := "outside"


## `from` and `to` are a Character, the name of a till ("till:cloth"), or null
## for outside the district. A negative amount goes the other way.
static func money(state: GameState, from: Variant, to: Variant, amount: int, what: String) -> void:
	if amount == 0:
		return
	if amount < 0:
		money(state, to, from, -amount, what)
		return
	_add(state, "money", "%s -> %s: %s (%s)" % [name_of(state, key_of(state, from)), name_of(state, key_of(state, to)), Money.text(amount), what], key_of(state, from), key_of(state, to), amount)


## Goods made, moved or stored. `who` is the person concerned, if any.
static func goods(state: GameState, text: String, who: Variant = null) -> void:
	_add(state, "goods", text, key_of(state, who) if who != null else "", "", 0)


static func event(state: GameState, text: String, who: Variant = null) -> void:
	_add(state, "event", text, key_of(state, who) if who != null else "", "", 0)


## Notes what everyone has as the day starts, so the screen can show the change.
static func new_day(state: GameState) -> void:
	state.money_at_dawn = balances(state)
	event(state, "A new day: %s. Unrest %d." % [state.clock.date_text(), state.unrest])


## Every purse and till: key -> money.
static func balances(state: GameState) -> Dictionary:
	var all := {"player": state.player.money}
	for id: String in state.npcs:
		all[id] = state.npcs[id].money
	for good: String in state.player.owned_stalls:
		all["till:" + good] = int(state.player.owned_stalls[good])
	return all


static func key_of(state: GameState, who: Variant) -> String:
	if who == null:
		return OUTSIDE
	if who is String:
		return who
	var c: Character = who
	if c == state.player:
		return "player"
	return c.id if c.id != "" else OUTSIDE


static func name_of(state: GameState, key: String) -> String:
	if key == "player":
		return state.player.name
	if key.begins_with("till:"):
		return "the %s till" % Content.goods[key.trim_prefix("till:")]["name"]
	if state.npcs.has(key):
		return state.npcs[key].name
	return key


static func _add(state: GameState, kind: String, text: String, from: String, to: String, amount: int) -> void:
	state.journal.append({"day": state.clock.day_index(), "minute": int(state.clock.minute_of_day()), "kind": kind, "text": text, "from": from, "to": to, "amount": amount})
	if state.journal.size() > LIMIT:
		state.journal = state.journal.slice(state.journal.size() - LIMIT)
