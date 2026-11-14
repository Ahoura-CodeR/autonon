class_name Decision
extends RefCounted
## Utility AI. Every candidate action is scored from needs, personality, goal, memory and
## circumstances; the citizen runs the best one. A goal (long-term intent) biases the scores.


static func night_factor(minute: int) -> float:
	var h := float(minute) / 60.0
	if h >= 22.0 or h < 5.5:
		return 1.0
	if h >= 20.0:
		return (h - 20.0) / 2.0
	if h < 7.5:
		return (7.5 - h) / 2.0
	return 0.0


static func desired_stock(c: Citizen, w: World) -> int:
	var n := 3 + int(round(2.0 * (1.0 - c.t("risk"))))
	if c.memory_weight("hunger_crisis") > 0.2 or str(c.goal.get("type", "")) == "stock_food":
		n += 2
	return n


static func _dist_pen(c: Citizen, b: Building) -> float:
	return minf(0.25, Vector2(c.pos).distance_to(Vector2(b.door)) / 140.0)


static func _cooling(c: Citizen, w: World, type: String, bid: int) -> bool:
	return int(c.cool.get("%s_%d" % [type, bid], 0)) > w.tick


static func candidates(c: Citizen, w: World) -> Array:
	var cands: Array = []
	var minute := w.minute_of_day()
	var hunger_u := Citizen.urg(c.hunger)
	var energy_u := Citizen.urg(c.energy)
	var social_u := Citizen.urg(c.social)
	var fin_u := c.fin_pressure(w.ec("living_cost_per_day"))
	var edible := c.edible()
	var gtype := str(c.goal.get("type", ""))
	var storm := w.mod("outdoor_penalty") > 0.0
	var jb: Building = w.buildings[c.job] if c.job >= 0 else null

	# --- finish a delivery you are carrying
	if not c.carry.is_empty():
		cands.append({"type": "deliver", "building": int(c.carry["for"]), "score": 1.7})

	# --- eat what you carry
	if edible > 0 and c.hunger < 85.0:
		cands.append({"type": "eat", "score": hunger_u * 1.7 + (0.3 if c.hunger < 35.0 else 0.0)})

	# --- buy food (market sells "food", the farm stand sells "produce")
	var need := desired_stock(c, w) - edible
	if need > 0:
		for b in w.buildings_of_type("market") + w.buildings_of_type("farm"):
			if _cooling(c, w, "buy_food", b.id):
				continue
			var price := Economy.unit_price(w, b)
			if c.money < price:
				continue
			var s := 0.35 * minf(1.0, float(need) / float(desired_stock(c, w)))
			if edible == 0:
				s += hunger_u * 1.2 + 0.25
			s -= price * (0.6 + c.t("greed")) / (c.money + 10.0) * 0.5
			s -= _dist_pen(c, b)
			if not b.in_shift(minute, 10):
				s *= 0.2
			s /= 1.0 + 1.5 * (c.memory_weight("shortage", b.id) + c.memory_weight("closed", b.id))
			cands.append({"type": "buy_food", "building": b.id, "score": s})

	# --- eat out
	for cafe in w.buildings_of_type("cafe"):
		var mp := Economy.meal_price(w)
		if c.money < mp + 5.0 or c.hunger > 70.0 or not cafe.in_shift(minute, 10) or _cooling(c, w, "eat_out", cafe.id):
			continue
		var s2 := hunger_u * (1.3 if edible == 0 else 0.5) + 0.15 * c.t("curiosity") + 0.2 * c.t("sociability") * social_u
		s2 -= mp * (0.6 + c.t("greed")) / (c.money + 10.0) * 0.6
		s2 -= _dist_pen(c, cafe)
		if gtype == "save_money":
			s2 -= 0.15
		s2 /= 1.0 + 1.5 * (c.memory_weight("closed", cafe.id) + c.memory_weight("shortage", cafe.id))
		s2 += 0.15 * c.memory_weight("good_meal", cafe.id)
		cands.append({"type": "eat_out", "building": cafe.id, "score": s2})

	# --- sleep
	if c.home >= 0:
		var night := night_factor(minute)
		var ss := energy_u * 1.8 + night * 0.7 * (0.8 + 0.4 * c.t("laziness"))
		if c.energy > 88.0:
			ss *= 0.2
		cands.append({"type": "sleep", "building": c.home, "score": ss})

	# --- work and restock
	if jb != null and jb.in_shift(minute, 15) and not jb.strike_active(w.tick) and not _cooling(c, w, "work", jb.id):
		var currently_working := str(c.act.get("type", "")) == "work"
		if currently_working or jb.shift_end - minute > 30:
			var s3 := 0.95 * (1.0 - 0.35 * c.t("laziness")) * (0.8 + 0.4 * fin_u) + 0.08 * c.t("greed")
			if gtype == "save_money" or gtype == "find_job":
				s3 += 0.08
			s3 /= 1.0 + 0.8 * c.memory_weight("unpaid", jb.id)
			if storm and jb.type == "farm":
				s3 *= 0.7
			cands.append({"type": "work", "building": jb.id, "score": s3})
		if jb.type == "market" or jb.type == "cafe":
			var item := "food" if jb.type == "market" else "produce"
			var level := jb.stock_of(item) / maxf(1.0, jb.target_stock)
			var farm := w.first_of_type("farm")
			if level < 0.45 and farm != null and farm.stock_of("produce") >= 3.0 and jb.cash >= Economy.wholesale_price(w, farm) * 5.0 and not _cooling(c, w, "restock", farm.id):
				cands.append({"type": "restock", "building": farm.id, "score": 1.0 + (0.45 - level) * 1.5})

	# --- look for a (better) job
	var hall := w.first_of_type("townhall")
	if hall != null and c.job_cooldown <= w.tick and minute >= 480 and minute <= 1200 and not _cooling(c, w, "seek_job", hall.id):
		var sj := 0.0
		if jb == null:
			sj = 0.45 + 0.7 * fin_u + (0.2 if gtype == "find_job" else 0.0)
		elif c.switch_urge > 0.35 and not jb.in_shift(minute, 0):
			sj = 0.3 + 0.7 * c.switch_urge
		if sj > 0.0:
			cands.append({"type": "seek_job", "building": hall.id, "score": sj - _dist_pen(c, hall)})

	# --- socialize at a public venue
	if minute >= 360 and minute <= 1380 and social_u > 0.1:
		for v in w.building_list:
			if not v.is_public_venue() or _cooling(c, w, "socialize", v.id):
				continue
			var ssoc := social_u * 1.3 * (0.4 + 0.9 * c.t("sociability")) + (0.12 if gtype == "make_friends" else 0.0)
			var pull := 0.0
			for o in w.occupants(v.id):
				if o == c or str(o.act.get("type", "")) != "socialize":
					continue
				var r: Dictionary = c.peek(o.id)
				if not r.is_empty():
					pull += float(r["fr"]) / 100.0 - float(r["cf"]) / 80.0
			ssoc += 0.25 * clampf(pull, -1.0, 1.0)
			ssoc -= _dist_pen(c, v)
			if storm:
				ssoc *= 0.4
			cands.append({"type": "socialize", "building": v.id, "score": ssoc})

	# --- help a close friend who is starving
	for oid in c.rel:
		var rl: Dictionary = c.rel[oid]
		if float(rl["fr"]) < 30.0 or float(rl["fam"]) < 30.0:
			continue
		var o2: Citizen = w.citizens.get(int(oid))
		if o2 == null or not o2.alive or o2.edible() > 0 or o2.hunger >= 30.0 or o2.money >= 8.0:
			continue
		if not (edible >= 2 or c.money >= 30.0) or _cooling(c, w, "help_friend", o2.id):
			continue
		var sh := (0.35 + 0.9 * c.t("generosity")) * (0.4 + float(rl["fr"]) / 125.0 + float(rl["tr"]) / 250.0)
		sh *= 1.0 - 0.45 * c.t("greed")
		if hunger_u > 0.5:
			sh *= 0.35
		sh += 0.15 * (1.0 - o2.hunger / 100.0)
		cands.append({"type": "help_friend", "target": o2.id, "score": sh})

	# --- desperate measure: take food when starving and unable to pay
	if edible == 0 and c.hunger < 28.0:
		for b in w.buildings_of_type("market") + w.buildings_of_type("farm"):
			if b.stock_of(Economy.sale_item(b)) < 1.0 or c.money >= Economy.unit_price(w, b) or _cooling(c, w, "steal_food", b.id):
				continue
			var st := hunger_u * 1.5 * (0.2 + 0.9 * c.t("risk")) * (0.75 + 0.35 * c.t("greed")) * (1.0 - 0.35 * c.t("generosity"))
			st /= 1.0 + 2.0 * c.memory_weight("theft_caught")
			cands.append({"type": "steal_food", "building": b.id, "score": st - _dist_pen(c, b)})

	# --- baseline
	cands.append({"type": "wander", "score": 0.12 + 0.12 * c.t("curiosity") + (0.1 if gtype == "explore" else 0.0)})

	# --- data-driven catalog (shower, gym, library, cafe, date, crime, hospital ...)
	for a in Activities.top_candidates(w, c, 5):
		cands.append(a)
	return cands


