class_name Laws
extends RefCounted
## Speaking in the Senate for a measure, and applying its effects (prototype version).
## Laws and their effects come from data/laws.json. Read the notes in that
## file: this is a SIMPLIFIED stand-in until politics is built.


## Returns "" if the player may speak for a measure now, otherwise the reason not.
static func why_cannot_propose(state: GameState) -> String:
	var rules: Dictionary = Content.laws["rules"]
	var min_standing := int(rules["min_standing"])
	if state.player.standing < min_standing:
		return Content.say("senate.only_senators", {"standing": min_standing})
	if state.law_cooldown_days > 0:
		return Content.say("senate.cooldown", {"days": state.law_cooldown_days})
	return ""


## Applies a law. Returns the message to show the player.
static func enact(state: GameState, law: Dictionary) -> String:
	var cost := int(law["cost"])
	if state.player.money < cost:
		return Content.say("senate.cannot_afford", {"law": law["name"]})
	state.player.money -= cost
	Journal.money(state, state.player, null, cost, "the cost of %s" % law["name"])

	var fx: Dictionary = law["effects"]
	var p := state.player
	p.money += int(fx.get("money", 0))
	Journal.money(state, null, p, int(fx.get("money", 0)), "from %s" % law["name"])
	Journal.event(state, "You pass the law: %s" % law["name"], p)
	p.standing = clampi(p.standing + int(fx.get("standing", 0)), 0, 100)
	p.popularity = clampi(p.popularity + int(fx.get("popularity", 0)), 0, 100)
	state.unrest = clampi(state.unrest + int(fx.get("unrest", 0)), 0, 100)
	if fx.has("market"):
		Economy.add_measure(state, law["id"], fx["market"])
	for flag: Variant in fx.get("set_flags", []):
		state.flags[str(flag)] = true

	state.law_cooldown_days = int(Content.laws["rules"]["cooldown_days"])
	return String(law["message"]).replace("{bread_price}", Money.text(state.bread().price))


## True while a law people resent (a negative reputation) is in force.
static func resented_law_in_force(state: GameState) -> bool:
	for m in state.measures:
		if float(Memory.law_reputation(m["law"]).get("knows", 0)) < 0.0:
			return true
	return false


## Runs once at the start of each new day.
static func new_day(state: GameState) -> void:
	state.law_cooldown_days = maxi(0, state.law_cooldown_days - 1)
