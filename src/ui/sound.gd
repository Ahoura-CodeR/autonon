class_name SoundSystem
extends Node
## Phase F: all audio is synthesised at start-up (sine/noise PCM), so there are no external files or licences.
## Buses: Master > Music / Ambient / SFX. Optional CC0 files in assets/audio/ override the synth per
## channel -- see data/audio.json and docs/ASSETS.md; a missing file is silent, never an error. M mutes.
## Reads activity state without changing the sim.

const RATE := 16000
const AUDIO_JSON := "res://data/audio.json"
var world: World
var _music: Array[AudioStreamPlayer] = []     # [day, night]
var _rain: AudioStreamPlayer
var _hum: AudioStreamPlayer
var _sfx: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _bird_timer := 3.0
var _activity_timer := 0.0
var muted := false
var _levels := {"music": 1.0, "ambient": 1.0, "sfx": 1.0}
var _custom: Dictionary = {}
var _custom_used := 0
var _last_warned: Dictionary = {}


func _ready() -> void:
	for n in ["Music", "Ambient", "SFX"]:
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			var i := AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(i, n)
			AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), -10.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambient"), -14.0)
	_custom = _load_audio_map()
	_music = [_loop_player(_make_music(false), "Music"), _loop_player(_make_music(true), "Music")]
	_rain = _loop_player(_make_noise(2.0, 0.35), "Ambient")
	_hum = _loop_player(_make_noise(2.0, 0.04), "Ambient")
	_hum.volume_db = -26.0
	for p in [_music[0], _music[1], _rain, _hum]:
		p.play()
	_music[1].volume_db = -60.0
	_rain.volume_db = -60.0
	_sfx = {
		"chime": _tone([660.0, 880.0, 1175.0], 0.18, 0.5), "bell": _tone([523.0, 659.0, 784.0, 1046.0], 0.3, 0.9),
		"coin": _tone([988.0, 1319.0], 0.09, 0.3), "siren": _tone([700.0, 900.0, 700.0, 900.0], 0.22, 0.25),
		"low": _tone([196.0, 147.0], 0.5, 1.2), "buzz": _tone([120.0, 110.0], 0.15, 0.3, true),
		"crash": _make_noise(0.5, 0.5, true), "fire": _make_noise(0.8, 0.3, true), "fanfare": _tone([523.0, 659.0, 784.0, 1046.0], 0.15, 0.6),
		"lullaby": _tone([784.0, 659.0, 523.0], 0.3, 0.8), "bird": _tone([2400.0, 3000.0, 2700.0], 0.06, 0.1),
	}
	var rustle := _make_noise(0.18, 0.6, true)
	var tapping := _tone([450.0, 650.0], 0.06, 0.25)
	var voices := _tone([210.0, 260.0, 190.0], 0.09, 0.2)
	for name in ["page", "water", "eat", "cook", "coffee", "sleep"]:
		_sfx[name] = rustle
	for name in ["typing", "chalk", "dice", "punch"]:
		_sfx[name] = tapping
	for name in ["mumble", "kiss", "shout"]:
		_sfx[name] = voices
	_sfx["shop"] = _sfx["coin"]
	_sfx["cash"] = _sfx["coin"]
	_sfx["music"] = _sfx["chime"]
	_apply_custom_audio()
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)


func set_world(w: World) -> void:
	if world != null and world.event_logged.is_connected(_on_event):
		world.event_logged.disconnect(_on_event)
	world = w
	_activity_timer = 0.0
	world.event_logged.connect(_on_event)


func toggle_mute() -> bool:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	return muted


## Per-bus volume 0..1 from the HUD sliders. Music and Ambient are pre-attenuated on their buses,
## so this scales relative to that rather than replacing it.
func set_level(bus: String, v: float) -> void:
	var key := bus.to_lower()
	if not _levels.has(key):
		return
	_levels[key] = clampf(v, 0.0, 1.0)
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	var base_db := {"Music": -10.0, "Ambient": -14.0, "SFX": 0.0}.get(bus, 0.0) as float
	AudioServer.set_bus_volume_db(idx, base_db + linear_to_db(maxf(_levels[key], 0.0001)))


