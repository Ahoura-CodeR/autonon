extends SceneTree
## Compares the drama profiles. Usage:
##   godot --headless --path . --script res://tools/compare_profiles.gd -- --seeds=3 --days=7 --first=1
## Writes out/profiles.md: per profile, average counts per run.

const PROFILES := ["calm", "balanced", "chaos"]
const EVENT_ROWS := ["conflict_escalated", "rivalry", "fell_in_love", "married", "divorced", "crime_reported", "arrested", "sentenced", "died", "evicted", "building_fire", "strike"]

func _init() -> void:
	var seeds := 3
	var days := 7
	var first := 1
	for raw in OS.get_cmdline_user_args():
		var s := str(raw).trim_prefix("--")
		if s.begins_with("seeds="): seeds = int(s.get_slice("=", 1))
		elif s.begins_with("days="): days = int(s.get_slice("=", 1))
		elif s.begins_with("first="): first = int(s.get_slice("=", 1))
	var result: Dictionary = {}
	for prof in PROFILES:
		var sums: Dictionary = {}
		var pop_sum := 0
		var arc_kinds := 0
		for sv in range(first, first + seeds):
			var w := World.new_game(sv)
			(w.cfg["drama"] as Dictionary)["profile"] = prof
			w.run_ticks(World.TICKS_PER_DAY * days)
			for e in w.eventlog.entries:
				var a := str(e.get("action", ""))
				if a in EVENT_ROWS:
					sums[a] = int(sums.get(a, 0)) + 1
			pop_sum += Demography.alive_count(w)
			arc_kinds += Director.kinds_of(Director.story_arcs(w.eventlog.entries)).size()
		sums["population_end"] = pop_sum
		sums["story_kinds"] = arc_kinds
		result[prof] = sums
		print("profile ", prof, " done")
	var t := "# Drama profiles (%d seeds x %d days, average per run)\n\n| event | %s |\n|---|---|---|---|\n" % [seeds, days, " | ".join(PROFILES)]
	var rows: Array = EVENT_ROWS.duplicate()
	rows.append("story_kinds")
	rows.append("population_end")
	for k in rows:
		var cells: Array = []
		for prof in PROFILES:
			cells.append("%.1f" % (float((result[prof] as Dictionary).get(k, 0)) / float(seeds)))
		t += "| %s | %s |\n" % [k, " | ".join(cells)]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	var f := FileAccess.open("res://out/profiles.md", FileAccess.WRITE)
	f.store_string(t)
	f.close()
	quit()
