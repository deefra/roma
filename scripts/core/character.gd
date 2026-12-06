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
## How well each great man knows this person (the player's, in practice), by his id:
## {"know": number, "last_day": last day it rose, "attended_day": last day the person attended his reception}.
## See systems/patronage.gd and society.json, acquaintance.
var acquaintance: Dictionary = {}
## How much each employer trusts the player (id -> 0 to 100). See systems/employment.gd.
var trust: Dictionary = {}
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
	c.loaves = 1
	c.hunger = randf_range(5.0, 35.0)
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


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "role": role, "station": station,
		"order": order, "census_class": census_class, "sex": sex, "status": status, "owner": owner,
		"standing": standing, "money": money, "popularity": popularity,
		"hunger": hunger, "loaves": loaves,
		"home": home, "job": job, "workplace": workplace, "schedule": schedule, "shops": shops, "habit": habit,
		"memories": memories.duplicate(true),
		"patron": patron, "last_salutatio_day": last_salutatio_day, "acquaintance": acquaintance.duplicate(true),
		"trust": trust.duplicate(true), "work_record": work_record.duplicate(true), "tunic": tunic, "stripe": stripe,
	}


static func from_dict(d: Dictionary) -> Character:
	var c := Character.new()
	c.id = str(d.get("id", ""))
	c.name = str(d.get("name", ""))
	c.role = str(d.get("role", ""))
	c.station = str(d.get("station", ""))
	c.order = str(d.get("order", ""))
	c.census_class = str(d.get("census_class", ""))
	# Saves from before this field existed: take it from people.json.
	c.sex = str(d.get("sex", Content.find_person(c.id).get("sex", "male")))
	c.status = str(d.get("status", "free"))
	c.owner = str(d.get("owner", ""))
	c.standing = int(d.get("standing", 0))
	c.money = int(d.get("money", 0))
	c.popularity = int(d.get("popularity", 50))
	c.hunger = float(d.get("hunger", 0.0))
	c.loaves = int(d.get("loaves", 0))
	c.home = str(d.get("home", ""))
	c.job = str(d.get("job", ""))
	c.workplace = str(d.get("workplace", ""))
	c.schedule = str(d.get("schedule", ""))
	c.shops = str(d.get("shops", "self"))
	c.habit = str(d.get("habit", "steady"))
	for m: Variant in d.get("memories", []):
		if typeof(m) == TYPE_DICTIONARY:
			c.memories.append(Memory.from_save(m))
	c.patron = str(d.get("patron", ""))
	c.last_salutatio_day = int(d.get("last_salutatio_day", -1))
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
	var record: Variant = d.get("work_record", {})
	if typeof(record) == TYPE_DICTIONARY:
		for employer: String in record:
			if typeof(record[employer]) == TYPE_DICTIONARY:
				c.work_record[employer] = {"staged": int(record[employer].get("staged", 0))}
	c.tunic = str(d.get("tunic", "#8b6b4a"))
	c.stripe = str(d.get("stripe", ""))
	return c
