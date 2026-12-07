class_name ClientTalk
extends TalkProvider
## A great man and the player becoming his client, and the morning greeting at
## his door (GAME_DESIGN.md 4.3, 8.1, 8.2).


func contribute(npc: Person, options: Array) -> String:
	if not main.town.receptions.takes_clients(npc.record.id):
		return ""
	return _patron_options(npc, options)


## Adds the patron-client choices for a great man to `options`; returns any
## text to add to the conversation.
func _patron_options(npc: Person, options: Array) -> String:
	var state := main.state
	var lines: Dictionary = Content.dialogue["patronage"]
	var cfg: Dictionary = Content.society["patronage"]
	var p := state.player
	var who := npc.record
	if p.patron == who.id:
		if p.last_salutatio_day == state.clock.day_index():
			return "\n\n" + String(lines["already_greeted"])
		if main.town.receptions.is_receiving(who.id):
			options.append({"label": lines["greet"], "call": salutatio.bind(npc)})
			return ""
		var hours: Array = cfg["salutatio_hours"]
		return "\n\n" + String(lines["reminder"]).replace("{from}", str(int(hours[0]))).replace("{to}", str(int(hours[1])))
	if p.patron != "" or who.standing - p.standing < int(cfg["min_standing_gap"]):
		return ""
	if Memory.opinion_of_player(state, who) < 0:
		return "\n\n" + String(lines["refuse_thief"])
	# He takes a man as client only once he has noticed him (society.json, acquaintance).
	if Patronage.stage_of(state, who.id) < Patronage.Stage.NOTICED:
		return ""
	options.append({"label": lines["offer"], "call": become_client.bind(npc)})
	return ""


func become_client(npc: Person) -> void:
	var player := main.state.player
	var cfg: Dictionary = Content.society["patronage"]
	player.patron = npc.record.id
	player.standing = mini(100, player.standing + int(cfg["client_standing_bonus"]))
	main.hud.toast(Content.say("talk.now_client", {"patron": npc.record.name}), 4.0)
	main.conversations.talk(npc, String(Content.dialogue["patronage"]["accept"]).replace("{patron}", npc.record.name))


## The morning greeting at the patron's door. Sometimes he gives a small gift.
func salutatio(npc: Person) -> void:
	var state := main.state
	var cfg: Dictionary = Content.society["patronage"]
	var lines: Dictionary = Content.dialogue["patronage"]
	state.player.last_salutatio_day = state.clock.day_index()
	var text: String = lines["greet_no_gift"]
	if randf() < float(cfg["gift_chance"]):
		var range_: Array = cfg["gift"]
		var gift := Money.random_between(int(range_[0]), int(range_[1]))
		var patron: Character = npc.record
		gift = mini(gift, patron.money)
		patron.money -= gift
		state.player.money += gift
		Journal.money(state, patron, state.player, gift, "a patron's gift")
		text = String(lines["greet_gift"]).replace("{gift}", Money.text(gift))
	main.conversations.talk(npc, text.replace("{patron}", npc.record.name))
