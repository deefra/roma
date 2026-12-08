class_name Character
extends RefCounted
## One person's facts: who they are, their station, money and condition.
##
## Used for the player and for NPCs. It is a self-contained record
## (GAME_DESIGN.md section 7), so families, heirs or a new character in the
## same world can be added later without a rewrite.
##
## A Character is only data. The figure walking around on the map is a
## Person node (scripts/world/person.gd) that points to one of these.

var id := ""
var name := ""
## How others deal with them in conversation: "player", "noble", "baker",
## "merchant", "townsperson", "attendant", "beggar".
var role := ""
## The preset chosen in the character creator (player only), e.g. "patrician".
var station := ""
## Legal order: "patrician", "plebeian", or "" if not decided yet. Fixed at birth.
var order := ""
## Census class: "senatorial", "equestrian", "ordinary", "proletarian", or "".
var census_class := ""
## "male" or "female".
var sex := "male"
## "free" or "enslaved".
var status := "free"
## Who owns this person, if enslaved.
var owner := ""
var standing := 0
## In asses.
var money := 0
## Favour of the people.
var popularity := 50
## 0 = full, 100 = starving.
var hunger := 0.0
## Loaves of bread carried, eaten when hungry.
var loaves := 0
## Other food at home (good id -> units), eaten when hungry (systems/household.gd).
var larder: Dictionary = {}
## How much of each stall good this household is missing (good id -> units), and
## what it may still spend on them today.
var wants: Dictionary = {}
var budget := 0
## SIMPLIFIED (GAME_DESIGN.md 8.5): unseen family at home who eat from this
## person's bread, until real families exist. How many (people.json), and how
## hungry they are on average (0 to 100, like hunger).
var mouths := 0
var family_hunger := 0.0

## Daily life (NPCs): the building they live in, their job, where they work,
## which routine they follow (schedules.json) and how they get bread
## ("self", "household" or "none").
var home := ""
var job := ""
var workplace := ""
var schedule := ""
var shops := "self"
## A personal habit that shifts their routine (society.json, routine, habits).
var habit := "steady"

## What this person remembers, e.g. seeing a theft. See systems/memory.gd.
var memories: Array[Dictionary] = []

## The great man this person is a client of (an NPC id), or "" for none.
## For NPCs it is drawn at the start of a new game (systems/patronage.gd).
var patron := ""
## The day the player last greeted their patron (salutatio). -1 = never.
var last_salutatio_day := -1
## The day the player last started a shift of work. -1 = never.
var last_shift_day := -1
## How well each great man knows this person (the player's, in practice), by his id:
## {"know": number, "last_day": last day it rose, "attended_day": last day the person attended his reception}.
## See systems/patronage.gd and society.json, acquaintance.
var acquaintance: Dictionary = {}
## How much each employer trusts the player (id -> 0 to 100). See systems/employment.gd.
var trust: Dictionary = {}
## Goods the player carries to sell (good id -> units), bought by the lot from
## the wholesaler (systems/market.gd). Only the player's is used.
var carried: Dictionary = {}
## Other things in the bag: item id (items.json) -> how many.
var items: Dictionary = {}
## Of what is carried, how much has already been kept over one night, for goods
## that spoil: good id -> units (systems/inventory.gd).
var stale: Dictionary = {}
## What people owe the player (systems/credit.gd): [{"debtor", "good", "units",
## "owed" (quarter-asses still owed), "due_day", "overdue"}]. Only the player's is used.
var ledger: Array[Dictionary] = []
## The stalls the player owns (systems/ownership.gd): good id -> quarter-asses in the till.
var owned_stalls: Dictionary = {}
## What the player owes (systems/lending.gd): [{"lender", "owed", "due_day", "defaulted", "incident"}].
var debts: Array[Dictionary] = []
## Rent not yet paid, in quarter-asses (systems/incomes.gd).
var rent_owed := 0
## What the player has done at work, by employer: id -> {"staged": times he staged a robbery}.
var work_record: Dictionary = {}

