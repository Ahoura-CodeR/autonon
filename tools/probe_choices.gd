extends SceneTree
## What the activity catalogue is actually choosing: the top few candidates and their scores at four
## times of a day. Read-only; use it to calibrate data/activities.json instead of guessing.
## Run: godot --headless --path . -s res://tools/probe_choices.gd -- --seed=18

func _init() -> void:
	var seed_value := 18
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.get_slice("=", 1))
	var w := World.new_game(seed_value)
	w.set_profile("story")
	var hours := [8, 12, 16, 20]
	var day_ticks := World.TICKS_PER_DAY
	for d in 1:
		for h in hours:
			var target_tick: int = 360 + d * day_ticks + int(h) * 60
			while w.tick < target_tick:
				w.tick_once()
			var shown := 0
			for c in w.citizen_list:
				if not c.alive or shown >= 6:
					continue
				if not c.act.is_empty() and str(c.act.get("phase", "")) == "do":
					continue
				var tops := Activities.top_candidates(w, c, 5)
				if tops.is_empty():
					continue
				var parts := []
				for t in tops:
					parts.append("%s=%.2f" % [str(t["aid"]), float(t["score"])])
				print("d", w.day(), " ", w.clock_string(), " ", c.name, " money=", int(c.money),
					" fun=", int(c.fun), " hunger=", int(c.hunger), " social=", int(c.social),
					" meaning=", int(c.meaning))
				print("     ", " ".join(parts))
				shown += 1
	quit(0)