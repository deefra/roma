class_name CallInTalk
extends TalkProvider
## Calling in a favour: ask someone who knows of a theft to keep quiet, or ask
## a great man's client to speak for the player (GAME_DESIGN.md 8.2 part 1).


func contribute(npc: Person, options: Array) -> String:
	_call_in_options(npc, options)
	return ""


## Adds the choices for calling in a favour: ask someone who knows of a theft
## to keep quiet, or ask a great man's client to speak for the player. Whether
## they agree is decided when asked (Favours.willing).
func _call_in_options(npc: Person, options: Array) -> void:
	var state := main.state
	var who := npc.record
	var lines: Dictionary = Content.dialogue["asks"]["call_in"]
	var theft := Memory.worst_theft_by(who, "player")
	if not theft.is_empty() and theft["victim"] != who.id and not theft.get("silenced", false):
		options.append({"label": lines["silence"], "call": ask_silence.bind(npc)})
	var patron: Character = state.npcs.get(who.patron)
	if patron != null and who.patron != state.player.patron and not state.flags.has("sponsor:" + who.id):
		options.append({"label": String(lines["speak"]).replace("{patron}", patron.name), "call": ask_to_speak.bind(npc)})


## "Say nothing of this."
func ask_silence(npc: Person) -> void:
	var lines: Dictionary = Content.dialogue["asks"]["call_in"]
	var how := Favours.willing(main.state, npc.record)
	if how == "":
		main.conversations.talk(npc, lines["silence_refuse"])
		return
	if how == "owes":
		Favours.use_up_favour(npc.record)
	Favours.silence_thefts(npc.record)
	main.conversations.talk(npc, lines["silence_done"])


## "Speak for me" to his patron, at the next reception he attends.
func ask_to_speak(npc: Person) -> void:
	var state := main.state
	var lines: Dictionary = Content.dialogue["asks"]["call_in"]
	var how := Favours.willing(state, npc.record)
	if how == "":
		main.conversations.talk(npc, lines["speak_refuse"])
		return
	if how == "owes":
		Favours.use_up_favour(npc.record)
	state.flags["sponsor:" + npc.record.id] = true
	var patron: Character = state.npcs[npc.record.patron]
	main.conversations.talk(npc, String(lines["speak_done"]).replace("{patron}", patron.name))
