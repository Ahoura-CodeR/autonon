extends SceneTree
## Read-only SHOT LIST for a seed: every moment worth filming (crime, date/kiss/confession, big story
## event), whether it can actually be SEEN on screen, and the exact recording command for it.
## Touches nothing in src/. The sim is only stepped, so the seed's log is unchanged.
## Run: godot --headless --path . -s res://tools/probe_shotlist.gd -- --seed=7 --days=17
## Output: printed + out/shotlist_<seed>.txt  (send me that file)
##
## READY means: the second person is really there. Dates: partner doing the same thing in the same
## building (cafe), or both outdoors within 6 m. Crimes: thief and victim both outdoors, victim = the
## one the sim picked. Dates are tracked for the whole activity, so READY carries the first minute at
## which the pair is really together, not just the minute the activity began.
## Timing in the take: speed 1 = 18 s of video per city hour (0.3 s per city minute).

const CRIME: Array = ["pickpocket", "steal", "fight"]
const LOVE: Array = ["date", "confess_love", "kiss"]
const SEE_DIST: float = 6.0   # same radius the sim and the view use for "next to each other"


func _init() -> void:
	var seed_value: int = 7
	var days: int = 17
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.get_slice("=", 1))
		elif a.begins_with("--days="):
			days = int(a.get_slice("=", 1))
	var w: World = World.new_game(seed_value)
	w.set_profile("story")
	var events: Array = []
	w.event_logged.connect(func(e: Dictionary) -> void: events.append(e))

	var rows: Array = []                 # {d, m, text}
	var seen: Dictionary = {}
	var live: Array = []                 # love acts still being watched for the moment the pair is together
	var counts: Dictionary = {}
	var total: int = World.TICKS_PER_DAY * days
	for i in total:
		w.run_ticks(1)
		# 1) watched love acts: first moment the pair is really together
		var still: Array = []
		for L in live:
			var c: Citizen = L["c"]
			var running: bool = c.alive and str(c.act.get("type", "")) == "activity" \
					and str(c.act.get("aid", "")) == str(L["aid"]) \
					and int(c.act.get("started", -1)) == int(L["started"])
			if not running:
				_finish_love(L, rows, counts)
				continue
			var st: Dictionary = _together(w, c, str(L["aid"]))
			if bool(st["ok"]):
				L["ready_d"] = w.day()
				L["ready_m"] = w.minute_of_day()
				L["place"] = st["place"]
				_finish_love(L, rows, counts)
				continue
			L["why"] = st["why"]
			still.append(L)
		live = still
		# 2) new activities starting their "do" phase this tick
		for c: Citizen in w.citizen_list:
			if not c.alive:
				continue
			if str(c.act.get("type", "")) != "activity" or str(c.act.get("phase", "")) != "do":
				continue
			var aid: String = str(c.act.get("aid", ""))
			if not (aid in CRIME or aid in LOVE):
				continue
			var key: String = "%d|%d" % [c.id, int(c.act.get("started", 0))]
			if seen.has(key):
				continue
			seen[key] = true
			if aid in CRIME:
				rows.append(_crime_row(w, c, aid, counts))
			else:
				var st2: Dictionary = _together(w, c, aid)
				var L2: Dictionary = {"c": c, "aid": aid, "started": int(c.act.get("started", 0)),
						"start_d": w.day(), "start_m": w.minute_of_day(), "ready_d": -1, "ready_m": -1,
						"place": st2["place"], "why": st2["why"], "name": c.name,
						"mate": _mate_name(w, c)}
				if bool(st2["ok"]):
					L2["ready_d"] = w.day()
					L2["ready_m"] = w.minute_of_day()
					_finish_love(L2, rows, counts)
				else:
					live.append(L2)
	for L3 in live:
		_finish_love(L3, rows, counts)

	for e: Dictionary in events:
		if Director.score(e) < 5:
			continue
		var t: String = str(e.get("time", "00:00"))
		var m: int = int(t.get_slice(":", 0)) * 60 + int(t.get_slice(":", 1))
		var who: String = str(e.get("actor_name", ""))
		var act: String = str(e.get("action", ""))
		var cmd: String = _cmd(int(e.get("day", 1)), m, who)
		rows.append({"d": int(e.get("day", 1)), "m": m, "text": "%s  EVENT %s  %s  reason=%s  %s" % [
				_stamp(int(e.get("day", 1)), m), act, who if who != "" else "-", str(e.get("reason", "-")), cmd]})
		counts["event"] = int(counts.get("event", 0)) + 1

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["d"]) * 1440 + int(a["m"]) < int(b["d"]) * 1440 + int(b["m"]))
	var out: String = "# shot list  seed %d  days %d\n\n## counts\n" % [seed_value, days]
	var keys: Array = counts.keys()
	keys.sort()
	for k in keys:
		out += "- %s: %d\n" % [str(k), int(counts[k])]
	out += "\n## rows (chronological)\n"
	out += "# time  KIND  who  verdict  place  -> command args (add --seed=%d --speed=1 --profile=story --hideui=1 --litnight=1)\n" % seed_value
	for r in rows:
		out += str(r["text"]) + "\n"
	print(out)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	var f: FileAccess = FileAccess.open("res://out/shotlist_%d.txt" % seed_value, FileAccess.WRITE)
	if f != null:
		f.store_string(out)
		f.close()
	quit(0)


