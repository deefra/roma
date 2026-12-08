extends Node
## Content: loads every data file in res://data/ when the game starts and
## checks it for mistakes.
##
## Game rules read people, prices, text and laws from here instead of having
## them written into the code. That way the same engine can later run
## different content (for example the story mode).
##
## This script is an "autoload": Godot creates it once at startup and any
## script can reach it by the name `Content` (see project.godot).
##
## In the JSON files, any key starting with "_" (such as "_note", "_verify" or
## "_simplified") is a note for humans. The game ignores it.

## The folder the data files are read from. Change it (before load_all) to run
## the game on another set of data, for example a test set or a mod.
var data_dir := "res://data/"

## Roles the game code knows how to handle. Every person in people.json must
## use one of these. A new role needs new code as well as new data.
const KNOWN_ROLES := ["noble", "baker", "merchant", "townsperson"]
## Activities the game knows how to carry out (schedules.json).
const KNOWN_ACTIVITIES := ["home", "work", "buy_bread", "wander", "receive"]

var settings: Dictionary = {}
var calendar: Dictionary = {}
var social: Dictionary = {}
var stations: Array = []
var people: Array = []
var crowds: Dictionary = {}
var map: Dictionary = {}
var economy: Dictionary = {}
## What can happen while the player carries crates by hand (work_events.json).
var work_events: Dictionary = {}
## The great houses' dinners (dinners.json).
var dinners: Dictionary = {}
## Knucklebones (gambling.json).
var gambling: Dictionary = {}
## What the bag shows and holds (items.json).
var items: Dictionary = {}
## Fishing in the river (fishing.json).
var fishing: Dictionary = {}
var laws: Dictionary = {}
var dialogue: Dictionary = {}
## Witnesses, opinions, gossip and patronage (society.json).
var society: Dictionary = {}
## Lines said to the player outside conversations (text.json): section -> name -> line.
var text: Dictionary = {}
## Good id -> good (goods.json): name, unit, normal price, where it is sold.
var goods: Dictionary = {}
## Businesses that make goods (businesses.json).
var businesses: Array = []
## Job id -> job (jobs.json).
var jobs: Dictionary = {}
## Schedule id -> list of steps (schedules.json).
var schedules: Dictionary = {}

## Every problem found while loading. Empty means all content is fine.
var errors: PackedStringArray = []

## Lookups built once after loading, so nobody has to search the lists.
## Person id -> entry in people.json.
var _person_by_id: Dictionary = {}
## Person id -> the id of the person whose stand-in they are (people.json, stand_in).
var _stands_in_for: Dictionary = {}
## Schedule id -> true if the routine includes a morning reception.
var _receives: Dictionary = {}


func _ready() -> void:
	load_all()


func load_all() -> void:
	errors.clear()
	settings = _load_file("settings.json")
	calendar = _load_file("calendar.json")
	social = _load_file("social.json")
	map = _load_file("map.json")
	crowds = _load_file("crowds.json")
	economy = _load_file("economy.json")
	work_events = _load_file("work_events.json")
	dinners = _load_file("dinners.json")
	gambling = _load_file("gambling.json")
	items = _load_file("items.json")
	fishing = _load_file("fishing.json")
	laws = _load_file("laws.json")
	dialogue = _load_file("dialogue.json")
	text = _load_file("text.json")
	society = _load_file("society.json")
	var station_file := _load_file("stations.json")
	var people_file := _load_file("people.json")
	var goods_file := _load_file("goods.json")
	var jobs_file := _load_file("jobs.json")
	var schedules_file := _load_file("schedules.json")
	var businesses_file := _load_file("businesses.json")

	# Only check the details once every file could at least be read.
	if errors.is_empty():
		_check("stations.json", station_file, {"date_range?": "dict", "stations": "array"})
		_check("people.json", people_file, {"people": "array"})
		_check("jobs.json", jobs_file, {"jobs": "dict"})
		_check("schedules.json", schedules_file, {"schedules": "dict"})
	if errors.is_empty():
		stations = station_file["stations"]
		people = people_file["people"]
		jobs = jobs_file["jobs"]
		if _check("goods.json", goods_file, {"goods": "dict"}):
			goods = goods_file["goods"]
		if _check("businesses.json", businesses_file, {"businesses": "array"}):
			businesses = businesses_file["businesses"]
		schedules = schedules_file["schedules"]
		_build_indexes()
		_validate_all()
		_validate_work_events()
		_validate_dinners()
		_validate_gambling()
		_validate_items()
		_validate_fishing()

	for e in errors:
		push_error("[Content] " + e)
	if errors.is_empty():
		print("[Content] All data files loaded and checked.")


# ---------------------------------------------------------------------------
# Small helpers other scripts use to turn JSON values into Godot values.
# ---------------------------------------------------------------------------

static func to_vec2(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func to_rect(a: Array) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))


## Colour from text like "#a0522d". An empty string means "no colour".
static func to_color(s: String) -> Color:
	return Color(0, 0, 0, 0) if s == "" else Color(s)


## A business's entry in businesses.json, or {} if there is none.
func find_business(id: String) -> Dictionary:
	for b: Dictionary in businesses:
		if b["id"] == id:
			return b
	return {}


func find_station(id: String) -> Dictionary:
	for s: Dictionary in stations:
		if s["id"] == id:
			return s
	return {}


## A person's entry in people.json, or {} if there is none.
func find_person(id: String) -> Dictionary:
	return _person_by_id.get(id, {})


## The person whose business this person minds while they are away (the one
## whose "stand_in" names them), or "" if none.
func stands_in_for(id: String) -> String:
	return _stands_in_for.get(id, "")


## True if this routine (schedules.json) includes a morning reception, so
## whoever follows it holds one and can take clients.
func schedule_receives(schedule_id: String) -> bool:
	return _receives.get(schedule_id, false)


## Builds the lookups above. Called once the files have been loaded and checked.
func _build_indexes() -> void:
	_person_by_id.clear()
	_stands_in_for.clear()
	_receives.clear()
	for p: Variant in people:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		_person_by_id[p.get("id")] = p
		if p.get("stand_in", "") != "":
			_stands_in_for[p["stand_in"]] = p.get("id", "")
	for id: String in schedules:
		if id.begins_with("_"):
			continue
		for step: Variant in schedules[id]:
			if typeof(step) == TYPE_DICTIONARY and step.get("do") == "receive":
				_receives[id] = true


## Display name of an order or census class, e.g. social_name("orders", "patrician").
func social_name(list_key: String, id: String) -> String:
	for entry: Dictionary in social.get(list_key, []):
		if entry["id"] == id:
			return entry["name"]
	return "Unknown"


## The id of the place or building that plays `role` in the rules (map.json, roles).
func place_for(role: String) -> String:
	return String(map["roles"][role])


