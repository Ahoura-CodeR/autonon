extends SceneTree
## The hill ring around the map: deterministic, outside the map, inside the ground ring, and never
## near enough to a 95 m free camera to rise over the near rooftops.

var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)
	else:
		print("ok   ", label)

func _init() -> void:
	var ms := Vector2(64, 64)
	var half := ms * 0.5
	var a := CityView.hill_specs(ms)
	var b := CityView.hill_specs(ms)
	check(a.size() == CityView.HILL_COUNT, "hill count is %d" % CityView.HILL_COUNT)
	check(JSON.stringify(a) == JSON.stringify(b), "hill placement is deterministic")
	var outside := true
	var clear := true
	var ring := true
	var near := true
	var shaped := true
	for s in a:
		var d := Vector2(float(s["x"]), float(s["z"])) - half
		var h := float(s["h"])
		var r := float(s["r"])
		if absf(d.x) < half.x and absf(d.y) < half.y:
			outside = false
		# distance from the hill centre to the nearest point of the map rectangle
		var gap := Vector2(maxf(absf(d.x) - half.x, 0.0), maxf(absf(d.y) - half.y, 0.0))
		if gap.length() < r:
			clear = false
		if gap.length() > CityView.HILL_FAR:
			near = false
		if d.length() + r > half.x + 300.0:
			ring = false
		if h < CityView.HILL_MIN_H or h > CityView.HILL_MAX_H or r <= 0.0:
			shaped = false
	check(outside, "every hill sits outside the map rectangle")
	check(clear, "no hill body overlaps the map rectangle")
	check(near, "every hill is inside the %.0f m band the wide shot can see" % CityView.HILL_FAR)
	check(ring, "every hill sits inside the 300 m ground ring")
	check(shaped, "heights and radii are in range")
	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
