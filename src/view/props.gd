class_name Props
extends RefCounted
## Hand props: one is built when an action calls for it, attached to `Rig.hand`, and freed the
## moment the action changes, so no prop outlives the citizen holding it (tests/test_props.gd).
## Self-contained on purpose: its own meshes and material cache, so a prop can be built and counted
## in a headless test with no view, no camera and no city.

## Kinds with a mesh of their own; anything else the catalogue names falls back to a plain cube
## rather than disappearing. Keep in sync with `_build()` — the test checks them against the
## catalogue's `prop` values.
const KINDS := ["cup", "glass", "plate", "pan", "popcorn", "basket", "book", "clipboard", "paper",
	"laptop", "cards", "money", "bag", "gift", "flower", "ring", "pill", "dumbbell", "ball", "hose",
	"wheel", "hammer", "tool", "baton", "broom", "match", "spray", "cuffs", "box"]

static var _mats: Dictionary = {}
static var _outline_mat: StandardMaterial3D


static func _mat(hex: String) -> StandardMaterial3D:
	if not _mats.has(hex):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.roughness = 0.82
		m.next_pass = _outline()
		_mats[hex] = m
	return _mats[hex]


## Same inverted-hull outline the bodies use, so props do not look pasted on.
static func _outline() -> StandardMaterial3D:
	if _outline_mat == null:
		_outline_mat = StandardMaterial3D.new()
		_outline_mat.albedo_color = Color(0.07, 0.06, 0.08)
		_outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_outline_mat.cull_mode = BaseMaterial3D.CULL_FRONT
		_outline_mat.grow = true
		_outline_mat.grow_amount = 0.012
	return _outline_mat


static func _mesh(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, mat: Material) -> void:
	var n := MeshInstance3D.new(); n.mesh = mesh; n.material_override = mat; n.position = pos; parent.add_child(n)


static func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var m := BoxMesh.new(); m.size = size
	_mesh(parent, m, pos, mat)


static func _cyl(parent: Node3D, pos: Vector3, r_top: float, r_bot: float, height: float, mat: Material) -> void:
	var m := CylinderMesh.new(); m.top_radius = r_top; m.bottom_radius = r_bot; m.height = height; m.radial_segments = 10
	_mesh(parent, m, pos, mat)


static func _sphere(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> void:
	var m := SphereMesh.new(); m.radius = radius; m.height = height; m.radial_segments = 8; m.rings = 4
	_mesh(parent, m, pos, mat)


## Which prop the current action calls for, "" when empty-handed.
static func kind_for(w: World, c: Citizen) -> String:
	if str(c.act.get("phase", "")) != "do":
		return ""
	match str(c.act.get("type", "")):
		"activity":
			return str(Activities.get_def(str(c.act.get("aid", ""))).get("prop", ""))
		"work":
			var b: Building = w.buildings.get(int(c.act.get("building", -1)))
			if b != null:
				return str(Activities.for_job(w, b.type).get("prop", ""))
		"eat":
			return "plate"
		"buy_food":
			return "bag"
		"restock":
			return "basket"
	return ""


## The prop itself. Tagged `prop` so a leak can be counted from any ancestor.
static func build(kind: String) -> Node3D:
	var n := Node3D.new()
	n.name = "Prop"
	var wood := _mat("#a9793f")
	var pale := _mat("#f0e6d2")
	var metal := _mat("#9aa2a0")
	match kind:
		"cup", "glass":
			_cyl(n, Vector3.ZERO, 0.055, 0.05, 0.11, pale)
		"plate":
			_cyl(n, Vector3.ZERO, 0.11, 0.11, 0.02, pale)
		"pan":
			_cyl(n, Vector3.ZERO, 0.12, 0.12, 0.05, metal)
			_box(n, Vector3(0.17, 0.02, 0), Vector3(0.16, 0.02, 0.03), wood)
		"popcorn":
			_cyl(n, Vector3.ZERO, 0.07, 0.05, 0.12, _mat("#f2e2b0"))
		"basket":
			_box(n, Vector3.ZERO, Vector3(0.16, 0.09, 0.12), wood)
		"book", "clipboard", "paper":
			_box(n, Vector3.ZERO, Vector3(0.14, 0.02, 0.18), _mat("#d8e4ea"))
		"laptop":
			_box(n, Vector3.ZERO, Vector3(0.18, 0.02, 0.13), metal)
			_box(n, Vector3(0, 0.07, -0.06), Vector3(0.18, 0.12, 0.02), metal)
		"cards":
			_box(n, Vector3.ZERO, Vector3(0.09, 0.03, 0.06), pale)
		"money":
			_box(n, Vector3.ZERO, Vector3(0.10, 0.03, 0.05), _mat("#cbb35a"))
		"bag":
			_box(n, Vector3.ZERO, Vector3(0.14, 0.16, 0.10), _mat("#b98e5e"))
		"gift":
			_box(n, Vector3.ZERO, Vector3(0.14, 0.12, 0.14), _mat("#d9736a"))
			_box(n, Vector3.ZERO, Vector3(0.15, 0.03, 0.03), pale)
		"flower":
			_cyl(n, Vector3.ZERO, 0.008, 0.008, 0.18, _mat("#5f8a5c"))
			_sphere(n, Vector3(0, 0.10, 0), 0.045, 0.05, _mat("#ff9dc4"))
		"ring":
			_cyl(n, Vector3.ZERO, 0.03, 0.03, 0.012, _mat("#e8d27a"))
		"pill":
			_sphere(n, Vector3.ZERO, 0.03, 0.05, pale)
		"dumbbell":
			_box(n, Vector3.ZERO, Vector3(0.16, 0.02, 0.02), metal)
			for sx in [-1.0, 1.0]:
				_sphere(n, Vector3(float(sx) * 0.08, 0, 0), 0.045, 0.06, _mat("#4a4f52"))
		"ball":
			_sphere(n, Vector3.ZERO, 0.07, 0.14, _mat("#e0b04a"))
		"hose":
			_cyl(n, Vector3.ZERO, 0.03, 0.03, 0.16, _mat("#8f5f4a"))
		"wheel":
			_cyl(n, Vector3.ZERO, 0.13, 0.13, 0.03, _mat("#3f4247"))
		"box":
			# the cardboard box of someone clearing their desk
			_box(n, Vector3.ZERO, Vector3(0.28, 0.20, 0.20), _mat("#c19a6b"))
			_box(n, Vector3(0, 0.11, 0), Vector3(0.29, 0.02, 0.03), pale)
		"hammer", "tool", "baton", "broom", "match", "spray", "cuffs":
			_box(n, Vector3.ZERO, Vector3(0.03, 0.22, 0.03), wood if kind == "broom" else metal)
			if kind == "broom":
				_box(n, Vector3(0, -0.13, 0), Vector3(0.10, 0.06, 0.03), _mat("#c9a86a"))
			elif kind == "match":
				_sphere(n, Vector3(0, 0.12, 0), 0.02, 0.03, _mat("#e0653f"))
		_:
			_box(n, Vector3.ZERO, Vector3(0.08, 0.08, 0.08), pale)
	n.set_meta("prop", kind)
	return n


## How many prop nodes hang off `root`. Nodes already queued for deletion are not counted: they are
## on their way out, and a leak check must not be fooled by them lingering until the frame ends.
static func count(root: Node) -> int:
	if root == null:
		return 0
	var n := 0
	for ch in root.get_children():
		if ch.is_queued_for_deletion():
			continue
		if ch.has_meta("prop"):
			n += 1
		n += count(ch)
	return n
