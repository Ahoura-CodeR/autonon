class_name Actions
extends RefCounted
## Executes actions. Every action has a travel phase (reusable "move to location") and a
## "do" phase with conditions, per-tick effects and completion effects.

const NON_INTERRUPTIBLE_DO := ["eat", "buy_food", "eat_out", "seek_job", "help_friend", "steal_food", "restock", "deliver", "attend", "pursue"]
## A contact act (an outdoor crime) walks to the PERSON it is aimed at instead of to a building.
## These caps end the chase rather than letting a thief shadow a stranger across the map: the act is
## cancelled and logged as a miss, never counted as a crime.
const APPROACH_TICKS := 45
const APPROACH_MAX_DIST := 26.0
## An officer is patient: four city hours is enough to cross the map, and a case that still will not
## close is dropped rather than leaving him walking forever.
const PURSUIT_TICKS := 240
const CONTACT_ARRIVE_DIST := 1.5
## A love beat waits this many sim minutes for its partner at the shared venue, then gives up quietly:
## no event, no log entry, no caption for a date that never happened.
const WAIT_TICKS := 420


static func is_interruptible(c: Citizen) -> bool:
	if c.act.is_empty():
		return true
	var ty := str(c.act.get("type", ""))
	if ty == "attend" or ty == "pursue":
		return false        # an escort and a chase are not a whim: they run to their end
	if str(c.act.get("phase", "")) == "travel":
		# A half of a pair already walking to the shared venue keeps its appointment.
		return not bool(c.act.get("committed", false))
	return not (ty in NON_INTERRUPTIBLE_DO)


static func begin(c: Citizen, w: World, cand: Dictionary) -> void:
	c.act = {
		"type": str(cand["type"]), "building": int(cand.get("building", -1)), "target": int(cand.get("target", -1)),
		"phase": "travel", "elapsed": 0, "duration": 0, "started": w.tick, "dest_x": c.pos.x, "dest_y": c.pos.y,
	}
	# Keys the act must remember: whether it walks to a person, which crime a chase belongs to, and the
	# sentence an escorted convict carries to the prison.
	for k in ["contact", "crime", "case_victim", "sentence", "joined"]:
		if cand.has(k):
			c.act[k] = cand[k]
	if str(cand["type"]) == "activity":
		c.act["aid"] = str(cand.get("aid", ""))
		c.act["reason"] = str(cand.get("reason", "routine"))
		w.count("act_" + str(cand.get("aid", "")))
	w.count("act_" + str(cand["type"]))
	c.inside = false
	var dest := _destination(c, w)
	c.act["dest_x"] = dest.x
	c.act["dest_y"] = dest.y
	if dest == c.pos:
		_arrive(c, w)
		return
	var route := w.nav.find_path_near(c.pos, dest, 3)
	if route.is_empty() and str(cand["type"]) == "pursue":
		# A suspect who is inside a building has no reachable tile of his own: aim wide and let the
		# chase re-aim on the way, instead of dropping the case silently at the first step.
		route = w.nav.find_path_near(c.pos, dest, 12)
	if route.is_empty():
		_fail(c, w, "no_route")
		return
	dest = route["destination"]
	c.act["dest_x"] = dest.x
	c.act["dest_y"] = dest.y
	c.path = route["path"]
	c.state = "moving"
	_send_partner(c, w, cand)


## A love beat is two people: the partner walks to the same venue and the same activity, so a date is a
## pair on screen instead of one citizen sitting alone in a cafe. Only a partner who is free (idle or
## already walking) is taken; someone asleep or at work is left alone.
static func _send_partner(c: Citizen, w: World, cand: Dictionary) -> void:
	if bool(cand.get("joined", false)):
		return
	if str(c.act.get("type", "")) != "activity" or not (str(c.act.get("aid", "")) in Activities.LOVE):
		return
	var mate: Citizen = w.citizens.get(int(c.act.get("target", -1)))
	if mate == null or not mate.alive or mate == c:
		return
	if str(mate.act.get("aid", "")) == str(c.act.get("aid", "")):
		return
	if not (mate.act.is_empty() or str(mate.act.get("phase", "")) == "travel"):
		return
	begin(mate, w, {"type": "activity", "aid": str(c.act.get("aid", "")),
		"building": int(c.act.get("building", -1)), "target": c.id, "joined": true})
	if not mate.act.is_empty():
		mate.act["committed"] = true        # keeps the appointment instead of re-deciding mid-walk


