extends Node
## Application controller: drives the simulation clock, routes input, wires view and HUD together.
## The simulation (World) knows nothing about this script.

const SPEEDS := [0.0, 1.0, 2.0, 5.0, 10.0, 20.0]
const MAX_TICKS_PER_FRAME := 40
const DEFAULT_SEED := 1337

var world: World
var view: CityView
var camera: CameraRig
var hud: Hud
var post: PostFx
var speed_index: int = 1
var sound: SoundSystem
const SETTINGS := "user://settings.cfg"
var _highlights: Array = []
var _narration: Array = []
var accum: float = 0.0
## Seconds of recorded/running footage. Derived from frame delta, not wall clock: under
## --write-movie the wall clock ignores --fixed-fps and makes highlights.md useless for editing.
var clock := 0.0
var seed_value: int = DEFAULT_SEED
var _args: Dictionary = {}
var profile: String = ""                # drama profile from --profile=, "" keeps the config default


## Command-line options after `--`, used for unattended capture:
##   godot --path . --write-movie out.avi --fixed-fps 60 -- --seed=42 --camera=3 --speed=2 --hideui=1
func _parse_args() -> Dictionary:
	var out: Dictionary = {}
	for raw in OS.get_cmdline_user_args():
		var s := str(raw)
		if s.begins_with("--"):
			s = s.substr(2)
		var kv := s.split("=", true, 1)
		if kv.size() == 2:
			out[kv[0]] = kv[1]
		elif s != "":
			out[s] = "1"
	return out


func _ready() -> void:
	_args = _parse_args()
	seed_value = int(_args.get("seed", str(DEFAULT_SEED)))
	view = CityView.new()
	add_child(view)
	camera = CameraRig.new()
	add_child(camera)
	hud = Hud.new()
	add_child(hud)
	post = PostFx.new()
	add_child(post)
	sound = SoundSystem.new()
	add_child(sound)
	hud.speed_requested.connect(set_speed)
	hud.action_requested.connect(_on_action)
	hud.event_requested.connect(_on_event_requested)
	hud.level_requested.connect(func(bus: String, v: float): sound.set_level(bus, v))
	profile = str(_args.get("profile", ""))
	_attach(_new_world(seed_value))
	camera.interest_provider = view.interest_points
	var cam_cfg: Dictionary = world.cfg.get("camera", {})
	camera.must_see = cam_cfg.get("must_see", {})
	camera.stale_seconds = float(cam_cfg.get("stale_seconds", 20.0))
	_cam_pair_dist = float(cam_cfg.get("pair_dist", 9.0))
	_cam_solo_dist = float(cam_cfg.get("solo_dist", 14.0))
	if _args.has("camera"):
		print("camera mode: ", camera.set_mode(int(_args["camera"])))
		_update_follow()
	_follow_by_name(str(_args.get("follow", "")))
	if _args.has("speed"):
		set_speed(int(_args["speed"]))
	if int(_args.get("hideui", "0")) == 1:
		hud.hide_panels(true)   # panels only: the subtitle stays
	if int(_args.get("portrait", "0")) == 1:
		DisplayServer.window_set_size(Vector2i(1080, 1920))
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		camera.fit_to_world()   # the window changed after _attach already framed the city
	if _args.has("panel"):
		hud.toggle(str(_args["panel"]))
	_load_settings()
	print("seed: ", seed_value)
	hud.toast(Fa.digits(Fa.t("toast_start") % seed_value))


func _new_world(s: int) -> World:
	var w := World.new_game(s)
	_apply_profile(w)
	return w


## --profile=hardcore (or calm / balanced / chaos). A name that does not exist is refused loudly.
func _apply_profile(w: World) -> void:
	if profile == "":
		return
	if not w.set_profile(profile):
		push_warning("Unknown --profile=%s, keeping %s" % [profile, str(w.cfg.get("drama", {}).get("profile", "balanced"))])
		profile = ""