## A line from text.json, "section.name", with each {value} in it filled in from
## `values`. A missing line is reported and shows as its own key.
func say(key: String, values: Dictionary = {}) -> String:
	var line: Variant = text.get(key.get_slice(".", 0), {}).get(key.get_slice(".", 1))
	if typeof(line) != TYPE_STRING:
		push_error("[Content] text.json has no line \"%s\"" % key)
		return key
	var result: String = line
	for name: String in values:
		result = result.replace("{%s}" % name, str(values[name]))
	return result


# ---------------------------------------------------------------------------
# Loading
# ---------------------------------------------------------------------------

func _load_file(file: String) -> Dictionary:
	var path := data_dir + file
	if not FileAccess.file_exists(path):
		errors.append("%s: file not found" % file)
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s, line %d: %s" % [file, json.get_error_line(), json.get_error_message()])
		return {}
	if typeof(json.data) != TYPE_DICTIONARY:
		errors.append("%s: the file should start with { and end with }" % file)
		return {}
	return json.data


# ---------------------------------------------------------------------------
# Checking. Each check describes which fields an entry must have and what
## kind of value each holds. A "?" after a field name means it is optional.
# "money", "money_pair" and "money_list" are written in asses and are turned
# into quarter-asses here (see systems/money.gd), so every money field must be
# declared as one of them.
# ---------------------------------------------------------------------------

## Ids found while checking one file, needed to check the files that refer to it.
var _order_ids: Array = []
var _census_ids: Array = []
var _building_ids: Array = []
var _place_ids: Array = []
var _stall_ids: Array = []
## The shape of a date_range entry (social.json, calendar.json).
const DATE_RANGE := {"from_bc": "int", "to_bc": "int"}


func _validate_all() -> void:
	# The map comes before jobs and people, which refer to its buildings and places;
	# social comes before stations and people, for the same reason.
	_validate_settings()
	_validate_calendar()
	_validate_social()
	_validate_stations()
	_validate_map()
	_validate_jobs_and_schedules()
	_validate_people()
	_validate_goods()
	_validate_businesses()
	_validate_crowds()
	_validate_economy()
	_validate_laws()
	_validate_society()
	_validate_text()
	_validate_dialogue()


func _validate_settings() -> void:
	_check("settings.json", settings, {
		"day_length_seconds": "number", "start_month": "string", "start_day": "int",
		"start_hour": "number", "player_walk_speed": "number", "player_run_speed": "number",
		"talk_distance": "number", "npc_walk_speed": "number", "zoom": "dict", "dev_tools?": "bool"})
	if typeof(settings.get("zoom")) == TYPE_DICTIONARY:
		_check("settings.json, zoom", settings["zoom"], {"default": "number", "closest": "number", "step": "number"})
	if _is_num(settings.get("day_length_seconds")) and float(settings["day_length_seconds"]) <= 0:
		_fail("settings.json", "day_length_seconds must be more than 0")

func _validate_calendar() -> void:
	if _check("calendar.json", calendar, {"date_range": "dict", "months": "array", "parts_of_day": "array"}):
		_check("calendar.json, date_range", calendar["date_range"], DATE_RANGE)
		var month_ids := _check_list("calendar.json", "months", calendar["months"], {"id": "string", "name": "string", "days": "int"})
		_check_list("calendar.json", "parts_of_day", calendar["parts_of_day"], {"from_hour": "number", "name": "string"})
		var start_month: Variant = settings.get("start_month")
		if not month_ids.has(start_month):
			_fail("settings.json", "start_month \"%s\" is not a month id in calendar.json" % start_month)
		else:
			for m: Dictionary in calendar["months"]:
				if m["id"] == start_month and _is_num(settings.get("start_day")) \
						and (int(settings["start_day"]) < 1 or int(settings["start_day"]) > int(m["days"])):
					_fail("settings.json", "start_day %d does not exist in %s" % [int(settings["start_day"]), m["name"]])

func _validate_social() -> void:
	if _check("social.json", social, {"date_range": "dict", "orders": "array", "census_classes": "array"}):
		_check("social.json, date_range", social["date_range"], DATE_RANGE)
		var entry_schema := {"id": "string", "name": "string", "description": "string"}
		_order_ids = _check_list("social.json", "orders", social["orders"], entry_schema)
		_census_ids = _check_list("social.json", "census_classes", social["census_classes"], entry_schema)

func _validate_stations() -> void:
	var station_ids := _check_list("stations.json", "stations", stations, {
		"id": "string", "name": "string", "difficulty": "string", "order": "string",
		"census_class": "string", "standing": "int", "money": "money", "tunic": "color",
		"stripe": "color_or_empty", "spawn": "pair", "description": "string", "playable?": "bool", "home?": "string"})
	if station_ids.is_empty():
		_fail("stations.json", "there must be at least one station")
	for i in stations.size():
		var s: Dictionary = stations[i]
		var where := "stations.json, entry %d (%s)" % [i + 1, s.get("id", "?")]
		if not _order_ids.has(s.get("order")):
			_fail(where, "order \"%s\" is not listed in social.json" % s.get("order"))
		if not _census_ids.has(s.get("census_class")):
			_fail(where, "census_class \"%s\" is not listed in social.json" % s.get("census_class"))

## What the town is drawn with (world/map_painter.gd).
func _validate_map_looks() -> void:
	for entry: Variant in map["scenery"]:
		if typeof(entry) != TYPE_DICTIONARY or not MapPainter.SCENERY_KINDS.has(str(entry.get("kind", ""))) or not _is_pair(entry.get("at")):
			_fail("map.json, scenery", "each needs \"kind\" (one of %s) and \"at\": [x, y]" % ", ".join(MapPainter.SCENERY_KINDS))
	for at: Variant in map["smoke"]:
		if not _is_pair(at):
			_fail("map.json, smoke", "each needs to be [x, y]")
	for entry: Variant in map["light"]:
		if typeof(entry) != TYPE_ARRAY or entry.size() != 2 or not Color.html_is_valid(str(entry[1])):
			_fail("map.json, light", "each needs to be [hour, \"#colour\"]")
	for b: Variant in map.get("buildings", []):
		if typeof(b) == TYPE_DICTIONARY and not MapPainter.BUILDING_STYLES.has(str(b.get("style", ""))):
			_fail("map.json, building \"%s\"" % b.get("id", "?"), "\"style\" must be one of %s" % ", ".join(MapPainter.BUILDING_STYLES))
	for s: Variant in map.get("stalls", []):
		if typeof(s) == TYPE_DICTIONARY and not MapPainter.STALL_LOOKS.has(str(s.get("look", ""))):
			_fail("map.json, stall \"%s\"" % s.get("id", "?"), "\"look\" must be one of %s" % ", ".join(MapPainter.STALL_LOOKS))


func _is_pair(v: Variant) -> bool:
	return typeof(v) == TYPE_ARRAY and v.size() == 2