static func cancel(c: Citizen, w: World) -> void:
	var ty := str(c.act.get("type", ""))
	if ty == "work" or ty == "restock" or ty == "deliver":
		Economy.settle_wages(w, c)
	c.act = {}
	c.path = []
	c.state = "idle"
	c.inside = false


static func _fail(c: Citizen, w: World, _reason: String) -> void:
	c.cool["%s_%d" % [str(c.act.get("type", "")), int(c.act.get("building", -1))]] = w.tick + 45
	cancel(c, w)


static func _destination(c: Citizen, w: World) -> Vector2i:
	var ty := str(c.act["type"])
	var b: Building = w.buildings.get(int(c.act["building"]))
	match ty:
		"eat":
			return c.pos
		"wander":
			return w.random_near(c.pos, 10)
		"help_friend":
			var o: Citizen = w.citizens.get(int(c.act["target"]))
			return o.pos if o != null else c.pos
		"pursue":
			var suspect: Citizen = w.citizens.get(int(c.act.get("target", -1)))
			return suspect.pos if (suspect != null and suspect.alive) else c.pos
		"attend":
			# A courtroom seat or a cell: the venue door, deterministic (random_spot draws world.rng)
			return b.door if b != null else c.pos
		"activity":
			if int(c.act["building"]) < 0:
				return w.random_near(c.pos, 12)
			if b == null:
				return c.pos
			var adef := Activities.get_def(str(c.act.get("aid", "")))
			# Poses that settle the citizen inside use an interior spot; the rest stop at the door.
			# The list must keep every name the catalogue uses for those six activities, or renaming a
			# pose silently changes the destination — and `random_spot` draws from world.rng, so the
			# whole log for a seed would move. tests/test_poses.gd guards the catalogue side.
			if str(adef.get("pose", "")) in ["sit", "eat", "study", "talk", "lean_love", "kiss", "offer"]:
				return w.random_spot(b)
			return b.door
	if b == null:
		return c.pos
	if ty == "socialize" or (ty == "work" and b.type == "farm"):
		return w.random_spot(b)
	return b.door


static func _note_unavailable(c: Citizen, w: World, b: Building, kind: String) -> void:
	c.add_memory(w.tick, kind, -1, b.id, -0.4, 0.55, w.mem_cap())
	Economy.check_stock(w)


