class_name Traffic
extends RefCounted
## Phase E: ambient road traffic. Car positions are a pure function of the tick (no sim state, so saves and
## determinism are untouched); only crashes are real events, drawn from the seeded rng once per day.

const CARS := 8
const SPEED := 0.2          # tiles per tick
const CAR_HALF_LENGTH := 0.88
const ROAD_END_MARGIN := CAR_HALF_LENGTH + 0.08


## Build one lane centerline for every tile-wide strip in each configured road.
## A two-tile road therefore gets two opposing lanes, aligned to its real footprint.
static func build_lanes(roads: Array, _map_size: Vector2i) -> Array[Dictionary]:
	var lanes: Array[Dictionary] = []
	for raw in roads:
		var r: Array = raw
		var x := int(r[0])
		var y := int(r[1])
		var rw := int(r[2])
		var rh := int(r[3])
		if rw >= rh:
			for row in rh:
				lanes.append({
					"horizontal": true, "fixed": float(y + row) + 0.5,
					"direction": 1.0 if row % 2 == 0 else -1.0,
					"start": float(x), "length": float(rw),
				})
		else:
			for col in rw:
				lanes.append({
					"horizontal": false, "fixed": float(x + col) + 0.5,
					"direction": 1.0 if col % 2 == 0 else -1.0,
					"start": float(y), "length": float(rh),
				})
	return lanes


## Select a stable, central road intersection for the visual crash marker.
static func primary_crossing(roads: Array, map_size: Vector2i) -> Vector2:
	var horizontal: Array[Rect2i] = []
	var vertical: Array[Rect2i] = []
	for raw in roads:
		var r: Array = raw
		var rect := Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
		if rect.size.x >= rect.size.y:
			horizontal.append(rect)
		else:
			vertical.append(rect)
	var best := Vector2(float(map_size.x) * 0.5, float(map_size.y) * 0.5)
	var best_distance := INF
	var center := best
	for h in horizontal:
		for v in vertical:
			if h.position.x < v.end.x and v.position.x < h.end.x and h.position.y < v.end.y and v.position.y < h.end.y:
				var point := Vector2(float(v.position.x) + float(v.size.x) * 0.5, float(h.position.y) + float(h.size.y) * 0.5)
				var distance := point.distance_squared_to(center)
				if distance < best_distance:
					best_distance = distance
					best = point
	return best


## World position (tile units) and heading (radians around Y) of car i at a fractional tick.
static func car_at(i: int, t: float, lanes: Array[Dictionary]) -> Dictionary:
	if lanes.is_empty():
		return {"pos": Vector2.ZERO, "yaw": 0.0}
	var lane_index := int(floor(float(i) * float(lanes.size()) / float(CARS))) % lanes.size()
	var lane: Dictionary = lanes[lane_index]
	var length := float(lane["length"])
	var direction := float(lane["direction"])
	# Keep the full car body inside the road strip at both ends, not just its origin.
	var travel_length := maxf(length - ROAD_END_MARGIN * 2.0, 0.1)
	var distance := fposmod(float(i * 13 % 41) * 1.7 + t * SPEED * direction, travel_length)
	var along := float(lane["start"]) + ROAD_END_MARGIN + distance
	if bool(lane["horizontal"]):
		return {"pos": Vector2(along, float(lane["fixed"])), "yaw": PI * 0.5 * direction}
	return {"pos": Vector2(float(lane["fixed"]), along), "yaw": 0.0 if direction > 0.0 else PI}


static func daily(w: World) -> void:
	if w.rng.randf() >= 0.25:
		return
	var alive: Array[Citizen] = []
	for c in w.citizen_list:
		if c.alive and not Society.jailed(c, w):
			alive.append(c)
	if alive.is_empty():
		return
	var d: Citizen = alive[w.rng.randi_range(0, alive.size() - 1)]
	d.health = maxf(5.0, d.health - 15.0)
	d.add_memory(w.tick, "car_crash", -1, -1, -0.7, 0.8, w.mem_cap())
	w.crash_until = w.tick + 60
	w.count("crashes")
	w.log_event("traffic_event", d.id, "car_crash", "intersection", {"health": snappedf(d.health, 0.1)}, "warn")