func _validate_map() -> void:
	if _check("map.json", map, {
			"world_size": "pair", "gaming_corner": "pair", "ground": "dict", "road_color": "color",
			"roads": "array", "plaza": "dict", "places": "array", "stalls?": "array", "buildings": "array", "roles": "dict", "water?": "array", "quays?": "array", "place_names?": "array", "scenery": "array", "smoke": "array", "light": "array"}):
		if map.has("water"):
			_check_list("map.json", "water", map["water"], {"rect": "rect", "color": "color", "label": "string"})
		_check("map.json, ground", map["ground"], {"earth": "color", "grass": "color"})
		_validate_map_looks()
		_check("map.json, plaza", map["plaza"], {"rect": "rect", "color": "color", "label": "string", "label_color": "color", "pool": "pair"})
		for i in map["roads"].size():
			if _type_problem(map["roads"][i], "rect") != "":
				_fail("map.json, road %d" % (i + 1), "should be four numbers like [0, 720, 1800, 70]")
		_building_ids = _check_list("map.json", "buildings", map["buildings"], {"id": "string", "label": "string", "style": "string", "rect": "rect", "wall": "color", "roof": "color", "landlord?": "string"})
		_place_ids = _check_list("map.json", "places", map["places"], {"id": "string", "center": "pair", "radius": "number"})
		if _check("map.json, roles", map["roles"], {"public_square": "string", "senate_house": "string", "bakery": "string"}):
			for role: String in ["public_square", "senate_house", "bakery"]:
				var role_id: String = map["roles"][role]
				var known := _place_ids if role == "public_square" else _building_ids
				if not known.has(role_id):
					_fail("map.json, roles", "%s is \"%s\", which is not a %s in this file" % [role, role_id, "place" if role == "public_square" else "building"])
		if map.has("stalls"):
			_stall_ids = _check_list("map.json", "stalls", map["stalls"], {"id": "string", "label": "string", "rect": "rect", "awning": "color", "look": "string", "seller_side?": "string", "queue?": "pair"})
			for st: Dictionary in map["stalls"]:
				if not ["north", "south"].has(st.get("seller_side", "south")):
					_fail("map.json, stall \"%s\"" % st.get("id", "?"), "seller_side should be \"north\" or \"south\"")

func _validate_jobs_and_schedules() -> void:
	for job_id: String in jobs:
		if not job_id.begins_with("_"):
			var jw := "jobs.json, job \"%s\"" % job_id
			if not _check(jw, jobs[job_id], {
					"name": "string", "wage": "money", "hire_chance?": "number", "lean_hire_chance?": "number", "style?": "string", "indoor_share?": "number",
					"store?": "string", "carry_to?": "array", "work_wander?": "number"}):
				continue
			var job: Dictionary = jobs[job_id]
			var style: String = job.get("style", "stand")
			if not ["stand", "indoors", "stall", "carry"].has(style):
				_fail(jw, "style should be \"stand\", \"indoors\", \"stall\" or \"carry\"")
			if style == "stall" and not _building_ids.has(job.get("store", "")):
				_fail(jw, "a stall job needs a \"store\": the building its goods are fetched from")
			if style == "carry":
				var targets: Array = job.get("carry_to", [])
				if targets.is_empty():
					_fail(jw, "a carry job needs \"carry_to\": a list of buildings to carry loads to")
				for t: Variant in targets:
					if not _building_ids.has(t):
						_fail(jw, "carry_to: \"%s\" is not a building in map.json" % t)
	for schedule_id: String in schedules:
		if schedule_id.begins_with("_"):
			continue
		var steps: Variant = schedules[schedule_id]
		var where := "schedules.json, \"%s\"" % schedule_id
		if typeof(steps) != TYPE_ARRAY or steps.is_empty():
			_fail(where, "should be a list of steps")
			continue
		var last := -1
		for i in steps.size():
			if not _check("%s step %d" % [where, i + 1], steps[i], {"from": "int", "do": "string", "place?": "string"}):
				continue
			var step: Dictionary = steps[i]
			if i == 0 and int(step["from"]) != 0:
				_fail(where, "the first step must start at hour 0")
			if int(step["from"]) <= last or int(step["from"]) > 23:
				_fail("%s step %d" % [where, i + 1], "hours must go up, between 0 and 23")
			last = int(step["from"])
			if not KNOWN_ACTIVITIES.has(step["do"]):
				_fail("%s step %d" % [where, i + 1], "\"%s\" is not a known activity. Known: %s" % [step["do"], ", ".join(KNOWN_ACTIVITIES)])
			if step["do"] == "wander" and not (_place_ids.has(step.get("place")) or _building_ids.has(step.get("place"))):
				_fail("%s step %d" % [where, i + 1], "wander needs a \"place\" from map.json")

func _validate_people() -> void:
	var person_ids := _check_list("people.json", "people", people, {
		"id": "string", "name": "string", "role": "string", "standing": "int",
		"position?": "pair", "tunic": "color", "stripe?": "color_or_empty",
		"attendants?": "bool", "order?": "string", "census_class?": "string", "money?": "money",
		"status?": "string", "owner?": "string", "home": "string", "job?": "string",
		"workplace?": "string", "schedule": "string", "shops?": "string", "habit?": "string",
		"sex": "string", "patron?": "string", "stand_in?": "string", "estate_income?": "money", "daily_income?": "money", "employer?": "string", "mouths?": "int", "household_income?": "money", "thrift?": "string"})
	for i in people.size():
		var p: Dictionary = people[i]
		var where := "people.json, entry %d (%s)" % [i + 1, p.get("id", "?")]
		if p.get("id") == "player":
			_fail(where, "the id \"player\" is reserved for the player")
		if not KNOWN_ROLES.has(p.get("role")):
			_fail(where, "role \"%s\" is unknown. Known roles: %s" % [p.get("role"), ", ".join(KNOWN_ROLES)])
		if p.get("order", "") != "" and not _order_ids.has(p["order"]):
			_fail(where, "order \"%s\" is not listed in social.json" % p["order"])
		if p.get("census_class", "") != "" and not _census_ids.has(p["census_class"]):
			_fail(where, "census_class \"%s\" is not listed in social.json" % p["census_class"])
		if not _building_ids.has(p.get("home")):
			_fail(where, "home \"%s\" is not a building in map.json" % p.get("home"))
		if p.get("workplace", "") != "" and not (_building_ids.has(p["workplace"]) or _place_ids.has(p["workplace"]) or _stall_ids.has(p["workplace"])):
			_fail(where, "workplace \"%s\" is not a building, place or stall in map.json" % p["workplace"])
		if jobs.get(p.get("job", ""), {}).get("style", "") == "stall" and not _stall_ids.has(p.get("workplace", "")):
			_fail(where, "a stall job needs a stall from map.json as its workplace")
		if not schedules.has(p.get("schedule")):
			_fail(where, "schedule \"%s\" is not in schedules.json" % p.get("schedule"))
		if p.get("job", "") != "" and not jobs.has(p["job"]):
			_fail(where, "job \"%s\" is not in jobs.json" % p["job"])
		if not ["free", "enslaved"].has(p.get("status", "free")):
			_fail(where, "status should be \"free\" or \"enslaved\"")
		if p.get("status", "free") == "enslaved" and not person_ids.has(p.get("owner", "")):
			_fail(where, "an enslaved person needs an \"owner\" from people.json")
		if p.has("habit") and not society.get("routine", {}).get("habits", {}).has(p["habit"]):
			_fail(where, "habit \"%s\" is not listed in society.json, routine, habits" % p["habit"])
		if not ["self", "household", "none"].has(p.get("shops", "self")):
			_fail(where, "shops should be \"self\", \"household\" or \"none\"")
		if not ["cautious", "usual", "carefree"].has(p.get("thrift", "usual")):
			_fail(where, "thrift should be \"cautious\", \"usual\" or \"carefree\"")
		if not ["male", "female"].has(p.get("sex")):
			_fail(where, "sex should be \"male\" or \"female\"")
		if p.get("patron", "") != "":
			var great: Dictionary = find_person(p["patron"])
			if great.is_empty() or not schedule_receives(great.get("schedule", "")):
				_fail(where, "patron \"%s\" should be someone in people.json whose routine includes \"receive\"" % p["patron"])
		if p.get("employer", "") != "" and (find_person(p["employer"]).is_empty() or p["employer"] == p.get("id")):
			_fail(where, "employer \"%s\" should be someone else in people.json" % p["employer"])
		if p.get("stand_in", "") != "":
			if find_person(p["stand_in"]).is_empty() or p["stand_in"] == p.get("id"):
				_fail(where, "stand_in \"%s\" should be someone else in people.json" % p["stand_in"])

