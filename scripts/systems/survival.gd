class_name Survival
extends RefCounted
## Hunger and collapsing from it (GAME_DESIGN.md 4.8).
## Numbers come from the "survival" section of data/economy.json.


## Adds hunger for time that passed while the person was going about their day.
static func add_hunger(c: Character, game_minutes: float) -> void:
	var days := float(Content.economy["survival"]["days_from_full_to_starving"])
	var per_minute := 100.0 / (days * GameClock.MINUTES_PER_DAY)
	c.hunger = minf(100.0, c.hunger + per_minute * game_minutes)
	if c.mouths > 0:
		c.family_hunger = minf(100.0, c.family_hunger + per_minute * game_minutes)


static func eat(c: Character, relief: float) -> void:
	c.hunger = maxf(0.0, c.hunger - relief)


## If the person is starving, they collapse: they lose some money and wake up
## less hungry. Returns the money lost, or -1 if they did not collapse.
static func collapse_if_starving(c: Character) -> int:
	if c.hunger < 100.0:
		return -1
	var cfg: Dictionary = Content.economy["survival"]
	var lost := mini(c.money, int(cfg["collapse_money_lost"]))
	c.money -= lost
	c.hunger = float(cfg["hunger_after_collapse"])
	return lost


## How many game minutes a collapse costs.
static func collapse_minutes() -> float:
	return float(Content.economy["survival"]["collapse_hours_lost"]) * 60.0
