class_name SaveSystem
extends RefCounted
## JSON save files built from plain simulation data (no scene nodes involved).

const SAVE_DIR := "user://saves"
const VERSION := 1


static func path_for(slot: String) -> String:
	return "%s/%s.json" % [SAVE_DIR, slot]


static func save(w: World, slot: String = "quicksave") -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var p := path_for(slot)
	var tmp := p + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"version": VERSION, "world": w.to_dict()}, "", true, true))
	var failed := f.get_error() != OK   # a short write would otherwise be reported as a good save
	f.close()
	if failed:
		DirAccess.remove_absolute(tmp)
		return false
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p + ".bak")
		DirAccess.rename_absolute(p, p + ".bak")
	return DirAccess.rename_absolute(tmp, p) == OK


static func load_slot(slot: String = "quicksave") -> World:
	var p := path_for(slot)
	if not FileAccess.file_exists(p):
		return null
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return null
	var data: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY or int(data.get("version", 0)) != VERSION or not data.has("world"):
		return null
	return World.from_dict(data["world"])
