
class_name Citizen
extends RefCounted
## A persistent individual: identity, personality, needs, relationships, memories.
## Decisions live in Decision/Actions; this class owns data and need dynamics only.

const TRAITS := ["sociability", "laziness", "generosity", "greed", "curiosity", "risk", "violence", "loyalty", "honesty", "pride"]

var id: int = 0
var name: String = ""
var tag: String = ""                  # cosmetic archetype label (behaviour comes from traits)
var age: int = 30
var look: Dictionary = {}
var traits: Dictionary = {}
var occupation: String = "unemployed"
var job: int = -1
var home: int = -1
var money: float = 0.0
var arrears: float = 0.0
var inv: Dictionary = {"food": 0, "produce": 0, "meal": 0}
var carry: Dictionary = {}
var hunger: float = 80.0
var energy: float = 80.0
var social: float = 60.0
var hygiene: float = 70.0
var fun: float = 60.0
var meaning: float = 55.0
var health: float = 100.0
var mood_v: float = 60.0            # 0..100 mood score, drives decision weighting and the UI face
var mood_key: String = "neutral"    # neutral | happy | sad | angry | scared | depressed | sick | in_love
var mood_cause: String = ""
var alive: bool = true
var rel: Dictionary = {}              # other id (int) -> {fam, fr, tr, cf, last, n}
var memories: Array = []
var goal: Dictionary = {}
var act: Dictionary = {}
var state: String = "idle"            # idle | moving | acting | dead
var pos: Vector2i = Vector2i.ZERO
var prev_pos: Vector2i = Vector2i.ZERO
var path: Array = []
var inside: bool = false
var next_decide: int = 0
var job_cooldown: int = 0
var switch_urge: float = 0.0
var cool: Dictionary = {}             # "type_building" -> tick until which that option is skipped
var stats: Dictionary = {}
var spouse: int = -1
var kids: int = 0
var jail_until: int = 0               # tick of release; 0 = free
var emote: Dictionary = {}            # presentation hint only


func t(key: String) -> float:
	return float(traits.get(key, 0.5))


func edible() -> int:
	return int(inv.get("meal", 0)) + int(inv.get("food", 0)) + int(inv.get("produce", 0))


## Urgency of a need (value 0..100, higher = more satisfied): convex, so it ramps up late.
static func urg(v: float) -> float:
	var x := clampf((100.0 - v) / 100.0, 0.0, 1.0)
	return x * x


func fin_pressure(living_cost: float) -> float:
	var security := clampf(money / (living_cost * 4.0), 0.0, 1.0)
	var p := 1.0 - security
	if job < 0:
		p = minf(1.0, p + 0.2)
	if arrears > 0.0:
		p = minf(1.0, p + 0.15)
	return p


func stress(w: World) -> float:
	return clampf(0.35 * urg(hunger) + 0.2 * urg(energy) + 0.2 * urg(social) + 0.25 * fin_pressure(w.ec("living_cost_per_day")), 0.0, 1.0)


func relation(other: int) -> Dictionary:
	if not rel.has(other):
		rel[other] = {"fam": 0.0, "fr": 0.0, "tr": 0.0, "cf": 0.0, "last": -9999.0, "n": 0.0}
	return rel[other]


func peek(other: int) -> Dictionary:
	return rel.get(other, {})


func friend_count(min_fr: float = 40.0) -> int:
	var n := 0
	for k in rel:
		if float(rel[k]["fr"]) >= min_fr:
			n += 1
	return n


func add_memory(tick: int, kind: String, who: int, place: int, valence: float, weight: float, cap: int) -> void:
	# Refresh an equivalent recent memory instead of piling up duplicates.
	for m in memories:
		if str(m["k"]) == kind and int(m["who"]) == who and int(m["place"]) == place and tick - int(m["t"]) < 180:
			m["t"] = tick
			m["w"] = maxf(float(m["w"]), weight)
			m["v"] = valence
			return
	memories.append({"t": tick, "k": kind, "who": who, "place": place, "v": valence, "w": weight})
	if memories.size() > cap:
		# Forget the least significant memory.
		var worst := 0
		var worst_val := INF
		for i in memories.size():
			var m: Dictionary = memories[i]
			var val: float = float(m["w"]) * (1.0 + 0.5 * absf(float(m["v"])))
			if val < worst_val:
				worst_val = val
				worst = i
		memories.remove_at(worst)


