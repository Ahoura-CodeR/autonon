extends SceneTree
## Headless checks:  godot --headless --path . -s res://tests/run_tests.gd
## (run `godot --headless --path . --import` once first so class_name scripts are registered)

var failures := 0
var checks := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("  PASS  ", label)
	else:
		failures += 1
		print("  FAIL  ", label)


func _deep_equal(a: Variant, b: Variant, eps: float = 1e-6) -> bool:
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not _deep_equal(a[k], b[k], eps):
				return false
		return true
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _deep_equal(a[i], b[i], eps):
				return false
		return true
	if (typeof(a) == TYPE_FLOAT or typeof(a) == TYPE_INT) and (typeof(b) == TYPE_FLOAT or typeof(b) == TYPE_INT):
		return absf(float(a) - float(b)) <= eps
	return a == b


func _init() -> void:
	print("== CIVITAS headless tests ==")
	var cfg := World.load_config()
	_check(not cfg.is_empty(), "config loads")

	var w := World.new_game(1234, cfg)
	_check(w.citizen_list.size() == int(cfg["sim"]["population"]), "citizens spawned (%d)" % w.citizen_list.size())
	var doors_ok := true
	for b in w.building_list:
		if not w.reach.has(b.door):
			doors_ok = false
			print("    unreachable door: ", b.name)
	_check(doors_ok, "every building door is reachable on the nav grid")
	var spots_ok := true
	for b in w.building_list:
		if (b.type == "park" or b.type == "plaza" or b.type == "farm") and b.spots.is_empty():
			spots_ok = false
	_check(spots_ok, "open areas have reachable standing spots")

	# clock
	var t0 := w.tick
	w.run_ticks(120)
	_check(w.tick == t0 + 120, "clock advances one tick per call")

	# needs + movement
	var moved := 0
	var start_pos := {}
	for c in w.citizen_list:
		start_pos[c.id] = c.pos
	var h0 := {}
	for c in w.citizen_list:
		h0[c.id] = c.hunger
	w.run_ticks(60)
	for c in w.citizen_list:
		if c.pos != start_pos[c.id]:
			moved += 1
	_check(moved >= 3, "citizens move (%d moved)" % moved)
	var lower := 0
	for c in w.citizen_list:
		if c.hunger < h0[c.id]:
			lower += 1
	_check(lower >= 10, "hunger drops over time (%d citizens)" % lower)

	# 3 days
	w.eventlog.open("user://logs/test_events.jsonl")
	w.run_ticks(3 * 1440)
	for k in ["act_work", "act_sleep", "act_eat", "act_buy_food"]:
		_check(int(w.totals.get(k, 0)) > 0, "action executed at least once: %s (%d)" % [k, int(w.totals.get(k, 0))])
	_check(int(w.totals.get("interactions", 0)) > 5, "social interactions happen (%d)" % int(w.totals.get("interactions", 0)))
	var rels := 0
	for c in w.citizen_list:
		rels += c.rel.size()
	_check(rels > 10, "relationships exist (%d links)" % rels)
	_check(w.eventlog.entries.size() > 0, "event log has entries (%d)" % w.eventlog.entries.size())
	_check(w.history.size() >= 3, "daily snapshots recorded (%d)" % w.history.size())
	var drift := absf(w.total_money() - (w.initial_money + w.money_injected - w.money_drained))
	_check(drift < 0.01, "money is conserved (drift %.4f)" % drift)
	var finite := true
	for c in w.citizen_list:
		if is_nan(c.money) or is_nan(c.hunger) or is_nan(c.energy):
			finite = false
	_check(finite, "no NaN values in citizen state")

	# event log file
	w.eventlog.close()
	var f := FileAccess.open("user://logs/test_events.jsonl", FileAccess.READ)
	var parsed := 0
	var bad := 0
	if f != null:
		while not f.eof_reached():
			var line := f.get_line()
			if line.strip_edges() == "":
				continue
			if typeof(JSON.parse_string(line)) == TYPE_DICTIONARY:
				parsed += 1
			else:
				bad += 1
	_check(parsed > 0 and bad == 0, "JSONL log is valid (%d lines)" % parsed)

	# determinism
	var a := World.new_game(99, cfg)
	var b := World.new_game(99, cfg)
	a.run_ticks(2000)
	b.run_ticks(2000)
	_check(JSON.stringify(a.to_dict(), "", true) == JSON.stringify(b.to_dict(), "", true), "same seed gives identical state after 2000 ticks")

	# shifts: config mixes hours and minutes, both must end up in minutes
	var bad_shift := ""
	for bs in a.building_list:
		if bs.job_cap > 0 and (bs.shift_start < 0 or bs.shift_end > 1440 or bs.shift_end <= bs.shift_start):
			bad_shift += "%s(%d-%d) " % [bs.name, bs.shift_start, bs.shift_end]
	_check(bad_shift == "", "every shift is in minutes and valid %s" % bad_shift)
	var open_buildings := 0
	var working := 0
	for c in a.citizen_list:
		if c.job < 0:
			continue
		var jb: Building = a.buildings[c.job]
		var mid := jb.shift_start + (jb.shift_end - jb.shift_start) / 2
		if jb.in_shift(mid, 0):
			open_buildings += 1
		if int(c.stats.get("earned_yesterday", 0.0) * 10.0) > 0:
			working += 1
	_check(open_buildings >= 5, "shifts are open at their midpoint (%d of them)" % open_buildings)
	_check(working >= 3, "employed citizens actually earn a wage (%d earned yesterday)" % working)

	# society: election + arrest
	var sw := World.new_game(77, cfg)
	sw.run_ticks(World.TICKS_PER_DAY * 9)
	_check(sw.gov.has("mayor") and sw.citizens.has(int(sw.gov["mayor"])), "a mayor was elected by day 9")
	var thief: Citizen = sw.citizen_list[0]
	thief.alive = true
	thief.age = 30
	thief.health = 100.0
	var before := thief.money
	for i in 30:
		Society.arrest(sw, thief, "test", 1.0)
		if str(thief.act.get("type", "")) == "attend":
			break
	# A sentence is walked, not teleported: the convict is locked up when he really reaches the prison.
	thief.pos = (sw.first_of_type("prison") as Building).door
	for i in 10:
		Actions.tick(thief, sw)
		if Society.jailed(thief, sw):
			break                     # the cell asserts itself; another tick would idle him again
	_check(Society.jailed(thief, sw) and thief.state == "jailed", "arrest jails the culprit once he reaches the prison")
	var sentence_end := thief.jail_until
	sw.run_ticks(sentence_end - sw.tick + 2)
	_check(thief.jail_until != sentence_end and thief.state != "jailed" or Society.jailed(thief, sw) and thief.jail_until > sentence_end,
		"sentence ends with release (or a fresh arrest) [alive=%s state=%s jail_until=%d end=%d tick=%d]" % [
			str(thief.alive), thief.state, thief.jail_until, sentence_end, sw.tick])

	var ca: Citizen = sw.citizen_list[3]
	var cb: Citizen = sw.citizen_list[4]
	ca.spouse = -1; cb.spouse = -1; ca.age = 30; cb.age = 30
	ca.relation(cb.id)["fr"] = 80.0
	cb.relation(ca.id)["fr"] = 80.0
	sw.pair_flags[Social.pair_key(ca.id, cb.id)] = {"love": true}
	_check(Society.try_marry(sw, ca, cb, 1.0) and ca.spouse == cb.id and cb.spouse == ca.id, "marriage links both partners")
	cb.alive = false
	Society._family(sw)
	_check(ca.spouse == -1, "widow is freed when the spouse dies")
	cb.alive = true

	var tn: Citizen = sw.citizen_list[5]
	var old_home := tn.home
	tn.arrears = 1000.0
	Society._housing(sw)
	_check(tn.home != old_home and sw.buildings[tn.home].residents.has(tn.id) and not sw.buildings[old_home].residents.has(tn.id), "eviction moves the tenant to another house")

	var traffic_lanes := Traffic.build_lanes(cfg.get("roads", []), w.map_size)
	var c0 := Traffic.car_at(0, 100.0, traffic_lanes)
	var c1 := Traffic.car_at(0, 100.0, traffic_lanes)
	var cw := Traffic.car_at(1, 100.0, traffic_lanes)
	_check(c0["pos"] == c1["pos"] and w.ground_at(floori((c0["pos"] as Vector2).x), floori((c0["pos"] as Vector2).y)) == 1 and cw["pos"] != c0["pos"], "car positions are deterministic and stay on configured road lanes")

	var mus := SoundSystem._make_music(false)
	_check(mus.data.size() == 8 * SoundSystem.RATE * 2 and mus.data.count(0) < mus.data.size(), "synth music has the expected length and is not silent")

	var fake: Array = [
		{"day": 1, "time": "10:00", "type": "social_event", "actor_name": "Aria", "action": "fell_in_love", "reason": "x", "details": {"with": "Sara"}},
		{"day": 2, "time": "11:00", "type": "social_event", "actor_name": "Sara", "action": "conflict_escalated", "reason": "y", "details": {"with": "Aria"}},
		{"day": 2, "time": "12:00", "type": "politics_event", "actor_name": "Aria", "action": "elected_mayor", "reason": "tight_race", "details": {}}]
	_check(Director.score(fake[2]) == 10 and Director.score(fake[0]) == 6, "director scores events (tight race bonus)")
	_check(Director.arcs(fake).size() == 1 and Director.arc_text(Director.arcs(fake)[0]) == "آریا و سارا: عاشق شدن، سپس مشاجره" and Director.arc_text_raw(Director.arcs(fake)[0]) == "Aria & Sara: fell_in_love > conflict_escalated", "director finds a two-step love arc (Persian and raw text)")
	_check(Director.day_md(fake, 2).contains("مشاجرهٔ جدی") and not Director.day_md(fake, 2).contains("آریا عاشق سارا شد"), "day timeline only has that day")

	# save / load
	_check(SaveSystem.save(a, "test_slot"), "save writes a file")
	var loaded := SaveSystem.load_slot("test_slot")
	_check(loaded != null, "save loads")
	if loaded != null:
		_check(_deep_equal(a.to_dict(), loaded.to_dict()), "loaded world equals saved world")
		a.run_ticks(400)
		loaded.run_ticks(400)
		var ma := Report.metrics(a)
		var ml := Report.metrics(loaded)
		_check(a.tick == loaded.tick and ma["pop"] == ml["pop"] and absf(ma["avg_money"] - ml["avg_money"]) < 5.0, "loaded world continues consistently (soft check)")

	# crisis event
	var e := World.new_game(7, cfg)
	e.cfg["sim"]["random_events"] = false      # isolate this check from random weather
	e.run_ticks(2 * 1440)
	var farm_before := e.first_of_type("farm").stock_of("produce")
	_check(e.trigger_event("food_shortage"), "food shortage can be triggered")
	_check(e.mod("farm_yield") < 0.5, "shortage lowers farm yield")
	_check(e.first_of_type("farm").stock_of("produce") < farm_before, "shortage reduces farm stock")
	e.run_ticks(6 * 1440)
	_check(e.active_events.is_empty() and e.mod("farm_yield") == 1.0, "shortage expires and modifiers reset")
	print(Report.build(e).substr(0, 1500))

	# long run without crashing
	var l := World.new_game(2026, cfg)
	l.run_ticks(7 * 1440)
	_check(l.history.size() >= 7, "7 simulated days complete")

	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
