class_name DevScreen
extends Window
## The developer's ledger screen: what every business, store and stall holds,
## what every person has, and a log of purchases and events (core/journal.gd).
## Opened with F1 or from the dev tools panel, in a window of its own, so the
## game can be watched beside it. Time keeps running.

const PAGES: Array[String] = ["Stores", "People and money", "Log"]
const KINDS: Array[String] = ["Everything", "Money", "Goods", "Events"]
## The most log lines shown at once.
const LINES := 400
## How much everything in the window is enlarged: the start value, the limits,
## one step of the buttons, and where the choice is remembered.
const SCALE := 1.5
const SCALE_MIN := 1.0
const SCALE_MAX := 3.0
const SCALE_STEP := 0.25
const SETTINGS_FILE := "user://dev_screen.cfg"

var _main: Main
var _page := 0
var _text: RichTextLabel
var _filters: HBoxContainer
var _kind: OptionButton
var _who: OptionButton
## The journal keys behind the "who" list, in the same order.
var _who_keys: Array[String] = []
var _since := 0.0
## Whether the window has been given its first place on the desktop.
var _placed := false


func _init(main: Main) -> void:
	_main = main
	title = "ROMA ledger"
	size = Vector2i(1200, 820)
	min_size = Vector2i(480, 300)
	visible = false


func _ready() -> void:
	var saved := ConfigFile.new()
	saved.load(SETTINGS_FILE)  # keeps the start value if there is no file yet
	content_scale_factor = clampf(float(saved.get_value("window", "scale", SCALE)), SCALE_MIN, SCALE_MAX)
	close_requested.connect(func() -> void: visible = false)
	window_input.connect(_on_key)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.08, 0.07, 0.06)
	back.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", back)

	var box := VBoxContainer.new()
	panel.add_child(box)
	var bar := HBoxContainer.new()
	box.add_child(bar)
	for i in PAGES.size():
		bar.add_child(_button(PAGES[i], show_page.bind(i)))
	bar.add_child(_button("Smaller text", change_scale.bind(-SCALE_STEP)))
	bar.add_child(_button("Larger text", change_scale.bind(SCALE_STEP)))
	bar.add_child(_button("Close (F1)", func() -> void: visible = false))

	_filters = HBoxContainer.new()
	box.add_child(_filters)
	_kind = _list(KINDS)
	_who = _list([])

	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_size_override("normal_font_size", 13)
	_text.add_theme_font_size_override("bold_font_size", 13)
	box.add_child(_text)


## Makes everything in the window larger or smaller, and remembers it.
func change_scale(by: float) -> void:
	content_scale_factor = clampf(content_scale_factor + by, SCALE_MIN, SCALE_MAX)
	var saved := ConfigFile.new()
	saved.set_value("window", "scale", content_scale_factor)
	saved.save(SETTINGS_FILE)


func toggle() -> void:
	visible = not visible
	if visible:
		_place()
		show_page(_page)


## The first time: on a second monitor if there is one, otherwise against the
## right edge of the screen the game is on. After that it stays where it was put.
func _place() -> void:
	if _placed or is_embedded():
		return
	_placed = true
	var game_screen := get_tree().root.current_screen
	var screen := game_screen
	for i in DisplayServer.get_screen_count():
		if i != game_screen:
			screen = i
			break
	var room := DisplayServer.screen_get_usable_rect(screen)
	size = Vector2i(mini(size.x, room.size.x), mini(size.y, room.size.y - 40))
	position = Vector2i(room.end.x - size.x, room.position.y + 40)


