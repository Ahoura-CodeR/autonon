extends SceneTree
## Ranks seeds by story drama. Usage: godot --headless --path . --script res://tools/scan_seeds.gd -- --n=8 --days=7 --first=1
## Writes out/seeds.md (res://out). Use the top seed for recording.

func _init() -> void:
	var n := 8
	var days := 7
	var first := 1
	for raw in OS.get_cmdline_user_args():
		var s := str(raw).trim_prefix("--")
		if s.begins_with("n="): n = int(s.get_slice("=", 1))
		elif s.begins_with("days="): days = int(s.get_slice("=", 1))
		elif s.begins_with("first="): first = int(s.get_slice("=", 1))
	var rows: Array = []
	for seed_value in range(first, first + n):
		var w := World.new_game(seed_value)
		w.run_ticks(World.TICKS_PER_DAY * days)
		var total := 0
		var best := {}
		for e in w.eventlog.entries:
			var sc := Director.score(e)
			total += sc
			if sc > int(best.get("sc", 0)):
				best = {"sc": sc, "txt": "%s %s (day %d)" % [e.get("actor_name", "city"), e.get("action", ""), int(e.get("day", 0))]}
		var arcs := Director.arcs(w.eventlog.entries)
		rows.append({"seed": seed_value, "score": total, "arcs": arcs.map(func(a): return Director.arc_text(a)), "best": best.get("txt", "-"), "pop": Demography.alive_count(w)})
		print("seed ", seed_value, " drama ", total)
	rows.sort_custom(func(a, b): return a["score"] > b["score"])
	var t := "# Seed ranking (%d days each)\n\n| seed | drama | pop | top moment | arcs |\n|---|---|---|---|---|\n" % days
	for r in rows:
		t += "| %d | %d | %d | %s | %s |\n" % [r["seed"], r["score"], r["pop"], r["best"], "; ".join(r["arcs"])]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	var f := FileAccess.open("res://out/seeds.md", FileAccess.WRITE)
	f.store_string(t)
	f.close()
	quit()
