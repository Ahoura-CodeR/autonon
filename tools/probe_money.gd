extends SceneTree
## Money-flow probe: where cash piles up, which employers sit empty and why.
## Run: godot --headless --path . -s res://tools/probe_money.gd -- --days=30 --seed=7 --profile=balanced
## Throwaway diagnostic: prints final-state distribution and the run's counters. Not a test.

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
	w.run_ticks(days * World.TICKS_PER_DAY)

	var by_type := {}
	for b in w.building_list:
		var k: String = str(b.type)
		if not by_type.has(k):
			by_type[k] = {"n": 0, "slots": 0, "filled": 0, "cash": 0.0, "debt": 0.0, "dead": 0}
		var s: Dictionary = by_type[k]
		s["n"] = int(s["n"]) + 1
		s["slots"] = int(s["slots"]) + b.job_cap
		s["filled"] = int(s["filled"]) + b.employees.size()
		s["cash"] = float(s["cash"]) + b.cash
		s["debt"] = float(s["debt"]) + b.wage_debt
		if b.job_cap > 0 and b.employees.is_empty() and b.cash < b.wage_rate * 8.0 * 0.4:
			s["dead"] = int(s["dead"]) + 1
	print("\n%-10s %3s %6s %7s %10s %10s %5s" % ["type", "n", "slots", "filled", "cash", "wage_debt", "dead"])
	var keys: Array = by_type.keys()
	keys.sort()
	for k in keys:
		var s: Dictionary = by_type[k]
		print("%-10s %3d %6d %7d %10.1f %10.1f %5d" % [
			k, int(s["n"]), int(s["slots"]), int(s["filled"]), float(s["cash"]), float(s["debt"]), int(s["dead"])])

	var alive := 0
	var jobless := 0
	var money_emp := 0.0
	var money_unemp := 0.0
	var arrears := 0.0
	var broke := 0
	for c in w.citizen_list:
		if not c.alive:
			continue
		alive += 1
		arrears += c.arrears
		if bool(c.stats.get("broke", false)):
			broke += 1
		if c.job < 0:
			jobless += 1
			money_unemp += c.money
		else:
			money_emp += c.money
	var emp := maxi(1, alive - jobless)
	var unemp := maxi(1, jobless)
	print("\nalive %d  employed %d  jobless %d (%.0f%%)  broke %d" % [alive, alive - jobless, jobless, 100.0 * float(jobless) / float(maxi(1, alive)), broke])
	print("mean money: employed %.1f  jobless %.1f  arrears total %.1f  city total %.1f" % [
		money_emp / float(emp), money_unemp / float(unemp), arrears, w.total_money()])
	print("injected %.0f (%.1f/day)  drained %.0f (%.1f/day)" % [
		w.money_injected, w.money_injected / float(days), w.money_drained, w.money_drained / float(days)])
	var tot: Dictionary = w.totals
	var names: Array = tot.keys()
	names.sort()
	var line := ""
	for n in names:
		line += "%s=%s  " % [str(n), str(tot[n])]
	print("counters: ", line)
	quit(0)
