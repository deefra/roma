class_name FishingCast
extends RefCounted
## One throw of the line, from the splash to the end: waiting, the bite, and the
## tug of war. Strike (press) while the float is under; then hold to pull the
## fish in, and let go before the line strains too far.

## "waiting", "bite", "fight" or "done".
var phase := "waiting"
## When done: "nothing" (no bite), "early" (pulled before the bite), "slow"
## (struck too late), "snapped", "lost" (slipped off) or "landed".
var outcome := ""
## What is on the hook (an entry of fishing.json, catches), or {} for no bite.
var hooked: Dictionary = {}
## The tug of war, each 0 to 1.
var progress := 0.0
var strain := 0.0

var _rng: RandomNumberGenerator
var _timer := 0.0
var _surge_in := 0.0
var _surge_left := 0.0


func _init(bite_chance: float, rng: RandomNumberGenerator) -> void:
	_rng = rng
	var wait: Array = Content.fishing["wait_seconds"]
	_timer = rng.randf_range(float(wait[0]), float(wait[1]))
	if rng.randf() < bite_chance:
		hooked = _pick()


func _pick() -> Dictionary:
	var total := 0.0
	for entry: Dictionary in Content.fishing["catches"]:
		total += float(entry["weight"])
	var roll := _rng.randf() * total
	for entry: Dictionary in Content.fishing["catches"]:
		roll -= float(entry["weight"])
		if roll <= 0.0:
			return entry
	return Content.fishing["catches"][0]


## True while the fish is making a run, which strains the line much faster.
func surging() -> bool:
	return phase == "fight" and _surge_left > 0.0


## The key is pressed: a strike.
func press() -> void:
	if phase == "waiting":
		_end("early")
	elif phase == "bite":
		phase = "fight"
		progress = float(Content.fishing["reel"]["start"])
		strain = 0.0
		_next_surge()


## Time passes; holding = the player is pulling.
func update(delta: float, holding: bool) -> void:
	match phase:
		"waiting":
			_timer -= delta
			if _timer > 0.0:
				return
			if hooked.is_empty():
				_end("nothing")
			else:
				phase = "bite"
				_timer = float(Content.fishing["strike_seconds"])
		"bite":
			_timer -= delta
			if _timer <= 0.0:
				_end("slow")
		"fight":
			_fight(delta, holding)


func _fight(delta: float, holding: bool) -> void:
	var reel: Dictionary = Content.fishing["reel"]
	var fight := float(hooked["fight"])
	if _surge_left > 0.0:
		_surge_left -= delta
	else:
		_surge_in -= delta
		if _surge_in <= 0.0:
			_surge_left = float(reel["surge_seconds"])
			_next_surge()
	var run := float(reel["surge_strain"]) if _surge_left > 0.0 else 1.0
	if holding:
		progress += float(reel["pull"]) * delta
		strain += float(reel["strain"]) * fight * run * delta
	else:
		progress -= float(reel["slip"]) * fight * delta
		strain = maxf(0.0, strain - float(reel["ease"]) * delta)
	if strain >= 1.0:
		_end("snapped")
	elif progress >= 1.0:
		_end("landed")
	elif progress <= 0.0:
		_end("lost")


func _next_surge() -> void:
	var every: Array = Content.fishing["reel"]["surge_every"]
	_surge_in = _rng.randf_range(float(every[0]), float(every[1]))


func _end(how: String) -> void:
	phase = "done"
	outcome = how
