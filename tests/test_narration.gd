extends SceneTree
## Phase 5: the subtitle geometry in both delivery formats, the video stamp, and the rule that a
## narration line never shows a Latin key or the "-" place sentinel.
## Run: godot --headless --path . -s res://tests/test_narration.gd

var checks := 0
var failures := 0
var _done := false


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", label])


func has_latin(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
			return true
	return false


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	_geometry()
	_stamps()
	_lines()
	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
	return true


## The control bar sits from -76 to -14 of the bottom edge; the subtitle must clear it and stay in
## the frame in both 16:9 and 9:16.
func _geometry() -> void:
	var land := Hud.caption_rect(Vector2(1920, 1080))
	check(land.position.y + land.size.y <= 1080 - 84, "landscape subtitle sits above the control bar")
	check(land.position.y >= 0 and land.position.x >= 0 and land.end.x <= 1920, "landscape subtitle stays inside the frame")
	check(land.size.x > 1920 * 0.7, "landscape subtitle uses most of the width")
	var port := Hud.caption_rect(Vector2(1080, 1920))
	check(port.position.y + port.size.y <= 1920 - 84, "portrait subtitle sits above the control bar")
	check(port.position.x >= 1080 * 0.15 and port.end.x <= 1080 * 0.85, "portrait subtitle keeps wider side margins")
	check(port.size.y > land.size.y, "portrait subtitle gets the taller box")
	check(port.size.x < land.size.x, "portrait subtitle is narrower than the landscape one")


func _stamps() -> void:
	check(Fa.video_stamp(43.2) == Fa.digits("0:43"), "a city day at 10x stamps as 0:43")
	check(Fa.video_stamp(432.0) == Fa.digits("7:12"), "a city day at 1x stamps as 7:12")
	check(Fa.video_stamp(725.9) == Fa.digits("12:05"), "minutes roll over correctly")
	check(Fa.video_stamp(-3.0) == Fa.digits("0:00"), "negative time clamps to 0:00")
	check(Fa.video_stamp(43.2).length() > 0 and not has_latin(Fa.video_stamp(43.2)), "the stamp is Persian digits, not Latin")


## The phase's requirement: one line, from Fa.describe, no Latin key, no stray "(-)".
func _lines() -> void:
	var name := str(Fa.NAMES.values()[0])
	var place := str(Fa.PLACES.values()[0])
	var cases := [
		{"action": "kiss", "type": "activity_event", "actor_name": name, "details": {"place": "-"}},
		{"action": "lost_job", "type": "event", "actor_name": name, "details": {"employer": place}},
		{"action": "arrested", "type": "event", "actor_name": name, "details": {"place": place}},
		{"action": "building_fire", "type": "event", "actor_name": name, "details": {"place": place}},
	]
	for e in cases:
		var line: String = Fa.describe(e)
		var act := str(e["action"])
		check(line.strip_edges() != "", "describe(%s) says something" % act)
		check(not has_latin(line), "describe(%s) has no Latin key: %s" % [act, line])
		check(not line.contains("(-)"), "describe(%s) drops the '-' place sentinel" % act)
		check(line.length() <= 90, "describe(%s) is short enough for one subtitle line (%d chars)" % [act, line.length()])

	# The narration column: the actor, a partner when the details name one, and — for a building
	# event with nobody in it — the place. An empty cell is what the first real run produced.
	var solo := Fa.event_people({"action": "arrested", "type": "event", "actor_name": name, "details": {}})
	check(solo == name, "event_people lists the actor (%s)" % solo)
	var pair := Fa.event_people({"action": "sentenced", "type": "event", "actor_name": name, "details": {"judge": str(Fa.NAMES.keys()[1])}})
	check(pair.contains(name) and pair.contains("،"), "event_people adds the other citizen (%s)" % pair)
	var fire := Fa.event_people({"action": "building_fire", "type": "event", "details": {"place": place}})
	check(fire == place, "a building event falls back to its place instead of an empty cell (%s)" % fire)