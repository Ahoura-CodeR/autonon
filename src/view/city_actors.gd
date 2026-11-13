class_name CityActors3D
extends Node3D
## Citizen characters and their floating labels. Presentation only: reads Citizen, never writes it.
## Each character is a small procedural rig (hips, torso, head, arms, legs) posed by state.
## Drop res://assets/models/citizen.glb in the project and it replaces the procedural body.

const MODEL_PATH := "res://assets/models/citizen.glb"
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
	var has_model := false

var view: CityView
var world: World
var selected_id := -1
var selected_building := -1
var hover_id := -1
var show_names := true
var _nodes: Dictionary = {}
var _rigs: Dictionary = {}
var _time := 0.0
var _materials: Dictionary = {}


func setup(v: CityView,w: World) -> void:
	view=v; world=w
	_nodes.clear()
	_rigs.clear()
	for c in world.citizen_list:
		if c.alive: _make_citizen(c)

func _material(hex: String) -> StandardMaterial3D:
	if not _materials.has(hex):
		var m:=StandardMaterial3D.new(); m.albedo_color=Color(hex); m.roughness=0.82; _materials[hex]=m
	return _materials[hex]

func _mesh(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var n:=MeshInstance3D.new(); n.mesh=mesh; n.material_override=mat; n.position=pos; parent.add_child(n); return n

func _capsule(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var m:=CapsuleMesh.new(); m.radius=radius; m.height=height
	return _mesh(parent, m, pos, mat)

func _sphere(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var m:=SphereMesh.new(); m.radius=radius; m.height=height
	return _mesh(parent, m, pos, mat)

func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m:=BoxMesh.new(); m.size=size
	return _mesh(parent, m, pos, mat)

func _label(text: String, y: float, size: int, pixel: float, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = pixel
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.shaded = false
	l.outline_size = 14
	l.outline_modulate = Color(0.04, 0.07, 0.09, 0.9)
	l.modulate = color
	l.position = Vector3(0, y, 0)
	var f := UiTheme.font(false)
	if f != null:
		l.font = f
	return l

## Body, head, arms and legs as separate meshes on joint pivots. Swap with a .glb when one exists.
func _make_citizen_visual(c: Citizen) -> Rig:
	var rig := Rig.new()
	rig.name = "Rig"
	if ResourceLoader.exists(MODEL_PATH):
		var packed := load(MODEL_PATH) as PackedScene
		if packed != null:
			var model := packed.instantiate() as Node3D
			if model != null:
				rig.add_child(model)
				rig.has_model = true
				return rig
	var look:=c.look
	var shirt:=str(look.get("shirt","#568b83")); var pants:=str(look.get("pants","#394b59"))
	var skin:=str(look.get("skin","#d8aa88")); var hair:=str(look.get("hair","#49372f"))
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
		else: rig.arm_r = shoulder
	# head on a pivot so it can turn while talking
	var head := Node3D.new()
	head.position = Vector3(0, 0.88, 0)
	rig.add_child(head)
	rig.head = head
	_sphere(head, Vector3(0, 0.13, 0), 0.150, 0.32, skin_mat)
	_sphere(head, Vector3(0, 0.22, -0.01), 0.155, 0.14, hair_mat)
	_sphere(head, Vector3(-0.055, 0.14, 0.128), 0.020, 0.03, eye)
	_sphere(head, Vector3(0.055, 0.14, 0.128), 0.020, 0.03, eye)
	var s := 0.92 + 0.20 * Style.hash2(c.id, 11)     # height variety per citizen
	rig.scale = Vector3(s, s, s)
	return rig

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
	var name_label:=_label(c.name,1.66,48,0.011,LABEL_TEXT); body.add_child(name_label)
	var status_label:=_label("",1.38,42,0.009,Color("#cfd8d0")); body.add_child(status_label)
	body.set_meta("marker",marker)
	body.set_meta("beam",beam)
	body.set_meta("name_label",name_label)
	body.set_meta("status_label",status_label)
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
	rig.rotation.x = lerpf(rig.rotation.x, 0.0, minf(1.0, dt * 6.0))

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
		var status_label: Label3D=n.get_meta("status_label")
		var st: Array = _status_of(c)
		var noteworthy := str(st[0]) in ["in love", "angry", "starving", "sick", "fighting", "stealing"]
		status_label.visible=show_names and (selected or noteworthy or cam_dist < 4.0)
		if status_label.text != str(st[0]):
			status_label.text=str(st[0])
		status_label.modulate=st[1]
		var rig: Rig = _rigs.get(c.id)
		if rig != null:
			_pose(rig, c, _pose_of(c), dt)
		n.visible=not c.inside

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
