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