func _validate_goods() -> void:
	if goods.has("bread") and goods["bread"].has("market"):
		_fail("goods.json", "bread has its own rules (economy.json, bread): it should not have a \"market\" block")
	if not goods.has("bread"):
		_fail("goods.json", "there must be a good \"bread\"")
	for id: String in goods:
		if id.begins_with("_"):
			continue
		var where := "goods.json, \"%s\"" % id
		if _check(where, goods[id], {"name": "string", "unit": "string", "unit_plural": "string", "normal_price": "money", "sold_at?": "string", "market?": "dict", "lot?": "dict", "recipe?": "dict", "demand?": "dict", "perishes?": "bool", "source?": "string", "shipments?": "dict", "store?": "dict", "tier?": "string"}):
			if not ["essential", "comfort", "luxury"].has(goods[id].get("tier", "comfort")):
				_fail(where, "tier should be \"essential\", \"comfort\" or \"luxury\"")
			if int(goods[id]["normal_price"]) < 1:
				_fail(where, "normal_price must be at least 0.25")
			var kinds := ["market", "recipe", "source"].filter(func(k: String) -> bool: return goods[id].has(k))
			if kinds.size() != 1:
				_fail(where, "needs exactly one of \"market\", \"recipe\" or \"source\"")
			if goods[id].has("sold_at") or not goods[id].has("source"):
				if not _stall_ids.has(goods[id].get("sold_at", "")):
					_fail(where, "sold_at \"%s\" is not a stall in map.json" % goods[id].get("sold_at", ""))
			if goods[id].has("source") and not ["river", "outside"].has(goods[id]["source"]):
				_fail(where, "source must be \"river\" or \"outside\"")
			if goods[id].get("source", "") == "river":
				if not goods[id].has("shipments") or not goods[id].has("store"):
					_fail(where, "a good that comes by river needs \"shipments\" and \"store\" blocks")
				else:
					_check(where + ", shipments", goods[id]["shipments"], {"cargo_variation": "number", "lean_share": "number", "stock_up_months": "array", "winter_days": "number", "every_days": "int", "lean_every_days": "int", "lean_months": "array", "arrives_hour": "int", "unloaded_by_hour": "int", "porter_load": "number", "cost_share": "number"})
					_check(where + ", store", goods[id]["store"], {"comfortable_days": "number", "max_price": "money", "capacity": "number"})
			if goods[id].has("market"):
				_check(where + ", market", goods[id]["market"], {
					"per_person_per_day": "number", "supply_ratio": "number", "supply_variation": "number",
					"min_price": "money", "max_price": "money", "hunger_relief?": "number", "each_mouth?": "bool", "bulk_share?": "number", "cost_share": "number", "stall_price": "money", "passers_per_day?": "number"})
			if goods[id].has("lot"):
				if not goods[id].has("market"):
					_fail(where, "a good sold in lots needs a \"market\" block")
				_check(where + ", lot", goods[id]["lot"], {"units": "int", "price": "money", "bulk_share": "number", "dealer_cost_share": "number"})

	# Recipes come last: they compare their ingredients' prices.
	for id: String in goods:
		if not id.begins_with("_") and goods[id].has("recipe"):
			_validate_recipe("goods.json, \"%s\"" % id, goods[id])


func _validate_recipe(where: String, good: Dictionary) -> void:
	if not good.has("demand"):
		_fail(where, "a made good needs a \"demand\" block")
	else:
		_check(where + ", demand", good["demand"], {"per_person_per_day": "number", "supply_ratio": "number", "supply_variation": "number", "min_price": "money", "max_price": "money"})
	if not _check(where + ", recipe", good["recipe"], {"needs": "dict", "makes": "int", "tools?": "array"}):
		return
	var recipe: Dictionary = good["recipe"]
	if int(recipe["makes"]) < 1 or recipe["needs"].is_empty():
		_fail(where, "a recipe needs at least one ingredient and must make at least 1")
		return
	var cost := 0.0
	var known := true
	for input: String in recipe["needs"]:
		var used: Variant = recipe["needs"][input]
		if not goods.has(input) or not goods[input].has("source"):
			_fail(where, "ingredient \"%s\" must be a good with a \"source\" (buying from another business is not built yet)" % input)
			known = false
		elif not _is_num(used) or float(used) <= 0.0:
			_fail(where, "the amount of \"%s\" should be a number above 0" % input)
			known = false
		else:
			cost += float(used) * float(goods[input]["normal_price"])
	if known and cost / float(recipe["makes"]) >= float(good["normal_price"]):
		_fail(where, "the recipe loses money: its ingredients cost as much as the product sells for, or more")


