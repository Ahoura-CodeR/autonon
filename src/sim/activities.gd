class_name Activities
extends RefCounted
## Data-driven activity catalog (data/activities.json).
## The simulation picks activities by utility; the view reads pose/prop/fx/sfx from the same entry.

const PATH := "res://data/activities.json"
const LOVE := ["date", "confess_love", "kiss", "gift", "invite_home"]
## Minutes an activity rests after it finishes, so the catalogue rotates instead of repeating one winner.
const ACT_COOLDOWN := 240
## Utility a venue activity gets for being somewhere other than home.
const OUTING_BONUS := 0.22
## How close a person must stand to the venue door (or to the actor, outdoors) to be the one an
## activity is aimed at. The pick is deterministic - nearest first, lowest id on a tie, never
## world.rng - so a seed's log only moves when the code really changes.
const CONTACT_R := 6.0

# Stand-ins for venue types missing from the current world.
const ALIAS := {
	"restaurant": "cafe", "bar": "cafe", "club": "cafe", "gym": "cafe", "cinema": "cafe",
	"library": "townhall", "school": "townhall", "university": "townhall", "hospital": "townhall",
	"court": "townhall", "prison": "townhall", "bank": "townhall", "office": "workshop",
	"park": "outdoor", "station": "outdoor",
}

static var _defs: Array = []
static var _by_id: Dictionary = {}


static func all() -> Array:
	if _defs.is_empty():
		_load()
	return _defs


static func _load() -> void:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		push_warning("Activities: cannot open " + PATH)
		return
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Activities: bad json")
		return
	var rows: Array = (parsed as Dictionary).get("activities", [])
	for row in rows:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = row
		_defs.append(d)
		_by_id[str(d.get("id", ""))] = d


static func get_def(id: String) -> Dictionary:
	if _by_id.is_empty():
		_load()
	return _by_id.get(id, {})


static func has(id: String) -> bool:
	return not get_def(id).is_empty()


## The pose/prop/fx used while doing a job at this kind of building.
static func for_job(w: World, btype: String) -> Dictionary:
	var hits: Array = []
	for d in all():
		if bool(d.get("job", false)) and (btype in d.get("loc", [])):
			hits.append(d)
	if hits.is_empty():
		return {}
	return hits[w.tick % hits.size()]


static func _in_hours(minute: int, hours: Array) -> bool:
	if hours.size() != 2:
		return true
	var a := int(float(hours[0]) * 60.0)
	var b := int(float(hours[1]) * 60.0)
	if b <= 1440:
		return minute >= a and minute <= b
	return minute >= a or minute <= (b - 1440)


static func _urg(c: Citizen, key: String) -> float:
	match key:
		"hunger": return Citizen.urg(c.hunger)
		"energy": return Citizen.urg(c.energy)
		"social": return Citizen.urg(c.social)
		"hygiene": return Citizen.urg(c.hygiene)
		"fun": return Citizen.urg(c.fun)
		"meaning": return Citizen.urg(c.meaning)
		"health": return Citizen.urg(c.health)
	return 0.0


static func _add_need(c: Citizen, key: String, delta: float) -> void:
	match key:
		"hunger": c.hunger = clampf(c.hunger + delta, 0.0, 100.0)
		"energy": c.energy = clampf(c.energy + delta, 0.0, 100.0)
		"social": c.social = clampf(c.social + delta, 0.0, 100.0)
		"hygiene": c.hygiene = clampf(c.hygiene + delta, 0.0, 100.0)
		"fun": c.fun = clampf(c.fun + delta, 0.0, 100.0)
		"meaning": c.meaning = clampf(c.meaning + delta, 0.0, 100.0)
		"health": c.health = clampf(c.health + delta, 0.0, 100.0)


## Building ids allowed by this activity; -1 means "anywhere outdoors".
static func venues(w: World, def: Dictionary) -> Array:
	var out: Array = []
	for tag in def.get("loc", []):
		var t := str(tag)
		if t == "outdoor":
			out.append(-1)
			continue
		var buildings := w.buildings_of_type(t)
		if buildings.is_empty():
			var fallback := str(ALIAS.get(t, t))
			if fallback == "outdoor":
				out.append(-1)
				continue
			buildings = w.buildings_of_type(fallback)
		for b in buildings:
			out.append(b.id)
	return out