## F1 and Esc close it when it is the window being typed in.
func _on_key(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and (key.keycode == KEY_F1 or key.keycode == KEY_ESCAPE):
		visible = false


func show_page(page: int) -> void:
	_page = page
	_filters.visible = page == 2
	if page == 2:
		_fill_who()
	refresh()
	_text.get_v_scroll_bar().value = 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	if _main.state == null:
		visible = false
		return
	_since += delta
	if _since >= 0.5:
		refresh()


## Writes the page again, keeping the reader's place.
func refresh() -> void:
	_since = 0.0
	var state := _main.state
	if state == null:
		return
	var text: String
	match _page:
		0:
			text = _stores(state)
		1:
			text = _people(state)
		_:
			text = _log(state)
	if text == _text.text:
		return
	var place := _text.get_v_scroll_bar().value
	_text.text = text
	_text.get_v_scroll_bar().set_deferred("value", place)


func page_text() -> String:
	return _text.text


func _stores(state: GameState) -> String:
	var rows: Array = [["Business", "Keeper", "Good", "Price", "On hand", "Notes"]]
	for b: BusinessState in state.businesses.values():
		var entry := Content.find_business(b.id)
		var keeper := Production.keeper_of(state, b)
		var who := keeper.name if keeper != null else "-"
		for good: String in b.goods:
			var info: Dictionary = Content.goods[good]
			var g := b.goods[good]
			if info.has("recipe"):
				var shelf: Array = []
				for input: String in info["recipe"]["needs"]:
					shelf.append("%s %.1f %s%s" % [Content.goods[input]["name"], float(b.inputs.get(input, 0.0)), Content.goods[input]["unit_plural"], " (%.1f on the way)" % Production.coming(b, input) if Production.coming(b, input) > 0.0 else ""])
				rows.append([entry["name"], who, info["name"], Money.text(g.price), "%d on sale, %d waiting indoors" % [g.stock, g.in_store], "made %d of %d planned; shelves: %s" % [g.made, g.wanted, ", ".join(shelf)]])
			else:
				rows.append([entry["name"], who, info["name"], Money.text(g.price), "%.1f %s" % [Shipments.stored(b, good), info["unit_plural"]], "%d at the quay; days to the next boat: %d" % [int(Shipments.afloat(b, good)), Shipments.days_to_boat(state, b, good)]])
	var stalls: Array = [["Stall", "Keeper", "Price", "Left", "Brought today", "Owner and till"]]
	for id in Market.traded():
		var g := state.goods[id]
		var keeper := Market.keeper_record(state, id)
		var owner_text := "you, till %s" % Money.text(Ownership.till(state, id)) if Ownership.owns(state, id) else "the keeper"
		stalls.append([Content.goods[id]["name"], keeper.name if keeper != null else "-", Money.text(g.price), str(g.stock), "%d of %d wanted" % [g.made, g.wanted], owner_text])
	var held: Array = []
	for good: String in state.player.carried:
		held.append("%d %s of %s" % [int(state.player.carried[good]), Content.goods[good]["unit_plural"], Content.goods[good]["name"]])
	return "[b]Businesses[/b]\n%s\n\n[b]Market stalls[/b]\n%s\n\n[b]You carry:[/b] %d loaves%s\n\nThe wholesaler's warehouse has no stock count yet: it never runs out." % [
		_table(rows), _table(stalls), state.player.loaves, "" if held.is_empty() else ", " + ", ".join(held)]


func _people(state: GameState) -> String:
	var rows: Array = [["Name", "Money", "Since midnight", "Rent owed", "Loaves", "Hunger", "Doing"]]
	var everyone: Array = [state.player]
	everyone.append_array(state.npcs.values())
	var total := 0
	for c: Character in everyone:
		var key := Journal.key_of(state, c)
		var change := "-"
		if state.money_at_dawn.has(key):
			var d: int = c.money - int(state.money_at_dawn[key])
			change = "0" if d == 0 else ("+" if d > 0 else "-") + Money.text(absi(d))
		total += c.money
		var doing := "" if c == state.player else _main.town.activity_of(c.id)
		var name_text := c.name + (" (enslaved)" if c.status == "enslaved" else "")
		rows.append([name_text, Money.text(c.money), change, "" if c.rent_owed == 0 else Money.text(c.rent_owed), str(c.loaves), str(int(c.hunger)) + ("" if c.mouths == 0 else " (home %d)" % int(c.family_hunger)), doing])
	return "%s\n\n[b]All purses together:[/b] %s\n%s\n%s" % [_table(rows), Money.text(total), _flows(state, state.clock.day_index(), "Today"), _flows(state, state.clock.day_index() - 1, "Yesterday")]


## What crossed the district's edge on a day, from the log.
func _flows(state: GameState, day: int, label: String) -> String:
	var came := 0
	var went := 0
	for e: Dictionary in state.journal:
		if int(e["day"]) == day and e["kind"] == "money":
			if e["from"] == Journal.OUTSIDE:
				came += int(e["amount"])
			if e["to"] == Journal.OUTSIDE:
				went += int(e["amount"])
	return "[b]%s:[/b] %s came into the district, %s left it" % [label, Money.text(came), Money.text(went)]


func _log(state: GameState) -> String:
	var kind: String = ["", "money", "goods", "event"][_kind.selected]
	var who := _who_keys[_who.selected] if _who.selected >= 0 else ""
	var lines: Array = []
	for i in range(state.journal.size() - 1, -1, -1):
		var e: Dictionary = state.journal[i]
		if (kind != "" and e["kind"] != kind) or (who != "" and e["from"] != who and e["to"] != who):
			continue
		@warning_ignore("integer_division")
		lines.append("Day %d  %02d:%02d   %s" % [int(e["day"]) + 1, int(e["minute"]) / 60, int(e["minute"]) % 60, e["text"]])
		if lines.size() >= LINES:
			break
	if lines.is_empty():
		return "Nothing recorded yet. The log starts when a game is started or loaded."
	return "\n".join(lines)


func _table(rows: Array) -> String:
	var out := "[table=%d]" % rows[0].size()
	for r in rows.size():
		for value: Variant in rows[r]:
			out += "[cell]%s    [/cell]" % ("[b]%s[/b]" % value if r == 0 else str(value))
	return out + "[/table]"


func _fill_who() -> void:
	var state := _main.state
	var chosen := _who_keys[_who.selected] if _who.selected >= 0 and _who.selected < _who_keys.size() else ""
	_who.clear()
	_who_keys = ["", "player"]
	_who_keys.append_array(state.npcs.keys())
	_who_keys.append(Journal.OUTSIDE)
	for key in _who_keys:
		_who.add_item("Anyone" if key == "" else Journal.name_of(state, key))
	_who.select(maxi(_who_keys.find(chosen), 0))


## A button that never takes keyboard focus, so WASD keeps working.
func _button(label: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


func _list(items: Array) -> OptionButton:
	var list := OptionButton.new()
	list.focus_mode = Control.FOCUS_NONE
	for item: String in items:
		list.add_item(item)
	list.item_selected.connect(func(_i: int) -> void: refresh())
	_filters.add_child(list)
	return list
