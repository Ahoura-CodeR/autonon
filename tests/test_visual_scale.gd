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
	_check(WorldScale.vehicle_fits_lane(), "vehicle wheel-to-wheel width fits inside one traffic lane")
	_check(WorldScale.VEHICLE_OVERALL_LENGTH > WorldScale.VEHICLE_OVERALL_WIDTH * 1.8, "vehicle length-to-width ratio reads as a compact road car")
	_check(WorldScale.VEHICLE_OVERALL_HEIGHT > 0.55 and WorldScale.VEHICLE_OVERALL_HEIGHT < 0.85, "vehicle vertical scale stays below typical building floor height")
	_check(Traffic.ROAD_END_MARGIN > Traffic.CAR_HALF_LENGTH, "traffic center path leaves enough room for the full car body at road ends")

	var cfg := World.load_config()
	var world := World.new_game(73021, cfg)
	var lots_valid := true
	var min_porch_clearance := INF
	var lanes := Traffic.build_lanes(cfg.get("roads", []), world.map_size)
	var cars_fit_roads := true
	for sample_tick in range(0, 300, 7):
		for car_index in Traffic.CARS:
			var state := Traffic.car_at(car_index, float(sample_tick), lanes)
			var lane: Dictionary = lanes[int(floor(float(car_index) * float(lanes.size()) / float(Traffic.CARS))) % lanes.size()]
			var car_pos: Vector2 = state["pos"]
			var axis_pos := car_pos.x if bool(lane["horizontal"]) else car_pos.y
			if axis_pos - Traffic.CAR_HALF_LENGTH < float(lane["start"]) or axis_pos + Traffic.CAR_HALF_LENGTH > float(lane["start"]) + float(lane["length"]):
				cars_fit_roads = false
	_check(cars_fit_roads, "full vehicle bodies remain inside road endpoints over sampled traffic cycles")
	for b in world.building_list:
		if b.type in ["park", "plaza", "farm"] or not b.solid_rect.has_area():
			continue
		var facade_depth := float(b.solid_rect.size.y) * 0.86
		var clearance := WorldScale.front_clearance(float(b.zone.size.y), facade_depth)
		var porch := WorldScale.bounded_front_extension(float(b.zone.size.y), facade_depth, 0.28)
		min_porch_clearance = minf(min_porch_clearance, clearance)
		if porch > clearance + 0.0001:
			lots_valid = false
	_check(lots_valid, "porch projection is bounded by every solid building lot")
	_check(min_porch_clearance > 0.0, "all solid building lots retain a safe facade margin")
	print("== %d checks, %d failures ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