func _validate_businesses() -> void:
	_check_list("businesses.json", "businesses", businesses, {"id": "string", "name": "string", "keeper": "string", "makes?": "array", "deals?": "array", "tools?": "array", "holds_back?": "bool", "starts_with?": "dict", "building?": "string", "quay?": "string", "restock_hour?": "int", "delivered_by_hour?": "int"})
	for shop: Variant in businesses:
		if typeof(shop) == TYPE_DICTIONARY and shop.has("restock_hour") and not (shop.has("delivered_by_hour") and _building_ids.has(shop.get("building", ""))):
			_fail("businesses.json, \"%s\"" % shop.get("id", "?"), "a business with a restock_hour needs a delivered_by_hour and a \"building\"")
	var made: Array = []
	var dealt: Array = []
	var quay_ids := _check_list("map.json", "quays", map.get("quays", []), {"id": "string", "landing": "pair", "boat": "pair"})
	for b: Variant in businesses:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		var where := "businesses.json, \"%s\"" % b.get("id", "?")
		if find_person(str(b.get("keeper", ""))).is_empty():
			_fail(where, "keeper \"%s\" is not in people.json" % b.get("keeper"))
		for good: Variant in b.get("makes", []):
			if not goods.has(good) or not goods[good].has("recipe"):
				_fail(where, "makes \"%s\", which is not a good with a recipe" % good)
				continue
			made.append(good)
			for tool: Variant in goods[good]["recipe"].get("tools", []):
				if not b.get("tools", []).has(tool):
					_fail(where, "making %s needs the tool \"%s\"" % [good, tool])
		for good: Variant in b.get("deals", []):
			if not goods.has(good) or goods[good].get("source", "") != "river":
				_fail(where, "deals in \"%s\", which is not a good that comes by river" % good)
				continue
			dealt.append(good)
			if not _building_ids.has(b.get("building", "")) or not quay_ids.has(b.get("quay", "")):
				_fail(where, "a dealer needs a \"building\" (its store) and a \"quay\" from map.json")
	for id: String in goods:
		if id.begins_with("_"):
			continue
		if goods[id].has("recipe") and not made.has(id):
			_fail("goods.json, \"%s\"" % id, "has a recipe, but no business makes it")
		if goods[id].get("source", "") == "river" and not dealt.has(id):
			_fail("goods.json, \"%s\"" % id, "comes by river, but no business deals in it")
	if not goods.get("bread", {}).has("recipe"):
		_fail("goods.json", "bread needs a recipe: the bread line and the counter depend on it")


func _validate_crowds() -> void:
	if _check("crowds.json", crowds, {"attendant": "dict", "beggar": "dict", "porter": "dict"}):
		_check("crowds.json, porter", crowds["porter"], {"name": "string", "standing": "int", "tunic": "color", "count": "int", "speed": "number"})
		if _check("crowds.json, attendant", crowds["attendant"], {"name": "string", "standing": "int", "tunic": "color", "offsets": "array"}):
			for off: Variant in crowds["attendant"]["offsets"]:
				if _type_problem(off, "pair") != "":
					_fail("crowds.json, attendant", "each offset should be two numbers like [-45, 0]")
		_check("crowds.json, beggar", crowds["beggar"], {
			"name": "string", "standing": "int", "tunic": "color", "wander": "number",
			"area": "rect", "min": "int", "max": "int", "price_step": "money"})

func _validate_economy() -> void:
	if _check("economy.json", economy, {
			"bread": "dict", "work": "dict", "survival": "dict", "rent": "dict",
			"charity": "dict", "unrest": "dict", "employer_trust": "dict", "market": "dict", "loans": "dict", "budget": "dict", "ordering": "dict"}):
		_check("economy.json, ordering", economy["ordering"], {"learn_rate": "number", "sold_out_raise": "number", "dealer_rate": "number"})
		_check("economy.json, rent", economy["rent"], {"per_day": "money", "keep_for_food": "money"})
		for b: Variant in map.get("buildings", []):
			if typeof(b) == TYPE_DICTIONARY and b.has("landlord") and find_person(str(b["landlord"])).is_empty():
				_fail("map.json, building \"%s\"" % b.get("id", "?"), "landlord \"%s\" is not in people.json" % b["landlord"])
		for s: Variant in stations:
			if typeof(s) == TYPE_DICTIONARY and s.has("home") and not _building_ids.has(s["home"]):
				_fail("stations.json, \"%s\"" % s.get("id", "?"), "home \"%s\" is not a building in map.json" % s["home"])
		if _check("economy.json, loans", economy["loans"], {"lend": "array", "borrow_amounts": "money_list", "borrow_fee_share": "number", "borrow_days": "int", "security_share": "number", "grace_days": "int"}):
			_check_list("economy.json, loans", "lend", economy["loans"]["lend"], {"amount": "money", "repay": "money", "days": "int"})
		_check("economy.json, market", economy["market"], {"settle_hours": "array", "till_deposit": "money", "stall_radius": "number", "shelf_days": "number", "credit_markup": "number", "credit_days": "int", "keeper_wage": "money"})
		if _check("economy.json, budget", economy.get("budget", {}), {"cushion_days": "dict", "spend_share": "number", "want_days": "number", "eat_fresh_at": "number"}):
			_check("economy.json, budget, cushion_days", economy["budget"]["cushion_days"], {"cautious": "number", "usual": "number", "carefree": "number"})
		_check("economy.json, bread", economy["bread"], {
			"expensive_at": "money", "hunger_relief": "number", "eat_when_hunger": "number", "loaves_to_keep": "int", "serve_minutes": "number", "errand_retry_minutes": "number", "front_wait_minutes": "number", "counter": "string", "deliveries": "array"})
		var bread_cfg: Dictionary = economy["bread"]
		var counter_found := false
		for st: Variant in map.get("stalls", []):
			if typeof(st) == TYPE_DICTIONARY and st.get("id") == bread_cfg.get("counter"):
				counter_found = true
		if bread_cfg.has("counter") and not counter_found:
			_fail("economy.json, bread", "counter \"%s\" is not a stall in map.json" % bread_cfg["counter"])
		if typeof(bread_cfg.get("deliveries")) == TYPE_ARRAY:
			var last_hour := -1
			for i in bread_cfg["deliveries"].size():
				var dw := "economy.json, bread, delivery %d" % (i + 1)
				if _check(dw, bread_cfg["deliveries"][i], {"hour": "int", "share": "number"}):
					var h := int(bread_cfg["deliveries"][i]["hour"])
					if h <= last_hour or h > 23:
						_fail(dw, "delivery hours must go up, between 0 and 23")
					last_hour = h
			if bread_cfg["deliveries"].is_empty():
				_fail("economy.json, bread", "deliveries needs at least one delivery")
		_check("economy.json, work", economy["work"], {"pay": "money_pair", "hours": "number", "hunger_cost": "number", "max_standing": "int", "job": "string", "auto_speed": "number", "wind_down_minutes": "number", "crates_per_shift": "int", "deliver_radius": "number", "post_radius": "number", "crate_minutes": "number", "drop_chance_per_second": "number", "lost_crate_pay": "money", "offer_chance": "number", "lean_offer_chance": "number", "lean_months": "array"})
		_check("economy.json, employer_trust", economy["employer_trust"], {"start": "number", "max": "number", "recover_per_day": "number", "reliable_gain": "number", "lost_crate_loss": "number", "late_loss": "number", "give_up_loss": "number", "always_hire_at": "number", "refuse_below": "number", "min_chance": "number", "high_at": "number", "low_at": "number"})
		_check("economy.json, survival", economy["survival"], {
			"start_hunger": "number", "days_from_full_to_starving": "number", "collapse_money_lost": "money",
			"collapse_hours_lost": "number", "hunger_after_collapse": "number"})
		_check("economy.json, charity", economy["charity"], {"coin": "money", "popularity_gain": "int"})
		_check("economy.json, unrest", economy["unrest"], {"daily_decrease": "int", "restless_at": "number", "per_restless_person": "int", "per_hungry_person": "int", "hungry_at": "number", "calm_when_at_most": "int", "popularity_loss_when_bread_expensive": "int"})

