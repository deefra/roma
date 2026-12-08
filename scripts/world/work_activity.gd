class_name WorkActivity
extends ActivityHandler
## Work (data/jobs.json): who is taken on today, what work looks like by the
## job's style, a man minding another's business, and who is at their post.

## What work looks like, by the job's style (data/jobs.json):
## indoors - mostly inside the workplace, stepping out now and then;
## stall - behind a market stall, sometimes fetching goods from the store;
## carry - carrying loads to other buildings and walking back for more.


func start(p: Person, act: Activity) -> void:
	var c := p.record
	var job: Dictionary = Content.jobs.get(c.job, {})
	var chance := float(job.get("hire_chance", 1.0))
	act.hired = act.forced or act.hired or Employment.offered(town.state, c.id, chance, float(job.get("lean_hire_chance", chance)))
	if not act.hired:
		# No work today: hang about the Forum hoping for something.
		p.travel_to(town.map.spot_at(Content.place_for("public_square")), func() -> void: p.anchor_here(50.0))
		return
	p.travel_to(work_spot(c), func() -> void: p.anchor_here(float(job.get("work_wander", 15.0))))


## A finished working day is paid.
func finish(p: Person, act: Activity) -> void:
	if act.hired:
		var wage := int(Content.jobs.get(p.record.job, {}).get("wage", 0))
		# From the employer's purse if there is one, otherwise from outside.
		var employer: Character = town.state.npcs.get(Content.find_person(p.record.id).get("employer", ""))
		if employer != null:
			wage = mini(wage, employer.money)
			employer.money -= wage
		p.record.money += wage
		Journal.money(town.state, employer, p.record, wage, "a day's wage")
		p.carrying = false


func allows_chat(act: Activity) -> bool:
	return not act.hired


func update(p: Person, act: Activity) -> void:
	if _cover_post(p, act):
		return
	if not act.hired or p.is_travelling() or town.bread.queue.has(p) or act.returning and town.bread.return_to_oven(p, act):
		return
	var state := town.state
	if state.clock.minutes < act.toggle_at:
		return
	var map := town.map
	var job: Dictionary = Content.jobs.get(p.record.job, {})
	var now := state.clock.minutes
	var wander := float(job.get("work_wander", 10.0))
	match job.get("style", "stand"):
		"indoors":
			# Long spells inside, short breaks outside.
			if randf() < float(job.get("indoor_share", 0.5)):
				p.go_inside(p.record.workplace)
				act.toggle_at = now + randf_range(30.0, 90.0)
			else:
				if p.inside != "":
					p.come_out()
					p.anchor_here(wander)
				act.toggle_at = now + randf_range(10.0, 25.0)
		"stall":
			var store: String = job["store"]
			if p.inside == store:
				# Back to the stall with fresh goods.
				p.come_out()
				p.travel_to(work_spot(p.record), func() -> void: p.anchor_here(wander))
				act.toggle_at = now + randf_range(30.0, 90.0)
			elif randf() < float(job.get("indoor_share", 0.15)):
				p.travel_to(map.door_of(store), func() -> void:
					p.go_inside(store)
					act.toggle_at = state.clock.minutes + randf_range(5.0, 15.0))
			else:
				act.toggle_at = now + randf_range(30.0, 90.0)
		"carry":
			carry_step(p, act, job, work_spot(p.record))


## Where someone stands to work: behind their stall, or near their workplace.
func work_spot(c: Character) -> Vector2:
	if town.map.has_stall(c.workplace):
		return town.map.stall_spot(c.workplace)
	return town.map.spot_at(c.workplace, 18.0)


## A man minding someone's business (people.json, stand_in) takes the owner's
## post while the owner is away from it, and goes back to his own work when the
## owner returns. Returns true while he is covering (or has just changed over),
## so the rest of his work waits.
func _cover_post(p: Person, act: Activity) -> bool:
	var master: Character = town.state.npcs.get(Content.stands_in_for(p.record.id))
	if master == null or not act.hired:
		return false
	var covering: bool = act.covering
	var away := owner_away(master.id)
	if away and not covering:
		act.covering = true
		act.post = work_spot(master)
		p.carrying = false
		p.travel_to(act.post, func() -> void: p.anchor_here(float(Content.jobs.get(master.job, {}).get("work_wander", 10.0))))
		return true
	if not away and covering:
		act.covering = false
		p.travel_to(work_spot(p.record), func() -> void: p.anchor_here(float(Content.jobs.get(p.record.job, {}).get("work_wander", 10.0))))
		act.toggle_at = town.state.clock.minutes + 30.0
		return true
	if covering and not p.is_travelling() and not act.errand and not town.bread.queue.has(p) and p.position.distance_to(act.post) > 40.0:
		p.travel_to(act.post, func() -> void: p.anchor_here(10.0))  # back to the post after an errand
	return covering


## One step of carrying work: load up and take the load to one of the job's
## destinations, then walk back to `post` for the next. Used by the town's
## porters and labourers, and by the player's character when the work happens
## by itself (world/player_work.gd).
func carry_step(p: Person, act: Activity, job: Dictionary, post: Vector2) -> void:
	var state := town.state
	var map := town.map
	var targets: Array = job["carry_to"]
	if not act.away:
		# Loaded up at the workplace: take it somewhere.
		var dest: String = targets.pick_random()
		p.carrying = true
		act.away = true
		p.travel_to(map.door_of(dest), func() -> void:
			p.carrying = false
			p.anchor_here(6.0)
			act.toggle_at = state.clock.minutes + randf_range(3.0, 8.0))  # unloading
	else:
		# Delivered: walk back for the next load.
		act.away = false
		p.travel_to(post, func() -> void:
			p.anchor_here(float(job.get("work_wander", 10.0)))
			act.toggle_at = state.clock.minutes + randf_range(5.0, 20.0))  # loading


# ---------------------------------------------------------------------------
# Who is at their post
# ---------------------------------------------------------------------------

## True if this person is at their post: on shift (and taken on today), not
## on a bread errand or in the bread line, and not still walking there.
func at_post(id: String) -> bool:
	var node: Person = town.npcs.get(id)
	if node == null or town.activity_of(id) != "work" or not town.activity(id).hired:
		return false
	return node.inside == "" and not node.is_travelling() and not town.activity(id).errand and not town.bread.queue.has(node)


## True if the owner of a business is away from it during his working hours:
## not on shift, not taken on, on a bread errand, in the bread line, indoors or
## still walking to it. His stand-in covers the post meanwhile, and goes back to
## his own stall only once the owner has arrived.
func owner_away(id: String) -> bool:
	var node: Person = town.npcs.get(id)
	if node == null or town.activity_of(id) != "work" or not town.activity(id).hired:
		return true
	return node.inside != "" or node.is_travelling() or town.activity(id).errand or town.bread.queue.has(node)


## Who this person can hire the player for: themselves if they are a
## merchant at their post, or the merchant whose business they mind while he
## is away from it and they are at theirs (people.json, stand_in). Null if nobody.
func hires_for(who: Character) -> Character:
	if who.role == "merchant":
		return who if at_post(who.id) else null
	var master: Character = town.state.npcs.get(Content.stands_in_for(who.id))
	if master == null or master.role != "merchant":
		return null
	# Only while he is really minding the post, not back at his own stall.
	return master if at_post(who.id) and town.activity(who.id).covering and not at_post(master.id) else null