## Nearest allowed venue for this citizen, -1 for outdoors, -2 when nothing fits.
static func pick_venue(c: Citizen, w: World, def: Dictionary) -> int:
	var tags: Array = def.get("loc", [])
	if c.home >= 0 and tags.has("house"):
		return c.home
	var ids := venues(w, def)
	if ids.is_empty():
		return -2
	var best := -2
	var best_d := 1.0e9
	for raw in ids:
		var id := int(raw)
		if id < 0:
			return -1
		var b: Building = w.buildings.get(id)
		if b == null:
			continue
		var d := Vector2(c.pos).distance_to(Vector2(b.door))
		if d < best_d:
			best_d = d
			best = id
	return best


static func eligible(w: World, c: Citizen, def: Dictionary) -> bool:
	if bool(def.get("job", false)) or bool(def.get("later", false)):
		return false
	if not _in_hours(w.minute_of_day(), def.get("hours", [])):
		return false
	if c.money + float(def.get("money", 0)) < 0.0:
		return false
	if int(c.cool.get("act_" + str(def["id"]), 0)) > w.tick:
		return false
	var id := str(def["id"])
	if (id in LOVE) and partner_of(c, w, 25.0) == null:
		return false
	if str(def["cls"]) == "crime":
		var budget := int(w.drama("max_daily_crimes", w.sm("max_crimes_per_day")))
		if int(w.counts.get("crimes", 0)) + _active_crimes(w) >= budget:
			return false
		var rarity := float(def.get("rarity", 1.0))
		if rarity < 1.0 and w.rng.randf() >= clampf(rarity * w.drama("crime_mult", 1.0), 0.0, 1.0):
			return false
		var pressure := c.money < 40.0 or c.hunger < 30.0 or c.mood_v < 45.0
		if not pressure and c.t("violence") < 0.5:
			return false
	return pick_venue(c, w, def) != -2


## Crimes already in progress, so the per-day budget is not blown by parallel actors.
static func _active_crimes(w: World) -> int:
	var n := 0
	for o in w.citizen_list:
		if not o.alive or str(o.act.get("type", "")) != "activity":
			continue
		var d := get_def(str(o.act.get("aid", "")))
		if str(d.get("cls", "")) == "crime":
			n += 1
	return n


## Closest person this citizen would do a love/date activity with (friendship gate).
static func partner_of(c: Citizen, w: World, min_fr: float) -> Citizen:
	var best: Citizen = null
	var best_fr := min_fr
	for o in w.citizen_list:
		if o == c or not o.alive:
			continue
		var r: Dictionary = c.rel.get(o.id, {})
		if r.is_empty():
			continue
		var fr := float(r.get("fr", 0.0))
		if fr >= best_fr:
			best_fr = fr
			best = o
	return best


## Utility in the same 0..1.3 band the hand-written candidates use.
static func utility(w: World, c: Citizen, def: Dictionary) -> float:
	var u := 0.0
	var need: Dictionary = def.get("need", {})
	for k in need:
		var d := float(need[k])
		if d > 0.0:
			u += (d / 35.0) * _urg(c, str(k))
		else:
			u += d / 260.0
	var cost := float(def.get("money", 0))
	if cost < 0.0:
		u -= (-cost) / maxf(30.0, c.money * 0.6) * 0.5
	var cls := str(def["cls"])
	match cls:
		"leisure":
			u *= 1.0 + 0.5 * (c.t("laziness") - 0.35)
		"social":
			u *= 1.0 + 0.6 * (c.t("sociability") - 0.5)
		"study":
			u *= 1.0 + 0.7 * (c.t("curiosity") - 0.5)
		"crime":
			u *= 1.0 + 1.2 * (c.t("risk") - 0.4) + 0.8 * (c.t("violence") - 0.4)
	if cls == "crime":
		# pressure model: violent, risk-seeking, broke or bitter people commit crimes
		u += 0.16 + 0.45 * c.t("violence") + 0.30 * c.t("risk") + 0.25 * c.t("greed")
		if c.mood_v < 50.0:
			u += 0.22
		if c.money < 40.0:
			u += 0.30
		if c.hunger < 30.0:
			u += 0.20
	if str(def["id"]) in LOVE:
		var mate := partner_of(c, w, 25.0)
		if mate != null:
			var fr := float(c.rel.get(mate.id, {}).get("fr", 0.0))
			u *= 1.0 + fr / 120.0
	u *= 0.85 + float(c.mood_v) / 400.0
	if c.job >= 0 and cls != "work":
		var jb: Building = w.buildings.get(c.job)
		if jb != null and jb.in_shift(w.minute_of_day(), 15):
			u *= 0.45
	return clampf(u, 0.0, 1.35)


