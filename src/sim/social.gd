class_name Social
extends RefCounted
## Relationships: encounters at public venues and workplaces, friendship, conflict, mutual help.


static func pair_key(a: int, b: int) -> String:
	return "%d_%d" % [mini(a, b), maxi(a, b)]


static func venue_step(w: World) -> void:
	var groups := {}
	for c in w.citizen_list:
		if not c.alive or c.state != "acting" or str(c.act.get("phase", "")) != "do":
			continue
		var ty := str(c.act.get("type", ""))
		var bid := int(c.act.get("building", -1))
		if ty == "socialize" or (ty == "work" and w.buildings[bid].present_workers >= 2):
			if not groups.has(bid):
				groups[bid] = []
			groups[bid].append(c)
	for bid in groups:
		var b: Building = w.buildings[bid]
		if b.is_public_venue():
			_pair_up(w, groups[bid], "venue", 99)
		elif w.rng.randf() < 0.25:
			_pair_up(w, groups[bid], "work", 1)


static func _pair_up(w: World, group: Array, ctx: String, max_pairs: int) -> void:
	if group.size() < 2:
		return
	var used := {}
	var pairs := 0
	for a in group:
		if pairs >= max_pairs:
			break
		if used.has(a.id) or w.rng.randf() > 0.25 + 0.5 * a.t("sociability"):
			continue
		var picks: Array = []
		var weights: Array = []
		var total := 0.0
		for o in group:
			if o == a or used.has(o.id):
				continue
			var r: Dictionary = a.peek(o.id)
			if not r.is_empty() and float(w.tick) - float(r["last"]) < 25.0:
				continue
			var wt: float = 0.4 + 0.3 * a.t("curiosity")
			if not r.is_empty():
				wt = 0.4 + maxf(0.0, float(r["fr"])) / 50.0 + float(r["fam"]) / 150.0 - float(r["cf"]) / 90.0
			wt = maxf(0.05, wt)
			picks.append(o)
			weights.append(wt)
			total += wt
		if picks.is_empty():
			continue
		var roll := w.rng.randf() * total
		var chosen: Citizen = picks[picks.size() - 1]
		for i in picks.size():
			roll -= float(weights[i])
			if roll <= 0.0:
				chosen = picks[i]
				break
		interact(w, a, chosen, ctx)
		used[a.id] = true
		used[chosen.id] = true
		pairs += 1


static func interact(w: World, a: Citizen, b: Citizen, ctx: String) -> void:
	var ra: Dictionary = a.relation(b.id)
	var rb: Dictionary = b.relation(a.id)
	var trust := (float(ra["tr"]) + float(rb["tr"])) * 0.5
	var cf := (float(ra["cf"]) + float(rb["cf"])) * 0.5
	var stress := (a.stress(w) + b.stress(w)) * 0.5
	var greed := (a.t("greed") + b.t("greed")) * 0.5
	var gen := (a.t("generosity") + b.t("generosity")) * 0.5
	var soc := (a.t("sociability") + b.t("sociability")) * 0.5
	var sim := 1.0 - (absf(a.t("sociability") - b.t("sociability")) + absf(a.t("curiosity") - b.t("curiosity")) + absf(a.t("laziness") - b.t("laziness"))) / 3.0
	var p_conflict := clampf(0.04 + 0.22 * stress + 0.10 * greed - 0.08 * gen + 0.0008 * cf - 0.0012 * trust - 0.05 * (sim - 0.5), 0.01, 0.55)
	p_conflict = clampf(p_conflict * w.drama("conflict_mult", 1.0), 0.01, 0.75)
	var p_positive := clampf(0.45 + 0.35 * soc + 0.25 * (sim - 0.5), 0.2, 0.92)
	var outcome := "neutral"
	if w.rng.randf() < p_conflict:
		outcome = "conflict"
	elif w.rng.randf() < p_positive:
		outcome = "positive"
	var venue := -1
	if ctx == "venue" or ctx == "work":
		venue = int(a.act.get("building", -1))
	_apply(w, a, ra, b, outcome, soc, venue)
	_apply(w, b, rb, a, outcome, soc, venue)
	w.count("interactions")
	w.count("interactions_" + outcome)
	_check_milestones(w, a, b, ra, rb, outcome, ctx)


