class_name BakeryActions
extends RefCounted
## What the player does at the bread counter: joining the line and shuffling
## forward with it, grabbing a loaf, and being confronted when seen
## (GAME_DESIGN.md 8.1). The line itself is run by world/bread_counter.gd.
## Part of main.gd.

var main: Main
## True once the conversation has opened for the player's turn at the bread counter.
var _turn_offered := false


func _init(game: Main) -> void:
	main = game


## True if the player, not yet in it, stands by the bread line: next to anyone
## waiting, or at the empty spot at the back. E then joins the line.
func near_line() -> bool:
	if main.town == null:
		return false
	var bread := main.town.bread
	var player := main.player
	if bread.queue.is_empty() or bread.place_in_queue(player) >= 0 or not bread.is_open():
		return false
	var reach := 26.0
	if player.position.distance_to(bread.queue_slot(bread.queue.size())) <= reach:
		return true
	for p in bread.queue:
		if player.position.distance_to(p.position) <= reach:
			return true
	return false


func join_line() -> void:
	main.dialogue.close()
	_turn_offered = false
	main.town.bread.join_queue(main.player)
	main.hud.toast(Content.dialogue["bread_line"]["joined"], 3.0)


## While the player is in the bread line, they shuffle forward with it.
## Pressing a movement key steps out of the line.
func walk_in_line(delta: float) -> void:
	var bread := main.town.bread
	var player := main.player
	var place := bread.place_in_queue(player)
	if place < 0:
		return
	for k: Key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		if Input.is_key_pressed(k):
			bread.leave_queue(player)
			main.hud.toast(Content.dialogue["bread_line"]["left"], 2.5)
			return
	var to_slot := bread.queue_slot(place) - player.position
	var step := float(Content.settings["player_walk_speed"]) * delta
	player.position += to_slot.normalized() * minf(step, to_slot.length())
	# Reaching the counter opens the conversation with the seller, once per
	# turn (time stands still while it is open, so nobody takes the place).
	if place != 0:
		_turn_offered = false
	elif not _turn_offered and player.position.distance_to(bread.queue_slot(0)) < 3.0 and bread.server() != null:
		_turn_offered = true
		main.conversations.talk(bread.server())


## True if the player stands at the bakery counter while it is open and
## there is bread on it.
func can_steal() -> bool:
	if main.town == null or main.player == null or main.state.bread_stock <= 0 or not main.town.bread.is_open():
		return false
	var reach := float(Content.society["witness"]["steal_distance"])
	return main.player.position.distance_to(main.town.bread.queue_slot(0)) <= reach


## Grabs a loaf. Whoever sees it remembers; if the seller or the baker sees,
## they confront the player on the spot.
func steal() -> void:
	var result := main.town.witnesses.steal_bread(main.player.position)
	var seen: Array = result["witnesses"]
	if seen.is_empty():
		main.hud.toast("You slip a loaf under your tunic and eat it in an alley. Nobody saw.", 4.0)
		return
	if result["confronter"] != null:
		_confront(result["confronter"], result["incident"])
		return
	var names: Array = []
	for p: Person in seen:
		names.append(p.record.name)
	main.hud.toast("\"Thief!\" %s saw you. People turn to look." % ", ".join(names), 5.0)


## The victim demands payment for what was taken.
func _confront(victim: Person, incident: String) -> void:
	var state := main.state
	var dialogue := main.dialogue
	var lines: Dictionary = Content.dialogue["theft"]
	var price := Money.text(state.bread_price)
	var options: Array = []
	if state.player.money >= state.bread_price:
		options.append({"label": String(lines["confront_pay"]).replace("{price}", price), "call": func() -> void:
			Economy.pay_for_loaf(state, state.player)
			main.town.witnesses.pay_for_theft(incident)
			dialogue.open(victim.record.name, lines["paid"], [])})
	dialogue.open(victim.record.name, String(lines["confront"]).replace("{price}", price), options,
		String(lines["confront_refuse"]) + "   [E]",
		func() -> void: main.hud.toast("%s shouts after you: %s" % [victim.record.name, lines["refused"]], 4.0))
