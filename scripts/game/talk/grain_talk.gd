class_name GrainTalk
extends TalkProvider
## What a dealer says about the store and the boats (GAME_DESIGN.md 8.5).


func contribute(npc: Person, _options: Array) -> String:
	var state := main.state
	var text := ""
	for b: BusinessState in state.businesses.values():
		if b.keeper != npc.record.id or not main.town.work.at_post(npc.record.id):
			continue
		for good: String in Shipments.dealt(b):
			text += Content.say("grain.today", {"price": Money.text(b.goods[good].price), "store": int(Shipments.stored(b, good))})
			if Shipments.stored(b, good) < 1.0:
				text += "\n\n" + Content.say("grain.none")
			elif Shipments.is_thin(state, b, good):
				text += "\n\n" + Content.say("grain.thin")
			var days := Shipments.days_to_boat(state, b, good)
			if Shipments.afloat(b, good) > 0.0:
				text += "\n\n" + Content.say("grain.unloading")
			elif days <= 1:
				text += "\n\n" + Content.say("grain.next_soon")
			else:
				text += "\n\n" + Content.say("grain.next_days", {"days": days})
			if Shipments.is_lean(state, good):
				text += " " + Content.say("grain.lean")
	return text
