extends SceneTree
## Throwaway probe: measure the macro economy over N days for a few seeds.
## Prints wage bill vs money inflow, unpaid wages, employment, survival.

func _init() -> void:
	var days := 14
	var seeds := [7, 1337]
	for seed_value in seeds:
		var w := World.new_game(seed_value)
		w.cfg["sim"]["random_events"] = false
		w.run_ticks(World.TICKS_PER_DAY * days)
		var m := Report.metrics(w)
		var bill := 0.0
		var slots := 0
		for b in w.building_list:
			if b.job_cap > 0:
				bill += b.wage_rate * 8.0 * float(b.job_cap)
				slots += b.job_cap
		var hall := w.first_of_type("townhall")
		print("--- seed ", seed_value, " after ", days, " days ---")
		print("  alive ", m["pop"], " employed ", m["employed"], " unemployed ", m["unemployed"], " job_slots ", slots)
		print("  wage_bill_if_full %.0f/day   injected %.0f   drained %.0f   net %.0f/day" % [bill, w.money_injected, w.money_drained, (w.money_injected - w.money_drained) / float(days)])
		print("  treasury %.0f  avg_money %.0f  min_money %.0f  starving %d  avg_hunger %.0f" % [hall.cash if hall != null else -1.0, m["avg_money"], m["min_money"], m["starving"], m["avg_hunger"]])
		print("  unpaid_wages ", int(w.totals.get("unpaid_wages", 0)), " evictions ", int(w.totals.get("evictions", 0)), " loans ", int(w.totals.get("loans", 0)), " deaths ", int(w.totals.get("deaths", 0)))
		print("  marriages ", int(w.totals.get("marriages", 0)), " births ", int(w.totals.get("births", 0)), " divorces ", int(w.totals.get("divorces", 0)), " strikes ", int(w.totals.get("strikes", 0)))
		print("  arrests ", int(w.totals.get("arrests", 0)), " crimes ", int(w.totals.get("crimes", 0)), " conflict ", int(w.totals.get("interactions_conflict", 0)), " help ", int(w.totals.get("help", 0)))
		var arcs := Director.arcs(w.eventlog.entries)
		var txt: Array = []
		for a in arcs:
			txt.append(Director.arc_text(a))
		print("  arcs ", txt)
	quit()
