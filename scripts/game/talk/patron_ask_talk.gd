class_name PatronAskTalk
extends TalkProvider
## What a great man asks at his reception, and the player's answer (the escort,
## "come tomorrow"; GAME_DESIGN.md 8.2 part 1).


func contribute(npc: Person, options: Array) -> String:
	return _patron_ask_options(npc, options)


## What a great man asks at his reception: the choice to accept, or a reminder
## of what the player has promised him (dialogue.json, patron_asks).
func _patron_ask_options(npc: Person, options: Array) -> String:
	var lines: Dictionary = Content.dialogue["patron_asks"]
	var who := npc.record
	var kind: String = main.town.escorts.offers.get(who.id, "")
	if kind != "":
		var l: Dictionary = lines[kind]
		options.append({"label": String(l["accept"]).replace("{patron}", who.name), "call": accept_patron_ask.bind(npc)})
		return "\n\n" + String(l["offer"]).replace("{name}", main.state.player.name).replace("{patron}", who.name)
	var promised := Favours.open_promise(who)
	if not promised.is_empty() and lines.has(promised.get("kind", "")):
		return "\n\n" + String(lines[promised["kind"]]["reminder"])
	return ""


func accept_patron_ask(npc: Person) -> void:
	var kind: String = main.town.escorts.offers.get(npc.record.id, "")
	if kind == "" or not main.town.escorts.accept(npc.record.id):
		main.conversations.talk(npc, "")
		return
	main.conversations.talk(npc, String(Content.dialogue["patron_asks"][kind]["accepted"]))
