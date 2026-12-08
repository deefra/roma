class_name Employment
extends RefCounted
## How much an employer trusts the player (GAME_DESIGN.md 8.3). One number from
## 0 to 100 for each employer, kept on the player's record, never shown: it
## shows in how the employer greets the player and in whether he takes him on.
## Numbers are in data/economy.json, employer_trust.


static func _cfg() -> Dictionary:
	return Content.economy["employer_trust"]


static func trust(state: GameState, employer_id: String) -> float:
	return float(state.player.trust.get(employer_id, _cfg()["start"]))


static func add_trust(state: GameState, employer_id: String, amount: float) -> void:
	state.player.trust[employer_id] = clampf(trust(state, employer_id) + amount, 0.0, float(_cfg()["max"]))


## "high", "normal" or "low": how his greeting goes.
static func mood(state: GameState, employer_id: String) -> String:
	var t := trust(state, employer_id)
	if t >= float(_cfg()["high_at"]):
		return "high"
	return "low" if t < float(_cfg()["low_at"]) else "normal"


## Whether he has the coin for a shift's pay, at the most it can come to.
static func can_pay(_state: GameState, employer: Character) -> bool:
	return employer.money >= int(Content.economy["work"]["pay"][1])


## Work is not there every day (GAME_DESIGN.md 8.5, research/poverty.md): with
## `chance`, or `lean_chance` in the lean months (economy.json, work), there is
## work for `who` today. The same answer all day and after loading, but
## different from one game to the next.
static func offered(state: GameState, who: String, chance: float, lean_chance: float) -> bool:
	var lean: bool = Content.economy["work"]["lean_months"].has(state.clock.month_id())
	var game := int(state.flags.get_or_add("work_seed", randi()))
	return DailyRng.make("work%d" % game, who, state.clock.day_index()).randf() < (lean_chance if lean else chance)


## Whether this employer has anything for the player to carry today.
static func has_work(state: GameState, employer_id: String) -> bool:
	var cfg: Dictionary = Content.economy["work"]
	return state.flags.get("always_work", false) or offered(state, employer_id, float(cfg["offer_chance"]), float(cfg["lean_offer_chance"]))


## The player works one shift a day.
static func worked_today(state: GameState) -> bool:
	return state.player.last_shift_day == state.clock.day_index()


## Everything it takes to start a shift for this employer now.
static func can_take_on(state: GameState, employer: Character) -> bool:
	return willing(state, employer.id) and not worked_today(state) and has_work(state, employer.id) and can_pay(state, employer)


## Whether he takes the player on today. The same answer all day (worked out
## from him and the date), and after loading a save.
static func willing(state: GameState, employer_id: String) -> bool:
	var cfg := _cfg()
	var t := trust(state, employer_id)
	if t >= float(cfg["always_hire_at"]):
		return true
	if t < float(cfg["refuse_below"]):
		return false
	var chance := lerpf(float(cfg["min_chance"]), 1.0, (t - float(cfg["refuse_below"])) / (float(cfg["always_hire_at"]) - float(cfg["refuse_below"])))
	return DailyRng.make("", employer_id, state.clock.day_index()).randf() < chance


## An employer who has learned of a fraud on him (he saw it, or was told) loses
## trust, once for each. Runs at midnight.
static func hear_of_fraud(state: GameState) -> void:
	for c: Character in state.npcs.values():
		for m in c.memories:
			if m["event"] == "fraud" and m["by"] == "player" and m["victim"] == c.id and not m.get("counted", false):
				m["counted"] = true
				add_trust(state, c.id, -float(Content.work_events["staged"]["found_out_loss"]))


## Runs at midnight: lost trust comes back a little at a time.
static func new_day(state: GameState) -> void:
	var cfg := _cfg()
	for id: String in state.player.trust.keys():
		var t := float(state.player.trust[id])
		if t < float(cfg["start"]):
			state.player.trust[id] = minf(float(cfg["start"]), t + float(cfg["recover_per_day"]))