func _validate_laws() -> void:
	if _check("laws.json", laws, {"rules": "dict", "laws": "array"}):
		_check("laws.json, rules", laws["rules"], {"min_standing": "int", "cooldown_days": "int"})
		_check_list("laws.json", "laws", laws["laws"], {"id": "string", "name": "string", "summary": "string", "cost": "money", "effects": "dict", "message": "string", "reputation?": "dict"})
		for i in laws["laws"].size():
			var law: Variant = laws["laws"][i]
			if typeof(law) == TYPE_DICTIONARY and law.has("effects"):
				if _check("laws.json, law %d effects" % (i + 1), law["effects"], {
					"money?": "money", "standing?": "int", "popularity?": "int", "unrest?": "int",
					"market?": "dict", "set_flags?": "array"}):
					if law["effects"].has("market"):
						_check("laws.json, law %d market" % (i + 1), law["effects"]["market"], {
							"supply_multiply": "number", "price_multiply": "number", "days": "int"})
			if typeof(law) == TYPE_DICTIONARY and law.has("reputation"):
				_check("laws.json, law %d reputation" % (i + 1), law["reputation"], {
					"knows": "number", "while_hungry?": "number", "hungry_at?": "number",
					"job_while_in_force?": "dict", "indifferent_roles?": "array"})

func _validate_society() -> void:
	if _check("society.json", society, {"witness": "dict", "opinion": "dict", "events": "dict", "reactions": "dict", "gossip": "dict", "routine": "dict", "protest": "dict", "memory_days": "int", "patronage": "dict", "acquaintance": "dict", "favours": "dict", "call_in": "dict", "patron_asks": "dict", "morning_calls": "dict"}):
		_check("society.json, patron_asks", society["patron_asks"], {"escort_chance": "number", "summon_chance": "number", "escort_range": "number", "escort_slack_minutes": "number", "escort_due_minutes": "number", "escort_gain": "number", "summon_gain": "number"})
		_check("society.json, call_in", society["call_in"], {"opinion_bar": "number", "strong_word_gain": "number", "good_word_gain": "number", "bad_word_drop": "number", "bad_news_drop": "number"})
		_check("society.json, favours", society["favours"], {"max_per_day": "int", "check_every_minutes": "number", "ask_hours": "pair", "notice_range": "number",
			"call_out_minutes": "number", "standing_gap": "number", "min_opinion": "number", "ask_chance": "number", "again_after_days": "int",
			"never_roles": "array", "hand_jobs": "array", "hand_minutes": "number", "hand_hunger_cost": "number", "coin_amount": "money",
			"repay_after_days": "pair", "promise_due_hour": "int", "player_max_loaves": "int"})
		_check("society.json, acquaintance", society["acquaintance"], {"attend_range": "number", "attend_gain": "number", "known_at": "number", "noticed_at": "number", "max": "number", "fade_after_days": "int", "fade_per_day": "number"})
		_check("society.json, witness", society["witness"], {"steal_distance": "number", "sight_range": "number", "hearing_range": "number", "law_news_radius": "number"})
		_check("society.json, opinion", society["opinion"], {"client_protection": "number"})
		for kind: String in society["events"]:
			if kind.begins_with("_"):
				continue
			_check("society.json, events, \"%s\"" % kind, society["events"][kind], {
				"to_me?": "number", "saw?": "number", "heard?": "number", "told?": "number",
				"if_paid?": "number", "never_above?": "number", "from_law_data?": "bool"})
		# The kinds of memory the game itself creates must be described.
		for kind: String in Memory.EVENT_KINDS:
			if not society["events"].has(kind):
				_fail("society.json, events", "missing \"%s\" (the game remembers this kind of event)" % kind)
		_check("society.json, reactions", society["reactions"], {"refuse_trade_at": "int", "tier_down_one_at": "int", "tier_down_two_at": "int", "tier_up_one_at": "int"})
		_check("society.json, gossip", society["gossip"], {"home_chance": "number", "delivery_chance": "number", "shop_chance": "number", "street_range": "number", "street_cooldown_minutes": "number", "chat_chance": "number", "chat_minutes": "pair", "chat_share_chance": "number"})
		if _check("society.json, routine", society.get("routine", {}), {"daily_variation_minutes": "number", "habits": "dict"}):
			for h: String in society["routine"]["habits"]:
				_check("society.json, routine, habit \"%s\"" % h, society["routine"]["habits"][h], {"all": "number", "leave_wander": "number"})
		if _check("society.json, protest", society.get("protest", {}), {"hungry_at": "number", "calm_at": "number", "protest_minutes": "number", "hours": "pair",
				"again_after_minutes": "number", "never_roles": "array", "never_status": "array", "follow": "dict"}):
			_check("society.json, protest follow", society["protest"]["follow"], {
				"max_followers": "int", "notice_range": "number", "speed": "number", "lose_distance": "number",
				"follow_minutes": "number", "rest_minutes": "number", "shout_every_minutes": "pair"})
		if _check("society.json, morning_calls", society.get("morning_calls", {}), {
				"caller_schedules": "array", "caller_sex": "string", "client_share": "number",
				"client_call_chance": "number", "other_call_chance": "number", "call_hour": "int",
				"set_out_minutes": "pair", "doors_open": "pair", "reception_minutes": "pair", "disperse_minutes": "pair",
				"delay_until_hour": "int", "door_chance": "number"}):
			for s: Variant in society["morning_calls"]["caller_schedules"]:
				if not schedules.has(s):
					_fail("society.json, morning_calls", "caller_schedules: \"%s\" is not in schedules.json" % s)
		_check("society.json, patronage", society["patronage"], {"min_standing_gap": "int", "client_standing_bonus": "int", "salutatio_hours": "pair", "gift_chance": "number", "gift": "money_pair", "break_standing_loss": "int"})

func _validate_text() -> void:
	for section: String in text:
		if section.begins_with("_"):
			continue
		if typeof(text[section]) != TYPE_DICTIONARY:
			_fail("text.json", "section \"%s\" should be an object written in { }" % section)
			continue
		for line_name: String in text[section]:
			if not line_name.begins_with("_") and typeof(text[section][line_name]) != TYPE_STRING:
				_fail("text.json, %s" % section, "\"%s\" should be text in quotes" % line_name)

