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


static func register_crime(w: World, c: Citizen, crime: String, victim: Citizen, reason: String) -> void:
	var police_present := 0
	var officer: Citizen = null
	var best_d := 1.0e9
	for o in w.citizen_list:
		if not o.alive or o.occupation != "police" or jailed(o, w) or o == c:
			continue
		police_present += 1
		var d := Vector2(o.pos).distance_to(Vector2(c.pos))
		if d < best_d:
			best_d = d
			officer = o                 # the call goes to the nearest officer who is free
	var witness := victim != null
	var chance := w.drama("arrest_base_chance", 0.12)
	if witness:
		chance += w.drama("arrest_witness_bonus", 0.32)
	chance = clampf(chance + float(police_present) * 0.04, 0.0, 0.9)
	w.log_event("justice_event", c.id, "crime_reported", reason, {"crime": crime, "witness": witness, "police": police_present, "arrest_chance": snappedf(chance, 0.01), "victim": victim.name if victim != null else ""}, "info")
	# The dice only decides whether the crime is REPORTED. The arrest itself is a real chase: the
	# nearest free officer walks to the culprit and cuffs him on arrival (see commit_arrest).
	if officer == null or w.rng.randf() >= chance:
		return
	Actions.begin(officer, w, {"type": "pursue", "target": c.id, "crime": crime,
		"case_victim": victim.id if victim != null else -1})
	w.log_event("justice_event", officer.id, "dispatched", "pursue_%s" % crime,
		{"suspect": c.name, "distance": snappedf(best_d, 0.1)}, "info")


## Fires when the dispatched officer really reaches the culprit: the only way into custody.
static func commit_arrest(officer: Citizen, w: World, culprit: Citizen, crime: String, victim_id: int, catch_dist: float = -1.0) -> void:
	var court := w.first_of_type("court")
	var d := catch_dist
	if d < 0.0:
		d = Vector2(officer.pos).distance_to(Vector2(culprit.pos))
	w.log_event("justice_event", culprit.id, "arrested", "police_witnessed_%s" % crime,
		{"police": 1, "officer": officer.name, "distance": snappedf(d, 0.1),
		"court": court.name if court != null else "missing"}, "warn")
	w.queue_trial(culprit, crime, victim_id)
	w.log_event("justice_event", culprit.id, "trial_scheduled", "next_day",
		{"judge": _judge_name(w, culprit), "court": court.name if court != null else "missing"}, "info")
	# No freeze in the street and no teleport into a cell: the suspect walks to the court and waits
	# there for his trial, which is what the camera then sees.
	culprit.act = {}
	culprit.path = []
	if court != null:
		Actions.begin(culprit, w, {"type": "attend", "building": court.id})
	else:
		culprit.state = "arrested"
		culprit.inside = true


## Called when an escorted convict really reaches the prison (Actions._finish, "attend" + sentence).
static func begin_sentence(c: Citizen, w: World, days: int) -> void:
	c.jail_until = w.tick + days * World.TICKS_PER_DAY
	c.state = "jailed"
	c.inside = true
	c.next_decide = w.tick


## The name the log shows next to a verdict: the real judge when the city employs one, else the most
## honest free adult - kept for seeds with nobody on the bench.
static func _judge_name(w: World, accused: Citizen) -> String:
	for o in w.citizen_list:
		if o.alive and o != accused and not jailed(o, w) and o.occupation == "judge":
			return o.name
	var fallback := _judge(w, accused)
	return fallback.name if fallback != null else "vacant_court"


