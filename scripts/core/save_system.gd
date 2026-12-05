class_name SaveSystem
extends RefCounted
## Saves and loads the game as a readable JSON file.
##
## Godot's "user://" folder on Windows is:
##   %APPDATA%\Godot\app_userdata\RomanGame\saves\slot1.json

const SAVE_DIR := "user://saves/"
const SAVE_FILE := "user://saves/slot1.json"


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_FILE)


## positions: id -> [x, y] for the player ("player") and named NPCs.
## Returns "" on success, or a description of what went wrong.
static func save_game(state: GameState, positions: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var data := state.to_dict()
	data["positions"] = positions
	var f := FileAccess.open(SAVE_FILE, FileAccess.WRITE)
	if f == null:
		return error_string(FileAccess.get_open_error())
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return ""


## Returns {"state": GameState, "positions": {...}} or {"error": "..."}.
static func load_game() -> Dictionary:
	if not has_save():
		return {"error": "there is no saved game yet"}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_FILE))
	if typeof(data) != TYPE_DICTIONARY:
		return {"error": "the save file is damaged"}
	if int(data.get("save_version", 0)) != GameState.SAVE_VERSION:
		return {"error": "the save file is from a different version of the game"}
	var state := GameState.from_dict(data)
	if state == null:
		return {"error": "the save file is damaged"}
	var positions: Variant = data.get("positions", {})
	if typeof(positions) != TYPE_DICTIONARY:
		positions = {}
	return {"state": state, "positions": positions}
