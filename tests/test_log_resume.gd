extends SceneTree
## Run: godot --headless --path . -s res://tests/test_log_resume.gd
## Resuming a log (open(path, true), what F9/Load does) must rebuild entries and type_counts
## from the JSONL file, skip damaged lines, and keep appending to the same file.

const PATH := "user://test_log_resume.jsonl"

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", label])


func _init() -> void:
	var a := EventLog.new()
	check(a.open(PATH), "fresh log opens")
	for i in 30:
		a.add({"type": "social_event" if i % 3 == 0 else "economic_event", "action": "x", "tick": i})
	a.close()

	var b := EventLog.new()
	check(b.open(PATH, true), "resume opens the same file")
	check(b.entries.size() == 30, "entries rebuilt from file (30, got %d)" % b.entries.size())
	check(int(b.type_counts.get("social_event", 0)) == 10 and int(b.type_counts.get("economic_event", 0)) == 20, "type_counts rebuilt (10 social, 20 economic)")
	b.add({"type": "social_event", "action": "after_load", "tick": 99})
	b.close()
	var c := EventLog.new()
	c.open(PATH, true)
	check(c.entries.size() == 31 and int(c.type_counts.get("social_event", 0)) == 11, "new event after resume is appended to the same file")
	c.close()

	# a half-written last line (crash) is skipped, not fatal
	var f := FileAccess.open(PATH, FileAccess.READ_WRITE)
	f.seek_end()
	f.store_string("{\"type\": \"social_ev")
	f.close()
	var d := EventLog.new()
	d.open(PATH, true)
	check(d.entries.size() == 31, "truncated last line is skipped")
	d.close()

	# only the newest max_entries stay in memory, counts still cover the whole file
	var e := EventLog.new()
	e.max_entries = 2010
	var big := EventLog.new()
	big.open(PATH)
	for i in 2500:
		big.add({"type": "t", "tick": i})
	big.close()
	e.open(PATH, true)
	check(e.entries.size() <= 2010 and e.entries.size() > 0, "memory buffer stays bounded (%d)" % e.entries.size())
	check(int(e.entries[e.entries.size() - 1].get("tick", -1)) == 2499, "newest entry is kept")
	check(int(e.type_counts.get("t", 0)) == 2500, "type_counts covers every line")
	e.close()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	print("== %d checks, %d failures ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
