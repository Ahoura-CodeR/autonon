class_name Stations
extends RefCounted
## Interior stations: where in a building a citizen stands, sits or lies for each kind of activity, so a viewer
## can read the scene (barista behind the counter, students at desks, patients in beds, partners facing each other
## across a table). Positions are fractions of the building's inner size, measured from its centre; the furniture
## in CityView._furnish is laid out on the same fractions.
##
## A slot is [fx, fz, yaw, pose, y_extra]. yaw 0 faces +z (towards the camera side / front door), PI faces -z,
## +PI/2 faces +x, -PI/2 faces -x. pose "" keeps the activity's own pose, "sit" / "sleep" override it.

static var _cache: Dictionary = {}

const KIND_OF_TYPE := {
	"house": "home", "market": "market", "cafe": "cafe", "workshop": "workshop", "townhall": "hall", "police": "hall",
	"school": "classroom", "library": "library", "gym": "gym", "hospital": "hospital", "bank": "bank",
	"court": "court", "prison": "prison", "cinema": "cinema", "farm": "barn",
}


static func kind_for_type(btype: String) -> String:
	return str(KIND_OF_TYPE.get(btype, "home"))


static func _s(fx: float, fz: float, yaw: float = 0.0, pose: String = "", y: float = 0.0) -> Array:
	return [fx, fz, yaw, pose, y]


## Two facing seats per table: west seat looks east, east seat looks west.
static func _pairs(tables: Array, gap: float) -> Array:
	var out: Array = []
	for t in tables:
		out.append([_s(float(t[0]) - gap, float(t[1]), PI * 0.5, "sit", 0.05), _s(float(t[0]) + gap, float(t[1]), -PI * 0.5, "sit", 0.05)])
	return out


## Same, but the table centres are kept in the layout so the view can draw a table between the two
## chairs. Without it a café placed two people facing each other with nothing in between.
static func _pair_table(d: Dictionary, tables: Array, gap: float) -> void:
	d["pair"] = _pairs(tables, gap)
	d["tables"] = tables


static func _flat(pairs: Array) -> Array:
	var out: Array = []
	for p in pairs:
		out.append(p[0])
		out.append(p[1])
	return out