func level(bus: String) -> float:
	return float(_levels.get(bus.to_lower(), 1.0))


## Which channels actually got a real file, for the status line and the tests.
func custom_channels() -> int:
	return _custom_used


func _load_audio_map() -> Dictionary:
	if not FileAccess.file_exists(AUDIO_JSON):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(AUDIO_JSON))
	return raw as Dictionary if typeof(raw) == TYPE_DICTIONARY else {}


## Each entry in data/audio.json is optional and independent: music.day, music.night, ambient.rain,
## ambient.hum, sfx.<name>. A path that does not exist is skipped so the synth stays in charge.
##
## Loading goes through AudioStream*.load_from_file instead of load(): a raw audio file has no
## .import sidecar until the editor has run, so load() would silently return null in a fresh
## checkout while load_from_file reads the bytes directly.
func _apply_custom_audio() -> void:
	if _custom.is_empty():
		return
	var music: Variant = _custom.get("music")
	if typeof(music) == TYPE_DICTIONARY:
		for i in 2:
			var key := "night" if i == 1 else "day"
			var s0 := _read_audio(str((music as Dictionary).get(key, "")))
			if s0 != null:
				_music[i].stream = _looped(s0)
				_music[i].play()
				_custom_used += 1
	var amb: Variant = _custom.get("ambient")
	if typeof(amb) == TYPE_DICTIONARY:
		for pair in [["rain", _rain], ["hum", _hum]]:
			var s2 := _read_audio(str((amb as Dictionary).get(str(pair[0]), "")))
			if s2 != null:
				(pair[1] as AudioStreamPlayer).stream = _looped(s2)
				(pair[1] as AudioStreamPlayer).play()
				_custom_used += 1
	var sfx: Variant = _custom.get("sfx")
	if typeof(sfx) == TYPE_DICTIONARY:
		for nm in (sfx as Dictionary).keys():
			var s3 := _read_audio(str((sfx as Dictionary)[nm]))
			if s3 != null:
				_sfx[str(nm)] = s3
				_custom_used += 1


## Reads .ogg, .wav or .mp3 straight from disk with no import step. "" and missing files give null.
static func _read_audio(path: String) -> AudioStream:
	if path == "" or not FileAccess.file_exists(path):
		return null
	var ext := path.get_extension().to_lower()
	match ext:
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		"wav":
			return AudioStreamWAV.load_from_file(path)
		"mp3":
			return AudioStreamMP3.load_from_file(path)
	return null


## A music or ambient file must loop; OGG carries its own loop flag, but a WAV read from disk
## defaults to one-shot, so set the loop range when the stream supports it.
static func _looped(stream: AudioStream) -> AudioStream:
	var ogg := stream as AudioStreamOggVorbis
	if ogg != null:
		ogg.loop = true
		return ogg
	var wav := stream as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = wav.data.size() / 2
	var mp3 := stream as AudioStreamMP3
	if mp3 != null:
		mp3.loop = true
	return stream


func play(name: String) -> void:
	if not _sfx.has(name):
		return
	for p in _pool:
		if not p.playing:
			p.stream = _sfx[name]
			p.play()
			return


const EVENT_SFX := {
	"fell_in_love": "chime", "married": "bell", "child_born": "lullaby", "elected_mayor": "fanfare", "mayor_elected": "fanfare",
	"sentenced": "siren", "theft_caught": "siren", "conflict_escalated": "buzz", "car_crash": "crash", "building_fire": "fire",
	"died": "low", "important_purchase": "coin", "loan_repaid": "coin", "took_loan": "coin", "strike": "buzz", "evicted": "low",
}


func _on_event(e: Dictionary) -> void:
	var s: String = EVENT_SFX.get(str(e.get("action", "")), "")
	if s != "":
		play(s)


