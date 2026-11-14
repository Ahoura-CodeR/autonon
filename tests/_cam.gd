extends SceneTree
func _init() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	var m = scene.instantiate()
	root.add_child(m)
	await process_frame
	var vp := m.get_viewport()
	vp.size = Vector2i(1600, 900)
	await process_frame
	m.camera.world_size = Vector2(m.world.map_size)
	m.camera.fit_to_world()
	await process_frame
	var cam: Camera3D = m.camera
	print("viewport=", vp.get_visible_rect().size, " focus_dist=", round(m.camera.focus_dist))
	var mn := Vector2(1e9, 1e9)
	var mx := Vector2(-1e9, -1e9)
	for p in [Vector3(0,0,0), Vector3(m.world.map_size.x,0,0), Vector3(0,0,m.world.map_size.y), Vector3(m.world.map_size.x,0,m.world.map_size.y)]:
		var s := cam.unproject_position(p)
		mn = Vector2(minf(mn.x,s.x), minf(mn.y,s.y))
		mx = Vector2(maxf(mx.x,s.x), maxf(mx.y,s.y))
	print("map corners on screen: min=", mn.round(), " max=", mx.round())
	print("viewport rect = 0..1600 x 0..900")
	quit(0)
