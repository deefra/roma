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
		"price": Money.text(main.state.bread().price), "bakery": _bakery_text(), "unrest": main.state.unrest})
	if not c.carried.is_empty():
		var items: Array[String] = []
		for good: String in c.carried:
			var n := int(c.carried[good])
			items.append("%d %s of %s" % [n, Content.goods[good]["unit"] if n == 1 else Content.goods[good]["unit_plural"], Content.goods[good]["name"]])
		text += "\n" + Content.say("status.carried", {"items": ", ".join(items)})
	if not c.owned_stalls.is_empty():
		var mine: Array[String] = []
		for good: String in c.owned_stalls:
			mine.append(Content.say("status.stall_item", {"good": Content.goods[good]["name"], "till": Money.text(int(c.owned_stalls[good]))}))
		text += "\n" + Content.say("status.stalls", {"items": ", ".join(mine)})
	if not c.debts.is_empty():
		var owing: Array[String] = []
		for dbt: Dictionary in c.debts:
			owing.append(Content.say("status.debt_item", {"owed": Money.text(int(dbt["owed"])), "who": main.state.npcs[dbt["lender"]].name if main.state.npcs.has(dbt["lender"]) else "?", "day": int(dbt["due_day"]) + 1}))
		text += "\n" + Content.say("status.debts", {"items": "; ".join(owing)})
	var landlord := Incomes.landlord_of(main.state, c)
	if c.rent_owed > 0 and landlord != null:
		text += "\n" + Content.say("rent.status", {"who": landlord.name, "owed": Money.text(c.rent_owed)})
	if not c.ledger.is_empty():
		var debts: Array[String] = []
		for e: Dictionary in c.ledger:
			debts.append(Content.say("status.owed_item", {"owed": Money.text(int(e["owed"])), "who": main.state.npcs[e["debtor"]].name if main.state.npcs.has(e["debtor"]) else "?",
				"day": int(e["due_day"]) + 1, "overdue": Content.say("status.overdue") if e["overdue"] else ""}))
		text += "\n" + Content.say("status.owed", {"items": "; ".join(debts)})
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
	if main.state.bread().stock <= 0:
		return Content.say("status.bakery_sold_out") if next_hour < 0 else Content.say("status.bakery_empty") + more
	return Content.say("status.bakery_on_counter", {"count": main.state.bread().stock}) + more