func memory_weight(kind: String, place: int = -2, who: int = -2) -> float:
	var s := 0.0
	for m in memories:
		if str(m["k"]) != kind:
			continue
		if place != -2 and int(m["place"]) != place:
			continue
		if who != -2 and int(m["who"]) != who:
			continue
		s += float(m["w"])
	return s


func decay_memories(factor: float) -> void:
	for i in range(memories.size() - 1, -1, -1):
		memories[i]["w"] = float(memories[i]["w"]) * factor
		if float(memories[i]["w"]) < 0.08:
			memories.remove_at(i)


func update_needs(w: World) -> void:
	var nd: Dictionary = w.cfg["needs"]
	var ty := str(act.get("type", ""))
	var phase := str(act.get("phase", ""))
	var asleep := state == "acting" and ty == "sleep" and phase == "do"
	var working := state == "acting" and phase == "do" and (ty == "work" or ty == "restock" or ty == "deliver")
	var hd := float(nd["hunger_decay"])
	var sd := float(nd["social_decay"])
	if asleep:
		hunger -= hd * float(nd["sleep_hunger_mult"])
		energy += float(nd["sleep_gain"])
		social -= sd * 0.3
	else:
		hunger -= hd
		var m := 1.0
		if working:
			m = float(nd["work_energy_mult"])
		elif state == "moving":
			m = float(nd["move_energy_mult"])
		energy -= float(nd["energy_decay"]) * w.mod("energy_decay") * m
		social -= sd
	hunger = clampf(hunger, 0.0, 100.0)
	energy = clampf(energy, 0.0, 100.0)
	social = clampf(social, 0.0, 100.0)
	hygiene = clampf(hygiene - float(nd.get("hygiene_decay", 0.05)) * (0.4 if asleep else 1.0), 0.0, 100.0)
	fun = clampf(fun - float(nd.get("fun_decay", 0.06)) * (0.2 if asleep else 1.0), 0.0, 100.0)
	meaning = clampf(meaning - float(nd.get("meaning_decay", 0.012)), 0.0, 100.0)
	_update_mood()

	if hunger < 10.0 and not bool(stats.get("crisis", false)):
		stats["crisis"] = true
		add_memory(w.tick, "hunger_crisis", -1, -1, -0.9, 0.9, w.mem_cap())
		w.count("hunger_crises")
		w.log_event("survival_event", id, "hunger_crisis", "no_food", {"money": snappedf(money, 0.1), "edible": edible(), "occupation": occupation}, "warn")
	elif hunger > 40.0 and bool(stats.get("crisis", false)):
		stats["crisis"] = false

	if hunger <= 0.0:
		health -= float(nd["starve_damage"])
	elif energy <= 0.0:
		health -= float(nd["exhaust_damage"])
	elif hunger > 35.0 and energy > 25.0:
		health = minf(100.0, health + float(nd["heal_rate"]))
	var illness := w.mod("illness") - 1.0        # plague multiplies this above 1.0
	if illness > 0.0:
		health -= 0.012 * illness
	if health <= 0.0:
		if int(w.counts.get("deaths", 0)) < int(w.sm("max_deaths_per_day")):
			die(w)
		else:
			health = 5.0        # pressure valve: the city can only lose so many people per day


## Cheap mood model: weighted needs plus the freshest memories, with the weakest need as the stated cause.
func _update_mood() -> void:
	var score := (hunger * 1.25 + energy * 1.15 + social + hygiene * 0.8 + fun * 0.9 + meaning * 0.7 + health * 1.1) / 6.9
	var recent := 0.0
	var n := memories.size()
	for i in mini(3, n):
		var m: Dictionary = memories[n - 1 - i]
		recent += float(m["v"]) * float(m["w"])
	mood_v = clampf(score + recent * 2.5, 0.0, 100.0)
	var weakest := "hunger"
	var worst := hunger
	for pair in [["energy", energy], ["social", social], ["hygiene", hygiene], ["fun", fun], ["meaning", meaning], ["health", health]]:
		if float(pair[1]) < worst:
			worst = float(pair[1])
			weakest = str(pair[0])
	mood_cause = weakest
	if health < 30.0:
		mood_key = "sick"
	elif mood_v < 25.0:
		mood_key = "depressed"
	elif mood_v < 45.0:
		mood_key = "sad"
	elif worst < 20.0 and weakest != "health":
		mood_key = "angry" if t("violence") > 0.55 else "scared"
	elif mood_v > 80.0:
		mood_key = "happy"
	else:
		mood_key = "neutral"


