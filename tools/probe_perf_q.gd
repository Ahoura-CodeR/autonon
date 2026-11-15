extends SceneTree
## Run: godot --path . --resolution 1600x900 -s res://tools/probe_perf_q.gd -- --seed=7 --q=0
## Same measurement as probe_perf but forces a Quality level, because the doc quotes both.

const WARMUP := 120
const SAMPLE := 240

var _frames := 0
var _samples := 0
var _draw_sum := 0
var _t0 := 0
var _scene: Node = null
var _want := 1


func _process(_delta: float) -> bool:
	if _scene == null:
		_scene = (load("res://scenes/main.tscn") as PackedScene).instantiate()
		root.add_child(_scene)
		if _scene.has_method("set_speed"):
			_scene.set_speed(0)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--q="):
				_want = int(a.substr(4))
		var main: Node = _scene
		var v: Variant = main.get("view")
		if v != null and (v as Node).get("lighting") != null:
			var lg: Variant = (v as Node).get("lighting")
			if (lg as Node).get("quality") != _want:
				(lg as Node).call("cycle_quality")
		return false
	_frames += 1
	if _frames < WARMUP:
		return false
	if _samples == 0:
		_t0 = Time.get_ticks_usec()
	if _samples < SAMPLE:
		_draw_sum += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_samples += 1
		return false
	var elapsed := float(Time.get_ticks_usec() - _t0) / 1000000.0
	print("PERF q=%d fps=%.1f draw_avg=%d" % [_want, float(_samples) / maxf(elapsed, 0.0001), _draw_sum / _samples])
	quit()
	return true
