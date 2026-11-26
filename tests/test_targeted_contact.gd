extends SceneTree
## Acceptance for "every logged beat has a real other side", read back from the log the sim writes
## itself (no view, no guessing):
##   - every logged crime names the victim it acted on
##   - every arrest happens inside arm's reach of the officer who made it
##   - every love beat has its partner in the same place (or within 6 m)
## Run: godot --headless --path . -s res://tests/test_targeted_contact.gd -- --seed=7 --days=17

const CRIME_ACTS := ["pickpocket", "steal", "fight", "murder", "scam", "bribe", "arson", "vandalize"]
const LOVE_ACTS := ["date", "kiss", "confess_love"]

var failures := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		print("FAIL ", label)


func _init() -> void:
	var seed_value := 7
	var days := 17
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.get_slice("=", 1))
		elif a.begins_with("--days="):
			days = int(a.get_slice("=", 1))
	var w: World = World.new_game(seed_value)
	w.set_profile("story")
	var events: Array = []
	w.event_logged.connect(func(e: Dictionary) -> void: events.append(e))
	w.run_ticks(World.TICKS_PER_DAY * days)

	var crimes := 0
	var victimless := 0
	var unreachable := 0
	var arrests := 0
	var far_arrests := 0
	var worst_arrest := 0.0
	var beats := 0
	var lonely := 0
	var first_lonely: Dictionary = {}
	var aborted := 0
	var dispatched := 0
	var abort_reasons := {}
	for raw in events:
		var e: Dictionary = raw
		var action := str(e.get("action", ""))
		var details: Dictionary = e.get("details", {})
		if action in CRIME_ACTS:
			crimes += 1
			if int(details.get("partner_id", -1)) < 0:
				victimless += 1
			var reachable := bool(details.get("partner_same_place", false)) or float(details.get("partner_distance", 99.0)) <= 6.0
			if not reachable:
				unreachable += 1
		elif action == "arrested":
			arrests += 1
			var dist := float(details.get("distance", 99.0))
			worst_arrest = maxf(worst_arrest, dist)
			if dist > 1.5:
				far_arrests += 1
		elif action in LOVE_ACTS:
			beats += 1
			var together := bool(details.get("partner_same_place", false)) or float(details.get("partner_distance", 99.0)) <= 6.0
			if int(details.get("partner_id", -1)) < 0 or not together:
				lonely += 1
				if first_lonely.is_empty():
					first_lonely = details
		elif action == "contact_aborted":
			aborted += 1
			var key := "%s/%s" % [str(details.get("aid", "?")), str(e.get("reason", "?"))]
			abort_reasons[key] = int(abort_reasons.get(key, 0)) + 1
		elif action == "dispatched":
			dispatched += 1

	_check(victimless == 0, "every logged crime names its victim (%d crimes, %d without)" % [crimes, victimless])
	_check(unreachable == 0, "every crime victim is within reach in the log (%d crimes, %d out of reach)" % [crimes, unreachable])
	_check(far_arrests == 0, "every arrest is within arm's reach (%d arrests, worst %.1f m)" % [arrests, worst_arrest])
	_check(beats > 0 and lonely == 0, "every love beat has its partner there (%d beats, %d alone; first offender %s)" % [beats, lonely, str(first_lonely)])
	print("== seed %d, %d days: crimes %d, officer dispatched %d, arrests %d, love beats %d, chases aborted %d, failures %d ==" % [
		seed_value, days, crimes, dispatched, arrests, beats, aborted, failures])
	var keys := abort_reasons.keys()
	keys.sort()
	for k in keys:
		print("   aborted %s x%d" % [k, int(abort_reasons[k])])
	quit(1 if failures else 0)
