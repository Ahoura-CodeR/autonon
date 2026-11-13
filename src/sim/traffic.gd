class_name Traffic
extends RefCounted
## Phase E: ambient road traffic. Car positions are a pure function of the tick (no sim state, so saves and
## determinism are untouched); only crashes are real events, drawn from the seeded rng once per day.

const CARS := 8
const SPEED := 0.2          # tiles per tick
const LANES := [            # [horizontal?, fixed coordinate, direction, road length]
	[true, 15.5, 1.0, 48.0], [true, 16.5, -1.0, 48.0],
	[false, 23.5, 1.0, 32.0], [false, 24.5, -1.0, 32.0],
]
const CROSSING := Vector2(24.0, 16.0)


## World position (tile units) and heading (radians around Y) of car i at a fractional tick.
static func car_at(i: int, t: float) -> Dictionary:
	var lane: Array = LANES[i % 4]
	var len: float = lane[3]
	var s := fposmod(float(i * 13 % 41) * 1.7 + t * SPEED * float(lane[2]), len)
	if bool(lane[0]):
		return {"pos": Vector2(s, lane[1]), "yaw": PI * 0.5 * float(lane[2])}
	return {"pos": Vector2(lane[1], s), "yaw": 0.0 if float(lane[2]) > 0.0 else PI}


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
