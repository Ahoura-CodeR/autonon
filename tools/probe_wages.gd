extends SceneTree
## Are wages actually paid, and are citizens really starving? One line per day: wages paid by
## all employers that day (sampled just before the day rolls over, because daily_business resets
## the field), the cumulative unpaid-wage events, how many citizens are below hunger 15, and the
## mean hunger/money. Read-only diagnostic; nothing in the sim changes.
## Run: godot --headless --path . -s res://tools/probe_wages.gd -- --days=30 --seed=7 --profile=balanced

func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _init() -> void:
	var days := int(_arg("days", "30"))
	var w := World.new_game(int(_arg("seed", "7")))
	w.cfg["sim"]["random_events"] = false
	w.set_profile(_arg("profile", "balanced"))
	print("%-4s %4s %9s %8s %8s %9s %9s %8s" % ["day", "pop", "employed", "wages", "unpaid", "starving", "hunger", "money"])
	var starving_total := 0
	for d in range(days):
		w.run_ticks(World.TICKS_PER_DAY - 1)
		var paid := 0.0
		for b in w.building_list:
			paid += b.wages_paid_today
		var pop := 0
		var starving := 0
		var hunger := 0.0
		var money := 0.0
		for c in w.citizen_list:
			if not c.alive:
				continue
			pop += 1
			hunger += c.hunger
			money += c.money
			if c.hunger < 15.0:
				starving += 1
		var employed := 0
		for c in w.citizen_list:
			if c.alive and c.job >= 0:
				employed += 1
		var n := maxi(1, pop)
		starving_total += starving
		print("%-4d %4d %9d %8.1f %8d %9d %9.1f %8.1f" % [
			d + 1, pop, employed, paid, int(w.totals.get("unpaid_wages", 0)),
			starving, hunger / float(n), money / float(n)])
		w.run_ticks(1)
	print("mean starving per day: %.2f   unpaid-wage events total: %d   hunger crises: %d" % [
		float(starving_total) / float(days), int(w.totals.get("unpaid_wages", 0)), int(w.totals.get("hunger_crises", 0))])
	quit(0)