static func trial(w: World, c: Citizen, crime: String, victim_id: int) -> void:
	var score := w.rng.randf()
	if victim_id >= 0 and w.citizens.has(victim_id):
		score += 0.2
	var judge_name := _judge_name(w, c)
	var guilty := score >= 0.25
	var victim_name := ""
	if w.citizens.has(victim_id):
		victim_name = (w.citizens[victim_id] as Citizen).name
	w.log_event("justice_event", c.id, "trial_verdict", "evidence_%s" % crime, {"verdict": "guilty" if guilty else "not_guilty", "judge": judge_name, "victim": victim_name}, "warn" if guilty else "info")
	var court := w.first_of_type("court")
	if court != null:
		# The judge's attendance ends with the verdict, or he would stand in the court forever.
		for o in w.citizen_list:
			if o != c and str(o.act.get("type", "")) == "attend" and int(o.act.get("building", -1)) == court.id:
				Actions.cancel(o, w)
	if guilty:
		commit_sentence(w, c, crime)
	else:
		Actions.cancel(c, w)
		c.next_decide = w.tick
		w.count("acquittals")
		w.log_event("justice_event", c.id, "released", "not_guilty", {"crime": crime}, "info")


static func commit_sentence(w: World, c: Citizen, crime: String) -> void:
	var prison := w.first_of_type("prison")
	if prison == null or not c.alive:
		return
	var n := 0
	for inmate in w.citizen_list:
		if inmate.alive and jailed(inmate, w):
			n += 1
	if n >= MAX_JAILED:
		c.state = "idle"
		c.inside = false
		w.log_event("justice_event", c.id, "released", "prison_capacity", {"crime": crime}, "info")
		return
	var days := 1 + int(c.t("violence") > 0.6)
	var fine := minf(c.money, 15.0)
	c.money -= fine
	var hall := w.first_of_type("townhall")
	if hall != null:
		hall.cash += fine
	# No teleport into a cell: the convict walks to the prison and is locked up when he gets there
	# (Actions._finish -> begin_sentence).
	c.act = {}
	c.path = []
	c.inside = false
	Actions.begin(c, w, {"type": "attend", "building": prison.id, "sentence": days})
	if str(c.act.get("type", "")) != "attend":
		begin_sentence(c, w, days)      # no route to the prison: serve the sentence anyway
	c.add_memory(w.tick, "jailed", -1, prison.id, -1.0, 0.9, w.mem_cap())
	w.count("arrests")
	w.log_event("justice_event", c.id, "sentenced", "convicted_%s" % crime, {"days": days, "fine": snappedf(fine, 0.1), "prison": prison.name}, "warn")
	spread_news(w, c, "heard_crime", -0.3)


## Backward-compatible explicit test hook; normal crimes use register_crime().
static func arrest(w: World, c: Citizen, crime: String, caught_p: float) -> void:
	if not c.alive or jailed(c, w) or w.rng.randf() >= caught_p:
		return
	commit_sentence(w, c, crime)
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


## The most honest free citizen (not the culprit) sits as judge; no dedicated profession yet.
static func _judge(w: World, accused: Citizen) -> Citizen:
	var best: Citizen = null
	for o in w.citizen_list:
		if o.alive and o.id != accused.id and not jailed(o, w) and o.age >= 25:
			if best == null or o.t("honesty") > best.t("honesty"):
				best = o
	return best


## Newspaper + gossip: a share of the city hears about it; some versions blame the wrong person.
static func spread_news(w: World, about: Citizen, kind: String, valence: float) -> void:
	var wrong_name := false
	for o in w.citizen_list:
		if not o.alive or o.id == about.id or w.rng.randf() > 0.4:
			continue
		var who := about.id
		if w.rng.randf() < 0.15:
			var other: Citizen = w.citizen_list[w.rng.randi_range(0, w.citizen_list.size() - 1)]
			if other.alive and other.id != o.id and other.id != about.id:
				who = other.id
				wrong_name = true
				w.count("rumors_wrong")
		o.add_memory(w.tick, kind, who, -1, valence, 0.4, w.mem_cap())
	w.count("news_stories")
	w.recent_news.append({"day": w.day(), "subject": about.name, "kind": kind, "wrong": wrong_name})
	if w.recent_news.size() > 6:
		w.recent_news.pop_front()


