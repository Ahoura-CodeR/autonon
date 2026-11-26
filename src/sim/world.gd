class_name World
extends RefCounted
## Complete simulation state and tick loop. No dependency on nodes, scenes or rendering.

signal event_logged(entry: Dictionary)
signal day_started(day: int)

const TICKS_PER_DAY := 1440
const CONFIG_PATH := "res://data/config.json"

var cfg: Dictionary = {}
var seed_value: int = 0
var rng := RandomNumberGenerator.new()
var tick: int = 0
var map_size: Vector2i = Vector2i(48, 32)
var recent_news: Array = []              # last rumours, for the HUD news line
var buildings: Dictionary = {}          # id -> Building
var building_list: Array[Building] = []
var citizens: Dictionary = {}           # id -> Citizen
var citizen_list: Array[Citizen] = []
var decor: Array = []                   # {k: tree|lamp|bench, x, y, v}
var ground: PackedByteArray = PackedByteArray()   # 0 grass, 1 road, 2 sidewalk
var nav: Nav = null
var reach: Dictionary = {}              # walkable tiles connected to the road network
var eventlog: EventLog = EventLog.new()
var active_events: Array = []
var mods: Dictionary = {}
var history: Array = []                 # one snapshot per finished day
var hourly: Array = []                  # small samples for live charts
var pair_flags: Dictionary = {}
var counts: Dictionary = {}             # counters for the current day
var pace: Dictionary = {}               # quiet_days / chaos_days for the drama heartbeat
var totals: Dictionary = {}             # lifetime counters
var money_injected: float = 0.0         # exports (money entering the city)
var money_drained: float = 0.0          # overhead / outside spending (money leaving)
var initial_money: float = 0.0
var next_event_id: int = 1
var crash_until: int = 0               # view-only: smoke at the crossing until this tick
var gov: Dictionary = {}                # mayor, tax, elected_day, votes
var justice_cases: Array = []          # arrested suspects awaiting a next-day trial


static func load_config(path: String = CONFIG_PATH) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("World: cannot read config %s" % path)
		return {}
	var data: Variant = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		push_error("World: invalid config JSON")
		return {}
	return data


static func new_game(seed_val: int, config: Dictionary = {}) -> World:
	var w := World.new()
	w.cfg = config if not config.is_empty() else load_config()
	w.seed_value = seed_val
	w.rng.seed = seed_val
	w.tick = int(w.cfg["sim"]["start_minute"])
	w._create_buildings()
	w._build_ground()
	for issue in w.layout_issues():
		push_warning("World layout: " + issue)
	w._generate_decor()
	w._build_nav()
	w.recompute_mods()
	WorldBuilder.populate(w)
	w.initial_money = w.total_money()
	return w


# ---------------------------------------------------------------- config helpers
func sm(key: String) -> float:
	return float(cfg["sim"][key])


func ec(key: String) -> float:
	return float(cfg["economy"][key])


func mem_cap() -> int:
	return int(cfg["sim"]["memory_capacity"])


func mod(key: String) -> float:
	return float(mods.get(key, 1.0))


## Drama intensity, from the active profile, falling back to the shared section. A profile may also
## carry `ramp: [[day, factor], ...]`: a step curve that scales the intensity keys with the day, so a
## story run opens calm and ends loud. Profiles without a ramp (balanced, hardcore, calm, chaos) are
## multiplied by 1.0 and therefore behave exactly as before.
## max_daily_crimes is in here because the daily crime budget, not only the crime rate, is what makes
## day 1 loud: at 0.2 of a budget of 2 the city is allowed zero crimes, which is what act 1 needs.
const RAMPED := ["crime_mult", "event_mult", "murder_mortality", "max_daily_crimes"]


## Drama knobs: the active profile (calm / balanced / chaos) overrides the base values in cfg["drama"].
func drama(key: String, fallback: float = 0.0) -> float:
	var d: Dictionary = cfg.get("drama", {})
	var prof: Dictionary = d.get("profiles", {}).get(str(d.get("profile", "balanced")), {})
	var v := float(prof[key]) if prof.has(key) else float(d.get(key, fallback))
	if not (key in RAMPED):
		return v
	return v * ramp_factor()


