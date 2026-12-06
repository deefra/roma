class_name MainMenus
extends RefCounted
## The Esc menu, the rest menu (R), and starting a new life. Part of main.gd.

var main: Main


func _init(game: Main) -> void:
	main = game


## Esc menu. Function keys are avoided on purpose: when the game runs inside
## the Godot editor, the editor uses them (F5 runs the project, F9 pauses it).
func open_game_menu() -> void:
	var options: Array = [
		{"label": Content.say("menu.save"), "call": func() -> void:
			main.dialogue.close()
			main.save_game()},
	]
	if SaveSystem.has_save():
		options.append({"label": Content.say("menu.load"), "call": main.load_game})
	options.append({"label": Content.say("menu.rest"), "call": open_rest_menu})
	if main.town.player_work.by_hand:
		options.append({"label": Content.say("menu.give_up"), "call": func() -> void:
			main.dialogue.close()
			main.town.player_work.abandon(main.player)
			main.hud.toast(Content.say("menu.gave_up"), 3.0)})
	if main.dev_tools != null:
		options.append({"label": Content.say("menu.dev_tools"), "call": func() -> void:
			main.dialogue.close()
			main.dev_tools.visible = true})
	options.append({"label": Content.say("menu.new_life"), "call": confirm_new_life})
	main.dialogue.open(Content.say("menu.title"), Content.say("menu.text"), options, Content.say("menu.resume"))


func confirm_new_life() -> void:
	main.dialogue.open(Content.say("menu.confirm_title"),
		Content.say("menu.confirm_text"),
		[{"label": Content.say("menu.confirm_yes"), "call": return_to_creator}],
		Content.say("menu.confirm_no"))


## Leaves the current game and shows the opening screen again.
func return_to_creator() -> void:
	main.clear_world()
	main.state = null
	main.hud.set_status("")
	main.hud.set_prompt("")
	main.hud.toast("", 0.0)
	main.camera.position_smoothing_enabled = false
	main.camera.position = main.city_map.world_size / 2.0
	main.creator.show_again(SaveSystem.has_save())


## The rest menu (R key or Esc menu). The player has no home yet, so they
## rest wherever they are (SIMPLIFIED placeholder until housing exists).
func open_rest_menu() -> void:
	if main.town.player_work.by_hand:
		main.dialogue.close()
		main.hud.toast(Content.say("menu.rest_blocked"), 3.5)
		return
	main.dialogue.open(Content.say("menu.rest_title"), Content.say("menu.rest_text"), [
		{"label": Content.say("menu.wait_hour"), "call": func() -> void: main.time_flow.skip_time(60.0, Content.say("menu.waiting"))},
		{"label": Content.say("menu.wait_midday"), "call": func() -> void: main.time_flow.skip_to_hour(12, Content.say("menu.waiting"))},
		{"label": Content.say("menu.sleep"), "call": func() -> void:
			main.time_flow.skip_to_hour(6, Content.say("menu.sleeping"), func() -> void: main.hud.toast(Content.say("menu.woke_at_dawn", {"date": main.state.clock.date_text()}), 4.0))},
	], Content.say("menu.back"))
