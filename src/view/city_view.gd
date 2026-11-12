class_name CityView
extends Node3D
## Real 3D presentation layer. Simulation remains in World and is not modified by rendering.
var world: World
var actors: CityActors3D
var lighting: CityLighting
var alpha: float = 1.0
var ground_y := 0.0
var _geo: Node3D
var _building_nodes: Dictionary = {}
var _citizen_nodes: Dictionary = {}
var _camera: Camera3D
var _glass: StandardMaterial3D
var _lamp_head: StandardMaterial3D
var _fx_nodes: Dictionary = {}
var _fx_want: Dictionary = {}
var _fx_timer := 0.0
var _fx_clock := 0.0

func _ready() -> void:
	lighting = CityLighting.new()
	lighting.name = "Lighting"
	add_child(lighting)

func setup(w: World) -> void:
	world = w
	if _geo != null:
		_geo.queue_free()
	_geo = Node3D.new()
	_geo.name = "City"
	add_child(_geo)
	lighting.setup(world)
	lighting.free_lamps()
	if actors != null:
		actors.queue_free()
		actors = null
	_build_ground()
	_build_buildings()
	_build_decor()
	lighting.glass = _glass
	actors = CityActors3D.new()
	actors.name = "Citizens3D"
	add_child(actors)
	actors.setup(self, world)

