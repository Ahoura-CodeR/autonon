extends SceneTree
## Run: godot --headless --path . -s res://tests/test_fa.gd
## The Persian display layer (src/ui/fa.gd) must cover every name, activity, building, job and event
## label the sim can show, turn digits into Persian digits, and never leave Latin text in a feed sentence.

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", label])


func _json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _has_latin(s: String) -> bool:
	var re := RegEx.new()
	re.compile("[A-Za-z]")
	return re.search(s) != null


func _init() -> void:
	# digits
	check(Fa.digits("Day 12  08:30") == "Day ۱۲  ۰۸:۳۰", "digits: 12 and 08:30 become Persian digits")
	check(Fa.digits("3.5") == "۳٫۵", "digits: decimal point between digits becomes the Persian separator")
	check(Fa.digits("v1.") == "v۱.", "digits: a trailing point is left alone")

	# names: every WorldBuilder name, plus the "Aria B" suffix form
	var bad_names: Array = []
	for n in WorldBuilder.NAMES:
		if not Fa.NAMES.has(str(n)):
			bad_names.append(str(n))
	check(bad_names.is_empty(), "every WorldBuilder name has a Persian form %s" % str(bad_names))
	check(Fa.person("Aria") == "آریا", "person: Aria")
	check(Fa.person("Aria B") == "آریا ب", "person: suffix letter B becomes the Persian letter")

	# data-driven vocabulary
	var bad: Array = []
	for a in _json("res://data/activities.json").get("activities", []):
		if not Fa.ACTIVITIES.has(str((a as Dictionary)["id"])):
			bad.append(str(a["id"]))
	check(bad.is_empty(), "every activity id has a Persian infinitive %s" % str(bad))

	var cfg := _json("res://data/config.json")
	bad = []
	for b in cfg.get("buildings", []):
		var bd: Dictionary = b
		if not Fa.PLACES.has(str(bd.get("name", ""))):
			bad.append(str(bd.get("name", "")))
		if not Fa.BUILDING_TYPES.has(str(bd.get("type", ""))):
			bad.append("type:" + str(bd.get("type", "")))
		if bd.has("job_title") and not Fa.JOBS.has(str(bd["job_title"])):
			bad.append("job:" + str(bd["job_title"]))
	check(bad.is_empty(), "every building name, type and job title is translated %s" % str(bad))
	bad = []
	for k in cfg.get("events", {}):
		var label: String = str((cfg["events"][k] as Dictionary).get("label", ""))
		if not Fa.EVENT_LABELS.has(label):
			bad.append(label)
	check(bad.is_empty(), "every world-event label is translated %s" % str(bad))
	bad = []
	for t in WorldBuilder.ARCHETYPES:
		if not Fa.TAGS.has(str((t as Dictionary)["tag"])):
			bad.append(str(t["tag"]))
	for k in Citizen.TRAITS:
		if not Fa.TRAITS.has(str(k)):
			bad.append(str(k))
	check(bad.is_empty(), "every archetype tag and trait is translated %s" % str(bad))

	# toast vocabulary used by main.gd
	bad = []
	for n in CameraRig.MODE_NAMES:
		if not Fa.UI.has("mode_" + str(n)):
			bad.append("mode_" + str(n))
	for n in ["Low", "Medium", "High"]:
		if not Fa.UI.has("quality_" + n):
			bad.append("quality_" + n)
	check(bad.is_empty(), "camera modes and quality names are translated %s" % str(bad))

	# sentences
	var s1 := Fa.describe({"actor_name": "Aria", "action": "friendship_formed", "details": {"with": "Sara"}})
	check(s1 == "آریا و سارا دوست شدند", "describe: friendship_formed reads as a sentence (got: %s)" % s1)
	var s2 := Fa.describe({"actor_name": "Kian", "action": "hired", "details": {"job": "farmer", "employer": "Sunrise Farm"}})
	check(s2 == "کیان در مزرعهٔ سپیده‌دم به‌عنوان کشاورز استخدام شد", "describe: hired uses job and place names (got: %s)" % s2)
	var s3 := Fa.describe({"actor_name": "Mina", "action": "sentenced", "details": {"days": 3}})
	check(s3 == "مینا به ۳ روز زندان محکوم شد", "describe: numbers are Persian (got: %s)" % s3)
	var s4 := Fa.describe({"type": "activity_event", "actor_name": "Omid", "action": "fight", "details": {"place": "Riverside Park"}})
	check(s4 == "امید دعوا کرد (پارک کنار رود)", "describe: activity event uses the past tense of the infinitive (got: %s)" % s4)
	check(not ("{" in Fa.describe({"actor_name": "Aria", "action": "hired", "details": {}})), "describe: a missing detail never leaves a raw {placeholder}")

	# a real run: every logged sentence must be Persian
	var w := World.new_game(7)
	w.cfg["sim"]["random_events"] = false
	w.trigger_event("food_shortage", 6.0)
	w.trigger_event("storm", 2.0)
	w.run_ticks(World.TICKS_PER_DAY * 12)
	var latin := 0
	var shown := 0
	var kinds := {}
	for e in w.eventlog.entries:
		var txt := Fa.describe(e as Dictionary)
		kinds[str((e as Dictionary).get("action", ""))] = true
		if _has_latin(txt):
			latin += 1
			if shown < 8:
				print("    Latin text in: %s   [%s]" % [txt, str((e as Dictionary).get("action", ""))])
				shown += 1
	print("  %d entries, %d distinct actions; missing table: %s" % [w.eventlog.entries.size(), kinds.size(), str(Fa.missing)])
	check(w.eventlog.entries.size() > 0 and latin == 0, "12-day run: no feed sentence contains Latin text (%d did)" % latin)

	# step 4c: the exported report and the story timeline are Persian too
	var rep_text: String = Report.build(w)
	var rep_latin: int = 0
	for ln in rep_text.split("\n"):
		if _has_latin(str(ln)):
			rep_latin += 1
			if rep_latin <= 6:
				print("    Latin text in report: %s" % str(ln))
	check(rep_text.contains(Fa.t("report_title")) and rep_latin == 0, "Report.build: Persian title and no Latin text (%d lines did)" % rep_latin)
	var story: String = Director.day_md(w.eventlog.entries)
	var story_latin: int = 0
	for ln in story.split("\n"):
		if _has_latin(str(ln)):
			story_latin += 1
			if story_latin <= 6:
				print("    Latin text in story: %s" % str(ln))
	check(story.begins_with("# خط زمانی داستان") and story_latin == 0, "Director.day_md: Persian and no Latin text (%d lines did)" % story_latin)
	print("  missing table after report and story: %s" % str(Fa.missing))

	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
