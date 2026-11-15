class_name CityActors3D
extends Node3D
## Citizen characters and their floating labels. Presentation only: reads Citizen, never writes it.
## Each character is a small procedural rig (hips, torso, head, arms, legs) posed by state.
## Drop res://assets/models/citizen.glb in the project and it replaces the procedural body.

const MODEL_PATH := "res://assets/models/citizen.glb"
const MODELS_JSON := "res://data/models.json"
const LABEL_TEXT := Color("#eef4ec")
const LABEL_SELECTED := Color("#8fe3ff")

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
	var blink_at := 0.0        # when the next blink starts
	var blink_until := 0.0     # how long the eyes stay shut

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
	l.text = text
	l.font_size = size
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.shaded = false
	l.outline_size = 9
	l.outline_modulate = Color(0.03, 0.06, 0.07, 0.95)
	l.modulate = color
	l.position = Vector3(0, y, 0)
	var f := UiTheme.font(false)
	if f != null:
		l.font = f
	return l

## Status as a shape, not words: the spec asks the action be readable without reading text, and
## Vazirmatn has no symbol glyphs, so each status is a couple of flat boxes instead of a character.
## [offset, size] per part, built once per status change.
const ICONS := {
	"eating": [[Vector3.ZERO, Vector3(0.16, 0.14, 0.10)]],
	"paid": [[Vector3.ZERO, Vector3(0.16, 0.10, 0.04)]],
	"shopping": [[Vector3.ZERO, Vector3(0.14, 0.16, 0.10)]],
	"talking": [[Vector3(0, 0, 0), Vector3(0.18, 0.10, 0.07)], [Vector3(0, -0.09, 0), Vector3(0.08, 0.08, 0.07)]],
	"hanging out": [[Vector3(0, 0, 0), Vector3(0.18, 0.10, 0.07)], [Vector3(0, -0.09, 0), Vector3(0.08, 0.08, 0.07)]],
	"helping": [[Vector3(0, 0.05, 0), Vector3(0.18, 0.04, 0.04)], [Vector3(0, -0.02, 0), Vector3(0.04, 0.18, 0.04)]],
	"angry": [[Vector3(0, 0.05, 0), Vector3(0.18, 0.05, 0.04)], [Vector3(0, -0.05, 0), Vector3(0.18, 0.05, 0.04)]],
	"stealing": [[Vector3(0, 0.05, 0), Vector3(0.18, 0.05, 0.04)], [Vector3(0, -0.05, 0), Vector3(0.18, 0.05, 0.04)]],
	"in love": [[Vector3(0.04, 0, 0), Vector3(0.10, 0.10, 0.06)], [Vector3(-0.04, 0.03, 0), Vector3(0.10, 0.10, 0.06)]],
	"walking": [[Vector3(-0.04, 0, 0), Vector3(0.05, 0.20, 0.06)], [Vector3(0.05, 0, 0), Vector3(0.05, 0.20, 0.06)]],
	"working": [[Vector3(0, 0, 0), Vector3(0.18, 0.04, 0.13)], [Vector3(0, 0.06, -0.05), Vector3(0.16, 0.10, 0.02)]],
	"sleeping": [[Vector3.ZERO, Vector3(0.20, 0.05, 0.12)]],
	"tired": [[Vector3.ZERO, Vector3(0.20, 0.05, 0.12)]],
	"harvesting": [[Vector3(0, 0.04, 0), Vector3(0.05, 0.18, 0.05)], [Vector3(0, -0.08, 0), Vector3(0.13, 0.05, 0.04)]],
	"job hunting": [[Vector3.ZERO, Vector3(0.16, 0.12, 0.02)]],
	"delivering": [[Vector3.ZERO, Vector3(0.15, 0.16, 0.11)]],
	"starving": [[Vector3(0, 0.04, 0), Vector3(0.16, 0.05, 0.04)], [Vector3(0, -0.05, 0), Vector3(0.06, 0.06, 0.04)]],
	"lonely": [[Vector3(0, 0.05, 0), Vector3(0.05, 0.18, 0.05)]],
	"sick": [[Vector3(0, 0.05, 0), Vector3(0.05, 0.18, 0.05)]],
	"happy": [[Vector3.ZERO, Vector3(0.12, 0.12, 0.10)]],
	"idle": [[Vector3.ZERO, Vector3(0.07, 0.07, 0.07)]],
}