static func same_action(c: Citizen, cand: Dictionary) -> bool:
	if str(cand["type"]) == "activity":
		return str(c.act.get("type", "")) == "activity" and str(cand.get("aid", "")) == str(c.act.get("aid", ""))
	return str(cand["type"]) == str(c.act.get("type", "")) \
		and int(cand.get("building", -1)) == int(c.act.get("building", -1)) \
		and int(cand.get("target", -1)) == int(c.act.get("target", -1))


static func choose(c: Citizen, w: World) -> Dictionary:
	var best: Dictionary = {}
	var best_score := -INF
	var commit := w.sm("commitment")
	for cand in candidates(c, w):
		var s: float = float(cand["score"])
		if not c.act.is_empty() and same_action(c, cand):
			s += commit
		s *= 1.0 + w.rng.randf_range(-0.06, 0.06)     # small individual noise
		if s > best_score:
			best_score = s
			best = cand
	return best


# ---------------------------------------------------------------- long-term intent
static func refresh_goal(c: Citizen, w: World) -> void:
	var living := w.ec("living_cost_per_day")
	var g := {"type": "relax", "since": w.tick}
	if c.job < 0:
		g["type"] = "find_job"
	elif c.money < living * 3.0:
		g["type"] = "save_money"
	elif c.memory_weight("hunger_crisis") > 0.3:
		g["type"] = "stock_food"
	elif c.friend_count() < 2 and c.t("sociability") > 0.45:
		g["type"] = "make_friends"
	elif c.t("curiosity") > 0.6:
		g["type"] = "explore"
	c.goal = g


## Daily review of the current job: pay vs cost of living, unpaid wages, better offers around.
static func update_switch_urge(c: Citizen, w: World) -> void:
	c.switch_urge = 0.0
	c.stats["switch_reason"] = ""
	if c.job < 0:
		return
	var jb: Building = w.buildings[c.job]
	var living := w.ec("living_cost_per_day")
	var urge := 0.0
	var reason := ""
	var shortfall := clampf((living * 1.05 - jb.wage_rate * 8.0) / living, 0.0, 1.0)
	if shortfall > 0.0:
		urge += 0.9 * shortfall
		reason = "low_income"
	if c.memory_weight("unpaid", jb.id) > 0.25:
		urge += 0.6
		reason = "unpaid_wages"
	var best := 0.0
	for b in w.building_list:
		if b.job_cap > 0 and b != jb and Economy.can_hire(w, b):
			best = maxf(best, b.wage_rate)
	if best > jb.wage_rate * 1.25:
		urge += 0.4 * (0.4 + c.t("risk"))
		if reason == "":
			reason = "better_offer"
	urge *= 1.0 - 0.4 * c.t("laziness")
	c.switch_urge = clampf(urge, 0.0, 1.2)
	c.stats["switch_reason"] = reason
