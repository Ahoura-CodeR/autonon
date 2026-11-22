class_name CameraRig
extends Camera3D
## Perspective city camera with four modes: free, follow a citizen, slow aerial orbit,
## and a director that drifts to whatever is interesting right now. Presentation only.

enum Mode {FREE, FOLLOW, ORBIT, DIRECTOR}

const MODE_NAMES := ["Free", "Follow", "Orbit", "Director"]
const PITCH_UP := 0.86          # eye height per unit of distance (about 52 degrees down)
const PITCH_BACK := 0.60
const MIN_DIST := 9.0
const MAX_DIST := 95.0
const SHOT_SECONDS := 7.0
const DIRECTOR_MIN_EYE := 14.0  # metres: below this the director's eye sits inside the building it films

var mode: int = Mode.FREE
var focus_dist := 38.0
var follow_pos_provider: Callable = Callable()
var interest_provider: Callable = Callable()
var world_size := Vector2(48, 32)
var dof_enabled := false

## Director shot queue (phase 4). `must_see` is filled from data/config.json: action -> weight,
## min/max dwell in seconds, a per-citizen cooldown in sim minutes and an optional "framing".
var must_see: Dictionary = {}
var stale_seconds := 20.0

var _queue: Array = []              # pending shots, highest weight first
var _history: Array = []            # shots already shown, so K can step back
var _cooldown: Dictionary = {}       # citizen id -> sim tick it may be on screen again
var _dwell := 0.0                    # seconds left on the current shot
var _locked := false                 # editor holds this frame until L again
var _last_actor := -1
var _last_action := ""
var _shots := 0

var _drag := false
var _goal := Vector3.ZERO       # look-at target the camera is heading to
var _look := Vector3.ZERO       # smoothed look-at target
var _cam_pos := Vector3.ZERO
var _dist := 38.0
var _orbit_angle := 0.0
var _shot_timer := 0.0
var _rng := RandomNumberGenerator.new()
var _attr: CameraAttributesPractical


func _ready() -> void:
	projection = Camera3D.PROJECTION_PERSPECTIVE
	fov = 42.0
	near = 0.1
	far = 400.0
	current = true
	_goal = _center()
	_look = _goal
	_dist = focus_dist
	_cam_pos = _goal + _offset()
	position = _cam_pos
	look_at(_look + Vector3(0.0, 0.6, 0.0), Vector3.UP)
	_attr = CameraAttributesPractical.new()


func dof_supported() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


func fit_to_world() -> void:
	_goal = _center()
	_dist = focus_dist
	_look = _goal
	_cam_pos = _goal + _offset()
	position = _cam_pos
	look_at(_look + Vector3(0.0, 0.6, 0.0), Vector3.UP)
	# Frame by measuring instead of guessing a margin: project the four map corners, then scale
	# the distance until they fit the viewport (perspective makes any hand-picked constant wrong).
	var vs := get_viewport().get_visible_rect().size
	for _i in 12:
		var mn := Vector2(1e9, 1e9)
		var mx := Vector2(-1e9, -1e9)
		for p in [Vector3(0, 0, 0), Vector3(world_size.x, 0, 0), Vector3(0, 0, world_size.y), Vector3(world_size.x, 0, world_size.y)]:
			var s := unproject_position(p)
			mn = Vector2(minf(mn.x, s.x), minf(mn.y, s.y))
			mx = Vector2(maxf(mx.x, s.x), maxf(mx.y, s.y))
		var span := Vector2(maxf(1.0, mx.x - mn.x), maxf(1.0, mx.y - mn.y))
		var fit := maxf(span.x / (vs.x * 0.88), span.y / (vs.y * 0.74))   # UI bars take the top and bottom
		if absf(fit - 1.0) < 0.01:
			break
		focus_dist = clampf(focus_dist * fit, MIN_DIST, MAX_DIST * 4.0)
		_dist = focus_dist
		_cam_pos = _goal + _offset()
		position = _cam_pos
		look_at(_look + Vector3(0.0, 0.6, 0.0), Vector3.UP)


