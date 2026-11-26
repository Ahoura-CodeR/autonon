extends SceneTree
## Phase 6: the act rules data/story_acts.json describes, and the story profile's day ramp.
## Run: godot --headless --path . -s res://tests/test_story_acts.gd

var checks := 0
var failures := 0
var _done := false


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", label])


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	_rules()
	_ramp()
	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
	return true


func _entry(day: int, action: String, actor := "npc_01", reason := "") -> Dictionary:
	return {"day": day, "action": action, "actor": actor, "reason": reason, "type": "event", "details": {}}


## A log that plays all five acts in order: calm, job loss then a bond, the same person going broke
## and stealing, the city reacting, then the arrest and the courtroom, which is this project's
## substitute for the disaster act (no seed had a murder or a fire; see data/story_acts.json).
func _good() -> Array:
	return [
		_entry(2, "day_summary", "world"),
		_entry(4, "lost_job", "npc_01"),
		_entry(6, "date", "npc_01"),
		_entry(7, "low_funds", "npc_01", "expenses_exceed_income"),
		_entry(9, "steal", "npc_01", "for_hunger_and_broke"),
		_entry(11, "arrested", "npc_01"),
		_entry(12, "arrested", "npc_04"),
		_entry(14, "trial_verdict", "npc_04"),
	]


func _rules() -> void:
	var cfg := StoryActs.load_config()
	check((cfg.get("acts", []) as Array).size() == 5, "story_acts.json defines five acts")

	var good := StoryActs.judge(_good(), cfg)
	check(bool(good["ok"]), "a log that plays all five acts passes: %s" % StoryActs.report(good))
	check((good["peaks"] as Array) == [9, 14], "the peaks are the theft and the fire: %s" % str(good["peaks"]))

	var log := _good()
	log.insert(1, _entry(2, "arrested", "npc_03"))
	var v := StoryActs.judge(log, cfg)
	check(int(v["failed"][0]) == 1, "an arrest in the quiet days breaks act 1")

	log = _good()
	log[2] = _entry(4, "date", "npc_01")            # same day as the job loss
	v = StoryActs.judge(log, cfg)
	check(not bool(v["ok"]) and int(v["failed"][0]) == 2, "a bond on the same day as the job loss breaks act 2")

	log = _good()
	log[4] = _entry(9, "steal", "npc_02", "for_hunger_and_broke")
	v = StoryActs.judge(log, cfg)
	check(not bool(v["ok"]) and int(v["failed"][0]) == 3, "a theft by somebody else breaks act 3 (same_actor_as)")

	log = _good()
	log[4] = _entry(9, "steal", "npc_01", "bored")
	v = StoryActs.judge(log, cfg)
	check(not bool(v["ok"]) and int(v["failed"][0]) == 3, "a theft that was not for need breaks act 3 (reason_like)")

	var tight := cfg.duplicate(true)
	tight["min_peak_gap_days"] = 8
	v = StoryActs.judge(_good(), tight)
	check(not bool(v["gap_ok"]) and (v["failed"] as Array).is_empty(), "peaks too close break the run even with every act green")

	# The acts are sequential: act 2 late enough pushes act 3 out of its window.
	log = _good()
	log[2] = _entry(8, "date", "npc_01")
	v = StoryActs.judge(log, cfg)
	check(not bool(v["ok"]), "an act satisfied late pushes the next one out of its window (%s)" % StoryActs.report(v))

	# Act 5 is the arrest and the courtroom, not "somebody was hungry": hunger_crisis is one citizen with
	# an empty stomach, it fires in nearly every run, and it was quietly satisfying the old act 5.
	log = _good()
	log.pop_back()
	log.pop_back()
	log.append(_entry(14, "hunger_crisis", "npc_01"))
	v = StoryActs.judge(log, cfg)
	check(not bool(v["ok"]) and (v["failed"] as Array).has(5), "a hungry citizen is not the fifth act")

	log = _good()
	log.pop_back()                                   # the verdict goes, the arrest stays
	v = StoryActs.judge(log, cfg)
	check(not bool(v["ok"]) and (v["failed"] as Array).has(5), "an arrest with no courtroom does not close the fifth act")


func _ramp() -> void:
	var w := World.new_game(7)
	check(w.set_profile("story"), "the story profile exists")
	check(w.ramp_factor() == 0.2, "story opens at a fifth of the crime rate (day 1)")
	check(is_equal_approx(w.drama("crime_mult"), 0.2), "crime_mult is scaled by the ramp")
	check(is_equal_approx(w.drama("event_mult"), 0.2), "event_mult is scaled by the ramp")
	var base: float = float(World.load_config().get("drama", {}).get("arrest_base_chance", 0.12))
	check(is_equal_approx(w.drama("arrest_base_chance", 0.12), base), "keys outside the ramp are untouched (the ramp must not scale them)")
	check(int(w.drama("max_daily_crimes", 2.0)) == 0, "day 1 allows no crime at all, which is what act 1 needs")
	w.run_ticks(World.TICKS_PER_DAY * 4)
	check(w.ramp_factor() == 0.6, "day 5 is at 0.6")
	w.run_ticks(World.TICKS_PER_DAY * 5)
	check(w.ramp_factor() == 1.0, "day 10 reaches full strength")
	check(int(w.drama("max_daily_crimes", 2.0)) == 2, "and day 10 gets the whole daily crime budget back")

	var b := World.new_game(7)
	check(b.set_profile("balanced"), "balanced still exists")
	b.run_ticks(World.TICKS_PER_DAY * 9)
	check(b.ramp_factor() == 1.0, "balanced has no ramp")
	check(is_equal_approx(b.drama("crime_mult"), 1.0), "and balanced is exactly what it was")