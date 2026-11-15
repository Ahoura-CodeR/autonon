extends SceneTree
## Run: godot --path . --resolution 1600x900 -s res://tools/probe_perf.gd -- --seed=7 --quality=0
## Measures the real city view: draw calls and FPS after the scene has settled.
## Same probe before and after an optimization, so the two numbers are comparable.

const WARMUP := 120
const SAMPLE := 240

var _frames := 0
var _fps_sum := 0.0
var _samples := 0
var _draw_max := 0
var _scene: Node = null


func _init() -> void:
	pass


func _process(_delta: float) -> bool:
	if _scene == null:
		if _frames == 0:
			_scene = load("res://scenes/main.tscn").instantiate()
			root.add_child(_scene)
		_frames += 1
		return false
	_frames += 1
	if _frames < WARMUP:
		return false
	if _samples < SAMPLE:
		_fps_sum += float(Performance.get_monitor(Performance.TIME_FPS))
		_draw_max = maxi(_draw_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		_samples += 1
		return false
	var avg := _fps_sum / maxf(1.0, float(_samples))
	print("PERF fps=%.1f draw_calls=%d samples=%d" % [avg, _draw_max, _samples])
	quit()
	return true
