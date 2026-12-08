class_name InputRouter
extends RefCounted
## Turns key presses and the mouse wheel into actions, and moves the player.
## Part of main.gd.

var main: Main


func _init(game: Main) -> void:
	main = game


func handle(event: InputEvent) -> void:
	if main.state == null:
		return
	var wheel := event as InputEventMouseButton
	if wheel != null and wheel.pressed:
		if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
			main.camera_rig.zoom_by(1)
		elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			main.camera_rig.zoom_by(-1)
		return
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_EQUAL, KEY_KP_ADD:
			main.camera_rig.zoom_by(1)
			return
		KEY_MINUS, KEY_KP_SUBTRACT:
			main.camera_rig.zoom_by(-1)
			return
		KEY_0, KEY_KP_0:
			main.camera_rig.set_zoom(float(Content.settings["zoom"]["default"]))
			return
	if key.echo:
		return
	if key.keycode == KEY_QUOTELEFT and main.dev_tools != null:
		main.dev_tools.visible = not main.dev_tools.visible
		return
	if key.keycode == KEY_F1 and main.dev_screen != null:
		main.dev_screen.toggle()
		return
	if main.time_flow.is_skipping():
		var shift := main.town.player_work
		if key.keycode == KEY_ESCAPE and shift.active and not shift.by_hand:
			main.conversations.work.stop_early()
		return
	# Fishing: strike and pull with E or Space, Esc to stop.
	if main.fishing.visible:
		if key.keycode == KEY_E or key.keycode == KEY_SPACE:
			main.fishing.press()
		elif key.keycode == KEY_ESCAPE:
			main.fishing.close()
		return
	# With the bag open, only closing it does anything.
	if main.bag.visible:
		if key.keycode == KEY_TAB or key.keycode == KEY_ESCAPE:
			main.bag.close()
		return
	if key.keycode == KEY_TAB:
		if not main.dialogue.is_open:
			main.bag.open()
		return
	# 1 to 9 pick a choice in the box that is open.
	if main.dialogue.is_open and key.keycode >= KEY_1 and key.keycode <= KEY_9:
		main.dialogue.choose(key.keycode - KEY_1)
		return
	match key.keycode:
		KEY_E:
			if main.dialogue.is_open:
				main.dialogue.close()
			elif main.bakery.near_line():
				main.bakery.join_line()
			elif Fishing.at_the_edge(main.state.player, main.city_map, main.player.position):
				main.fishing.open()
			elif main.nearby != null and is_instance_valid(main.nearby):
				main.conversations.talk(main.nearby)
			elif main.city_map.on_bank(main.player.position):
				main.fishing.open()
		KEY_ESCAPE:
			if main.dialogue.is_open:
				main.dialogue.close()
			else:
				main.menus.open_game_menu()
		KEY_L:
			if not main.dialogue.is_open:
				main.senate.open()
		KEY_I:
			Person.show_info = not Person.show_info
		KEY_R:
			if not main.dialogue.is_open:
				main.menus.open_rest_menu()
		KEY_T:
			if not main.dialogue.is_open and main.bakery.can_steal():
				main.bakery.steal()
		KEY_F:
			if not main.dialogue.is_open:
				main.eat_carried_loaf()


func move_player(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	var running := dir != Vector2.ZERO and Input.is_key_pressed(KEY_SHIFT)
	main.town.player_work.running = running
	if dir == Vector2.ZERO:
		return
	var speed := float(Content.settings["player_walk_speed"])
	if running:
		speed = float(Content.settings["player_run_speed"])
	var step := dir.normalized() * speed * delta
	# Try each direction separately so the player slides along walls.
	var px := main.player.position + Vector2(step.x, 0.0)
	if not main.city_map.is_blocked(px):
		main.player.position = px
	var py := main.player.position + Vector2(0.0, step.y)
	if not main.city_map.is_blocked(py):
		main.player.position = py
