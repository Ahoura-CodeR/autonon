extends SceneTree
## Economy probe: money in/out, unpaid wages, evictions, unemployment per seed and profile.
## Run: godot --headless --path . -s res://tools/probe_economy.gd
##   optional user args:  -- --days=30 --seeds=1,7,42,1337 --profiles=balanced,hardcore
## Prints one line per (profile, seed) and a mean line per profile. No sim state is modified
## beyond what a normal run does; the only change is random_events=false so the economy is
## measured without an external shock (use --events=1 to leave them on).

func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _run(seed_value: int, profile: String, days: int, events: bool) -> Dictionary:
	var w := World.new_game(seed_value)
	w.cfg["sim"]["random_events"] = events
	w.set_profile(profile)
	var start := Demography.alive_count(w)
	var locked_days := 0
	var min_alive := start
	for d in range(days):
		w.run_ticks(World.TICKS_PER_DAY)
		min_alive = mini(min_alive, Demography.alive_count(w))
		for b in w.building_list:
			if b.type == "market" and b.cash < 1.0 and b.employees.is_empty():
				locked_days += 1
	var alive := 0
	var jobless := 0
	for c in w.citizen_list:
		if not c.alive:
			continue
		alive += 1
		if c.job < 0:
			jobless += 1
	return {
		"start": start, "alive": alive, "min_alive": min_alive,
		"injected_per_day": w.money_injected / float(days),
		"drained_per_day": w.money_drained / float(days),
		"unpaid_wages": int(w.totals.get("unpaid_wages", 0)),
		"evictions": int(w.totals.get("evictions", 0)),
		"unemployment": float(jobless) / float(maxi(1, alive)),
		"market_lock_days": locked_days,
		"money_total": w.total_money(),
	}


func _init() -> void:
	var days := int(_arg("days", "30"))
	var events := _arg("events", "0") == "1"
	var seeds: Array = []
	for s in _arg("seeds", "1,7,42,1337").split(","):
		seeds.append(int(s))
	var profiles: Array = []
	for p in _arg("profiles", "balanced,hardcore").split(","):
		profiles.append(p)
	for p in profiles:
		var sums := {"injected_per_day": 0.0, "drained_per_day": 0.0, "unpaid_wages": 0.0,
			"evictions": 0.0, "unemployment": 0.0, "market_lock_days": 0.0, "alive": 0.0}
		for s in seeds:
			var r := _run(int(s), str(p), days, events)
			print("%-9s seed %-5d alive %2d/%2d (min %2d) inj/day %6.1f drain/day %6.1f unpaid %3d evict %3d unemp %4.0f%% lock_days %3d" % [
				p, int(s), r["alive"], r["start"], r["min_alive"], r["injected_per_day"], r["drained_per_day"],
				r["unpaid_wages"], r["evictions"], float(r["unemployment"]) * 100.0, r["market_lock_days"]])
			for k in sums.keys():
				sums[k] = float(sums[k]) + float(r[k])
		var n := float(seeds.size())
		print("%-9s MEAN       alive %4.1f inj/day %6.1f drain/day %6.1f unpaid %5.1f evict %5.1f unemp %4.0f%% lock_days %5.1f" % [
			p, float(sums["alive"]) / n, float(sums["injected_per_day"]) / n, float(sums["drained_per_day"]) / n,
			float(sums["unpaid_wages"]) / n, float(sums["evictions"]) / n, float(sums["unemployment"]) / n * 100.0,
			float(sums["market_lock_days"]) / n])
	quit(0)
