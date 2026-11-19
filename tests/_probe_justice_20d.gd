extends SceneTree

func _init() -> void:
	var failed := false
	for seed_value in [7, 1337, 31415]:
		var w: World = World.new_game(seed_value)
		w.run_ticks(20 * World.TICKS_PER_DAY)
		var alive := Demography.alive_count(w)
		var jailed_count := 0
		for c in w.citizen_list:
			if c.alive and Society.jailed(c, w):
				jailed_count += 1
		var sentenced := 0
		var verdicts := 0
		for e in w.eventlog.entries:
			if str(e.get("action", "")) == "sentenced":
				sentenced += 1
			elif str(e.get("action", "")) == "trial_verdict":
				verdicts += 1
		var ok := alive >= 30 and jailed_count <= int(ceil(float(w.citizen_list.size()) * 0.1)) and verdicts > 0 and sentenced > 0
		print("seed=%d alive=%d jailed=%d trials=%d sentences=%d %s" % [seed_value, alive, jailed_count, verdicts, sentenced, "PASS" if ok else "FAIL"])
		failed = failed or not ok
	quit(1 if failed else 0)