## Best few activities for this citizen, shaped like the other action candidates.
static func top_candidates(w: World, c: Citizen, limit: int) -> Array:
	var scored: Array = []
	for def in all():
		if not eligible(w, c, def):
			continue
		var s := utility(w, c, def)
		var bid := pick_venue(c, w, def)
		# Going out is its own motive. With every need met, a citizen otherwise only showers, eats and
		# plays board games at home, and the cafe, gym and cinema never get a single visit.
		if bid >= 0 and bid != c.home:
			s += OUTING_BONUS
		if s < 0.12:
			continue
		scored.append({"score": s, "aid": str(def["id"]), "def": def, "bid": bid})
	if scored.is_empty():
		return []
	scored.sort_custom(func(a, b): return float(a["score"]) > float(b["score"]))
	var out: Array = []
	for i in mini(limit, scored.size()):
		var item: Dictionary = scored[i]
		var def: Dictionary = item["def"]
		# Love activities name their partner here, so the action carries who it is. Without a target the
		# partner was only guessed by proximity after the fact and a date was one lonely citizen.
		var target := -1
		var chase := false          # true = walk to the person, not to the building
		var cls := str(def.get("cls", ""))
		if str(item["aid"]) in LOVE:
			var mate := partner_of(c, w, 25.0)
			if mate == null:
				continue            # a love beat with no partner is not a beat
			target = mate.id        # both halves walk to the shared venue, so nobody chases anybody
		elif cls == "crime":
			var caught: Citizen = _pick_victim(w, c, int(item.get("bid", -1)))
			if caught == null:
				continue            # nobody to act on: the beat could not be filmed, so it is not picked
			target = caught.id
			chase = int(item.get("bid", -1)) < 0    # an indoor theft stays at the venue
		elif cls == "social":
			var buddy: Citizen = _pick_victim(w, c, int(item.get("bid", -1)))
			if buddy != null:
				target = buddy.id   # best effort: a chat without a partner still reads as a chat
		out.append({
			"type": "activity", "aid": str(item["aid"]),
			"building": int(item.get("bid", -1)), "score": float(item["score"]),
			"target": target, "contact": chase,
			"reason": _reason(c, def),
		})
	return out


## Human-readable cause, logged with the event so the video narration can explain the choice.
static func _reason(c: Citizen, def: Dictionary) -> String:
	var best := ""
	var best_u := 0.0
	var need: Dictionary = def.get("need", {})
	for k in need:
		var u := _urg(c, str(k))
		if u > best_u:
			best_u = u
			best = str(k)
	var who := "for_%s" % best if best != "" else "routine"
	if str(def["cls"]) == "crime":
		who += "_and_broke" if c.money < 25.0 else ""
	return who


static func apply_tick(c: Citizen, def: Dictionary) -> void:
	var dur := maxf(1.0, float(def.get("mins", 30)))
	var need: Dictionary = def.get("need", {})
	for k in need:
		_add_need(c, str(k), float(need[k]) / dur)


static func pose_of(def: Dictionary) -> String:
	return str(def.get("pose", "idle"))


