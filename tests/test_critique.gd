extends SceneTree
## Run: godot --headless --path . -s res://tests/test_critique.gd
## Two claims from the review: a striker must leave the work action (not just stop
## producing), and a save file that parses but is incomplete must not crash the load.

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  %s  %s" % ["PASS" if ok else "FAIL", label])


func _init() -> void:
	# --- claim 1: strike cancels the work action and the shop stops counting as staffed
	var w := World.new_game(7)
	w.cfg["sim"]["random_events"] = false
	var shop := w.first_of_type("workshop")
	var emp: Citizen = null
	for c in w.citizen_list:
		if c.alive and c.job == shop.id:
			emp = c
			break
	check(emp != null, "workshop has staff")
	if emp != null:
		w.tick = shop.shift_start
		emp.pos = shop.door   # begin() walks to the door first; standing on it arrives at once
		emp.prev_pos = shop.door
		Actions.begin(emp, w, {"type": "work", "building": shop.id})
		check(emp.state == "acting" and str(emp.act.get("type", "")) == "work", "worker reaches the work action")
		shop.strike_until = w.tick + World.TICKS_PER_DAY
		Actions.tick(emp, w)
		check(emp.act.is_empty() and emp.state != "acting", "strike cancels the work action")
		# present_workers is recomputed from the action, so the shop must no longer be staffed
		for c2 in w.citizen_list:
			if c2.alive:
				Agent.step(c2, w)
		w.tick_once()
		check(shop.present_workers == 0, "a struck shop is not counted as staffed")

	# --- claim 2: truncated or incomplete save must load as null, not crash
	var f := FileAccess.open("user://saves/quicksave.json", FileAccess.WRITE)
	f.store_string('{"version": 1, "world": {"seed": "7"}}')
	f.close()
	var loaded := SaveSystem.load_slot()
	check(loaded == null, "a save missing required fields is rejected")
	check(SaveSystem.load_slot() == null, "the same bad save never half-loads")

	var f2 := FileAccess.open("user://saves/quicksave.json", FileAccess.WRITE)
	f2.store_string('{"version": 1, "world": {"seed": "7", "rng_state": "1", "tick": 0, "buildings": [], "citizens": [], "deco')
	f2.close()
	check(SaveSystem.load_slot() == null, "a truncated save is rejected")

	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
