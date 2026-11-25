extends SceneTree
## Read-only audit of what a seed will SHOW: every crime (does the view find a victim, is it the
## same one the sim picks), every date/kiss (does the partner come along) and venue use (gym, cafe).
## Touches nothing in src/. The sim is only stepped, so the seed's log is unchanged.
## Run: godot --headless --path . -s res://tools/probe_crime_audit.gd -- --seed=7 --days=17
## Output: printed + out/crime_audit_<seed>.txt  (send me that file)

const CRIME: Array = ["pickpocket", "steal", "scam", "fight", "murder"]
const LOVE: Array = ["date", "confess_love", "kiss", "gift", "invite_home"]
const VENUE: Array = ["gym_workout", "cafe_sit", "restaurant_meal"]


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
	var seen: Dictionary = {}
	var counts: Dictionary = {}
	var rows: Array = []
	var total: int = World.TICKS_PER_DAY * days
	for i in total:
		w.run_ticks(1)
		for c: Citizen in w.citizen_list:
			if not c.alive:
				continue
			if str(c.act.get("type", "")) != "activity" or str(c.act.get("phase", "")) != "do":
				continue
			var aid: String = str(c.act.get("aid", ""))
			if not (aid in CRIME or aid in LOVE or aid in VENUE):
				continue
			var key: String = "%d|%d" % [c.id, int(c.act.get("started", 0))]
			if seen.has(key):
				continue
			seen[key] = true
			counts[aid] = int(counts.get(aid, 0)) + 1
			if aid in CRIME:
				rows.append(_crime_row(w, c, aid, counts))
			elif aid in LOVE:
				rows.append(_love_row(w, c, aid, counts))
			else:
				rows.append("%s  %s  %s  inside=%s" % [_when(w), aid, c.name, str(c.inside)])
	var out: String = "# crime/date/venue audit  seed %d  days %d\n\n## counts\n" % [seed_value, days]
	var keys: Array = counts.keys()
	keys.sort()
	for k in keys:
		out += "- %s: %d\n" % [str(k), int(counts[k])]
	out += "\n## rows (crime: view victim = same pick as the view (Activities._nearby_partner, 6.0; indoor/dead victim = none), sim victim = Activities._nearby_partner at the start of the act)\n"
	for r in rows:
		out += str(r) + "\n"
	print(out)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	var f: FileAccess = FileAccess.open("res://out/crime_audit_%d.txt" % seed_value, FileAccess.WRITE)
	if f != null:
		f.store_string(out)
		f.close()
	quit(0)


func _when(w: World) -> String:
	var m: int = w.minute_of_day()
	return "day %d %02d:%02d" % [w.day(), m / 60, m % 60]


func _crime_row(w: World, c: Citizen, aid: String, counts: Dictionary) -> String:
	var bid: int = int(c.act.get("building", -1))
	# Mirrors src/view/city_actors.gd: the view uses the sim's own pick, and an indoor or dead victim means no target.
	var view_victim: Citizen = Activities._nearby_partner(c, w, bid)
	if view_victim != null and not c.inside and (view_victim.inside or not view_victim.alive):
		view_victim = null
	var sim_victim: Citizen = Activities._nearby_partner(c, w, bid)
	var vv: String = "-" if view_victim == null else view_victim.name
	var sv: String = "-" if sim_victim == null else sim_victim.name
	var tag: String = "ok"
	if c.inside:
		tag = "THIEF_INSIDE(view shows no victim)"
		counts["crime_inside"] = int(counts.get("crime_inside", 0)) + 1
	elif view_victim == null:
		tag = "NO_VIEW_VICTIM(grabs air)"
		counts["crime_no_view_victim"] = int(counts.get("crime_no_view_victim", 0)) + 1
	elif sim_victim == null or sim_victim.id != view_victim.id:
		tag = "MISMATCH"
		counts["crime_mismatch"] = int(counts.get("crime_mismatch", 0)) + 1
	return "%s  %s  thief=%s  view=%s  sim=%s  %s" % [_when(w), aid, c.name, vv, sv, tag]


func _love_row(w: World, c: Citizen, aid: String, counts: Dictionary) -> String:
	var mate: Citizen = w.citizens.get(int(c.act.get("target", -1)))
	var paired: bool = mate != null and mate.alive and str(mate.act.get("aid", "")) == aid \
			and int(mate.act.get("building", -2)) == int(c.act.get("building", -1))
	if not paired:
		counts["love_unpaired"] = int(counts.get("love_unpaired", 0)) + 1
	var mn: String = "-" if mate == null else mate.name
	return "%s  %s  %s + %s  %s" % [_when(w), aid, c.name, mn, "paired" if paired else "SOLO(mate not there)"]