static func try_marry(w: World, a: Citizen, b: Citizen, p: float) -> bool:
	if a.spouse >= 0 or b.spouse >= 0 or a.age < 18 or b.age < 18 or w.rng.randf() >= p:
		return false
	# the rules live here too, so a future caller cannot marry a pair with no love or friendship
	var loved: bool = bool((w.pair_flags.get(Social.pair_key(a.id, b.id), {}) as Dictionary).get("love", false))
	if not loved or float(a.peek(b.id).get("fr", 0.0)) < 65.0 or float(b.peek(a.id).get("fr", 0.0)) < 65.0:
		return false
	a.spouse = b.id
	b.spouse = a.id
	for c in [a, b]:
		c.add_memory(w.tick, "married", a.id if c == b else b.id, -1, 0.9, 0.9, w.mem_cap())
	w.count("marriages")
	w.log_event("family_event", a.id, "married", "in_love", {"partner": b.name, "partner_id": "npc_%02d" % b.id}, "warn")
	spread_news(w, a, "heard_wedding", 0.3)
	return true


static func _family(w: World) -> void:
	for a in w.citizen_list:
		if not a.alive or jailed(a, w):
			continue
		var s: Citizen = w.citizens.get(a.spouse)
		if a.spouse >= 0 and (s == null or not s.alive):
			a.spouse = -1   # widowed
			a.add_memory(w.tick, "lost_spouse", -1, -1, -1.0, 1.0, w.mem_cap())
			continue
		if a.spouse >= 0 and a.id < s.id:
			if float(a.peek(s.id).get("fr", 0.0)) < 15.0 or float(s.peek(a.id).get("fr", 0.0)) < 15.0:
				if w.rng.randf() < 0.3:
					a.spouse = -1
					s.spouse = -1
					w.count("divorces")
					w.log_event("family_event", a.id, "divorced", "grew_apart", {"partner": s.name, "partner_id": "npc_%02d" % s.id}, "warn")
			elif w.rng.randf() < 0.04 and a.age < 45 and s.age < 45:
				a.kids += 1
				s.kids += 1
				var cost := minf(a.money, 20.0)
				a.money -= cost
				w.money_drained += cost
				w.count("births")
				w.log_event("family_event", a.id, "child_born", "married_couple", {"partner": s.name, "kids": a.kids}, "info")
		elif a.spouse < 0:
			for o in w.citizen_list:
				if o.id > a.id and o.alive and o.spouse < 0 and not jailed(o, w):
					var loved: bool = bool((w.pair_flags.get(Social.pair_key(a.id, o.id), {}) as Dictionary).get("love", false))
					if loved and float(a.peek(o.id).get("fr", 0.0)) >= 65.0 and float(o.peek(a.id).get("fr", 0.0)) >= 65.0:
						try_marry(w, a, o, 0.2)
						break


## Housing: a tenant deep in arrears is evicted into the emptiest other house (shared, cheaper life).
static func _housing(w: World) -> void:
	var rent := w.ec("rent_per_day")
	for c in w.citizen_list:
		if not c.alive or c.arrears <= rent * 3.0 or jailed(c, w):
			continue
		var best: Building = null
		for b in w.building_list:
			if b.type == "house" and b.id != c.home and b.residents.size() < b.capacity + 2:  # shortcut: crowding allowed, no homeless state yet
				if best == null or b.residents.size() < best.residents.size():
					best = b
		if best == null:
			continue
		if w.buildings.has(c.home):
			w.buildings[c.home].residents.erase(c.id)
		best.residents.append(c.id)
		c.home = best.id
		c.arrears *= 0.5
		c.add_memory(w.tick, "evicted", -1, best.id, -0.8, 0.9, w.mem_cap())
		w.count("evictions")
		w.log_event("housing_event", c.id, "evicted", "rent_arrears", {"new_home": best.name}, "warn")