## --start-day=N --start-hour=H [--start-minute=M]: run the simulation forward with nothing drawn, so one segment can be
## recorded from that moment instead of from day 1. The ticks are exactly the ones a full take would
## have run, so the city is identical; only the frames before it are missing. Runs before the view is
## attached, so the skipped events never reach the actors, director or HUD.
func _skip_to_start(w: World) -> void:
	var day := int(_args.get("start-day", "0"))
	var hour := int(_args.get("start-hour", "0"))
	var minute := clampi(int(_args.get("start-minute", "0")), 0, 59)
	# A city day starts at sim.start_minute (06:00), not at tick 0, and day() counts from there.
	var start_min := int(w.cfg["sim"].get("start_minute", 0))
	var offset := posmod(clampi(hour, 0, 23) * 60 + minute - start_min, World.TICKS_PER_DAY)
	var ticks := maxi(0, day - 1) * World.TICKS_PER_DAY + offset
	if ticks <= 0:
		return
	w.run_ticks(ticks)
	print("skip to day=", w.day(), " clock=", w.clock_string(), " (", ticks, " ticks)")


func _attach(w: World) -> void:
	if world != null:
		world.eventlog.close()
	world = w
	# a loaded world carries the log path it was saved with, so the report stays one file
	var resume := world.eventlog.path != "" and FileAccess.file_exists(world.eventlog.path)
	if resume:
		world.eventlog.open(world.eventlog.path, true)
	else:
		var stamp := Time.get_datetime_string_from_system().replace(":", "-")
		world.eventlog.open("user://logs/events_%d_%s.jsonl" % [world.seed_value, stamp])
	_skip_to_start(world)
	view.setup(world)
	hud.set_world(world)
	sound.set_world(world)
	world.event_logged.connect(_on_story_event)
	clock = 0.0
	_highlights.clear()
	_narration.clear()
	camera.world_size = Vector2(world.map_size)
	camera.fit_to_world()
	accum = 0.0


var _cam_pair_dist := 9.0     # framing distance for a two-person moment (config camera.pair_dist)
var _cam_solo_dist := 14.0    # and for everything else (config camera.solo_dist)


## Story director hook: log big events against the footage clock, and offer the camera a shot when the
## event is one the config says we must see. Weight, dwell and cooldown live in camera.must_see.
func _on_story_event(e: Dictionary) -> void:
	if str(e.get("action", "")) == "city_empty":
		hud.toast(Fa.t("city_empty_toast"), UiTheme.BAD)
	var sc := Director.score(e)
	var sec := clock
	if sc >= 5:
		var why: String = str(e.get("reason", ""))
		var line := Fa.describe(e).replace("|", "/")
		_highlights.append(Fa.digits("| %s | %s | %s | %d |" % [Fa.video_stamp(sec), line, Fa.reason(why) if why != "" else "-", sc]))
		_narration.append(Fa.digits("| %s | %s | %s | %d |" % [Fa.video_stamp(sec), line, Fa.event_people(e), sc]))
		hud.show_caption(line)
	_offer_shot(e)


## Turns a logged event into a camera shot. The framing is worked out here because only main has the
## world: a pair moment is aimed at the midpoint to the nearest other visible citizen, anything else
## at the actor. Nothing is invented about who the partner is — that is only a camera choice.
func _offer_shot(e: Dictionary) -> void:
	var action := str(e.get("action", ""))
	var spec: Dictionary = camera.must_see.get(action, {})
	if spec.is_empty():
		return
	var c: Citizen = world.citizens.get(int(str(e.get("actor", "npc_-1")).trim_prefix("npc_")))
	if c == null or not c.alive:
		return
	if c.inside:
		# An indoor scene is filmed at its building: from outside at night, through the cutaway by day.
		var out := _indoor_event_shot(c)
		if not out.is_empty():
			camera.push_event(e, out["pos"], float(out["dist"]), world.tick)
		return
	var pos := Vector3(c.pos.x + 0.5, 0.0, c.pos.y + 0.5)
	var dist := _cam_solo_dist
	if str(spec.get("framing", "")) == "pair":
		dist = _cam_pair_dist
		var mate := _nearest_visible(c)
		if mate != null:
			pos = (pos + Vector3(mate.pos.x + 0.5, 0.0, mate.pos.y + 0.5)) * 0.5
	camera.push_event(e, pos, dist, world.tick)


