class_name GameState
extends RefCounted
## Everything about one game that needs saving: the player, the other named
## people, the date, and the state of the city.
##
## Rules in scripts/systems/ change this; main.gd shows it on screen.

## Bump this when the save format changes in a way old saves can't handle.
## 2: money in asses. 3: vertical slice (schedules, bread market, memories).
## Fields added since then (favours, acquaintance, employer trust...) all load
## with a default when an older save lacks them, so the number has stayed 3.
## Bump it only when an old save could not be read at all.
const SAVE_VERSION := 3

var clock: GameClock
var player: Character
## Named NPCs by id. Their records persist: they earn, spend, eat and remember.
var npcs: Dictionary = {}

## The market: one GoodState for each good in data/goods.json, by good id
## (see systems/economy.gd). Bread is the one that is made and sold so far.
var goods: Dictionary[String, GoodState] = {}
## Laws affecting the market now: [{"law", "days_left", "supply_multiply", "price_multiply"}].
var measures: Array[Dictionary] = []

var unrest := 0
## Days until another measure can be brought before the Senate.
var law_cooldown_days := 0
## Named facts about the world that are either true or not, e.g. "profiteer"
## (the player profited from making bread expensive). Stored as name -> true.
var flags: Dictionary = {}
## Counts incidents (such as thefts) so each gets its own id.
var incident_counter := 0

## Worked-out answers kept so they need not be recomputed many times a frame.
## None of this is saved; it is rebuilt when needed (see systems/patronage.gd).
## Everyone who holds a morning reception, in a fixed order (null = not worked out yet).
var great_men_cache: Array[Character] = []
var great_men_known := false
## When each great man's doors open and close, by "id:day" (see Patronage.reception_times).
var reception_cache: Dictionary = {}
## The game minute from which some open promise may be overdue; nothing needs
## checking before then (see Favours.break_overdue).
var next_promise_due := 0.0


static func new_game(player_name: String, station_id: String) -> GameState:
	var s := GameState.new()
	var settings := Content.settings
	s.clock = GameClock.create(settings["start_month"], int(settings["start_day"]), float(settings["start_hour"]))
	s.player = Character.from_station(player_name, Content.find_station(station_id))
	s.player.hunger = float(Content.economy["survival"]["start_hunger"])
	s._add_missing_npcs()
	s._add_missing_goods()
	Patronage.draw_clients(s)
	Economy.bake(s)
	return s


## Creates records for people in people.json that this game doesn't have yet.
## Lets new people added to the data appear in older saves.
func _add_missing_goods(saved: Dictionary = {}) -> void:
	for id: String in Content.goods:
		var normal := int(Content.goods[id]["normal_price"])
		goods[id] = GoodState.from_dict(saved.get(id, {}), normal)
		if not saved.has(id) and Content.goods[id].has("market"):
			Market.stock_up(self, id)


func _add_missing_npcs() -> void:
	for entry: Dictionary in Content.people:
		if not npcs.has(entry["id"]):
			npcs[entry["id"]] = Character.from_content(entry)


## Removes flags that only mattered on one day (a client's good or bad word at
## that day's reception, "word:good:<host>:<day>"), so the saved game does not
## grow for ever. Run when a new day begins.
func prune_flags() -> void:
	var today := clock.day_index()
	for key: String in flags.keys():
		if key.begins_with("word:") and int(key.get_slice(":", key.count(":"))) < today:
			flags.erase(key)


## The state of bread, the good most of the game is about so far.
func bread() -> GoodState:
	return goods["bread"]


func to_dict() -> Dictionary:
	var goods_data := {}
	for id: String in goods:
		goods_data[id] = goods[id].to_dict()
	var npc_data := {}
	for id: String in npcs:
		npc_data[id] = npcs[id].to_dict()
	return {
		"save_version": SAVE_VERSION,
		"clock": clock.to_dict(),
		"player": player.to_dict(),
		"npcs": npc_data,
		"city": {
			"goods": goods_data,
			"measures": measures.duplicate(true),
			"unrest": unrest,
			"law_cooldown_days": law_cooldown_days,
			"flags": flags.keys(),
			"incident_counter": incident_counter,
		},
	}


## Returns null if the data is too broken to use.
static func from_dict(d: Dictionary) -> GameState:
	if typeof(d.get("player")) != TYPE_DICTIONARY:
		return null
	var s := GameState.new()
	s.clock = GameClock.from_dict(d.get("clock", {}))
	s.player = Character.from_dict(d["player"])
	var npc_data: Dictionary = d.get("npcs", {})
	for id: String in npc_data:
		s.npcs[id] = Character.from_dict(npc_data[id])
	s._add_missing_npcs()
	var city: Dictionary = d.get("city", {})
	var goods_data: Dictionary = city.get("goods", {})
	# Saves from before goods existed kept the bread's numbers in the city itself.
	if not goods_data.has("bread") and city.has("bread_price"):
		goods_data["bread"] = {"price": city["bread_price"], "stock": city.get("bread_stock", 0), "made": city.get("bread_baked", 0),
			"in_store": city.get("bread_in_bakery", 0), "deliveries_made": city.get("bread_deliveries_made", 0)}
	s._add_missing_goods(goods_data)
	for m: Variant in city.get("measures", []):
		if typeof(m) == TYPE_DICTIONARY:
			s.measures.append({
				"law": str(m.get("law", "")),
				"days_left": int(m.get("days_left", 0)),
				"supply_multiply": float(m.get("supply_multiply", 1.0)),
				"price_multiply": float(m.get("price_multiply", 1.0)),
				"goods": m.get("goods", ["bread"]),
			})
	s.unrest = int(city.get("unrest", 0))
	s.law_cooldown_days = int(city.get("law_cooldown_days", 0))
	for f: Variant in city.get("flags", []):
		s.flags[str(f)] = true
	s.incident_counter = int(city.get("incident_counter", 0))
	# Saves from before clients were drawn get their draw now.
	if not s.flags.has(Patronage.DRAWN_FLAG):
		Patronage.draw_clients(s)
	return s