static func _arrive(c: Citizen, w: World) -> void:
	var ty := str(c.act["type"])
	var b: Building = w.buildings.get(int(c.act["building"]))
	var minute := w.minute_of_day()
	c.state = "acting"
	c.act["phase"] = "do"
	c.act["elapsed"] = 0
	c.path = []
	match ty:
		"eat":
			c.act["duration"] = 10
		"sleep":
			c.act["duration"] = 100000
		"work":
			if c.job != b.id or not b.in_shift(minute, 20) or minute >= b.shift_end:
				_fail(c, w, "off_shift")
				return
			c.act["duration"] = b.shift_end - minute
		"restock":
			if b.stock_of("produce") < 2.0:
				_note_unavailable(c, w, b, "shortage")
				_fail(c, w, "no_supply")
				return
			c.act["duration"] = 6
		"deliver":
			c.act["duration"] = 4
		"buy_food", "eat_out":
			var item := Economy.sale_item(b)
			if b.present_workers <= 0:
				_note_unavailable(c, w, b, "closed")
				_fail(c, w, "closed")
				return
			if b.stock_of(item) < 1.0:
				_note_unavailable(c, w, b, "shortage")
				_fail(c, w, "sold_out")
				return
			c.act["duration"] = 25 if ty == "eat_out" else 3
		"seek_job":
			c.act["duration"] = 6
		"socialize":
			c.act["duration"] = w.rng.randi_range(50, 110)
		"wander":
			c.act["duration"] = w.rng.randi_range(5, 20)
		"help_friend":
			c.act["duration"] = 3
		"steal_food":
			c.act["duration"] = 4
		"pursue":
			var chased: Citizen = w.citizens.get(int(c.act.get("target", -1)))
			var reach := Vector2(chased.pos).distance_to(Vector2(c.pos)) if chased != null else 999.0
			if reach > CONTACT_ARRIVE_DIST:
				# The path ended on a stale tile, not on the man: keep running him down instead of
				# logging an arrest from across the street.
				c.act["phase"] = "travel"
				c.state = "moving"
				c.path = w.nav.find_path(c.pos, chased.pos) if chased != null else []
				if c.path.is_empty():
					_fail(c, w, "pursuit_lost_route")
				return
			# The cuffs go on the moment he is caught: the 6 ticks are only the beat on screen, so a
			# culprit who keeps walking cannot slip out of an arrest that already happened. The distance
			# written into the log is the one at contact, not the one after the beat.
			c.act["culprit"] = int(c.act.get("target", -1))
			c.act["catch_dist"] = snappedf(reach, 0.1)
			# Committed here, at the contact tick: the log and the caption then fire on the frame where
			# the officer really has his hand on the man, not six ticks later when he may look far away.
			Society.commit_arrest(c, w, chased, str(c.act.get("crime", "crime")),
				int(c.act.get("case_victim", -1)), snappedf(reach, 0.1))
			c.act["duration"] = 6
		"attend":
			# A convict is locked up a few ticks after reaching the prison; a courtroom wait is
			# open-ended until the trial releases him.
			c.act["duration"] = 8 if int(c.act.get("sentence", 0)) > 0 else 100000
		"activity":
			var adef := Activities.get_def(str(c.act.get("aid", "")))
			if adef.is_empty():
				_fail(c, w, "unknown_activity")
				return
			c.act["duration"] = int(adef.get("mins", 30))
			c.next_decide = w.tick + int(c.act["duration"])
			if str(c.act.get("aid", "")) in Activities.LOVE:
				if not _partner_present(c, w):
					# A love beat waits for its partner instead of running the whole activity alone - that
					# is what "the partner was never there" looked like on screen.
					c.act["phase"] = "wait"
					c.act["waited"] = 0
					return
				_pair_snapshot(c, w)
		_:
			_fail(c, w, "unknown_action")
			return
	c.inside = b != null and b.solid_rect.has_area() and b.type != "farm" \
		and (ty in ["work", "sleep", "buy_food", "eat_out", "seek_job", "deliver", "attend"] or (ty == "activity" and int(c.act["building"]) >= 0))


## The moment a pair really formed, remembered so the log can say who was there and how close instead
## of measuring whoever is still standing there when the activity ends.
static func _pair_snapshot(c: Citizen, w: World) -> void:
	var mate: Citizen = w.citizens.get(int(c.act.get("target", -1)))
	if mate == null or not mate.alive:
		return
	c.act["pair_bid"] = int(mate.act.get("building", -2))
	c.act["pair_dist"] = snappedf(Vector2(mate.pos).distance_to(Vector2(c.pos)), 0.1)


## Is the other half of a pair here yet? Same building during a venue act, or within CONTACT_R outdoors.
static func _partner_present(c: Citizen, w: World) -> bool:
	var mate: Citizen = w.citizens.get(int(c.act.get("target", -1)))
	if mate == null or not mate.alive:
		return false
	var bid := int(c.act.get("building", -1))
	if bid >= 0 and int(mate.act.get("building", -2)) == bid and str(mate.act.get("phase", "")) in ["do", "wait"]:
		return true
	return Vector2(mate.pos).distance_to(Vector2(c.pos)) <= Activities.CONTACT_R


