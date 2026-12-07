class_name StreetTalk
extends TalkProvider
## What people in the street offer: a beggar to give a coin to, a townsperson
## to ask what people are saying.


func contribute(npc: Person, options: Array) -> String:
	var who := npc.record
	var econ := Content.economy
	match who.role:
		"beggar":
			options.append({"label": Content.say("talk.give_coin", {"amount": Money.text(int(econ["charity"]["coin"]))}), "call": _give_coin.bind(npc)})
		"townsperson":
			options.append({"label": Content.say("talk.ask_rumour"), "call": _ask_rumor.bind(npc)})

	return ""


func _give_coin(npc: Person) -> void:
	var player := main.state.player
	var charity: Dictionary = Content.economy["charity"]
	var coin := int(charity["coin"])
	if player.money < coin:
		main.conversations.talk(npc, Content.say("talk.nothing_to_give"))
		return
	player.money -= coin
	Journal.money(main.state, player, null, coin, "alms to a beggar")
	player.popularity = mini(100, player.popularity + int(charity["popularity_gain"]))
	main.conversations.talk(npc, Content.say("talk.beggar_blesses"))


func _ask_rumor(npc: Person) -> void:
	var state := main.state
	var rumors: Dictionary = Content.dialogue["rumors"]
	var line: String = rumors["quiet"]
	if state.unrest > 20:
		line = rumors["unrest"]
	elif Economy.is_bread_expensive(state):
		line = rumors["expensive_bread"]
	elif state.player.popularity < 30:
		line = rumors["unpopular"]
	main.conversations.talk(npc, line.replace("{name}", state.player.name))
