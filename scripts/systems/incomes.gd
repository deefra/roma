class_name Incomes
extends RefCounted
## Money that arrives at midnight, and rent (GAME_DESIGN.md 8.5,
## research/incomes.md). Great men receive income from estates outside the city
## on the first of each month, and some people earn from trade beyond the
## district every day (people.json). Tenants pay rent to the owner of their
## building (map.json, landlord; economy.json, rent). What cannot be paid is
## owed. Nothing here evens anything out: if money piles up in great houses,
## it piles up.


## Returns what the player should be told.
static func new_day(state: GameState) -> Array[String]:
	var first_of_month := state.clock.day_of_month() == 1
	for c: Character in state.npcs.values():
		var entry := Content.find_person(c.id)
		if first_of_month:
			_receive(state, c, int(entry.get("estate_income", 0)), "income from estates")
		_receive(state, c, int(entry.get("daily_income", 0)), "trade beyond the district")
		_receive(state, c, int(entry.get("household_income", 0)), "earned by others at home")
	return collect_rent(state)


static func _receive(state: GameState, c: Character, amount: int, what: String) -> void:
	if amount > 0:
		c.money += amount
		Journal.money(state, null, c, amount, what)


## Who this person pays rent to, or null: the enslaved pay none, nor does
## anyone whose building has no landlord.
static func landlord_of(state: GameState, tenant: Character) -> Character:
	if tenant.status == "enslaved":
		return null
	for b: Dictionary in Content.map["buildings"]:
		if b["id"] == tenant.home:
			var owner: Character = state.npcs.get(b.get("landlord", ""))
			return owner if owner != tenant else null
	return null


## A day's rent from every tenant, with whatever they owe already. They keep
## enough to eat on first: keep_for_food (economy.json, rent) for each person at
## home.
static func collect_rent(state: GameState) -> Array[String]:
	var cfg: Dictionary = Content.economy["rent"]
	var told: Array[String] = []
	var tenants: Array = state.npcs.values()
	tenants.append(state.player)
	for tenant: Character in tenants:
		var landlord := landlord_of(state, tenant)
		if landlord == null:
			continue
		var due := int(cfg["per_day"]) + tenant.rent_owed
		var pay := clampi(tenant.money - int(cfg["keep_for_food"]) * (1 + tenant.mouths), 0, due)
		tenant.money -= pay
		landlord.money += pay
		Journal.money(state, tenant, landlord, pay, "rent")
		var newly_short := tenant.rent_owed == 0 and due > pay
		tenant.rent_owed = due - pay
		if newly_short:
			Journal.event(state, "%s cannot pay all the rent" % tenant.name, tenant)
		if tenant == state.player and tenant.rent_owed > 0:
			told.append(Content.say("rent.owed", {"who": landlord.name, "owed": Money.text(tenant.rent_owed)}))
		elif tenant == state.player and pay > 0:
			told.append(Content.say("rent.paid", {"who": landlord.name, "amount": Money.text(pay)}))
	return told
