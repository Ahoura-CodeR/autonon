class_name CityActors3D
extends Node3D
## Citizen characters and their floating labels. Presentation only: reads Citizen, never writes it.
## Each character is a small procedural rig (hips, torso, head, arms, legs) posed by state.
## Drop res://assets/models/citizen.glb in the project and it replaces the procedural body.

const MODEL_PATH := "res://assets/models/citizen.glb"
const MODELS_JSON := "res://data/models.json"
const LABEL_TEXT := Color("#eef4ec")
const LABEL_SELECTED := Color("#8fe3ff")
const CITIZEN_SCALE := 1.45          # chibi proportions at this scale read from the default camera height
const IMPORTANT_STATUS := ["in love", "angry", "fighting", "stealing", "starving", "sick"]
## The sim never records who a date or a kiss is with (act.target is -1 for every activity), so the view
## pairs the people doing one itself: see _pair_mates().
const PAIR_AIDS := ["date", "confess_love", "kiss"]
const PAIR_DATES_AT_TABLE := true     # seat a paired date at the two sides of one table; false keeps the old stand slots
## Poses that own the lateral channels (whole-rig roll, sideways and forward shift, leg spread, arm abduction).
## _pose() eases those channels home for every other pose so nothing leaks from one pose into the next.
const LATERAL_POSES := ["walk", "eat", "work", "sit", "sneak_grab", "pickpocket_react", "lean_love", "kiss"]

## Procedural character skeleton. Limb pivots sit at the joint so rotation.x swings the limb.
class Rig extends Node3D:
	var torso: MeshInstance3D
	var head: Node3D
	var arm_l: Node3D
	var arm_r: Node3D
	var leg_l: Node3D
	var leg_r: Node3D
	var hand: Node3D          # anchor for the prop this citizen is using
	var prop: Node3D
	var prop_kind := ""
	var has_model := false
	var mouth: MeshInstance3D
	var brow_l: MeshInstance3D
	var brow_r: MeshInstance3D
	var face_key := ""
	var eyes: Array = []
	var disguise: Node3D       # hat + mask, shown while committing a crime
	var blink_at := 0.0        # when the next blink starts
	var blink_until := 0.0     # how long the eyes stay shut
	var gap := -1.0            # distance to the date/kiss partner this frame (m); -1 when there is none
	var reaction_age := 0.0    # seconds since a pickpocket victim first flinched (view only)
	var action_age := -1.0      # seconds since a view-only pickpocket sequence began

var view: CityView
var world: World
var selected_id := -1
var selected_building := -1
var hover_id := -1
var show_names := true
var _nodes: Dictionary = {}
var _models: Dictionary = {}
var _rigs: Dictionary = {}
var _fx_state: Dictionary = {}
var _time := 0.0
var _knock_prev: Dictionary = {}
var _pickpocket_react_since: Dictionary = {} # victim id -> view time when the flinch began
var _pickpocket_stage_since: Dictionary = {} # thief id -> view time when the staged sequence began
var _pickpocket_stage_victim: Dictionary = {} # thief id -> paired victim id for this view-only sequence
var _stn: Dictionary = {}          # citizen id -> {pos, yaw, pose}: where they stand inside a building right now
var _mates: Dictionary = {}        # citizen id -> id of the date/kiss partner the view paired them with
var _bubble_tex: Dictionary = {}
var _materials: Dictionary = {}


func setup(v: CityView,w: World) -> void:
	view=v; world=w
	_nodes.clear()
	_rigs.clear()
	_models = _load_models()
	for c in world.citizen_list:
		if c.alive: _make_citizen(c)


## data/models.json is optional: no file, no entry or no .glb all fall back to procedural.
func _load_models() -> Dictionary:
	if not FileAccess.file_exists(MODELS_JSON):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MODELS_JSON))
	return raw as Dictionary if typeof(raw) == TYPE_DICTIONARY else {}


func _model_for(kind: String, key: String) -> String:
	var group: Variant = _models.get(kind)
	if typeof(group) != TYPE_DICTIONARY:
		return ""
	var p := str((group as Dictionary).get(key, ""))
	return p if p != "" and ResourceLoader.exists(p) else ""

func _material(hex: String) -> StandardMaterial3D:
	if not _materials.has(hex):
		var m:=StandardMaterial3D.new(); m.albedo_color=Color(hex); m.roughness=0.82; m.next_pass=_outline(); _materials[hex]=m
	return _materials[hex]

var _outline_mat: StandardMaterial3D

## Inverted-hull outline: a dark front-culled shell grown a little, shared by every body material.
func _outline() -> StandardMaterial3D:
	if _outline_mat == null:
		_outline_mat = StandardMaterial3D.new()
		_outline_mat.albedo_color = Color(0.07, 0.06, 0.08)
		_outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_outline_mat.cull_mode = BaseMaterial3D.CULL_FRONT
		_outline_mat.grow = true
		_outline_mat.grow_amount = 0.012
	return _outline_mat

func _mesh(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var n:=MeshInstance3D.new(); n.mesh=mesh; n.material_override=mat; n.position=pos; parent.add_child(n); return n

func _capsule(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var m:=CapsuleMesh.new(); m.radius=radius; m.height=height; m.radial_segments=8; m.rings=4
	return _mesh(parent, m, pos, mat)

func _sphere(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var m:=SphereMesh.new(); m.radius=radius; m.height=height; m.radial_segments=8; m.rings=4
	return _mesh(parent, m, pos, mat)

func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m:=BoxMesh.new(); m.size=size
	return _mesh(parent, m, pos, mat)

## World-space labels (~0.45 world units tall, so ~13px at 1080p from a 30-unit camera).
func _label(text: String, y: float, size: int, pixel: float, color: Color) -> Label3D:
	var l := Label3D.new()
	l.language = "fa"
	l.text = text
	l.font_size = size
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# Keep world-space text occluded by roofs/walls. Disabling depth testing made labels
	# appear detached from citizens and visibly float through opaque building layers.
	l.no_depth_test = false
	l.shaded = false
	l.outline_size = 9
	l.outline_modulate = Color(0.03, 0.06, 0.07, 0.95)
	l.modulate = color
	l.position = Vector3(0, y, 0)
	var f := UiTheme.font(false)
	if f != null:
		l.font = f
	return l

## Status bubble: a rounded speech bubble with a small flat emblem, drawn once per status into a
## texture and shown as a billboard. Emblems are drawn from primitives because the UI font has no symbols.
const BUBBLE_N := 128
const BUBBLE_K := 128.0 / 96.0

func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, col)


func _disc(img: Image, cx: float, cy: float, r: float, col: Color) -> void:
	var k := BUBBLE_K
	var rr := r * k
	for y in range(int(cy * k - rr) - 1, int(cy * k + rr) + 2):
		for x in range(int(cx * k - rr) - 1, int(cx * k + rr) + 2):
			if Vector2(float(x) + 0.5 - cx * k, float(y) + 0.5 - cy * k).length() <= rr:
				_px(img, x, y, col)


func _ring(img: Image, cx: float, cy: float, r_out: float, r_in: float, col: Color, lower_half_only := false) -> void:
	var k := BUBBLE_K
	for y in range(int((cy - r_out) * k) - 1, int((cy + r_out) * k) + 2):
		for x in range(int((cx - r_out) * k) - 1, int((cx + r_out) * k) + 2):
			var d := Vector2(float(x) + 0.5 - cx * k, float(y) + 0.5 - cy * k).length()
			if d <= r_out * k and d >= r_in * k and (not lower_half_only or float(y) + 0.5 >= cy * k):
				_px(img, x, y, col)


func _rect(img: Image, x0: float, y0: float, x1: float, y1: float, col: Color) -> void:
	var k := BUBBLE_K
	for y in range(int(y0 * k), int(y1 * k) + 1):
		for x in range(int(x0 * k), int(x1 * k) + 1):
			_px(img, x, y, col)


func _poly(img: Image, pts: Array, col: Color) -> void:
	var scaled := PackedVector2Array()
	var lo := Vector2(9999, 9999)
	var hi := Vector2(-9999, -9999)
	for q in pts:
		var v: Vector2 = (q as Vector2) * BUBBLE_K
		scaled.append(v)
		lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
		hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
	for y in range(int(lo.y) - 1, int(hi.y) + 2):
		for x in range(int(lo.x) - 1, int(hi.x) + 2):
			if Geometry2D.is_point_in_polygon(Vector2(float(x) + 0.5, float(y) + 0.5), scaled):
				_px(img, x, y, col)


func _seg(img: Image, a: Vector2, b: Vector2, thick: float, col: Color) -> void:
	var k := BUBBLE_K
	var pa := a * k
	var pb := b * k
	var t := thick * k * 0.5
	var lo := Vector2(minf(pa.x, pb.x) - t - 1.0, minf(pa.y, pb.y) - t - 1.0)
	var hi := Vector2(maxf(pa.x, pb.x) + t + 1.0, maxf(pa.y, pb.y) + t + 1.0)
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			var q := Vector2(float(x) + 0.5, float(y) + 0.5)
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, pa, pb)) <= t:
				_px(img, x, y, col)