func mode_name() -> String:
	return str(MODE_NAMES[mode])


func cycle_mode() -> String:
	mode = (mode + 1) % MODE_NAMES.size()
	_shot_timer = 0.0
	match mode:
		Mode.FOLLOW: focus_dist = 15.0
		Mode.ORBIT: focus_dist = 52.0
		Mode.DIRECTOR: focus_dist = 18.0
		_:
			focus_dist = clampf(focus_dist, MIN_DIST, MAX_DIST)
	return mode_name()


func set_mode(m: int) -> String:
	mode = clampi(m, 0, MODE_NAMES.size() - 1)
	_shot_timer = 0.0
	if mode == Mode.FOLLOW:
		focus_dist = 15.0
	elif mode == Mode.ORBIT:
		focus_dist = 52.0
	elif mode == Mode.DIRECTOR:
		focus_dist = 18.0
	return mode_name()


func toggle_dof() -> bool:
	if not dof_supported():
		return false
	dof_enabled = not dof_enabled
	_attr.dof_blur_far_enabled = dof_enabled
	_attr.dof_blur_far_distance = 34.0
	_attr.dof_blur_far_transition = 26.0
	_attr.dof_blur_amount = 0.06
	attributes = _attr if dof_enabled else null
	return dof_enabled


func _center() -> Vector3:
	return Vector3(world_size.x * 0.5, 0.0, world_size.y * 0.5)


func _offset() -> Vector3:
	var eye := _dist * PITCH_UP
	if mode == Mode.DIRECTOR:
		eye = maxf(eye, DIRECTOR_MIN_EYE)   # close shots get steeper instead of dropping through the roof
	return Vector3(0.0, eye, _dist * PITCH_BACK)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			focus_dist = clampf(focus_dist / 1.12, MIN_DIST, MAX_DIST)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			focus_dist = clampf(focus_dist * 1.12, MIN_DIST, MAX_DIST)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_drag = mb.pressed
	elif event is InputEventMouseMotion and _drag and mode == Mode.FREE:
		var rel: Vector2 = (event as InputEventMouseMotion).relative
		_goal.x -= rel.x * focus_dist / 900.0
		_goal.z += rel.y * focus_dist / 900.0


func _read_keys(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dir.y += 1.0
	_goal.x += dir.x * focus_dist * delta * 0.8
	_goal.z += dir.y * focus_dist * delta * 0.8


## Story cut: jump the director shot to a dramatic event; the shot timer keeps it from hopping every second.
func cut_to(p: Vector3, dist: float) -> void:
	if mode != Mode.DIRECTOR or _shot_timer > SHOT_SECONDS - 3.0:
		return
	_goal = p
	focus_dist = dist
	_shot_timer = SHOT_SECONDS


func _director_step(delta: float) -> void:
	if _dwell > 0.0:
		_dwell -= delta
		if _dwell > 0.0:
			return                   # hold the shot for the dwell chosen when it was taken
	if _locked:
		return                       # the editor keeps this framing until L again
	if not _queue.is_empty() and _take_next():
		return
	_shot_timer -= delta
	if _shot_timer > 0.0:
		return
	_shot_timer = SHOT_SECONDS
	var pts: Array = interest_provider.call() if interest_provider.is_valid() else []
	if pts.is_empty():
		_goal = _center()
		focus_dist = 40.0
		return
	var pick: Dictionary = pts[_rng.randi() % pts.size()]
	_goal = pick["pos"]
	focus_dist = float(pick.get("dist", 18.0))


## Queue a logged event for the director. `pos`/`dist` are the framing main worked out; the action
## must be listed in config.camera.must_see or it is ignored. Weight decides who waits for whom.
## `cut` starts the shot at once instead of waiting for the current dwell: a crime is already under way
## in the pose window that ends at the tick the event is logged.
func push_event(e: Dictionary, pos: Vector3, dist: float, sim_tick: int, cut := false) -> bool:
	var action := str(e.get("action", ""))
	var spec: Dictionary = must_see.get(action, {})
	if spec.is_empty():
		return false
	var actor := int(str(e.get("actor", "npc_-1")).trim_prefix("npc_"))
	if actor >= 0 and int(_cooldown.get(actor, -999999)) > sim_tick:
		return false                 # this citizen was on screen too recently
	if actor >= 0:
		_cooldown[actor] = sim_tick + int(spec.get("cool", 0))
	var shot := {
		"action": action, "pos": pos, "dist": dist, "actor": actor, "w": float(spec.get("w", 5.0)),
		"min": float(spec.get("min", 4.0)), "max": float(spec.get("max", 8.0)),
		"wall": Time.get_ticks_msec() / 1000.0,
	}
	if cut:
		_apply(shot)
		return true
	_queue.append(shot)
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["w"]) > float(b["w"]))
	return true


