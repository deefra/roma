class_name StatusText
extends RefCounted
## What the screen overlay says: who the player is, money, standing, hunger, the
## bread price, the shift in progress, open promises (ui/hud.gd draws it).
## Part of main.gd.

var main: Main


func _init(game: Main) -> void:
	main = game


## Everything in words, one fact to a line.
func text() -> String:
	var d := data()
	var c := main.state.player
	var text := Content.say("status.main", {
		"name": c.name, "station": d["station_name"], "rank": d["rank"],
		"order": d["order"], "census": d["census"],
		"day": main.state.clock.day_index() + 1, "date": d["date"], "part": main.state.clock.part_of_day(),
		"money": d["money"], "standing": c.standing, "client": _client_text(), "popularity": c.popularity,
		"hunger": int(c.hunger), "loaves": "" if c.loaves == 0 else Content.say("status.loaves", {"count": c.loaves}),
		"price": Money.text(main.state.bread().price), "bakery": _bakery_text(), "unrest": main.state.unrest})
	for note: Dictionary in notes():
		if note["kind"] != "extra" and note["kind"] != "loaves":
			text += "\n" + note["text"]
	return text


## What the overlay shows (ui/hud.gd).
func data() -> Dictionary:
	var c := main.state.player
	var clock := main.state.clock
	var station_name: String = Content.find_station(c.station).get("name", "?")
	var order := Content.social_name("orders", c.order)
	var census := Content.social_name("census_classes", c.census_class)
	var rank := StandingRules.rank_title(c.standing)
	return {
		"name": c.name, "station_name": station_name, "rank": rank, "order": order, "census": census,
		"station_line": Content.say("hud.station", {"station": station_name, "rank": rank}),
		"order_line": Content.say("hud.order", {"order": order, "census": census}),
		"money": Money.text(c.money),
		"hunger": c.hunger, "hunger_line": Content.say("hud.hunger", {"hunger": int(c.hunger)}),
		"standing_line": Content.say("hud.standing", {"standing": c.standing}),
		"favour_line": Content.say("hud.favour", {"popularity": c.popularity}),
		"date": clock.date_text(), "minute": clock.minute_of_day(),
		"day_line": Content.say("hud.day", {"day": clock.day_index() + 1, "part": clock.part_of_day()}),
		"price_line": Content.say("hud.bread", {"price": Money.text(main.state.bread().price)}),
		"bakery_line": Content.say("hud.bakery", {"bakery": _bakery_text()}),
		"unrest": float(main.state.unrest), "unrest_line": Content.say("hud.unrest", {"unrest": main.state.unrest}),
		# What is in the bag is shown there, not on screen.
		"notes": notes().filter(func(n: Dictionary) -> bool: return not ["loaves", "carried"].has(n["kind"])),
	}


## The work in hand, promises, business and debts: [{"kind", "icon", "text"}].
## Kind "extra" is already said elsewhere in text().
func notes() -> Array:
	var c := main.state.player
	var out: Array = []
	var add := func(kind: String, icon: String, line: String) -> void:
		out.append({"kind": kind, "icon": icon, "text": line})
	if main.town != null and main.town.player_work.by_hand:
		add.call("work", "crate", main.town.player_work.objective_text())
	for promise in Favours.open_promises(main.state):
		var lines: Dictionary = Content.dialogue["asks"]["promise_status"]
		add.call("promise", "scroll", String(lines.get(promise["kind"], lines["other"])).replace("{who}", promise["who"]).replace("{target}", main.city_map.label_of(promise["target"])))
	if c.patron != "" and main.state.npcs.has(c.patron):
		add.call("extra", "laurel", Content.say("hud.client", {"patron": main.state.npcs[c.patron].name}))
	if c.loaves > 0:
		add.call("loaves", "loaf", Content.say("hud.loaves", {"count": c.loaves}))
	if not c.carried.is_empty():
		var items: Array[String] = []
		for good: String in c.carried:
			var n := int(c.carried[good])
			items.append("%d %s of %s" % [n, Content.goods[good]["unit"] if n == 1 else Content.goods[good]["unit_plural"], Content.goods[good]["name"]])
		add.call("carried", "crate", Content.say("status.carried", {"items": ", ".join(items)}))
	if not c.owned_stalls.is_empty():
		var mine: Array[String] = []
		for good: String in c.owned_stalls:
			mine.append(Content.say("status.stall_item", {"good": Content.goods[good]["name"], "till": Money.text(int(c.owned_stalls[good]))}))
		add.call("stalls", "coin", Content.say("status.stalls", {"items": ", ".join(mine)}))
	if not c.debts.is_empty():
		var owing: Array[String] = []
		for dbt: Dictionary in c.debts:
			owing.append(Content.say("status.debt_item", {"owed": Money.text(int(dbt["owed"])), "who": main.state.npcs[dbt["lender"]].name if main.state.npcs.has(dbt["lender"]) else "?", "day": int(dbt["due_day"]) + 1}))
		add.call("debts", "scroll", Content.say("status.debts", {"items": "; ".join(owing)}))
	var landlord := Incomes.landlord_of(main.state, c)
	if c.rent_owed > 0 and landlord != null:
		add.call("rent", "scroll", Content.say("rent.status", {"who": landlord.name, "owed": Money.text(c.rent_owed)}))
	if not c.ledger.is_empty():
		var debts: Array[String] = []
		for e: Dictionary in c.ledger:
			debts.append(Content.say("status.owed_item", {"owed": Money.text(int(e["owed"])), "who": main.state.npcs[e["debtor"]].name if main.state.npcs.has(e["debtor"]) else "?",
				"day": int(e["due_day"]) + 1, "overdue": Content.say("status.overdue") if e["overdue"] else ""}))
		add.call("owed", "coin", Content.say("status.owed", {"items": "; ".join(debts)}))
	return out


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
