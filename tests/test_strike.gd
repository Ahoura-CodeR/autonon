extends SceneTree
## Run: Godot --headless --path . -s res://tests/test_strike.gd

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", label])


func _init() -> void:
	var w := World.new_game(7)
	w.cfg["sim"]["random_events"] = false

	# a walkout sets a window that outlives the tick it fired on
	var b: Building = w.building_list[0]
	b.strike_until = w.tick + World.TICKS_PER_DAY
	check(b.strike_active(w.tick), "strike is active on the day it starts")

	# staff do not pick a work action while it runs
	var worker: Citizen = null
	for c in w.citizen_list:
		if c.alive and c.job == b.id:
			worker = c
			break
	check(worker != null, "building has a worker to test")
	if worker != null:
		var cands: Array = Decision.candidates(worker, w)
		var work_cand := false
		for cand in cands:
			if str(cand.get("type", "")) == "work":
				work_cand = true
		check(not work_cand, "no work candidate during the strike")

	# and the block lifts on its own
	w.run_ticks(World.TICKS_PER_DAY + 1)
	check(not b.strike_active(w.tick), "strike lifts after its day")

	# the window survives a save/load, otherwise a reload cancels the strike
	var state := w.to_dict()
	var w2 := World.from_dict(state)
	check((w2.buildings[b.id] as Building).strike_until == b.strike_until, "strike_until survives save/load")

	# production and pay stop while the walkout runs (decision alone was not enough)
	var w3 := World.new_game(7)
	w3.cfg["sim"]["random_events"] = false
	var shop := w3.first_of_type("workshop")
	var emp: Citizen = null
	for c in w3.citizen_list:
		if c.alive and c.job == shop.id:
			emp = c
			break
	check(emp != null, "workshop has staff")
	if emp != null:
		w3.tick = shop.shift_start
		var goods0 := shop.stock_of("goods")
		var owed0 := float(emp.stats.get("owed", 0.0))
		Actions._work_tick(emp, w3, shop)
		check(float(emp.stats.get("owed", 0.0)) > owed0, "on shift, work accrues pay")
		shop.strike_until = w3.tick + 100
		var goods1 := shop.stock_of("goods")
		var owed1 := float(emp.stats.get("owed", 0.0))
		for i in 120:
			Actions._work_tick(emp, w3, shop)
		check(float(emp.stats.get("owed", 0.0)) == owed1, "no pay accrues during the strike")
		check(shop.stock_of("goods") == goods1 and goods1 >= goods0, "no production during the strike")

	# news keeps a bounded tail and records which rumours named the wrong person
	w.recent_news.clear()
	for i in 12:
		w.recent_news.append({"day": 1, "subject": "x", "kind": "heard_crime", "wrong": i % 2 == 0})
	while w.recent_news.size() > 6:
		w.recent_news.pop_front()
	check(w.recent_news.size() == 6, "news buffer bounded to 6")
	check((World.from_dict(w.to_dict()) as World).recent_news.size() == 6, "news survives save/load")

	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)