## Effects that land once, when the activity finishes.
static func complete(c: Citizen, w: World, def: Dictionary, bid: int, reason: String) -> void:
	var pair: Citizen = null        # who this act was really aimed at, for the logged evidence
	var joined := bool(c.act.get("joined", false))   # the half that was invited to somebody else's beat
	if int(c.act.get("target", -1)) >= 0:
		# Whatever the class: an act that carries a target logs who it was aimed at. A kiss or a
		# confession whose partner was never written into the log read as a beat with nobody there.
		var aimed: Citizen = w.citizens.get(int(c.act["target"]))
		if aimed != null and aimed.alive:
			pair = aimed
	var cost := float(def.get("money", 0))
	if cost < 0.0:
		var paid := minf(c.money, -cost)
		c.money -= paid
		if bid >= 0 and w.buildings.has(bid):
			(w.buildings[bid] as Building).cash += paid      # the venue earns it
		else:
			w.money_drained += paid                          # paid to the outside world
	var drama := int(def.get("drama", 0))
	var cls := str(def["cls"])
	var place := "-"
	if bid >= 0 and w.buildings.has(bid):
		place = (w.buildings[bid] as Building).name
	if drama >= 4:
		var valence := 0.7 if cls != "crime" else -0.6
		c.add_memory(w.tick, str(def["id"]), -1, bid, valence, 0.7, w.mem_cap())
	match str(def.get("fx", "")):
		"heart": c.emote = {"kind": "heart", "until": w.tick + 14}
		"star": c.emote = {"kind": "bolt", "until": w.tick + 10}
		"chat": c.emote = {"kind": "chat", "until": w.tick + 8}
		"coins": c.emote = {"kind": "coin", "until": w.tick + 8}
		"steam": c.emote = {"kind": "eat", "until": w.tick + 10}
	if cls == "crime":
		c.cool["act_" + str(def["id"])] = w.tick + 720
		var crime_id := str(def["id"])
		var victim := _resolve_target(c, w, bid)
		if victim == null or not _target_there(c, w, victim, bid):
			# Nobody is there to act on: nothing happened, so nothing is counted, logged or filmed.
			# (The per-crime cooldown is already set above.)
			w.log_event("activity_event", c.id, "contact_aborted", "victim_not_there_at_end", {"aid": crime_id}, "info")
			return
		pair = victim
		w.count("crimes")
		match crime_id:
			"murder":
				var death_cap := int(w.drama("max_daily_deaths", 1))
				var died := victim != null and int(w.counts.get("drama_deaths", 0)) < death_cap and w.rng.randf() < w.drama("murder_mortality", 0.12)
				if died:
					victim.die(w, "murdered_non_graphic")
					w.count("drama_deaths")
					w.log_event("justice_event", c.id, "investigation_started", "murder_witnessed", {"victim": victim.name}, "critical")
					w.log_event("family_event", victim.id, "funeral", "murder_investigation", {"suspect": c.name}, "warn")
				else:
					Society.register_crime(w, c, crime_id, victim, reason)
			"arson":
				var loss := w.drama("arson_loss", 0.04)
				if bid >= 0 and w.buildings.has(bid):
					var target: Building = w.buildings[bid]
					target.cash *= 1.0 - loss
					for stock_key in target.stock:
						target.stock[stock_key] = float(target.stock[stock_key]) * (1.0 - loss)
				w.log_event("world_event", c.id, "building_fire", "arson_limited_damage", {"place": place, "loss": loss}, "warn")
				Society.register_crime(w, c, crime_id, victim, reason)
			"bribe":
				var failed_bribe := w.rng.randf() >= w.drama("bribe_success", 0.18)
				w.log_event("justice_event", c.id, "bribe_attempt", "failed_corruption" if failed_bribe else "corruption_succeeded", {"target": "official", "place": place}, "warn" if failed_bribe else "critical")
				if failed_bribe:
					Society.register_crime(w, c, crime_id, victim, reason)
				else:
					c.add_memory(w.tick, "bribe_success", -1, bid, -0.2, 0.4, w.mem_cap())
			_:
				Society.register_crime(w, c, crime_id, victim, reason)
		if crime_id in ["pickpocket", "scam"] and victim != null:
			var rv: Dictionary = victim.relation(c.id)
			rv["cf"] = minf(100.0, float(rv["cf"]) + 12.0)
			rv["tr"] = clampf(float(rv["tr"]) - 10.0, -100.0, 100.0)
			victim.add_memory(w.tick, "was_harmed", c.id, bid, -0.9, 0.8, w.mem_cap())
			c.add_memory(w.tick, "hurt_someone", victim.id, bid, -0.3, 0.5, w.mem_cap())

	if str(def["id"]) in LOVE:
		for lid in LOVE:
			c.cool["act_" + lid] = w.tick + 420
	# Every catalogue activity rests after it finishes. Without this the biggest need bundle wins every
	# decision for the rest of the day: picnic alone was 43% of all venue spells in two days and the
	# cafe, gym, shop and restaurant were never picked at all.
	var mine := "act_" + str(def["id"])
	c.cool[mine] = maxi(int(c.cool.get(mine, 0)), w.tick + maxi(ACT_COOLDOWN, int(def.get("mins", 30))))
	if not joined and (str(def["id"]) == "date" or str(def["id"]) == "confess_love"):
		w.count("dates")
	if not joined and (cls == "social" or str(def["id"]) == "date"):
		var partner := _resolve_target(c, w, bid)
		if partner != null:
			pair = partner
			Social.interact(w, c, partner, "venue")
	if not joined and (drama >= 4 or bool(def.get("log", false))):
		var details := {"place": place, "drama": drama}
		if pair != null:
			# The evidence an acceptance test can read back: who was on the other side, and how close.
			details["partner"] = pair.name         # a name: this is the one the director and the feed read
			details["partner_id"] = pair.id        # the id, so two citizens sharing a name never merge
			if c.act.has("pair_bid"):
				# Measured when the pair really formed, not when the last of them walks away.
				details["partner_same_place"] = bid >= 0 and int(c.act["pair_bid"]) == bid
				details["partner_distance"] = float(c.act["pair_dist"])
			else:
				details["partner_same_place"] = bid >= 0 and int(pair.act.get("building", -2)) == bid
				details["partner_distance"] = snappedf(Vector2(pair.pos).distance_to(Vector2(c.pos)), 0.1)
		w.log_event("activity_event", c.id, str(def["id"]), reason, details, "warn" if drama >= 6 else "info")


