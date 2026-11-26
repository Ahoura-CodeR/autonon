class_name Economy
extends RefCounted
## Prices, trade, wages, employment and daily business accounting.


static func scarcity(b: Building, item: String) -> float:
	if b.target_stock <= 0.0:
		return 0.0
	return clampf(1.0 - b.stock_of(item) / b.target_stock, 0.0, 1.0)


static func sale_item(b: Building) -> String:
	match b.type:
		"market":
			return "food"
		"cafe":
			return "meal"
	return "produce"


## Retail price a citizen pays at a market (food) or farm stand (produce).
static func unit_price(w: World, b: Building) -> float:
	if b.type == "market":
		return w.ec("market_price") * (1.0 + w.ec("price_scarcity") * scarcity(b, "food")) * w.mod("retail_price")
	return w.ec("farm_direct_price") * (1.0 + w.ec("price_scarcity") * scarcity(b, "produce")) * w.mod("retail_price")


static func wholesale_price(w: World, farm: Building) -> float:
	return w.ec("farm_wholesale") * (1.0 + w.ec("price_scarcity") * scarcity(farm, "produce"))


static func meal_price(w: World) -> float:
	return w.ec("meal_price") * w.mod("retail_price")


## Moves money and stock for a retail sale. Caller handles what the buyer does with the goods.
static func sell(w: World, seller: Building, buyer: Citizen, item: String, qty: int, unit: float) -> void:
	if qty <= 0:
		return
	var total := unit * float(qty)
	buyer.money -= total
	var tax := total * Society.tax(w)
	seller.cash += total - tax
	var hall := w.first_of_type("townhall")
	if hall != null:
		hall.cash += tax
	seller.take_stock(item, float(qty))
	seller.revenue_today += total
	buyer.stats["spent_today"] = float(buyer.stats.get("spent_today", 0.0)) + total
	w.count("sales", qty)


static func settle_wages(w: World, c: Citizen) -> void:
	var owed := float(c.stats.get("owed", 0.0))
	c.stats["owed"] = 0.0
	if owed < 0.01 or c.job < 0:
		return
	var b: Building = w.buildings[c.job]
	var pay := minf(owed, b.cash)
	b.cash -= pay
	c.money += pay
	b.wages_paid_today += pay
	c.stats["earned_today"] = float(c.stats.get("earned_today", 0.0)) + pay
	var shortfall := owed - pay
	if shortfall > 0.0:
		var hall := w.first_of_type("townhall")
		if hall != null and hall != b and hall.cash >= shortfall:
			hall.cash -= shortfall
			c.money += shortfall
			b.wage_debt += shortfall
			b.wages_paid_today += shortfall
			c.stats["earned_today"] = float(c.stats.get("earned_today", 0.0)) + shortfall
			c.add_memory(w.tick, "paid_on_credit", -1, b.id, -0.4, 0.4, w.mem_cap())
			return
	if shortfall > 0.5:
		w.count("unpaid_wages")
		c.add_memory(w.tick, "unpaid", -1, b.id, -0.8, 0.8, w.mem_cap())
		if int(c.stats.get("unpaid_logged_day", -1)) != w.day():
			c.stats["unpaid_logged_day"] = w.day()
			w.log_event("financial_event", c.id, "wages_unpaid", "employer_out_of_cash", {"employer": b.name, "owed": snappedf(shortfall, 0.1)}, "warn")


# ---------------------------------------------------------------- employment
## Cash a building needs before it can pass `can_hire()` for its next worker. One place, because
## the lock loan below funds exactly this threshold: if the two disagree, the loan never unlocks.
static func hire_threshold(b: Building) -> float:
	var bill := b.wage_rate * 8.0 * float(b.employees.size() + 1)
	# A shop with stock but no staff can never sell, so it can never afford staff again:
	# let it hire down to its last coins and pay whatever it can from sales.
	if b.employees.is_empty() and b.stock_of(sale_item(b)) >= 1.0:
		return bill * 0.4
	return bill * 1.2


static func can_hire(w: World, b: Building) -> bool:
	if b.vacancies() <= 0:
		return false
	return b.cash >= hire_threshold(b)


static func offer_value(w: World, c: Citizen, b: Building) -> float:
	var v := b.wage_rate * 8.0
	var friends_there := 0
	for eid in b.employees:
		var r: Dictionary = c.peek(int(eid))
		if r.is_empty():
			continue
		if float(r["fr"]) >= 35.0:
			friends_there += 1
		elif float(r["cf"]) >= 30.0:
			friends_there -= 1
	v *= 1.0 + 0.05 * float(friends_there)
	v *= 1.0 - 0.6 * clampf(c.memory_weight("unpaid", b.id) + c.memory_weight("fired", b.id), 0.0, 1.0)
	v *= 1.0 - minf(0.25, Vector2(c.pos).distance_to(Vector2(b.door)) / 200.0)
	return v