## Night: wide enough that the camera sits more than 25 m from the building, which is where CityView's
## cutaway stops opening the roof (city_view.gd, active_distance < 25), so the shot stays an exterior.
## Day: close enough (camera about 17 m away) that the same cutaway does open the roof over the occupied
## building, and the director's own eye-height floor keeps the camera above it, looking down in.
const NIGHT_EXTERIOR_DIST := 26.0
const DAY_CUTAWAY_DIST := 16.0


## Framing for an event whose actor is indoors: the building they are in, or empty when it is unknown
## (the caller then offers no shot, as before). The cutaway itself is CityView's; this only aims at it.
func _indoor_event_shot(c: Citizen) -> Dictionary:
	var bid := int(c.act.get("building", -1))
	if bid < 0 or not world.buildings.has(bid):
		return {}
	var b: Building = world.buildings[bid]
	var ctr := b.zone.get_center()
	var dist := NIGHT_EXTERIOR_DIST if _is_night() else DAY_CUTAWAY_DIST
	return {"pos": Vector3(ctr.x, 0.0, ctr.y), "dist": dist}


## A crime's pose window is the activity's `do` phase, and it ENDS at the tick the event is logged, so a
## shot offered from _on_story_event films a thief who is already upright. Watch the phase instead and
## cut to it, at a distance where the crouch is more than a few pixels.
const CRIME_DIST := 8.0


func _watch_crimes() -> void:
	for c in world.citizen_list:
		if not c.alive or c.inside or str(c.act.get("type", "")) != "activity":
			continue
		if str(c.act.get("phase", "")) != "do":
			continue
		var aid := str(c.act.get("aid", ""))
		if str(Activities.get_def(aid).get("cls", "")) != "crime":
			continue
		# The camera's own per-citizen cooldown keeps this to one cut, and blocks the late event copy.
		camera.push_event({"action": aid, "actor": "npc_%d" % c.id},
			Vector3(c.pos.x + 0.5, 0.0, c.pos.y + 0.5), CRIME_DIST, world.tick, true)


## Dark as the lighting sees it (night factor >= 0.7 is dusk to just before sunrise); the clock is the fallback.
func _is_night() -> bool:
	if view != null and view.lighting != null:
		return view.lighting.night >= 0.7
	var h := float(world.minute_of_day()) / 60.0
	return h >= 19.6 or h < 5.6


## Title for the J/K toast: the activity's Persian name, or the event's, never a Latin key.
func _shot_name(action: String) -> String:
	if action == "":
		return Fa.t("empty")
	if Activities.has(action):
		return Fa.activity(action)
	return Fa.shot_label(action)


func _nearest_visible(c: Citizen) -> Citizen:
	var best: Citizen = null
	var best_d := 3.0
	for o in world.citizen_list:
		if o == c or not o.alive or o.inside:
			continue
		var dd := Vector2(o.pos).distance_to(Vector2(c.pos))
		if dd < best_d:
			best_d = dd
			best = o
	return best


