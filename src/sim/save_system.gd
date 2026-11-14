class_name SaveSystem
extends RefCounted
## JSON save files built from plain simulation data (no scene nodes involved).

const SAVE_DIR := "user://saves"
const VERSION := 1
## from_dict reads these with [] and would crash on a file that parses but is incomplete.
const REQUIRED := ["seed", "rng_state", "tick", "buildings", "citizens", "decor"]


static func path_for(slot: String) -> String:
	return "%s/%s.json" % [SAVE_DIR, slot]


static func _valid(data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY or int((data as Dictionary).get("version", 0)) != VERSION:
		return false
	var w: Variant = (data as Dictionary).get("world")
	if typeof(w) != TYPE_DICTIONARY:
		return false
	for k in REQUIRED:
		if not (w as Dictionary).has(k):
			return false
	return true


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
	if not FileAccess.file_exists(p):
		return DirAccess.rename_absolute(tmp, p) == OK
	# shortcut: two renames, not one atomic swap; a crash between them leaves only the .bak,
	# which load_slot reads back. Upgrade to OS-level atomic replace if saves ever grow past JSON.
	DirAccess.remove_absolute(p + ".bak")
	if DirAccess.rename_absolute(p, p + ".bak") != OK:
		return false
	return DirAccess.rename_absolute(tmp, p) == OK


static func load_slot(slot: String = "quicksave") -> World:
	var p := path_for(slot)
	# the previous save is the fallback when the last write died between its two renames
	for candidate in [p, p + ".bak"]:
		var w := _read(candidate)
		if w != null:
			return w
	return null


static func _read(p: String) -> World:
	if not FileAccess.file_exists(p):
		return null
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return null
	var data: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not _valid(data):
		return null
	return World.from_dict(data["world"])