static func hire(w: World, c: Citizen, b: Building, reason: String, quiet: bool = false) -> void:
	c.job = b.id
	c.occupation = b.job_title
	c.stats["job_since"] = w.tick
	b.employees.append(c.id)
	c.add_memory(w.tick, "hired", -1, b.id, 0.6, 0.5, w.mem_cap())
	w.count("hires")
	if not quiet:
		w.log_event("economic_event", c.id, "hired", reason, {"job": b.job_title, "employer": b.name, "wage_per_hour": snappedf(b.wage_rate, 0.01)})


static func leave_job(w: World, c: Citizen, reason: String, fired: bool, quiet: bool = false) -> void:
	if c.job < 0:
		return
	var ty := str(c.act.get("type", ""))
	if ty == "work" or ty == "restock":
		Actions.cancel(c, w)
	var b: Building = w.buildings[c.job]
	b.employees.erase(c.id)
	var old_title := c.occupation
	c.job = -1
	c.occupation = "unemployed"
	c.job_cooldown = w.tick + 60
	c.switch_urge = 0.0
	if fired:
		c.add_memory(w.tick, "fired", -1, b.id, -0.8, 0.9, w.mem_cap())
		w.count("layoffs")
	if not quiet:
		w.log_event("economic_event", c.id, "lost_job" if fired else "quit_job", reason, {"job": old_title, "employer": b.name}, "warn" if fired else "info")


static func change_job(w: World, c: Citizen, nb: Building, reason: String) -> void:
	var old: Building = w.buildings[c.job]
	var old_title := c.occupation
	var old_wage := old.wage_rate
	leave_job(w, c, reason, false, true)
	hire(w, c, nb, reason, true)
	w.count("job_changes")
	w.log_event("economic_event", c.id, "changed_job", reason, {
		"old_job": old_title, "new_job": nb.job_title, "old_employer": old.name, "new_employer": nb.name,
		"old_wage": snappedf(old_wage, 0.01), "new_wage": snappedf(nb.wage_rate, 0.01)})


## Civil service keeps its staff. A city that fires its police and its judge can never film an arrest
## or a trial again: crimes keep being logged and nobody ever answers them.
const CIVIL_SERVICE := ["police", "court", "prison"]


static func is_civil_service(b: Building) -> bool:
	return b != null and b.type in CIVIL_SERVICE


static func layoff_one(w: World, b: Building, reason: String) -> void:
	if b.employees.is_empty():
		return
	if is_civil_service(b):
		return
	var victim: Citizen = null
	for eid in b.employees:
		var e: Citizen = w.citizens[int(eid)]
		if victim == null or float(e.stats.get("job_since", 0)) > float(victim.stats.get("job_since", 0)):
			victim = e
	leave_job(w, victim, reason, true)


# ---------------------------------------------------------------- stock watching
static func check_stock(w: World) -> void:
	for b in w.building_list:
		var item := ""
		match b.type:
			"market":
				item = "food"
			"farm":
				item = "produce"
			"cafe":
				item = "meal"
		if item == "":
			continue
		var s: float = b.stock_of(item)
		if s < 1.0 and not b.stockout:
			b.stockout = true
			w.count("stockouts")
			w.log_event("resource_shortage", -1, "stock_depleted", item, {"building": b.name, "item": item}, "warn")
		elif s >= 8.0 and b.stockout:
			b.stockout = false
			w.log_event("resource_shortage", -1, "stock_restored", item, {"building": b.name, "item": item, "stock": snappedf(s, 0.1)})


# ---------------------------------------------------------------- scheduled flows
static func exports(w: World) -> void:
	var mult := w.mod("export_price")
	# Every producer exports its own surplus, not just the first one: a bigger city has several
	# workshops and farms, and money only enters the city through exports.
	for shop in w.buildings_of_type("workshop"):
		var units := minf(shop.stock_of("goods"), w.ec("export_goods_cap"))
		if units >= 1.0:
			var income := units * w.ec("export_goods_price") * mult
			shop.take_stock("goods", units)
			shop.cash += income
			shop.revenue_today += income
			w.money_injected += income
			w.count("exports", int(units))
	for farm in w.buildings_of_type("farm"):
		var surplus := minf(maxf(0.0, farm.stock_of("produce") - w.ec("farm_reserve")), w.ec("export_produce_cap"))
		if surplus >= 1.0:
			var income2 := surplus * w.ec("export_produce_price") * mult
			farm.take_stock("produce", surplus)
			farm.cash += income2
			farm.revenue_today += income2
			w.money_injected += income2
			w.count("exports", int(surplus))