func update_activities(camera: Camera3D, delta: float = 0.0) -> void:
	_activity_timer = maxf(0.0, _activity_timer - delta)
	if world == null or camera == null or muted or _activity_timer > 0.0:
		return
	var closest := 28.0 * 28.0
	var sound := ""
	for c in world.citizen_list:
		if not c.alive or c.inside or c.state != "acting" or c.act.get("type", "") != "activity" or c.act.get("phase", "") != "do":
			continue
		var pos := Vector3(c.pos.x + 0.5, 0.5, c.pos.y + 0.5)
		var distance := camera.global_position.distance_squared_to(pos)
		if distance >= closest or not camera.is_position_in_frustum(pos):
			continue
		var name := str(Activities.get_def(str(c.act.get("aid", ""))).get("sfx", ""))
		if _sfx.has(name):
			closest = distance
			sound = name
	if sound != "":
		play(sound)
		_activity_timer = 1.5


func _process(delta: float) -> void:
	if world == null:
		return
	var hour := float(world.minute_of_day()) / 60.0
	var night := 1.0 if (hour < 6.0 or hour > 20.0) else 0.0
	var storm := 1.0 if world.weather() == "storm" else 0.0
	var k := minf(1.0, delta * 0.8)             # crossfade over a few seconds
	_music[0].volume_db = lerpf(_music[0].volume_db, -60.0 if night > 0.5 else 0.0, k)
	_music[1].volume_db = lerpf(_music[1].volume_db, 0.0 if night > 0.5 else -60.0, k)
	_rain.volume_db = lerpf(_rain.volume_db, -4.0 if storm > 0.5 else -60.0, k)
	_bird_timer -= delta
	if _bird_timer <= 0.0:
		_bird_timer = randf_range(2.5, 7.0)            # presentation-only randomness, never touches the sim rng
		if night < 0.5 and storm < 0.5:
			play("bird")


func _loop_player(stream: AudioStreamWAV, bus: String) -> AudioStreamPlayer:
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = stream.data.size() / 2
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus
	add_child(p)
	return p


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = bytes
	return s


## A short run of decaying sine notes; harsh = square-ish for warnings.
static func _tone(freqs: Array, note_len: float, vol: float, harsh := false) -> AudioStreamWAV:
	var n := int(note_len * RATE)
	var out := PackedFloat32Array()
	out.resize(n * freqs.size())
	for j in freqs.size():
		for i in n:
			var t := float(i) / RATE
			var v := sin(TAU * float(freqs[j]) * t)
			if harsh:
				v = signf(v) * 0.6
			out[j * n + i] = v * exp(-3.0 * float(i) / n) * 0.35 * vol
	return _wav(out)


## Low-passed noise; `burst` decays to silence, otherwise it is loop-safe (constant level).
static func _make_noise(dur: float, bright: float, burst := false) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var y := 0.0
	for i in n:
		y += (rng.randf_range(-1.0, 1.0) - y) * bright
		out[i] = y * 0.5 * (exp(-4.0 * float(i) / n) if burst else 1.0)
	return _wav(out)


## 8 s pentatonic arpeggio; the night version is a fifth lower, slower-decaying and sparser.
static func _make_music(night: bool) -> AudioStreamWAV:
	var scale := [261.6, 293.7, 329.6, 392.0, 440.0, 523.3]
	var beat := 0.5
	var n := int(8.0 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for b in 16:
		if night and b % 2 == 1:
			continue
		var f: float = scale[(b * 5 + (b / 4) * 2) % scale.size()] * (0.5 if night else 1.0)
		var start := int(b * beat * RATE)
		var len := int(1.1 * RATE)
		for i in len:
			var idx := (start + i) % n               # wraps so the loop has no seam
			var t := float(i) / RATE
			buf[idx] += (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * exp(-3.2 * t) * 0.18
	return _wav(buf)
