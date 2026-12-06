class_name Activity
extends RefCounted
## What one named person is doing now, and the little bits of progress that go
## with it. One is made each time the person starts a new step of their routine
## (world/routines.gd), and kept in TownLife.doing under their id. Every part
## of the town that needs to know what someone is up to reads these fields.
##
## Before this was a plain dictionary with about fifteen keys that were
## spelled out wherever they were used; a misspelt key went unnoticed.

## Unique for each step of the routine and day, so a new step is noticed.
var key := ""
## The activity: "home", "work", "buy_bread", "wander", "receive" or "call"
## (Content.KNOWN_ACTIVITIES, plus "call" which the game adds on mornings someone calls).
var do := ""
## Where it happens (a building, place, or the great man called on), if it names one.
var place := ""
## Work: taken on today.
var hired := false
## Dev tools: this step was forced on everyone.
var forced := false
## The game minute from which the next small change may happen (work breaks, loading...).
var toggle_at := 0.0

## On a bread errand (fetching bread between routine steps), and when to look again.
var errand := false
var errand_next := 0.0
## Protesting at the Forum, until when, and when they may start again.
var protest := false
var protest_until := 0.0
var protest_next := 0.0

## Work: minding the business of the man whose stand-in this is, at his post.
var covering := false
var post := Vector2.ZERO
## Work: the baker is lingering at the counter after a delivery, then goes back to the oven.
var returning := false
## Work (carrying): a load is on its way to a building.
var away := false
## A great man's reception: "" before, "open" while the doors are open, "closed" after.
var doors := ""

## What someone who is doing nothing is read as: no step at all.
static var NONE := Activity.new()


## A step of a routine, as it is when it starts.
static func of(what: String, where: String = "", is_hired: bool = false, step_key: String = "") -> Activity:
	var a := Activity.new()
	a.do = what
	a.place = where
	a.hired = is_hired
	a.key = step_key
	return a


## True if this is "nothing" (the person has no step yet).
func is_none() -> bool:
	return do == ""


## Free time: wandering, at home, or without work today. This is when people
## may go on a bread errand or join a protest.
func is_idle() -> bool:
	return do == "wander" or do == "home" or (do == "work" and not hired)


## Already committed to something that should not be interrupted: a protest, a
## bread errand, or calling on a great man or receiving callers.
func is_committed() -> bool:
	return protest or errand or do == "call" or do == "receive"
