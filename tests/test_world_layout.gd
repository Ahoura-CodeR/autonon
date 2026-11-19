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
	var cfg := World.load_config()
	var world := World.new_game(73021, cfg)
	var issues := world.layout_issues()
	_check(issues.is_empty(), "building footprints do not overlap roads, each other, or map bounds")
	for issue in issues:
		print("    layout issue: ", issue)

	var lanes := Traffic.build_lanes(cfg.get("roads", []), world.map_size)
	_check(lanes.size() == 12, "all configured road strips produce lane centerlines")
	var cars_on_roads := true
	for i in Traffic.CARS:
		var car := Traffic.car_at(i, 123.0, lanes)
		var p: Vector2 = car["pos"]
		var tile := Vector2i(floori(p.x), floori(p.y))
		if world.ground_at(tile.x, tile.y) != 1:
			cars_on_roads = false
			print("    car %d outside road at %s" % [i, p])
	_check(cars_on_roads, "every traffic vehicle remains on a road tile")

	var crossing := Traffic.primary_crossing(cfg.get("roads", []), world.map_size)
	_check(world.ground_at(floori(crossing.x), floori(crossing.y)) == 1, "crash marker is placed on a real road intersection")
	var benches_inside := true
	for b in world.building_list:
		if b.type != "park" and b.type != "plaza":
			continue
		for offset in CityView.open_space_bench_positions(b.zone):
			if absf(offset.x) + 0.5 > float(b.zone.size.x) * 0.5 or absf(offset.y) + 0.2 > float(b.zone.size.y) * 0.5:
				benches_inside = false
	_check(benches_inside, "park and plaza benches stay within their lot boundaries")
	print("== %d checks, %d failures ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