## The person a contact act is aimed at, or null when there is none left - in which case the chase is
## cancelled and logged (never silently turned into a crime against nobody).
static func _contact_target(c: Citizen, w: World) -> Citizen:
	var pursuit := str(c.act.get("type", "")) == "pursue"
	var cap := PURSUIT_TICKS if pursuit else APPROACH_TICKS
	if str(c.act.get("phase", "")) != "travel" or not (bool(c.act.get("contact", false)) or pursuit):
		return null
	var t: Citizen = w.citizens.get(int(c.act.get("target", -1)))
	if t == null or not t.alive:
		_abort_chase(c, w, "target_gone")
		return null
	if t.inside and not pursuit:
		_abort_chase(c, w, "target_entered_building")
		return null
	if not pursuit and Vector2(t.pos).distance_to(Vector2(c.pos)) > APPROACH_MAX_DIST:
		_abort_chase(c, w, "target_far")
		return null
	if w.tick - int(c.act.get("started", w.tick)) > cap:
		_abort_chase(c, w, "target_escaped")
		return null
	return t


static func _abort_chase(c: Citizen, w: World, reason: String) -> void:
	w.log_event("activity_event", c.id, "contact_aborted", reason,
		{"aid": str(c.act.get("aid", c.act.get("type", "")))}, "info")
	_fail(c, w, reason)


static func move_step(c: Citizen, w: World) -> void:
	var ty := str(c.act.get("type", ""))
	var dest := Vector2i(int(c.act.get("dest_x", c.pos.x)), int(c.act.get("dest_y", c.pos.y)))
	# --- an outdoor crime walks to the person it is aimed at, not to the building
	var chase := _contact_target(c, w)
	if c.act.is_empty():
		return              # the chase gave up inside _contact_target
	if chase != null:
		if Vector2(chase.pos).distance_to(Vector2(c.pos)) <= CONTACT_ARRIVE_DIST:
			c.path = []
			_arrive(c, w)
			return
		if w.tick % 6 == 0 and chase.pos != dest:
			dest = chase.pos
			c.act["dest_x"] = dest.x
			c.act["dest_y"] = dest.y
			c.path = w.nav.find_path(c.pos, dest)
	if ty == "help_friend":
		var o: Citizen = w.citizens.get(int(c.act["target"]))
		if o == null or not o.alive:
			cancel(c, w)
			return
		if Vector2(o.pos).distance_to(Vector2(c.pos)) <= 1.5:
			c.path = []
			_arrive(c, w)
			return
		if w.tick % 6 == 0 and o.pos != dest:
			dest = o.pos
			c.act["dest_x"] = dest.x
			c.act["dest_y"] = dest.y
			c.path = w.nav.find_path(c.pos, dest)
	if c.path.is_empty() and c.pos != dest:
		# Re-resolve after loading a save or when a stored destination is no longer
		# walkable. Prefer a nearby reachable tile instead of abandoning the action.
		var route := w.nav.find_path_near(c.pos, dest, 3)
		if route.is_empty():
			_fail(c, w, "no_route")
			return
		dest = route["destination"]
		c.act["dest_x"] = dest.x
		c.act["dest_y"] = dest.y
		c.path = route["path"]
	if not c.path.is_empty():
		c.pos = c.path.pop_front()
	if c.path.is_empty() and ty != "help_friend":
		_arrive(c, w)
	elif c.path.is_empty() and ty == "help_friend":
		if Vector2(c.pos).distance_to(Vector2(dest)) <= 2.0:
			_arrive(c, w)
		else:
			c.path = w.nav.find_path(c.pos, dest)


