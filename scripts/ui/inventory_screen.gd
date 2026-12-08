class_name InventoryScreen
extends Control
## The bag (Tab): a card for each thing carried, with its picture, how many, and
## what can be done with it. Time stands still while it is open. The rules are
## in systems/inventory.gd.

const COLUMNS := 4
const CARD := Vector2(172, 196)

## Gives the player's record while a game is on.
var who := Callable()

var _grid: GridContainer
var _scroll: ScrollContainer
var _money: Label
var _hunger: Label
var _empty: Label
var _note: Label


## The picture on a card, drawn at twice the size of the small icons.
class Picture:
	extends Control
	var _kind: String

	func _init(kind: String) -> void:
		_kind = kind
		custom_minimum_size = Vector2(0, 48)

	func _draw() -> void:
		draw_circle(Vector2(size.x * 0.5, 24), 23.0, Color(0, 0, 0, 0.28))
		draw_set_transform(Vector2(size.x * 0.5, 24), 0.0, Vector2(2.2, 2.2))
		RomaStyle.icon(self, _kind, Vector2.ZERO)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = RomaStyle.theme()
	visible = false

	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := Hud.Card.new()
	panel.add_theme_stylebox_override("panel", RomaStyle.panel_box(20.0))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	box.add_child(top)
	var title := RomaStyle.label(24, RomaStyle.GOLD, RomaStyle.bold())
	title.text = Content.say("bag.title")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_hunger = RomaStyle.label(15, RomaStyle.FADED)
	top.add_child(_hunger)
	_money = RomaStyle.label(17)
	top.add_child(_money)
	box.add_child(HSeparator.new())

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(COLUMNS * (CARD.x + 10.0) + 6.0, CARD.y * 2.0 + 12.0)
	box.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_scroll.add_child(_grid)
	_empty = RomaStyle.label(15, RomaStyle.FADED)
	_empty.text = Content.say("bag.empty")
	box.add_child(_empty)

	_note = RomaStyle.label(13, RomaStyle.FADED)
	_note.text = Content.say("bag.close")
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_note)


func open() -> void:
	visible = true
	refresh()


func close() -> void:
	visible = false


## Fills the cards from what is carried now.
func refresh() -> void:
	var c: Character = who.call() if who.is_valid() else null
	if c == null:
		return
	_money.text = Money.text(c.money)
	_hunger.text = Content.say("hud.hunger", {"hunger": int(c.hunger)})
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	var held := Inventory.entries(c)
	for entry in held:
		_grid.add_child(_card(c, entry))
	_empty.visible = held.is_empty()
	_scroll.visible = not held.is_empty()
	_scroll.custom_minimum_size.y = CARD.y * clampi(ceili(held.size() / float(COLUMNS)), 1, 2) + 12.0


func _card(c: Character, entry: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD
	card.add_theme_stylebox_override("panel", RomaStyle.box(RomaStyle.WOOD_LIGHT, Color(RomaStyle.BRONZE, 0.8), 1, 8.0, 4))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	card.add_child(column)
	column.add_child(Picture.new(entry["icon"]))
	var name_label := RomaStyle.label(16, RomaStyle.GOLD, RomaStyle.bold())
	name_label.text = entry["name"]
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(name_label)
	var amount := RomaStyle.label(13)
	amount.text = str(entry["count"]) if int(entry["limit"]) <= 0 else "%d / %d" % [entry["count"], entry["limit"]]
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(amount)
	var words := RomaStyle.label(12, RomaStyle.FADED)
	words.text = entry["description"]
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size = Vector2(CARD.x - 18.0, 0)
	words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(words)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(buttons)
	var key: String = entry["key"]
	if entry["can_eat"]:
		buttons.add_child(_button(Content.say("bag.eat"), func() -> void: Inventory.eat(c, key)))
	if entry["can_drop"]:
		buttons.add_child(_button(Content.say("bag.drop"), func() -> void: Inventory.drop(c, key)))
	return card


func _button(text: String, act: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(func() -> void:
		act.call()
		# The card with this button is rebuilt, so not while it is still pressing.
		refresh.call_deferred())
	return b