const PUBLIC_SERVICE := ["school", "library", "hospital", "court", "prison", "gym", "cinema", "bank", "police"]


## The town hall funds the civic services, otherwise teaching and nursing go broke and quit.
## The grant is what the staff actually costs, so it scales with wages instead of being a
## fixed 6 per slot (which left every public employer permanently short and empty).
## A service with no staff still gets one worker's day: it has no revenue of its own, so skipping
## it (the old `employees.is_empty()` guard) locked it out of the budget and out of the job market
## for good — measured as 10 permanently empty slots and 719 failed job searches in 30 days.
## A short treasury pays everyone the same share instead of draining the buildings that come first.
static func service_grants(w: World) -> void:
	var hall := w.first_of_type("townhall")
	if hall == null:
		return
	var need: Array = []
	var total := 0.0
	for b in w.building_list:
		if not (b.type in PUBLIC_SERVICE):
			continue
		if b.employees.is_empty() and b.cash >= hire_threshold(b):
			continue    # it can already pay its first worker; don't hand it money it does not need
		var grant := b.wage_rate * 8.0 * float(maxi(1, b.employees.size()))
		need.append({"b": b, "g": grant})
		total += grant
	if total < 0.01:
		return
	var share := minf(1.0, hall.cash / total)
	for n in need:
		var b: Building = n["b"]
		var grant := float(n["g"]) * share
		hall.cash -= grant
		b.cash += grant
		w.count("service_grants")


static func public_works(w: World) -> void:
	var hall := w.first_of_type("townhall")
	var shop := w.first_of_type("workshop")
	if hall == null or shop == null:
		return
	var units := minf(shop.stock_of("goods"), w.ec("public_goods_units"))
	var budget := minf(hall.cash * w.ec("public_works_share"), w.ec("public_works_cap"))
	var cost := minf(budget, units * w.ec("export_goods_price") * 1.2)
	if cost < 1.0:
		return
	hall.cash -= cost
	shop.cash += cost
	shop.revenue_today += cost
	shop.take_stock("goods", cost / (w.ec("export_goods_price") * 1.2))


## Anti-deadlock for shops: a producer/seller with no staff and no cash can neither hire nor buy
## stock, so it stays shut for good. The town hall tops it up to the exact cash `can_hire()` asks
## for, as a wage_debt that is repaid out of later profit (see daily_business). It may take several
## days of this while the debt stays under twice that threshold; after that it is on its own. The
## loan is a transfer, never new money, only issued while the hall can spare it, and logged, so a
## city whose treasury is also empty still locks up for real. Set economy.lock_loan_share to 0 to
## switch it off.
static func unlock_stalled(w: World) -> void:
	var share := w.ec("lock_loan_share")
	var hall := w.first_of_type("townhall")
	if share <= 0.0 or hall == null:
		return
	for b in w.building_list:
		if b == hall or b.job_cap <= 0 or not (b.type in ["market", "cafe", "farm", "workshop"]):
			continue
		if not b.employees.is_empty() or b.strike_active(w.tick):
			continue
		# Lend up to the exact threshold `can_hire()` tests, otherwise the shop reaches a smaller
		# number, still cannot hire, and the help is wasted. Repeated days are allowed while the
		# debt stays under twice that threshold — the old `wage_debt > 0` gate made the loan
		# one-shot, and a shop that took it once and never sold could never be lent to again
		# (measured: 1 loan in 30 days, 2 dead markets). Past the cap the shop is on its own.
		var need := hire_threshold(b)
		# Cap on three worker-days of the shop's NOMINAL payroll (`base_wage`, straight from config).
		# It must not follow a wage cut or a change in stock: both shrink the cap below the debt the
		# shop already owes and lock it out for good (measured: 2 markets stuck at cash 0 with a
		# standing debt for 30 days).
		if b.cash >= need or b.wage_debt >= maxf(b.base_wage, b.wage_rate) * 8.0 * 3.0:
			continue
		var loan := minf(need - b.cash, b.wage_rate * 8.0 * share)
		if loan < 1.0:
			continue
		if hall.cash < loan + w.ec("lock_loan_hall_reserve"):
			continue
		hall.cash -= loan
		b.cash += loan
		b.wage_debt += loan
		w.count("lock_loans")
		w.log_event("economic_event", -1, "lock_loan", "business_deadlock", {"employer": b.name, "amount": snappedf(loan, 0.1)}, "warn")