static func tick(c: Citizen, w: World) -> void:
	if c.act.is_empty():
		c.state = "idle"
		return
	var ty := str(c.act["type"])
	var b: Building = w.buildings.get(int(c.act["building"]))
	if str(c.act.get("phase", "")) == "wait":
		c.act["waited"] = int(c.act.get("waited", 0)) + 1
		if int(c.act["waited"]) % 6 == 0:
			_send_partner(c, w, {})     # he may have just finished what kept him away
		if _partner_present(c, w):
			c.act["phase"] = "do"
			c.act["elapsed"] = 0
			c.next_decide = w.tick + int(c.act["duration"])
			_pair_snapshot(c, w)
		elif int(c.act["waited"]) >= WAIT_TICKS:
			# Nobody came in seven city hours. No beat and no caption - but the miss is on the record.
			w.log_event("activity_event", c.id, "contact_aborted", "partner_no_show",
				{"aid": str(c.act.get("aid", ""))}, "info")
			_fail(c, w, "partner_no_show")
		return
	c.act["elapsed"] = int(c.act["elapsed"]) + 1
	var done := int(c.act["elapsed"]) >= int(c.act["duration"])
	match ty:
		"work":
			if c.job != b.id:
				cancel(c, w)
				return
			if b.strike_active(w.tick):
				cancel(c, w)   # a striker leaves the floor; otherwise the shop still counts as staffed
				return
			_work_tick(c, w, b)
			done = w.minute_of_day() >= b.shift_end
		"sleep":
			done = _sleep_done(c, w)
		"socialize":
			_social_tick(c, w, b)
		"activity":
			var adef := Activities.get_def(str(c.act.get("aid", "")))
			if adef.is_empty():
				cancel(c, w)
				return
			Activities.apply_tick(c, adef)
	if done:
		_finish(c, w)


static func _work_tick(c: Citizen, w: World, b: Building) -> void:
	if w.minute_of_day() < b.shift_start:
		return
	if b.strike_active(w.tick):
		return   # strikers stop producing and stop accruing pay
	c.stats["owed"] = float(c.stats.get("owed", 0.0)) + b.wage_rate / 60.0
	var fit := 0.7 + 0.5 * c.energy / 100.0
	match b.type:
		"farm":
			b.acc["produce"] = float(b.acc.get("produce", 0.0)) + w.ec("farm_yield") * w.mod("farm_yield") * fit
			_flush_acc(b, "produce", w.ec("storage_cap"))
		"workshop":
			b.acc["goods"] = float(b.acc.get("goods", 0.0)) + w.ec("workshop_rate") * fit
			_flush_acc(b, "goods", 80.0)
		"cafe":
			if b.stock_of("produce") >= 1.0 and b.stock_of("meal") < 30.0:
				b.acc["cook"] = float(b.acc.get("cook", 0.0)) + 1.0 / w.ec("cook_ticks")
				if float(b.acc["cook"]) >= 1.0:
					b.acc["cook"] = float(b.acc["cook"]) - 1.0
					b.take_stock("produce", 1.0)
					b.add_stock("meal", 1.0, 40.0)


static func _flush_acc(b: Building, item: String, cap: float) -> void:
	while float(b.acc[item]) >= 1.0:
		b.add_stock(item, 1.0, cap)
		b.acc[item] = float(b.acc[item]) - 1.0
	if b.stock_of(item) >= cap:
		b.acc[item] = minf(float(b.acc[item]), 0.99)


static func _sleep_done(c: Citizen, w: World) -> bool:
	var minute := w.minute_of_day()
	var elapsed := int(c.act["elapsed"])
	if c.hunger < 10.0 and elapsed > 30:
		return true
	if c.energy >= 98.0:
		return true
	var wake := 360 + int(c.t("laziness") * 120.0)
	return elapsed > 120 and minute >= wake and minute < 720 and c.energy >= 65.0


static func _social_tick(c: Citizen, w: World, b: Building) -> void:
	var crowd := 0
	for o in w.citizen_list:
		if o != c and o.alive and o.state == "acting" and str(o.act.get("type", "")) == "socialize" and int(o.act.get("building", -1)) == b.id and str(o.act.get("phase", "")) == "do":
			crowd += 1
	c.social = minf(100.0, c.social + 0.02 + 0.03 * float(mini(crowd, 4)))
	c.energy = minf(100.0, c.energy + 0.01)


