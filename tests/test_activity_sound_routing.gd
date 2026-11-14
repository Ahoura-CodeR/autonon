extends SceneTree

var failures := 0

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
	citizen.act = {"type": "activity", "phase": "do", "aid": "read_park"}
	world.citizen_list.append(citizen)
	sound.set_world(world)
	var rng_state := world.rng.state
	citizen.pos = Vector2i(500, 500)
	sound.update_activities(camera, 2.0)
	_check(not _playing(sound), "distant activity is silent")
	citizen.pos = Vector2i.ZERO
	citizen.inside = true
	sound.update_activities(camera, 2.0)
	_check(not _playing(sound), "hidden activity is silent")
	citizen.inside = false
	citizen.act["phase"] = "travel"
	sound.update_activities(camera, 2.0)
	_check(not _playing(sound), "travel is silent")
	citizen.act["phase"] = "do"
	sound.update_activities(camera, 2.0)
	_check(_playing(sound), "nearby activity plays")
	_check(sound._pool[0].stream == sound._sfx.get("page"), "catalog sound is routed")
	sound.update_activities(camera, 0.0)
	_check(not sound._pool[1].playing, "activity playback is rate limited")
	_check(world.rng.state == rng_state, "simulation RNG is unchanged")
	print("Activity sound routing failures: ", failures)
	sound.free()
	camera.free()
	quit(1 if failures else 0)

func _playing(sound: SoundSystem) -> bool:
	for player in sound._pool:
		if player.playing:
			return true
	return false

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)
