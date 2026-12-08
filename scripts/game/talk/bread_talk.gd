class_name BreadTalk
extends TalkProvider
## Buying bread from whoever sells at the counter (GAME_DESIGN.md 8.1).
## A loaf bought goes in the bag. The player keeps their place until they close
## the conversation, so they can buy several in one turn.

## The player has had their turn, and leaves the line when the box closes.
var _served := false


func contribute(npc: Person, options: Array) -> String:
	var state := main.state
	var town := main.town
	var who := npc.record
	var text := ""
	var econ := Content.economy
	# Whoever sells at the bread counter sells bread, unless they (or the
	# baker they sell for) won't deal with a known thief.
	if npc == town.bread.server():
		var refuse_at := int(Content.society["reactions"]["refuse_trade_at"])
		var baker := Economy.baker_record(state)
		var line_text: Dictionary = Content.dialogue["bread_line"]
		if Memory.opinion_of_player(state, who) <= refuse_at:
			text += "\n\n" + String(Content.dialogue["theft"]["refuse_trade"])
		elif baker != null and baker != who and Memory.opinion_of_player(state, baker) <= refuse_at:
			text += "\n\n" + String(Content.dialogue["theft"]["refuse_trade_master"])
		elif state.bread().stock <= 0:
			var next_hour := Economy.next_delivery_hour(state)
			if next_hour >= 0:
				text += "\n\n" + String(line_text["empty_more_coming"]).replace("{hour}", str(next_hour))
			else:
				text += "\n\n" + String(line_text["sold_out_today"])
		else:
			# Customers are served in turn (see the bread line in bread_counter.gd).
			var lines: Dictionary = Content.dialogue["bread_line"]
			var place := town.bread.place_in_queue(main.player)
			if place == 0 or (place < 0 and town.bread.queue.is_empty()):
				text += Content.say("bread.today", {"price": Money.text(state.bread().price), "left": state.bread().stock, "money": Money.text(state.player.money)})
				options.append({"label": Content.say("bread.buy", {"price": Money.text(state.bread().price)}), "call": buy_bread.bind(npc)})
			elif place > 0:
				text += "\n\n" + String(lines["in_line"]).replace("{count}", str(place))
			else:
				text += "\n\n" + String(lines["wait_your_turn"])
				options.append({"label": lines["join"], "call": main.bakery.join_line})

	return text


## Buys a loaf, to eat later (F, or from the bag) or to give away.
func buy_bread(npc: Person) -> void:
	var state := main.state
	var p := state.player
	if Inventory.room(p, "loaf") < 1:
		main.conversations.talk(npc, String(Content.dialogue["asks"]["carry"]["full"]))
		return
	_served = true
	if state.bread().stock <= 0:
		main.conversations.talk(npc, Content.say("bread.sold_out"))
		return
	if not Economy.sell_loaf(state, p):
		main.conversations.talk(npc, Content.say("bread.no_coin"))
		return
	p.loaves += 1
	main.conversations.talk(npc, Content.say("bread.bought_carry", {"count": p.loaves}))


## The conversation is over: out of the line.
func finish_purchase() -> void:
	if not _served:
		return
	_served = false
	main.town.bread.leave_queue(main.player)
