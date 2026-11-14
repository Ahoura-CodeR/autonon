extends SceneTree
## Throwaway: economy tuning. Reruns each variant over 7 days (seed 7) and prints counters.

func _init() -> void:
	var variants := [
		{"name": "base", "egp": 3.6, "pwc": 60.0, "wf": 0.6, "wc": 1.6},
		{"name": "raise_egp", "egp": 6.0, "pwc": 60.0, "wf": 0.6, "wc": 1.6},
		{"name": "cap_wages", "egp": 3.6, "pwc": 60.0, "wf": 0.5, "wc": 1.2},
		{"name": "egp5_cw", "egp": 5.0, "pwc": 50.0, "wf": 0.5, "wc": 1.2},
	]
	for v in variants:
		var cfg := World.load_config()
		cfg["sim"]["random_events"] = false
		cfg["economy"]["export_goods_price"] = v["egp"]
		cfg["economy"]["public_works_cap"] = v["pwc"]
		cfg["economy"]["wage_floor"] = v["wf"]
		cfg["economy"]["wage_cap"] = v["wc"]
		var w := World.new_game(7, cfg)
		w.run_ticks(World.TICKS_PER_DAY * 7)
		var m := Report.metrics(w)
		var hall := w.first_of_type("townhall")
		var score := 0
		for e in w.eventlog.entries:
			score += Director.score(e)
		print("%s emp %d/%d unpaid %d evict %d confl %d marry %d treasury %.0f avg$ %.0f hunger %.0f deaths %d drama %d" % [
			v["name"], m["employed"], m["pop"], int(w.totals.get("unpaid_wages", 0)), int(w.totals.get("evictions", 0)),
			int(w.totals.get("interactions_conflict", 0)), int(w.totals.get("marriages", 0)), hall.cash,
			m["avg_money"], m["avg_hunger"], int(w.totals.get("deaths", 0)), score])
	quit()