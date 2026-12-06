class_name StatusText
extends RefCounted
## The status block at the top left of the screen: who the player is, money,
## standing, hunger, the bread price, the shift in progress, open promises.
## Part of main.gd.

var main: Main


func _init(game: Main) -> void:
	main = game


func text() -> String:
	var c := main.state.player
	var station := Content.find_station(c.station)
	var station_name: String = station.get("name", "?")
	var text := Content.say("status.main", {
		"name": c.name, "station": station_name, "rank": StandingRules.rank_title(c.standing),
		"order": Content.social_name("orders", c.order), "census": Content.social_name("census_classes", c.census_class),
		"day": main.state.clock.day_index() + 1, "date": main.state.clock.date_text(), "part": main.state.clock.part_of_day(),
		"money": Money.text(c.money), "standing": c.standing, "client": _client_text(), "popularity": c.popularity,
		"hunger": int(c.hunger), "loaves": "" if c.loaves == 0 else Content.say("status.loaves", {"count": c.loaves}),
		"price": Money.text(main.state.bread_price), "bakery": _bakery_text(), "unrest": main.state.unrest})
	if main.town != null and main.town.player_work.by_hand:
		text += "\n" + main.town.player_work.objective_text()
	for promise in Favours.open_promises(main.state):
		var lines: Dictionary = Content.dialogue["asks"]["promise_status"]
		text += "\n" + String(lines.get(promise["kind"], lines["other"])).replace("{who}", promise["who"]).replace("{target}", main.city_map.label_of(promise["target"]))
	return text


func _client_text() -> String:
	if main.state.player.patron == "" or not main.state.npcs.has(main.state.player.patron):
		return ""
	return Content.say("status.client", {"patron": main.state.npcs[main.state.player.patron].name})


func _bakery_text() -> String:
	var next_hour := Economy.next_delivery_hour(main.state)
	var more := "" if next_hour < 0 else Content.say("status.bakery_more", {"hour": next_hour})
	if main.town != null and not main.town.bread.is_open():
		return Content.say("status.bakery_closed")
	if main.state.bread_stock <= 0:
		return Content.say("status.bakery_sold_out") if next_hour < 0 else Content.say("status.bakery_empty") + more
	return Content.say("status.bakery_on_counter", {"count": main.state.bread_stock}) + more