func _mat(hex: String, roughness := 0.9, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.roughness = roughness
	m.metallic = metallic
	return m

func _emissive(hex: String, glow: Color, strength: float) -> StandardMaterial3D:
	var m := _mat(hex, 0.35)
	m.emission_enabled = true
	m.emission = glow
	m.emission_energy_multiplier = strength
	return m

func _box(parent: Node3D, pos: Vector3, size: Vector3, material: Material, name := "Block") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi

func _ground_plane(pos: Vector3, size: Vector2, material: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	_geo.add_child(mi)

func _build_ground() -> void:
	var ms := world.map_size
	_ground_plane(Vector3(ms.x * 0.5, -0.12, ms.y * 0.5), Vector2(ms.x, ms.y), _mat("#7b9a6d"))
	var grass_alt := _mat("#87a578")
	var road := _mat("#4d585a", 0.95)
	var sidewalk := _mat("#c9c1ae")
	for y in ms.y:
		for x in ms.x:
			var g := world.ground_at(x,y)
			if g == 1:
				_ground_plane(Vector3(x+0.5, -0.045, y+0.5), Vector2(1.02,1.02), road)
			elif g == 2:
				_ground_plane(Vector3(x+0.5, -0.035, y+0.5), Vector2(1.01,1.01), sidewalk)
			elif Style.hash2(x/3,y/3) < 0.38:
				_ground_plane(Vector3(x+0.5,-0.105,y+0.5),Vector2(0.98,0.98),grass_alt)

func _build_buildings() -> void:
	var roof_colors := [Color("#b96d58"), Color("#5d8192"), Color("#527e69"), Color("#81708d"), Color("#b18a4e")]
	_glass = _emissive("#8fc3c5", Color("#ffcf8a"), 0.0)
	for b in world.building_list:
		var root := Node3D.new(); root.name = "Building_%d_%s" % [b.id,b.type]; _geo.add_child(root)
		_building_nodes[b.id] = root
		var r: Rect2i = b.solid_rect if b.solid_rect.has_area() else b.zone
		if not r.has_area(): continue
		var center := Vector3(r.position.x + r.size.x*0.5, 0.0, r.position.y + r.size.y*0.5)
		var w := float(r.size.x)*0.88; var d := float(r.size.y)*0.88
		var height := _building_height(b)
		var wall := _mat("#e7ddc8")
		if b.type == "workshop": wall = _mat("#b7b9b0")
		elif b.type == "market": wall = _mat("#e0c69d")
		elif b.type == "townhall": wall = _mat("#d8d0bd")
		elif b.type == "farm": wall = _mat("#c4a77a")
		_box(root,center+Vector3(0,height*0.5,0),Vector3(w,height,d),wall,"Facade")
		var roof := _mat(roof_colors[b.id % roof_colors.size()].to_html(false),0.78)
		var roof_h := 0.35 if b.type != "townhall" else 0.65
		if b.type == "house":
			# gable roof from two tilted slabs, plus chimney for silhouette
			var rise := 0.55
			roof_h = rise
			var half := w * 0.5
			var slope := sqrt(half * half + rise * rise) * 1.05
			var ang := atan2(rise, half)
			for side in [-1.0, 1.0]:
				var slab := _box(root, Vector3(center.x + side * half * 0.5, height + rise * 0.5, center.z), Vector3(slope, 0.1, d + 0.24), roof, "Roof")
				slab.rotation.z = -ang * side
			_box(root, Vector3(center.x + w * 0.22, height + rise + 0.18, center.z - d * 0.18), Vector3(0.22, 0.55, 0.22), _mat("#8f7f70"), "Chimney")
		else:
			_box(root,center+Vector3(0,height+roof_h*0.5,0),Vector3(w+0.18,roof_h,d+0.18),roof,"Roof")
		# bright entrance and windows provide scale and readable facades
		var front_z := center.z + d*0.5 + 0.012
		_box(root,Vector3(center.x,height*0.38,front_z),Vector3(0.34,height*0.72,0.05),_mat("#654d3d"),"Door")
		for side in [-1.0,1.0]:
			_box(root,Vector3(center.x+side*w*0.27,height*0.62,front_z+0.012),Vector3(0.26,0.34,0.045),_glass,"Window")
			# side windows so the facade reads from any camera angle
			_box(root,Vector3(center.x+w*0.5+0.012,height*0.62,center.z+side*d*0.27),Vector3(0.045,0.34,0.26),_glass,"WindowSide")
		# small roof ridge for the flat civic roof
		if b.type == "townhall":
			_box(root,center+Vector3(0,height+roof_h+0.13,0),Vector3(0.14,0.25,d+0.28),_mat("#493f3a"),"Ridge")
		if b.type == "market" or b.type == "cafe":
			# awning + posts give shops a readable, screenshot-friendly front
			var aw := _box(root, Vector3(center.x, height*0.74, front_z + 0.30), Vector3(w*0.72, 0.06, 0.62), _mat("#d9a05b"), "Awning")
			aw.rotation.x = -0.26
			for sx in [-1.0, 1.0]:
				_box(root, Vector3(center.x + sx*w*0.33, height*0.36, front_z + 0.56), Vector3(0.05, height*0.72, 0.05), _mat("#6b5a48"), "Post")
		if b.type == "cafe":
			_box(root, Vector3(center.x, height*0.96, front_z + 0.02), Vector3(w*0.5, 0.2, 0.05), _mat("#3f5a55"), "Sign")

func _build_decor() -> void:
	_lamp_head = _emissive("#f5d994", Color("#ffcf83"), 1.5)
	for item in world.decor:
		var x := float(item["x"])+0.5; var z := float(item["y"])+0.5
		match str(item["k"]):
			"tree":
				var tree := Node3D.new(); tree.position=Vector3(x,0,z); _geo.add_child(tree)
				_box(tree,Vector3(0,0.65,0),Vector3(0.16,1.3,0.16),_mat("#72523a"),"Trunk")
				var leaf := _mat(["#477653","#5b875b","#6d925e"][int(item["v"])%3])
				if int(item["v"]) == 2:
					# pine: two stacked cones
					for i in 2:
						var pine := MeshInstance3D.new(); var cone := CylinderMesh.new()
						cone.top_radius = 0.04; cone.bottom_radius = 0.52 - float(i) * 0.14; cone.height = 0.95
						pine.mesh = cone; pine.material_override = leaf
						pine.position = Vector3(0, 1.25 + float(i) * 0.62, 0)
						tree.add_child(pine)
				else:
					var crown := MeshInstance3D.new(); var sphere := SphereMesh.new()
					sphere.radius = 0.55 + float(int(item["v"])) * 0.06; sphere.height = 1.25
					crown.mesh = sphere; crown.material_override = leaf
					crown.position = Vector3(0, 1.55, 0)
					tree.add_child(crown)
			"lamp":
				var lamp := Node3D.new(); lamp.position=Vector3(x,0,z); _geo.add_child(lamp)
				_box(lamp,Vector3(0,0.9,0),Vector3(0.07,1.8,0.07),_mat("#424b4b"))
				_box(lamp,Vector3(0,1.85,0),Vector3(0.28,0.18,0.28),_lamp_head)
				lighting.add_lamp(Vector3(x,1.8,z))
			"bench":
				var bench := Node3D.new(); bench.position=Vector3(x,0,z); _geo.add_child(bench)
				_box(bench,Vector3(0,0.28,0),Vector3(0.8,0.12,0.28),_mat("#946b45"))
				for xx in [-0.28,0.28]: _box(bench,Vector3(xx,0.12,0),Vector3(0.07,0.28,0.07),_mat("#4b4b45"))

func _process(_delta: float) -> void:
	if actors != null: actors.update_citizens(alpha)
	if world != null: _update_event_fx(_delta)

## Wall height per building type; event effects reuse it to sit on the roof.
func _building_height(b: Building) -> float:
	match b.type:
		"house": return 2.4
		"townhall": return 4.2
		"market", "cafe": return 2.8
		"workshop": return 3.2
		"farm": return 1.7
	return 1.6

## Flames over a burning building and coloured lights during the festival; rebuilt only when events change.
func _update_event_fx(delta: float) -> void:
	_fx_clock += delta
	_fx_timer -= delta
	if _fx_timer > 0.0:
		return
	_fx_timer = 0.25
	var want: Dictionary = {}
	for ev in world.active_events:
		var t := str(ev["type"])
		if t == "fire" or t == "festival":
			want[t] = int(ev.get("building", -1))
	if want != _fx_want:
		_fx_want = want
		for k in _fx_nodes.keys():
			(_fx_nodes[k] as Node3D).queue_free()
		_fx_nodes.clear()
		if want.has("fire"):
			var b: Building = world.buildings.get(int(want["fire"]))
			if b != null:
				_fx_nodes["fire"] = _make_fire(b)
		if want.has("festival"):
			var hall := world.first_of_type("townhall")
			if hall != null:
				_fx_nodes["festival"] = _make_festival_lights(hall)
	for k in _fx_nodes.keys():
		var node: Node3D = _fx_nodes[k]
		var light: Node3D = node.get_meta("light", null)
		if light is OmniLight3D:
			(light as OmniLight3D).light_energy = 2.4 + sin(_fx_clock * 13.0) * 0.5
		var flame: Node3D = node.get_meta("flame", null)
		if flame is MeshInstance3D:
			(flame as MeshInstance3D).scale = Vector3.ONE * (1.0 + sin(_fx_clock * 9.0) * 0.12)

func _make_fire(b: Building) -> Node3D:
	var root := Node3D.new()
	var ctr := b.zone.get_center()
	var h := _building_height(b)
	root.position = Vector3(ctr.x, 0.0, ctr.y)
	var flame := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.65, 1.4, 0.65)
	flame.mesh = box
	flame.material_override = _emissive("#ffcf6a", Color("#ffb347"), 3.4)
	flame.position = Vector3(0, h + 0.5, 0)
	root.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = Color("#ff8a3c")
	light.omni_range = 9.0
	light.light_energy = 2.5
	light.shadow_enabled = false
	light.position = Vector3(0, h + 0.8, 0)
	root.add_child(light)
	root.set_meta("light", light)
	root.set_meta("flame", flame)
	add_child(root)
	return root

func _make_festival_lights(hall: Building) -> Node3D:
	var root := Node3D.new()
	var ctr := hall.zone.get_center()
	root.position = Vector3(ctr.x, 0.0, ctr.y)
	var colors := [Color("#ff9dc4"), Color("#8ee6c8"), Color("#ffd98a")]
	var i := 0
	for c in colors:
		var l := OmniLight3D.new()
		l.light_color = c
		l.omni_range = 11.0
		l.light_energy = 1.6
		l.shadow_enabled = false
		l.position = Vector3(cos(float(i) * 2.1) * 2.2, 3.0, sin(float(i) * 2.1) * 2.2)
		root.add_child(l)
		i += 1
	root.set_meta("light", root.get_child(0))
	add_child(root)
	return root

func screen_to_ground(screen: Vector2) -> Vector3:
	if _camera == null: _camera = get_viewport().get_camera_3d()
	if _camera == null: return Vector3.ZERO
	var origin := _camera.project_ray_origin(screen)
	var direction := _camera.project_ray_normal(screen)
	if absf(direction.y) < 0.0001: return Vector3.ZERO
	var t := -origin.y / direction.y
	return origin + direction * t if t > 0.0 else Vector3.ZERO

func pick_citizen_screen(screen: Vector2) -> int:
	if actors == null: return -1
	var p := screen_to_ground(screen)
	return actors.pick_at(p)

func pick_building_screen(screen: Vector2) -> int:
	if world == null: return -1
	var p := screen_to_ground(screen)
	var tile := Vector2i(floori(p.x),floori(p.z))
	for b in world.building_list:
		if b.zone.has_point(tile): return b.id
	return -1

func citizen_position(id: int) -> Vector3:
	if actors == null: return Vector3.ZERO
	return actors.position_of(id)

## Places worth pointing a camera at right now: citizens mid-drama or mid-action, plus busy venues.
## Read-only view of the simulation; the director in CameraRig consumes it.
func interest_points() -> Array:
	var pts: Array = []
	for c in world.citizen_list:
		if not c.alive or c.inside:
			continue
		var kind := str(c.emote.get("kind", ""))
		if kind == "heart" or kind == "bolt" or c.state == "acting":
			pts.append({"pos": Vector3(c.pos.x + 0.5, 0.0, c.pos.y + 0.5), "dist": 12.0})
	for b in world.building_list:
		if b.present_workers > 1 or b.is_public_venue():
			var ctr := b.zone.get_center()
			pts.append({"pos": Vector3(ctr.x, 0.0, ctr.y), "dist": 20.0})
	# always give the director something: fall back to a few visible citizens
	if pts.size() < 3:
		for c in world.citizen_list:
			if c.alive and not c.inside:
				pts.append({"pos": Vector3(c.pos.x + 0.5, 0.0, c.pos.y + 0.5), "dist": 14.0})
				if pts.size() >= 4:
					break
	return pts
