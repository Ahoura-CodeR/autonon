extends SceneTree
## Ranks seeds by story variety. Usage:
##   godot --headless --path . --script res://tools/scan_seeds.gd -- --n=30 --days=10 --first=1 --profile=balanced --top=5
## Writes out/seeds.md: top seeds with their best story arcs (names and reasons) plus a compact full ranking.

func _init() -> void:
	var n := 30
	var days := 10
	var first := 1
	var top := 5
	var profile := ""
	var out_name := "seeds"
	for raw in OS.get_cmdline_user_args():
		var s := str(raw).trim_prefix("--")
		if s.begins_with("n="): n = int(s.get_slice("=", 1))
		elif s.begins_with("days="): days = int(s.get_slice("=", 1))
		elif s.begins_with("first="): first = int(s.get_slice("=", 1))
		elif s.begins_with("top="): top = int(s.get_slice("=", 1))
		elif s.begins_with("profile="): profile = s.get_slice("=", 1)
		elif s.begins_with("out="): out_name = s.get_slice("=", 1)
	var acts_cfg := StoryActs.load_config()
	if acts_cfg.is_empty():
		print("WARNING: no story_acts.json, judging is off")
	var rows: Array = []
	for seed_value in range(first, first + n):
		var w := World.new_game(seed_value)
		if profile != "":
			(w.cfg["drama"] as Dictionary)["profile"] = profile
		w.run_ticks(World.TICKS_PER_DAY * days)
		var arcs: Array = Director.story_arcs(w.eventlog.entries)
		var pop: int = Demography.alive_count(w)
		var sc: int = Director.seed_score(w.eventlog.entries, arcs, pop)
		var verdict: Dictionary = StoryActs.judge(w.eventlog.entries, acts_cfg)
		rows.append({"seed": seed_value, "score": sc, "arcs": arcs, "kinds": Director.kinds_of(arcs), "pop": pop, "verdict": verdict})
		print("seed ", seed_value, " score ", sc, " kinds ", (rows[-1]["kinds"] as Array).size(), " pop ", pop, " acts ", "PASS" if bool(verdict["ok"]) else "FAIL " + _ids(verdict["failed"]))
	rows.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]) if a["score"] != b["score"] else int(a["seed"]) < int(b["seed"]))
	var t := "# Best seeds (%d seeds x %d days, profile %s)\n\n" % [n, days, profile if profile != "" else "default"]
	t += _acts_section(rows, acts_cfg, days, profile)
	for i in mini(top, rows.size()):
		var r: Dictionary = rows[i]
		t += "## #%d  seed %d  score %d  (%d story kinds, pop %d)\n" % [i + 1, int(r["seed"]), int(r["score"]), (r["kinds"] as Array).size(), int(r["pop"])]
		var shown := 0
		var seen_kinds: Array = []
		for a in r["arcs"]:
			if shown >= 3:
				break
			if not seen_kinds.has(str(a["kind"])):
				seen_kinds.append(str(a["kind"]))
				t += "- [%s] %s (day %d, why: %s)\n" % [a["kind"], a["text"], int(a["last_day"]), a["reason"]]
				shown += 1
		for a in r["arcs"]:
			if shown >= 3:
				break
			var line := "- [%s] %s (day %d, why: %s)\n" % [a["kind"], a["text"], int(a["last_day"]), a["reason"]]
			if not t.contains(line):
				t += line
				shown += 1
		if shown == 0:
			t += "- (no multi-step story)\n"
		t += "\n"
	t += "## Full ranking\n\n| seed | score | kinds | pop | acts |\n|---|---|---|---|---|\n"
	for r in rows:
		t += "| %d | %d | %s | %d | %s |\n" % [int(r["seed"]), int(r["score"]), ", ".join(r["kinds"]), int(r["pop"]), "pass" if bool((r["verdict"] as Dictionary)["ok"]) else "fail"]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	var f := FileAccess.open("res://out/%s.md" % out_name, FileAccess.WRITE)
	f.store_string(t)
	f.close()
	quit()


func _ids(ids: Array) -> String:
	var out: Array = []
	for i in ids:
		out.append(str(i))
	return "/".join(out)


## Which acts the seeds actually played, and for the ones that broke, the act and the reason.
func _acts_section(rows: Array, cfg: Dictionary, days: int, profile: String) -> String:
	var acts: Array = cfg.get("acts", [])
	var counts: Array = []
	counts.resize(acts.size())
	counts.fill(0)
	var passed: Array = []
	for r in rows:
		var v: Dictionary = r["verdict"]
		var per: Array = v["acts"]
		for i in acts.size():
			if bool(per[i]["ok"]):
				counts[i] += 1
		if bool(v["ok"]):
			passed.append(r["seed"])
	var t := "## Acts (%d seeds x %d days, profile %s)\n\n" % [rows.size(), days, profile if profile != "" else "default"]
	for i in acts.size():
		t += "- پردهٔ %d — %s (روز %s-%s): %d از %d seed\n" % [int(acts[i]["id"]), str(acts[i]["title"]), str(acts[i]["from"]), str(acts[i]["to"]), int(counts[i]), rows.size()]
	if passed.is_empty():
		t += "\n**هیچ seedی همهٔ پرده‌ها را به ترتیب نداد.**\n\n"
	else:
		t += "\n**Seeds with all acts in order: %s**\n\n" % ", ".join(passed.map(func(s): return str(s)))
	t += "| seed | verdict |\n|---|---|\n"
	for r in rows:
		t += "| %d | %s |\n" % [int(r["seed"]), StoryActs.report(r["verdict"])]
	return t + "\n"
