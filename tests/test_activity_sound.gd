extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var sound := SoundSystem.new()
	root.add_child(sound)
	sound.set_process(false)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 10, 10)
	camera.look_at(Vector3.ZERO)
	var world := World.new()
	var citizen := Citizen.new()
	citizen.id = 1
	citizen.state = "acting"
	citizen.pos = Vector2i.ZERO
	citizen.act = {"type": "activity", "phase": "do", "aid": "read_park"}
	world.citizen_list.append(citizen)
	sound.set_world(world)
	sound.update_activities(camera)
	var played := false
	for player in sound._pool:
		played = played or player.playing
	if not played:
		printerr("FAIL: visible nearby activity did not play its sound")
		quit(1)
		return
	print("PASS: visible nearby activity plays its sound")
	sound.free()
	camera.free()
	quit(0)
