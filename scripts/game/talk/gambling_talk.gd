class_name GamblingTalk
extends TalkProvider
## Joining the knucklebones at the corner, and the game itself, shown in the
## conversation box (GAME_DESIGN.md 8.6). The rules are systems/knucklebones.gd,
## who sits where is world/gaming_corner.gd.

var _view: KnucklebonesView = null
## The round being shown: lines said before the throws, the steps still being
## revealed, how many are shown, and the player's purse as shown so far.
var _before: PackedStringArray = []
var _steps: Array = []
var _revealed := 0
var _purse := 0


func contribute(npc: Person, options: Array) -> String:
	if main.town.corner.arrived(npc.record.id) and not main.town.player_work.active and main.state.player.standing <= int(Content.gambling["max_standing"]):
		options.append({"label": Content.say("bones.ask"), "call": offer.bind(npc)})
	return ""


## The table the player sits at, or null.
func table() -> Knucklebones:
	return main.town.corner.table if main.town != null else null


## They say no, or they ask what to play for.
func offer(npc: Person) -> void:
	var state := main.state
	var who := npc.record
	var stakes := main.town.corner.stakes_with(who.id)
	var refusal := ""
	if Memory.opinion_of_player(state, who) < 0:
		refusal = "bones.refuse_dislike"
	elif state.player.money < int(Content.gambling["stakes"][0]) * int(Content.gambling["player_min_stakes"]):
		refusal = "bones.refuse_you_poor"
	elif stakes.is_empty():
		refusal = "bones.refuse_poor"
	if refusal != "":
		main.dialogue.open(who.name, Content.say(refusal), [])
		return
	var options: Array = []
	for stake in stakes:
		options.append({"label": Content.say("bones.play_for", {"stake": Money.text(stake)}), "call": sit_down.bind(npc, stake)})
	main.dialogue.open(who.name, Content.say("bones.invite"), options)


func sit_down(npc: Person, stake: int) -> void:
	var corner := main.town.corner
	if main.is_skipping() or not corner.arrived(npc.record.id) or not corner.stakes_with(npc.record.id).has(stake):
		return
	corner.sit_down(npc.record.id, stake)
	_show([], {}, false)


## One round: a few minutes pass, people may come and go, and everyone throws.
func throw_round() -> void:
	var game := table()
	if game == null or revealing() or game.is_over() or not game.is_seated(main.state.player):
		return
	var minutes_per_second := GameClock.MINUTES_PER_DAY / float(Content.settings["day_length_seconds"])
	main.time_flow.simulate(float(Content.gambling["minutes_per_round"]) / minutes_per_second)
	var changes := main.town.corner.change_seats()
	_show(game.play_round(), changes, true)


func _show(happened: Array, changes: Dictionary, rolling: bool) -> void:
	var game := table()
	var me := main.state.player
	_before = []
	for c: Character in changes.get("left", []):
		_before.append(Content.say("bones.left", {"who": c.name}))
	for c: Character in changes.get("joined", []):
		_before.append(Content.say("bones.joined", {"who": c.name}))
	if not rolling:
		_before.append(Content.say("bones.rules", {"stake": Money.text(game.stake)}))

	var shown: Array = game.players.duplicate()
	for entry: Dictionary in happened:
		if not shown.has(entry["who"]):
			shown.append(entry["who"])  # threw this round, and is now out
	var rows: Array = []
	for c: Character in shown:
		rows.append(Content.say("bones.you") if c == me else c.name)

	# What to reveal, one step at a time, and what is known before any of it.
	var steps: Array = []
	var pool := game.pool
	_purse = me.money
	for entry: Dictionary in happened:
		var line := "" if entry["tie"] else _line(entry)
		steps.append({"row": shown.find(entry["who"]), "bones": entry["bones"], "pool": entry["pool"], "line": line,
			"mine": entry["won"] - entry["paid"] if entry["who"] == me else 0})
		_purse -= steps.back()["mine"]
	if not happened.is_empty():
		var first: Dictionary = happened[0]
		pool = first["pool"] - first["paid"] + first["won"]
	if happened.any(func(e: Dictionary) -> bool: return e["tie"]):
		steps.back()["line"] = Content.say("bones.tie")
	_steps = steps
	_revealed = 0

	_view = KnucklebonesView.new()
	main.dialogue.open(Content.say("bones.title"), "", [], Content.say("bones.get_up"), finish)
	main.dialogue.set_picture(_view)
	_view.landed.connect(_on_landed)
	_view.finished.connect(_offer_next)
	_view.show_table(rows, steps, pool, game.stake)
	if _view.busy():
		_write()
		main.dialogue.set_choices([{"label": Content.say("bones.throw"), "call": throw_round, "disabled": true}], Content.say("bones.get_up"))
	else:
		_offer_next()


## One player's throw has settled.
func _on_landed(i: int) -> void:
	_purse += _steps[i]["mine"]
	_revealed = i + 1
	_write()


## The text so far. Lines still to come are left blank, so the box does not
## jump about as they appear.
func _write() -> void:
	var lines: PackedStringArray = _before.duplicate()
	for i in _steps.size():
		if i < _revealed:
			if _steps[i]["line"] != "":
				lines.append(_steps[i]["line"])
		else:
			lines.append(Content.say("bones.skip_hint") if i == _revealed else " ")
	lines.append(Content.say("bones.purse", {"money": Money.text(_purse)}))
	main.dialogue.set_body("\n".join(lines))


## Everything has been shown: the player may throw again or get up.
func _offer_next() -> void:
	var game := table()
	if game == null:
		return
	var me := main.state.player
	_revealed = _steps.size()
	var options: Array = []
	var leave := Content.say("bones.get_up")
	if game.is_seated(me) and not game.is_over():
		options.append({"label": Content.say("bones.throw"), "call": throw_round})
		if game.pool > 0:
			leave = Content.say("bones.get_up_leaving", {"pool": Money.text(game.pool)})
	elif game.is_seated(me):
		_steps.append({"line": Content.say("bones.alone"), "mine": 0})
		_revealed = _steps.size()
	_write()
	main.dialogue.set_choices(options, leave)


## True while a round is still being shown.
func revealing() -> bool:
	return is_instance_valid(_view) and main.dialogue.picture() == _view and _view.busy()


## Shows the rest of the round at once.
func hurry() -> void:
	if revealing():
		_view.hurry()


func _line(entry: Dictionary) -> String:
	var mine: bool = entry["who"] == main.state.player
	var values := {"who": entry["who"].name, "paid": Money.text(entry["paid"]), "won": Money.text(entry["won"])}
	var key := "nothing"
	if entry["last"]:
		key = "last"
	elif entry["takes"]:
		key = "takes"
	elif entry["venus"]:
		key = "venus"
	elif entry["out"]:
		key = "out"
	elif entry["paid"] > 0:
		key = "pays"
	return Content.say("bones.%s_%s" % [key, "you" if mine else "they"], values)


## The box was closed: the player gets up.
func finish() -> void:
	if table() != null:
		main.town.corner.leave_table()
