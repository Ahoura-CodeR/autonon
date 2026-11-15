extends SceneTree
## Run: godot --path . --resolution 1600x900 -s res://tools/probe_meshes.gd -- --seed=7
## Where do the draw calls come from? Counts mesh instances per scene branch.

func _init() -> void:
	var _s: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_s)


func _process(_d: float) -> bool:
	var main: Node = root.get_child(root.get_child_count() - 1)
	print("MESHES total=%d" % _count(main))
	for a in main.get_children():
		var n := _count(a)
		if n > 0:
			print("  %s = %d" % [String(a.name), n])
			for b in a.get_children():
				var m := _count(b)
				if m > 0:
					print("     %s = %d" % [String(b.name), m])
	quit()
	return true


func _count(n: Node) -> int:
	var total := 0
	var stack: Array = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if c is MeshInstance3D:
			total += 1
		for k in c.get_children():
			stack.append(k)
	return total
