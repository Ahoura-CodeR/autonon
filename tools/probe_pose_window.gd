extends SceneTree
## Prints the activity phase of the citizens doing one activity, tick by tick, so a pose can be tied to
## a video second instead of guessed. Read-only probe: touches nothing in data/ or src/sim.
## Usage: godot --headless --path . --script res://tools/probe_pose_window.gd -- --seed=18 --aid=pickpocket --from=6150 --to=6210

func _init() -> void:
	var seed_value := 18
	var aid := "pickpocket"
	var lo := 6150
	var hi := 6210
	for raw in OS.get_cmdline_user_args():
		var kv := str(raw).trim_prefix("--").split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"seed": seed_value = int(kv[1])
			"aid": aid = kv[1]
			"from": lo = int(kv[1])
			"to": hi = int(kv[1])
	var w := World.new_game(seed_value)
	var ok := w.set_profile("story")
	print("profile story=%s  activity=%s  window %d..%d" % [str(ok), aid, lo, hi])
	for i in range(hi + 1):
		w.tick_once()
		if w.tick < lo:
			continue
		for cid in w.citizens:
			var c: Citizen = w.citizens[cid]
			if c == null or c.act.is_empty() or str(c.act.get("aid", "")) != aid:
				continue
			print("tick=%d day=%d %s %s phase=%s elapsed=%d dur=%d pos=(%.1f,%.1f)" % [
				w.tick, w.day(), w.clock_string(), str(c.act.get("type", "")), str(c.act.get("phase", "")),
				int(c.act.get("elapsed", 0)), int(c.act.get("duration", 0)), c.pos.x, c.pos.y])
	quit()
