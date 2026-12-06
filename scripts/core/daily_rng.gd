class_name DailyRng
extends RefCounted
## A random-number generator that gives the same numbers for the same thing on
## the same day. Used where "the same answer all day" matters, and where a saved
## game must give the same answer after loading (when a great man's doors open,
## who calls on whom, whether an employer takes the player on).
##
## tag names the kind of decision ("call", "reception"...), id is who it is
## about, day is the game day. The numbers are the same as the ones the game
## has always used for these decisions.


static func make(tag: String, id: String, day: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	if tag == "":
		rng.seed = hash("%s:%d" % [id, day])
	else:
		rng.seed = hash("%s:%s:%d" % [tag, id, day])
	return rng