func _bubble_texture(status: String) -> Texture2D:
	if _bubble_tex.has(status):
		return _bubble_tex[status]
	var img := Image.create(BUBBLE_N, BUBBLE_N, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := Color("#2e3b38")
	var paper := Color("#fffaf0")
	_disc(img, 48, 44, 41, ink)
	_poly(img, [Vector2(35, 72), Vector2(61, 72), Vector2(48, 94)], ink)
	_disc(img, 48, 44, 36, paper)
	_poly(img, [Vector2(40, 70), Vector2(56, 70), Vector2(48, 87)], paper)
	var cx := 48.0
	var cy := 44.0
	match status:
		"in love":
			var pink := Color("#ff5f93")
			_disc(img, 38, 38, 13, pink)
			_disc(img, 58, 38, 13, pink)
			_poly(img, [Vector2(26, 42), Vector2(70, 42), Vector2(48, 71)], pink)
			_disc(img, 34, 34, 3.5, Color("#ffd0e0"))
		"angry", "fighting":
			var red := Color("#e5483b")
			var pts: Array = []
			for i in 16:
				var ang := float(i) * TAU / 16.0 - PI / 2.0
				var rad := 29.0 if i % 2 == 0 else 13.0
				pts.append(Vector2(cx + cos(ang) * rad, cy + sin(ang) * rad))
			_poly(img, pts, red)
			_rect(img, 45, 32, 51, 48, paper)
			_disc(img, 48, 55, 3.6, paper)
		"stealing":
			var dark := Color("#26262e")
			_disc(img, 34, 44, 11, dark)
			_disc(img, 62, 44, 11, dark)
			_rect(img, 34, 33, 62, 55, dark)
			_disc(img, 38, 43, 5, paper)
			_disc(img, 58, 43, 5, paper)
			_disc(img, 38, 43, 2.2, dark)
			_disc(img, 58, 43, 2.2, dark)
		"paid":
			_disc(img, cx, cy, 26, Color("#d99a1a"))
			_disc(img, cx, cy, 21, Color("#f5c342"))
			_rect(img, 45, 32, 51, 56, Color("#d99a1a"))
		"shopping":
			_ring(img, cx, 38, 11, 7, Color("#8a5b30"))
			_rect(img, 32, 40, 64, 70, Color("#c98f56"))
			_rect(img, 32, 40, 64, 46, Color("#b07a45"))
		"talking", "hanging out":
			var green := Color("#37b58f")
			_rect(img, 26, 28, 70, 56, green)
			_disc(img, 26, 42, 14, green)
			_disc(img, 70, 42, 14, green)
			_poly(img, [Vector2(36, 56), Vector2(50, 56), Vector2(34, 68)], green)
			for dx in [-12.0, 0.0, 12.0]:
				_disc(img, cx + float(dx), 42, 3.8, paper)
		"helping", "sick":
			var cc := Color("#37b56a") if status == "helping" else Color("#e5483b")
			_rect(img, 41, 24, 55, 66, cc)
			_rect(img, 27, 38, 69, 52, cc)
		"eating":
			_disc(img, cx, cy, 27, Color("#e89a3c"))
			_disc(img, cx, cy, 19, Color("#ffe2ab"))
			_disc(img, 41, 40, 6, Color("#d9573a"))
			_disc(img, 55, 48, 5, Color("#6fb35a"))
		"drinking":
			_ring(img, 66, 48, 10, 5, Color("#8a5b30"))
			_rect(img, 30, 32, 62, 66, Color("#8a5b30"))
			_rect(img, 33, 35, 59, 42, Color("#5b3a1e"))
			_disc(img, 40, 26, 4, Color("#b9c4c0"))
			_disc(img, 52, 23, 4, Color("#b9c4c0"))
		"reading":
			_rect(img, 24, 32, 47, 66, Color("#3b6fd8"))
			_rect(img, 49, 32, 72, 66, Color("#5b8ff0"))
			for yy in [40.0, 48.0, 56.0]:
				_rect(img, 29, float(yy), 42, float(yy) + 2, paper)
				_rect(img, 54, float(yy), 67, float(yy) + 2, paper)
		"exercise":
			var steel := Color("#3a3f44")
			_rect(img, 28, 42, 68, 48, Color("#8a9296"))
			_rect(img, 22, 30, 32, 60, steel)
			_rect(img, 64, 30, 74, 60, steel)
			_rect(img, 32, 35, 38, 55, Color("#e5483b"))
			_rect(img, 58, 35, 64, 55, Color("#e5483b"))
		"movie":
			_poly(img, [Vector2(30, 40), Vector2(66, 40), Vector2(61, 70), Vector2(35, 70)], Color("#e5483b"))
			_rect(img, 40, 42, 45, 68, paper)
			_rect(img, 52, 42, 57, 68, paper)
			for dx in [-12.0, 0.0, 12.0]:
				_disc(img, cx + float(dx), 36, 8, Color("#ffeeb0"))
		"working":
			_ring(img, cx, 36, 10, 6, Color("#2c4f9e"))
			_rect(img, 26, 38, 70, 68, Color("#3b6fd8"))
			_rect(img, 26, 50, 70, 52, Color("#2c4f9e"))
			_rect(img, 44, 47, 52, 55, Color("#f5c342"))
		"sleeping", "tired":
			var vio := Color("#7a6bd8")
			_seg(img, Vector2(32, 30), Vector2(54, 30), 6, vio)
			_seg(img, Vector2(54, 30), Vector2(32, 54), 6, vio)
			_seg(img, Vector2(32, 54), Vector2(54, 54), 6, vio)
			_seg(img, Vector2(58, 52), Vector2(70, 52), 4, vio)
			_seg(img, Vector2(70, 52), Vector2(58, 64), 4, vio)
			_seg(img, Vector2(58, 64), Vector2(70, 64), 4, vio)
		"harvesting":
			_disc(img, cx, 50, 22, Color("#5cb85c"))
			_seg(img, Vector2(48, 28), Vector2(48, 70), 3, Color("#2f7a3a"))
		"job hunting":
			_ring(img, 43, 41, 19, 12, Color("#3b6fd8"))
			_seg(img, Vector2(57, 55), Vector2(72, 70), 8, Color("#3b6fd8"))
		"delivering":
			_rect(img, 27, 32, 69, 68, Color("#c98f56"))
			_rect(img, 43, 32, 53, 68, Color("#e8d2a8"))
		"starving":
			var red2 := Color("#e5483b")
			_rect(img, 43, 24, 53, 56, red2)
			_disc(img, cx, 65, 6, red2)
		"lonely":
			var blue := Color("#8aa0c8")
			_disc(img, 36, 50, 12, blue)
			_disc(img, 52, 42, 16, blue)
			_disc(img, 64, 52, 11, blue)
			_rect(img, 36, 50, 64, 62, blue)
		"happy":
			_disc(img, cx, cy, 27, Color("#ffd24a"))
			_disc(img, 40, 38, 3.5, ink)
			_disc(img, 56, 38, 3.5, ink)
			_ring(img, cx, 46, 13, 9, ink, true)
		_:
			for dx in [-14.0, 0.0, 14.0]:
				_disc(img, cx + float(dx), cy, 5, Color("#9aa5a1"))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_bubble_tex[status] = tex
	return tex


func _icon_parts(n: Node3D, status: String, _col: Color) -> void:
	var sp := Sprite3D.new()
	sp.texture = _bubble_texture(status)
	sp.pixel_size = 0.0078
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.shaded = false
	# Status bubbles belong to the character's render layer, not the HUD. Let building
	# geometry occlude them until the building cutaway reveals the interior.
	sp.no_depth_test = false
	sp.double_sided = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sp.render_priority = 10
	sp.position = Vector3(0, 0.45, 0)
	n.add_child(sp)


## Body, head, arms and legs as separate meshes on joint pivots. Swap with a .glb when one exists.
func _make_citizen_visual(c: Citizen) -> Rig:
	var rig := Rig.new()
	rig.name = "Rig"
	var model_path := _model_for("citizen", "default")
	if model_path != "":
		var packed := load(model_path) as PackedScene
		if packed != null:
			var loaded_model := packed.instantiate() as Node3D
			if loaded_model != null:
				rig.add_child(loaded_model)
				rig.has_model = true
				return rig
	var look:=c.look
	var shirt:=str(look.get("shirt","#568b83")); var pants:=str(look.get("pants","#394b59"))
	var skin:=str(look.get("skin","#d8aa88")); var hair:=str(look.get("hair","#49372f"))
	# a uniform reads at city zoom: the job decides the shirt, so a crowd is legible by colour
	var uni := _uniform(c)
	if uni != "":
		shirt = uni
	# gender and age are derived from the id so the simulation (and its seeded RNG) is untouched
	var female: bool = Style.hash2(c.id, 5) < 0.5
	if c.age >= 55: hair = "#c9c9c9"
	var shirt_mat:=_material(shirt); var pants_mat:=_material(pants)
	var skin_mat:=_material(skin); var hair_mat:=_material(hair); var eye:=_material("#24282b")
	# chibi proportions: short legs, round body, a head nearly as big as the torso
	var shoe := _material("#3b3b40")
	for side in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(0.07 * side, 0.30, 0.0)
		rig.add_child(hip)
		_capsule(hip, Vector3(0, -0.12, 0), 0.066, 0.26, pants_mat)
		_box(hip, Vector3(0, -0.27, 0.04), Vector3(0.14, 0.07, 0.21), shoe)
		if side < 0.0: rig.leg_l = hip
		else: rig.leg_r = hip
	_box(rig, Vector3(0, 0.32, 0), Vector3(0.28, 0.12, 0.20), pants_mat)
	rig.torso = _capsule(rig, Vector3(0, 0.46, 0), 0.15, 0.34, shirt_mat)
	for side in [-1.0, 1.0]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(0.20 * side, 0.56, 0.0)
		rig.add_child(shoulder)
		_capsule(shoulder, Vector3(0, -0.10, 0), 0.052, 0.22, shirt_mat)
		_sphere(shoulder, Vector3(0, -0.215, 0), 0.058, 0.115, skin_mat)
		if side < 0.0: rig.arm_l = shoulder
		else:
			rig.arm_r = shoulder
			var anchor := Node3D.new()
			anchor.position = Vector3(0, -0.26, 0.07)
			shoulder.add_child(anchor)
			rig.hand = anchor
	var head := Node3D.new()
	head.position = Vector3(0, 0.66, 0)
	rig.add_child(head)
	rig.head = head
	_sphere(head, Vector3(0, 0.13, 0), 0.150, 0.32, skin_mat)
	var hs: float = Style.hash2(c.id, 17)
	_sphere(head, Vector3(0, 0.22, -0.01), 0.158, 0.15, hair_mat)
	if female:
		rig.torso.scale = Vector3(0.9, 1.0, 0.92)
		if hs < 0.34:        # long hair
			_capsule(head, Vector3(0, 0.04, -0.10), 0.105, 0.34, hair_mat)
		elif hs < 0.67:      # bun + fringe
			_sphere(head, Vector3(0, 0.37, -0.02), 0.07, 0.14, hair_mat)
			_box(head, Vector3(0, 0.235, 0.085), Vector3(0.25, 0.05, 0.07), hair_mat)
		else:                # ponytail with a bright tie
			_capsule(head, Vector3(0, 0.12, -0.17), 0.045, 0.26, hair_mat)
			_sphere(head, Vector3(0, 0.25, -0.15), 0.04, 0.08, _material("#e86a8b"))
			_box(head, Vector3(0, 0.235, 0.085), Vector3(0.25, 0.05, 0.07), hair_mat)
	else:
		if c.age < 55:
			rig.torso.scale = Vector3(1.08, 1.0, 1.0)
		if hs < 0.4:         # side fringe
			_box(head, Vector3(0.03, 0.238, 0.08), Vector3(0.22, 0.045, 0.07), hair_mat)
		elif hs < 0.75:      # tuft on top
			_cylp(head, 0.0, 0.05, 0.12, hair_mat).position = Vector3(0, 0.37, 0.0)
		else:                # sideburns
			for sx in [-1.0, 1.0]:
				_box(head, Vector3(0.13 * float(sx), 0.10, 0.03), Vector3(0.03, 0.12, 0.08), hair_mat)
	var white := _material("#f9f9f6")
	var spark := _material("#ffffff")
	var blush := _material("#f2a29a")
	for sx in [-1.0, 1.0]:
		_sphere(head, Vector3(0.058 * float(sx), 0.145, 0.115), 0.040, 0.075, white)
		var pupil := _sphere(head, Vector3(0.058 * float(sx), 0.145, 0.150), 0.026, 0.05, eye)
		rig.eyes.append(pupil)
		_sphere(head, Vector3(0.058 * float(sx) + 0.008, 0.158, 0.172), 0.009, 0.012, spark)
		_sphere(head, Vector3(0.098 * float(sx), 0.085, 0.118), 0.026, 0.02, blush)
	rig.brow_l = _box(head, Vector3(-0.058, 0.205, 0.138), Vector3(0.05, 0.010, 0.01), hair_mat)
	rig.brow_r = _box(head, Vector3(0.058, 0.205, 0.138), Vector3(0.05, 0.010, 0.01), hair_mat)
	rig.mouth = _sphere(head, Vector3(0, 0.07, 0.14), 0.02, 0.03, _material("#7a3b3b"))
	# hat + mask: only visible while the citizen is committing a crime, so a thief reads as a thief
	var disguise := Node3D.new()
	head.add_child(disguise)
	var dark := _material("#26262e")
	_cylp(disguise, 0.085, 0.10, 0.13, dark).position = Vector3(0, 0.345, 0)
	_cylp(disguise, 0.20, 0.20, 0.018, dark).position = Vector3(0, 0.285, 0)
	_box(disguise, Vector3(0, 0.145, 0.13), Vector3(0.27, 0.075, 0.05), _material("#1a1a1f"))
	disguise.visible = false
	rig.disguise = disguise
	head.scale = Vector3.ONE * 1.7
	var s := (0.92 + 0.20 * Style.hash2(c.id, 11)) * CITIZEN_SCALE
	if c.age < 13:
		s *= 0.58
		head.scale = Vector3.ONE * 2.05
	elif c.age < 18:
		s *= 0.80
		head.scale = Vector3.ONE * 1.85
	rig.scale = Vector3(s, s, s)
	return rig


## Job colour table: the first keyword that appears in the occupation wins, else the personal shirt.
const UNIFORMS := {
	"teacher": "#4361ee", "doctor": "#e8eef2", "nurse": "#dfe9ee", "clerk": "#4361ee",
	"manager": "#2b3a55", "bank": "#243b6b", "mayor": "#8b1e3f", "guard": "#33415c",
	"farmer": "#7d8a4a", "farm": "#7d8a4a", "cook": "#e9e3d5", "baker": "#e9e3d5",
	"builder": "#c98a3f", "miner": "#6b5b45", "mechanic": "#4a5568", "vendor": "#c4703f",
	"artist": "#9b5de5", "musician": "#9b5de5", "unemployed": "#8d99ae",
}


func _uniform(c: Citizen) -> String:
	var occ := c.occupation.to_lower()
	for key in UNIFORMS:
		if occ.find(str(key)) >= 0:
			return str(UNIFORMS[key])
	return ""

func _make_citizen(c: Citizen) -> void:
	var body:=Node3D.new(); body.name="Citizen_%d_%s" % [c.id,c.name]; add_child(body)
	var rig := _make_citizen_visual(c)
	body.add_child(rig)
	_rigs[c.id] = rig
	var marker:=MeshInstance3D.new(); var ring:=CylinderMesh.new(); ring.top_radius=0.46; ring.bottom_radius=0.46; ring.height=0.018; marker.mesh=ring; marker.material_override=_material("#42c9e7"); marker.position.y=0.025; marker.visible=false; body.add_child(marker)
	var beam:=MeshInstance3D.new(); var col_mesh:=CylinderMesh.new(); col_mesh.top_radius=0.03; col_mesh.bottom_radius=0.16; col_mesh.height=1.2; beam.mesh=col_mesh
	var beam_mat:=StandardMaterial3D.new(); beam_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.albedo_color=Color(0.35,0.85,1.0,0.35); beam_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA; beam_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	beam.material_override=beam_mat; beam.position.y=1.35; beam.visible=false; body.add_child(beam)
	# fake AO: a soft dark disc grounds the character even without SSAO
	var blob := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.40; disc.bottom_radius = 0.40; disc.height = 0.01
	blob.mesh = disc
	var blob_mat := StandardMaterial3D.new()
	blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob_mat.albedo_color = Color(0.06, 0.09, 0.07, 0.28)
	blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blob.material_override = blob_mat
	blob.position = Vector3(0, 0.02, 0)
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(blob)
	var name_label:=_label(Fa.person(c.name),3.0,36,0.009,LABEL_TEXT); body.add_child(name_label)
	var icon:=Node3D.new(); icon.position=Vector3(0,2.0,0); body.add_child(icon)
	body.set_meta("marker",marker)
	body.set_meta("beam",beam)
	body.set_meta("name_label",name_label)
	body.set_meta("status_icon",icon)
	body.set_meta("icon_key","")
	body.set_meta("citizen_id",c.id)
	_nodes[c.id]=body

# Status text for the floating label: what the citizen is doing right now, else the strongest need.
func _status_of(c: Citizen) -> Array:
	var kind := str(c.emote.get("kind", ""))
	if kind != "" and int(c.emote.get("until", 0)) > world.tick:
		match kind:
			"eat": return ["eating", Color("#ffc46b")]
			"coin": return ["paid", Color("#ffd98a")]
			"chat": return ["talking", Color("#8ee6c8")]
			"bolt": return ["angry", Color("#ff8b7a")]
			"heart": return ["in love", Color("#ff9dc4")]
	if str(c.act.get("type", "")) == "activity" and str(c.act.get("phase", "")) == "do":
		return _activity_status(c)
	if c.state == "moving":
		return ["walking", Color("#cfd8d0")]
	match str(c.act.get("type", "")):
		"work": return ["working", Color("#9fd0ff")]
		"sleep": return ["sleeping", Color("#b3a8e0")]
		"eat", "eat_out": return ["eating", Color("#ffc46b")]
		"buy_food": return ["shopping", Color("#e2cd8f")]
		"restock": return ["harvesting", Color("#c8e08f")]
		"socialize": return ["hanging out", Color("#8ee6c8")]
		"help_friend": return ["helping", Color("#9fe6d8")]
		"seek_job": return ["job hunting", Color("#c9c1ae")]
		"deliver": return ["delivering", Color("#d8c48a")]
		"steal_food": return ["stealing", Color("#ff8b7a")]
	if c.hunger < 25.0: return ["starving", Color("#ff9a5e")]
	if c.energy < 20.0: return ["tired", Color("#a9b6d8")]
	if c.social < 25.0: return ["lonely", Color("#b7a4df")]
	if c.health < 45.0: return ["sick", Color("#e08585")]
	if c.hunger > 65.0 and c.energy > 55.0: return ["happy", Color("#b9e59b")]
	return ["idle", Color("#cfd8d0")]

## Status for a catalogue activity, taken from its own data (class, prop, fx, pose).
func _activity_status(c: Citizen) -> Array:
	var d: Dictionary = Activities.get_def(str(c.act.get("aid", "")))
	var cls := str(d.get("cls", ""))
	var fx := str(d.get("fx", ""))
	var prop := str(d.get("prop", ""))
	var pose := str(d.get("pose", ""))
	var any := Color("#ffffff")
	# These poses say what they mean, so they outrank the prop (a flower at a funeral is not love).
	match pose:
		"sneak_grab", "crouch_light": return ["stealing", any]
		"point_argue": return ["angry", any]
		"lean_love", "kiss": return ["in love", any]
		"kneel_cry": return ["idle", any]
	if cls == "crime":
		if pose == "fight" or fx == "star":
			return ["fighting", any]
		return ["stealing", any]
	if fx == "anger":
		return ["angry", any]
	if fx == "heart" or prop in ["flower", "ring", "gift"]:
		return ["in love", any]
	match prop:
		"cup", "glass": return ["drinking", any]
		"book", "clipboard", "paper": return ["reading", any]
		"dumbbell", "ball": return ["exercise", any]
		"popcorn": return ["movie", any]
		"laptop", "hammer", "tool", "pan", "hose", "broom", "wheel", "baton": return ["working", any]
		"plate": return ["eating", any]
		"money": return ["paid", any]
		"bag", "basket": return ["shopping", any]
		"pill": return ["helping", any]
	match pose:
		"exercise": return ["exercise", any]
		"study": return ["reading", any]
		"sleep": return ["sleeping", any]
		"work", "cook": return ["working", any]
		"eat": return ["eating", any]
		"talk": return ["talking", any]
	return ["idle", any]


## Every pose _pose() draws. A catalogue entry may only name one of these, or map onto one through
## rendered_pose(); any other name silently renders as `idle` and the activity loses its look, which
## is exactly what tests/test_poses.gd guards against.
const POSES := ["walk", "eat", "work", "talk", "sit", "fight", "exercise", "fall", "sleep", "idle",
	"sneak_grab", "pickpocket_react", "offer", "lean_love", "kiss", "point_argue", "crouch_light", "kneel_cry"]


## Catalogue pose name -> the pose the renderer draws. The catalogue is allowed to be finer-grained
## than the rig (study/drive both sit down); everything else is passed through untouched.
static func rendered_pose(catalog_pose: String) -> String:
	match catalog_pose:
		"sit", "study", "drive": return "sit"
		"cook", "work", "shop": return "work"
		"talk", "pray": return "talk"
	if catalog_pose in POSES:
		return catalog_pose
	return "idle"


## Which pose suits the citizen right now. Walking wins, then emote, then the current action.
func _pose_of(c: Citizen) -> String:
	if c.state == "moving":
		return "walk"
	var kind := str(c.emote.get("kind", ""))
	if kind != "" and int(c.emote.get("until", 0)) > world.tick:
		match kind:
			"eat": return "eat"
			"chat", "heart": return "talk"
			"bolt": return "talk"
			"coin": return "idle"
	if str(c.act.get("type", "")) == "activity" and str(c.act.get("phase", "")) == "do":
		var ad: Dictionary = Activities.get_def(str(c.act.get("aid", "")))
		return rendered_pose(str(ad.get("pose", "")))
	match str(c.act.get("type", "")):
		"work": return "work"
		"eat_out": return "eat"
		"sleep": return "sleep"
		"socialize", "help_friend": return "talk"
	return "idle"

func _ease_x(node: Node3D, target: float, dt: float) -> void:
	node.rotation.x = lerpf(node.rotation.x, target, minf(1.0, dt * 9.0))

## Time-based easing for the lateral channels: the same result at 30 and 60 fps.
func _ease_to(cur: float, target: float, dt: float, rate: float) -> float:
	return lerpf(cur, target, 1.0 - exp(-rate * dt))

## Which flavour of a pose this citizen is playing: the activity id, or "b:<building type>" for work.
## Only keys that stay put are used. Activities.for_job() re-picks every tick, so a job id would flicker.
func _variant_of(c: Citizen) -> String:
	var ty := str(c.act.get("type", ""))
	if ty == "activity":
		return str(c.act.get("aid", ""))
	if ty in ["work", "deliver", "restock"] and world != null:
		var b: Building = world.buildings.get(int(c.act.get("building", -1)))
		return "b:" + (b.type if b != null else "")
	return ""

## Partners share one rhythm: both use the lower id of the two as their phase.
func _pair_key(c: Citizen) -> int:
	return mini(c.id, int(_mates.get(c.id, c.id)))

## How far a head may travel towards the partner: stop where the two heads (about 0.78 m across) meet.
func _reach(rig: Rig, fallback: float, cap: float) -> float:
	if rig.gap < 0.0:
		return fallback
	return clampf((rig.gap - 0.78) * 0.5, 0.05, cap)

## Pairs the citizens who are doing a date, a confession or a kiss: mutual nearest, same building when indoors
## (positions are stale there, so the nearest id stands in), within 6 tiles outdoors. View only, deterministic.
func _pair_mates() -> void:
	_mates.clear()
	for c in world.citizen_list:
		if not c.alive or str(c.act.get("type", "")) != "activity" or str(c.act.get("phase", "")) != "do":
			continue
		var aid := str(c.act.get("aid", ""))
		if not (aid in PAIR_AIDS):
			continue
		# The sim names the partner when it picks the beat and walks both halves to the same venue, so
		# the view reads that id instead of guessing which two people belong together.
		var mate: Citizen = world.citizens.get(int(c.act.get("target", -1)))
		if mate == null or not mate.alive or mate.id == c.id:
			continue
		if str(mate.act.get("aid", "")) != aid:
			continue
		if _mates.has(c.id):
			continue
		_mates[c.id] = mate.id
		_mates[mate.id] = c.id

## Distance between this citizen's drawn position and their partner's, or -1 when there is no partner.
func _mate_gap(id: int, n: Node3D) -> float:
	var mid: int = int(_mates.get(id, -1))
	if mid < 0 or not _nodes.has(mid):
		return -1.0
	var o: Node3D = _nodes[mid]
	var d := Vector2(n.position.x - o.position.x, n.position.z - o.position.z).length()
	return d if d > 0.05 else -1.0

## Procedural animation: swing limbs from the current pose, smoothed so state changes do not pop.
func _pose(rig: Rig, c: Citizen, pose: String, dt: float) -> void:
	if rig.has_model or rig.arm_l == null:
		return
	var p: float = _time * 8.0 + float(c.id) * 1.7
	rig.position.x = lerpf(rig.position.x, 0.0, minf(1.0, dt * 10.0))
	var v := _variant_of(c)
	# Lateral channels, filled by the poses in LATERAL_POSES and applied after the match. A front-on camera
	# cancels a limb swing about x, so these are what a 20-50 px figure can actually show.
	var roll := 0.0             # whole-rig roll about the feet (rad); + tips the head towards -x
	var shift_x := 0.0          # whole-rig sideways shift (m)
	var fwd := 0.0              # whole-rig shift along the facing direction (m)
	var out_l := 0.0            # leg spread, + = foot outward (rad)
	var out_r := 0.0
	var head_roll := 0.0
	var lean_x := 0.0           # whole-rig forward lean (rad), eased at the end of the function
	var arm_out_l := NAN        # arm abduction (rad, + = outward); NAN keeps the shared inward sway
	var arm_out_r := NAN
	if not (pose in LATERAL_POSES):
		var home := 1.0 - exp(-8.0 * dt)
		rig.rotation.z = lerpf(rig.rotation.z, 0.0, home)
		rig.position.z = lerpf(rig.position.z, 0.0, home)
		rig.leg_l.rotation.z = lerpf(rig.leg_l.rotation.z, 0.0, home)
		rig.leg_r.rotation.z = lerpf(rig.leg_r.rotation.z, 0.0, home)
		if pose in ["talk", "fight", "exercise", "fall", "sleep"]:
			rig.head.rotation.z = lerpf(rig.head.rotation.z, 0.0, home)
		if pose == "fall" or pose == "sleep":
			rig.arm_l.rotation.z = lerpf(rig.arm_l.rotation.z, 0.0, home)
			rig.arm_r.rotation.z = lerpf(rig.arm_r.rotation.z, 0.0, home)
	match pose:
		"walk":
			_ease_x(rig.leg_l, sin(p) * 0.55, dt)
			_ease_x(rig.leg_r, -sin(p) * 0.55, dt)
			_ease_x(rig.arm_l, -sin(p) * 0.45, dt)
			_ease_x(rig.arm_r, sin(p) * 0.45, dt)
			_ease_x(rig.torso, 0.06, dt)
			rig.position.y = absf(sin(p)) * 0.035
			# The weight goes onto the planted foot: the whole body rocks sideways once per stride, the feet
			# step out as they swing and the arms flare. Seen head-on the leg swing is along the view axis.
			roll = 0.07 * sin(p)
			shift_x = -0.035 * sin(p)
			out_l = 0.14 * maxf(0.0, -sin(p))
			out_r = 0.14 * maxf(0.0, sin(p))
			arm_out_l = 0.06 + 0.16 * absf(sin(p))
			arm_out_r = 0.06 + 0.16 * absf(sin(p))
		"eat":
			var bite := sin(_time * 7.0 + float(c.id))
			_ease_x(rig.leg_l, -1.35, dt)
			_ease_x(rig.leg_r, -1.35, dt)
			_ease_x(rig.arm_l, -0.55, dt)
			_ease_x(rig.arm_r, -1.05 + bite * 0.30, dt)
			_ease_x(rig.torso, -0.05, dt)
			rig.position.y = lerpf(rig.position.y, -0.20, minf(1.0, dt * 6.0))
			# Hunched over the plate with the elbows out, rocking to the bite: no one sits like this.
			lean_x = 0.11 + 0.05 * bite
			roll = 0.045 * sin(_time * 0.9 + float(c.id) * 1.3)
			shift_x = 0.03 * sin(_time * 0.7 + float(c.id))
			out_l = 0.10
			out_r = 0.10
			arm_out_l = 0.30
			arm_out_r = 0.30 + 0.20 * bite
			head_roll = 0.05 * bite
		"work":
			_ease_x(rig.leg_l, 0.0, dt)
			_ease_x(rig.leg_r, 0.0, dt)
			_ease_x(rig.arm_l, -0.55 + sin(_time * 6.0) * 0.20, dt)
			_ease_x(rig.arm_r, -0.85 + sin(_time * 6.0 + 1.2) * 0.45, dt)
			_ease_x(rig.torso, 0.14, dt)
			rig.position.y = 0.0
			# Three flavours, picked by a stable key: labour (workshop, cooking, sweeping) swings the whole
			# body, a counter (market, cafe, shopping) slides along it and reaches out, a desk barely moves.
			var wph := float(c.id) * 0.9
			if v in ["cook_home", "tidy_home", "b:workshop"]:
				var swing := sin(_time * 3.1 + wph)
				shift_x = 0.07 * swing
				roll = -0.06 * sin(_time * 3.1 + wph - 0.6)
				arm_out_r = 0.50 + 0.45 * sin(_time * 3.1 + wph + 0.9)
				arm_out_l = 0.20 + 0.20 * sin(_time * 3.1 + wph + 2.2)
				out_l = 0.08
				out_r = 0.08
			elif v in ["grocery", "b:market", "b:cafe"]:
				var slide := sin(_time * 0.9 + wph)
				shift_x = 0.12 * slide
				roll = -0.04 * slide
				arm_out_r = 0.25 + 0.65 * maxf(0.0, sin(_time * 1.8 + wph))
				arm_out_l = 0.15
			else:
				shift_x = 0.02 * sin(_time * 0.6 + wph)
				roll = 0.05 * sin(_time * 0.5 + wph)
				arm_out_r = 0.22 + 0.20 * sin(_time * 1.6 + wph)
				arm_out_l = 0.20 + 0.10 * sin(_time * 1.3 + wph)
		"talk":
			_ease_x(rig.leg_l, 0.0, dt)
			_ease_x(rig.leg_r, 0.0, dt)
			_ease_x(rig.arm_l, -0.35 + sin(_time * 3.1 + float(c.id)) * 0.18, dt)
			_ease_x(rig.arm_r, -0.35 - sin(_time * 3.4 + float(c.id)) * 0.18, dt)
			_ease_x(rig.torso, 0.02, dt)
			rig.position.y = 0.0
		"sit":
			var arm_r_x := -0.7 + sin(_time * 2.6 + float(c.id)) * 0.12
			var spread := 0.16
			roll = 0.05 * sin(_time * 0.55 + float(c.id))
			head_roll = 0.05 * sin(_time * 0.4 + float(c.id) * 1.9)
			# By activity id: leaning in over a table, head down over a book, swaying in a crowd, a desk.
			if v in ["cafe_sit", "bar_night", "boardgame", "invite_home"]:
				lean_x = 0.14
				spread = 0.08
				arm_out_l = 0.34
				arm_out_r = 0.34
				roll = 0.04 * sin(_time * 0.8 + float(c.id))
			elif v in ["read_book", "school_class", "university", "library_study", "skill_course", "read_park"]:
				lean_x = 0.16
				spread = 0.10
				head_roll = 0.12 + 0.04 * sin(_time * 0.3 + float(c.id))
				arm_out_l = 0.10
				arm_out_r = 0.12 + 0.22 * maxf(0.0, sin(_time * 0.9 + float(c.id)))
			elif v == "concert":
				var beat_s := sin(_time * 2.6 + float(c.id))
				roll = 0.11 * beat_s
				head_roll = 0.10 * beat_s
				spread = 0.10
				if Style.hash2(c.id, 61) < 0.4:     # part of the crowd waves an arm
					arm_r_x = -2.7 + 0.2 * sin(_time * 2.6 + 1.0)
					arm_out_r = 0.25 + 0.35 * sin(_time * 5.2 + float(c.id))
			elif v.begins_with("b:"):
				lean_x = 0.12
				spread = 0.08
				arm_out_l = 0.20
				arm_out_r = 0.25 + 0.20 * sin(_time * 1.7 + float(c.id))
				roll = 0.04 * sin(_time * 0.5 + float(c.id))
			out_l = spread
			out_r = spread
			_ease_x(rig.leg_l, -1.45, dt)
			_ease_x(rig.leg_r, -1.45, dt)
			_ease_x(rig.arm_l, -0.5 + sin(_time * 2.0 + float(c.id)) * 0.1, dt)
			_ease_x(rig.arm_r, arm_r_x, dt)
			_ease_x(rig.torso, 0.0, dt)
			rig.position.y = lerpf(rig.position.y, -0.15, minf(1.0, dt * 6.0))
		"fight":
			var punch := sin(_time * 9.0 + float(c.id))
			_ease_x(rig.leg_l, 0.25, dt)
			_ease_x(rig.leg_r, -0.25, dt)
			_ease_x(rig.arm_l, -1.5 + punch * 0.9, dt)
			_ease_x(rig.arm_r, -1.5 - punch * 0.9, dt)
			_ease_x(rig.torso, 0.18, dt)
			rig.position.y = absf(punch) * 0.04
			rig.position.x = sin(_time * 28.0) * 0.025
		"exercise":
			var rep_t := sin(_time * 4.5 + float(c.id))
			_ease_x(rig.leg_l, 0.0, dt)
			_ease_x(rig.leg_r, 0.0, dt)
			_ease_x(rig.arm_l, -1.6 - rep_t * 1.0, dt)
			_ease_x(rig.arm_r, -1.6 - rep_t * 1.0, dt)
			_ease_x(rig.torso, 0.0, dt)
			rig.position.y = absf(rep_t) * 0.06 - 0.03
		"fall":
			_ease_x(rig.leg_l, 0.35, dt)
			_ease_x(rig.leg_r, -0.25, dt)
			_ease_x(rig.arm_l, -2.6, dt)
			_ease_x(rig.arm_r, -2.2, dt)
			_ease_x(rig.torso, 0.0, dt)
			rig.rotation.x = lerpf(rig.rotation.x, -1.5, minf(1.0, dt * 8.0))
			rig.position.y = lerpf(rig.position.y, 0.22, minf(1.0, dt * 8.0))
			return
		"sleep":
			_ease_x(rig.leg_l, 0.0, dt)
			_ease_x(rig.leg_r, 0.0, dt)
			_ease_x(rig.arm_l, -1.4, dt)
			_ease_x(rig.arm_r, -1.4, dt)
			_ease_x(rig.torso, 0.0, dt)
			# lie on the back: rotate about the hips and lift so the body rests on the ground
			rig.rotation.x = lerpf(rig.rotation.x, -1.5, minf(1.0, dt * 6.0))
			rig.position.y = lerpf(rig.position.y, 0.24, minf(1.0, dt * 6.0))
			return
		"sneak_grab":
			# Scan, reach, hold, and withdraw. The reach has a short plateau so it reads as a deliberate
			# hand-to-pocket action rather than a continuously waving arm.
			var scan := sin(_time * 2.2 + float(c.id))
			var beat := fposmod(_time * 0.5 + float(c.id) * 0.37, 1.0)
			var reach := smoothstep(0.14, 0.36, beat) * (1.0 - smoothstep(0.62, 0.84, beat))
			# Pickpocket is a one-shot beat, not a loop that may reach after the thief has passed.
			if rig.action_age >= 0.0 and v == "pickpocket":
				scan = sin(rig.action_age * 4.0 + float(c.id))
				reach = smoothstep(1.15, 1.42, rig.action_age) * (1.0 - smoothstep(1.72, 1.98, rig.action_age))
			_ease_x(rig.leg_l, -1.00 - reach * 0.16, dt)
			_ease_x(rig.leg_r, -0.92 - reach * 0.16, dt)
			# Left arm stays close as a screen; the right hand makes the actual reach.
			_ease_x(rig.arm_l, -0.52 + scan * 0.08, dt)
			_ease_x(rig.arm_r, -0.82 - reach * 0.88, dt)
			_ease_x(rig.torso, 0.36 + reach * 0.24, dt)
			rig.position.y = lerpf(rig.position.y, -0.22 - reach * 0.09, minf(1.0, dt * 7.0))
			head_roll = scan * 0.22 - reach * 0.10
			# The whole body closes the gap while the right hand reaches; the stance stays wide and low.
			var weave := 1.3 if v == "pickpocket" else 1.0
			shift_x = -0.035 * scan * weave
			fwd = 0.045 + reach * 0.12
			lean_x = 0.10 + reach * 0.12
			roll = 0.02 * scan - 0.045 * reach
			out_l = 0.20
			out_r = 0.20
			arm_out_r = 0.18 + 0.92 * reach
			arm_out_l = -0.12
		"pickpocket_react":
			# One sharp recoil that settles into a guarded, upright stance instead of a full knockdown.
			var recoil := exp(-maxf(0.0, rig.reaction_age) * 2.4)
			var twitch := sin(_time * 5.0 + float(c.id) * 0.6) * recoil
			_ease_x(rig.leg_l, 0.08, dt)
			_ease_x(rig.leg_r, -0.04, dt)
			_ease_x(rig.arm_l, -0.42 - 0.30 * recoil + twitch * 0.035, dt)
			_ease_x(rig.arm_r, -0.48 - 0.28 * recoil - twitch * 0.035, dt)
			_ease_x(rig.torso, -0.05 - 0.18 * recoil, dt)
			rig.position.y = 0.005 + 0.035 * recoil
			lean_x = -0.04 - 0.14 * recoil
			fwd = -0.02 - 0.05 * recoil
			roll = 0.025 * twitch
			head_roll = 0.04 + 0.14 * recoil + twitch * 0.025
			arm_out_l = 0.22 + 0.20 * recoil
			arm_out_r = 0.20 + 0.20 * recoil
		"offer":
			# Both arms straight out at chest height: gift, bribe, a paper being handed over.
			var bob := sin(_time * 3.4 + float(c.id))
			_ease_x(rig.leg_l, 0.05, dt)
			_ease_x(rig.leg_r, -0.05, dt)
			_ease_x(rig.arm_l, -1.50 + bob * 0.06, dt)
			_ease_x(rig.arm_r, -1.44 - bob * 0.06, dt)
			_ease_x(rig.torso, -0.10, dt)
			rig.position.y = 0.02 + bob * 0.01
			rig.head.rotation.z = 0.0
		"lean_love":
			# Leans towards the partner and eases back on a slow cycle, the raised arm following the
			# lean: a date has to look like a conversation, not two statues at a table.
			var confess := v == "confess_love"
			var pk := float(_pair_key(c))
			var sway := sin(_time * (2.6 if confess else 1.5) + pk)
			var near := 0.5 + 0.5 * sin(_time * (1.5 if confess else 0.85) + pk * 0.7)
			_ease_x(rig.leg_l, 0.10, dt)
			_ease_x(rig.leg_r, -0.10, dt)
			_ease_x(rig.arm_l, -1.05 - near * 0.28 + sway * 0.08, dt)
			_ease_x(rig.arm_r, -0.45 - near * 0.12, dt)
			_ease_x(rig.torso, 0.28 + near * 0.16, dt)
			rig.position.y = -0.01 + near * 0.012
			head_roll = 0.14 + sway * 0.05 + near * 0.09 + (0.12 if confess else 0.0)
			# Both lean in and ease back together (shared phase), stopping where the heads meet. A confession is
			# faster and shakier and holds the flower out; a date is slow and gestures.
			var hf := _reach(rig, 0.30, 0.40) * (0.35 + 0.65 * near)
			fwd = hf * 0.4
			lean_x = (hf - fwd) / 1.30
			roll = (0.09 if confess else 0.05) * sway
			shift_x = 0.04 * sin(_time * 2.4 + float(c.id)) if confess else 0.0
			out_l = 0.05
			out_r = 0.05
			if confess:
				arm_out_l = 0.10
				arm_out_r = 0.12 + 0.20 * near
			else:
				arm_out_l = 0.25 + 0.15 * near
				arm_out_r = 0.10
		"kiss":
			var lean := sin(_time * 1.2 + float(c.id))
			var pulse := 0.5 + 0.5 * sin(_time * 1.6 + float(c.id) * 0.9)
			var pk := float(_pair_key(c))
			var cyc := fmod(_time * 0.22 + pk * 0.37, 1.0)
			var kiss_k := smoothstep(0.0, 0.25, cyc) - smoothstep(0.70, 0.95, cyc)
			_ease_x(rig.leg_l, 0.06, dt)
			_ease_x(rig.leg_r, -0.06, dt)
			_ease_x(rig.arm_l, -1.15 + lean * 0.05, dt)
			_ease_x(rig.arm_r, -1.15 - lean * 0.05, dt)
			_ease_x(rig.torso, 0.32 + pulse * 0.12, dt)
			rig.position.y = -0.02 - pulse * 0.012
			# One beat of about 4.5 s, the same for both: lean in, hold, draw back. The heads travel until they
			# meet (the gap to the partner decides how far), the heads tilt and the arms come round.
			var hf_k := _reach(rig, 0.36, 0.42) * (0.15 + 0.85 * kiss_k)
			fwd = hf_k * 0.45
			lean_x = (hf_k - fwd) / 1.30
			roll = 0.05 * kiss_k
			head_roll = 0.10 + 0.20 * kiss_k
			arm_out_l = -0.30 * kiss_k
			arm_out_r = -0.30 * kiss_k
		"point_argue":
			# One arm jabbing forward fast, the other down, weight on the back foot: no blows thrown.
			var jab := sin(_time * 7.5 + float(c.id))
			_ease_x(rig.leg_l, 0.22, dt)
			_ease_x(rig.leg_r, -0.22, dt)
			_ease_x(rig.arm_l, -1.75 - jab * 0.25, dt)
			_ease_x(rig.arm_r, 0.35, dt)
			_ease_x(rig.torso, 0.24, dt)
			rig.position.y = absf(jab) * 0.02
			rig.position.x = sin(_time * 5.0 + float(c.id)) * 0.012
			rig.head.rotation.z = 0.0
		"crouch_light":
			var flick := sin(_time * 4.0 + float(c.id))
			_ease_x(rig.leg_l, -1.45, dt)
			_ease_x(rig.leg_r, -1.45, dt)
			_ease_x(rig.arm_l, -1.55 + flick * 0.08, dt)
			_ease_x(rig.arm_r, -0.35, dt)
			_ease_x(rig.torso, 0.46, dt)
			rig.position.y = lerpf(rig.position.y, -0.32, minf(1.0, dt * 7.0))
			rig.head.rotation.z = 0.0
		"kneel_cry":
			var rock := sin(_time * 1.1 + float(c.id))
			_ease_x(rig.leg_l, -1.60, dt)
			_ease_x(rig.leg_r, -1.55, dt)
			_ease_x(rig.arm_l, -0.95 + rock * 0.05, dt)
			_ease_x(rig.arm_r, -0.90 - rock * 0.05, dt)
			_ease_x(rig.torso, 0.44 + rock * 0.06, dt)
			rig.position.y = lerpf(rig.position.y, -0.28, minf(1.0, dt * 6.0))
			rig.head.rotation.z = 0.0
		_:
			_ease_x(rig.leg_l, 0.0, dt)
			_ease_x(rig.leg_r, 0.0, dt)
			_ease_x(rig.arm_l, sin(_time * 1.6 + float(c.id)) * 0.07 - 0.05, dt)
			_ease_x(rig.arm_r, -sin(_time * 1.6 + float(c.id)) * 0.07 - 0.05, dt)
			_ease_x(rig.torso, 0.0, dt)
			rig.position.y = sin(_time * 2.2 + float(c.id)) * 0.006
			rig.head.rotation.z = sin(_time * 0.9 + float(c.id)) * 0.05     # idle head tilt
	if pose in LATERAL_POSES:
		rig.rotation.z = _ease_to(rig.rotation.z, roll, dt, 14.0)
		rig.position.x = shift_x
		rig.position.z = _ease_to(rig.position.z, fwd, dt, 6.0)
		rig.leg_l.rotation.z = _ease_to(rig.leg_l.rotation.z, -out_l, dt, 10.0)
		rig.leg_r.rotation.z = _ease_to(rig.leg_r.rotation.z, out_r, dt, 10.0)
		rig.head.rotation.z = _ease_to(rig.head.rotation.z, head_roll, dt, 10.0)
	# Alive layer on top of whatever pose won: breathing, weight shift, a slow glance. Without it a
	# citizen standing or sitting still is a statue on screen, which is what a recording exposes.
	var breath := sin(_time * 1.9 + float(c.id) * 1.1)
	var shift := sin(_time * 0.7 + float(c.id) * 2.3)
	var glance := sin(_time * 0.47 + float(c.id) * 0.9)
	rig.position.y += breath * 0.014
	rig.torso.rotation.y = lerpf(rig.torso.rotation.y, shift * 0.11, minf(1.0, dt * 5.0))
	rig.head.rotation.y = lerpf(rig.head.rotation.y, glance * 0.30, minf(1.0, dt * 3.5))
	rig.head.rotation.x = lerpf(rig.head.rotation.x, breath * 0.06 - 0.02, minf(1.0, dt * 5.0))
	# A pose that sets arm_out_* takes the arm off the shared inward sway and drives it faster.
	var tz_l := 0.09 + shift * 0.10
	var tz_r := -0.09 - shift * 0.10
	var z_rate := 4.0
	if not is_nan(arm_out_l):
		tz_l = -arm_out_l
		z_rate = 14.0
	if not is_nan(arm_out_r):
		tz_r = arm_out_r
		z_rate = 14.0
	rig.arm_l.rotation.z = lerpf(rig.arm_l.rotation.z, tz_l, minf(1.0, dt * z_rate))
	rig.arm_r.rotation.z = lerpf(rig.arm_r.rotation.z, tz_r, minf(1.0, dt * z_rate))
	rig.rotation.x = lerpf(rig.rotation.x, lean_x, minf(1.0, dt * 6.0))

## Mouth and brows follow Citizen.mood_key; only touched when the mood changes.
func _face(rig: Rig, c: Citizen) -> void:
	if rig.mouth == null or rig.face_key == c.mood_key:
		return
	rig.face_key = c.mood_key
	var m := Vector3(1.8, 0.7, 0.6)      # mouth scale
	var tilt := 0.0                      # brow roll, + = angry
	var y := 0.062
	match c.mood_key:
		"happy", "in_love":
			m = Vector3(2.6, 0.9, 0.6); y = 0.068
		"sad", "depressed":
			m = Vector3(1.4, 0.5, 0.6); y = 0.056; tilt = -0.35
		"angry":
			m = Vector3(2.0, 0.45, 0.6); tilt = 0.45
		"scared":
			m = Vector3(1.0, 1.6, 0.6); tilt = -0.2
		"sick":
			m = Vector3(1.6, 0.5, 0.6); y = 0.056; tilt = -0.2
	rig.mouth.scale = m
	rig.mouth.position.y = y
	rig.brow_l.rotation.z = -tilt
	rig.brow_r.rotation.z = tilt

## The kind of role a citizen plays right now, before the building's layout decides the exact spot.
func _station_role(c: Citizen, kind: String, has_partner: bool) -> String:
	var ty := str(c.act.get("type", ""))
	match ty:
		"sleep": return "bed"
		"eat", "eat_out": return "pair"
		"buy_food", "seek_job": return "customer"
		"work", "deliver", "restock": return "work"
		"socialize", "help_friend": return "pair" if has_partner else "stand"
	if ty == "activity":
		var d: Dictionary = Activities.get_def(str(c.act.get("aid", "")))
		if has_partner and str(d.get("cls", "")) == "social":
			return "pair"
		match str(d.get("pose", "")):
			"sleep": return "bed"
			"sit", "drive": return "pair" if has_partner else "seat"
			"study": return "study"
			"exercise": return "exercise"
			"eat": return "pair"
			"shop": return "customer"
			"work", "cook": return "work"
	if kind == "hospital" and c.health < 60.0:
		return "bed"
	return "stand"


## Gives every citizen inside a building a spot from that building's station table. Slots are handed out in
## citizen-id order per role so nobody shares a chair; partners always get the two sides of one table.
func _assign_stations() -> void:
	_stn.clear()
	var inside: Array = []
	for c in world.citizen_list:
		if c.alive and c.inside:
			var b0: Building = world.buildings.get(int(c.act.get("building", -1)))
			if b0 != null and b0.solid_rect.has_area():
				inside.append(c)
	if inside.is_empty():
		return
	var partner_of: Dictionary = {}
	for c in inside:
		var tgt: int = int(c.act.get("target", -1))
		if tgt >= 0 and tgt != c.id and world.citizens.has(tgt):
			var o: Citizen = world.citizens[tgt]
			if o.alive and o.inside and int(o.act.get("building", -2)) == int(c.act.get("building", -1)):
				partner_of[c.id] = tgt
				if not partner_of.has(tgt):
					partner_of[tgt] = c.id
	if PAIR_DATES_AT_TABLE:
		for km in _mates:
			var kb: int = int(_mates[km])
			if partner_of.has(km) or not (world.citizens.has(km) and world.citizens.has(kb)):
				continue
			var ca: Citizen = world.citizens[km]
			var cb: Citizen = world.citizens[kb]
			if ca.inside and cb.inside and int(ca.act.get("building", -1)) == int(cb.act.get("building", -2)):
				partner_of[km] = kb
	var units: Dictionary = {}       # "bid|role" -> unit ids (a pair is one unit)
	var info: Dictionary = {}        # citizen id -> {bid, role, unit, kind}
	for c in inside:
		var bid: int = int(c.act.get("building", -1))
		var b: Building = world.buildings[bid]
		var kind := Stations.kind_for_type(b.type)
		var partner: int = int(partner_of.get(c.id, -1))
		var role := Stations.resolve(kind, _station_role(c, kind, partner >= 0))
		var unit: int = c.id
		if role == "pair" and partner >= 0:
			unit = mini(c.id, partner)
		var gk := "%d|%s" % [bid, role]
		if not units.has(gk):
			units[gk] = []
		if not (units[gk] as Array).has(unit):
			(units[gk] as Array).append(unit)
		info[c.id] = {"bid": bid, "role": role, "unit": unit, "kind": kind, "partner": partner}
	for gk in units:
		(units[gk] as Array).sort()
	for c in inside:
		var inf: Dictionary = info[c.id]
		var b2: Building = world.buildings[int(inf["bid"])]
		var role2: String = str(inf["role"])
		var layout: Dictionary = Stations.layout(str(inf["kind"]))
		var slots: Array = layout[role2]
		var r: Rect2i = b2.solid_rect
		var idx: int = (units["%d|%s" % [int(inf["bid"]), role2]] as Array).find(int(inf["unit"]))
		var slot: Array
		if role2 == "pair":
			var side: int = 0 if int(inf["partner"]) < 0 or c.id < int(inf["partner"]) else 1
			if idx < slots.size():
				var pr: Array = slots[idx]
				slot = pr[side]
			else:
				# Do not wrap excess pairs onto an already occupied table. Generate
				# deterministic overflow seats inside the room footprint instead.
				slot = overflow_station_slot(idx, r, "sit")
				slot[0] += -0.12 if side == 0 else 0.12
				slot[2] = PI * 0.5 if side == 0 else -PI * 0.5
		else:
			slot = slots[idx] if idx < slots.size() else overflow_station_slot(idx, r, str(slots[0][3]))
		var w := float(r.size.x) * 0.86
		var d := float(r.size.y) * 0.86
		var centre := Vector3(float(r.position.x) + float(r.size.x) * 0.5, 0.14, float(r.position.y) + float(r.size.y) * 0.5)
		var yaw: float = float(slot[2])
		if role2 in ["stand", "customer"] and int(inf["partner"]) >= 0:
			var po: Citizen = world.citizens[int(inf["partner"])]
			var pp := Vector3(float(po.pos.x), 0, float(po.pos.y))
			var mp := Vector3(float(c.pos.x), 0, float(c.pos.y))
			if pp.distance_to(mp) > 0.01:
				yaw = atan2(pp.x - mp.x, pp.z - mp.z)
		_stn[c.id] = {"pos": centre + Vector3(float(slot[0]) * w, float(slot[4]), float(slot[1]) * d), "yaw": yaw, "pose": str(slot[3])}


## Deterministic extra stations for crowds larger than the authored furniture layout.
## Coordinates use the same normalized room fractions as Stations.layout().
static func overflow_station_slot(index: int, room: Rect2i, pose: String = "") -> Array:
	var cols := maxi(2, int(ceil(sqrt(float(index + 1)))))
	var rows := maxi(1, int(ceil(float(index + 1) / float(cols))))
	var col := posmod(index, cols)
	var row := int(index / cols)
	var fx := ((float(col) + 0.5) / float(cols) - 0.5) * 0.72
	var fz := ((float(row) + 0.5) / float(rows) - 0.5) * 0.72
	var room_w := maxf(1.0, float(room.size.x) * 0.86)
	var room_d := maxf(1.0, float(room.size.y) * 0.86)
	var x_limit := minf(0.36, maxf(0.12, 0.43 - 0.18 / room_w))
	var z_limit := minf(0.36, maxf(0.12, 0.43 - 0.18 / room_d))
	return [clampf(fx, -x_limit, x_limit), clampf(fz, -z_limit, z_limit), PI, pose, 0.0]


## Deterministic, evenly spaced visual queue around a shared building entrance.
## Returns citizen-id -> local XZ offset; simulation positions and navigation are untouched.
static func approach_queue_offsets(citizen_ids: Array, radius: float = 0.62) -> Dictionary:
	var ids: Array = citizen_ids.duplicate()
	ids.sort()
	var offsets: Dictionary = {}
	var count: int = ids.size()
	for i in count:
		# Building fronts and doors are on +Z. Keep the waiting arc outside the
		# facade instead of placing half the queue behind the wall.
		var t := 0.5 if count == 1 else float(i) / float(count - 1)
		var angle := lerpf(PI * 0.15, PI * 0.85, t)
		offsets[int(ids[i])] = Vector2(cos(angle), sin(angle)) * radius
	return offsets


func _criminal_act(c: Citizen) -> String:
	if str(c.act.get("type", "")) != "activity" or str(c.act.get("phase", "")) != "do":
		return ""
	var d: Dictionary = Activities.get_def(str(c.act.get("aid", "")))
	if str(d.get("cls", "")) == "crime":
		return str(c.act.get("aid", ""))
	return ""


## Citizens inside a building used to vanish. Now they stand on its floor (walls and roof hide them until
## the cutaway opens); two partners share a spot side by side so a date or a quarrel is actually visible.
func _interior_pos(c: Citizen) -> Vector3:
	var b: Building = world.buildings.get(int(c.act.get("building", -1)))
	if b == null or not b.solid_rect.has_area():
		return Vector3.INF
	var r: Rect2i = b.solid_rect
	var key: int = c.id
	var tgt: int = int(c.act.get("target", -1))
	var off := Vector3.ZERO
	if tgt >= 0 and world.citizens.has(tgt):
		var o: Citizen = world.citizens[tgt]
		if o.alive and o.inside:
			key = mini(c.id, tgt)
			off = Vector3(0.32 if c.id < tgt else -0.32, 0.0, 0.0)
	var fx: float = 0.2 + 0.6 * Style.hash2(key, 41)
	var fz: float = 0.28 + 0.44 * Style.hash2(key, 43)
	return Vector3(float(r.position.x) + float(r.size.x) * fx, 0.14, float(r.position.y) + float(r.size.y) * fz) + off


func _interior_yaw(c: Citizen, ip: Vector3) -> float:
	var tgt: int = int(c.act.get("target", -1))
	if tgt >= 0 and world.citizens.has(tgt):
		var o: Citizen = world.citizens[tgt]
		if o.alive and o.inside:
			var op := _interior_pos(o)
			if op != Vector3.INF and (op.x != ip.x or op.z != ip.z):
				return atan2(op.x - ip.x, op.z - ip.z)
	var b: Building = world.buildings.get(int(c.act.get("building", -1)))
	if b != null:
		var r: Rect2i = b.solid_rect
		return atan2(float(r.position.x) + float(r.size.x) * 0.5 - ip.x, float(r.position.y) + float(r.size.y) * 0.5 - ip.z)
	return 0.0


func update_citizens(a: float) -> void:
	var dt := get_process_delta_time()
	_time+=dt
	var cam := get_viewport().get_camera_3d()
	var cam_dist := 999.0
	if cam != null:
		var centre := Vector3(world.map_size.x * 0.5, 0.0, world.map_size.y * 0.5)
		cam_dist = cam.position.distance_to(centre) - 25.0     # negative = zoomed in
	# Victims are not stored by the simulation, so infer the same target from proximity:
	# pickpocket victims flinch, other theft victims are knocked down, and brawlers fight back.
	_pair_mates()
	_assign_stations()
	# Several citizens can legitimately share a building door as their navigation
	# destination. Give the visible approach queue deterministic staging offsets so
	# their sprites do not collapse into one pile while waiting to enter.
	var approach_groups: Dictionary = {}
	for approaching in world.citizen_list:
		if not approaching.alive:
			continue
		# Only citizens physically travelling to a venue belong in the exterior entrance queue.
		# Occupants must never be staged outside merely because the camera is zoomed out.
		if approaching.inside or str(approaching.act.get("phase", "")) != "travel":
			continue
		var approach_bid := int(approaching.act.get("building", -1))
		var approach_building: Building = world.buildings.get(approach_bid)
		if approach_building == null or approach_bid < 0:
			continue
		if Vector2(approaching.pos).distance_to(Vector2(approach_building.door)) > 2.0:
			continue
		if not approach_groups.has(approach_bid):
			approach_groups[approach_bid] = []
		(approach_groups[approach_bid] as Array).append(approaching.id)
	var approach_offsets: Dictionary = {}
	for approach_bid in approach_groups:
		approach_offsets.merge(approach_queue_offsets(approach_groups[approach_bid] as Array), true)
	var knocked: Dictionary = {}
	var pickpocket_reacted: Dictionary = {}
	var pickpocket_stage_age: Dictionary = {}       # thief id -> seconds since this staged beat began
	var active_pickpocket_stages: Dictionary = {}
	var turn_away: Dictionary = {}                  # thief id -> victim id, after the grab
	var brawl: Dictionary = {}
	var look_at: Dictionary = {}
	var no_target: Dictionary = {}     # criminals with nobody to do it to on screen: no grab at thin air
	var lone_love: Dictionary = {}     # kiss/lean with no partner paired on screen: no embrace with thin air
	for c0 in world.citizen_list:
		if not c0.alive:
			continue
		var kind0 := _criminal_act(c0)
		if not (kind0 in ["pickpocket", "steal", "fight", "murder"]):
			continue
		# The sim names the person this crime is aimed at: it picked him when the activity was chosen
		# and the thief walked to him. The view reads that id and never guesses who is nearby.
		var target_id := int(c0.act.get("target", -1))
		var victim: Citizen = world.citizens.get(target_id) if target_id >= 0 else null
		if c0.inside:
			# indoors the station layout already seats both; only a thief with nobody there is flagged.
			# A shop theft ("steal") takes goods, not a person, so it never needs a victim to be shown.
			if victim == null and kind0 != "steal":
				no_target[c0.id] = true
			continue
		if victim != null and (victim.inside or not victim.alive):
			victim = null
		if victim == null:
			if kind0 != "steal":
				no_target[c0.id] = true
		else:
			# Keep the old small visual lean-in for other crimes; pickpocket gets a timed pair stage below.
			var gap := Vector2(victim.pos) - Vector2(c0.pos)
			if kind0 != "pickpocket" and gap.length() > 0.05:
				approach_offsets[c0.id] = gap.normalized() * minf(0.5, gap.length() * 0.35)
			look_at[c0.id] = victim.id
			look_at[victim.id] = c0.id
			if kind0 == "fight":
				brawl[c0.id] = true
				brawl[victim.id] = true
			elif kind0 == "pickpocket":
				# The thief walks to his victim in the sim, so the view stages nothing: it only times the
				# flinch and the turn-away on the pose window the simulation is really running.
				if not _pickpocket_stage_since.has(c0.id) or int(_pickpocket_stage_victim.get(c0.id, -1)) != victim.id:
					_pickpocket_stage_since[c0.id] = _time
					_pickpocket_stage_victim[c0.id] = victim.id
				var stage_age := _time - float(_pickpocket_stage_since[c0.id])
				active_pickpocket_stages[c0.id] = victim.id
				pickpocket_stage_age[c0.id] = stage_age
				# The victim reacts only after the hand reaches the pocket, not when the activity starts.
				if stage_age >= 1.85 and stage_age <= 2.75:
					pickpocket_reacted[victim.id] = true
					if not _pickpocket_react_since.has(victim.id):
						_pickpocket_react_since[victim.id] = _time
				if stage_age >= 2.3:
					turn_away[c0.id] = victim.id
			else:
				knocked[victim.id] = true
	for reaction_id in _pickpocket_react_since.keys():
		if not pickpocket_reacted.has(reaction_id):
			_pickpocket_react_since.erase(reaction_id)
	for thief_id in _pickpocket_stage_since.keys():
		if not active_pickpocket_stages.has(thief_id):
			_pickpocket_stage_since.erase(thief_id)
			_pickpocket_stage_victim.erase(thief_id)
	# Outdoors, partners on a date or a kiss face each other (indoors the table seats decide the facing).
	for km in _mates:
		var mc: Citizen = world.citizens.get(int(km))
		if mc != null and not mc.inside and not look_at.has(km):
			look_at[km] = int(_mates[km])
	for lc in world.citizen_list:
		if lc.alive and str(lc.act.get("type", "")) == "activity" and str(lc.act.get("phase", "")) == "do" \
				and str(lc.act.get("aid", "")) in PAIR_AIDS and not _mates.has(lc.id):
			lone_love[lc.id] = true
	for c in world.citizen_list:
		if not c.alive:
			if _nodes.has(c.id):
				(_nodes[c.id] as Node3D).visible=false
			continue
		if not _nodes.has(c.id): _make_citizen(c)
		var n: Node3D=_nodes[c.id]
		var p:=Vector2(c.prev_pos).lerp(Vector2(c.pos),a)
		var moving: bool = c.state == "moving"
		var dx := float(c.pos.x - c.prev_pos.x)
		var dz := float(c.pos.y - c.prev_pos.y)
		var ground_pos := Vector3(p.x+0.5,absf(sin(_time*7.0+c.id))*0.035 if moving else 0.0,p.y+0.5)
		if approach_offsets.has(c.id):
			var approach_offset: Vector2 = approach_offsets[c.id]
			ground_pos.x += approach_offset.x
			ground_pos.z += approach_offset.y
		# Indoor citizens stay at their real interior stations whenever the shell is
		# transparent or cut away. When it is opaque, hide them instead of teleporting
		# them to the doorway (which made sleeping crowds spill into the street on zoom-out).
		var opened_bid: int = -1 if view == null else int(c.act.get("building", -1))
		var interior_visible: bool = c.inside and opened_bid >= 0 and view != null and view.is_revealed(opened_bid)
		var indoor_bid := int(c.act.get("building", -1)) if c.inside and opened_bid >= 0 else -1
		var previous_indoor_bid := int(n.get_meta("render_inside_building", -1))
		var ip := Vector3.INF
		if c.inside and not interior_visible:
			# Keep the hidden actor parked at its assigned interior station. When the shell
			# fades in, the citizen is already in bed/at the desk instead of walking in from the door.
			if _stn.has(c.id):
				var hidden_stn: Dictionary = _stn[c.id]
				n.position = hidden_stn["pos"] as Vector3
				n.rotation.y = float(hidden_stn["yaw"])
			else:
				n.position = _interior_pos(c)
			n.set_meta("render_inside_building", indoor_bid)
		else:
			if not interior_visible or previous_indoor_bid != indoor_bid:
				n.position = ground_pos    # no staged beat any more: the sim placed everybody for real
			if moving and (dx != 0.0 or dz != 0.0):
				n.rotation.y=atan2(dx,dz)
		if interior_visible and _stn.has(c.id):
			var stn: Dictionary = _stn[c.id]
			# Preserve the actor's previous rendered position on entry, then walk
			# from the doorway to its assigned station instead of teleporting.
			n.set_meta("render_inside_building", indoor_bid)
			n.position = n.position.move_toward(stn["pos"] as Vector3, dt * 3.2)
			n.rotation.y = lerp_angle(n.rotation.y, float(stn["yaw"]), minf(1.0, dt * 8.0))
		elif interior_visible:
			n.set_meta("render_inside_building", indoor_bid)
			ip = _interior_pos(c)
		elif not c.inside:
			n.set_meta("render_inside_building", -1)
		if ip != Vector3.INF:
			n.position = ip
			n.rotation.y = lerp_angle(n.rotation.y, _interior_yaw(c, ip), minf(1.0, dt * 8.0))
		elif turn_away.has(c.id) and world.citizens.has(int(turn_away[c.id])):
			var away_from: Citizen = world.citizens[int(turn_away[c.id])]
			var ax := float(c.pos.x - away_from.pos.x)
			var az := float(c.pos.y - away_from.pos.y)
			if ax != 0.0 or az != 0.0:
				n.rotation.y = lerp_angle(n.rotation.y, atan2(ax, az), minf(1.0, dt * 8.0))
		elif look_at.has(c.id) and world.citizens.has(int(look_at[c.id])):
			var lo: Citizen = world.citizens[int(look_at[c.id])]
			var lx := float(lo.pos.x - c.pos.x)
			var lz := float(lo.pos.y - c.pos.y)
			if lx != 0.0 or lz != 0.0:
				n.rotation.y = lerp_angle(n.rotation.y, atan2(lx, lz), minf(1.0, dt * 10.0))
		var selected: bool = c.id == selected_id
		var marker: MeshInstance3D=n.get_meta("marker")
		marker.visible=selected or c.id == hover_id
		if marker.visible:
			marker.scale=Vector3.ONE*(1.0+0.12*sin(_time*4.0))
		var beam: MeshInstance3D=n.get_meta("beam")
		beam.visible=selected
		var name_label: Label3D=n.get_meta("name_label")
		name_label.visible=show_names and (selected or c.id == hover_id or cam_dist < 12.0)
		name_label.modulate=LABEL_SELECTED if selected else LABEL_TEXT
		var st: Array = _status_of(c)
		var sname := str(st[0])
		# A bubble must never promise what the pose does not show: no victim means no "stealing"/"fighting",
		# no partner means no "in love".
		if no_target.has(c.id) and sname in ["stealing", "fighting"]:
			sname = "idle"
		elif lone_love.has(c.id) and sname == "in love":
			sname = "idle"
		var icon: Node3D=n.get_meta("status_icon")
		# No bubble for a citizen the camera is not showing inside: it used to float over the roof while
		# the actor "was shopping", which reads exactly like an icon popping up in the street.
		var bubble_ok: bool = not c.inside or interior_visible
		icon.visible = bubble_ok and show_names and sname != "idle" and (selected or (sname in IMPORTANT_STATUS) or (cam_dist < 20.0 and sname != "walking"))
		if str(n.get_meta("icon_key","")) != sname:      # redraw only when the status changes
			for old_child in icon.get_children():
				icon.remove_child(old_child)
				old_child.queue_free()
			_icon_parts(icon, sname, st[1] as Color)
			n.set_meta("icon_key", sname)
			icon.scale = Vector3.ONE * 0.2             # pop in
		icon.scale = icon.scale.lerp(Vector3.ONE, minf(1.0, dt * 10.0))
		icon.position.y = 2.0 + sin(_time * 2.4 + float(c.id)) * 0.04
		var rig: Rig = _rigs.get(c.id)
		if rig != null:
			var pose := _pose_of(c)
			rig.action_age = float(pickpocket_stage_age.get(c.id, -1.0))
			if pickpocket_stage_age.has(c.id):
				var thief_age: float = float(pickpocket_stage_age[c.id])
				if thief_age < 0.85 or (thief_age >= 2.3 and thief_age < 3.2):
					pose = "walk"
				elif thief_age >= 3.2:
					pose = "idle"
				else:
					pose = "sneak_grab"
			if knocked.has(c.id):
				pose = "fall"
			elif brawl.has(c.id):
				pose = "fight"
			elif pickpocket_reacted.has(c.id):
				pose = "pickpocket_react"
			elif no_target.has(c.id) and pose in ["sneak_grab", "fight", "crouch_light"]:
				pose = "idle"
			elif lone_love.has(c.id) and pose in ["lean_love", "kiss"]:
				pose = "idle"
			elif c.inside and _stn.has(c.id):
				var sp := str((_stn[c.id] as Dictionary)["pose"])
				if sp == "sleep":
					pose = "sleep"
				elif sp != "" and pose in ["idle", "work", "talk"]:
					pose = sp
			rig.gap = _mate_gap(c.id, n)
			rig.reaction_age = maxf(0.0, _time - float(_pickpocket_react_since.get(c.id, _time)))
			_pose(rig, c, pose, dt)
			_face(rig, c)
			if rig.disguise != null:
				var ca := _criminal_act(c)
				# A pickpocket should blend in; the visible hat/mask disguise made the act read as a cartoon robbery.
				rig.disguise.visible = ca != "" and ca not in ["fight", "pickpocket"]
			var wk := Props.kind_for(world, c)
			if rig.prop_kind != wk and rig.hand != null:
				if rig.prop != null:
					rig.prop.queue_free()
					rig.prop = null
				rig.prop_kind = wk
				if wk != "":
					rig.prop = Props.build(wk)
					rig.hand.add_child(rig.prop)
		if rig.eyes.size() > 0:
			if _time > rig.blink_at:
				rig.blink_at = _time + 2.6 + Style.hash2(c.id, 3) * 3.4
				rig.blink_until = _time + 0.14
			var open: bool = _time > rig.blink_until
			for e in rig.eyes:
				(e as MeshInstance3D).scale.y = 1.0 if open else 0.12
		var fk := str(c.act.get("type", "")) + ":" + str(c.act.get("aid", "")) + ":" + str(c.act.get("phase", ""))
		if fk != str(_fx_state.get(c.id, "")):
			_fx_state[c.id] = fk
			if str(c.act.get("type", "")) == "activity" and str(c.act.get("phase", "")) == "do" and not no_target.has(c.id):
				_fx_burst(c, str(Activities.get_def(str(c.act.get("aid", ""))).get("fx", "")))
		if knocked.has(c.id) and not _knock_prev.has(c.id):
			_fx_burst(c, "star")
		elif _knock_prev.has(c.id) and not knocked.has(c.id) and n.has_meta("fx"):
			(n.get_meta("fx") as CPUParticles3D).emitting = false
		n.visible = not c.inside or interior_visible
	_knock_prev = knocked

func _cylp(parent: Node3D, r_top: float, r_bot: float, height: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top; cm.bottom_radius = r_bot; cm.height = height; cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## One small prop per activity; enough to read coffee / book / hammer at a glance.
## Short particle burst for the activity's fx tag (steam, heart, sweat, coins, smoke ...).
func _fx_burst(c: Citizen, kind: String) -> void:
	if kind == "" or not _nodes.has(c.id):
		return
	var n: Node3D = _nodes[c.id]
	var p: CPUParticles3D = null
	if n.has_meta("fx"):
		p = n.get_meta("fx")
	if p == null:
		p = CPUParticles3D.new()
		p.one_shot = false          # continuous while the activity runs, not one pop
		p.amount = 7
		p.lifetime = 0.9
		p.explosiveness = 0.0
		p.emitting = false
		p.direction = Vector3(0, 1, 0)
		p.spread = 40.0
		p.initial_velocity_min = 0.5
		p.initial_velocity_max = 1.1
		p.gravity = Vector3(0, -0.5, 0)
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.2
		var dot := SphereMesh.new()
		dot.radius = 0.035
		dot.height = 0.07
		p.mesh = dot
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.vertex_color_use_as_albedo = true
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		p.material_override = pm
		p.position = Vector3(0, 1.75, 0)
		p.emitting = false
		n.add_child(p)
		n.set_meta("fx", p)
	match kind:
		"heart": p.color = Color("#ff9dc4")
		"star": p.color = Color("#ffd166")
		"steam": pm_color(p, Color(0.92, 0.92, 0.9, 0.7))
		"sweat": p.color = Color("#8fd3e8")
		"coins": p.color = Color("#e8c95a")
		"smoke": p.color = Color(0.35, 0.35, 0.36, 0.8)
		"spark": p.color = Color("#ffb04a")
		"chat": p.color = Color("#8ee6c8")
		"anger": p.color = Color("#ff7a6a")
		"zzz": p.color = Color("#cfd8f0")
		_: p.color = Color("#dfe7ea")
	p.restart()
	p.emitting = true
	p.set_meta("kind", kind)


func pm_color(p: CPUParticles3D, col: Color) -> void:
	p.color = col


func pick_at(p: Vector3) -> int:
	var best := -1
	var dist := 0.7
	for c in world.citizen_list:
		if not c.alive:
			continue
		# Use the rendered actor position for indoor and outdoor citizens alike.
		# Previously indoor citizens were excluded, so they could not be selected
		# even when the cutaway made them visible.
		var q := position_of(c.id)
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < dist:
			dist = d
			best = c.id
	return best

func position_of(id: int) -> Vector3:
	var c: Citizen = world.citizens.get(id)
	if c == null:
		return Vector3.ZERO
	# The actual actor may be standing at a workstation, bed or table well away
	# from the building centre. Camera follow must target that visible position.
	if _nodes.has(id):
		var actor := _nodes[id] as Node3D
		if is_instance_valid(actor):
			return actor.global_position
	var p := Vector2(c.prev_pos).lerp(Vector2(c.pos), view.alpha)
	return Vector3(p.x + 0.5, 0.0, p.y + 0.5)
