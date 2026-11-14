extends SceneTree
## Run: Godot --headless --path . -s res://tests/test_wage_bridge.gd

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", label])

func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.000001

func fixture() -> World:
	var w := World.new()
	w.cfg = World.load_config()
	w.cfg["economy"]["city_upkeep"] = 0.0
	var hall := Building.new()
	hall.id = 0
	hall.type = "townhall"
	hall.cash = 100.0
	var shop := Building.new()
	shop.id = 1
	shop.type = "workshop"
	shop.cash = 4.0
	w.buildings = {0: hall, 1: shop}
	w.building_list = [hall, shop]
	var c := Citizen.new()
	c.id = 0
	c.job = 1
	c.money = 10.0
	c.stats["owed"] = 10.0
	w.citizens = {0: c}
	w.citizen_list = [c]
	return w

func _init() -> void:
	if "--probe" in OS.get_cmdline_user_args():
		probe()
		return
	var w := fixture()
	var hall: Building = w.buildings[0]
	var shop: Building = w.buildings[1]
	var c: Citizen = w.citizens[0]
	var before := w.total_money()
	Economy.settle_wages(w, c)
	check(near(c.money, 20.0) and near(hall.cash, 94.0) and near(shop.cash, 0.0) and near(shop.wage_debt, 6.0) and near(w.total_money(), before), "bridge transfers wage and records debt without minting money")
	check(near(float(c.stats.get("earned_today", 0.0)), 10.0) and near(shop.wages_paid_today, 10.0), "bridged wages count as earned and paid")
	var state := shop.to_state()
	var restored := Building.new()
	restored.apply_state(state)
	check(near(restored.wage_debt, 6.0), "debt survives building save/load")
	state.erase("wage_debt")
	restored.apply_state(state)
	check(near(restored.wage_debt, 0.0), "old saves default to zero debt")
	shop.cash = 2.0
	Economy.daily_business(w)
	check(near(shop.wage_debt, 4.0) and near(shop.cash, 0.0) and near(hall.cash, 96.0), "partial repayment transfers only available cash")
	shop.cash = 4.0
	Economy.daily_business(w)
	check(near(shop.wage_debt, 0.0) and near(hall.cash, 100.0), "remaining debt is fully repaid")
	shop.wage_debt = 0.005
	shop.cash = 0.0
	Economy.daily_business(w)
	check(near(shop.wage_debt, 0.005), "unpaid fractional debt is not forgiven")
	w = fixture()
	hall = w.buildings[0]
	shop = w.buildings[1]
	shop.type = "school"
	shop.job_cap = 1
	shop.wage_rate = 2.0
	shop.base_wage = 2.0
	shop.employees = [0]
	shop.cash = 0.0
	shop.wage_debt = 30.0
	shop.lean_days = 2
	before = w.total_money()
	Economy.service_grants(w)
	Economy.daily_business(w)
	check(near(shop.cash, 16.0) and near(shop.wage_debt, 30.0) and shop.employees.size() == 1 and near(w.total_money(), before), "debt repayment preserves funded wages and prevents a layoff")
	w = fixture()
	hall = w.buildings[0]
	shop = w.buildings[1]
	c = w.citizens[0]
	hall.cash = 2.0
	Economy.settle_wages(w, c)
	check(near(c.money, 14.0) and near(hall.cash, 2.0) and near(shop.wage_debt, 0.0) and int(w.totals.get("unpaid_wages", 0)) == 1, "insufficient treasury records unpaid wages without debt")
	w = fixture()
	hall = w.buildings[0]
	c = w.citizens[0]
	c.job = hall.id
	hall.cash = 4.0
	Economy.settle_wages(w, c)
	check(near(hall.wage_debt, 0.0) and int(w.totals.get("unpaid_wages", 0)) == 1, "town hall cannot borrow from itself")
	w = fixture()
	shop = w.buildings[1]
	c = w.citizens[0]
	shop.cash = 9.8
	Economy.settle_wages(w, c)
	check(near(c.money, 20.0) and near(shop.wage_debt, 0.2), "small shortfall is bridged when funds exist")
	for balance in [30.0, 7.0]:
		w = fixture()
		c = w.citizens[0]
		c.money = balance
		var spouse := Citizen.new()
		spouse.id = 1
		spouse.spouse = c.id
		c.spouse = spouse.id
		c.relation(spouse.id)["fr"] = 50.0
		spouse.relation(c.id)["fr"] = 50.0
		w.citizens[1] = spouse
		w.citizen_list.append(spouse)
		w.rng.seed = 0
		before = w.total_money()
		for i in 1000:
			Society._family(w)
			if c.kids > 0:
				break
		var spent := minf(balance, 20.0)
		check(c.kids == 1 and near(c.money, balance - spent) and near(w.money_drained, spent) and near(w.total_money() + w.money_drained, before), "birth books actual expense (balance %.0f)" % balance)
	w = fixture()
	shop = w.buildings[1]
	before = w.total_money()
	WorldEvents._burn(w, {})
	check(near(shop.cash, 2.0) and near(w.money_drained, 2.0) and near(w.total_money() + w.money_drained, before), "fire books destroyed cash")
	var full := World.new_game(7)
	var full_shop: Building = full.first_of_type("workshop")
	full_shop.wage_debt = 12.75
	var loaded := World.from_dict(full.to_dict(), full.cfg)
	check(near(loaded.buildings[full_shop.id].wage_debt, 12.75), "world save/load preserves debt")
	w = fixture()
	shop = w.buildings[1]
	c = w.citizens[0]
	w.building_list.erase(w.buildings[0])
	before = w.total_money()
	Economy.settle_wages(w, c)
	check(near(c.money, 14.0) and near(shop.wage_debt, 0.0) and int(w.totals.get("unpaid_wages", 0)) == 1 and near(w.total_money(), before), "missing treasury leaves wage unpaid without creating money")
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func probe() -> void:
	for seed_value in [7, 1337]:
		var w := World.new_game(seed_value)
		w.cfg["sim"]["random_events"] = false
		w.run_ticks(World.TICKS_PER_DAY * 14)
		var m := Report.metrics(w)
		var debt := 0.0
		for b in w.building_list:
			debt += b.wage_debt
		var drift := w.total_money() - (w.initial_money + w.money_injected - w.money_drained)
		print("seed %d | emp %d/%d unpaid %d births %d migrants %d | treasury %.0f | debt %.1f | drift %.4f | avg$ %.0f | starving %d | deaths %d" % [seed_value, m["employed"], m["pop"], int(w.totals.get("unpaid_wages", 0)), int(w.totals.get("births", 0)), int(w.totals.get("migrants", 0)), w.first_of_type("townhall").cash, debt, drift, m["avg_money"], m["starving"], int(w.totals.get("deaths", 0))])
	quit()
