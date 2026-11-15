extends SceneTree
## Audio contract: the three buses exist, levels map to dB, a real file overrides the synth, a
## missing file falls back silently, and every sfx key the sim can ask for resolves to a stream.

var fails := 0
var checked := 0


func check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		fails += 1
		print("FAIL ", label)
	else:
		print("ok  ", label)


func _init() -> void:
	pass


var _snd: Node = null
var _ran := false


## _ready() on a node added during SceneTree._init() has not run yet, so the checks wait for the
## first process frame; otherwise every bus lookup fails for a reason that has nothing to do with
## the audio code.
func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	var script: GDScript = load("res://src/ui/sound.gd")
	check(script != null, "sound.gd compiles")

	# 1. buses exist after _ready (adding it to the tree ran it)
	_snd = script.new()
	root.add_child(_snd)
	var snd := _snd
	for bus in ["Music", "Ambient", "SFX"]:
		check(AudioServer.get_bus_index(bus) >= 0, "bus %s exists" % bus)

	# 2. level() maps 0..1 and actually moves the bus, in dB
	snd.call("set_level", "Music", 0.5)
	check(absf(float(snd.call("level", "Music")) - 0.5) < 0.001, "level Music reads back 0.5")
	var db_half := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
	snd.call("set_level", "Music", 1.0)
	var db_full := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
	check(db_half < db_full, "lower level is quieter in dB (%.1f < %.1f)" % [db_half, db_full])
	snd.call("set_level", "Music", 5.0)
	check(float(snd.call("level", "Music")) <= 1.0, "level clamps above 1")
	snd.call("set_level", "Music", -3.0)
	check(float(snd.call("level", "Music")) >= 0.0, "level clamps below 0")
	snd.call("set_level", "Music", 1.0)

	# 3. mute drives the master bus and toggles back
	var was := AudioServer.is_bus_mute(0)
	snd.call("toggle_mute")
	check(AudioServer.is_bus_mute(0) != was, "mute flips master bus")
	snd.call("toggle_mute")
	check(AudioServer.is_bus_mute(0) == was, "unmute restores master bus")

	# 4. the real files present in the repo load through the same helper the system uses
	for p in ["res://assets/audio/music_day.ogg", "res://assets/audio/music_night.ogg",
			"res://assets/audio/ambient_rain.ogg", "res://assets/audio/sfx_chime.wav"]:
		var st: AudioStream = script.call("_read_audio", p)
		check(st != null, "reads %s" % p.get_file())
		if st != null:
			check(st.get_length() > 0.0, "%s has length" % p.get_file())

	# 5. a missing file and an empty path are null, never an error
	check(script.call("_read_audio", "res://assets/audio/does_not_exist.ogg") == null, "missing file is null")
	check(script.call("_read_audio", "") == null, "empty path is null")
	check(script.call("_read_audio", "res://data/models.json") == null, "unknown extension is null")

	# 6. the four real files override the synth, so custom_channels counts them
	check(int(snd.call("custom_channels")) >= 4, "custom channels loaded: %d" % int(snd.call("custom_channels")))

	# 7. every sfx name the sim can emit resolves to something playable
	var names: Array[String] = ["chime", "bell", "coin", "siren", "low", "buzz", "crash", "fire",
		"fanfare", "lullaby", "bird", "page", "water", "eat", "cook", "coffee", "sleep",
		"typing", "chalk", "dice", "punch", "mumble", "kiss", "shout"]
	var sfx: Dictionary = snd.get("_sfx")
	for n in names:
		check(sfx.has(n) and sfx[n] is AudioStream, "sfx %s resolves" % n)

	print("\n== %d checks, %d failed ==" % [checked, fails])
	quit(1 if fails > 0 else 0)
	return true