static func _apply(w: World, c: Citizen, r: Dictionary, other: Citizen, outcome: String, soc: float, venue: int) -> void:
	r["n"] = float(r["n"]) + 1.0
	r["last"] = float(w.tick)
	r["fam"] = minf(100.0, float(r["fam"]) + (2.0 if outcome == "neutral" else 5.0))
	match outcome:
		"positive":
			var gain := 2.5 + 4.0 * soc
			r["fr"] = clampf(float(r["fr"]) + gain * (1.0 - maxf(0.0, float(r["fr"])) / 140.0), -100.0, 100.0)
			r["tr"] = clampf(float(r["tr"]) + 1.5, -100.0, 100.0)
			r["cf"] = maxf(0.0, float(r["cf"]) - 2.0)
			c.social = minf(100.0, c.social + 18.0 + 8.0 * c.t("sociability"))
			c.add_memory(w.tick, "good_chat", other.id, venue, 0.3, 0.25, w.mem_cap())
			c.emote = {"kind": "chat", "until": w.tick + 8}
		"neutral":
			c.social = minf(100.0, c.social + 8.0)
			c.emote = {"kind": "chat", "until": w.tick + 6}
		"conflict":
			r["fr"] = clampf(float(r["fr"]) - (6.0 + 8.0 * c.t("greed")), -100.0, 100.0)
			r["tr"] = clampf(float(r["tr"]) - 5.0, -100.0, 100.0)
			r["cf"] = minf(100.0, float(r["cf"]) + 12.0)
			c.social = maxf(0.0, c.social - 3.0)
			c.add_memory(w.tick, "conflict", other.id, venue, -0.7, 0.6, w.mem_cap())
			c.emote = {"kind": "bolt", "until": w.tick + 10}


static func _check_milestones(w: World, a: Citizen, b: Citizen, ra: Dictionary, rb: Dictionary, outcome: String, ctx: String) -> void:
	var key := pair_key(a.id, b.id)
	var fl: Dictionary = w.pair_flags.get(key, {})
	var fr_avg := (float(ra["fr"]) + float(rb["fr"])) * 0.5
	var cf_avg := (float(ra["cf"]) + float(rb["cf"])) * 0.5
	if outcome == "positive" and not bool(fl.get("friends", false)) and fr_avg >= 40.0:
		fl["friends"] = true
		var first := a.friend_count() <= 1 or b.friend_count() <= 1
		a.add_memory(w.tick, "friend_made", b.id, -1, 0.8, 0.7, w.mem_cap())
		b.add_memory(w.tick, "friend_made", a.id, -1, 0.8, 0.7, w.mem_cap())
		a.emote = {"kind": "heart", "until": w.tick + 14}
		b.emote = {"kind": "heart", "until": w.tick + 14}
		w.count("friendships")
		w.log_event("social_event", a.id, "first_friendship" if first else "friendship_formed", ctx, {"with": b.name, "with_id": "npc_%02d" % b.id, "friendship": snappedf(fr_avg, 0.1)})
	if outcome == "conflict":
		w.count("conflicts")
		if cf_avg >= 25.0 and not bool(fl.get("feud", false)):
			fl["feud"] = true
			w.log_event("social_event", a.id, "conflict_escalated", ctx, {"with": b.name, "with_id": "npc_%02d" % b.id, "conflict": snappedf(cf_avg, 0.1)}, "warn")
		if cf_avg >= 50.0 and not bool(fl.get("rivals", false)):
			fl["rivals"] = true
			w.log_event("social_event", a.id, "rivalry", ctx, {"with": b.name, "with_id": "npc_%02d" % b.id, "conflict": snappedf(cf_avg, 0.1)}, "warn")
	if bool(fl.get("friends", false)) and fr_avg < 15.0:
		fl["friends"] = false
		w.log_event("social_event", a.id, "friendship_ended", "conflict", {"with": b.name, "with_id": "npc_%02d" % b.id}, "warn")
	if outcome == "positive" and not bool(fl.get("love", false)) and fr_avg >= 72.0:
		fl["love"] = true
		a.emote = {"kind": "heart", "until": w.tick + 20}
		b.emote = {"kind": "heart", "until": w.tick + 20}
		a.add_memory(w.tick, "fell_in_love", b.id, -1, 1.0, 0.9, w.mem_cap())
		b.add_memory(w.tick, "fell_in_love", a.id, -1, 1.0, 0.9, w.mem_cap())
		w.count("romances")
		w.log_event("social_event", a.id, "fell_in_love", "drawn_together", {"with": b.name, "with_id": "npc_%02d" % b.id}, "warn")
	if bool(fl.get("love", false)) and fr_avg < 40.0:
		fl["love"] = false
		w.log_event("social_event", a.id, "broke_up", "drifted_apart", {"with": b.name, "with_id": "npc_%02d" % b.id}, "warn")
	w.pair_flags[key] = fl


