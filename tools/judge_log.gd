extends SceneTree
## Re-judge a saved log without simulating, so tightening an act rule costs seconds instead of
## three minutes. Run: godot --headless --path . -s res://tools/judge_log.gd -- --log=out/seed_18.jsonl

func _init() -> void:
	var path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--log="):
			path = a.get_slice("=", 1)
	if path == "":
		print("usage: --log=out/seed_18.jsonl")
		quit(1)
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		print("cannot open ", path)
		quit(1)
		return
	var entries: Array = []
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var parsed: Variant = JSON.parse_string(line)
		if typeof(parsed) == TYPE_DICTIONARY:
			entries.append(parsed)
	f.close()
	var v := StoryActs.judge(entries, StoryActs.load_config())
	print("log=", path, " entries=", entries.size(), " verdict=", StoryActs.report(v))
	for r in v["acts"]:
		print("  act ", r["id"], " ok=", r["ok"], " day=", r["day"], " ", r["title"])
	quit(0)