func ramp_factor() -> float:
	var d: Dictionary = cfg.get("drama", {})
	var prof: Dictionary = d.get("profiles", {}).get(str(d.get("profile", "balanced")), {})
	var f := 1.0
	for p in prof.get("ramp", []):
		if day() >= int(p[0]):
			f = float(p[1])
	return f


## Safety valves are the things that keep a city alive artificially: daily death cap, compensating
## migration and the drama pulse. The hardcore profile switches them off so collapse is possible.
func death_cap() -> int:
	return int(drama("max_deaths_per_day", sm("max_deaths_per_day")))


func min_pop() -> int:
	return int(drama("min_population", sm("min_population")))


func valve(key: String) -> bool:
	return drama(key, 1.0) > 0.5


## Switch the active drama profile; unknown names are refused so a typo cannot silently run balanced.
func set_profile(name: String) -> bool:
	var d: Dictionary = cfg.get("drama", {})
	if not (d.get("profiles", {}) as Dictionary).has(name):
		return false
	d["profile"] = name
	cfg["drama"] = d
	return true


func has_case(citizen_id: int) -> bool:
	for raw in justice_cases:
		if int((raw as Dictionary).get("suspect", -1)) == citizen_id:
			return true
	return false


## Trials used to fire on a dice roll at the day boundary with the courtroom empty. Now the judge is
## sent to the court on the trial day and the verdict lands only when he and the accused are both
## inside it, so the sentence is something the camera can actually see.
func _justice_step() -> void:
	if justice_cases.is_empty():
		return
	var court := first_of_type("court")
	var judge: Citizen = null
	for c in citizen_list:
		if c.alive and c.occupation == "judge" and not Society.jailed(c, self):
			judge = c
			break
	var pending: Array = []
	for raw in justice_cases:
		var case_data: Dictionary = raw
		var accused: Citizen = citizens.get(int(case_data.get("suspect", -1)))
		if accused == null or not accused.alive:
			continue
		if int(case_data.get("trial_day", 0)) > day():
			pending.append(case_data)
			continue
		if court == null or judge == null:
			# A city with no judge or no court still records the verdict, but never on the day of the
			# arrest: the case waits for its trial day like every other one.
			Society.trial(self, accused, str(case_data.get("crime", "crime")), int(case_data.get("victim", -1)))
			continue
		if not case_data.has("judge_sent"):
			case_data["judge_sent"] = true
			Actions.begin(judge, self, {"type": "attend", "building": court.id})
		# A day late the verdict is recorded anyway: otherwise a suspect who cannot reach the court
		# (no route, or long gone) would keep the case open forever.
		if (_in_court(accused, court) and _in_court(judge, court)) or int(case_data.get("trial_day", 0)) < day():
			Society.trial(self, accused, str(case_data.get("crime", "crime")), int(case_data.get("victim", -1)))
		else:
			pending.append(case_data)
	justice_cases = pending


func _in_court(c: Citizen, court: Building) -> bool:
	return c.inside and int(c.act.get("building", -2)) == court.id


func queue_trial(c: Citizen, crime: String, victim_id: int) -> void:
	justice_cases.append({"suspect": c.id, "crime": crime, "victim": victim_id, "trial_day": day() + int(drama("trial_days", 1))})


# ---------------------------------------------------------------- time
@warning_ignore("integer_division")
func day() -> int:
	return maxi(1, (tick - int(cfg["sim"].get("start_minute", 0))) / TICKS_PER_DAY + 1)


func minute_of_day() -> int:
	return tick % TICKS_PER_DAY


@warning_ignore("integer_division")
func clock_string() -> String:
	var m := minute_of_day()
	return "%02d:%02d" % [m / 60, m % 60]


# ---------------------------------------------------------------- lookups
func buildings_of_type(t: String) -> Array:
	var out: Array = []
	for b in building_list:
		if b.type == t:
			out.append(b)
	return out


func first_of_type(t: String) -> Building:
	for b in building_list:
		if b.type == t:
			return b
	return null