static func layout(kind: String) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var d: Dictionary = {}
	match kind:
		"home":
			d["bed"] = [_s(-0.24, -0.22, 0.0, "sleep", 0.38)]
			_pair_table(d, [[0.22, 0.2]], 0.22)
			d["stand"] = [_s(-0.2, 0.12, 0.0), _s(0.12, -0.14, PI), _s(0.4, -0.12, PI)]
		"cafe":
			d["work"] = [_s(-0.25, -0.42, 0.0, "work"), _s(0.25, -0.42, 0.0, "work")]
			_pair_table(d, [[-0.2, -0.1], [0.2, -0.1], [-0.2, 0.1], [0.2, 0.1]], 0.15)
			# Chairs where the diners actually sit, so the seats are drawn instead of floating.
			var cafe_chairs: Array = []
			for pr in d["pair"]:
				for seat in (pr as Array):
					var sp2: Array = seat
					cafe_chairs.append([sp2[0], sp2[1]])
			d["chairs"] = cafe_chairs
			d["customer"] = [_s(0.0, -0.14, PI), _s(0.38, -0.17, PI), _s(-0.38, -0.17, PI)]
			d["exercise"] = [_s(0.0, 0.0), _s(0.0, 0.2), _s(0.0, -0.1)]
			d["stand"] = [_s(0.0, 0.3, PI), _s(-0.38, 0.3, 0.0), _s(0.38, 0.3, 0.0)]
		"market":
			d["work"] = [_s(-0.22, -0.4, 0.0, "work"), _s(0.22, -0.4, 0.0, "work")]
			d["customer"] = [_s(-0.25, -0.1, PI), _s(0.0, -0.1, PI), _s(0.25, -0.1, PI)]
			d["stand"] = [_s(-0.25, 0.3, PI), _s(0.0, 0.32, PI), _s(0.25, 0.3, PI)]
		"workshop":
			d["work"] = [_s(-0.35, 0.03, 0.0, "work"), _s(-0.1, 0.03, 0.0, "work"), _s(0.12, 0.03, 0.0, "work")]
			d["customer"] = [_s(0.0, 0.38, PI), _s(-0.3, 0.38, PI)]
			d["stand"] = [_s(0.3, -0.3, PI), _s(0.0, -0.3, PI)]
		"hall":
			d["work"] = [_s(-0.12, -0.28, 0.0, "sit", 0.05), _s(0.12, -0.28, 0.0, "sit", 0.05)]
			d["customer"] = [_s(-0.2, 0.06, PI), _s(0.0, 0.06, PI), _s(0.2, 0.06, PI)]
			d["seat"] = [_s(-0.2, 0.24, PI, "sit", 0.0), _s(0.0, 0.24, PI, "sit", 0.0), _s(0.2, 0.24, PI, "sit", 0.0)]
			d["stand"] = [_s(-0.35, 0.1, PI), _s(0.35, 0.1, PI)]
			d["chairs"] = [[-0.12, -0.28], [0.12, -0.28]]
		"classroom":
			var seats: Array = []
			for row_z in [0.25, -0.01]:
				for col_x in [-0.26, 0.0, 0.26]:
					seats.append(_s(col_x, row_z, PI, "sit", 0.05))
			d["study"] = seats
			d["seat"] = seats
			d["work"] = [_s(0.0, -0.34, 0.0), _s(-0.3, -0.34, 0.0)]
			d["stand"] = [_s(-0.4, 0.35, PI), _s(0.4, 0.35, PI)]
			var ch: Array = []
			for s in seats:
				ch.append([s[0], s[1]])
			d["chairs"] = ch
		"library":
			var readers: Array = [_s(-0.25, -0.16, PI, "sit", 0.05), _s(0.25, -0.16, PI, "sit", 0.05), _s(-0.25, 0.12, PI, "sit", 0.05), _s(0.25, 0.12, PI, "sit", 0.05)]
			d["study"] = readers
			d["seat"] = readers
			d["work"] = [_s(0.0, 0.43, PI, "sit", 0.05)]
			d["stand"] = [_s(-0.4, 0.38, 0.0), _s(0.4, 0.38, 0.0)]
			d["chairs"] = [[-0.25, -0.16], [0.25, -0.16], [-0.25, 0.12], [0.25, 0.12], [0.0, 0.43]]
		"gym":
			d["exercise"] = [_s(-0.2, 0.3, 0.0), _s(0.0, 0.3, 0.0), _s(0.2, 0.3, 0.0), _s(-0.36, -0.1, 0.0), _s(0.36, -0.1, 0.0), _s(0.0, -0.3, 0.0)]
			d["work"] = [_s(0.0, -0.12, 0.0, "work")]
			d["stand"] = [_s(-0.4, 0.38, PI), _s(0.4, 0.38, PI)]
		"hospital":
			d["bed"] = [_s(-0.26, 0.0, 0.0, "sleep", 0.33), _s(0.0, 0.0, 0.0, "sleep", 0.33), _s(0.26, 0.0, 0.0, "sleep", 0.33)]
			d["work"] = [_s(-0.13, -0.3, 0.0, "work"), _s(0.13, -0.3, 0.0, "work"), _s(0.38, -0.25, 0.0, "work")]
			d["seat"] = [_s(-0.3, 0.34, PI, "sit", 0.05), _s(0.0, 0.34, PI, "sit", 0.05), _s(0.3, 0.34, PI, "sit", 0.05)]
			d["stand"] = [_s(-0.4, 0.2, PI), _s(0.4, 0.2, PI)]
			d["chairs"] = [[-0.3, 0.34], [0.0, 0.34], [0.3, 0.34]]
		"bank":
			d["work"] = [_s(-0.22, -0.25, 0.0, "work"), _s(0.22, -0.25, 0.0, "work")]
			d["customer"] = [_s(-0.22, 0.06, PI), _s(0.0, 0.06, PI), _s(0.22, 0.06, PI)]
			d["stand"] = [_s(-0.35, 0.28, PI), _s(0.35, 0.28, PI)]
		"court":
			var gallery: Array = []
			for row_z in [0.1, 0.3]:
				for col_x in [-0.2, 0.0, 0.2]:
					gallery.append(_s(col_x, row_z, PI, "sit", 0.0))
			d["seat"] = gallery
			d["work"] = [_s(0.0, -0.33, 0.0, "sit", 0.1), _s(-0.3, -0.3, 0.0, "work")]
			d["customer"] = [_s(0.0, -0.04, PI), _s(-0.2, -0.04, PI), _s(0.2, -0.04, PI)]
			d["stand"] = [_s(0.0, -0.04, PI), _s(-0.2, -0.04, PI), _s(0.2, -0.04, PI)]
		"prison":
			d["bed"] = [_s(0.0, -0.2, 0.0, "sleep", 0.3)]
			d["seat"] = [_s(-0.2, 0.1, 0.0, "sit", 0.0), _s(0.15, 0.2, 0.0, "sit", 0.0)]
			d["stand"] = [_s(-0.2, 0.15, PI), _s(0.1, 0.25, PI)]
			d["work"] = [_s(0.44, -0.1, -PI * 0.5, "work"), _s(0.44, 0.2, -PI * 0.5, "work")]
		"cinema":
			var rows: Array = []
			for row_z in [0.03, 0.18]:
				for col_x in [-0.26, 0.0, 0.26]:
					rows.append(_s(col_x, row_z, PI, "sit", 0.05))
			d["seat"] = rows
			d["pair"] = [[rows[0], rows[1]], [rows[3], rows[4]], [rows[2], rows[5]]]
			d["work"] = [_s(0.38, -0.3, 0.0, "work")]
			d["stand"] = [_s(-0.38, 0.35, PI), _s(0.38, 0.35, PI)]
		"barn":
			d["work"] = [_s(-0.3, -0.05, 0.0, "work"), _s(0.0, -0.05, 0.0, "work"), _s(0.3, -0.05, 0.0, "work")]
			d["stand"] = [_s(0.0, 0.35, PI)]
	if not d.has("stand"):
		d["stand"] = [_s(0.0, 0.1, PI)]
	if d.has("pair") and not d.has("seat"):
		d["seat"] = _flat(d["pair"])
	if d.has("seat") and not d.has("pair") and (d["seat"] as Array).size() >= 2:
		var sp: Array = []
		var seats2: Array = d["seat"]
		for i in range(0, seats2.size() - 1, 2):
			sp.append([seats2[i], seats2[i + 1]])
		d["pair"] = sp
	_cache[kind] = d
	return d


## Falls back along a chain until the kind has that role, so no activity is ever left without a spot.
static func resolve(kind: String, role: String) -> String:
	var d: Dictionary = layout(kind)
	var chain: Array
	match role:
		"pair": chain = ["pair", "seat", "customer", "stand"]
		"seat": chain = ["seat", "stand"]
		"study": chain = ["study", "seat", "stand"]
		"bed": chain = ["bed", "seat", "stand"]
		"customer": chain = ["customer", "stand"]
		"work": chain = ["work", "stand"]
		"exercise": chain = ["exercise", "stand"]
		_: chain = ["stand"]
	for r in chain:
		if d.has(r) and not (d[r] as Array).is_empty():
			return str(r)
	return "stand"


static func chairs(kind: String) -> Array:
	return layout(kind).get("chairs", [])


## Centre of every two-seat table, so the view can put a table under the two facing chairs.
static func tables(kind: String) -> Array:
	return layout(kind).get("tables", [])
