class_name GameClock
extends RefCounted
## The game's clock and calendar.
##
## Time is stored as game minutes since midnight of the first day of play.
## Everything in the game that depends on time (hunger, work, prices, laws)
## is measured in game minutes, hours or days, never in real seconds. The only
## place real time becomes game time is in main.gd, using day_length_seconds
## from data/settings.json.
##
## Month names and lengths come from data/calendar.json.

const MINUTES_PER_DAY := 1440.0

## Game minutes since midnight of day 1.
var minutes := 0.0
## Which day of the Roman year day 1 was (0 = the first day of the first month).
var start_day_of_year := 0


static func create(month_id: String, day: int, hour: float) -> GameClock:
	var c := GameClock.new()
	c.start_day_of_year = _day_of_year(month_id, day)
	c.minutes = hour * 60.0
	return c


## Moves time forward. Returns how many new days began (usually 0 or 1).
func advance(game_minutes: float) -> int:
	var before := day_index()
	minutes += game_minutes
	return day_index() - before


## 0 on the first day of play, 1 on the second, and so on.
func day_index() -> int:
	return int(minutes / MINUTES_PER_DAY)


func hour() -> int:
	return int(minute_of_day() / 60.0)


## The minute of the current day, 0 (midnight) up to 1440.
func minute_of_day() -> float:
	return fmod(minutes, MINUTES_PER_DAY)


## The id (calendar.json) of the month it is now.
func month_id() -> String:
	var day_in_year := (start_day_of_year + day_index()) % _year_length()
	for m: Dictionary in Content.calendar["months"]:
		day_in_year -= int(m["days"])
		if day_in_year < 0:
			return m["id"]
	return ""


## The day of the month, 1 being the first.
func day_of_month() -> int:
	var day_in_year := (start_day_of_year + day_index()) % _year_length()
	for m: Dictionary in Content.calendar["months"]:
		if day_in_year < int(m["days"]):
			break
		day_in_year -= int(m["days"])
	return day_in_year + 1


## Today's date, e.g. "12 Martius". (SIMPLIFIED, see calendar.json.)
func date_text() -> String:
	var day_in_year := (start_day_of_year + day_index()) % _year_length()
	for m: Dictionary in Content.calendar["months"]:
		var days := int(m["days"])
		if day_in_year < days:
			return "%d %s" % [day_in_year + 1, m["name"]]
		day_in_year -= days
	return "?"


## "morning", "evening" and so on, from calendar.json.
func part_of_day() -> String:
	var result := ""
	var h := hour()
	for p: Dictionary in Content.calendar["parts_of_day"]:
		if h >= float(p["from_hour"]):
			result = p["name"]
	return result


func to_dict() -> Dictionary:
	return {"minutes": minutes, "start_day_of_year": start_day_of_year}


static func from_dict(d: Dictionary) -> GameClock:
	var c := GameClock.new()
	c.minutes = float(d.get("minutes", 0.0))
	c.start_day_of_year = int(d.get("start_day_of_year", 0))
	return c


static func _year_length() -> int:
	var total := 0
	for m: Dictionary in Content.calendar["months"]:
		total += int(m["days"])
	return maxi(total, 1)


static func _day_of_year(month_id: String, day: int) -> int:
	var total := 0
	for m: Dictionary in Content.calendar["months"]:
		if m["id"] == month_id:
			return total + day - 1
		total += int(m["days"])
	return 0