func total_money() -> float:
	var s := 0.0
	for c in citizen_list:
		s += c.money
	for b in building_list:
		s += b.cash
	return s


func ground_at(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= map_size.x or y >= map_size.y:
		return 0
	return ground[y * map_size.x + x]


func random_spot(b: Building) -> Vector2i:
	if b.spots.is_empty():
		return b.door
	return b.spots[rng.randi_range(0, b.spots.size() - 1)]


func random_near(p: Vector2i, radius: int) -> Vector2i:
	for i in 12:
		var q := p + Vector2i(rng.randi_range(-radius, radius), rng.randi_range(-radius, radius))
		if reach.has(q):
			return q
	return p


## Citizens currently inside a building or standing in its zone (for UI and lighting).
func occupants(bid: int) -> Array:
	var out: Array = []
	for c in citizen_list:
		if c.alive and not c.act.is_empty() and int(c.act.get("building", -1)) == bid and str(c.act.get("phase", "")) == "do":
			out.append(c)
	return out


func count(key: String, n: int = 1) -> void:
	counts[key] = int(counts.get(key, 0)) + n
	totals[key] = int(totals.get(key, 0)) + n


func log_event(type: String, actor: int, action: String, reason: String = "", details: Dictionary = {}, severity: String = "info") -> void:
	var entry := {
		"day": day(), "time": clock_string(), "tick": tick, "type": type,
		"actor": ("npc_%02d" % actor) if actor >= 0 else "world",
		"action": action, "reason": reason, "details": details, "severity": severity,
	}
	if actor >= 0 and citizens.has(actor):
		entry["actor_name"] = citizens[actor].name
	eventlog.add(entry)
	event_logged.emit(entry)
	# drama budget for the pacing system: quiet cities get nudged, chaotic ones get calmed
	var dp := 0
	if severity == "critical":
		dp = 4
	elif severity == "warn":
		dp = 2
	if type != "day_summary":
		counts["drama_points"] = int(counts.get("drama_points", 0)) + dp


# ---------------------------------------------------------------- tick loop
func tick_once() -> void:
	tick += 1
	WorldEvents.update(self)
	for b in building_list:
		b.present_workers = 0
	for c in citizen_list:
		if c.alive and c.state == "acting" and str(c.act.get("type", "")) == "work" and str(c.act.get("phase", "")) == "do":
			var wb: Building = buildings.get(int(c.act["building"]))
			if wb != null:
				wb.present_workers += 1
	for c in citizen_list:
		if c.alive:
			Agent.step(c, self)
	_justice_step()
	if tick % 5 == 0:
		Social.venue_step(self)
	var m := tick % TICKS_PER_DAY
	if tick % 60 == 0:
		_hourly()
	if m == 720:
		Economy.public_works(self)
	if m == 1020:
		Economy.exports(self)
	if posmod(tick - int(cfg["sim"].get("start_minute", 0)), TICKS_PER_DAY) == 0:
		_daily()


func run_ticks(n: int) -> void:
	for i in n:
		tick_once()


func _hourly() -> void:
	var s := Report.metrics(self)
	s["tick"] = tick
	hourly.append(s)
	var cap := int(sm("history_hours"))
	if hourly.size() > cap:
		hourly = hourly.slice(hourly.size() - cap)
	Economy.check_stock(self)


func _daily() -> void:
	var snap := Report.metrics(self)
	snap["day"] = day() - 1
	snap["counts"] = counts.duplicate()
	snap["events"] = []
	for ev in active_events:
		snap["events"].append(str(ev["type"]))
	history.append(snap)
	log_event("day_summary", -1, "day_ended", "", {
		"day": day() - 1, "population": snap["pop"], "employed": snap["employed"],
		"avg_money": snappedf(snap["avg_money"], 0.1), "food_total": snappedf(snap["food_total"], 0.1),
		"starving": snap["starving"], "friendships": snap["friendships"],
	})
	counts = {}
	Economy.service_grants(self)
	Economy.unlock_stalled(self)
	Economy.daily_business(self)
	Economy.daily_citizens(self)
	Social.daily(self)
	for c in citizen_list:
		if c.alive:
			Decision.update_switch_urge(c, self)
			Decision.refresh_goal(c, self)
	Demography.daily(self)
	Society.daily(self)
	Traffic.daily(self)
	WorldEvents.daily(self)
	day_started.emit(day())


# ---------------------------------------------------------------- global events
func trigger_event(type: String, days: float = -1.0) -> bool:
	return WorldEvents.trigger(self, type, days)


func recompute_mods() -> void:
	mods = {"farm_yield": 1.0, "export_price": 1.0, "retail_price": 1.0, "energy_decay": 1.0, "outdoor_penalty": 0.0}
	for ev in active_events:
		var m: Dictionary = ev["mods"]
		for k in m:
			if k == "outdoor_penalty":
				mods[k] = maxf(float(mods[k]), float(m[k]))
			else:
				mods[k] = float(mods.get(k, 1.0)) * float(m[k])


func weather() -> String:
	for ev in active_events:
		if str(ev.get("weather", "")) != "":
			return str(ev["weather"])
	return ""


# ---------------------------------------------------------------- static world construction
func _create_buildings() -> void:
	buildings.clear()
	building_list.clear()
	var defs: Array = cfg["buildings"]
	for i in defs.size():
		var b := Building.from_config(i, defs[i])
		buildings[i] = b
		building_list.append(b)


## Returns structural map errors without changing simulation state.
## Doors may touch roads/sidewalks; solid building footprints may not.
func layout_issues() -> Array[String]:
	var issues: Array[String] = []
	var road_tiles: Dictionary = {}
	var occupied: Dictionary = {}
	for raw in cfg.get("roads", []):
		var r: Array = raw
		for y in range(int(r[1]), int(r[1]) + int(r[3])):
			for x in range(int(r[0]), int(r[0]) + int(r[2])):
				road_tiles[Vector2i(x, y)] = true
	for b in building_list:
		if b.zone.position.x < 0 or b.zone.position.y < 0 or b.zone.end.x > map_size.x or b.zone.end.y > map_size.y:
			issues.append("%s zone is outside the map" % b.name)
		for y in range(b.zone.position.y, b.zone.end.y):
			for x in range(b.zone.position.x, b.zone.end.x):
				if road_tiles.has(Vector2i(x, y)):
					issues.append("%s zone overlaps road tile (%d, %d)" % [b.name, x, y])
		if not b.solid_rect.has_area():
			continue
		if b.solid_rect.position.x < 0 or b.solid_rect.position.y < 0 or b.solid_rect.end.x > map_size.x or b.solid_rect.end.y > map_size.y:
			issues.append("%s solid footprint is outside the map" % b.name)
		for y in range(b.solid_rect.position.y, b.solid_rect.end.y):
			for x in range(b.solid_rect.position.x, b.solid_rect.end.x):
				var tile := Vector2i(x, y)
				if road_tiles.has(tile) and not b.zone.has_point(tile):
					issues.append("%s solid footprint extends onto road tile %s" % [b.name, tile])
				if occupied.has(tile):
					issues.append("%s overlaps %s at %s" % [b.name, str(occupied[tile]), tile])
				else:
					occupied[tile] = b.name
		if b.solid_rect.has_point(b.door):
			issues.append("%s door is inside its solid footprint" % b.name)
	return issues


func _is_building_solid(p: Vector2i) -> bool:
	for b in building_list:
		if b.is_solid_tile(p):
			return true
	return false


func _zone_building_at(p: Vector2i) -> Building:
	for b in building_list:
		if b.zone.has_point(p):
			return b
	return null


func _near_door(p: Vector2i, dist: int) -> bool:
	for b in building_list:
		if maxi(absi(p.x - b.door.x), absi(p.y - b.door.y)) <= dist:
			return true
	return false


func _near_solid_zone(p: Vector2i, dist: int) -> bool:
	for b in building_list:
		if b.solid_rect.has_area() and b.solid_rect.grow(dist).has_point(p):
			return true
	return false


func _build_ground() -> void:
	map_size = Vector2i(int(cfg["sim"]["map_w"]), int(cfg["sim"]["map_h"]))
	ground = PackedByteArray()
	ground.resize(map_size.x * map_size.y)
	ground.fill(0)
	for r in cfg["roads"]:
		for y in range(int(r[1]), int(r[1]) + int(r[3])):
			for x in range(int(r[0]), int(r[0]) + int(r[2])):
				if x >= 0 and y >= 0 and x < map_size.x and y < map_size.y:
					ground[y * map_size.x + x] = 1
	var sidewalks: Array = []
	for y in map_size.y:
		for x in map_size.x:
			if ground[y * map_size.x + x] != 0 or _is_building_solid(Vector2i(x, y)):
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if ground_at(x + d.x, y + d.y) == 1:
					sidewalks.append(Vector2i(x, y))
					break
	for p in sidewalks:
		ground[p.y * map_size.x + p.x] = 2


func _generate_decor() -> void:
	decor.clear()
	var r := RandomNumberGenerator.new()    # cosmetic RNG, independent of the simulation seed
	r.seed = 7731
	for y in map_size.y:
		for x in map_size.x:
			var p := Vector2i(x, y)
			if ground_at(x, y) != 0 or _is_building_solid(p) or _near_door(p, 2) or _near_solid_zone(p, 1):
				continue
			var zb := _zone_building_at(p)
			var chance := 0.11
			if zb != null:
				var border: bool = p.x == zb.zone.position.x or p.x == zb.zone.end.x - 1 or p.y == zb.zone.position.y or p.y == zb.zone.end.y - 1
				chance = 0.3 if (border and zb.is_public_venue()) else 0.0
			if r.randf() < chance:
				decor.append({"k": "tree", "x": x, "y": y, "v": r.randi() % 3})
	# Street lamps along sidewalks (visual + light sources, not obstacles).
	for y in map_size.y:
		for x in map_size.x:
			if ground_at(x, y) != 2 or _near_door(Vector2i(x, y), 1):
				continue
			var horizontal := ground_at(x, y - 1) == 1 or ground_at(x, y + 1) == 1
			if (horizontal and x % 8 == 3) or (not horizontal and y % 8 == 3):
				decor.append({"k": "lamp", "x": x, "y": y, "v": 0})
	# Public-venue dressing: benches plus the bins and planters the phase-4 doc promised.
	for b in building_list:
		if not b.is_public_venue():
			continue
		_place_venue_decor(b, "bench", 3, r)
		_place_venue_decor(b, "bin", 1, r)
		_place_venue_decor(b, "planter", 2, r)


## Drops up to `count` props of `kind` on free tiles of a public venue. Only the cosmetic
## RNG `r` is used, so decor stays identical for a given map.
func _place_venue_decor(b: Building, kind: String, count: int, r: RandomNumberGenerator) -> void:
	var placed := 0
	var tries := 0
	while placed < count and tries < 40:
		tries += 1
		var p := Vector2i(r.randi_range(b.zone.position.x, b.zone.end.x - 1), r.randi_range(b.zone.position.y, b.zone.end.y - 1))
		if b.is_solid_tile(p) or _near_door(p, 1):
			continue
		var taken := false
		for d in decor:
			if int(d["x"]) == p.x and int(d["y"]) == p.y:
				taken = true
		if not taken:
			decor.append({"k": kind, "x": p.x, "y": p.y, "v": 0})
			placed += 1


func _build_nav() -> void:
	nav = Nav.new(map_size)
	for b in building_list:
		for y in range(b.zone.position.y, b.zone.end.y):
			for x in range(b.zone.position.x, b.zone.end.x):
				if b.is_solid_tile(Vector2i(x, y)):
					nav.set_solid(Vector2i(x, y))
	for d in decor:
		if str(d["k"]) == "tree":
			nav.set_solid(Vector2i(int(d["x"]), int(d["y"])))
	for y in map_size.y:
		for x in map_size.x:
			var g := ground_at(x, y)
			nav.set_weight(Vector2i(x, y), 1.0 if g == 2 else (1.3 if g == 1 else 1.8))
	reach = nav.reachable_from(building_list[0].door)
	for b in building_list:
		b.spots = []
		if b.type == "house" or b.type == "market" or b.type == "cafe" or b.type == "workshop" or b.type == "townhall":
			continue
		for y in range(b.zone.position.y, b.zone.end.y):
			for x in range(b.zone.position.x, b.zone.end.x):
				var p := Vector2i(x, y)
				if reach.has(p):
					b.spots.append(p)


# ---------------------------------------------------------------- persistence
func to_dict() -> Dictionary:
	var bl: Array = []
	for b in building_list:
		bl.append(b.to_state())
	var cl: Array = []
	for c in citizen_list:
		cl.append(c.to_dict())
	return {
		"seed": str(seed_value), "rng_state": str(rng.state), "tick": tick,
		"buildings": bl, "citizens": cl, "decor": decor.duplicate(true),
		"events": active_events.duplicate(true), "next_event_id": next_event_id, "gov": gov.duplicate(true),
		"history": history.duplicate(true), "hourly": hourly.duplicate(true),
		"pair_flags": pair_flags.duplicate(true), "counts": counts.duplicate(), "totals": totals.duplicate(), "pace": pace.duplicate(),
		"recent_news": recent_news.duplicate(true),
		"justice_cases": justice_cases.duplicate(true),
		"log_path": eventlog.path,   # the reload keeps appending to the same session log
		"money_injected": money_injected, "money_drained": money_drained, "initial_money": initial_money,
	}


static func from_dict(d: Dictionary, config: Dictionary = {}) -> World:
	var w := World.new()
	w.cfg = config if not config.is_empty() else load_config()
	w.seed_value = int(str(d["seed"]))
	w.rng.seed = w.seed_value
	w.rng.state = int(str(d["rng_state"]))
	w.tick = int(d["tick"])
	w._create_buildings()
	w._build_ground()
	w.decor = []
	for e in d["decor"]:
		w.decor.append({"k": str(e["k"]), "x": int(e["x"]), "y": int(e["y"]), "v": int(e["v"])})
	w._build_nav()
	# match saved buildings to the current config by name, not by position in the array
	for bs in d["buildings"]:
		var key := str(bs.get("name", ""))
		var target: Building = null
		for b in w.building_list:
			if b.name == key:
				target = b
				break
		if target == null:
			target = w.buildings.get(int(bs["id"]))   # renamed in config: fall back to the old slot
		if target != null:
			target.apply_state(bs)
	for cd in d["citizens"]:
		var c := Citizen.from_dict(cd)
		w.citizens[c.id] = c
		w.citizen_list.append(c)
	w.active_events = d.get("events", []).duplicate(true)
	for ev in w.active_events:
		ev["id"] = int(ev["id"])
		ev["start"] = int(ev["start"])
		ev["end"] = int(ev["end"])
	w.next_event_id = int(d.get("next_event_id", 1))
	for k in d.get("gov", {}):
		w.gov[k] = d["gov"][k]
	if w.gov.has("mayor"):
		w.gov["mayor"] = int(w.gov["mayor"])
		w.gov["elected_day"] = int(w.gov["elected_day"])
		w.gov["tax"] = float(w.gov["tax"])
		var vv: Array = []
		for x in w.gov["votes"]:
			vv.append(int(x))
		w.gov["votes"] = vv
	w.history = d.get("history", []).duplicate(true)
	w.hourly = d.get("hourly", []).duplicate(true)
	w.pair_flags = d.get("pair_flags", {}).duplicate(true)
	w.recent_news = d.get("recent_news", []).duplicate(true)
	w.justice_cases = d.get("justice_cases", []).duplicate(true)
	w.eventlog.path = str(d.get("log_path", ""))   # main.gd reopens this when attaching the loaded world
	w.pace = d.get("pace", {}).duplicate(true)
	for k in d.get("counts", {}):
		w.counts[k] = int(d["counts"][k])
	for k in d.get("totals", {}):
		w.totals[k] = int(d["totals"][k])
	w.money_injected = float(d.get("money_injected", 0.0))
	w.money_drained = float(d.get("money_drained", 0.0))
	w.initial_money = float(d.get("initial_money", 0.0))
	w.recompute_mods()
	return w
