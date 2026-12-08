class_name FishingTalk
extends TalkProvider
## Buying tackle for fishing: a line and hook from one stall keeper, bait from
## another (data/fishing.json says which).


func contribute(npc: Person, options: Array) -> String:
	var state := main.state
	for what: String in ["line", "bait"]:
		var good: String = Content.fishing[what + "_sold_with"]
		if Market.keeper_record(state, good) != npc.record or not main.town.stalls.is_open(good):
			continue
		var price := int(Content.fishing[what + "_price"])
		if what == "line":
			if Inventory.count(state.player, Fishing.LINE) < 1:
				options.append({"label": Content.say("fishing.buy_line", {"price": Money.text(price)}), "call": _buy.bind(npc, what, 1)})
			continue
		var room := Inventory.room(state.player, Fishing.BAIT)
		if room > 0:
			options.append({"label": Content.say("fishing.buy_bait", {"price": Money.text(price)}), "call": _buy.bind(npc, what, 1)})
		if room > 1:
			var many := mini(room, 5)
			options.append({"label": Content.say("fishing.buy_more_bait", {"count": many, "price": Money.text(price * many)}), "call": _buy.bind(npc, what, many)})
	return ""


func _buy(npc: Person, what: String, count: int) -> void:
	if not Fishing.buy(main.state, what, count):
		main.conversations.talk(npc, Content.say("stall.no_coin"))
		return
	main.conversations.talk(npc, Content.say("fishing.bought_" + what, {"count": Inventory.count(main.state.player, Fishing.BAIT)}))