## Editor override: J steps forward through the queue, K steps back through what was already shown.
## Ignores weight and cooldown — this is the human picking the shot, not the director.
func step_event(dir: int) -> String:
	var shot: Dictionary = {}
	if dir >= 0:
		_prune()
		if _queue.is_empty():
			return ""
		shot = _queue.pop_front()
		_apply(shot)
	else:
		if _history.size() < 2:
			return ""
		_history.pop_back()
		shot = _history[-1]
		_apply(shot, false)
	return str(shot.get("action", ""))


func toggle_lock() -> bool:
	_locked = not _locked
	return _locked


func is_locked() -> bool:
	return _locked


## How many recorded events the director actually put on screen (what the test counts).
func director_shots() -> int:
	return _shots


func queue_size() -> int:
	_prune()
	return _queue.size()


func _prune() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for i in range(_queue.size() - 1, -1, -1):
		if now - float(_queue[i]["wall"]) > stale_seconds:
			_queue.remove_at(i)      # too old to cut to: the moment is gone


## Highest-weight shot whose citizen is not the one already on screen.
func _take_next() -> bool:
	_prune()
	if _queue.is_empty():
		return false
	var best := 0
	for i in _queue.size():
		if int(_queue[i]["actor"]) != _last_actor:
			best = i
			break
	_apply(_queue.pop_at(best))
	return true


func _apply(shot: Dictionary, record := true) -> void:
	_goal = shot["pos"]
	focus_dist = float(shot["dist"])
	_dwell = _rng.randf_range(float(shot["min"]), maxf(float(shot["min"]), float(shot["max"])))
	_last_actor = int(shot["actor"])
	_last_action = str(shot.get("action", ""))
	if record:
		_shots += 1
		_history.append(shot)
		if _history.size() > 8:
			_history.pop_front()


## What the camera is pointing at right now — the test asserts which shot won.
func last_action() -> String:
	return _last_action


func _process(delta: float) -> void:
	var look_goal := _goal
	var pos_goal := _goal + _offset()
	match mode:
		Mode.ORBIT:
			_orbit_angle += delta * 0.10
			var c := _center()
			look_goal = c
			pos_goal = c + Vector3(cos(_orbit_angle) * _dist, _dist * 0.62, sin(_orbit_angle) * _dist)
		Mode.FOLLOW:
			if follow_pos_provider.is_valid():
				_goal = follow_pos_provider.call()
				look_goal = _goal
				pos_goal = _goal + _offset()
			else:
				_read_keys(delta)
				look_goal = _goal
				pos_goal = _goal + _offset()
		Mode.DIRECTOR:
			_director_step(delta)
			look_goal = _goal
			pos_goal = _goal + _offset()
		_:
			_read_keys(delta)
			look_goal = _goal
			pos_goal = _goal + _offset()
	var t := 1.0 - exp(-9.0 * delta)
	_dist = lerpf(_dist, focus_dist, t)
	_cam_pos = _cam_pos.lerp(pos_goal, t)
	_look = _look.lerp(look_goal, t)
	if _cam_pos.distance_to(_look) < 1.0:
		_cam_pos = _look + Vector3(0.0, 4.0, 4.0)
	position = _cam_pos
	look_at(_look + Vector3(0.0, 0.6, 0.0), Vector3.UP)
	if dof_enabled:
		_attr.dof_blur_far_distance = _dist
