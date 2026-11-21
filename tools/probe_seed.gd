extends SceneTree
## What one seed actually shows: the act verdict with the day of each act, then every moment the
## edit can use. This replaces a 60-seed scan when the question is "is this seed good enough to
## record", because a single seed takes ~3 minutes and a scan takes an hour.
## Run: godot --headless --path . -s res://tools/probe_seed.gd -- --seed=18 --days=16

const WANT := ["lost_job", "quit_job", "low_funds", "rent_arrears", "steal", "took_food_unpaid",
	"theft_caught", "arrested", "sentenced", "trial_verdict", "crime_reported", "investigation_started",
	"building_fire", "date", "kiss", "first_friendship", "funeral", "conflict_escalated", "marriages"]


func _init() -> void:
	var seed_value := 1337
	var days := 16
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.get_slice("=", 1))
		elif a.begins_with("--days="):
			days = int(a.get_slice("=", 1))
	var w := World.new_game(seed_value)
	w.set_profile("story")
	w.run_ticks(World.TICKS_PER_DAY * days)
	var dump := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dump="):
			dump = a.get_slice("=", 1)
	if dump != "":
		var f := FileAccess.open(dump, FileAccess.WRITE)
		if f != null:
			for e in w.eventlog.entries:
				f.store_line(JSON.stringify(e))
			f.close()
			print("dumped ", w.eventlog.entries.size(), " entries to ", dump)
	var v := StoryActs.judge(w.eventlog.entries, StoryActs.load_config())
	print("seed=", seed_value, " days=", days, " verdict=", StoryActs.report(v))
	for r in v["acts"]:
		print("  act ", r["id"], " ok=", r["ok"], " day=", r["day"], " ", r["title"])
	for e in w.eventlog.entries:
		if WANT.has(str(e.get("action", ""))):
			print("  d", e.get("day"), " ", e.get("time"), " ", e.get("action"), " ",
				e.get("actor_name"), " ", e.get("reason"))
	quit(0)