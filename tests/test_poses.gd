extends SceneTree
## Every pose the catalogue names must be one the rig actually draws. An unknown name falls through
## to `idle` in _pose(), so a typo in data/activities.json costs an activity its look without
## failing anything else. Run: godot --headless --path . -s res://tests/test_poses.gd

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", label])


func _init() -> void:
	var acts: Array = Activities.all()
	check(acts.size() == 69, "catalogue still holds 69 activities (%d)" % acts.size())

	var unknown: Array[String] = []
	var to_idle: Array[String] = []
	var seen := {}
	for a in acts:
		var def: Dictionary = a
		var aid := str(def.get("id", ""))
		var named := str(def.get("pose", ""))
		var drawn := CityActors3D.rendered_pose(named)
		seen[drawn] = true
		if not (named in CityActors3D.POSES) and not (named in ["sit", "study", "drive", "cook", "work", "shop", "talk", "pray"]):
			unknown.append("%s:%s" % [aid, named])
		if drawn == "idle" and named != "idle":
			to_idle.append("%s:%s" % [aid, named])
	check(unknown.is_empty(), "every named pose is a real rig pose%s" % ("" if unknown.is_empty() else " -> " + ", ".join(unknown)))
	check(to_idle.is_empty(), "no activity silently degrades to idle%s" % ("" if to_idle.is_empty() else " -> " + ", ".join(to_idle)))

	# The phase-A moments must not share a pose with the crowd: these are the ones the audit found
	# unreadable. Mapping is asserted explicitly so a catalogue edit cannot quietly undo it.
	var want := {
		"steal": "sneak_grab", "pickpocket": "sneak_grab", "arson": "crouch_light",
		"gift": "offer", "scam": "offer", "bribe": "offer",
		"date": "lean_love", "confess_love": "lean_love", "kiss": "kiss",
		"argue": "point_argue", "funeral": "kneel_cry",
	}
	for aid in want:
		var def2: Dictionary = Activities.get_def(str(aid))
		check(CityActors3D.rendered_pose(str(def2.get("pose", ""))) == str(want[aid]),
			"%s still reads as %s" % [aid, want[aid]])

	check(seen.has("sneak_grab") and seen.has("kneel_cry"), "the new poses are actually reached by the catalogue")
	check(CityActors3D.POSES.has("pickpocket_react"), "pickpocket victim reaction is a registered rig pose")
	check(CityActors3D.rendered_pose("pickpocket_react") == "pickpocket_react",
		"pickpocket victim reaction does not fall back to idle")
	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