static func daily_business(w: World) -> void:
	var wmin := w.ec("wage_floor")
	var wmax := w.ec("wage_cap")
	var hall := w.first_of_type("townhall")
	for b in w.building_list:
		# Repay only cash above the next day's payroll and operating costs.
		# A shop with no staff still has a payroll ahead of it: the worker it must hire, at the
		# price `hire_threshold` quotes (1.2 worker-days when its shelves are empty). Using the
		# one-worker-day figure let the hall take the loan back before the shop could hire, and
		# the shop then never reached the higher threshold (measured: 2 markets stuck at cash 0).
		# Otherwise a newly funded service can immediately lose its wage grant.
		if b != hall and b.wage_debt > 0.0 and hall != null:
			var hold := b.wage_rate * 8.0 * float(b.employees.size())
			if b.employees.is_empty():
				hold = hire_threshold(b)
			var reserve := b.overhead + hold
			var repay := minf(b.wage_debt, maxf(0.0, b.cash - reserve))
			b.cash -= repay
			hall.cash += repay
			b.wage_debt -= repay
			if b.wage_debt <= 0.0:
				w.log_event("economic_event", -1, "wage_debt_repaid", "recovery", {"employer": b.name, "amount": snappedf(repay, 0.1)}, "info")
		if b.overhead > 0.0:
			var o := minf(b.cash, b.overhead)
			b.cash -= o
			w.money_drained += o
		if b.type == "townhall":
			var up := minf(b.cash, w.ec("city_upkeep"))
			b.cash -= up
			w.money_drained += up
		if b.job_cap > 0 and b.type != "townhall":
			var bill: float = b.wage_rate * 8.0 * float(maxi(1, b.employees.size()))
			if b.cash > bill * 5.0:
				var raised := minf(b.base_wage * wmax, b.wage_rate * 1.03)
				if raised > b.wage_rate + 0.001:
					w.log_event("economic_event", -1, "wage_raised", "healthy_cash", {"employer": b.name, "wage": snappedf(raised, 0.01)})
				b.wage_rate = raised
				b.lean_days = 0
			elif b.cash < bill * 1.5:
				b.wage_rate = maxf(b.base_wage * wmin, b.wage_rate * 0.95)
				b.lean_days += 1
				if b.lean_days == 1:
					w.log_event("economic_event", -1, "wage_cut", "low_cash", {"employer": b.name, "wage": snappedf(b.wage_rate, 0.01), "cash": snappedf(b.cash, 0.1)}, "warn")
			else:
				b.lean_days = maxi(0, b.lean_days - 1)
			if b.lean_days >= 3 and b.cash < bill and b.employees.size() > 0:
				layoff_one(w, b, "business_distress")
				b.lean_days = 1
		b.revenue_today = 0.0
		b.wages_paid_today = 0.0


static func daily_citizens(w: World) -> void:
	var hall := w.first_of_type("townhall")
	var rent := w.ec("rent_per_day")
	var cap := w.ec("comfort_buffer")
	for c in w.citizen_list:
		if not c.alive:
			continue
		# Rent (unpaid part accumulates as arrears).
		var due: float = rent + c.arrears
		var pay := minf(c.money, due)
		c.money -= pay
		if hall != null:
			hall.cash += pay
		c.arrears = due - pay
		if c.arrears > rent * 1.5 and int(c.stats.get("arrears_logged_day", -1)) < w.day() - 3:
			c.stats["arrears_logged_day"] = w.day()
			w.log_event("financial_event", c.id, "rent_arrears", "low_income", {"arrears": snappedf(c.arrears, 0.1), "money": snappedf(c.money, 0.1)}, "warn")
		# Discretionary spending outside the city (savings leak, depends on temperament).
		if c.money > cap:
			var rate := clampf(w.ec("discretionary_rate") * (1.3 - c.t("greed")) * (0.7 + 0.6 * c.t("curiosity")), 0.0, 0.3)
			var spend: float = (c.money - cap) * rate
			c.money -= spend
			w.money_drained += spend
		# Money trouble episodes.
		if c.money < 10.0 and not bool(c.stats.get("broke", false)):
			c.stats["broke"] = true
			w.count("broke_episodes")
			w.log_event("financial_event", c.id, "low_funds", "unemployed" if c.job < 0 else "expenses_exceed_income", {"money": snappedf(c.money, 0.1), "occupation": c.occupation}, "warn")
		elif c.money > 40.0 and bool(c.stats.get("broke", false)):
			c.stats["broke"] = false
		# Roll daily stats.
		c.stats["earned_yesterday"] = float(c.stats.get("earned_today", 0.0))
		c.stats["earned_today"] = 0.0
		c.stats["spent_today"] = 0.0
		if c.job < 0:
			c.stats["days_unemployed"] = int(c.stats.get("days_unemployed", 0)) + 1
		else:
			c.stats["days_unemployed"] = 0
		c.decay_memories(0.93)
