class_name Society
extends RefCounted
## Phase B slice: law (arrest, court, prison), mayor + elections, wealth class.
## All state lives on Citizen.jail_until and World.gov so it saves and replays with the seed.

const ELECTION_EVERY_DAYS := 7
const MAX_JAILED := 3
const TAXES := [0.04, 0.08, 0.12]


static func tax(w: World) -> float:
	return float(w.gov.get("tax", w.ec("tax_rate")))


static func jailed(c: Citizen, w: World) -> bool:
	return c.jail_until > w.tick


static func wealth_class(c: Citizen) -> String:
	if c.money >= 160.0:
		return "rich"
	return "poor" if c.money < 40.0 else "middle"


## Police + court in one step: the culprit is fined, sentenced and moved inside the prison.
static func arrest(w: World, c: Citizen, crime: String, caught_p: float) -> void:
	var prison := w.first_of_type("prison")
	if prison == null or jailed(c, w) or not c.alive or w.rng.randf() >= caught_p:
		return
	var n := 0
	for o in w.citizen_list:
		if o.alive and jailed(o, w):
			n += 1
	if n >= MAX_JAILED:
		return
	var days := 1 + int(c.t("violence") > 0.6)
	var fine := minf(c.money, 15.0)
	c.money -= fine
	var hall := w.first_of_type("townhall")
	if hall != null:
		hall.cash += fine
	c.jail_until = w.tick + days * World.TICKS_PER_DAY
	c.act = {}
	c.path = []
	c.state = "jailed"
	c.inside = true
	c.pos = prison.door
	c.add_memory(w.tick, "jailed", -1, prison.id, -1.0, 0.9, w.mem_cap())
	w.count("arrests")
	w.log_event("justice_event", c.id, "sentenced", crime, {"days": days, "fine": snappedf(fine, 0.1), "prison": prison.name}, "warn")


## Called instead of the normal agent step while sentenced; the prison feeds and rests inmates.
static func jail_step(c: Citizen, w: World) -> void:
	# Actions may reset state after the arrest in the same tick, so re-assert it every tick
	c.act = {}
	c.path = []
	if w.tick < c.jail_until:
		c.state = "jailed"
		c.inside = true
	c.hunger = maxf(c.hunger, 45.0)
	c.energy = maxf(c.energy, 45.0)
	if w.tick >= c.jail_until:
		c.jail_until = 0
		c.state = "idle"
		c.inside = false
		c.next_decide = w.tick
		w.log_event("justice_event", c.id, "released", "sentence_served", {}, "info")


static func daily(w: World) -> void:
	var d := w.day()
	if d >= 2 and (w.gov.is_empty() or d - int(w.gov.get("elected_day", 0)) >= ELECTION_EVERY_DAYS):
		_election(w)
	_old_age(w)


static func _election(w: World) -> void:
	var alive: Array[Citizen] = []
	for c in w.citizen_list:
		if c.alive and not jailed(c, w):
			alive.append(c)
	if alive.size() < 3:
		return
	# candidates: the three best-connected citizens, each with a tax platform drawn from the seeded rng
	alive.sort_custom(func(a: Citizen, b: Citizen) -> bool:
		var fa := a.friend_count() * 10 + a.id % 7
		var fb := b.friend_count() * 10 + b.id % 7
		return fa > fb if fa != fb else a.id < b.id)
	var cands: Array[Citizen] = [alive[0], alive[1], alive[2]]
	var plat: Array[float] = []
	for i in 3:
		plat.append(float(TAXES[w.rng.randi_range(0, TAXES.size() - 1)]))
	var votes: Array[int] = [0, 0, 0]
	for v in alive:
		var best := 0
		var best_s := -1e9
		for i in 3:
			var cand: Citizen = cands[i]
			var s: float = 0.0
			if cand.id == v.id:
				s += 40.0
			s += float(v.peek(cand.id).get("fr", 0.0)) + w.rng.randf() * 15.0
			var cls := wealth_class(v)
			if cls == "rich":
				s += (0.12 - plat[i]) * 300.0
			elif cls == "poor":
				s += (plat[i] - 0.04) * 300.0
			if s > best_s:
				best_s = s
				best = i
		votes[best] += 1
	var win := 0
	for i in 3:
		if votes[i] > votes[win]:
			win = i
	var sorted_votes := votes.duplicate()
	sorted_votes.sort()
	var margin: int = int(sorted_votes[2]) - int(sorted_votes[1])
	var mayor: Citizen = cands[win]
	w.gov = {"mayor": mayor.id, "tax": plat[win], "elected_day": w.day(), "votes": votes.duplicate()}
	mayor.add_memory(w.tick, "elected_mayor", -1, -1, 0.9, 0.8, w.mem_cap())
	w.count("elections")
	w.log_event("politics_event", mayor.id, "elected_mayor", "tight_race" if margin <= 2 else "won_vote",
		{"votes": votes.duplicate(), "tax": plat[win], "margin": margin}, "warn" if margin <= 2 else "info")


## Natural death keeps the life cycle going; capped per day by the same anti-collapse limit as other deaths.
static func _old_age(w: World) -> void:
	if int(w.counts.get("deaths", 0)) >= int(w.sm("max_deaths_per_day")):
		return
	for c in w.citizen_list:
		if c.alive and c.age >= 70 and w.rng.randf() < 0.03:
			c.die(w, "old_age")
			return
