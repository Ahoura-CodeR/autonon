extends SceneTree
## Throwaway: measure wage bridge effect over 14 days, seed 7 and 1337.

func _init() -> void:
	for seed_value in [7, 1337]:
		var w := World.new_game(seed_value)
		w.cfg["sim"]["random_events"] = false
		w.run_ticks(World.TICKS_PER_DAY * 14)
		var m := Report.metrics(w)
		var hall := w.first_of_type("townhall")
		var debt := 0.0
		for b in w.building_list:
			debt += b.wage_debt
		var drift: float = absf(w.total_money() - (w.initial_money + w.money_injected - w.money_drained))
		print("seed %d | emp %d/%d unpaid %d | treasury %.0f | total_debt %.1f | drift %.4f | avg$ %.0f | starving %d | deaths %d" % [
			seed_value, m["employed"], m["pop"], int(w.totals.get("unpaid_wages", 0)), hall.cash, debt, drift,
			m["avg_money"], m["starving"], int(w.totals.get("deaths", 0))])
	quit()