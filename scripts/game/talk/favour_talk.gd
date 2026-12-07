class_name FavourTalk
extends TalkProvider
## Favours asked of the player in the street, and the player's answers: give,
## lend, promise, keep a promise (GAME_DESIGN.md 8.2 part 1).


func contribute(npc: Person, options: Array) -> String:
	return _favour_options(npc, options)


## Adds the choices for a favour this person is asking now, or a promise the
## player made them; returns any text to add. A loan that has come due is repaid.
func _favour_options(npc: Person, options: Array) -> String:
	var state := main.state
	var cfg: Dictionary = Content.society["favours"]
	var lines: Dictionary = Content.dialogue["asks"]
	var who := npc.record
	var text := ""
	var repaid := Favours.repay_due(state, who)
	if repaid > 0:
		text += "\n\n" + String(lines["repaid"]).replace("{amount}", Money.text(repaid))
	var ask := main.town.asks.ask_of(who.id)
	if not ask.is_empty():
		var kind: String = ask["kind"]
		if kind == "credit":
			# What he asks, and the choice to leave goods, are in stall_talk.gd.
			var good := main.town.asks.credit_need_of(who)
			text += "\n\n" + Content.say("credit.ask", {"name": state.player.name, "good": Content.goods[good]["name"] if good != "" else ""})
			return text
		if kind == "loan":
			var short_good := main.town.asks.loan_need_of(who)
			text += "\n\n" + Content.say("loan.ask", {"name": state.player.name, "good": Content.goods[short_good]["name"] if short_good != "" else ""})
			return text
		var k: Dictionary = lines[kind]
		text += "\n\n" + String(k["ask"]).replace("{name}", state.player.name).replace("{amount}", Money.text(int(cfg["coin_amount"])))
		match kind:
			"loaf":
				if state.player.loaves > 0:
					options.append({"label": k["give"], "call": give_loaf.bind(npc)})
				else:
					text += "\n" + String(lines["no_loaf"])
					if Favours.open_promise(who).is_empty() and state.clock.hour() < int(cfg["promise_due_hour"]) - 1:
						options.append({"label": k["promise"], "call": promise_loaf.bind(npc)})
			"coins":
				var amount := int(cfg["coin_amount"])
				if state.player.money >= amount:
					options.append({"label": String(k["give"]).replace("{amount}", Money.text(amount)), "call": lend_coins.bind(npc)})
			"hand":
				options.append({"label": k["give"], "call": lend_hand.bind(npc)})
	var promised := Favours.open_promise(who)
	if not promised.is_empty() and promised.get("kind", "") == "loaf":
		text += "\n\n" + String(lines["promised"]["reminder"])
		if state.player.loaves > 0:
			options.append({"label": lines["promised"]["deliver"], "call": deliver_promise.bind(npc)})
	return text


func give_loaf(npc: Person) -> void:
	var state := main.state
	if state.player.loaves < 1:
		main.conversations.talk(npc, String(Content.dialogue["asks"]["no_loaf"]))
		return
	state.player.loaves -= 1
	npc.record.loaves += 1
	Favours.do_favour(state, npc.record, "loaf")
	Journal.goods(state, "You give %s a loaf" % npc.record.name, npc.record)
	main.town.asks.close(npc.record.id)
	main.conversations.talk(npc, String(Content.dialogue["asks"]["loaf"]["done"]))


func promise_loaf(npc: Person) -> void:
	Favours.promise(main.state, npc.record, "loaf")
	main.town.asks.close(npc.record.id)
	main.conversations.talk(npc, String(Content.dialogue["asks"]["loaf"]["promise_done"]))


func deliver_promise(npc: Person) -> void:
	var state := main.state
	if state.player.loaves < 1:
		main.conversations.talk(npc, String(Content.dialogue["asks"]["no_loaf"]))
		return
	state.player.loaves -= 1
	npc.record.loaves += 1
	Favours.keep_promise(npc.record)
	Journal.goods(state, "You bring %s the promised loaf" % npc.record.name, npc.record)
	main.conversations.talk(npc, String(Content.dialogue["asks"]["promised"]["delivered"]))


func lend_coins(npc: Person) -> void:
	var state := main.state
	var amount := int(Content.society["favours"]["coin_amount"])
	if state.player.money < amount:
		main.conversations.talk(npc, Content.say("talk.too_little"))
		return
	state.player.money -= amount
	npc.record.money += amount
	Journal.money(state, state.player, npc.record, amount, "coins lent as a favour")
	Favours.do_favour(state, npc.record, "coins", amount)
	main.town.asks.close(npc.record.id)
	main.conversations.talk(npc, String(Content.dialogue["asks"]["coins"]["done"]))


## An hour of work beside them, unpaid.
func lend_hand(npc: Person) -> void:
	var cfg: Dictionary = Content.society["favours"]
	var state := main.state
	main.town.asks.close(npc.record.id)
	state.player.hunger = minf(100.0, state.player.hunger + float(cfg["hand_hunger_cost"]))
	main.skip_time(float(cfg["hand_minutes"]), Content.say("talk.lending_hand"), func() -> void:
		Favours.do_favour(state, npc.record, "hand")
		main.conversations.talk(npc, String(Content.dialogue["asks"]["hand"]["done"])))