static func _finish(c: Citizen, w: World) -> void:
	var ty := str(c.act["type"])
	var b: Building = w.buildings.get(int(c.act["building"]))
	match ty:
		"eat":
			_do_eat(c, w)
		"buy_food":
			_do_buy(c, w, b)
		"eat_out":
			_do_eat_out(c, w, b)
		"restock":
			_do_restock(c, w, b)
		"deliver":
			_do_deliver(c, w)
		"seek_job":
			_do_seek_job(c, w)
		"help_friend":
			_do_help(c, w)
		"steal_food":
			_do_steal(c, w, b)
		"activity":
			var adef := Activities.get_def(str(c.act.get("aid", "")))
			if not adef.is_empty():
				Activities.complete(c, w, adef, int(c.act.get("building", -1)), str(c.act.get("reason", "routine")))
		"pursue":
			pass        # the arrest was committed on contact; these ticks are only the beat on screen
		"sleep":
			Decision.refresh_goal(c, w)
	var sentence := int(c.act.get("sentence", 0))
	cancel(c, w)
	if sentence > 0:
		Society.begin_sentence(c, w, sentence)   # he really walked there: lock him up now


static func _do_eat(c: Citizen, w: World) -> void:
	for item in ["meal", "food", "produce"]:
		if int(c.inv.get(item, 0)) > 0:
			c.inv[item] = int(c.inv[item]) - 1
			var it: Dictionary = w.cfg["items"][item]
			c.hunger = minf(100.0, c.hunger + float(it["hunger"]))
			c.social = minf(100.0, c.social + float(it["social"]))
			c.emote = {"kind": "eat", "until": w.tick + 12}
			return


static func _do_buy(c: Citizen, w: World, b: Building) -> void:
	var item := Economy.sale_item(b)
	var unit := Economy.unit_price(w, b)
	var want := maxi(1, Decision.desired_stock(c, w) - c.edible())
	var qty := mini(want, mini(int(c.money / unit), int(b.stock_of(item))))
	if qty <= 0:
		_note_unavailable(c, w, b, "shortage")
		return
	var scarce := Economy.scarcity(b, item)
	Economy.sell(w, b, c, item, qty, unit)
	c.inv[item] = int(c.inv.get(item, 0)) + qty
	c.emote = {"kind": "coin", "until": w.tick + 8}
	if qty >= 5 or scarce > 0.5:
		w.log_event("economic_event", c.id, "important_purchase", "shortage_stockup" if scarce > 0.5 else "stocking_up", {"item": item, "qty": qty, "unit_price": snappedf(unit, 0.01), "seller": b.name})
	Economy.check_stock(w)


static func _do_eat_out(c: Citizen, w: World, b: Building) -> void:
	var price := Economy.meal_price(w)
	if c.money < price or b.stock_of("meal") < 1.0:
		_note_unavailable(c, w, b, "shortage")
		return
	Economy.sell(w, b, c, "meal", 1, price)
	var it: Dictionary = w.cfg["items"]["meal"]
	c.hunger = minf(100.0, c.hunger + float(it["hunger"]))
	c.social = minf(100.0, c.social + float(it["social"]) + 6.0)
	c.add_memory(w.tick, "good_meal", -1, b.id, 0.4, 0.3, w.mem_cap())
	c.emote = {"kind": "eat", "until": w.tick + 12}
	Economy.check_stock(w)


static func _do_restock(c: Citizen, w: World, farm: Building) -> void:
	var emp: Building = w.buildings.get(c.job)
	if emp == null or emp.strike_active(w.tick):
		return
	var item := "food" if emp.type == "market" else "produce"
	var room := maxf(0.0, emp.target_stock - emp.stock_of(item))
	var unit := Economy.wholesale_price(w, farm)
	var qty := mini(20, mini(int(farm.stock_of("produce")), mini(int(emp.cash / unit), int(room))))
	if qty <= 0:
		return
	var cost := unit * float(qty)
	emp.cash -= cost
	farm.cash += cost
	farm.revenue_today += cost
	farm.take_stock("produce", float(qty))
	c.carry = {"item": "produce", "qty": qty, "for": emp.id}
	w.count("restocks")


