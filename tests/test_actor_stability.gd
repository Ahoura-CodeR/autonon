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
	var room := Rect2i(10, 12, 6, 5)
	var occupied := {}
	var positions_inside := true
	for i in range(18):
		var slot: Array = CityActors3D.overflow_station_slot(i, room, "sit")
		var key := "%.4f|%.4f" % [float(slot[0]), float(slot[1])]
		if occupied.has(key):
			positions_inside = false
		occupied[key] = true
		if absf(float(slot[0])) > 0.36 or absf(float(slot[1])) > 0.36:
			positions_inside = false
	_check(positions_inside, "overflow interior stations remain bounded and do not exactly overlap")
	_check(CityActors3D.overflow_station_slot(7, room, "sit") == CityActors3D.overflow_station_slot(7, room, "sit"), "overflow station assignment is deterministic")
	var queue_ids: Array = [8, 2, 5, 1, 7, 4]
	var queue := CityActors3D.approach_queue_offsets(queue_ids)
	var queue_positions := {}
	var queue_valid := true
	for citizen_id in queue_ids:
		var offset: Vector2 = queue[citizen_id]
		var key := "%.4f|%.4f" % [offset.x, offset.y]
		if queue_positions.has(key) or not is_equal_approx(offset.length(), 0.62) or offset.y <= 0.0:
			queue_valid = false
		queue_positions[key] = true
	_check(queue_valid, "shared entrance queue gives each citizen a distinct staging offset outside the front facade")
	_check(queue[1] == CityActors3D.approach_queue_offsets(queue_ids)[1], "entrance queue offsets are deterministic")
	print("== %d checks, %d failures ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
