extends SceneTree
## Measures the limb angles the rig actually draws for one pose, frame by frame, so "the animation
## moves" is a number instead of an opinion. Read-only: drives _pose() directly, touches no data.
## Usage: godot --headless --path . --script res://tools/probe_pose_motion.gd -- --seed=18 --id=39 --pose=sneak_grab --frames=90
## Watch mode (`--from`/`--to`): ticks the world and prints the pose the view really picks per tick, plus
## the crouch the rig draws, so an activity's do phase can be tied to the screen:
##   godot --headless --path . --script res://tools/probe_pose_motion.gd -- --seed=18 --id=39 --from=6180 --to=6196

func _process(_delta: float) -> bool:
	return _run()


func _run() -> bool:
	var seed_value := 18
	var id := 39
	var pose := "sneak_grab"
	var frames := 90
	var lo := -1
	var hi := -1
	for raw in OS.get_cmdline_user_args():
		var kv := str(raw).trim_prefix("--").split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"seed": seed_value = int(kv[1])
			"id": id = int(kv[1])
			"pose": pose = kv[1]
			"frames": frames = int(kv[1])
			"from": lo = int(kv[1])
			"to": hi = int(kv[1])
	if lo >= 0:
		return _watch(seed_value, id, lo, hi)
	var w := World.new_game(seed_value)
	w.set_profile("story")
	var c: Citizen = w.citizens[id]
	var view := CityView.new()
	root.add_child(view)          # _ready builds the actors; without the tree there are no rigs
	view.setup(w)
	var rig = view.actors._rigs.get(id)
	if rig == null or rig.has_model:
		print("no procedural rig for citizen %d (rig=%s has_model=%s)" % [id, str(rig), str(rig.has_model) if rig else "-"])
		quit(1)
		return false
	var dt := 1.0 / 30.0
	var rows: Array = []
	for i in range(frames):
		view.actors._time += dt
		view.actors._pose(rig, c, pose, dt)
		rows.append([float(i) * dt, rig.arm_r.rotation.x, rig.arm_l.rotation.x, rig.torso.rotation.x, rig.torso.rotation.y, rig.position.y])
	var arm_lo := 1e9; var arm_hi := -1e9
	var tor_lo := 1e9; var tor_hi := -1e9
	var y_lo := 1e9; var y_hi := -1e9
	var arm_l_lo := 1e9; var arm_l_hi := -1e9
	for r in rows:
		arm_lo = minf(arm_lo, r[1]); arm_hi = maxf(arm_hi, r[1])
		arm_l_lo = minf(arm_l_lo, r[2]); arm_l_hi = maxf(arm_l_hi, r[2])
		tor_lo = minf(tor_lo, r[3]); tor_hi = maxf(tor_hi, r[3])
		y_lo = minf(y_lo, r[5]); y_hi = maxf(y_hi, r[5])
	print("pose=%s  %d frames at %.0f fps (%.1f s of video)" % [pose, frames, 1.0 / dt, float(frames) * dt])
	print("right arm x: %.3f .. %.3f rad (arc %.1f deg)   left arm x: %.3f .. %.3f rad (arc %.1f deg)" % [
		arm_lo, arm_hi, rad_to_deg(arm_hi - arm_lo), arm_l_lo, arm_l_hi, rad_to_deg(arm_l_hi - arm_l_lo)])
	print("torso x: %.3f .. %.3f rad (%.1f deg)   body y: %.3f .. %.3f m (drop %.1f cm)" % [
		tor_lo, tor_hi, rad_to_deg(tor_hi - tor_lo), y_lo, y_hi, (y_hi - y_lo) * 100.0])
	var half := frames / 2
	var same := true
	for i in range(frames):
		if absf(float(rows[i][1]) - float(rows[0][1])) > 0.02:
			same = false
			break
	print("every frame differs from the first: %s   (frames=%d)  arm at half: %.3f" % [str(not same), frames, rows[half][1]])
	quit()
	return false


## What the view picks and what the rig draws, tick by tick, around an activity's do phase.
func _watch(seed_value: int, id: int, lo: int, hi: int) -> bool:
	var w := World.new_game(seed_value)
	w.set_profile("story")
	var view := CityView.new()
	root.add_child(view)
	view.setup(w)
	var dt := 1.0 / 30.0
	while w.tick < hi:
		w.tick_once()
		if w.tick < lo:
			continue
		var c: Citizen = w.citizens.get(id)
		var rig = view.actors._rigs.get(id)
		if c == null or rig == null:
			continue
		var pose: String = view.actors._pose_of(c)
		view.actors._time += dt
		view.actors._pose(rig, c, pose, dt)
		print("tick=%d %s phase=%-6s pose=%-11s rig_y=%+.3f torso=%.3f arm_r=%+.3f" % [
			w.tick, w.clock_string(), str(c.act.get("phase", "-")), pose,
			rig.position.y, rig.torso.rotation.x, rig.arm_r.rotation.x])
	quit()
	return false