static func helped(w: World, giver: Citizen, recv: Citizen, kind: String, qty: float) -> void:
	var rg: Dictionary = giver.relation(recv.id)
	var rr: Dictionary = recv.relation(giver.id)
	rr["tr"] = minf(100.0, float(rr["tr"]) + 9.0)
	rr["fr"] = minf(100.0, float(rr["fr"]) + 7.0)
	rg["fr"] = minf(100.0, float(rg["fr"]) + 3.0)
	rg["tr"] = minf(100.0, float(rg["tr"]) + 2.0)
	recv.add_memory(w.tick, "kindness", giver.id, -1, 0.9, 0.8, w.mem_cap())
	giver.add_memory(w.tick, "helped", recv.id, -1, 0.5, 0.4, w.mem_cap())
	giver.emote = {"kind": "heart", "until": w.tick + 14}
	recv.emote = {"kind": "heart", "until": w.tick + 14}
	w.count("help")
	w.log_event("emergency_response", giver.id, "helped_friend", "friend_in_need", {"recipient": recv.name, "recipient_id": "npc_%02d" % recv.id, "kind": kind, "qty": snappedf(qty, 0.1)})


## A witnessed theft damages the relationship between thief and witness.
static func theft_witnessed(w: World, witness: Citizen, thief: Citizen) -> void:
	var rw: Dictionary = witness.relation(thief.id)
	var rt: Dictionary = thief.relation(witness.id)
	rw["fr"] = clampf(float(rw["fr"]) - 15.0, -100.0, 100.0)
	rw["tr"] = clampf(float(rw["tr"]) - 25.0, -100.0, 100.0)
	rw["cf"] = minf(100.0, float(rw["cf"]) + 20.0)
	rt["cf"] = minf(100.0, float(rt["cf"]) + 10.0)
	witness.add_memory(w.tick, "conflict", thief.id, -1, -0.8, 0.7, w.mem_cap())


static func daily(w: World) -> void:
	for c in w.citizen_list:
		if not c.alive:
			continue
		var dead_keys: Array = []
		for k in c.rel:
			var r: Dictionary = c.rel[k]
			var idle_days := (float(w.tick) - float(r["last"])) / float(World.TICKS_PER_DAY)
			r["fam"] = maxf(0.0, float(r["fam"]) - 0.4)
			r["cf"] = maxf(0.0, float(r["cf"]) - 2.5)
			if idle_days > 2.0:
				var f := float(r["fr"])
				r["fr"] = f - signf(f) * minf(absf(f), 0.8)
				var t := float(r["tr"])
				r["tr"] = t - signf(t) * minf(absf(t), 0.3)
			if float(r["fam"]) < 1.0 and absf(float(r["fr"])) < 1.0 and float(r["cf"]) < 1.0:
				dead_keys.append(k)
		for k in dead_keys:
			c.rel.erase(k)
