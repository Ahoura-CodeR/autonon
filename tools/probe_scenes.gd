extends SceneTree
## Scene finder: for every kind of scene the video needs (gym, restaurant, food, work, date, kiss, strike,
## sentence, street life, ...) it picks up to 5 good, different moments from the real simulation, and writes
## a ready-to-run recording script for them. Read-only: only steps the sim, touches nothing in src/.
## Run:  godot --headless --path . -s res://tools/probe_scenes.gd -- --seed=7 --days=17
## Out:  out/scenes_<seed>.txt  (the list, to read / send me)   out/scenes_<seed>.sh  (the recorder)
## Then: bash out/scenes_7.sh            records everything
##       bash out/scenes_7.sh gym work   records only those scenes
## Clips land in recordings/scenes/<scene>_<n>.avi ; pick the best of each in your editor.
##
## A moment is better when: more people around the filmed citizen (crowd), daytime for day scenes, and for
## pair scenes (date/kiss/pickpocket) the second person is really there. Same person never twice for one
## scene, at most 2 per day, so the 5 are really different. Speed 1 = 18 s of video per city hour.

const SEE_DIST: float = 6.0
const PICKS: int = 5
const LEAD_MIN: int = 30      # the clip starts this many city minutes before the moment (= 9 s at speed 1)
const CLIP_SECS: int = 25     # 9 s of walk-up, then the moment and what follows
const NIGHT_SCENES: Array = ["club", "bar", "date", "kiss", "confess", "cinema"]
const SCENE_OF_AID: Dictionary = {
	"gym_workout": "gym", "restaurant_meal": "restaurant", "cafe_sit": "cafe", "cinema": "cinema",
	"club_dance": "club", "bar_night": "bar", "boardgame": "boardgame", "library_study": "library",
	"school_class": "school", "university": "university", "hospital_visit": "hospital",
	"family_dinner": "family_dinner", "eat_home": "food_home", "grocery": "market",
	"date": "date", "kiss": "kiss", "confess_love": "confess", "pickpocket": "pickpocket",
}
const SCENE_OF_TYPE: Dictionary = {
	"work": "work", "eat_out": "restaurant", "eat": "food_home", "buy_food": "market", "socialize": "social",
}
const SCENE_OF_EVENT: Dictionary = {
	"strike": "strike", "sentenced": "sentence", "arrested": "arrest", "married": "married",
	"elected_mayor": "mayor", "fell_in_love": "fell_in_love", "confess_love": "confess_event",
}
const PAIR_SCENES: Array = ["date", "kiss", "confess"]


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

	var cands: Array = []                  # {scene, d, m, who, mate, score, note}
	var seen: Dictionary = {}
	var live: Array = []                   # pair acts waiting for the moment both are together
	var street_done: Dictionary = {}
	var total: int = World.TICKS_PER_DAY * days
	for i in total:
		w.run_ticks(1)
		# pair scenes: first moment the two are really together
		var still: Array = []
		for L in live:
			var c: Citizen = L["c"]
			var running: bool = c.alive and str(c.act.get("type", "")) == "activity" \
					and str(c.act.get("aid", "")) == str(L["aid"]) and int(c.act.get("started", -1)) == int(L["started"])
			if not running:
				continue
			var st: Dictionary = _together(w, c, str(L["aid"]))
			if bool(st["ok"]):
				cands.append(_cand(str(L["scene"]), w.day(), w.minute_of_day(), c, _mate(w, c), w))
				continue
			still.append(L)
		live = still
		# street life samples: the most crowded outdoor citizen at three times a day
		var mod: int = w.minute_of_day()
		for slot in [540, 750, 1110]:
			var sk: String = "%d_%d" % [w.day(), slot]
			if mod == slot and not street_done.has(sk):
				street_done[sk] = true
				var best: Citizen = null
				var best_n: int = 0
				for c2: Citizen in w.citizen_list:
					if not c2.alive or c2.inside:
						continue
					var n2: int = 0
					for o2: Citizen in w.citizen_list:
						if o2 != c2 and o2.alive and not o2.inside and Vector2(o2.pos).distance_to(Vector2(c2.pos)) <= 12.0:
							n2 += 1
					if n2 > best_n:
						best_n = n2
						best = c2
				if best != null and best_n >= 2:
					var cs: Dictionary = _cand("street_life", w.day(), mod, best, null, w)
					cs["score"] = float(best_n) + 3.0
					cs["note"] = "%d people within 12 m" % best_n
					cands.append(cs)
		# new acts in their performing phase
		for c3: Citizen in w.citizen_list:
			if not c3.alive:
				continue
			var scene: String = _scene_of(c3)
			if scene == "":
				continue
			var key: String = "%d|%d" % [c3.id, int(c3.act.get("started", 0))]
			if seen.has(key):
				continue
			seen[key] = true
			if scene in PAIR_SCENES:
				var st2: Dictionary = _together(w, c3, str(c3.act.get("aid", "")))
				if bool(st2["ok"]):
					cands.append(_cand(scene, w.day(), w.minute_of_day(), c3, _mate(w, c3), w))
				else:
					live.append({"c": c3, "aid": str(c3.act.get("aid", "")), "started": int(c3.act.get("started", 0)), "scene": scene})
			elif scene == "pickpocket":
				var victim: Citizen = w.citizens.get(int(c3.act.get("target", -1)))
				if victim != null and victim.alive and not victim.inside and not c3.inside \
						and Vector2(c3.pos).distance_to(Vector2(victim.pos)) <= SEE_DIST:
					var cp: Dictionary = _cand(scene, w.day(), w.minute_of_day(), c3, victim, w)
					cp["score"] = float(cp["score"]) + 6.0
					cands.append(cp)
			else:
				cands.append(_cand(scene, w.day(), w.minute_of_day(), c3, null, w))

	# story events (strike, sentence, arrest, married, mayor, love)
	for e: Dictionary in events:
		var act: String = str(e.get("action", ""))
		if not SCENE_OF_EVENT.has(act):
			continue
		var t: String = str(e.get("time", "00:00"))
		var m: int = int(t.get_slice(":", 0)) * 60 + int(t.get_slice(":", 1))
		var sc: String = str(SCENE_OF_EVENT[act])
		var h: int = m / 60
		var ev: Dictionary = {"scene": sc, "d": int(e.get("day", 1)), "m": m, "who": str(e.get("actor_name", "")),
				"mate": "", "score": float(Director.score(e)) * 2.0 + (3.0 if h >= 8 and h <= 19 else 0.0),
				"note": "%s (%s)" % [act, str(e.get("reason", "-"))], "crowd": 0, "bid": -1}
		if ev["who"] != "":
			cands.append(ev)

	var by_scene: Dictionary = {}
	for c4 in cands:
		var s: String = str(c4["scene"])
		if not by_scene.has(s):
			by_scene[s] = []
		(by_scene[s] as Array).append(c4)
	var names: Array = by_scene.keys()
	names.sort()
	var txt: String = "# scene candidates  seed %d  days %d\n# 5 different moments per scene; record them all and pick the best by eye.\n" % [seed_value, days]
	var sh: String = _script_head(seed_value)
	var missing: Array = []
	for nm in names:
		var picked: Array = _pick(by_scene[nm] as Array, str(nm) in NIGHT_SCENES)
		txt += "\n## %s  (%d found, %d picked)\n" % [str(nm), (by_scene[nm] as Array).size(), picked.size()]
		var idx: int = 0
		for p in picked:
			idx += 1
			var cmd: Dictionary = _cmd(int(p["d"]), int(p["m"]))
			var who: String = str(p["who"])
			txt += "  %d. day %d %02d:%02d  %s%s  score=%.1f  %s  (clip from %02d:%02d, event ~%ds in)\n" % [idx, int(p["d"]), int(p["m"]) / 60,
					int(p["m"]) % 60, who, "" if str(p["mate"]) == "" else " + " + str(p["mate"]),
					float(p["score"]), str(p["note"]), int(cmd["sh"]), int(cmd["sm"]), int(cmd["secs"])]
			sh += "rec %s %d \"%s\" %d %d %d %d\n" % [str(nm), idx, who, int(cmd["sd"]), int(cmd["sh"]), int(cmd["sm"]), CLIP_SECS * 30]
		if picked.size() < PICKS:
			missing.append("%s (%d)" % [str(nm), picked.size()])
	# city orbit: no citizen, five times of day
	txt += "\n## orbit  (fixed camera, five times of day)\n"
	var orb: Array = [[3, 7], [5, 12], [8, 15], [10, 18], [12, 21]]
	var oi: int = 0
	for o in orb:
		oi += 1
		txt += "  %d. day %d, %02d:00\n" % [oi, int(o[0]), int(o[1])]
		sh += "rec orbit %d \"\" %d %d 0 600 --camera=2\n" % [oi, int(o[0]), int(o[1])]
	if not missing.is_empty():
		txt += "\n# fewer than %d moments exist for: %s\n" % [PICKS, ", ".join(PackedStringArray(missing))]
	print(txt)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	var f: FileAccess = FileAccess.open("res://out/scenes_%d.txt" % seed_value, FileAccess.WRITE)
	if f != null:
		f.store_string(txt)
		f.close()
	var g: FileAccess = FileAccess.open("res://out/scenes_%d.sh" % seed_value, FileAccess.WRITE)
	if g != null:
		g.store_string(sh)
		g.close()
	quit(0)


