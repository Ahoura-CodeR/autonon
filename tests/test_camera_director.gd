extends SceneTree
## Director camera (phase 4): weight order, per-citizen cooldown, stale drop, no back-to-back
## repeat, the lock, manual J/K stepping, and — over five simulated days at a 1x clock — no
## recorded must-see event lost except by its own cooldown.
## Run: godot --headless --path . -s res://tests/test_camera_director.gd

var checks := 0
var failures := 0
var _done := false

var _cam: CameraRig
var _w: World
var _eligible := 0
var _events := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", label])


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	_unit()
	_five_days()
	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
	return true


func _unit() -> void:
	var cam := CameraRig.new()
	cam.must_see = {
		"kiss": {"w": 10, "min": 1.0, "max": 2.0, "cool": 100},
		"steal": {"w": 6, "min": 1.0, "max": 2.0, "cool": 0},
		"argue": {"w": 4, "min": 1.0, "max": 2.0, "cool": 0},
	}
	cam.stale_seconds = 1000.0
	check(cam.push_event({"action": "argue", "actor": "npc_1"}, Vector3(1, 0, 1), 9.0, 10), "argue queued")
	check(cam.push_event({"action": "steal", "actor": "npc_2"}, Vector3(2, 0, 2), 12.0, 10), "steal queued")
	check(cam.push_event({"action": "kiss", "actor": "npc_3"}, Vector3(3, 0, 3), 9.0, 10), "kiss queued")
	check(not cam.push_event({"action": "wander", "actor": "npc_4"}, Vector3.ZERO, 9.0, 10), "an action not in the config is refused")
	check(cam.queue_size() == 3, "three shots waiting")
	check(not cam.push_event({"action": "kiss", "actor": "npc_3"}, Vector3(3, 0, 3), 9.0, 50), "same citizen inside its cooldown is refused")
	check(cam.push_event({"action": "kiss", "actor": "npc_3"}, Vector3(3, 0, 3), 9.0, 200), "and accepted once the cooldown has passed")

	cam._director_step(5.0)
	check(cam.director_shots() == 1 and cam.last_action() == "kiss", "the heaviest shot goes first")
	check(cam.focus_dist == 9.0, "and the camera moved to its framing distance")
	cam._director_step(5.0)
	check(cam.last_action() != "kiss", "the same citizen is not shown twice in a row")

	cam.toggle_lock()
	var held := cam.director_shots()
	cam._director_step(60.0)
	check(cam.director_shots() == held, "a locked camera holds its shot")
	cam.toggle_lock()
	cam._director_step(60.0)
	check(cam.director_shots() == held + 1, "and resumes when unlocked")

	cam.stale_seconds = -1.0
	cam.push_event({"action": "argue", "actor": "npc_9"}, Vector3.ZERO, 9.0, 9999)
	check(cam.queue_size() == 0, "stale shots are dropped, not cut to")
	cam.stale_seconds = 1000.0

	cam.push_event({"action": "argue", "actor": "npc_11"}, Vector3.ZERO, 9.0, 10000)
	cam.push_event({"action": "steal", "actor": "npc_12"}, Vector3.ZERO, 9.0, 10000)
	check(cam.step_event(1) == "steal", "J takes the next shot by hand, ignoring the dwell")
	check(cam.step_event(-1) != "", "K steps back to the shot before it")
	cam.free()


func _on_event(e: Dictionary) -> void:
	_events += 1
	var c: Citizen = _w.citizens.get(int(str(e.get("actor", "npc_-1")).trim_prefix("npc_")))
	if c == null or not c.alive or c.inside:
		return
	if _cam.push_event(e, Vector3(c.pos.x + 0.5, 0.0, c.pos.y + 0.5), 9.0, _w.tick):
		_eligible += 1


func _five_days() -> void:
	var cfg: Dictionary = World.load_config()
	var must: Dictionary = cfg.get("camera", {}).get("must_see", {})
	check(must.size() >= 10, "config.camera.must_see lists %d events" % must.size())

	var w := World.new_game(7)
	w.cfg["sim"]["random_events"] = false
	var cam := CameraRig.new()
	cam.must_see = must
	cam.stale_seconds = 100000.0     # the real window is asserted above; nothing may vanish here
	cam.world_size = Vector2(w.map_size)
	_cam = cam
	_w = w
	_eligible = 0
	_events = 0
	w.event_logged.connect(_on_event)
	var per_tick := float(w.cfg["sim"]["seconds_per_tick"])
	for day in 5:
		for i in 1440:
			w.tick_once()
			cam._director_step(per_tick)
	w.event_logged.disconnect(_on_event)
	var shots := cam.director_shots()
	var left := cam.queue_size()
	print("    five days: %d logged events, %d eligible for a shot, %d taken, %d still queued" % [_events, _eligible, shots, left])
	check(_eligible > 0, "the run really produced must-see events (%d)" % _eligible)
	check(shots + left == _eligible, "no recorded event was lost except by cooldown (taken %d + queued %d == %d)" % [shots, left, _eligible])
	check(left <= 2, "the queue drains at a 1x clock (%d left)" % left)
	cam.free()