func _validate_dialogue() -> void:
	if _check("dialogue.json", dialogue, {
			"role_groups": "dict", "default_group": "string", "greetings": "dict",
			"attendant_turns_away": "string", "beggar": "dict", "protest": "dict", "law_talk": "dict", "rumors": "dict", "bread_line": "dict", "patronage": "dict", "theft": "dict", "work": "dict", "asks": "dict", "patron_asks": "dict"}):
		_check("dialogue.json, work", dialogue["work"], {"stand_in": "string", "no_work": "string", "done_today": "string", "refused": "string", "trust_high": "string", "trust_low": "string", "dropped": "string", "late": "string", "note_lost": "string", "note_late": "string", "note_reliable": "string"})
		var tiers := {"2": "string", "1": "string", "0": "string", "-1": "string", "-2": "string"}
		for group: String in dialogue["greetings"]:
			if not group.begins_with("_"):
				_check("dialogue.json, greetings \"%s\"" % group, dialogue["greetings"][group], tiers)
		var groups: Array = dialogue["role_groups"].values()
		groups.append(dialogue["default_group"])
		for group: Variant in groups:
			if not dialogue["greetings"].has(group):
				_fail("dialogue.json", "greeting group \"%s\" is used but has no greetings" % group)
		_check("dialogue.json, beggar", dialogue["beggar"], {"to_superior": "string", "to_others": "string"})
		_check("dialogue.json, protest", dialogue["protest"], {"start_following": "string", "gave_up": "string", "complaint": "string", "shouts": "array"})
		_check("dialogue.json, rumors", dialogue["rumors"], {"quiet": "string", "unrest": "string", "expensive_bread": "string", "unpopular": "string"})
		var line_lines := {}
		for k: String in ["wait_your_turn", "join", "joined", "join_prompt", "in_line", "waiting_prompt", "your_turn_prompt", "left", "empty_more_coming", "empty_line", "sold_out_today"]:
			line_lines[k] = "string"
		_check("dialogue.json, bread_line", dialogue["bread_line"], line_lines)
		var patron_lines := {}
		for k: String in ["offer", "accept", "refuse_thief", "greet", "greet_gift", "greet_no_gift", "already_greeted", "reminder", "broken", "known", "noticed", "client"]:
			patron_lines[k] = "string"
		_check("dialogue.json, patronage", dialogue["patronage"], patron_lines)
		_check("dialogue.json, asks", dialogue["asks"], {"calls": "string", "loaf": "dict", "coins": "dict", "hand": "dict", "promised": "dict", "repaid": "string", "repaid_walkup": "string", "favour": "dict", "broken": "dict", "no_loaf": "string", "carry": "dict", "promise_status": "dict", "call_in": "dict"})
		for kind: String in ["loaf", "coins", "hand"]:
			_check("dialogue.json, asks, %s" % kind, dialogue["asks"][kind], {"ask": "string", "give": "string", "done": "string", "promise?": "string", "promise_done?": "string"})
		_check("dialogue.json, asks, promised", dialogue["asks"]["promised"], {"reminder": "string", "deliver": "string", "delivered": "string"})
		_check("dialogue.json, asks, favour", dialogue["asks"]["favour"], {"to_me": "string", "told": "string", "told_unknown": "string"})
		_check("dialogue.json, asks, broken", dialogue["asks"]["broken"], {"to_me": "string", "told": "string", "told_unknown": "string"})
		_check("dialogue.json, asks, call_in", dialogue["asks"]["call_in"], {"silence": "string", "silence_done": "string", "silence_refuse": "string", "speak": "string", "speak_done": "string", "speak_refuse": "string", "word_good": "string", "word_bad": "string"})
		var patron_ask_lines := {"offer": "string", "accept": "string", "accepted": "string", "reminder": "string", "done": "string", "failed": "string"}
		for kind: String in ["escort", "summon"]:
			_check("dialogue.json, patron_asks, %s" % kind, dialogue["patron_asks"][kind], patron_ask_lines)
		_check("dialogue.json, asks, carry", dialogue["asks"]["carry"], {"full": "string", "eat": "string", "none": "string"})
		var theft_lines := {}
		for k: String in ["confront", "confront_pay", "confront_refuse", "paid", "refused", "refuse_trade", "refuse_trade_master", "victim", "saw", "heard", "told", "told_unknown"]:
			theft_lines[k] = "string"
		_check("dialogue.json, theft", dialogue["theft"], theft_lines)


## work_events.json: every event has its choices, effects the game knows and a
## default that exists.


func _validate_work_events() -> void:
	var file := "work_events.json"
	if not _check(file, work_events, {"chance_per_crate": "number", "max_per_shift": "int", "event_position": "pair", "staged": "dict", "message": "dict", "rumour_lines": "dict", "events": "dict"}):
		return
	_check(file + ", staged", work_events["staged"], {"trust_loss": "number", "repeat_extra": "number", "found_out_loss": "number"})
	_check(file + ", message", work_events["message"], {"minutes": "number", "acquaintance_gain": "number"})
	_check(file + ", rumour_lines", work_events["rumour_lines"], {"client": "string", "quiet": "string"})
	var effects := ["money", "trust", "lose_crate", "staged", "popularity", "loaf", "message", "rumour"]
	for id: String in work_events["events"]:
		var where := file + ", event \"%s\"" % id
		var ev: Dictionary = work_events["events"][id]
		if not _check(where, ev, {"when": "string", "needs?": "string", "weight": "number", "title": "string", "text": "string", "leave": "string", "default": "int", "choices": "array", "max_watchers?": "int"}):
			continue
		if not ["carrying", "delivery"].has(ev["when"]):
			_fail(where, "when must be \"carrying\" or \"delivery\"")
		if int(ev["default"]) < 0 or int(ev["default"]) >= ev["choices"].size():
			_fail(where, "default must be the number of one of the choices")
		for choice: Variant in ev["choices"]:
			if not _check(where + ", a choice", choice, {"label": "string", "outcomes": "array", "wait_unseen?": "string"}):
				continue
			for outcome: Variant in choice["outcomes"]:
				if not _check(where + ", an outcome", outcome, {"chance?": "number", "do": "array", "result": "string"}):
					continue
				for effect: Variant in outcome["do"]:
					if typeof(effect) != TYPE_DICTIONARY or effect.size() != 1 or not effects.has(effect.keys()[0]):
						_fail(where, "each effect must be one of: " + ", ".join(effects))
					elif effect.has("money"):
						_check(where + ", money effect", effect, {"money": "money"})


func _validate_dinners() -> void:
	if not _check("dinners.json", dinners, {"chance_per_day": "number", "guests": "pair", "per_head": "dict", "shop_from_hour": "int", "shop_until_hour": "int", "arrive_hour": "int", "leave_hour": "int", "load": "int", "units_per_porter": "int", "max_porters": "int", "porter_pay": "money", "hunger_relief": "number"}):
		return
	for good: String in dinners["per_head"]:
		if good != "bread" and not goods.get(good, {}).has("market"):
			_fail("dinners.json, per_head", "\"%s\" is not bread or a good sold at a stall" % good)


