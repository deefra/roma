class_name SenateMenu
extends RefCounted
## Speaking in the Senate for a measure (L key). A prototype: the measure
## becomes law at once (SIMPLIFIED until politics, GAME_DESIGN.md step 6).
## The rules are in systems/laws.gd, the laws in data/laws.json.
## Part of main.gd.

var main: Main


func _init(game: Main) -> void:
	main = game


func open() -> void:
	var why_not := Laws.why_cannot_propose(main.state)
	if why_not != "":
		main.hud.toast(why_not, 4.5)
		return
	var options: Array = []
	for law: Dictionary in Content.laws["laws"]:
		options.append({"label": Content.say("senate.urge", {"name": law["name"], "summary": law["summary"], "money": _money_note(law)}), "call": enact.bind(law)})
	main.dialogue.open(Content.say("senate.title"), Content.say("senate.intro"), options)


## " (costs you 3,200 asses)" or " (you gain 4,800 asses)", from the law's data.
func _money_note(law: Dictionary) -> String:
	var cost := int(law["cost"])
	var gain := int(law["effects"].get("money", 0))
	if cost > 0:
		return Content.say("senate.costs", {"amount": Money.text(cost)})
	if gain > 0:
		return Content.say("senate.gain", {"amount": Money.text(gain)})
	return ""


func enact(law: Dictionary) -> void:
	var state := main.state
	var money_before := state.player.money
	var message := Laws.enact(state, law)
	if state.player.money != money_before or int(law["cost"]) == 0:
		main.town.witnesses.announce_law(law["id"])
	main.refresh_crowds()
	main.dialogue.close()
	main.hud.toast(message, 6.0)
