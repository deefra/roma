class_name SaveSystem
extends RefCounted
## Saves and loads the game as a readable JSON file.
##
## Godot's "user://" folder on Windows is:
##   %APPDATA%\Godot\app_userdata\RomanGame\saves\slot1.json
##
## Saving never damages the existing save: the new game is written to a
## temporary file first, and only a complete file replaces the old one. The
## previous save is kept as slot1.json.bak for one save.

## Where the save is kept. The automated tests point this elsewhere, so they
## never touch the player's save.
static var folder := "user://saves/"
static var SAVE_FILE: String:
	get:
		return folder + "slot1.json"
static var TEMP_FILE: String:
	get:
		return folder + "slot1.json.tmp"
static var BACKUP_FILE: String:
	get:
		return folder + "slot1.json.bak"


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_FILE)


## positions: id -> [x, y] for the player ("player") and named NPCs.
## Returns "" on success, or a description of what went wrong.
static func save_game(state: GameState, positions: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var data := state.to_dict()
	data["positions"] = positions
	var f := FileAccess.open(TEMP_FILE, FileAccess.WRITE)
	if f == null:
		return error_string(FileAccess.get_open_error())
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	# The temporary file is complete. Keep the old save as a backup, then put
	# the new one in its place.
	if FileAccess.file_exists(SAVE_FILE):
		DirAccess.rename_absolute(SAVE_FILE, BACKUP_FILE)
	var error := DirAccess.rename_absolute(TEMP_FILE, SAVE_FILE)
	if error != OK:
		# Put the old save back so nothing is lost.
		if FileAccess.file_exists(BACKUP_FILE):
			DirAccess.rename_absolute(BACKUP_FILE, SAVE_FILE)
		return error_string(error)
	return ""


## Returns {"state": GameState, "positions": {...}} or {"error": "..."}.
static func load_game() -> Dictionary:
	if not has_save():
		return {"error": "there is no saved game yet"}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_FILE))
	if typeof(data) != TYPE_DICTIONARY:
		return {"error": "the save file is damaged"}
	if not [3, GameState.SAVE_VERSION].has(int(data.get("save_version", 0))):
		return {"error": "the save file is from a different version of the game"}
	var state := GameState.from_dict(data)
	if state == null:
		return {"error": "the save file is damaged"}
	var positions: Variant = data.get("positions", {})
	if typeof(positions) != TYPE_DICTIONARY:
		positions = {}
	return {"state": state, "positions": positions}
