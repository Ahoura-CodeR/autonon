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


## The report is read by the viewer (report panel, exported .md), so it is Persian. Names and labels go
## through Fa; every digit is converted once, at the end.
static func build(w: World) -> String:
	var m: Dictionary = metrics(w)
	var t: String = ""
	t += "# %s\n\n" % Fa.t("report_title")
	t += "بذر: %d | زمان شبیه‌سازی: روز %d، %s | شهروندان زنده: %d از %d\n\n" % [w.seed_value, w.day(), w.clock_string(), m["pop"], w.citizen_list.size()]
	t += "## جمعیت و بقا\n"
	t += "- زنده: %d، درگذشته: %d، گرسنهٔ فعلی (سیری زیر 15): %d\n" % [m["pop"], m["deaths_total"], m["starving"]]
	t += "- میانگین سیری %.1f، انرژی %.1f، معاشرت %.1f (عدد 100 یعنی کاملاً راضی)\n" % [m["avg_hunger"], m["avg_energy"], m["avg_social"]]
	t += "- بحران گرسنگی: %d، دزدی: %d (گیر افتاده: %d)، کمک به دوستان: %d\n\n" % [int(w.totals.get("hunger_crises", 0)), int(w.totals.get("thefts", 0)), int(w.totals.get("thefts_caught", 0)), int(w.totals.get("help", 0))]
	t += "## اشتغال\n"
	t += "- شاغل %d، بیکار %d، میانگین دستمزد ساعتی %.2f\n" % [m["employed"], m["unemployed"], m["avg_wage"]]
	t += "- تغییر شغل: %d، تعدیل نیرو: %d، استخدام: %d، جست‌وجوی ناموفق کار: %d\n" % [int(w.totals.get("job_changes", 0)), int(w.totals.get("layoffs", 0)), int(w.totals.get("hires", 0)), int(w.totals.get("job_search_failed", 0))]
	for b in w.building_list:
		if b.job_cap > 0:
			t += "  - %s (%s): %d از %d نیرو، دستمزد %.2f، موجودی نقدی %.0f\n" % [Fa.place(b.name), Fa.job(b.job_title), b.employees.size(), b.job_cap, b.wage_rate, b.cash]
	t += "\n## اقتصاد\n"
	t += "- میانگین پول %.1f (میانه %.1f، کمینه %.1f، ضریب جینی %.2f)، خزانهٔ شهر %.0f\n" % [m["avg_money"], m["median_money"], m["min_money"], m["gini"], m["treasury"]]
	t += "- قیمت غذا در بازار %.2f. پول واردشده از صادرات %.0f، پول خارج‌شده با هزینه‌های سربار و خرید از بیرون %.0f\n" % [m["market_price"], w.money_injected, w.money_drained]
	t += "- بررسی پول: شروع %.0f به‌اضافهٔ واردشده منهای خارج‌شده = %.0f، مقدار واقعی %.0f\n\n" % [w.initial_money, w.initial_money + w.money_injected - w.money_drained, w.total_money()]
	t += "## منابع\n"
	t += "- غذا: بازار %.0f، محصول مزرعه %.0f، کافه %.0f، داخل خانه‌ها %.0f (جمع %.0f)\n" % [m["food_market"], m["food_farm"], m["food_cafe"], m["food_homes"], m["food_total"]]
	t += "- موارد تمام‌شدن موجودی: %d\n\n" % int(w.totals.get("stockouts", 0))
	t += "## زندگی اجتماعی\n"
	t += "- دوستی‌ها (میانگین دوستی دست‌کم 40): %d، رقابت‌ها (میانگین درگیری دست‌کم 40): %d\n" % [m["friendships"], m["rivalries"]]
	t += "- تعامل‌ها: %d (مثبت %d، خنثی %d، درگیری %d)\n\n" % [int(w.totals.get("interactions", 0)), int(w.totals.get("interactions_positive", 0)), int(w.totals.get("interactions_neutral", 0)), int(w.totals.get("interactions_conflict", 0))]
	t += "## شهروندان\n| نام | تیپ | شغل | پول | سیری | دوستان | زنده |\n|---|---|---|---|---|---|---|\n"
	for c in w.citizen_list:
		t += "| %s | %s | %s | %.0f | %.0f | %d | %s |\n" % [Fa.person(c.name), Fa.tag(c.tag), Fa.job(c.occupation), c.money, c.hunger, c.friend_count(), "بله" if c.alive else "خیر"]
	t += "\n## رویدادهای مهم\n"
	var shown: int = 0
	for e in w.eventlog.entries:
		var ty: String = str(e["type"])
		if ty == "world_event" or ty == "survival_event" or (ty == "economic_event" and str(e["action"]) in ["changed_job", "lost_job"]) or (ty == "social_event" and str(e["action"]) in ["first_friendship", "rivalry"]) or ty == "emergency_response":
			t += "- روز %d، %s: %s\n" % [int(e["day"]), str(e["time"]), Fa.describe(e)]
			shown += 1
			if shown >= 60:
				t += "- ... (فهرست کامل در لاگ رویدادها است)\n"
				break
	t += _crisis(w)
	return Fa.digits(t)


## Compares the days before, during and after each crisis (as recorded in daily snapshots).
static func _crisis(w: World) -> String:
	var starts: Array = []
	for e in w.eventlog.entries:
		if str(e["type"]) == "world_event" and str(e["action"]) == "event_started":
			starts.append(e)
	if starts.is_empty():
		return ""
	var t: String = "\n## تحلیل بحران\n"
	for e in starts:
		var d0: int = int(e["day"])
		var span: int = int(float(e["details"].get("days", 1)))
		var label: String = Fa.event_label(str(e["details"].get("label", e["reason"])))
		t += "\n**%s** در روز %d شروع شد و %d روز طول کشید.\n\n" % [label, d0, span]
		t += "| دوره | شاغلان | میانگین پول | میانگین سیری | غذای کل | دوستی‌ها | درگیری‌ها | کمک‌ها |\n|---|---|---|---|---|---|---|---|\n"
		t += _row("پیش از بحران (۳ روز)", _window(w, maxi(1, d0 - 3), d0 - 1))
		t += _row("حین بحران", _window(w, d0, d0 + span - 1))
		t += _row("پس از بحران (۳ روز)", _window(w, d0 + span, d0 + span + 2))
	t += "\n_نتیجه هر چه بود کار خود عامل‌ها بود؛ هیچ واکنشی از پیش نوشته نشده است._\n"
	return t