## The person an activity will act on, chosen when the activity is picked. Deterministic: nearest
## first, lowest id breaks a tie, and nothing here draws from world.rng.
## Indoors the victim must be in that same building (a shop theft needs someone in the shop);
## outdoors anybody within CONTACT_R of the venue door counts.
static func _pick_victim(w: World, c: Citizen, bid: int) -> Citizen:
	var indoors := bid >= 0 and w.buildings.has(bid)
	var anchor := Vector2((w.buildings[bid] as Building).door) if indoors else Vector2(c.pos)
	var best: Citizen = null
	var best_d := CONTACT_R
	for o in w.citizen_list:
		if o == c or not o.alive:
			continue
		if indoors:
			if not (o.inside and int(o.act.get("building", -2)) == bid):
				continue
		elif o.inside:
			continue
		var d := Vector2(o.pos).distance_to(anchor)
		if best != null:
			if d > best_d:
				continue
			if is_equal_approx(d, best_d) and o.id > best.id:
				continue
		best_d = d
		best = o
	return best


## Is the person this act is aimed at still where the act needs him? A theft indoors needs him in the
## same building, one outdoors needs him within reach - otherwise the beat could not be filmed.
static func _target_there(c: Citizen, w: World, t: Citizen, bid: int) -> bool:
	if t == null or not t.alive:
		return false
	if bid >= 0:
		return t.inside and int(t.act.get("building", -2)) == bid
	return not t.inside and Vector2(t.pos).distance_to(Vector2(c.pos)) <= CONTACT_R


## The person this act was aimed at; proximity is only the fallback for an act that carries no target
## (an old save, or a direct call from a test).
static func _resolve_target(c: Citizen, w: World, bid: int) -> Citizen:
	var t: Citizen = w.citizens.get(int(c.act.get("target", -1)))
	if t != null and t.alive and (not t.inside or c.inside):
		return t
	return _nearby_partner(c, w, bid)


static func _nearby_partner(c: Citizen, w: World, bid: int) -> Citizen:
	var best: Citizen = null
	var best_d := 6.0
	for o in w.citizen_list:
		if o == c or not o.alive:
			continue
		var same_room := bid >= 0 and o.state == "acting" and int(o.act.get("building", -2)) == bid
		# indoors the position is stale, so the shared building is what counts; outdoors it is distance
		var d := 0.0 if same_room else Vector2(o.pos).distance_to(Vector2(c.pos))
		if bid >= 0 and not same_room:
			continue
		if bid < 0 and o.inside:
			continue
		if d > best_d:
			continue
		best_d = d
		best = o
	return best