func _stamp(day: int, m: int) -> String:
	return "day %d %02d:%02d" % [day, m / 60, m % 60]


func _mate_name(w: World, c: Citizen) -> String:
	var mate: Citizen = w.citizens.get(int(c.act.get("target", -1)))
	return "-" if mate == null else mate.name


## Are the two really together right now? Cafe (a real building id): same activity, same building.
## Outdoors (building id -1 for everybody, so the id proves nothing): both outside and within SEE_DIST.
func _together(w: World, c: Citizen, aid: String) -> Dictionary:
	var bid: int = int(c.act.get("building", -1))
	var mate: Citizen = w.citizens.get(int(c.act.get("target", -1)))
	var place: String = "cafe#%d" % bid if bid >= 0 else "outdoor"
	if mate == null or not mate.alive:
		return {"ok": false, "why": "no partner", "place": place}
	if str(mate.act.get("aid", "")) != aid:
		return {"ok": false, "why": "partner doing %s" % str(mate.act.get("aid", "-")), "place": place}
	if bid >= 0:
		if int(mate.act.get("building", -2)) != bid:
			return {"ok": false, "why": "partner in another building", "place": place}
		return {"ok": true, "why": "", "place": place}
	if c.inside or mate.inside:
		return {"ok": false, "why": "partner indoors", "place": place}
	var d: float = Vector2(c.pos).distance_to(Vector2(mate.pos))
	if d > SEE_DIST:
		return {"ok": false, "why": "partner %.0f m away" % d, "place": place}
	return {"ok": true, "why": "", "place": place}


func _finish_love(L: Dictionary, rows: Array, counts: Dictionary) -> void:
	if bool(L.get("done", false)):
		return
	L["done"] = true
	var ready: bool = int(L["ready_d"]) >= 0
	var d: int = int(L["ready_d"]) if ready else int(L["start_d"])
	var m: int = int(L["ready_m"]) if ready else int(L["start_m"])
	var verdict: String = "READY" if ready else "WEAK(%s)" % str(L["why"])
	counts["love_ready" if ready else "love_weak"] = int(counts.get("love_ready" if ready else "love_weak", 0)) + 1
	rows.append({"d": d, "m": m, "text": "%s  %s  %s + %s  %s  %s  %s" % [
			_stamp(d, m), str(L["aid"]).to_upper(), str(L["name"]), str(L["mate"]), verdict, str(L["place"]),
			_cmd(d, m, str(L["name"]))]})


func _crime_row(w: World, c: Citizen, aid: String, counts: Dictionary) -> Dictionary:
	var bid: int = int(c.act.get("building", -1))
	var victim: Citizen = Activities._nearby_partner(c, w, bid)
	var verdict: String = "READY"
	if c.inside:
		verdict = "CAPTION_ONLY(thief indoors)"
	elif victim == null:
		verdict = "CAPTION_ONLY(no victim)"
	elif victim.inside or not victim.alive:
		verdict = "CAPTION_ONLY(victim indoors)"
	counts["crime_ready" if verdict == "READY" else "crime_caption_only"] = \
			int(counts.get("crime_ready" if verdict == "READY" else "crime_caption_only", 0)) + 1
	var d: int = w.day()
	var m: int = w.minute_of_day()
	var vn: String = "-" if victim == null else victim.name
	return {"d": d, "m": m, "text": "%s  %s  thief=%s  victim=%s  %s  %s" % [
			_stamp(d, m), aid.to_upper(), c.name, vn, verdict, _cmd(d, m, c.name)]}


## Start one clock hour before the moment (the engine can only start on the hour). A 06:00 moment sits at
## hour 5 of the previous city day. Speed 1 = 18 s per city hour, so seconds-in = minutes since start x 0.3.
func _cmd(day: int, m: int, who: String) -> String:
	var h: int = m / 60
	var sd: int = day
	var sh: int = posmod(h - 1, 24)
	if h == 6:
		sd = day - 1
	sd = maxi(1, sd)
	var mins: int = posmod(m - sh * 60, 1440)
	var follow: String = "" if who == "" else "--follow=%s " % who
	return "-> %s--start-day=%d --start-hour=%d  (~%ds in, take 35s)" % [follow, sd, sh, int(round(mins * 0.3))]
