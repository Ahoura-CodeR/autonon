extends SceneTree
## Dumps the COMPLETE event log (nothing filtered) of one seed to out/log_<seed>.jsonl using the current simulation code.
## Read-only: only steps the sim. Run (about 5 minutes):
##   godot --headless --path . -s res://tools/dump_log.gd -- --seed=7 --days=17


func _init() -> void:
	var seed_value: int = 7
	var days: int = 17
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.get_slice("=", 1))
		elif a.begins_with("--days="):
			days = int(a.get_slice("=", 1))
	var w: World = World.new_game(seed_value)
	w.set_profile("story")
	w.run_ticks(World.TICKS_PER_DAY * days)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	var path: String = "res://out/log_%d.jsonl" % seed_value
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("cannot write ", path)
		quit(1)
		return
	# Every entry, not only the dramatic ones: days 1-3 (first hunger, first jobs) score below 3 and would vanish.
	for e in w.eventlog.entries:
		f.store_line(JSON.stringify(e))
	f.close()
	print("wrote ", path, "  entries=", w.eventlog.entries.size())
	quit(0)