## Placeholder appearance: tunic colour and an optional stripe colour ("" for none).
var tunic := "#8b6b4a"
var stripe := ""


## The player's character, built from a station preset in stations.json.
static func from_station(player_name: String, station_data: Dictionary) -> Character:
	var c := Character.new()
	c.id = "player"
	c.name = player_name
	c.role = "player"
	c.station = station_data["id"]
	c.order = station_data["order"]
	c.census_class = station_data["census_class"]
	c.standing = int(station_data["standing"])
	c.money = int(station_data["money"])
	c.tunic = station_data["tunic"]
	c.stripe = station_data["stripe"]
	c.home = station_data.get("home", "")
	return c


## A named NPC, built from an entry in people.json.
static func from_content(entry: Dictionary) -> Character:
	var c := Character.new()
	c.id = entry["id"]
	c.name = entry["name"]
	c.role = entry["role"]
	c.order = entry.get("order", "")
	c.census_class = entry.get("census_class", "")
	c.sex = entry.get("sex", "male")
	c.status = entry.get("status", "free")
	c.owner = entry.get("owner", "")
	c.patron = entry.get("patron", "")
	c.standing = int(entry["standing"])
	c.money = int(entry.get("money", 0))
	c.tunic = entry["tunic"]
	c.stripe = entry.get("stripe", "")
	c.home = entry["home"]
	c.job = entry.get("job", "")
	c.workplace = entry.get("workplace", "")
	c.schedule = entry["schedule"]
	c.shops = entry.get("shops", "self")
	c.habit = entry.get("habit", "steady")
	c.mouths = int(entry.get("mouths", 0))
	c.loaves = 1 + c.mouths
	c.hunger = randf_range(5.0, 35.0)
	c.family_hunger = c.hunger
	return c


## An unnamed extra (attendant, beggar). These are not saved; the game
## recreates them from the state of the city.
static func extra(extra_name: String, extra_role: String, extra_standing: int, extra_tunic: String) -> Character:
	var c := Character.new()
	c.name = extra_name
	c.role = extra_role
	c.standing = extra_standing
	c.tunic = extra_tunic
	return c


## The plain fields that are saved, by name. Saving and loading go by this list,
## so a new plain field only has to be added here (and as a `var` above). A
## missing field in an older save keeps the default given by its `var`. The
## fields that hold lists or records (memories, acquaintance, trust, work_record)
## are written out by hand below.
const SAVED_FIELDS: Array[String] = [
	"id", "name", "role", "station", "order", "census_class", "sex", "status", "owner",
	"standing", "money", "popularity", "hunger", "loaves", "family_hunger", "budget",
	"home", "job", "workplace", "schedule", "shops", "habit",
	"patron", "last_salutatio_day", "last_shift_day", "tunic", "stripe",
]


## Takes units of a carried good out of the bag, the oldest first.
func take_carried(good: String, units: int) -> void:
	var left := int(carried.get(good, 0)) - units
	if left > 0:
		carried[good] = left
	else:
		carried.erase(good)
	if stale.has(good):
		stale[good] = maxi(0, int(stale[good]) - units)


func to_dict() -> Dictionary:
	var d := {}
	for field in SAVED_FIELDS:
		d[field] = get(field)
	d["memories"] = memories.duplicate(true)
	d["acquaintance"] = acquaintance.duplicate(true)
	d["trust"] = trust.duplicate(true)
	d["carried"] = carried.duplicate()
	d["items"] = items.duplicate()
	d["stale"] = stale.duplicate()
	d["ledger"] = ledger.duplicate(true)
	d["owned_stalls"] = owned_stalls.duplicate()
	d["debts"] = debts.duplicate(true)
	d["rent_owed"] = rent_owed
	d["work_record"] = work_record.duplicate(true)
	d["larder"] = larder.duplicate()
	d["wants"] = wants.duplicate()
	return d


