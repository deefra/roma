class_name WholesaleTalk
extends TalkProvider
## Buying goods by the lot from the wholesaler at the warehouse by the river
## (GAME_DESIGN.md 8.4 step 3). The goods are sold on to the stall keepers
## (stall_talk.gd).


func contribute(npc: Person, options: Array) -> String:
	var state := main.state
	if npc.record != Market.dealer_record(state) or not main.town.work.at_post(npc.record.id):
		return ""
	var text := Content.say("wholesale.intro")
	var player := state.player
	if Lending.total_debt(player) > 0:
		text += "\n\n" + Content.say("loan.you_owe", {"owed": Money.text(Lending.total_debt(player)), "day": int(player.debts[0]["due_day"]) + 1})
		if player.money > 0:
			options.append({"label": Content.say("loan.repay", {"owed": Money.text(Lending.total_debt(player))}), "call": _repay.bind(npc)})
	if Lending.is_defaulted(state):
		return text + "\n\n" + Content.say("loan.refused")
	var limit := Lending.borrowing_limit(state)
	for amount: int in Content.economy["loans"]["borrow_amounts"]:
		if amount <= limit:
			options.append({"label": Content.say("loan.borrow", {"amount": Money.text(amount), "owed": Money.text(Lending.owed_for(amount)), "days": int(Content.economy["loans"]["borrow_days"])}), "call": _borrow.bind(npc, amount)})
	for good in Market.lots():
		var info: Dictionary = Content.goods[good]
		var lot: Dictionary = info["lot"]
		options.append({"label": Content.say("wholesale.buy", {"good": info["name"], "count": lot["units"], "units": _units(info, int(lot["units"])), "price": Money.text(int(lot["price"]))}), "call": _buy.bind(npc, good)})
	return text


func _borrow(npc: Person, amount: int) -> void:
	if not Lending.borrow(main.state, amount):
		main.conversations.talk(npc, Content.say("loan.no"))
		return
	main.conversations.talk(npc, Content.say("loan.borrowed", {"amount": Money.text(amount), "owed": Money.text(Lending.owed_for(amount)), "days": int(Content.economy["loans"]["borrow_days"])}))


func _repay(npc: Person) -> void:
	var paid := Lending.repay(main.state)
	main.conversations.talk(npc, Content.say("loan.repaid", {"paid": Money.text(paid), "left": Money.text(Lending.total_debt(main.state.player))}))


func _buy(npc: Person, good: String) -> void:
	var info: Dictionary = Content.goods[good]
	var lot: Dictionary = info["lot"]
	if not Market.buy_lot(main.state, good, main.state.player):
		main.conversations.talk(npc, Content.say("wholesale.no_coin"))
		return
	main.conversations.talk(npc, Content.say("wholesale.bought", {"good": info["name"], "count": lot["units"], "units": _units(info, int(lot["units"])), "price": Money.text(int(lot["price"]))}))


func _units(info: Dictionary, count: int) -> String:
	return info["unit"] if count == 1 else info["unit_plural"]
