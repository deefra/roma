class_name StallTalk
extends TalkProvider
## Buying at a market stall (GAME_DESIGN.md 8.4): the keeper says what he has
## and at what price, and anything that can be eaten can be bought. Goods that
## cannot be used yet (cloth, wares) can only be looked at, until the player
## can carry and sell goods (8.4 step 3).


func contribute(npc: Person, options: Array) -> String:
	var state := main.state
	var text := ""
	var paid := Credit.collect(state, npc.record)
	if paid > 0:
		text += "\n\n" + Content.say("stall.paid_debt", {"pay": Money.text(paid)})
	var owed := Credit.owed_by(state.player, npc.record.id)
	if owed > 0:
		text += "\n\n" + Content.say("stall.owes", {"owed": Money.text(owed)})
	for good in Market.traded():
		if Market.keeper_record(state, good) != npc.record or not main.town.stalls.is_open(good):
			continue
		var info: Dictionary = Content.goods[good]
		var g := state.goods[good]
		text += _ownership_options(npc, good, options)
		if g.stock < 1:
			text += "\n\n" + Content.say("stall.sold_out", {"good": info["name"]})
			if g.is_short():
				text += " " + Content.say("stall.short", {"good": info["name"]})
			continue
		text += "\n\n" + Content.say("stall.today", {"good": info["name"], "price": Money.text(g.price), "unit": info["unit"], "left": g.stock})
		if g.is_short():
			text += " " + Content.say("stall.short", {"good": info["name"]})
		if info["market"].has("hunger_relief"):
			options.append({"label": Content.say("stall.buy", {"unit": info["unit"], "good": info["name"], "price": Money.text(g.price)}), "call": _buy.bind(npc, good)})
	# A keeper short of cash for his stock can be lent money.
	var short_good := main.town.asks.loan_need_of(npc.record)
	if short_good != "":
		for option: Dictionary in Content.economy["loans"]["lend"]:
			if state.player.money >= int(option["amount"]):
				options.append({"label": Content.say("loan.lend", {"amount": Money.text(int(option["amount"])), "repay": Money.text(int(option["repay"])), "days": int(option["days"])}), "call": _lend.bind(npc, option)})
	# Goods the player carries to sell to the keeper in bulk.
	for good in Market.sellable():
		if Market.keeper_record(state, good) != npc.record or not main.town.stalls.is_open(good) or Ownership.owns(state, good):
			continue
		var held := int(state.player.carried.get(good, 0))
		if held < 1:
			continue
		var info: Dictionary = Content.goods[good]
		var offer := Market.bulk_offer(state, good, held)
		# Only the wholesaler's goods can be left on credit.
		var credit_units := Credit.units_offered(state, good, held) if info.has("lot") else int(offer["units"])
		if credit_units < 1:
			text += "\n\n" + Content.say("stall.no_room", {"good": info["name"]})
			continue
		if int(offer["units"]) < 1:
			text += "\n\n" + Content.say("stall.no_cash", {"good": info["name"]})
		else:
			options.append({"label": Content.say("stall.sell", {"count": offer["units"], "units": _units(info, int(offer["units"])), "good": info["name"], "pay": Money.text(int(offer["pay"]))}), "call": _sell.bind(npc, good)})
		# Goods he cannot pay cash for can be left with him, to be paid for later.
		if int(offer["units"]) < credit_units:
			options.append({"label": Content.say("credit.leave", {"count": credit_units, "units": _units(info, credit_units), "good": info["name"],
				"owed": Money.text(Credit.owed_for(state, good, credit_units)), "days": int(Content.economy["market"]["credit_days"])}), "call": _leave_on_credit.bind(npc, good)})
	return text