func _icon_parts(n: Node3D, status: String, col: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	for part in ICONS.get(status, ICONS["idle"]) as Array:
		_box(n, part[0] as Vector3, part[1] as Vector3, mat)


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
	# legs: pivot at the hip, mesh hangs below it
	for side in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(0.075 * side, 0.44, 0.0)
		rig.add_child(hip)
		_capsule(hip, Vector3(0, -0.20, 0), 0.062, 0.40, pants_mat)
		_box(hip, Vector3(0, -0.40, 0.035), Vector3(0.13, 0.07, 0.20), _material("#3b3b40"))
		if side < 0.0: rig.leg_l = hip
		else: rig.leg_r = hip
	# hips and torso
	_box(rig, Vector3(0, 0.46, 0), Vector3(0.27, 0.14, 0.19), pants_mat)
	rig.torso = _capsule(rig, Vector3(0, 0.64, 0), 0.140, 0.42, shirt_mat)
	# arms: pivot at the shoulder, clear of the torso so they never sink into it
	for side in [-1.0, 1.0]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(0.205 * side, 0.80, 0.0)
		rig.add_child(shoulder)
		_capsule(shoulder, Vector3(0, -0.15, 0), 0.050, 0.32, shirt_mat)
		_sphere(shoulder, Vector3(0, -0.31, 0), 0.055, 0.11, skin_mat)
		if side < 0.0: rig.arm_l = shoulder
		else:
			rig.arm_r = shoulder
			var anchor := Node3D.new()
			anchor.position = Vector3(0, -0.36, 0.07)
			shoulder.add_child(anchor)
			rig.hand = anchor
	# head on a pivot so it can turn while talking
	var head := Node3D.new()
	head.position = Vector3(0, 0.88, 0)
	rig.add_child(head)
	rig.head = head
	_sphere(head, Vector3(0, 0.13, 0), 0.150, 0.32, skin_mat)
	_sphere(head, Vector3(0, 0.22, -0.01), 0.155, 0.14, hair_mat)
	if female:    # long hair down the back, slimmer shoulders
		_capsule(head, Vector3(0, 0.02, -0.09), 0.10, 0.30, hair_mat)
		rig.torso.scale = Vector3(0.88, 1.0, 0.9)
	elif c.age < 55:
		rig.torso.scale = Vector3(1.08, 1.0, 1.0)
	var white := _material("#f4f4f0")
	for sx in [-1.0, 1.0]:
		_sphere(head, Vector3(0.055 * float(sx), 0.14, 0.12), 0.030, 0.05, white)
		var pupil := _sphere(head, Vector3(0.055 * float(sx), 0.14, 0.145), 0.018, 0.028, eye)
		rig.eyes.append(pupil)
	rig.brow_l = _box(head, Vector3(-0.055, 0.19, 0.135), Vector3(0.05, 0.010, 0.01), hair_mat)
	rig.brow_r = _box(head, Vector3(0.055, 0.19, 0.135), Vector3(0.05, 0.010, 0.01), hair_mat)
	rig.mouth = _sphere(head, Vector3(0, 0.07, 0.14), 0.02, 0.03, _material("#7a3b3b"))
	head.scale = Vector3.ONE * 1.22     # big head reads cuter at city zoom
	var s := 0.92 + 0.20 * Style.hash2(c.id, 11)     # height variety per citizen
	if c.age < 13:
		s *= 0.55                                   # child: short body, oversized head
		head.scale = Vector3.ONE * 1.9
	elif c.age < 18:
		s *= 0.78                                   # teen
		head.scale = Vector3.ONE * 1.45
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
	var marker:=MeshInstance3D.new(); var ring:=CylinderMesh.new(); ring.top_radius=0.31; ring.bottom_radius=0.31; ring.height=0.018; marker.mesh=ring; marker.material_override=_material("#42c9e7"); marker.position.y=0.025; marker.visible=false; body.add_child(marker)
	var beam:=MeshInstance3D.new(); var col_mesh:=CylinderMesh.new(); col_mesh.top_radius=0.03; col_mesh.bottom_radius=0.16; col_mesh.height=1.2; beam.mesh=col_mesh
	var beam_mat:=StandardMaterial3D.new(); beam_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.albedo_color=Color(0.35,0.85,1.0,0.35); beam_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA; beam_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	beam.material_override=beam_mat; beam.position.y=1.35; beam.visible=false; body.add_child(beam)
	# fake AO: a soft dark disc grounds the character even without SSAO
	var blob := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.26; disc.bottom_radius = 0.26; disc.height = 0.01
	blob.mesh = disc
	var blob_mat := StandardMaterial3D.new()
	blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob_mat.albedo_color = Color(0.06, 0.09, 0.07, 0.28)
	blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blob.material_override = blob_mat
	blob.position = Vector3(0, 0.02, 0)
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(blob)
	var name_label:=_label(c.name,1.66,44,0.010,LABEL_TEXT); body.add_child(name_label)
	var icon:=Node3D.new(); icon.position=Vector3(0,1.42,0); body.add_child(icon)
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
	match str(c.act.get("type", "")):
		"work": return "work"
		"eat_out": return "eat"
		"sleep": return "sleep"
		"socialize", "help_friend": return "talk"
	return "idle"

func _ease_x(node: Node3D, target: float, dt: float) -> void:
	node.rotation.x = lerpf(node.rotation.x, target, minf(1.0, dt * 9.0))

## Procedural animation: swing limbs from the current pose, smoothed so state changes do not pop.
func _pose(rig: Rig, c: Citizen, pose: String, dt: float) -> void:
	if rig.has_model or rig.arm_l == null:
		return
	var p: float = _time * 8.0 + float(c.id) * 1.7
	match pose:
		"walk":
			_ease_x(rig.leg_l, sin(p) * 0.55, dt)
			_ease_x(rig.leg_r, -sin(p) * 0.55, dt)
			_ease_x(rig.arm_l, -sin(p) * 0.45, dt)
			_ease_x(rig.arm_r, sin(p) * 0.45, dt)
			_ease_x(rig.torso, 0.06, dt)
			rig.position.y = absf(sin(p)) * 0.035
		"eat":
			_ease_x(rig.leg_l, -1.35, dt)
			_ease_x(rig.leg_r, -1.35, dt)
			_ease_x(rig.arm_l, -0.55, dt)
			_ease_x(rig.arm_r, -1.05 + sin(_time * 7.0 + float(c.id)) * 0.30, dt)
			_ease_x(rig.torso, -0.05, dt)
			rig.position.y = lerpf(rig.position.y, -0.20, minf(1.0, dt * 6.0))
		"work":
			_ease_x(rig.leg_l, 0.0, dt)
			_ease_x(rig.leg_r, 0.0, dt)
			_ease_x(rig.arm_l, -0.55 + sin(_time * 6.0) * 0.20, dt)
			_ease_x(rig.arm_r, -0.85 + sin(_time * 6.0 + 1.2) * 0.45, dt)
			_ease_x(rig.torso, 0.14, dt)
			rig.position.y = 0.0
		"talk":
			_ease_x(rig.leg_l, 0.0, dt)
			_ease_x(rig.leg_r, 0.0, dt)
			_ease_x(rig.arm_l, -0.35 + sin(_time * 3.1 + float(c.id)) * 0.18, dt)
			_ease_x(rig.arm_r, -0.35 - sin(_time * 3.4 + float(c.id)) * 0.18, dt)
			_ease_x(rig.torso, 0.02, dt)
			rig.position.y = 0.0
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
		_:
			_ease_x(rig.leg_l, 0.0, dt)
			_ease_x(rig.leg_r, 0.0, dt)
			_ease_x(rig.arm_l, sin(_time * 1.6 + float(c.id)) * 0.07 - 0.05, dt)
			_ease_x(rig.arm_r, -sin(_time * 1.6 + float(c.id)) * 0.07 - 0.05, dt)
			_ease_x(rig.torso, 0.0, dt)
			rig.position.y = sin(_time * 2.2 + float(c.id)) * 0.006
			rig.head.rotation.z = sin(_time * 0.9 + float(c.id)) * 0.05     # idle head tilt
	rig.rotation.x = lerpf(rig.rotation.x, 0.0, minf(1.0, dt * 6.0))

## Mouth and brows follow Citizen.mood_key; only touched when the mood changes.
func _face(rig: Rig, c: Citizen) -> void:
	if rig.mouth == null or rig.face_key == c.mood_key:
		return
	rig.face_key = c.mood_key
	var m := Vector3(1.0, 1.0, 0.6)      # mouth scale
	var tilt := 0.0                      # brow roll, + = angry
	var y := 0.07
	match c.mood_key:
		"happy", "in_love":
			m = Vector3(2.0, 0.8, 0.6); y = 0.075
		"sad", "depressed":
			m = Vector3(1.0, 0.5, 0.6); y = 0.06; tilt = -0.35
		"angry":
			m = Vector3(1.6, 0.4, 0.6); tilt = 0.45
		"scared":
			m = Vector3(1.0, 1.8, 0.6); tilt = -0.2
		"sick":
			m = Vector3(1.3, 0.5, 0.6); y = 0.06; tilt = -0.2
	rig.mouth.scale = m
	rig.mouth.position.y = y
	rig.brow_l.rotation.z = -tilt
	rig.brow_r.rotation.z = tilt

func update_citizens(a: float) -> void:
	var dt := get_process_delta_time()
	_time+=dt
	var cam := get_viewport().get_camera_3d()
	var cam_dist := 999.0
	if cam != null:
		var centre := Vector3(world.map_size.x * 0.5, 0.0, world.map_size.y * 0.5)
		cam_dist = cam.position.distance_to(centre) - 25.0     # negative = zoomed in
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
		n.position=Vector3(p.x+0.5,absf(sin(_time*7.0+c.id))*0.035 if moving else 0.0,p.y+0.5)
		if moving and (dx != 0.0 or dz != 0.0):
			n.rotation.y=atan2(dx,dz)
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
		var noteworthy := str(st[0]) in ["in love", "angry", "starving", "sick", "fighting", "stealing", "working", "eating"]
		var icon: Node3D=n.get_meta("status_icon")
		icon.visible=show_names and (selected or noteworthy or cam_dist < 4.0)
		var key := str(st[0]) + "|" + str(st[1])
		if str(n.get_meta("icon_key","")) != key:      # a couple of boxes per state change, not per frame
			for old_child in icon.get_children():
				icon.remove_child(old_child)
				old_child.queue_free()
			_icon_parts(icon, str(st[0]), st[1] as Color)
			n.set_meta("icon_key", key)
		var rig: Rig = _rigs.get(c.id)
		if rig != null:
			_pose(rig, c, _pose_of(c), dt)
			_face(rig, c)
			var wk := _prop_kind_of(c)
			if rig.prop_kind != wk and rig.hand != null:
				if rig.prop != null:
					rig.prop.queue_free()
					rig.prop = null
				rig.prop_kind = wk
				if wk != "":
					rig.prop = _prop_for(wk)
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
			if str(c.act.get("type", "")) == "activity" and str(c.act.get("phase", "")) == "do":
				_fx_burst(c, str(Activities.get_def(str(c.act.get("aid", ""))).get("fx", "")))
		n.visible=not c.inside

func _cylp(parent: Node3D, r_top: float, r_bot: float, height: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top; cm.bottom_radius = r_bot; cm.height = height; cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## One small prop per activity; enough to read coffee / book / hammer at a glance.
func _prop_for(kind: String) -> Node3D:
	var n := Node3D.new()
	var wood := _material("#a9793f")
	var pale := _material("#f0e6d2")
	var metal := _material("#9aa2a0")
	match kind:
		"cup", "glass":
			_cylp(n, 0.055, 0.05, 0.11, pale)
		"plate":
			_cylp(n, 0.11, 0.11, 0.02, pale)
		"pan":
			_cylp(n, 0.12, 0.12, 0.05, metal)
			_box(n, Vector3(0.17, 0.02, 0), Vector3(0.16, 0.02, 0.03), wood)
		"popcorn":
			_cylp(n, 0.07, 0.05, 0.12, _material("#f2e2b0"))
		"basket":
			_box(n, Vector3.ZERO, Vector3(0.16, 0.09, 0.12), wood)
		"book", "clipboard", "paper":
			_box(n, Vector3.ZERO, Vector3(0.14, 0.02, 0.18), _material("#d8e4ea"))
		"laptop":
			_box(n, Vector3.ZERO, Vector3(0.18, 0.02, 0.13), metal)
			_box(n, Vector3(0, 0.07, -0.06), Vector3(0.18, 0.12, 0.02), metal)
		"cards":
			_box(n, Vector3.ZERO, Vector3(0.09, 0.03, 0.06), pale)
		"money":
			_box(n, Vector3.ZERO, Vector3(0.10, 0.03, 0.05), _material("#cbb35a"))
		"bag":
			_box(n, Vector3.ZERO, Vector3(0.14, 0.16, 0.10), _material("#b98e5e"))
		"gift":
			_box(n, Vector3.ZERO, Vector3(0.14, 0.12, 0.14), _material("#d9736a"))
			_box(n, Vector3.ZERO, Vector3(0.15, 0.03, 0.03), pale)
		"flower":
			_cylp(n, 0.008, 0.008, 0.18, _material("#5f8a5c"))
			_sphere(n, Vector3(0, 0.10, 0), 0.045, 0.05, _material("#ff9dc4"))
		"ring":
			_cylp(n, 0.03, 0.03, 0.012, _material("#e8d27a"))
		"pill":
			_sphere(n, Vector3.ZERO, 0.03, 0.05, pale)
		"dumbbell":
			_box(n, Vector3.ZERO, Vector3(0.16, 0.02, 0.02), metal)
			for sx in [-1.0, 1.0]:
				_sphere(n, Vector3(float(sx) * 0.08, 0, 0), 0.045, 0.06, _material("#4a4f52"))
		"ball":
			_sphere(n, Vector3.ZERO, 0.07, 0.14, _material("#e0b04a"))
		"hose":
			_cylp(n, 0.03, 0.03, 0.16, _material("#8f5f4a"))
		"wheel":
			_cylp(n, 0.13, 0.13, 0.03, _material("#3f4247"))
		"hammer", "tool", "baton", "broom", "match", "spray", "cuffs":
			_box(n, Vector3.ZERO, Vector3(0.03, 0.22, 0.03), wood if kind == "broom" else metal)
			if kind == "broom":
				_box(n, Vector3(0, -0.13, 0), Vector3(0.10, 0.06, 0.03), _material("#c9a86a"))
			elif kind == "match":
				_sphere(n, Vector3(0, 0.12, 0), 0.02, 0.03, _material("#e0653f"))
		_:
			_box(n, Vector3.ZERO, Vector3(0.08, 0.08, 0.08), pale)
	return n


## Which prop the current action calls for, "" when empty-handed.
func _prop_kind_of(c: Citizen) -> String:
	if str(c.act.get("phase", "")) != "do":
		return ""
	match str(c.act.get("type", "")):
		"activity":
			var d := Activities.get_def(str(c.act.get("aid", "")))
			return str(d.get("prop", ""))
		"work":
			var b: Building = world.buildings.get(int(c.act.get("building", -1)))
			if b != null:
				return str(Activities.for_job(world, b.type).get("prop", ""))
		"eat":
			return "plate"
		"buy_food":
			return "bag"
		"restock":
			return "basket"
	return ""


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
		p.position = Vector3(0, 1.15, 0)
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
	var best:=-1; var dist:=0.48
	for c in world.citizen_list:
		if not c.alive or c.inside: continue
		var q:=position_of(c.id); var d:=Vector2(q.x-p.x,q.z-p.z).length()
		if d<dist: dist=d; best=c.id
	return best

func position_of(id: int) -> Vector3:
	var c: Citizen=world.citizens.get(id)
	if c==null: return Vector3.ZERO
	if c.inside and world.buildings.has(int(c.act.get("building",-1))):
		var b: Building=world.buildings[int(c.act["building"])]
		return Vector3(b.zone.get_center().x,0.0,b.zone.get_center().y)
	var p:=Vector2(c.prev_pos).lerp(Vector2(c.pos),view.alpha)
	return Vector3(p.x+0.5,0.0,p.y+0.5)