static func _do_deliver(c: Citizen, w: World) -> void:
	if c.carry.is_empty():
		return
	var tgt: Building = w.buildings.get(int(c.carry["for"]))
	if tgt != null:
		var qty := float(c.carry["qty"])
		if tgt.type == "market":
			tgt.add_stock("food", qty, 200.0)
		else:
			tgt.add_stock("produce", qty, 200.0)
	c.carry = {}
	Economy.check_stock(w)


static func _do_seek_job(c: Citizen, w: World) -> void:
	c.job_cooldown = w.tick + 240
	var cur: Building = w.buildings[c.job] if c.job >= 0 else null
	var best: Building = null
	var best_v := 0.0
	for b in w.building_list:
		if b.job_cap <= 0 or b == cur or not Economy.can_hire(w, b):
			continue
		var v := Economy.offer_value(w, c, b)
		if v > best_v:
			best_v = v
			best = b
	if best == null:
		c.add_memory(w.tick, "no_jobs", -1, -1, -0.3, 0.4, w.mem_cap())
		w.count("job_search_failed")
		return
	if cur == null:
		Economy.hire(w, c, best, "job_search")
		return
	var threshold := 1.3 - 0.25 * c.t("risk")
	var reason := str(c.stats.get("switch_reason", ""))
	if reason == "":
		reason = "better_offer"
	elif c.switch_urge > 0.6:
		threshold = 1.02
	if Economy.is_civil_service(cur):
		return              # an officer, a judge or a guard does not walk off the post for a wage
	if best_v > Economy.offer_value(w, c, cur) * threshold:
		Economy.change_job(w, c, best, reason)


static func _do_help(c: Citizen, w: World) -> void:
	var o: Citizen = w.citizens.get(int(c.act["target"]))
	if o == null or not o.alive or Vector2(o.pos).distance_to(Vector2(c.pos)) > 2.5:
		return
	if c.edible() >= 2:
		for item in ["produce", "food", "meal"]:
			if int(c.inv.get(item, 0)) > 0:
				var q := 2 if c.edible() >= 5 else 1
				q = mini(q, int(c.inv[item]))
				c.inv[item] = int(c.inv[item]) - q
				o.inv[item] = int(o.inv.get(item, 0)) + q
				Social.helped(w, c, o, item, float(q))
				return
	elif c.money >= 30.0:
		var amt := minf(12.0, c.money * 0.3)
		c.money -= amt
		o.money += amt
		Social.helped(w, c, o, "coins", amt)


static func _do_steal(c: Citizen, w: World, b: Building) -> void:
	var item := Economy.sale_item(b)
	if b.stock_of(item) < 1.0:
		_note_unavailable(c, w, b, "shortage")
		return
	var staffed := b.present_workers > 0
	var catch_p := (0.55 - 0.4 * c.t("risk")) if staffed else 0.05
	if w.rng.randf() < catch_p:
		var fine := minf(c.money, 10.0)
		c.money -= fine
		b.cash += fine
		c.add_memory(w.tick, "theft_caught", -1, b.id, -1.0, 0.9, w.mem_cap())
		for eid in b.employees:
			var e: Citizen = w.citizens[int(eid)]
			if e.alive and e.state == "acting" and str(e.act.get("type", "")) == "work":
				Social.theft_witnessed(w, e, c)
				break
		w.count("thefts_caught")
		Society.arrest(w, c, "theft", 0.5)
		w.log_event("emergency_response", c.id, "theft_caught", "starvation", {"place": b.name, "fine": snappedf(fine, 0.1)}, "warn")
	else:
		b.take_stock(item, 2.0)
		c.inv[item] = int(c.inv.get(item, 0)) + 2
		w.count("thefts")
		w.log_event("emergency_response", c.id, "took_food_unpaid", "starvation", {"place": b.name, "item": item}, "warn")

