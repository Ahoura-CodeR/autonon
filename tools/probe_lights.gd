extends SceneTree
## Run: godot --path . --resolution 1600x900 -s res://tools/probe_lights.gd -- --seed=7
## How much of the frame time is the per-room OmniLight3D set? Same scene, lights off.

const WARMUP := 120
const SAMPLE := 240

var _frames := 0
var _fps_sum := 0.0
var _samples := 0
var _draw_max := 0
var _scene: Node = null
var _lights: Array = []
var _mode := 0


func _process(_delta: float) -> bool:
	if _scene == null:
		_scene = (load("res://scenes/main.tscn") as PackedScene).instantiate()
		root.add_child(_scene)
		return false
	_frames += 1
	if _frames == 60:
		var stack: Array = [root]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is OmniLight3D:
				_lights.append(n)
			for c in n.get_children():
				stack.append(c)
		print("omni lights found: %d" % _lights.size())
	if _frames < WARMUP:
		return false
	if _samples == 0:
		for l in _lights:
			(l as OmniLight3D).visible = false
	if _samples < SAMPLE:
		_fps_sum += float(Performance.get_monitor(Performance.TIME_FPS))
		_draw_max = maxi(_draw_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		_samples += 1
		return false
	print("NOLIGHTS fps=%.1f draw_calls=%d" % [_fps_sum / float(_samples), _draw_max])
	quit()
	return true
