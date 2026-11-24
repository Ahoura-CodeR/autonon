extends SceneTree
## Which venue activities actually start, and where the citizen ends up: at the venue's door (still
## outside) or on a spot inside the walls. Read-only: no data/ and no src/sim change.
## Run: godot --headless --path . -s res://tools/probe_venues.gd -- --seed=18 --days=2

func _init() -> void:
	var seed_value := 18
	var days := 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.get_slice("=", 1))
		elif a.begins_with("--days="):
			days = int(a.get_slice("=", 1))
	var w := World.new_game(seed_value)
	w.set_profile("story")
	var types := ["house", "market", "cafe", "gym", "cinema", "library", "school", "townhall",
		"workshop", "hospital", "farm"]
	var inv := []
	for t in types:
		inv.append("%s=%d" % [t, w.buildings_of_type(t).size()])
	print("seed ", seed_value, " buildings: ", " ".join(inv))
	# which activity tags have no building of that type in this city (they fall back via ALIAS)
	var gaps := []
	for d in Activities.all():
		for tag in d.get("loc", []):
			var t := str(tag)
			if t == "outdoor":
				continue
			if w.buildings_of_type(t).is_empty():
				gaps.append("%s:%s->%s" % [d["id"], t, str(Activities.ALIAS.get(t, t))])
	print("missing venue types used by activities (", gaps.size(), "):", " ".join(gaps))
	# phase travel -> do, and where the citizen stands when the work starts
	var arrivals := {}
	var prev := {}
	var love_arrivals := 0
	var paired_arrivals := 0
	for _i in World.TICKS_PER_DAY * days:
		w.tick_once()
		for c in w.citizen_list:
			if not c.alive:
				continue
			var act: Dictionary = c.act
			if str(act.get("type", "")) != "activity":
				prev[c.id] = ""
				continue
			var ph := str(act.get("phase", ""))
			if prev.get(c.id, "") == "travel" and ph == "do":
				var aid := str(act.get("aid", ""))
				if aid in Activities.LOVE:
					love_arrivals += 1
					var tgt := int(act.get("target", -1))
					if tgt >= 0 and w.citizens.has(tgt):
						var mate: Citizen = w.citizens[tgt]
						if str(mate.act.get("aid", "")) == aid:
							paired_arrivals += 1
				var b: Building = w.buildings.get(int(act.get("building", -1)))
				var rec: Array = arrivals.get(aid, [0, 0, 0])
				rec[0] = int(rec[0]) + 1
				if b != null and c.pos == b.door:
					rec[1] = int(rec[1]) + 1
				if b != null and b.solid_rect.has_area() and b.solid_rect.has_point(c.pos):
					rec[2] = int(rec[2]) + 1
				if b != null and Vector2(c.pos).distance_to(Vector2(b.door)) > 2.5:
					rec[3] = (rec[3] if rec.size() > 3 else 0) + 1
				if b != null and Vector2(c.pos).distance_to(Vector2(b.door)) > 10.0:
					rec[4] = (rec[4] if rec.size() > 4 else 0) + 1
				arrivals[aid] = rec
			prev[c.id] = ph
	var keys := arrivals.keys()
	keys.sort()
	var total := 0
	var at_door := 0
	var far := 0
	for aid in keys:
		var r: Array = arrivals[aid]
		total += int(r[0])
		at_door += int(r[1])
		far += int(r[3] if r.size() > 3 else 0)
		print("  %-18s arrivals=%3d at_door(=%d%%)	far(>2.5 tiles)=%d in_solid=%d" % [
			aid, r[0], int(round(100.0 * float(r[1]) / maxf(1.0, float(r[0])))), (r[3] if r.size() > 3 else 0), r[2]])
	# starts per activity id, straight from the simulation's own counter (w.count in Actions.begin)
	var starts := []
	for k in w.counts.keys():
		if str(k).begins_with("act_"):
			starts.append("%s=%d" % [str(k).substr(4), int(w.counts[k])])
	starts.sort()
	print("activity starts in ", days, " days (", starts.size(), " kinds):")
	print("  ", " ".join(starts))
	var inside_now := 0
	for c in w.citizen_list:
		if c.alive and c.inside:
			inside_now += 1
	print("venue activities in %d days: %d, of them started at the door: %d (%.0f%%)" % [
		days, total, at_door, 100.0 * float(at_door) / maxf(1.0, float(total))])
	print("love arrivals: ", love_arrivals, ", with the partner on the same beat: ", paired_arrivals)
	print("citizens still marked inside at the end: ", inside_now, " / ", w.citizen_list.size())
	quit(0)
