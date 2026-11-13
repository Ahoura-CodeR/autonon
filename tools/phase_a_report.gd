extends SceneTree
## Phase A check: run a headless city for N days and summarise what the citizens actually did.
## Usage: godot --headless --path . --script res://tools/phase_a_report.gd -- --days=7 --seed=1337

var frames := 0
var seed_value := 1337
var days := 7


func _parse_args() -> void:
	for raw in OS.get_cmdline_user_args():
		var s := str(raw).trim_prefix("--")
		var kv := s.split("=", true, 1)
		if kv.size() == 2 and kv[0] == "seed":
			seed_value = int(kv[1])
		elif kv.size() == 2 and kv[0] == "days":
			days = int(kv[1])


func _process(_delta: float) -> bool:
	frames += 1
	if frames > 1:
		return false
	_parse_args()
	var w := World.new_game(seed_value)
	var events: Array = []
	w.event_logged.connect(func(e: Dictionary) -> void: events.append(e))
	w.run_ticks(days * World.TICKS_PER_DAY + 1)

	var alive := 0
	var mood := 0.0
	var hunger := 0.0
	var fun := 0.0
	var meaning := 0.0
	for c in w.citizen_list:
		if c.alive:
			alive += 1
			mood += c.mood_v
			hunger += c.hunger
			fun += c.fun
			meaning += c.meaning
	var n := maxf(1.0, float(alive))

	var acts: Array = []
	for k in w.totals:
		if str(k).begins_with("act_") and not str(k) in ["act_activity"]:
			acts.append({"k": str(k), "n": int(w.totals[k])})
	acts.sort_custom(func(a, b): return int(a["n"]) > int(b["n"]))

	var lines: Array = []
	lines.append("# Phase A — %d روز، seed %d" % [days, seed_value])
	lines.append("")
	lines.append("جمعیت زنده: **%d** (مرگ: %d، مهاجر: %d)" % [alive, int(w.totals.get("deaths", 0)), int(w.totals.get("migrants", 0))])
	lines.append("میانگین خلق %.0f · سیری %.0f · سرگرمی %.0f · معنا %.0f" % [mood / n, hunger / n, fun / n, meaning / n])
	lines.append("فعالیت‌های متمایز: **%d**" % acts.size())
	lines.append("")
	lines.append("| فعالیت | تعداد |")
	lines.append("|---|---|")
	for item in acts.slice(0, 14):
		var aid := str(item["k"]).trim_prefix("act_")
		var def: Dictionary = Activities.get_def(aid)
		var fa := str(def.get("fa", aid))
		lines.append("| %s | %d |" % [fa, int(item["n"])])
	lines.append("")
	lines.append("## شمارنده‌های داستان")
	lines.append("- دعوا: %d · قرار: %d · جرم: %d · ازدواج‌میل: %d" % [
		int(w.totals.get("act_fight", 0)), int(w.totals.get("dates", 0)), int(w.totals.get("crimes", 0)), int(w.totals.get("romances", 0))])
	lines.append("- دوستی: %d · انتخابات: %d · آتش: %d · رویداد شهری: %d" % [
		int(w.totals.get("friendships", 0)), int(w.totals.get("elections", 0)), int(w.totals.get("fires", 0)), int(w.totals.get("world_events", 0))])
	lines.append("- بیکار در پایان: %d" % w.totals.get("unemployed", 0))
	lines.append("")
	lines.append("## ۱۲ رویداد مهم")
	for e in events:
		if str(e.get("severity", "info")) == "info" and str(e.get("type", "")) != "social_event":
			continue
		var who := str(e.get("actor_name", ""))
		var act := str(e.get("action", "")).replace("_", " ")
		var why := str(e.get("reason", "")).replace("_", " ")
		lines.append("- روز %d %s — %s %s%s" % [int(e.get("day", 0)), str(e.get("time", "")), who, act, (" (" + why + ")") if why != "" else ""])
		if lines.size() > 80:
			break

	DirAccess.make_dir_recursive_absolute("res://out")
	var f := FileAccess.open("res://out/phase_a_report.md", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines))
		f.close()

	print("PHASE_A alive=%d distinct_activities=%d deaths=%d migrants=%d dates=%d crimes=%d fights=%d friendships=%d romances=%d" % [
		alive, acts.size(), int(w.totals.get("deaths", 0)), int(w.totals.get("migrants", 0)),
		int(w.totals.get("dates", 0)), int(w.totals.get("crimes", 0)), int(w.totals.get("act_fight", 0)),
		int(w.totals.get("friendships", 0)), int(w.totals.get("romances", 0))])
	print("PHASE_A mood=%.0f hunger=%.0f fun=%.0f meaning=%.0f report=%s" % [
		mood / n, hunger / n, fun / n, meaning / n, ProjectSettings.globalize_path("res://out/phase_a_report.md")])
	return true
