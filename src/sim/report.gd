class_name Report
extends RefCounted
## Analytics: live metrics, daily snapshots (stored in World.history) and a text report.


static func metrics(w: World) -> Dictionary:
	var pop := 0
	var employed := 0
	var money: Array = []
	var hunger := 0.0
	var energy := 0.0
	var social := 0.0
	var starving := 0
	var homes := 0.0
	for c in w.citizen_list:
		if not c.alive:
			continue
		pop += 1
		if c.job >= 0:
			employed += 1
		money.append(c.money)
		hunger += c.hunger
		energy += c.energy
		social += c.social
		if c.hunger < 15.0:
			starving += 1
		homes += float(c.edible())
	var n := maxi(1, pop)
	money.sort()
	var total := 0.0
	var weighted := 0.0
	for i in money.size():
		total += float(money[i])
		weighted += float(i + 1) * float(money[i])
	var gini := 0.0
	if total > 0.0 and money.size() > 1:
		gini = (2.0 * weighted) / (float(money.size()) * total) - float(money.size() + 1) / float(money.size())
	var friendships := 0
	var rivalries := 0
	for c in w.citizen_list:
		for k in c.rel:
			if int(k) <= c.id:
				continue
			var r: Dictionary = c.rel[k]
			var o: Citizen = w.citizens.get(int(k))
			if o == null:
				continue
			var r2: Dictionary = o.peek(c.id)
			var fr := (float(r["fr"]) + float(r2.get("fr", 0.0))) * 0.5
			var cf := (float(r["cf"]) + float(r2.get("cf", 0.0))) * 0.5
			if fr >= 40.0:
				friendships += 1
			if cf >= 40.0:
				rivalries += 1
	var market := w.first_of_type("market")
	var farm := w.first_of_type("farm")
	var cafe := w.first_of_type("cafe")
	var hall := w.first_of_type("townhall")
	var wage_sum := 0.0
	var wage_n := 0
	for c in w.citizen_list:
		if c.alive and c.job >= 0:
			wage_sum += w.buildings[c.job].wage_rate
			wage_n += 1
	var f_market := market.stock_of("food") if market != null else 0.0
	var f_farm := farm.stock_of("produce") if farm != null else 0.0
	var f_cafe := (cafe.stock_of("meal") + cafe.stock_of("produce")) if cafe != null else 0.0
	return {
		"pop": pop, "employed": employed, "unemployed": pop - employed,
		"avg_money": total / float(n), "median_money": float(money[money.size() / 2]) if money.size() > 0 else 0.0,
		"min_money": float(money[0]) if money.size() > 0 else 0.0, "gini": gini,
		"avg_hunger": hunger / float(n), "avg_energy": energy / float(n), "avg_social": social / float(n),
		"starving": starving, "food_market": f_market, "food_farm": f_farm, "food_cafe": f_cafe, "food_homes": homes,
		"food_total": f_market + f_farm + f_cafe + homes, "friendships": friendships, "rivalries": rivalries,
		"treasury": hall.cash if hall != null else 0.0,
		"market_price": Economy.unit_price(w, market) if market != null else 0.0,
		"avg_wage": wage_sum / float(maxi(1, wage_n)), "deaths_total": int(w.totals.get("deaths", 0)),
	}


static func _avg(rows: Array, key: String) -> float:
	if rows.is_empty():
		return 0.0
	var s := 0.0
	for r in rows:
		s += float(r.get(key, 0.0))
	return s / float(rows.size())


static func _window(w: World, d0: int, d1: int) -> Array:
	var out: Array = []
	for h in w.history:
		var d := int(h["day"])
		if d >= d0 and d <= d1:
			out.append(h)
	return out


static func _sum_counts(rows: Array, key: String) -> int:
	var s := 0
	for r in rows:
		s += int(r.get("counts", {}).get(key, 0))
	return s


static func _row(label: String, rows: Array) -> String:
	if rows.is_empty():
		return "| %s | - | - | - | - | - | - | - |\n" % label
	return "| %s | %.1f | %.1f | %.1f | %.1f | %.2f | %d | %d |\n" % [
		label, _avg(rows, "employed"), _avg(rows, "avg_money"), _avg(rows, "avg_hunger"), _avg(rows, "food_total"),
		_avg(rows, "friendships"), _sum_counts(rows, "conflicts"), _sum_counts(rows, "help")]


