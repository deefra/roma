class_name InfoOverlay
extends RefCounted
## The I key: a line over every named person saying what they are doing, what
## they know and what they owe. For playtesting. Part of TownLife.

var town: TownLife


func _init(t: TownLife) -> void:
	town = t


## Rewrites the line over each person. Called every update while the overlay is on.
func update() -> void:
	var state := town.state
	var npcs := town.npcs
	var bread := town.bread
	var protests := town.protests
	var asks := town.asks
	for id: String in town.npcs:
		var p: Person = npcs[id]
		var c := p.record
		var what: String = town.activity_of(id)
		if what == "work" and not town.activity(id).hired:
			what = "no work today"
		if what == "call":
			var host: Character = state.npcs.get(town.activity(id).place)
			what = "calling on %s" % (host.name if host != null else "?")
		elif what == "receive":
			match Patronage.reception_phase(state, id):
				"before":
					what = "indoors; %d waiting at his door" % town.receptions.waiting_at(id).size()
				"open":
					what = "receiving callers (%d)" % town.receptions.waiting_at(id).size()
				_:
					what = "reception over"
		if c.patron != "" and state.npcs.has(c.patron):
			what += ", client of %s" % state.npcs[c.patron].name
		if town.receptions.takes_clients(id):
			what += ", knows you: %d (%s)" % [roundi(Patronage.knowing(state, id)), String(Patronage.Stage.keys()[Patronage.stage_of(state, id)]).to_lower()]
		if c.role == "merchant":
			what += ", trust in you: %d (%s%s)" % [roundi(Employment.trust(state, id)), Employment.mood(state, id), "" if Employment.willing(state, id) else ", won't hire today"]
			var staged := int(state.player.work_record.get(id, {}).get("staged", 0))
			if staged > 0:
				what += ", cheated %d time(s)" % staged
		for good in Market.traded():
			if Market.keeper_record(state, good) == c:
				var g := state.goods[good]
				var whose := "minds your %s stall (till %s)" % [Content.goods[good]["name"], Money.text(Ownership.till(state, good))] if Ownership.owns(state, good) else "keeps the %s stall" % Content.goods[good]["name"]
				what += ", %s (%d of %d left at %s, %s)" % [whose, g.stock, g.made, Money.text(g.price), ("open" if town.stalls.is_open(good) else "closed") + (", short of goods" if g.is_short() else "")]
		var owes := Credit.owed_by(state.player, id)
		if owes > 0:
			what += ", owes you %s" % Money.text(owes)
		var player_owes := 0
		for dbt: Dictionary in state.player.debts:
			if dbt["lender"] == id:
				player_owes += int(dbt["owed"])
		if player_owes > 0:
			what += ", you owe him %s" % Money.text(player_owes)
		if Market.dealer_record(state) == c:
			what += ", sells lots at the warehouse (%s)" % ("at his post" if town.work.at_post(id) else "not at his post")
		if p.chatting_with != null:
			what = "talking with %s" % p.chatting_with.record.name
		if bread.queue.has(p):
			what = "in the bread line (%d)" % (bread.queue.find(p) + 1)
		elif town.activity(id).errand:
			what = "fetching bread"
		elif protests.is_protesting(id):
			what = "following you" if p.following() != null else "protesting at the Forum"
		elif p == bread.server():
			what = "selling bread (%d on the counter)" % state.bread().stock
		elif p.carrying:
			what = "delivering bread" if p.record.job == "baker" else "carrying a load"
		if town.dinners.is_busy(id):
			what = town.dinners.doing_text(id)
		if town.corner.is_busy(id):
			what = "at the gaming corner"
		if asks.repaying.has(id):
			what = "coming to pay you back"
		if asks.ask_of(id) != {}:
			what = "calling out to you for a favour (%s)" % asks.ask_of(id)["kind"]
		if state.flags.has("sponsor:" + id):
			what += ", will speak for you"
		var owed := Favours.owed_count(c)
		if owed > 0:
			what += ", owes you %d" % owed
		if not Favours.open_promise(c).is_empty():
			what += ", you promised them"
		what += " (%s)" % c.habit
		var opinion := Memory.opinion_of_player(state, c)
		var knows := " | knows of %d theft(s), opinion %d" % [c.memories.size(), opinion] if not c.memories.is_empty() else ""
		p.info_text = "%s | hunger %d | bread %d | %s%s" % [what, int(c.hunger), c.loaves, Money.text(c.money), knows]
		if c.budget > 0:
			p.info_text += " | %s to spare" % Money.text(c.budget)
		if c.mouths > 0:
			p.info_text += " | %d at home, hunger %d" % [c.mouths, int(c.family_hunger)]
