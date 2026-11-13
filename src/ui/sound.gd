class_name SoundSystem
extends Node
## Phase F: all audio is synthesised at start-up (sine/noise PCM), so there are no external files or licences.
## Buses: Master > Music / Ambient / SFX. M mutes. Reacts to the sim only through World.event_logged.

const RATE := 16000
var world: World
var _music: Array[AudioStreamPlayer] = []     # [day, night]
var _rain: AudioStreamPlayer
var _hum: AudioStreamPlayer
var _sfx: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _bird_timer := 3.0
var muted := false


func _ready() -> void:
	for n in ["Music", "Ambient", "SFX"]:
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			var i := AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(i, n)
			AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), -10.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambient"), -14.0)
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
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)


func set_world(w: World) -> void:
	if world != null and world.event_logged.is_connected(_on_event):
		world.event_logged.disconnect(_on_event)
	world = w
	world.event_logged.connect(_on_event)


func toggle_mute() -> bool:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	return muted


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