static func from_dict(d: Dictionary) -> Character:
	var c := Character.new()
	for field in SAVED_FIELDS:
		if d.has(field):
			c.set(field, _as_same_kind(d[field], c.get(field)))
	if not d.has("sex"):
		# Saves from before this field existed: take it from people.json.
		c.sex = str(Content.find_person(c.id).get("sex", "male"))
	for m: Variant in d.get("memories", []):
		if typeof(m) == TYPE_DICTIONARY:
			c.memories.append(Memory.from_save(m))
	var known: Variant = d.get("acquaintance", {})
	if typeof(known) == TYPE_DICTIONARY:
		for host: String in known:
			var e: Variant = known[host]
			if typeof(e) == TYPE_DICTIONARY:
				c.acquaintance[host] = {"know": float(e.get("know", 0.0)), "last_day": int(e.get("last_day", -1)), "attended_day": int(e.get("attended_day", -1))}
	var trusted: Variant = d.get("trust", {})
	if typeof(trusted) == TYPE_DICTIONARY:
		for employer: String in trusted:
			c.trust[employer] = float(trusted[employer])
	var loads: Variant = d.get("carried", {})
	if typeof(loads) == TYPE_DICTIONARY:
		for good: String in loads:
			if int(loads[good]) > 0:
				c.carried[good] = int(loads[good])
	var old_food: Variant = d.get("stale", {})
	if typeof(old_food) == TYPE_DICTIONARY:
		for good: String in old_food:
			c.stale[good] = int(old_food[good])
	var things: Variant = d.get("items", {})
	if typeof(things) == TYPE_DICTIONARY:
		for item: String in things:
			if int(things[item]) > 0 and Content.items["items"].has(item):
				c.items[item] = int(things[item])
	for e: Variant in d.get("debts", []):
		if typeof(e) == TYPE_DICTIONARY and int(e.get("owed", 0)) > 0:
			c.debts.append({"lender": str(e.get("lender", "")), "owed": int(e["owed"]), "due_day": int(e.get("due_day", 0)),
				"defaulted": bool(e.get("defaulted", false)), "incident": str(e.get("incident", ""))})
	var stalls: Variant = d.get("owned_stalls", {})
	if typeof(stalls) == TYPE_DICTIONARY:
		for good: String in stalls:
			c.owned_stalls[good] = int(stalls[good])
	for e: Variant in d.get("ledger", []):
		if typeof(e) == TYPE_DICTIONARY and int(e.get("owed", 0)) > 0:
			c.ledger.append({"debtor": str(e.get("debtor", "")), "good": str(e.get("good", "")), "units": int(e.get("units", 0)),
				"owed": int(e["owed"]), "due_day": int(e.get("due_day", 0)), "overdue": bool(e.get("overdue", false)), "kind": str(e.get("kind", "goods"))})
	var record: Variant = d.get("work_record", {})
	if typeof(record) == TYPE_DICTIONARY:
		for employer: String in record:
			if typeof(record[employer]) == TYPE_DICTIONARY:
				c.work_record[employer] = {"staged": int(record[employer].get("staged", 0))}
	var food: Variant = d.get("larder", {})
	if typeof(food) == TYPE_DICTIONARY:
		for good: String in food:
			if int(food[good]) > 0 and Content.goods.get(good, {}).get("market", {}).has("hunger_relief"):
				c.larder[good] = int(food[good])
	var wanted: Variant = d.get("wants", {})
	if typeof(wanted) == TYPE_DICTIONARY:
		for good: String in wanted:
			c.wants[good] = float(wanted[good])
	c.rent_owed = int(d.get("rent_owed", 0))
	c.mouths = int(Content.find_person(c.id).get("mouths", 0))
	return c


## A saved value turned into the same kind as `like` (JSON stores every number
## as a decimal, and anything could have been written by hand).
static func _as_same_kind(value: Variant, like: Variant) -> Variant:
	match typeof(like):
		TYPE_STRING:
			return str(value)
		TYPE_INT:
			return int(value)
		TYPE_FLOAT:
			return float(value)
	return value