func _write_story() -> void:
	DirAccess.make_dir_recursive_absolute("user://reports")
	var base := "user://reports/story_seed%d_day%d" % [world.seed_value, world.day()]
	var f := FileAccess.open(base + ".md", FileAccess.WRITE)
	f.store_string(Director.day_md(world.eventlog.entries))
	f.close()
	f = FileAccess.open(base + ".jsonl", FileAccess.WRITE)
	f.store_string(Director.day_jsonl(world.eventlog.entries))
	f.close()
	_write_highlights()
	hud.toast(Fa.t("toast_story") + ProjectSettings.globalize_path(base + ".md"), UiTheme.GOOD)
	var ar := Director.arcs(world.eventlog.entries)
	if not ar.is_empty():
		hud.toast(Fa.t("toast_arc") + Director.arc_text(ar[0]))


## out/highlights.md and out/narration.md: video time of every scored event, for cutting, plus the
## narration sentence and the people in it. Also written on exit, so a --write-movie run (nobody
## presses T) still leaves both files behind.
func _write_highlights() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	_write_table("highlights", "# نکات برجسته (بذر %d)\n\n| زمان ویدیو | رویداد | دلیل | درام |\n|---|---|---|---|\n%s\n", _highlights)
	_write_table("narration", "# روایت (بذر %d)\n\n| زمان ویدیو | روایت | شهروندان | اوج |\n|---|---|---|---|\n%s\n", _narration)


func _write_table(name: String, tmpl: String, rows: Array) -> void:
	var f: FileAccess = FileAccess.open("res://out/%s.md" % name, FileAccess.WRITE)
	if f == null:
		printerr("Cannot write ", name, ": ", error_string(FileAccess.get_open_error()))
		return
	f.store_string(Fa.digits(tmpl % [world.seed_value, "\n".join(rows)]))
	f.close()


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) != OK:
		return
	var saved_quality := int(cf.get_value("view", "quality", CityLighting.QUALITY_HIGH))
	# Settings created before the three-tier profile used 1 for High (0=Low).
	if int(cf.get_value("view", "quality_version", 1)) < 2:
		saved_quality = CityLighting.QUALITY_HIGH if saved_quality == 1 else CityLighting.QUALITY_LOW
	view.lighting.set_quality(saved_quality)
	post.set_enabled(bool(cf.get_value("view", "post", true)))
	if bool(cf.get_value("audio", "muted", false)) != sound.muted:
		sound.toggle_mute()
	for pair in [["Music", "music"], ["Ambient", "ambient"], ["SFX", "sfx"]]:
		var lv := float(cf.get_value("audio", str(pair[1]), 1.0))
		sound.set_level(str(pair[0]), lv)
		if hud.level_sliders.has(str(pair[0])):
			(hud.level_sliders[str(pair[0])] as HSlider).set_value_no_signal(lv)
	if not _args.has("speed"):
		set_speed(int(cf.get_value("sim", "speed", 1)))


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("view", "quality", view.lighting.quality)
	cf.set_value("view", "quality_version", 2)
	cf.set_value("view", "post", post.enabled)
	cf.set_value("audio", "muted", sound.muted)
	cf.set_value("audio", "music", sound.level("Music"))
	cf.set_value("audio", "ambient", sound.level("Ambient"))
	cf.set_value("audio", "sfx", sound.level("SFX"))
	cf.set_value("sim", "speed", speed_index)
	cf.save(SETTINGS)


