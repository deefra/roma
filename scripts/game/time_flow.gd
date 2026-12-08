class_name TimeFlow
extends RefCounted
## The passing of time: real seconds turn into game minutes (in simulate, the
## one place that happens), the town is run in small steps, and the player can
## skip ahead (resting, working, collapsing) while everyone else carries on.
## Part of main.gd.

var main: Main

## The world is simulated in steps of at most this many real seconds.
const SIM_STEP := 0.5
## While fast-forwarding, how many steps to run per frame (120 = one game
## day in about 10 frames at normal settings).
const SKIP_STEPS_PER_FRAME := 120

## How many times faster than normal the world runs (dev tool; 1 = normal).
var speed := 1.0
## While fast-forwarding: the game minute to stop at, what the player is
## doing meanwhile, and what to do afterwards. -1 = not fast-forwarding.
var _skip_until := -1.0
var _skip_doing := ""
var _skip_done := Callable()
## 0 = jump through the time as fast as possible (resting, sleeping). Above 0 =
## run the world this many times faster than normal, so what happens can be
## watched (the player's work).
var _skip_speed := 0.0


func _init(game: Main) -> void:
	main = game


## Forgets any skip in progress (a new life, or a loaded game).
func reset() -> void:
	_skip_until = -1.0
	_skip_speed = 0.0
	_skip_done = Callable()


## Runs the world for this many real seconds, in small steps so that people
## keep walking, shopping and noticing things even when time is sped up.
## The one place real seconds turn into game minutes.
func simulate(real_seconds: float) -> void:
	var minutes_per_second := GameClock.MINUTES_PER_DAY / float(Content.settings["day_length_seconds"])
	while real_seconds > 0.00001:
		var step := minf(real_seconds, SIM_STEP)
		real_seconds -= step
		var game_minutes := step * minutes_per_second
		Survival.add_hunger(main.state.player, game_minutes)
		pass_time(game_minutes, step)
		main.followers.update()


func is_skipping() -> bool:
	return _skip_until >= 0.0


## Fast-forwards the world by `minutes` of game time: the player stays where
## they are (sleeping, working...) while everyone else carries on. `doing`
## is shown on screen meanwhile; `done` runs when the time is up. With a
## `speed` above 0 the time does not jump: the world runs that many times
## faster than normal, so the player can watch.
func skip_time(minutes: float, doing: String, done: Callable = Callable(), speed: float = 0.0) -> void:
	if is_skipping() or minutes <= 0.0:
		return
	if main.dialogue.is_open:
		main.dialogue.close()
	_skip_until = main.state.clock.minutes + minutes
	_skip_doing = doing
	_skip_done = done
	_skip_speed = speed


## Fast-forwards to the next time the clock shows `hour` (0-23).
func skip_to_hour(hour: int, doing: String, done: Callable = Callable()) -> void:
	var now := main.state.clock.minute_of_day()
	var minutes := hour * 60.0 - now
	if minutes <= 0.0:
		minutes += GameClock.MINUTES_PER_DAY
	skip_time(minutes, doing, done)


func continue_skip(delta: float) -> void:
	var minutes_per_second := GameClock.MINUTES_PER_DAY / float(Content.settings["day_length_seconds"])
	if _skip_speed > 0.0:
		var left := _skip_until - main.state.clock.minutes
		if left > 0.001:
			simulate(minf(delta * _skip_speed, left / minutes_per_second))
	else:
		for i in SKIP_STEPS_PER_FRAME:
			var left := _skip_until - main.state.clock.minutes
			if left <= 0.001:
				break
			simulate(minf(SIM_STEP, left / minutes_per_second))
	main.hud.set_prompt("%s...   %s, hour %d" % [_skip_doing, main.state.clock.date_text(), main.state.clock.hour()])
	if main.state.clock.minutes < _skip_until - 0.001:
		return
	# Land exactly on the target, so "until hour 6" never shows 5:59.
	if main.state.clock.minutes < _skip_until:
		pass_time(_skip_until - main.state.clock.minutes)
	_skip_until = -1.0
	_skip_speed = 0.0
	var done := _skip_done
	_skip_done = Callable()
	if done.is_valid():
		done.call()
	check_collapse()
	main.prompt.update()


## Moves the clock forward, runs whatever happens when a new day begins, and
## lets the town live. Used both for normal time passing (real_delta = the
## frame's real seconds) and for time skipped by actions (real_delta = 0).
func pass_time(game_minutes: float, real_delta: float = 0.0) -> void:
	var new_days := main.state.clock.advance(game_minutes)
	for i in new_days:
		start_new_day()
	if main.town != null:
		main.town.asks.paused = is_skipping()
		main.town.update(real_delta, game_minutes)


func start_new_day() -> void:
	Journal.new_day(main.state)
	Credit.new_day(main.state)
	var told := Lending.new_day(main.state)
	# Before the stalls are stocked, so rent comes out of yesterday's takings.
	told.append_array(Incomes.new_day(main.state))
	told.append_array(Inventory.new_day(main.state))
	# What yesterday's trade taught each seller, before they order again.
	Orders.new_day(main.state)
	Economy.new_day(main.state)
	# After the stalls are stocked: what is decided now is for tomorrow.
	told.append_array(Dinners.new_day(main.state))
	Household.new_day(main.state)
	Laws.new_day(main.state)
	if main.town != null:
		main.town.on_new_day()
	main.refresh_crowds()
	main.hud.toast(Content.say("time.new_day", {"date": main.state.clock.date_text(), "price": Money.text(main.state.bread().price)}), 3.0)
	for line in told:
		main.hud.toast(line, 6.0)


func check_collapse() -> void:
	var lost := Survival.collapse_if_starving(main.state.player)
	if lost >= 0:
		Journal.money(main.state, main.state.player, null, lost, "lost when you collapsed")
		skip_time(Survival.collapse_minutes(), Content.say("time.collapsed"), func() -> void:
			main.hud.toast(Content.say("time.woke_collapsed", {"lost": Money.text(lost)}), 5.0))
