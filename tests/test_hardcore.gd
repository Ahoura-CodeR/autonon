extends SceneTree
## Run: godot --headless --path . -s res://tests/test_hardcore.gd
## Hardcore profile: no safety valves, so a famine can really empty the city.
## Prints the collapse timeline: first death, half population, zero population (or "survived").

const SEED := 7
const DAYS := 40

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", label])


func _famine_run(profile: String) -> Dictionary:
	var w := World.new_game(SEED)
	w.cfg["sim"]["random_events"] = false      # the famine is the only external shock
	w.set_profile(profile)
	w.trigger_event("food_shortage", float(DAYS))
	var start := Demography.alive_count(w)
	var first_death := -1
	var half := -1
	var zero := -1
	var max_daily_deaths := 0
	var prev_deaths := 0
	for d in range(1, DAYS + 1):
		w.run_ticks(World.TICKS_PER_DAY)
		var deaths := int(w.totals.get("deaths", 0))
		max_daily_deaths = maxi(max_daily_deaths, deaths - prev_deaths)
		prev_deaths = deaths
		var alive := Demography.alive_count(w)
		if first_death < 0 and deaths > 0:
			first_death = d
		if half < 0 and alive * 2 <= start:
			half = d
		if zero < 0 and alive == 0:
			zero = d
	return {"w": w, "start": start, "first_death": first_death, "half": half, "zero": zero,
		"max_daily_deaths": max_daily_deaths, "end": Demography.alive_count(w)}


func _init() -> void:
	# knobs resolve per profile
	var b := World.new_game(SEED)
	check(b.death_cap() == 2 and b.min_pop() == 12, "balanced keeps death cap 2 and min_population 12")
	check(b.valve("compensatory_migration") and b.valve("drama_pulse"), "balanced keeps migration and drama pulse")
	check(not b.set_profile("no_such_profile"), "unknown profile is refused")
	check(b.set_profile("hardcore"), "hardcore profile exists")
	check(b.death_cap() >= 9999 and b.min_pop() == 0, "hardcore: no death cap, min_population 0")
	check(not b.valve("compensatory_migration") and not b.valve("drama_pulse"), "hardcore: no migration, no drama pulse")
	check(int(b.drama("max_daily_crimes", 0)) >= 9999, "hardcore: no crime cap")

	# 40-day famine, same seed, both profiles
	var hc := _famine_run("hardcore")
	print("  hardcore  start %d  first_death day %s  half day %s  zero day %s  end alive %d" % [
		hc["start"], str(hc["first_death"]) if hc["first_death"] >= 0 else "none",
		str(hc["half"]) if hc["half"] >= 0 else "none",
		str(hc["zero"]) if hc["zero"] >= 0 else "survived", hc["end"]])
	var hw: World = hc["w"]
	check(int(hw.totals.get("migrants", 0)) == 0, "hardcore: no compensating migrants")
	var bal := _famine_run("balanced")
	print("  balanced  start %d  first_death day %s  half day %s  zero day %s  end alive %d  max deaths/day %d" % [
		bal["start"], str(bal["first_death"]) if bal["first_death"] >= 0 else "none",
		str(bal["half"]) if bal["half"] >= 0 else "none",
		str(bal["zero"]) if bal["zero"] >= 0 else "survived", bal["end"], bal["max_daily_deaths"]])
	check(int(bal["end"]) >= 1, "balanced: the city is still populated after the famine")
	check(int(hc["end"]) <= int(bal["end"]), "hardcore ends no better off than balanced")

	# a dead city must not crash the sim, and says so once
	var e := World.new_game(SEED)
	e.cfg["sim"]["random_events"] = false
	e.set_profile("hardcore")
	for c in e.citizen_list:
		c.die(e, "test")
	check(Demography.alive_count(e) == 0, "everyone is dead")
	e.run_ticks(World.TICKS_PER_DAY * 3)
	check(Demography.alive_count(e) == 0, "empty city stays empty (no migration)")
	var empties := 0
	for entry in e.eventlog.entries:
		if str((entry as Dictionary).get("action", "")) == "city_empty":
			empties += 1
	check(empties == 1, "'city_empty' logged exactly once")
	check(int(e.totals.get("city_empty", 0)) > 0, "city_empty day survives in totals (save/load)")
	var m := Report.metrics(e)
	check(int(m["pop"]) == 0, "report metrics work with zero population")

	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
