class_name Demography
extends RefCounted
## Keeps the city from collapsing: migration refills a shrinking population, and the
## drama heartbeat nudges world-event odds up when nothing has happened for a while.

static func alive_count(w: World) -> int:
	var n := 0
	for c in w.citizen_list:
		if c.alive:
			n += 1
	return n


static func daily(w: World) -> void:
	var pop := alive_count(w)
	var floor_n := w.min_pop()
	if pop < floor_n and w.valve("compensatory_migration"):
		for i in mini(3, floor_n - pop):
			spawn_newcomer(w)
	if pop == 0 and int(w.totals.get("city_empty", 0)) == 0:
		w.totals["city_empty"] = w.day()
		w.log_event("demography_event", -1, "city_empty", "no_survivors", {"day": w.day()}, "critical")
	var drama := int(w.counts.get("drama_points", 0))
	var quiet := 0 if drama >= 2 else int(w.pace.get("quiet_days", 0)) + 1
	var chaos := int(w.pace.get("chaos_days", 0)) + 1 if drama >= 10 else 0
	w.pace["quiet_days"] = quiet
	w.pace["chaos_days"] = chaos
	if drama >= 6:
		w.count("dramatic_days")


## A newcomer with a fresh identity, no job and a cheap rented room; the job market fills them in.
static func spawn_newcomer(w: World) -> Citizen:
	var c := Citizen.new()
	c.id = _next_id(w)
	c.name = str(WorldBuilder.NAMES[w.rng.randi_range(0, WorldBuilder.NAMES.size() - 1)])
	c.age = w.rng.randi_range(19, 58)
	var arch: Dictionary = WorldBuilder.ARCHETYPES[w.rng.randi_range(0, WorldBuilder.ARCHETYPES.size() - 1)]
	c.tag = str(arch["tag"])
	for k in Citizen.TRAITS:
		c.traits[k] = clampf(float(arch.get(k, 0.5)) + w.rng.randfn(0.0, 0.1), 0.02, 0.98)
	c.look = {
		"skin": WorldBuilder.SKIN[w.rng.randi_range(0, WorldBuilder.SKIN.size() - 1)],
		"hair": WorldBuilder.HAIR[w.rng.randi_range(0, WorldBuilder.HAIR.size() - 1)],
		"hair_style": w.rng.randi_range(0, 3),
		"shirt": WorldBuilder.SHIRT[w.rng.randi_range(0, WorldBuilder.SHIRT.size() - 1)],
		"pants": WorldBuilder.PANTS[w.rng.randi_range(0, WorldBuilder.PANTS.size() - 1)],
		"scale": snappedf(w.rng.randf_range(0.92, 1.08), 0.01),
	}
	c.money = snappedf(w.rng.randf_range(w.ec("start_money_min"), w.ec("start_money_max")), 0.1)
	c.inv["food"] = w.rng.randi_range(1, 3)
	c.hunger = w.rng.randf_range(55.0, 80.0)
	c.energy = w.rng.randf_range(60.0, 90.0)
	c.social = w.rng.randf_range(35.0, 70.0)
	c.hygiene = w.rng.randf_range(55.0, 90.0)
	c.fun = w.rng.randf_range(40.0, 75.0)
	c.meaning = w.rng.randf_range(35.0, 70.0)
	var home := _free_house(w)
	if home != null:
		c.home = home.id
		home.residents.append(c.id)
		c.pos = home.door
		c.prev_pos = home.door
	else:
		c.pos = Vector2i(w.map_size.x / 2, w.map_size.y / 2)
		c.prev_pos = c.pos
	c.next_decide = w.tick + c.id % 10
	w.citizens[c.id] = c
	w.citizen_list.append(c)
	w.count("migrants")
	w.log_event("demography_event", c.id, "moved_in", "newcomer", {"name": c.name, "age": c.age}, "info")
	Decision.refresh_goal(c, w)
	return c


static func _next_id(w: World) -> int:
	var nid := 0
	for k in w.citizens:
		nid = maxi(nid, int(k) + 1)
	return nid


static func _free_house(w: World) -> Building:
	var best: Building = null
	var fewest := 99
	for b in w.buildings_of_type("house"):
		if b.residents.size() >= b.capacity:
			continue
		if b.residents.size() < fewest:
			fewest = b.residents.size()
			best = b
	return best