static func build(w: World) -> String:
	var m := metrics(w)
	var t := ""
	t += "# Autonomous City - Simulation Report\n\n"
	t += "Seed: %d | Simulated: day %d, %s | Citizens alive: %d / %d\n\n" % [w.seed_value, w.day(), w.clock_string(), m["pop"], w.citizen_list.size()]
	t += "## Population and survival\n"
	t += "- Alive: %d, deaths: %d, currently hungry (<15): %d\n" % [m["pop"], m["deaths_total"], m["starving"]]
	t += "- Average hunger %.1f, energy %.1f, social %.1f (100 = fully satisfied)\n" % [m["avg_hunger"], m["avg_energy"], m["avg_social"]]
	t += "- Hunger crises: %d, thefts: %d (caught %d), friends helped: %d\n\n" % [int(w.totals.get("hunger_crises", 0)), int(w.totals.get("thefts", 0)), int(w.totals.get("thefts_caught", 0)), int(w.totals.get("help", 0))]
	t += "## Employment\n"
	t += "- Employed %d, unemployed %d, average wage per hour %.2f\n" % [m["employed"], m["unemployed"], m["avg_wage"]]
	t += "- Job changes: %d, layoffs: %d, hires: %d, failed job searches: %d\n" % [int(w.totals.get("job_changes", 0)), int(w.totals.get("layoffs", 0)), int(w.totals.get("hires", 0)), int(w.totals.get("job_search_failed", 0))]
	for b in w.building_list:
		if b.job_cap > 0:
			t += "  - %s (%s): %d/%d staff, wage %.2f, cash %.0f\n" % [b.name, b.job_title, b.employees.size(), b.job_cap, b.wage_rate, b.cash]
	t += "\n## Economy\n"
	t += "- Average money %.1f (median %.1f, min %.1f, Gini %.2f), treasury %.0f\n" % [m["avg_money"], m["median_money"], m["min_money"], m["gini"], m["treasury"]]
	t += "- Market food price %.2f. Money injected by exports %.0f, drained by overhead/outside spending %.0f\n" % [m["market_price"], w.money_injected, w.money_drained]
	t += "- Money check: start %.0f + injected - drained = %.0f, actual %.0f\n\n" % [w.initial_money, w.initial_money + w.money_injected - w.money_drained, w.total_money()]
	t += "## Resources\n"
	t += "- Food: market %.0f, farm produce %.0f, cafe %.0f, in homes %.0f (total %.0f)\n" % [m["food_market"], m["food_farm"], m["food_cafe"], m["food_homes"], m["food_total"]]
	t += "- Stock-outs recorded: %d\n\n" % int(w.totals.get("stockouts", 0))
	t += "## Social life\n"
	t += "- Friendships (avg friendship >= 40): %d, rivalries (conflict >= 40): %d\n" % [m["friendships"], m["rivalries"]]
	t += "- Interactions: %d (positive %d, neutral %d, conflict %d)\n\n" % [int(w.totals.get("interactions", 0)), int(w.totals.get("interactions_positive", 0)), int(w.totals.get("interactions_neutral", 0)), int(w.totals.get("interactions_conflict", 0))]
	t += "## Citizens\n| Name | Type | Job | Money | Hunger | Friends | Alive |\n|---|---|---|---|---|---|---|\n"
	for c in w.citizen_list:
		t += "| %s | %s | %s | %.0f | %.0f | %d | %s |\n" % [c.name, c.tag, c.occupation, c.money, c.hunger, c.friend_count(), "yes" if c.alive else "no"]
	t += "\n## Major events\n"
	var shown := 0
	for e in w.eventlog.entries:
		var ty := str(e["type"])
		if ty == "world_event" or ty == "survival_event" or (ty == "economic_event" and str(e["action"]) in ["changed_job", "lost_job"]) or (ty == "social_event" and str(e["action"]) in ["first_friendship", "rivalry"]) or ty == "emergency_response":
			t += "- Day %d %s: %s %s (%s)\n" % [int(e["day"]), str(e["time"]), str(e.get("actor_name", "world")), str(e["action"]).replace("_", " "), str(e["reason"])]
			shown += 1
			if shown >= 60:
				t += "- ... (see the JSONL log for the full list)\n"
				break
	t += _crisis(w)
	return t


## Compares the days before, during and after each crisis (as recorded in daily snapshots).
static func _crisis(w: World) -> String:
	var starts: Array = []
	for e in w.eventlog.entries:
		if str(e["type"]) == "world_event" and str(e["action"]) == "event_started":
			starts.append(e)
	if starts.is_empty():
		return ""
	var t := "\n## Crisis analysis\n"
	for e in starts:
		var d0 := int(e["day"])
		var span := int(float(e["details"].get("days", 1)))
		var label := str(e["details"].get("label", e["reason"]))
		t += "\n**%s** started day %d, lasted %d day(s).\n\n" % [label, d0, span]
		t += "| Period | Employed | Avg money | Avg hunger | Food total | Friendships | Conflicts | Help given |\n|---|---|---|---|---|---|---|---|\n"
		t += _row("Before (3 days)", _window(w, maxi(1, d0 - 3), d0 - 1))
		t += _row("During", _window(w, d0, d0 + span - 1))
		t += _row("After (3 days)", _window(w, d0 + span, d0 + span + 2))
	t += "\n_Outcomes are whatever the agents did; nothing about the reaction is scripted._\n"
	return t
