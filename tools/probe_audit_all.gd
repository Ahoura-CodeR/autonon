extends SceneTree
## Read-only audit of "can this beat be filmed": for every catalogue activity, was there a real
## partner/victim, a real venue (not an ALIAS stand-in), and was the actor outdoors where the camera
## can see them. Nothing under data/ or src/ is touched.
## Run: godot --headless --path . -s res://tools/probe_audit_all.gd -- --seed=7 --days=17
## Writes out/audit_all_<seed>.txt and prints a summary.

const PAIR_AIDS := ["date", "confess_love", "kiss", "gift", "invite_home", "chat", "argue", "marry",
	"divorce", "family_dinner", "hospital_visit", "boardgame", "play_with_child"]
const CRIME_AIDS := ["steal", "pickpocket", "fight", "murder", "arson", "scam", "bribe", "vandalize"]


func _init() -> void:
	var seed_value := 7
	var days := 17
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.get_slice("=", 1))
		elif a.begins_with("--days="):
			days = int(a.get_slice("=", 1))
	var w := World.new_game(seed_value)
	w.set_profile("story")
	var lines: Array = []
	lines.append("# audit  seed %d  days %d" % [seed_value, days])

	# ---- what the city actually contains
	var census := {}
	for b in w.building_list:
		census[b.type] = int(census.get(b.type, 0)) + 1
	var kinds := census.keys()
	kinds.sort()
	lines.append("")
	lines.append("## buildings built")
	var parts := PackedStringArray()
	for k in kinds:
		parts.append("%s=%d" % [k, int(census[k])])
	lines.append("  " + " ".join(parts))
	# which activity tags have no building of their type (they fall back through ALIAS)
	var aliased := {}
	for def in Activities.all():
		for tag in def.get("loc", []):
			var t := str(tag)
			if t == "outdoor":
				continue
			if int(census.get(t, 0)) == 0:
				aliased[t] = str(Activities.ALIAS.get(t, t))
	var atags := aliased.keys()
	atags.sort()
	lines.append("## venue types missing (activity falls back)")
	var aparts := PackedStringArray()
	for t in atags:
		aparts.append("%s->%s" % [t, aliased[t]])
	lines.append("  " + (" ".join(aparts) if aparts.size() > 0 else "-"))

	# ---- per activity: partner/victim real? venue real? actor visible?
	var stats := {}          # aid -> Dictionary of counters
	var arrests: Array = []  # {day, actor, police_dist, court, prison}
	var seen_entries := 0
	var prev := {}           # cid -> aid+phase key
	var halls := w.buildings_of_type("townhall").size() + w.buildings_of_type("court").size()
	for _i in World.TICKS_PER_DAY * days:
		w.tick_once()
		# new log entries: the arrest chain gets its police distance measured at the tick it fires
		while seen_entries < w.eventlog.entries.size():
			var e: Dictionary = w.eventlog.entries[seen_entries]
			seen_entries += 1
			if str(e.get("action", "")) != "arrested":
				continue
			var who := int(e.get("actor", -1))
			var crim: Citizen = w.citizens.get(who)
			var pd := 999.0
			if crim != null:
				pd = _nearest_police(w, crim)
			arrests.append({
				"day": int(e.get("day", 0)), "name": str(e.get("actor_name", "?")),
				"police_dist": pd, "courts": w.buildings_of_type("court").size(),
				"prisons": w.buildings_of_type("prison").size(), "halls": halls,
			})
		# activity arrivals (travel -> do)
		for c in w.citizen_list:
			if not c.alive:
				continue
			var act: Dictionary = c.act
			if str(act.get("type", "")) != "activity":
				prev[c.id] = ""
				continue
			var aid := str(act.get("aid", ""))
			var key := aid + "|" + str(act.get("phase", ""))
			var was: String = str(prev.get(c.id, ""))
			prev[c.id] = key
			if not (was.begins_with(aid + "|travel") and str(act.get("phase", "")) == "do"):
				continue
			var s: Dictionary = stats.get(aid, {})
			if s.is_empty():
				s = {"arrivals": 0, "outdoor": 0, "indoor": 0, "alias": 0, "target": 0,
					"partner_same_place": 0, "partner_near": 0, "partner_here": 0,
					"victim_near": 0, "victim_none": 0, "police_near": 0, "sum_pdist": 0.0}
			s["arrivals"] = int(s["arrivals"]) + 1
			var bid := int(act.get("building", -1))
			if c.inside:
				s["indoor"] = int(s["indoor"]) + 1
			else:
				s["outdoor"] = int(s["outdoor"]) + 1
			# venue real or a stand-in for a type the city does not have
			var def: Dictionary = Activities.get_def(aid)
			if bid >= 0:
				var b: Building = w.buildings.get(bid)
				if b != null and not (def.get("loc", []) as Array).has(b.type):
					s["alias"] = int(s["alias"]) + 1
			# partner / victim
			var mate_id := int(act.get("target", -1))
			if mate_id >= 0:
				s["target"] = int(s["target"]) + 1
			var best := 999.0
			var mate_here := false
			for o in w.citizen_list:
				if o == c or not o.alive or o.inside:
					continue
				var dd := Vector2(o.pos).distance_to(Vector2(c.pos))
				if dd < best:
					best = dd
				if o.id == mate_id:
					if o.inside == c.inside and (bid < 0 or int(o.act.get("building", -2)) == bid):
						mate_here = true
			if aid in PAIR_AIDS:
				if mate_here:
					s["partner_here"] = int(s["partner_here"]) + 1
				if best <= 6.0:
					s["partner_near"] = int(s["partner_near"]) + 1
			if aid in CRIME_AIDS:
				if best <= 6.0:
					s["victim_near"] = int(s["victim_near"]) + 1
				else:
					s["victim_none"] = int(s["victim_none"]) + 1
				var pd := _nearest_police(w, c)
				s["sum_pdist"] = float(s["sum_pdist"]) + pd
				if pd <= 12.0:
					s["police_near"] = int(s["police_near"]) + 1
			stats[aid] = s

	# ---- report
	lines.append("")
	lines.append("## per activity (arrivals, where they happened, partner/victim reality)")
	lines.append("  %-16s %5s %7s %6s %5s %6s %7s %7s" % ["activity", "arr", "outdoor", "indoor", "alias", "target", "mate@", "near6m"])
	var ids := stats.keys()
	ids.sort()
	for aid in ids:
		var s: Dictionary = stats[aid]
		lines.append("  %-16s %5d %7d %6d %5d %6d %7d %7d" % [aid, int(s["arrivals"]), int(s["outdoor"]),
			int(s["indoor"]), int(s["alias"]), int(s["target"]), int(s["partner_here"]),
			int(s["partner_near"]) if aid in PAIR_AIDS else int(s["victim_near"])])
		if aid in CRIME_AIDS:
			lines.append("       crime detail: victim within 6 m %d / none %d, police within 12 m %d, mean police dist %.1f m" % [
				int(s["victim_near"]), int(s["victim_none"]), int(s["police_near"]),
				float(s["sum_pdist"]) / maxf(1.0, float(s["arrivals"]))])
	lines.append("")
	lines.append("## arrests in this run (police distance measured at the tick it fired)")
	for a in arrests:
		lines.append("  day %d  %s  police %.1f m  courts=%d prisons=%d halls=%d" % [int(a["day"]),
			str(a["name"]), float(a["police_dist"]), int(a["courts"]), int(a["prisons"]), int(a["halls"])])
	if arrests.is_empty():
		lines.append("  none")
	var path := "res://out/audit_all_%d.txt" % seed_value
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		for l in lines:
			f.store_line(l)
		f.close()
		print("wrote ", path)
	for l in lines:
		print(l)
	quit(0)


## The same rule Society.register_crime uses: a living officer of the law who is not in prison.
static func _nearest_police(w: World, c: Citizen) -> float:
	var best := 999.0
	for o in w.citizen_list:
		if not o.alive or o.occupation != "police" or Society.jailed(o, w):
			continue
		best = minf(best, Vector2(o.pos).distance_to(Vector2(c.pos)))
	return best
