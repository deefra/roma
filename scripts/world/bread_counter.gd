class_name BreadCounter
extends RefCounted
## Bread in the district's daily life: households eating and running out,
## errands to fetch more, and the counter in front of the bakery with its
## line, its seller and the baker's deliveries (GAME_DESIGN.md 8.1).
## Part of TownLife. Prices and supply are worked out in systems/economy.gd.

var town: TownLife

## The bread line at the bakery counter, front first. May include the player.
var queue: Array[Person] = []
## The longest the bread line has been (for tests and dev tools).
var longest_queue := 0
## When the current front of the line got there (game minute).
var _front_since := 0.0
## When the front customer reached the counter (game minute), or -1.
var _front_ready := -1.0
## True while the baker is carrying a batch of bread to the counter.
var _delivering := false
## Who was selling at the counter last time server() looked.
var _server_id := ""


func _init(t: TownLife) -> void:
	town = t


# ---------------------------------------------------------------------------
# Households
# ---------------------------------------------------------------------------

func eat_if_hungry(c: Character) -> void:
	Household.eat_fresh(c)
	var at := float(Content.economy["bread"]["eat_when_hunger"])
	if c.loaves > 0 and c.hunger >= at:
		c.loaves -= 1
		Economy.eat_loaf(c)
	# Then the family at home, from the same bread: a loaf is shared between them.
	if c.mouths > 0 and c.loaves > 0 and c.family_hunger >= at:
		c.loaves -= 1
		c.family_hunger = maxf(0.0, c.family_hunger - float(Content.economy["bread"]["hunger_relief"]) / c.mouths)


## How many loaves a person keeps at home: for themselves and their family.
func loaves_wanted(c: Character) -> int:
	return Household.loaves_wanted(c)


func needs_bread(c: Character) -> bool:
	match c.shops:
		"self":
			return c.loaves < loaves_wanted(c)
		"household":
			for member in household(c):
				if member.loaves < loaves_wanted(member):
					return true
	return false


## Everyone a household shopper buys for: themselves, the people at home who
## don't shop for themselves, and anyone they own.
func household(shopper: Character) -> Array[Character]:
	var members: Array[Character] = [shopper]
	for id: String in town.npcs:
		var c: Character = town.npcs[id].record
		if c == shopper or c.shops != "none":
			continue
		if c.home == shopper.home or c.owner == shopper.id:
			members.append(c)
	return members


## True if this person, or anyone they shop for, has no bread at all.
func out_of_bread(c: Character) -> bool:
	var members: Array[Character] = [c]
	if c.shops == "household":
		members = household(c)
	for member in members:
		if member.loaves == 0:
			return true
	return false


## True if there is bread on the counter that this person could pay for.
func can_get_bread(c: Character) -> bool:
	var state := town.state
	var payer: Character = c
	if c.status == "enslaved" and state.npcs.has(c.owner):
		payer = state.npcs[c.owner]
	return state.bread().stock > 0 and is_open() and payer.money >= state.bread().price


## Between routine shopping times: someone with free time whose household
## has run out of bread goes to the counter, if there is bread on it, then
## goes back to what they were doing. Checked every 10 game minutes.
func maybe_fetch(p: Person, act: Activity) -> void:
	var state := town.state
	if act.protest or act.errand or state.clock.minutes < act.errand_next:
		return
	if not act.is_idle():
		return
	act.errand_next = state.clock.minutes + 10.0
	var c := p.record
	if c.shops == "none" or state.bread().stock <= 0 or not is_open() or not out_of_bread(c):
		return
	act.errand = true
	p.travel_to(queue_slot(queue.size()), func() -> void: join_queue(p))


# ---------------------------------------------------------------------------
# The counter and the line
# ---------------------------------------------------------------------------

## The stall id of the bread counter (economy.json, bread, counter).
func counter_id() -> String:
	return Content.economy["bread"]["counter"]


## Where the n-th person in the bread line stands (0 = front, at the counter).
func queue_slot(n: int) -> Vector2:
	return town.map.stall_queue_slot(counter_id(), n)


## Where the seller stands, behind the counter.
func counter_spot() -> Vector2:
	return town.map.stall_spot(counter_id())