## Bank loan: a broke employed citizen borrows 30 from the bank; repaid with 10% interest from later income.
static func _loans(w: World) -> void:
	var bank := w.first_of_type("bank")
	if bank == null:
		return
	for c in w.citizen_list:
		if not c.alive:
			continue
		var debt := float(c.stats.get("debt", 0.0))
		if debt > 0.0:
			var pay := minf(debt, maxf(0.0, c.money - 25.0) * 0.5)
			c.money -= pay
			bank.cash += pay
			c.stats["debt"] = maxf(0.0, debt - pay)
			if debt - pay <= 0.01:
				c.stats["debt"] = 0.0
				w.log_event("financial_event", c.id, "loan_repaid", "paid_in_full", {}, "info")
		elif c.money < 10.0 and bank.cash >= 40.0 and c.job >= 0:
			bank.cash -= 30.0
			c.money += 30.0
			c.stats["debt"] = 33.0
			w.count("loans")
			w.log_event("financial_event", c.id, "took_loan", "low_funds", {"amount": 30.0, "bank": bank.name}, "info")


## Strike: staff of a distressed employer (wage cut, lean days) protest; the boss concedes a raise.
static func _strikes(w: World) -> void:
	for b in w.building_list:
		if b.strike_active(w.tick):
			continue   # an ongoing walkout is not renewed every day
		if b.job_cap > 0 and b.type != "townhall" and b.employees.size() >= 2 and b.lean_days >= 2 and b.wage_rate < b.base_wage * 0.85:
			b.wage_rate = minf(b.base_wage, b.wage_rate * 1.1)
			b.strike_until = w.tick + World.TICKS_PER_DAY   # a day out, then back to work
			for eid in b.employees:
				var e: Citizen = w.citizens[int(eid)]
				e.add_memory(w.tick, "strike", -1, b.id, -0.3, 0.6, w.mem_cap())
			w.count("strikes")
			w.log_event("economic_event", int(b.employees[0]), "strike", "wage_cut", {"employer": b.name, "staff": b.employees.size(), "new_wage": snappedf(b.wage_rate, 0.01)}, "warn")


## Hospital: the town pays for treatment of the seriously ill (fee from the hospital's cash, mayor's tax funds it).
static func _hospital(w: World) -> void:
	var h := w.first_of_type("hospital")
	var hall := w.first_of_type("townhall")
	if h == null:
		return
	for c in w.citizen_list:
		if c.alive and c.health < 35.0 and not jailed(c, w):
			var fee := 12.0
			if hall != null and hall.cash >= fee:
				hall.cash -= fee
				h.cash += fee
				c.health = minf(100.0, c.health + 35.0)
				c.add_memory(w.tick, "treated", -1, h.id, 0.4, 0.5, w.mem_cap())
				w.count("treatments")
				w.log_event("health_event", c.id, "treated", "low_health", {"hospital": h.name, "fee": fee}, "info")


static func daily(w: World) -> void:
	_hospital(w)
	_housing(w)
	_loans(w)
	_strikes(w)
	if w.day() % 30 == 0:
		for c in w.citizen_list:
			if c.alive:
				c.age += 1
	_family(w)
	var d := w.day()
	if d >= 2 and (w.gov.is_empty() or d - int(w.gov.get("elected_day", 0)) >= ELECTION_EVERY_DAYS):
		conduct_election(w)
	_old_age(w)


static func conduct_election(w: World) -> void:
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
	mayor.emote = {"kind": "coin", "until": w.tick + 24}
	w.count("elections")
	w.log_event("politics_event", mayor.id, "elected_mayor", "tight_race" if margin <= 2 else "won_vote",
		{"votes": votes.duplicate(), "tax": plat[win], "margin": margin}, "warn" if margin <= 2 else "info")


## Natural death keeps the life cycle going; capped per day by the same anti-collapse limit as other deaths.
static func _old_age(w: World) -> void:
	if int(w.counts.get("deaths", 0)) >= w.death_cap():
		return
	for c in w.citizen_list:
		if c.alive and c.age >= 70 and w.rng.randf() < 0.03:
			c.die(w, "old_age")
			return
