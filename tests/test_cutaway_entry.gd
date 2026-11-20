extends SceneTree

var failures := 0
var checks := 0

func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("  PASS  ", label)
	else:
		failures += 1
		print("  FAIL  ", label)

func _init() -> void:
	var ids := [7, 2, 11, 4]
	var offsets := CityActors3D.approach_queue_offsets(ids)
	_check(offsets.size() == ids.size(), "every citizen gets an entrance queue offset")
	var unique := {}
	var bounded := true
	for id in ids:
		var offset: Vector2 = offsets[id]
		var key := "%.5f|%.5f" % [offset.x, offset.y]
		unique[key] = true
		bounded = bounded and absf(offset.length() - 0.62) < 0.0001
	_check(unique.size() == ids.size(), "entrance queue offsets do not overlap")
	_check(bounded, "entrance queue offsets stay on the configured radius")
	_check(offsets == CityActors3D.approach_queue_offsets(ids), "entrance queue assignment is deterministic")
	_check(CityActors3D.approach_queue_offsets(ids) == CityActors3D.approach_queue_offsets([11, 7, 4, 2]), "citizen input order does not change queue positions")
	print("== %d checks, %d failures ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