## The person selling at the counter now (on shift and outside), or null.
## Asked many times a frame, so the last seller is tried first.
func server() -> Person:
	var last: Person = town.npcs.get(_server_id)
	if last != null and _is_selling(last):
		return last
	for id: String in town.npcs:
		var p: Person = town.npcs[id]
		if _is_selling(p):
			_server_id = id
			return p
	_server_id = ""
	return null


func _is_selling(p: Person) -> bool:
	var act := town.activity(p.record.id)
	return p.record.workplace == counter_id() and act.do == "work" and act.hired and p.inside == ""


## The counter is open while someone is selling there.
func is_open() -> bool:
	return server() != null


## Puts someone at the back of the bread line.
func join_queue(p: Person) -> void:
	if queue.has(p):
		return
	queue.append(p)
	longest_queue = maxi(longest_queue, queue.size())
	if queue.size() == 1:
		_front_since = town.state.clock.minutes
	_walk_to_slot(p, queue.size() - 1)


## Takes someone out of the bread line; everyone behind moves up.
func leave_queue(p: Person) -> void:
	var i := queue.find(p)
	if i < 0:
		return
	queue.remove_at(i)
	if i == 0:
		_front_since = town.state.clock.minutes
		_front_ready = -1.0
	for k in range(i, queue.size()):
		_walk_to_slot(queue[k], k)


## Place in line: 0 = front. -1 if not in line.
func place_in_queue(p: Person) -> int:
	return queue.find(p)


func _walk_to_slot(p: Person, n: int) -> void:
	if p.is_player:
		return  # The player walks themselves (see bakery_actions.gd).
	p.travel_to(queue_slot(n), func() -> void: p.anchor_here(0.0))


## Serves the front of the line, one customer every serve_minutes.
func serve() -> void:
	queue = queue.filter(func(p: Person) -> bool: return is_instance_valid(p) and not p.is_queued_for_deletion())
	if queue.is_empty() or not is_open():
		return
	if town.state.bread().stock <= 0:
		_send_line_home()
		return
	var bread: Dictionary = Content.economy["bread"]
	var now := town.state.clock.minutes
	var front: Person = queue[0]
	if front.is_player:
		# The player buys by talking to the seller. Dawdle too long and the
		# next customer is called.
		if now - _front_since > float(bread["front_wait_minutes"]):
			leave_queue(front)
			town.message.emit(Content.say("bread.next_called"))
		return
	if front.is_travelling() or front.position.distance_to(queue_slot(0)) > 4.0:
		# Waiting for them to step up. Someone who never arrives loses their place,
		# so the line can never jam.
		_front_ready = -1.0
		if now - _front_since > 30.0:
			leave_queue(front)
			_after_shopping(front, false)
		return
	if _front_ready < 0.0:
		_front_ready = now
	if now - _front_ready < float(bread["serve_minutes"]):
		return
	leave_queue(front)
	_buy_bread(front, town.activity(front.record.id).forced)
	_after_shopping(front, true)


## The counter is empty: everyone waiting goes home, to come back another time.
func _send_line_home() -> void:
	var lines: Dictionary = Content.dialogue["bread_line"]
	var hour := Economy.next_delivery_hour(town.state)
	for p in queue.duplicate():
		leave_queue(p)
		if p.is_player:
			if hour >= 0:
				town.message.emit(String(lines["empty_line"]).replace("{hour}", str(hour)))
			else:
				town.message.emit(String(lines["sold_out_today"]))
		else:
			_after_shopping(p, false)


## After shopping (or failing to): someone on a bread errand goes back to
## what they were doing (trying again later if they got nothing); anyone
## else carries their bread home.
func _after_shopping(p: Person, served: bool) -> void:
	var act := town.activity(p.record.id)
	if not act.errand:
		_take_bread_home(p)
		return
	act.errand = false
	if not served:
		act.errand_next = town.state.clock.minutes + float(Content.economy["bread"]["errand_retry_minutes"])
	if act.do == "work":
		p.travel_to(town.map.spot_at(Content.place_for("public_square")), func() -> void: p.anchor_here(50.0))
	else:
		town.routines.start(p, act)


