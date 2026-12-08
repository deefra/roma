class_name FishingView
extends Control
## Fishing on screen: the river, the float, and the two bars of the tug of war.
## E (or Space, or the mouse) strikes and pulls; Esc stops. The rules are in
## systems/fishing.gd and fishing_cast.gd. Each cast takes some of the day.

var main: Main
var rng := RandomNumberGenerator.new()
## The cast in the water, or null.
var cast: FishingCast = null

var _scene: Scene
var _title: Label
var _words: Label
var _keys: Label
var _mouse_down := false


## The picture: water, line and float, and the bars while a fish is on.
class Scene:
	extends Control
	var view: FishingView
	var time := 0.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color("#4f86a8"))
		draw_rect(Rect2(0, h * 0.55, w, h * 0.45), Color("#44769a"))
		for k in 14:
			var x := fposmod(k * 47.0 + time * 9.0, w - 24.0)
			var y := 12.0 + fposmod(k * 29.0, h - 40.0)
			draw_line(Vector2(x, y), Vector2(x + 20, y), Color(1, 1, 1, 0.10 + 0.12 * absf(sin(time + k))), 1.5)
		draw_rect(Rect2(0, h - 16, w, 16), Color("#9a8d76"))
		for k in int(w / 34.0) + 1:
			draw_line(Vector2(k * 34.0, h - 16), Vector2(k * 34.0, h), Color(0, 0, 0, 0.25), 1.0)

		var cast: FishingCast = view.cast
		if cast == null:
			return
		var at := Vector2(w * 0.5, h * 0.42)
		var out := cast.phase == "done"
		match cast.phase:
			"waiting":
				at.y += sin(time * 2.4) * 2.0
			"bite":
				at += Vector2(sin(time * 40.0) * 2.5, 9.0)
			"fight":
				# Nearer the bank the closer it is to landing.
				at = Vector2(w * 0.5 + sin(time * (13.0 if cast.surging() else 5.0)) * (34.0 if cast.surging() else 14.0), lerpf(h * 0.22, h - 30.0, cast.progress))
		if out:
			return
		draw_line(Vector2(w * 0.16, h), at, Color(0.92, 0.88, 0.75, 0.9), 1.2, true)
		var ring := fposmod(time * (1.6 if cast.phase != "waiting" else 0.5), 1.0)
		draw_arc(at + Vector2(0, 5), 6.0 + ring * 22.0, 0.0, TAU, 24, Color(1, 1, 1, 0.45 * (1.0 - ring)), 1.2)
		if cast.phase == "fight":
			var dir := signf(cos(time * 5.0))
			var shade := Color(0.05, 0.12, 0.18, 0.55)
			var big := 1.6 if int(cast.hooked["fish"]) > 1 else 1.0
			draw_colored_polygon(PackedVector2Array([at + Vector2(14 * dir, 8) * big, at + Vector2(0, 3) * big, at + Vector2(-12 * dir, 8) * big, at + Vector2(0, 13) * big]), shade)
			draw_colored_polygon(PackedVector2Array([at + Vector2(-11 * dir, 8) * big, at + Vector2(-19 * dir, 3) * big, at + Vector2(-19 * dir, 13) * big]), shade)
		else:
			draw_circle(at, 6.0, Color("#e8dcc0"))
			draw_circle(at + Vector2(0, -3), 4.0, RomaStyle.TERRACOTTA)
		if cast.phase == "bite":
			draw_string(RomaStyle.bold(), at + Vector2(-5, -18), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, RomaStyle.GOLD)
		if cast.phase == "fight":
			_bar(Vector2(12, 14), Content.say("fishing.landed_bar"), cast.progress, RomaStyle.GREEN)
			_bar(Vector2(12, 36), Content.say("fishing.strain_bar"), cast.strain, RomaStyle.RED if cast.strain > 0.7 else RomaStyle.AMBER)

	func _bar(at: Vector2, label: String, full: float, colour: Color) -> void:
		var box := Rect2(at, Vector2(190, 17))
		draw_rect(box, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(at, Vector2(box.size.x * clampf(full, 0.0, 1.0), box.size.y)), colour)
		draw_rect(box, RomaStyle.BRONZE, false, 1.0)
		draw_string(RomaStyle.serif(), at + Vector2(6, 13), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = RomaStyle.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var panel := Hud.Card.new()
	panel.add_theme_stylebox_override("panel", RomaStyle.panel_box(16.0))
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -14.0
	panel.offset_top = -14.0
	panel.gui_input.connect(_on_panel_input)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	_title = RomaStyle.label(20, RomaStyle.GOLD, RomaStyle.bold())
	box.add_child(_title)
	_scene = Scene.new()
	_scene.view = self
	_scene.custom_minimum_size = Vector2(520, 170)
	_scene.clip_contents = true
	_scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_scene)
	_words = RomaStyle.label(16)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.custom_minimum_size = Vector2(520, 44)
	box.add_child(_words)
	_keys = RomaStyle.label(13, RomaStyle.FADED)
	box.add_child(_keys)


## Starts fishing here, with a first cast. Says why not if it can't be done.
func open() -> void:
	var why := Fishing.blocked(main.state.player)
	if why != "":
		main.hud.toast(Content.say("fishing." + why), 3.5)
		return
	visible = true
	_throw()


## Stops. A bait already on the hook is gone.
func close() -> void:
	visible = false
	cast = null
	_mouse_down = false


## E pressed: strike, or cast again once the last one is over.
func press() -> void:
	if cast == null or cast.phase == "done":
		_throw()
		return
	cast.press()
	if cast.phase == "done":
		_finish()
	else:
		_show_words()


func _throw() -> void:
	var thrown := Fishing.cast(main.state, rng)
	if thrown == null:
		_words.text = Content.say("fishing." + Fishing.blocked(main.state.player))
		return
	cast = thrown
	_show_words()


func _show_words() -> void:
	_title.text = Content.say("fishing.title", {"bait": Inventory.count(main.state.player, Fishing.BAIT), "fish": Inventory.count(main.state.player, Fishing.FISH)})
	_words.text = Content.say("fishing.phase_" + cast.phase)
	_keys.text = Content.say("fishing.keys_" + ("done" if cast.phase == "done" else ("fight" if cast.phase == "fight" else "wait")))


## The cast is over: keep what was caught, and the time it took passes.
func _finish() -> void:
	var done := cast
	var kept := Fishing.keep(main.state.player, done)
	_show_words()
	if done.outcome != "landed":
		_words.text = Content.say("fishing." + done.outcome)
	elif int(done.hooked["fish"]) == 0:
		_words.text = Content.say("fishing.caught_junk", {"what": done.hooked["name"]})
	elif kept < int(done.hooked["fish"]):
		_words.text = Content.say("fishing.caught_full", {"what": done.hooked["name"]})
	else:
		_words.text = Content.say("fishing.caught", {"what": done.hooked["name"]})
	var seconds_per_minute := float(Content.settings["day_length_seconds"]) / GameClock.MINUTES_PER_DAY
	main.time_flow.simulate(float(Content.fishing["minutes_per_cast"]) * seconds_per_minute)


func _on_panel_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	_mouse_down = click.pressed
	if click.pressed:
		press()


func _process(delta: float) -> void:
	if not visible or cast == null:
		return
	_scene.time += delta
	_scene.queue_redraw()
	if cast.phase == "done":
		return
	var before := cast.phase
	var holding := _mouse_down or Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_SPACE)
	cast.update(delta, holding)
	if cast.phase == "done":
		_finish()
	elif cast.phase != before:
		_show_words()