## The choices about the stall's business: buy it, or (if it is the player's)
## take the takings, put coins in the till, and stock it from what they carry.
func _ownership_options(npc: Person, good: String, options: Array) -> String:
	var state := main.state
	var info: Dictionary = Content.goods[good]
	if not Ownership.owns(state, good):
		options.append({"label": Content.say("ownership.buy", {"price": Money.text(Ownership.price(good)), "keeper": npc.record.name}), "call": _buy_stall.bind(npc, good)})
		return ""
	var till := Ownership.till(state, good)
	if till > 0:
		options.append({"label": Content.say("ownership.take", {"till": Money.text(till)}), "call": _take_takings.bind(npc, good)})
	var deposit := mini(int(Content.economy["market"]["till_deposit"]), state.player.money)
	if deposit > 0:
		options.append({"label": Content.say("ownership.put", {"amount": Money.text(deposit)}), "call": _deposit.bind(npc, good, deposit)})
	var held := int(state.player.carried.get(good, 0))
	var units := mini(held, Market.shelf_room(state, good))
	if units > 0:
		options.append({"label": Content.say("ownership.stock", {"count": units, "units": _units(info, units), "good": info["name"]}), "call": _stock_own.bind(npc, good)})
	return Content.say("ownership.yours", {"till": Money.text(till)})


func _buy_stall(npc: Person, good: String) -> void:
	if not Ownership.buy(main.state, good):
		main.conversations.talk(npc, Content.say("ownership.no_coin", {"price": Money.text(Ownership.price(good))}))
		return
	main.conversations.talk(npc, Content.say("ownership.bought", {"wage": Money.text(int(Content.economy["market"]["keeper_wage"]))}))


func _take_takings(npc: Person, good: String) -> void:
	var took := Ownership.take_takings(main.state, good)
	main.conversations.talk(npc, Content.say("ownership.took", {"till": Money.text(took)}))


func _deposit(npc: Person, good: String, amount: int) -> void:
	var put := Ownership.deposit(main.state, good, amount)
	main.conversations.talk(npc, Content.say("ownership.put_done", {"amount": Money.text(put), "till": Money.text(Ownership.till(main.state, good))}))


func _stock_own(npc: Person, good: String) -> void:
	var info: Dictionary = Content.goods[good]
	var units := Ownership.stock_from_carried(main.state, good)
	main.conversations.talk(npc, Content.say("ownership.stocked", {"count": units, "units": _units(info, units), "good": info["name"]}))


func _lend(npc: Person, option: Dictionary) -> void:
	if not Lending.lend(main.state, npc.record, option):
		main.conversations.talk(npc, Content.say("talk.too_little"))
		return
	main.town.asks.close(npc.record.id)
	main.conversations.talk(npc, Content.say("loan.lent", {"repay": Money.text(int(option["repay"])), "days": int(option["days"])}))


func _leave_on_credit(npc: Person, good: String) -> void:
	var info: Dictionary = Content.goods[good]
	var entry := Credit.lend(main.state, good, npc.record, main.state.player)
	if entry.is_empty():
		main.conversations.talk(npc, Content.say("stall.no_room", {"good": info["name"]}))
		return
	main.town.asks.close(npc.record.id)
	main.conversations.talk(npc, Content.say("credit.left", {"owed": Money.text(int(entry["owed"])), "days": int(Content.economy["market"]["credit_days"])}))


func _sell(npc: Person, good: String) -> void:
	var info: Dictionary = Content.goods[good]
	var done := Market.sell_bulk(main.state, good, main.state.player)
	main.conversations.talk(npc, Content.say("stall.sold", {"count": done["units"], "units": _units(info, int(done["units"])), "good": info["name"], "pay": Money.text(int(done["pay"]))}))


func _units(info: Dictionary, count: int) -> String:
	return info["unit"] if count == 1 else info["unit_plural"]


func _buy(npc: Person, good: String) -> void:
	var state := main.state
	var info: Dictionary = Content.goods[good]
	if Inventory.room(state.player, "good:" + good) < 1:
		main.conversations.talk(npc, Content.say("stall.full", {"good": info["name"]}))
		return
	# sell_one takes the coin; the food goes in the bag.
	if not Market.sell_one(state, good, state.player):
		main.conversations.talk(npc, Content.say("stall.no_coin"))
		return
	Inventory.add(state.player, "good:" + good)
	main.conversations.talk(npc, Content.say("stall.bought", {"unit": info["unit"], "good": info["name"]}))