func _script_head(seed_value: int) -> String:
	var s: String = "#!/usr/bin/env bash\n"
	s += "# Records the scene candidates. Usage: bash out/scenes_%d.sh [scene ...]   (no names = all scenes)\n" % seed_value
	s += "# Needs the WINDOWED Godot exe (headless writes empty movies). A clip that already exists is skipped.\n"
	s += "GR=\"${GR:-/c/Users/Ahoura/Desktop/Godot_v4.4-stable_win64.exe}\"\n"
	s += "ARGS=(\"$@\")\nmkdir -p recordings/scenes\n"
	s += "want() { [ ${#ARGS[@]} -eq 0 ] && return 0; for a in \"${ARGS[@]}\"; do [ \"$a\" = \"$1\" ] && return 0; done; return 1; }\n"
	s += "rec() {  # scene idx follow day hour minute frames [extra args]\n"
	s += "  local sc=\"$1\" i=\"$2\" fol=\"$3\" d=\"$4\" h=\"$5\" mi=\"$6\" fr=\"$7\"; shift 7\n"
	s += "  want \"$sc\" || return 0\n"
	s += "  local out=\"recordings/scenes/${sc}_${i}.avi\" tmp=\"recordings/scenes/_tmp_${sc}_${i}.avi\"\n"
	s += "  [ -s \"$out\" ] && { echo \"skip $out\"; return 0; }\n"
	s += "  local folarg=\"\"; [ -n \"$fol\" ] && folarg=\"--follow=$fol\"\n"
	s += "  echo \"record $sc #$i  follow=$fol day=$d at $h:$mi\"\n"
	s += "  \"$GR\" --path . --write-movie \"$tmp\" --fixed-fps 30 --resolution 1280x720 --quit-after \"$fr\" -- --seed=%d --speed=1 --profile=story --hideui=1 --litnight=1 $folarg --start-day=\"$d\" --start-hour=\"$h\" --start-minute=\"$mi\" \"$@\"\n" % seed_value
	s += "  if [ -s \"$tmp\" ]; then mv \"$tmp\" \"$out\"; else echo \"FAILED $sc #$i (empty movie)\"; rm -f \"$tmp\"; fi\n"
	s += "}\n"
	return s


