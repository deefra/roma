class_name TalkProvider
extends RefCounted
## One area of conversation: what the people around the player can say and
## offer him there (bread, work, favours, becoming a client...). Conversations
## asks each provider in turn when the player talks to someone, so a new
## feature adds a provider instead of editing the conversation code.
## Part of main.gd.

var main: Main


func _init(game: Main) -> void:
	main = game


## Adds the choices this area offers when talking to `npc` to `options`
## ({"label", "call"}), and returns any text to add to what is said (or "").
func contribute(_npc: Person, _options: Array) -> String:
	return ""
