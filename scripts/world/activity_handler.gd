class_name ActivityHandler
extends RefCounted
## What one kind of activity (Activity.do) means: what starting it does, what
## goes on while it lasts, and what ending it does. Routines (routines.gd)
## keeps a handler for each activity name and calls it; a new kind of activity
## is a new handler, registered in Routines._init, plus its name in the
## schedules (and Content.KNOWN_ACTIVITIES if schedules.json may use it).
## Part of TownLife.

var town: TownLife


func _init(t: TownLife) -> void:
	town = t


## The step begins: send the person where it happens.
func start(_p: Person, _act: Activity) -> void:
	pass


## Called every frame while this step goes on.
func update(_p: Person, _act: Activity) -> void:
	pass


## The step ends (the next one is about to begin).
func finish(_p: Person, _act: Activity) -> void:
	pass


## Whether people doing this may stop in the street to talk.
func allows_chat(_act: Activity) -> bool:
	return true