func _scene_of(c: Citizen) -> String:
	var t: String = str(c.act.get("type", ""))
	if t == "activity":
		if str(c.act.get("phase", "")) != "do":
			return ""
		return str(SCENE_OF_AID.get(str(c.act.get("aid", "")), ""))
	if c.state != "acting":
		return ""
	return str(SCENE_OF_TYPE.get(t, ""))


func _mate(w: World, c: Citizen) -> Citizen:
	return w.citizens.get(int(c.act.get("target", -1)))


## Candidate dictionary with a crowd-based score (others around the filmed person) and a daytime bonus.
func _cand(scene: String, day: int, m: int, c: Citizen, mate: Citizen, w: World) -> Dictionary:
	var bid: int = int(c.act.get("building", -1))
	var crowd: int = 0
	for o: Citizen in w.citizen_list:
		if o == c or not o.alive:
			continue
		if bid >= 0:
			if int(o.act.get("building", -2)) == bid and o.state == "acting":
				crowd += 1
		elif not o.inside and Vector2(o.pos).distance_to(Vector2(c.pos)) <= 10.0:
			crowd += 1
	var h: int = m / 60
	var day_bonus: float = 0.0
	if scene in NIGHT_SCENES:
		day_bonus = 3.0 if (h >= 17 or h < 3) else 0.0
	else:
		day_bonus = 3.0 if (h >= 8 and h <= 19) else 0.0
	return {"scene": scene, "d": day, "m": m, "who": c.name, "mate": "" if mate == null else mate.name,
			"score": float(mini(crowd, 8)) + day_bonus, "crowd": crowd, "bid": bid,
			"note": "crowd %d, %s" % [crowd, "indoor" if bid >= 0 else "outdoor"]}