## Checks every entry of a list. Returns the ids found, and reports duplicates.
func _check_list(file: String, list_name: String, list: Array, schema: Dictionary) -> Array:
	var ids: Array = []
	for i in list.size():
		var entry: Variant = list[i]
		var label: String = str(entry.get("id", "?")) if typeof(entry) == TYPE_DICTIONARY else "?"
		var where := "%s, %s entry %d (%s)" % [file, list_name, i + 1, label]
		if not _check(where, entry, schema):
			continue
		if entry.has("id"):
			if ids.has(entry["id"]):
				_fail(where, "id \"%s\" is used more than once" % entry["id"])
			ids.append(entry["id"])
	return ids


func _validate_fishing() -> void:
	var file := "fishing.json"
	if not _check(file, fishing, {"line_sold_with": "string", "line_price": "money", "bait_sold_with": "string", "bait_price": "money", "bank_distance": "number", "edge_distance": "number",
			"minutes_per_cast": "number", "wait_seconds": "pair", "strike_seconds": "number", "bite_chance": "number", "good_bite_chance": "number",
			"good_hours": "array", "reel": "dict", "catches": "array"}):
		return
	for key: String in ["line_sold_with", "bait_sold_with"]:
		if not goods.has(fishing[key]):
			_fail(file, "%s is \"%s\", which is not in goods.json" % [key, fishing[key]])
	_check(file + ", reel", fishing["reel"], {"start": "number", "pull": "number", "slip": "number", "strain": "number", "ease": "number", "surge_every": "pair", "surge_seconds": "number", "surge_strain": "number"})
	_check_list(file, "catches", fishing["catches"], {"name": "string", "fish": "int", "fight": "number", "weight": "number"})


func _validate_items() -> void:
	var file := "items.json"
	if not _check(file, items, {"loaf": "dict", "items": "dict", "goods": "dict"}):
		return
	_check(file + ", loaf", items["loaf"], {"name": "string", "description": "string", "icon": "string"})
	for id: String in items["items"]:
		_check("%s, item \"%s\"" % [file, id], items["items"][id], {"name": "string", "description": "string", "icon": "string", "limit": "int", "keep?": "bool"})
	for id: String in items["goods"]:
		if not goods.has(id):
			_fail(file, "\"%s\" is not in goods.json" % id)
		_check("%s, good \"%s\"" % [file, id], items["goods"][id], {"description": "string", "icon": "string", "limit": "int"})


func _validate_gambling() -> void:
	var file := "gambling.json"
	if not _check(file, gambling, {"bones": "int", "faces": "array", "face_names": "array", "pay_faces": "array", "stakes": "money_list", "max_standing": "int", "max_players": "int", "corner": "dict", "reveal": "dict", "pocket": "money", "min_stakes": "int", "player_min_stakes": "int", "minutes_per_round": "number"}):
		return
	if gambling["faces"].size() != gambling["face_names"].size():
		_fail(file, "faces and face_names must be the same length")
	if gambling["bones"] > gambling["faces"].size():
		_fail(file, "more bones than faces: a Venus (all different) could never be thrown")
	if gambling["stakes"].is_empty():
		_fail(file, "there must be at least one stake")
	_check(file + ", reveal", gambling["reveal"], {"tumble": "number", "bone_gap": "number", "pause": "number", "venus_pause": "number"})
	_check(file + ", corner", gambling["corner"], {"come_chance": "number", "arrive_hours": "pair", "leave_hours": "pair", "minutes_between_games": "number"})


func _check(where: String, value: Variant, schema: Dictionary) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		_fail(where, "should be an object written in { }")
		return false
	var d: Dictionary = value
	var ok := true
	for key: String in schema:
		var optional := key.ends_with("?")
		var field := key.trim_suffix("?")
		if not d.has(field):
			if not optional:
				_fail(where, "missing field \"%s\"" % field)
				ok = false
			continue
		var problem := _type_problem(d[field], schema[key])
		if problem != "":
			_fail(where, "field \"%s\" %s" % [field, problem])
			ok = false
		elif String(schema[key]).begins_with("money"):
			d[field] = _in_quarters(d[field])
	for field: Variant in d:
		if typeof(field) == TYPE_STRING and field.begins_with("_"):
			continue
		if not (schema.has(field) or schema.has(str(field) + "?")):
			_fail(where, "unknown field \"%s\" (a typo?)" % field)
			ok = false
	return ok


func _in_quarters(v: Variant) -> Variant:
	if typeof(v) == TYPE_ARRAY:
		return v.map(func(x: Variant) -> int: return Money.of(float(x)))
	return Money.of(float(v))


func _is_money(v: Variant) -> bool:
	return _is_num(v) and float(v) * Money.PER_AS == floorf(float(v) * Money.PER_AS)


func _type_problem(v: Variant, kind: String) -> String:
	match kind:
		"money":
			if not _is_money(v):
				return "should be money in asses, in steps of 0.25"
		"money_pair":
			if not (_is_num_list(v, 2) and v.all(_is_money)):
				return "should be two sums in asses like [5, 7]"
		"money_list":
			if not (typeof(v) == TYPE_ARRAY and v.all(_is_money)):
				return "should be a list of sums in asses like [20, 50]"
		"string":
			if typeof(v) != TYPE_STRING:
				return "should be text in quotes"
		"number":
			if not _is_num(v):
				return "should be a number"
		"int":
			if not _is_num(v) or float(v) != floorf(float(v)):
				return "should be a whole number"
		"bool":
			if typeof(v) != TYPE_BOOL:
				return "should be true or false"
		"array":
			if typeof(v) != TYPE_ARRAY:
				return "should be a list written in [ ]"
		"dict":
			if typeof(v) != TYPE_DICTIONARY:
				return "should be an object written in { }"
		"color":
			if typeof(v) != TYPE_STRING or not Color.html_is_valid(v):
				return "should be a colour like \"#a0522d\""
		"color_or_empty":
			if typeof(v) != TYPE_STRING or (v != "" and not Color.html_is_valid(v)):
				return "should be a colour like \"#a0522d\", or \"\" for none"
		"pair":
			if not _is_num_list(v, 2):
				return "should be two numbers like [10, 20]"
		"rect":
			if not _is_num_list(v, 4):
				return "should be four numbers like [x, y, width, height]"
	return ""


func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


func _is_num_list(v: Variant, count: int) -> bool:
	if typeof(v) != TYPE_ARRAY or v.size() != count:
		return false
	for x: Variant in v:
		if not _is_num(x):
			return false
	return true


func _fail(where: String, problem: String) -> void:
	errors.append("%s: %s" % [where, problem])