func die(w: World, why: String = "") -> void:
	var cause := why if why != "" else ("starvation" if hunger <= 0.0 else "exhaustion")
	Economy.leave_job(w, self, "death", false, true)
	alive = false
	state = "dead"
	inside = true
	act = {}
	path = []
	if home >= 0 and w.buildings.has(home):
		w.buildings[home].residents.erase(id)
	w.count("deaths")
	w.log_event("survival_event", id, "died", cause, {"money": snappedf(money, 0.1), "age": age, "occupation": occupation}, "critical")


func to_dict() -> Dictionary:
	var r := {}
	for k in rel:
		r[str(k)] = rel[k].duplicate()
	return {
		"id": id, "name": name, "tag": tag, "age": age, "look": look.duplicate(), "traits": traits.duplicate(),
		"occupation": occupation, "job": job, "home": home, "money": money, "arrears": arrears,
		"inv": inv.duplicate(), "carry": carry.duplicate(), "hunger": hunger, "energy": energy, "social": social,
		"hygiene": hygiene, "fun": fun, "meaning": meaning,
		"mood_v": mood_v, "mood_key": mood_key, "mood_cause": mood_cause,
		"health": health, "alive": alive, "rel": r, "memories": memories.duplicate(true), "goal": goal.duplicate(),
		"act": act.duplicate(), "state": state, "pos": [pos.x, pos.y], "inside": inside,
		"next_decide": next_decide, "job_cooldown": job_cooldown, "switch_urge": switch_urge,
		"cool": cool.duplicate(), "stats": stats.duplicate(true), "jail_until": jail_until, "spouse": spouse, "kids": kids,
	}


static func from_dict(d: Dictionary) -> Citizen:
	var c := Citizen.new()
	c.id = int(d["id"])
	c.name = str(d["name"])
	c.tag = str(d.get("tag", ""))
	c.age = int(d.get("age", 30))
	c.look = d.get("look", {}).duplicate()
	c.traits = {}
	for k in d["traits"]:
		c.traits[k] = float(d["traits"][k])
	c.occupation = str(d.get("occupation", "unemployed"))
	c.job = int(d.get("job", -1))
	c.home = int(d.get("home", -1))
	c.money = float(d.get("money", 0.0))
	c.arrears = float(d.get("arrears", 0.0))
	c.inv = {}
	for k in d.get("inv", {}):
		c.inv[k] = int(d["inv"][k])
	c.carry = d.get("carry", {}).duplicate()
	if not c.carry.is_empty():
		c.carry["qty"] = int(c.carry["qty"])
		c.carry["for"] = int(c.carry["for"])
	c.hunger = float(d.get("hunger", 80.0))
	c.energy = float(d.get("energy", 80.0))
	c.social = float(d.get("social", 60.0))
	c.hygiene = float(d.get("hygiene", 70.0))
	c.fun = float(d.get("fun", 60.0))
	c.meaning = float(d.get("meaning", 55.0))
	c.mood_v = float(d.get("mood_v", 60.0))
	c.mood_key = str(d.get("mood_key", "neutral"))
	c.mood_cause = str(d.get("mood_cause", ""))
	c.health = float(d.get("health", 100.0))
	c.alive = bool(d.get("alive", true))
	for k in d.get("rel", {}):
		c.rel[int(k)] = d["rel"][k].duplicate()
	c.memories = []
	for m in d.get("memories", []):
		c.memories.append({"t": int(m["t"]), "k": str(m["k"]), "who": int(m["who"]), "place": int(m["place"]), "v": float(m["v"]), "w": float(m["w"])})
	c.goal = d.get("goal", {}).duplicate()
	if c.goal.has("target"):
		c.goal["target"] = int(c.goal["target"])
	c.act = d.get("act", {}).duplicate()
	for k in ["building", "target", "elapsed", "duration", "started", "dest_x", "dest_y"]:
		if c.act.has(k):
			c.act[k] = int(c.act[k])
	c.state = str(d.get("state", "idle"))
	var p: Array = d["pos"]
	c.pos = Vector2i(int(p[0]), int(p[1]))
	c.prev_pos = c.pos
	c.inside = bool(d.get("inside", false))
	c.next_decide = int(d.get("next_decide", 0))
	c.job_cooldown = int(d.get("job_cooldown", 0))
	c.switch_urge = float(d.get("switch_urge", 0.0))
	for k in d.get("cool", {}):
		c.cool[k] = int(d["cool"][k])
	c.stats = d.get("stats", {}).duplicate(true)
	c.jail_until = int(d.get("jail_until", 0))
	c.spouse = int(d.get("spouse", -1))
	c.kids = int(d.get("kids", 0))
	return c
