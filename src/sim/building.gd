class_name Building
extends RefCounted
## A location in the city. Pure simulation data: no nodes, no sprites.

var id: int = -1
var type: String = ""
var name: String = ""
var zone: Rect2i = Rect2i()
var solid_rect: Rect2i = Rect2i()      # blocks movement (empty = none)
var obstacles: Array = []              # extra blocked Rect2i (ponds, fountains)
var door: Vector2i = Vector2i.ZERO
var spots: Array = []                  # reachable standing tiles for outdoor activity
var capacity: int = 0                  # residents (houses)
var job_title: String = ""
var job_cap: int = 0
var shift_start: int = 0
var shift_end: int = 0
var base_wage: float = 0.0
var target_stock: float = 0.0
var overhead: float = 0.0

# Runtime state (saved).
var employees: Array = []
var residents: Array = []
var cash: float = 0.0
var stock: Dictionary = {}
var acc: Dictionary = {}               # fractional production accumulators
var wage_rate: float = 0.0
var revenue_today: float = 0.0
var wages_paid_today: float = 0.0
var lean_days: int = 0
var strike_until: int = 0          # tick the walkout ends; staff do not work before it
var stockout: bool = false
var wage_debt: float = 0.0             # owed to the town hall after a wage bridge
var present_workers: int = 0           # transient: recomputed every tick


static func _rect(a: Array) -> Rect2i:
	return Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))


static func from_config(index: int, d: Dictionary) -> Building:
	var b := Building.new()
	b.id = index
	b.type = str(d["type"])
	b.name = str(d.get("name", b.type.capitalize()))
	b.zone = _rect(d["zone"])
	if bool(d.get("solid", true)):
		b.solid_rect = b.zone
	elif d.has("solid_rect"):
		b.solid_rect = _rect(d["solid_rect"])
	for o in d.get("obstacles", []):
		b.obstacles.append(_rect(o))
	var dr: Array = d["door"]
	b.door = Vector2i(int(dr[0]), int(dr[1]))
	b.capacity = int(d.get("capacity", 0))
	b.job_title = str(d.get("job_title", ""))
	b.job_cap = int(d.get("job_cap", 0))
	if d.has("shift"):
		b.shift_start = int(d["shift"][0])
		b.shift_end = int(d["shift"][1])
		# Config mixes hours ([9,16]) and minutes ([540,1080]); readers only understand minutes.
		if b.shift_end <= 24:
			b.shift_start *= 60
			b.shift_end *= 60
	b.base_wage = float(d.get("wage", 0.0))
	b.wage_rate = b.base_wage
	b.target_stock = float(d.get("target_stock", 0.0))
	b.overhead = float(d.get("overhead", 0.0))
	b.cash = float(d.get("cash", 0.0))
	var st: Dictionary = d.get("stock", {})
	for k in st:
		b.stock[k] = float(st[k])
	return b


func is_solid_tile(p: Vector2i) -> bool:
	if solid_rect.has_point(p):
		return true
	for o in obstacles:
		if (o as Rect2i).has_point(p):
			return true
	return false


func stock_of(item: String) -> float:
	return float(stock.get(item, 0.0))


func add_stock(item: String, qty: float, cap: float = 150.0) -> void:
	stock[item] = minf(cap, stock_of(item) + qty)


func take_stock(item: String, qty: float) -> void:
	stock[item] = maxf(0.0, stock_of(item) - qty)


func vacancies() -> int:
	return job_cap - employees.size()


func in_shift(minute: int, slack: int = 0) -> bool:
	return job_cap > 0 and minute >= shift_start - slack and minute < shift_end


func strike_active(tick: int) -> bool:
	return tick < strike_until


func is_public_venue() -> bool:
	return type == "park" or type == "plaza"


func to_state() -> Dictionary:
	return {
		"id": id, "name": name,   # name lets a later config reorder still find this building
		"employees": employees.duplicate(), "residents": residents.duplicate(),
		"cash": cash, "stock": stock.duplicate(), "acc": acc.duplicate(), "wage_rate": wage_rate,
		"revenue_today": revenue_today, "wages_paid_today": wages_paid_today,
		"lean_days": lean_days, "stockout": stockout, "wage_debt": wage_debt, "strike_until": strike_until,
	}


func apply_state(d: Dictionary) -> void:
	employees = []
	for e in d.get("employees", []):
		employees.append(int(e))
	residents = []
	for r in d.get("residents", []):
		residents.append(int(r))
	cash = float(d.get("cash", 0.0))
	stock = {}
	var st: Dictionary = d.get("stock", {})
	for k in st:
		stock[k] = float(st[k])
	acc = {}
	var ac: Dictionary = d.get("acc", {})
	for k in ac:
		acc[k] = float(ac[k])
	wage_rate = float(d.get("wage_rate", base_wage))
	revenue_today = float(d.get("revenue_today", 0.0))
	wages_paid_today = float(d.get("wages_paid_today", 0.0))
	lean_days = int(d.get("lean_days", 0))
	strike_until = int(d.get("strike_until", 0))
	stockout = bool(d.get("stockout", false))
	wage_debt = float(d.get("wage_debt", 0.0))
