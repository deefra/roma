class_name BasicActivities
extends ActivityHandler
## The plain activities: staying at home, wandering to a place, and buying
## bread at the counter (data/schedules.json: home, wander, buy_bread).


func start(p: Person, act: Activity) -> void:
	var c := p.record
	var map := town.map
	match act.do:
		"home":
			if p.inside == c.home:
				return
			p.travel_to(map.door_of(c.home), func() -> void: p.go_inside(c.home))
		"wander":
			p.travel_to(map.spot_at(act.place), func() -> void: p.anchor_here(50.0))
		"buy_bread":
			if not town.bread.needs_bread(c) and not act.forced:
				if p.inside == "":
					p.anchor_here(20.0)
				return
			# Walk to the end of the bread line, then join it.
			var bread := town.bread
			p.travel_to(bread.queue_slot(bread.queue.size()), func() -> void: bread.join_queue(p))
