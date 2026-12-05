class_name StandingRules
extends RefCounted
## How people react to each other based on standing (GAME_DESIGN.md 4.1).
## The prototype uses one standing number per person.


## How far the viewer outranks the other person:
##  2 = far above (awe), 1 = above (respect), 0 = equals,
## -1 = below (dismissive), -2 = far below (ignored).
static func reaction_tier(viewer_standing: int, other_standing: int) -> int:
	var d := viewer_standing - other_standing
	if d >= 50:
		return 2
	if d >= 20:
		return 1
	if d > -20:
		return 0
	if d > -50:
		return -1
	return -2


static func rank_title(standing: int) -> String:
	if standing >= 85:
		return "Illustrious"
	if standing >= 60:
		return "Senatorial"
	if standing >= 40:
		return "Respected"
	if standing >= 20:
		return "Citizen"
	return "Lowly"
