extends SceneTree
## Run: godot --path . --resolution 1600x900 -s res://tools/probe_perf.gd -- --seed=7 --quality=0
## Measures the real city view: draw calls and FPS after the scene has settled.
## Same probe before and after an optimization, so the two numbers are comparable.

const WARMUP := 120
const SAMPLE := 240

var _frames := 0
var _samples := 0
var _draw_sum := 0
var _draw_max := 0
var _t0 := 0
var _scene: Node = null


func _init() -> void:
	pass


func _process(_delta: float) -> bool:
	if _scene == null:
		_scene = (load("res://scenes/main.tscn") as PackedScene).instantiate()
		root.add_child(_scene)
		# Freeze the world: without this the sim keeps ticking and the citizen count, walking
		# animations and night lighting all drift, so the number is not comparable run to run.
		if _scene.has_method("set_speed"):
			_scene.set_speed(0)
		return false
	_frames += 1
	if _frames < WARMUP:
		return false
	if _samples == 0:
		_t0 = Time.get_ticks_usec()
	if _samples < SAMPLE:
		var d := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_draw_sum += d
		_draw_max = maxi(_draw_max, d)
		_samples += 1
		return false
	var elapsed := float(Time.get_ticks_usec() - _t0) / 1000000.0
	print("PERF fps=%.1f draw_avg=%d draw_max=%d frames=%d" % [
		float(_samples) / maxf(elapsed, 0.0001), _draw_sum / _samples, _draw_max, _samples])
	quit()
	return true
