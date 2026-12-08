class_name NearbyPrompt
extends RefCounted
## Who the player could talk to right now (shown by name), and the hint line
## at the bottom of the screen that says what the keys do here. Part of main.gd.

var main: Main


func _init(game: Main) -> void:
	main = game


func update() -> void:
	var bread := main.town.bread
	var best: Person = null
	var best_distance := float(Content.settings["talk_distance"])
	for c in main.people_layer.get_children():
		var p := c as Person
		if p == null or p == main.player or p.is_queued_for_deletion() or not p.visible:
			continue
		var d := main.player.position.distance_to(p.position)
		if d < best_distance:
			best_distance = d
			best = p
	# Someone who has walked up to ask something comes before whoever is closer.
	var caller_distance := float(Content.settings["talk_distance"])
	for id: String in main.town.asks.open:
		var p: Person = main.town.npcs.get(id)
		if p == null or not p.visible:
			continue
		var d := main.player.position.distance_to(p.position)
		if d < caller_distance:
			caller_distance = d
			best = p
	# At the front of the bread line, E always talks to whoever is serving.
	var place := bread.place_in_queue(main.player)
	if place == 0 and bread.server() != null and bread.server().visible:
		best = bread.server()
	if best != main.nearby:
		if main.nearby != null and is_instance_valid(main.nearby):
			main.nearby.set_show_name(false)
		main.nearby = best
		if main.nearby != null:
			main.nearby.set_show_name(true)
	var steal_note := ""
	if main.bakery.can_steal():
		var eyes := main.town.witnesses.witnesses_of(main.player.position).size()
		var watchers := Content.say("hint.nobody_watching") if eyes == 0 else (Content.say("hint.one_watcher") if eyes == 1 else Content.say("hint.many_watchers", {"count": eyes}))
		steal_note = Content.say("hint.steal", {"watchers": watchers})
	var line_text: Dictionary = Content.dialogue["bread_line"]
	if place == 0 and main.nearby == bread.server() and main.nearby != null:
		main.hud.set_prompt(String(line_text["your_turn_prompt"]).replace("{server}", main.nearby.record.name) + steal_note)
	elif place > 0:
		main.hud.set_prompt(String(line_text["waiting_prompt"]).replace("{count}", str(place)) + steal_note)
	elif main.bakery.near_line():
		main.hud.set_prompt(String(line_text["join_prompt"]).replace("{count}", str(bread.queue.size())) + steal_note)
	elif Fishing.at_the_edge(main.state.player, main.city_map, main.player.position):
		main.hud.set_prompt(Content.say("fishing.prompt", {"bait": Inventory.count(main.state.player, Fishing.BAIT)}))
	elif main.nearby != null:
		main.hud.set_prompt(Content.say("hint.talk", {"name": main.nearby.record.name, "extra": steal_note}))
	elif steal_note != "":
		main.hud.set_prompt(steal_note.strip_edges())
	elif main.city_map.on_bank(main.player.position):
		var why := Fishing.blocked(main.state.player)
		main.hud.set_prompt(Content.say("fishing.prompt" if why == "" else "fishing.prompt_" + why, {"bait": Inventory.count(main.state.player, Fishing.BAIT)}))
	else:
		main.hud.set_prompt(Content.say("hint.keys"))