## Both really there? Cafe: same activity, same building. Outdoors: both outside and within SEE_DIST.
func _together(w: World, c: Citizen, aid: String) -> Dictionary:
	var bid: int = int(c.act.get("building", -1))
	var mate: Citizen = w.citizens.get(int(c.act.get("target", -1)))
	if mate == null or not mate.alive:
		return {"ok": false}
	if str(mate.act.get("aid", "")) != aid:
		return {"ok": false}
	if bid >= 0:
		return {"ok": int(mate.act.get("building", -2)) == bid}
	if c.inside or mate.inside:
		return {"ok": false}
	return {"ok": Vector2(c.pos).distance_to(Vector2(mate.pos)) <= SEE_DIST}


## Up to PICKS moments: best score first, never the same person or the same building twice, at most 2 per
## day. If that leaves
## fewer than PICKS, a second pass allows repeats (but never the same exact minute).
func _pick(list: Array, _night: bool) -> Array:
	var sorted: Array = list.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["score"]) != float(b["score"]):
			return float(a["score"]) > float(b["score"])
		return int(a["d"]) * 1440 + int(a["m"]) < int(b["d"]) * 1440 + int(b["m"]))
	var out: Array = []
	var used_who: Dictionary = {}
	var used_bid: Dictionary = {}
	var per_day: Dictionary = {}
	for c in sorted:
		if out.size() >= PICKS:
			break
		var cb: int = int(c.get("bid", -1))
		if used_who.has(str(c["who"])) or int(per_day.get(int(c["d"]), 0)) >= 2 or (cb >= 0 and used_bid.has(cb)):
			continue
		out.append(c)
		used_who[str(c["who"])] = true
		if cb >= 0:
			used_bid[cb] = true
		per_day[int(c["d"])] = int(per_day.get(int(c["d"]), 0)) + 1
	if out.size() < PICKS:
		for c in sorted:
			if out.size() >= PICKS:
				break
			var dup: bool = false
			for p in out:
				if int(p["d"]) == int(c["d"]) and absi(int(p["m"]) - int(c["m"])) < 90 and str(p["who"]) == str(c["who"]):
					dup = true
					break
			if not dup and not out.has(c):
				out.append(c)
	return out


## Start LEAD_MIN city minutes before the moment (the engine takes --start-day/--start-hour/--start-minute).
## City day labels run 06:00 -> 05:59, so a start before 06:00 on a 06:xx moment belongs to the previous label.
func _cmd(day: int, m: int) -> Dictionary:
	var ms: int = posmod(m - LEAD_MIN, 1440)
	var sd: int = day
	if m >= 360 and ms < 360:
		sd = day - 1
	sd = maxi(1, sd)
	return {"sd": sd, "sh": ms / 60, "sm": ms % 60, "secs": int(round(LEAD_MIN * 0.3))}
