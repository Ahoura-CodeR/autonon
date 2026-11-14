class_name WorldEvents
extends RefCounted
## Global events (crises, weather). They change system parameters or stocks;
## how citizens react is decided entirely by the agents.


static func trigger(w: World, type: String, days: float = -1.0) -> bool:
	var defs: Dictionary = w.cfg["events"]
	if not defs.has(type):
		return false
	var d: Dictionary = defs[type]
	var dur := float(d["duration_days"]) if days < 0.0 else days
	var ev := {
		"id": w.next_event_id, "type": type, "label": str(d["label"]), "start": w.tick,
		"end": w.tick + int(dur * World.TICKS_PER_DAY), "mods": d.get("mods", {}).duplicate(),
		"weather": str(d.get("weather", "")),
	}
	w.next_event_id += 1
	w.active_events.append(ev)
	for sl in d.get("stock_loss", []):
		var item := str(sl["item"])
		for b in w.buildings_of_type(str(sl["type"])):
			b.stock[item] = b.stock_of(item) * (1.0 - float(sl["fraction"]))
	var lay: Dictionary = d.get("layoff", {})
	if not lay.is_empty():
		for b in w.buildings_of_type(str(lay["type"])):
			var n := int(float(b.employees.size()) * float(lay["fraction"]))
			for i in n:
				Economy.layoff_one(w, b, "event_layoffs")
	match type:
		"festival":
			for c in w.citizen_list:
				if c.alive:
					c.social = minf(100.0, c.social + 30.0)
					c.emote = {"kind": "heart", "until": w.tick + 20}
					c.add_memory(w.tick, "festival", -1, -1, 0.8, 0.6, w.mem_cap())
		"plague":
			for c in w.citizen_list:
				if c.alive:
					c.health = maxf(2.0, c.health - 6.0)
		"election":
			_elect_mayor(w)
		"fire":
			_burn(w, ev)
	w.recompute_mods()
	w.count("world_events")
	w.log_event("world_event", -1, "event_started", type, {"label": ev["label"], "days": dur}, "warn")
	return true


static func update(w: World) -> void:
	if w.active_events.is_empty():
		return
	var expired := false
	for i in range(w.active_events.size() - 1, -1, -1):
		var ev: Dictionary = w.active_events[i]
		if w.tick >= int(ev["end"]):
			w.log_event("world_event", -1, "event_ended", str(ev["type"]), {"label": ev["label"]}, "info")
			w.active_events.remove_at(i)
			expired = true
	if expired:
		w.recompute_mods()


static func daily(w: World) -> void:
	if not bool(w.cfg["sim"]["random_events"]):
		return
	var chance := float(w.cfg["sim"]["random_event_chance"])
	if int(w.pace.get("quiet_days", 0)) >= int(w.sm("drama_quiet_days")):
		chance *= 1.8                 # nothing happened for a while: nudge the city
	if int(w.pace.get("chaos_days", 0)) >= 2:
		chance *= 0.5                 # too much chaos: let people breathe
	if w.rng.randf() < chance:
		var keys: Array = w.cfg["events"].keys()
		keys.sort()
		trigger(w, str(keys[w.rng.randi_range(0, keys.size() - 1)]))


## The election is decided by personality plus social standing; the winner is remembered in the log.
static func _elect_mayor(w: World) -> void:
	var best: Citizen = null
	var best_score := -1.0
	for c in w.citizen_list:
		if not c.alive:
			continue
		var score: float = c.t("sociability") * 60.0 + c.t("generosity") * 25.0 + float(c.friend_count()) * 4.0 + c.money * 0.005
		if score > best_score:
			best_score = score
			best = c
	if best == null:
		return
	w.count("elections")
	best.emote = {"kind": "coin", "until": w.tick + 24}
	w.log_event("world_event", best.id, "mayor_elected", "won_the_vote", {"role": "mayor", "day": w.day()}, "warn")


## Fire hits one workplace, burning half its stock and cash. The building id rides on the event for the view.
static func _burn(w: World, ev: Dictionary) -> void:
	var pool := w.buildings_of_type("workshop")
	if pool.is_empty():
		pool = w.buildings_of_type("market")
	if pool.is_empty():
		return
	var b: Building = pool[w.rng.randi_range(0, pool.size() - 1)]
	var lost := 0.0
	for k in b.stock.keys():
		var q := float(b.stock[k])
		lost += q * 0.5
		b.stock[k] = q * 0.5
	var cash_lost := b.cash * 0.5
	b.cash -= cash_lost
	w.money_drained += cash_lost
	ev["building"] = b.id
	w.count("fires")
	w.log_event("world_event", -1, "building_fire", "accident", {"place": b.name, "goods_lost": snappedf(lost, 0.1)}, "critical")