## After shopping (or failing to), people carry the bread home.
func _take_bread_home(p: Person) -> void:
	var home := p.record.home
	p.travel_to(town.map.door_of(home), func() -> void: p.go_inside(home))


## at_least_one: buy a loaf even if nobody needs one (dev tools: everyone buys bread).
func _buy_bread(p: Person, at_least_one: bool = false) -> void:
	var state := town.state
	var c := p.record
	var members: Array[Character] = [c]
	if c.shops == "household":
		members = household(c)
	# An enslaved shopper spends their owner's money.
	var payer: Character = c
	if c.status == "enslaved" and state.npcs.has(c.owner):
		payer = state.npcs[c.owner]
	# Buy one loaf at a time for whoever has least, so a short supply is shared.
	var keep := int(Content.economy["bread"]["loaves_to_keep"])
	for r in keep:
		for member in members:
			while member.loaves < (r + 1) * (1 + member.mouths):
				if not Economy.sell_loaf(state, payer):
					if state.bread().stock < 1:
						var short := 0
						for other in members:
							short += maxi(0, loaves_wanted(other) - other.loaves)
						Orders.turned_away(state.bread(), payer.id, short)
					town.gossip.at_counter(c)
					return
				member.loaves += 1
				at_least_one = false
	if at_least_one and Economy.sell_loaf(state, payer):
		c.loaves += 1
	town.gossip.at_counter(c)


# ---------------------------------------------------------------------------
# The baker's deliveries
# ---------------------------------------------------------------------------

## When a delivery is due, the baker carries the batch out to the counter.
## Before the first one he keeps back what his own household needs. At the
## counter the seller tells him what has happened (gossip, including thefts).
func check_deliveries() -> void:
	var state := town.state
	var hour := Economy.next_delivery_hour(state)
	if hour < 0 or _delivering:
		return
	var now := state.clock.minute_of_day()
	if now < hour * 60.0:
		return
	var baker_c := Economy.baker_record(state)
	var baker: Person = town.npcs.get(baker_c.id if baker_c != null else "")
	var available := baker != null and town.activity_of(baker.record.id) == "work" and not baker.is_travelling()
	if not available:
		# Nobody to carry it (the baker is not at work): after two hours the
		# batch goes out anyway, so the town is never left without bread.
		if now >= hour * 60.0 + 120.0:
			Economy.put_on_counter(state, Economy.next_delivery_size(state))
			state.bread().deliveries_made += 1
		return
	if state.bread().deliveries_made == 0:
		_keep_household_bread(baker_c)
	_delivering = true
	var act := town.activity(baker.record.id)
	if baker.inside != "":
		baker.come_out()
		baker.position = town.map.door_of(baker.record.workplace)
	baker.carrying = true
	baker.travel_to(counter_spot() + Vector2(14, 0), func() -> void:
		baker.carrying = false
		Economy.put_on_counter(state, Economy.next_delivery_size(state))
		state.bread().deliveries_made += 1
		var seller := server()
		if seller != null:
			Memory.share(seller.record, baker.record, float(Content.society["gossip"]["delivery_chance"]))
		baker.anchor_here(0.0)
		# A few minutes at the counter, then back to the oven.
		act.toggle_at = state.clock.minutes + randf_range(4.0, 8.0)
		act.returning = true
		_delivering = false)


## After a delivery the baker lingers at the counter for a few minutes, then
## goes back in to the oven. Returns true while this is going on, so his
## usual work routine waits.
func return_to_oven(p: Person, act: Activity) -> bool:
	var clock := town.state.clock
	if clock.minutes < act.toggle_at:
		return true
	act.returning = false
	var bakery := p.record.workplace
	p.travel_to(town.map.door_of(bakery), func() -> void: p.go_inside(bakery))
	act.toggle_at = clock.minutes + randf_range(40.0, 90.0)
	return true


## The baker's own household takes its bread before any goes on sale.
func _keep_household_bread(baker_c: Character) -> void:
	var state := town.state
	for member in household(baker_c):
		while member.loaves < loaves_wanted(member) and state.bread().in_store > 0:
			member.loaves += 1
			Orders.sold(state.bread(), member.id)
			state.bread().in_store -= 1