func _export_report(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("Cannot open report ", path, ": ", error_string(FileAccess.get_open_error()))
		return false
	f.store_string(Report.build(world))
	var err := f.get_error()
	f.close()
	if err != OK:
		printerr("Cannot write report ", path, ": ", error_string(err))
		return false
	return true


func _exit_tree() -> void:
	if world == null:
		return
	if not _highlights.is_empty():
		_write_highlights()
	var err := DirAccess.make_dir_recursive_absolute("user://reports")
	if err != OK:
		printerr("Cannot create reports directory: ", error_string(err))
		return
	var path := "user://reports/report_seed%d_day%d.md" % [world.seed_value, world.day()]
	if _export_report(path):
		print("Report saved: ", ProjectSettings.globalize_path(path))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and view != null and post != null and sound != null:
		_save_settings()


## Thumbnail mode: hide the UI for a frame, save a PNG of the viewport, restore.
func _photo() -> void:
	var was := hud.visible
	hud.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/city_seed%d_day%d_%d.png" % [world.seed_value, world.day(), Time.get_ticks_msec()]
	img.save_png(path)
	hud.visible = was
	hud.toast(Fa.t("toast_photo") + ProjectSettings.globalize_path(path), UiTheme.GOOD)


func set_speed(index: int) -> void:
	speed_index = clampi(index, 0, SPEEDS.size() - 1)
	hud.set_speed_button(speed_index)


func _process(delta: float) -> void:
	clock += delta
	var speed: float = SPEEDS[speed_index]
	if speed > 0.0:
		accum += delta * speed / world.sm("seconds_per_tick")
		var steps := 0
		while accum >= 1.0 and steps < MAX_TICKS_PER_FRAME:
			world.tick_once()
			accum -= 1.0
			steps += 1
		if steps >= MAX_TICKS_PER_FRAME:
			accum = fmod(accum, 1.0)     # simulation cannot keep up: drop the backlog
		view.alpha = clampf(accum, 0.0, 1.0)
	else:
		view.alpha = 1.0
	if speed > 0.0:
		sound.update_activities(camera, delta)
		if camera.mode == CameraRig.Mode.DIRECTOR:
			_watch_crimes()          # a crime is under way now; its event only lands when the pose ends
	var mouse := get_viewport().get_mouse_position()
	view.actors.hover_id = view.pick_citizen_screen(mouse)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var p := get_viewport().get_mouse_position()
		var cid := view.pick_citizen_screen(p)
		if cid >= 0:
			_select_citizen(cid)
		else:
			var bid := view.pick_building_screen(p)
			if bid >= 0:
				view.actors.selected_building = bid
				view.actors.selected_id = -1
				hud.select_building(bid)
			else:
				_deselect()
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		match (event as InputEventKey).keycode:
			KEY_SPACE:
				set_speed(1 if speed_index == 0 else 0)
			KEY_1:
				set_speed(1)
			KEY_2:
				set_speed(2)
			KEY_3:
				set_speed(3)
			KEY_4:
				set_speed(4)
			KEY_5:
				set_speed(5)
			KEY_F5:
				_on_action("save")
			KEY_F9:
				_on_action("load")
			KEY_TAB:
				hud.toggle("charts")
				get_viewport().set_input_as_handled()
			KEY_E:
				hud.toggle("events")
			KEY_R:
				hud.toggle("report")
			KEY_G:
				hud.toggle("city")
			KEY_F12:
				_photo()
			KEY_T:
				_write_story()
			KEY_M:
				hud.toast(Fa.t("toast_sound") % Fa.t("off" if sound.toggle_mute() else "on"))
				_save_settings()
			KEY_N:
				view.actors.show_names = not view.actors.show_names
			KEY_Q:
				view.lighting.cycle_quality()
				hud.toast(Fa.t("toast_quality") % Fa.t("quality_" + view.lighting.quality_name()))
				_save_settings()
			KEY_F:
				_toggle_follow()
			KEY_C:
				hud.toast(Fa.t("toast_camera") % Fa.t("mode_" + camera.cycle_mode()))
				_update_follow()
			KEY_H:
				hud.visible = not hud.visible
			KEY_V:
				if camera.dof_supported():
					hud.toast(Fa.t("toast_dof") % Fa.t("on" if camera.toggle_dof() else "off"))
				else:
					hud.toast(Fa.t("toast_dof_needs"), UiTheme.WARN)
			KEY_P:
				post.set_enabled(not post.enabled)
				hud.toast(Fa.t("toast_postfx") % Fa.t("on" if post.enabled else "off"))
				_save_settings()
			KEY_J:
				hud.toast(Fa.t("toast_shot_next") % _shot_name(camera.step_event(1)))
			KEY_K:
				hud.toast(Fa.t("toast_shot_prev") % _shot_name(camera.step_event(-1)))
			KEY_L:
				hud.toast(Fa.t("toast_shot_lock") % Fa.t("on" if camera.toggle_lock() else "off"))
			KEY_S:
				hud.toast(Fa.t("toast_caption") % Fa.t("on" if hud.toggle_caption() else "off"))
			KEY_ESCAPE:
				_deselect()


func _select_citizen(id: int) -> void:
	view.actors.selected_id = id
	view.actors.selected_building = -1
	hud.select_citizen(id)
	_update_follow()


func _deselect() -> void:
	view.actors.selected_id = -1
	view.actors.selected_building = -1
	hud.clear_selection()
	camera.follow_pos_provider = Callable()


## --follow=Name: lock the follow camera on one citizen from the first frame (recording only).
## Does not select the citizen or add a selection marker; it changes only the presentation camera.
## Without --camera it switches to follow mode itself. An unknown name is reported clearly.
func _follow_by_name(who: String) -> void:
	if who.strip_edges() == "":
		return
	var wanted := who.strip_edges().to_lower()
	var fid := -1
	var found_name := ""
	for c in world.citizen_list:
		if String(c.name).strip_edges().to_lower() == wanted:
			fid = c.id
			found_name = String(c.name)
			break
	if fid < 0:
		push_warning("--follow: no citizen named '%s'; camera remains in its current mode" % who)
		return
	if camera.mode != CameraRig.Mode.FOLLOW:
		camera.set_mode(CameraRig.Mode.FOLLOW)
	camera.follow_pos_provider = func(): return view.citizen_position(fid)
	print("follow: ", found_name, " (id ", fid, ")")


func _update_follow() -> void:
	if camera.mode == CameraRig.Mode.FOLLOW and view.actors.selected_id >= 0:
		var id := view.actors.selected_id
		camera.follow_pos_provider = func(): return view.citizen_position(id)
	else:
		camera.follow_pos_provider = Callable()


func _toggle_follow() -> void:
	if camera.mode == CameraRig.Mode.FOLLOW:
		hud.toast(Fa.t("toast_camera") % Fa.t("mode_" + camera.set_mode(CameraRig.Mode.FREE)))
	elif view.actors.selected_id >= 0:
		hud.toast(Fa.t("toast_camera") % Fa.t("mode_" + camera.set_mode(CameraRig.Mode.FOLLOW)))
	else:
		hud.toast(Fa.t("toast_select_first"), UiTheme.WARN)
	_update_follow()


func _on_event_requested(type: String) -> void:
	if world.trigger_event(type):
		hud.toast(Fa.t("toast_event") % Fa.event_label(str(world.cfg["events"].get(type, {}).get("label", type))), UiTheme.WARN)


func _on_action(action: String) -> void:
	match action:
		"save":
			hud.toast(Fa.t("toast_saved") if SaveSystem.save(world) else Fa.t("toast_save_failed"), UiTheme.GOOD)
		"load":
			var w := SaveSystem.load_slot()
			if w == null:
				hud.toast(Fa.t("toast_no_save"), UiTheme.BAD)
			else:
				_apply_profile(w)
				_attach(w)
				hud.toast(Fa.digits(Fa.t("toast_loaded") % w.day()), UiTheme.GOOD)
		"new":
			seed_value = int(Time.get_ticks_msec())
			_attach(_new_world(seed_value))
			hud.toast(Fa.digits(Fa.t("toast_new_city") % seed_value))
		"export_report":
			DirAccess.make_dir_recursive_absolute("user://reports")
			var path := "user://reports/report_day%d.md" % world.day()
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f != null:
				f.store_string(Report.build(world))
				f.close()
				hud.toast(Fa.t("toast_report") + ProjectSettings.globalize_path(path), UiTheme.GOOD)
		"charts", "events", "report":
			hud.toggle(action)
