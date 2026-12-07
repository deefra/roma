class_name WorldSpawner
extends RefCounted
## Puts people on the map: the named people with their attendants, and the
## beggars, whose number follows the price of bread (data/crowds.json).
## Part of main.gd.

var main: Main
## The beggars on the map now.
var beggars: Array[Person] = []


func _init(game: Main) -> void:
	main = game


func spawn(who: Character, pos: Vector2, wander: float = 0.0) -> Person:
	var p := Person.new()
	p.setup(who, pos, main.city_map, wander)
	main.people_layer.add_child(p)
	return p


func spawn_npcs(positions: Dictionary) -> void:
	for entry: Dictionary in Content.people:
		var id: String = entry["id"]
		if not main.state.npcs.has(id):
			continue
		var pos := main.city_map.door_of(entry["home"])
		if entry.has("position"):
			pos = Content.to_vec2(entry["position"])
		if positions.has(id):
			pos = Content.to_vec2(positions[id])
		var p := spawn(main.state.npcs[id], pos)
		p.speed = float(Content.settings["npc_walk_speed"])
		main.npc_nodes[id] = p
		if entry.get("attendants", false):
			add_attendants(p)


func add_attendants(noble: Person) -> void:
	var g: Dictionary = Content.crowds["attendant"]
	for offset: Array in g["offsets"]:
		var who := Character.extra(String(g["name"]).replace("{name}", noble.record.name), "attendant", int(g["standing"]), g["tunic"])
		var attendant := spawn(who, noble.position + Content.to_vec2(offset))
		attendant.is_attendant = true
		attendant.start_following(noble, Content.to_vec2(offset))
		attendant.queue_redraw()
		noble.attendants.append(attendant)


## Beggars grow in number as bread gets expensive (data/crowds.json). Angry
## crowds are the district's own hungry people (world/protests.gd).
func refresh_crowds() -> void:
	var b: Dictionary = Content.crowds["beggar"]
	var normal_price := int(Content.goods["bread"]["normal_price"])
	var want_beggars := clampi(int(b["min"]) + int((main.state.bread().price - normal_price) / float(b["price_step"])), int(b["min"]), int(b["max"]))
	_resize_crowd(beggars, want_beggars, b, "beggar", false)


func _resize_crowd(crowd: Array[Person], wanted: int, template: Dictionary, role: String, angry: bool) -> void:
	while crowd.size() > wanted:
		var old: Person = crowd.pop_back()
		if is_instance_valid(old):
			old.queue_free()
	var area := Content.to_rect(template["area"])
	while crowd.size() < wanted:
		var pos := area.position + Vector2(randf() * area.size.x, randf() * area.size.y)
		var who := Character.extra(template["name"], role, int(template["standing"]), template["tunic"])
		var p := spawn(who, pos, float(template["wander"]))
		p.angry = angry
		p.queue_redraw()
		crowd.append(p)
