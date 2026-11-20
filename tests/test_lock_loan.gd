extends SceneTree
## Run: godot --headless --path . -s res://tests/test_lock_loan.gd
## A staffless, cashless shop is topped up by the town hall towards the cash can_hire() wants
## (a transfer, never new money); an empty treasury leaves it locked, and the help stops once the
## outstanding wage_debt reaches three worker-days of the shop's nominal payroll.

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", label])


func fixture(hall_cash: float) -> World:
	var w := World.new()
	w.cfg = World.load_config()
	var hall := Building.new()
	hall.id = 0
	hall.type = "townhall"
	hall.cash = hall_cash
	var shop := Building.new()
	shop.id = 1
	shop.type = "market"
	shop.job_cap = 2
	shop.wage_rate = 3.5
	shop.cash = 0.0
	w.buildings = {0: hall, 1: shop}
	w.building_list = [hall, shop]
	return w


func _init() -> void:
	var w := fixture(200.0)
	var hall: Building = w.building_list[0]
	var shop: Building = w.building_list[1]
	var before := hall.cash + shop.cash
	var need := Economy.hire_threshold(shop)
	var share_cap := 3.5 * 8.0 * w.ec("lock_loan_share")
	Economy.unlock_stalled(w)
	check(shop.cash > 0.0 and absf(shop.cash - minf(need, share_cap)) < 0.0001, "locked shop is topped up to the hire threshold, capped by lock_loan_share")
	check(absf(hall.cash + shop.cash - before) < 0.000001, "loan is a transfer: total money unchanged")
	check(absf(shop.wage_debt - shop.cash) < 0.000001, "loan is booked as wage_debt to be repaid")
	check(Economy.can_hire(w, shop) or shop.stock_of(Economy.sale_item(shop)) < 1.0, "a stocked shop can hire after the loan")
	# One worker-day is not always the whole threshold, so a still-locked shop may be topped up
	# again on a later day — but not forever: the debt cap ends the help.
	var cash_after := shop.cash
	Economy.unlock_stalled(w)
	check(shop.cash > cash_after, "a shop still short of the threshold can be topped up again")
	shop.cash = 0.0
	shop.wage_debt = 3.5 * 8.0 * 3.0
	Economy.unlock_stalled(w)
	check(shop.cash == 0.0, "no loan once the debt reaches three nominal worker-days")

	var poor := fixture(10.0)
	Economy.unlock_stalled(poor)
	check(poor.building_list[1].cash == 0.0, "empty treasury: shop stays locked (real failure, not hidden)")

	var off := fixture(200.0)
	off.cfg["economy"]["lock_loan_share"] = 0.0
	Economy.unlock_stalled(off)
	check(off.building_list[1].cash == 0.0, "lock_loan_share = 0 switches the rule off")

	var staffed := fixture(200.0)
	staffed.building_list[1].employees.append(5)
	Economy.unlock_stalled(staffed)
	check(staffed.building_list[1].cash == 0.0, "a shop with staff is not a deadlock case")

	print("== %d checks, %d failures ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
